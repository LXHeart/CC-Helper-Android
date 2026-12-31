// ============================================================================
// agent/cross_domain.dart —— 跨域联动（P1-5：六域变一个管家）
// ----------------------------------------------------------------------------
// 依据：research_notes/cc-helper-review-20261209/report.md P1-5（先做三条规则
// 联动，全部本地、无 LLM）+ 任务派发（P1-5 批 8）。
//
//
// ① 物品 3 天内到期 → 生成一条待办**建议**（需用户确认才落库）；
// ② 待办逾期 → **次日简报置顶**提醒；
// ③ 习惯连续中断 3 天 → 简报给一条**中性事实**提示（只陈述打卡事实，不评价）。
//
//
// · 联动一律「**建议 + 用户确认**」，**不静默写库**：规则 ① 只产生
// `suggested` 状态的联动记录 + 一张建议卡，待办只在用户点「生成待办」
// 后经 [TodoCommands]（命令层 / 写队列）落库；规则 ②③ 只在简报里多
// 一块呈现，**不写任何业务记录**；
// · 每条联动都有开关（[CrossDomainSettings]，默认全开，见设置页「跨域联动」组）；
// · 误触发可一键撤销：已确认生成的待办可经 [CrossDomainEngine.undo]
// 一键删除（走命令层 `delete`），联动记录置 `undone`；建议本身可
// 「本次不用」（置 `dismissed`，同一到期日不再重复建议）；
// · 联动记录**持久可查**：[PersistedCrossDomainLinkRepository] 落主信封
// `crossDomainLinks` 键（随主信封落盘、冷启动后仍在），设置页「联动记录」
// 可查。⚠️ **不在 [ExecutionLedger] 里记**：它是内存态消息级幂等账本
// （「仅成功落库才记；失败都不记」，不跨冷启动），联动记录不是消息级
// 执行标记，写进去既丢持久性又污染幂等语义；
// · PA-3A 备份单列 `crossDomainLinks`。模型和严格解析见 storage/cross_domain_link.dart，
// 导出和恢复都不能用跳过坏行的 list()。
//
//
// · 本文件是 agent 层：只认 [ToolServices] 端口与命令层，**不碰 RawStore**；
// · 纯规则函数（`expiryTodoCandidates` / `overdueTodos` /
// `habitBreakCandidates`）是纯 Dart，可被纯 Dart 单测直接消费；
// · UI 不直接碰存储：设置页与聊天页只调 [CrossDomainEngine] /
// [CrossDomainLinkStore]，写操作只走命令层。
// ============================================================================

import 'dart:async' show Zone;
import 'dart:convert' show jsonEncode;

import '../core_logic/habit/habit.dart' show habitDayOrdinal;
import '../core_logic/todo/todo.dart' show TodoTask, todoSourceChat, todoNormalizeReminder;
import '../settings/settings_store.dart';
import '../storage/cross_domain_link.dart';
import '../storage/envelope.dart' show CheckIn, Habit;

import 'briefing.dart';
import 'cards.dart';
import 'commands/command_outcome.dart';
import 'commands/todo_commands.dart' show kTodoNewTaskDefaultReminder;
import 'data_repositories.dart';
import 'date_utils.dart';
import 'domain_models.dart';
import 'expiry_rules.dart';
import 'persisted_data.dart';

export '../storage/cross_domain_link.dart';

/// 联动记录存储口（**持久化**；实现见 [PersistedCrossDomainLinkRepository]，
/// 单测用 [MemoryCrossDomainLinkStore]）。
abstract class CrossDomainLinkStore {
  /// 列全部联动记录（**新在前**）。
  Future<List<CrossDomainLink>> list();

  /// 按 id 取一条；没有 → null。
  Future<CrossDomainLink?> find(String id);

  /// 保存一条（同 id **upsert**；确定性 id 使重复扫描不产生重复记录）。
  Future<void> save(CrossDomainLink link);
}

/// 进程内联动记录存储（**单测用**；生产用持久实现）。
class MemoryCrossDomainLinkStore implements CrossDomainLinkStore {
  /// 构造内存存储（可预置记录）。
  MemoryCrossDomainLinkStore([List<CrossDomainLink>? seed]) {
    if (seed != null) _links.addAll(seed);
  }

  final List<CrossDomainLink> _links = <CrossDomainLink>[];

  @override
  Future<List<CrossDomainLink>> list() async {
    final copy = List<CrossDomainLink>.of(_links);
    copy.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return copy;
  }

  @override
  Future<CrossDomainLink?> find(String id) async {
    for (final link in _links) {
      if (link.id == id) return link;
    }
    return null;
  }

  @override
  Future<void> save(CrossDomainLink link) async {
    final index = _links.indexWhere((item) => item.id == link.id);
    if (index >= 0) {
      _links[index] = link;
    } else {
      _links.add(link);
    }
  }
}

/// 持久联动记录仓储（**主信封 `crossDomainLinks` 键**；随主信封落盘、冷启动后仍在）。
///
/// ⚠️ 写只走 [PersistedRepositoryBase.commit]（快照回滚 + 原子落盘）；读失败
/// （信封降级态 / 模块损坏）→ 如实抛 [ToolReadException]，不伪装空表。
class PersistedCrossDomainLinkRepository extends PersistedRepositoryBase
    implements CrossDomainLinkStore {
  /// 构造持久仓储。
  PersistedCrossDomainLinkRepository({required super.session});

  /// 主信封键。
  static const String envelopeKey = 'crossDomainLinks';

  /// 保留上限（超限时丢最旧的**已决**记录；待确认的永不被挤掉）。
  static const int maxRecords = kCrossDomainLinkMaxRecords;

  @override
  Future<List<CrossDomainLink>> list() async {
    await ensureReady();
    return _listLoaded();
  }

  List<CrossDomainLink> _listLoaded() {
    ensureReadable(envelopeKey);
    final out = <CrossDomainLink>[];
    for (final raw in listOf(envelopeKey)) {
      final link = CrossDomainLink.fromJson(raw);
      if (link != null) out.add(link);
    }
    out.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return out;
  }

  @override
  Future<CrossDomainLink?> find(String id) async {
    final links = await list();
    for (final link in links) {
      if (link.id == id) return link;
    }
    return null;
  }

  @override
  Future<void> save(
    CrossDomainLink link, {
    Map<String, dynamic>? restoreDatabase,
  }) async {
    await ensureReady();
    return _saveLoaded([link], restoreDatabase: restoreDatabase);
  }

  Future<void> _saveLoaded(
    List<CrossDomainLink> links, {
    Map<String, dynamic>? restoreDatabase,
  }) async {
    void upsert(Map<String, dynamic> db) {
      final raw = mutableListOf(db, envelopeKey);
      final changes = {for (final link in links) link.id: link};
      for (var index = 0; index < raw.length && changes.isNotEmpty; index++) {
        final item = raw[index];
        if (item is! Map) continue;
        final replacement = changes.remove(item['id']);
        if (replacement != null) raw[index] = replacement.toJson();
      }
      raw.addAll(changes.values.map((link) => link.toJson()));
      // 超限裁剪：只丢最旧的已决记录（待确认的建议是用户的待办事项，不丢）。
      var decided = raw
          .where(
            (row) =>
                row is Map &&
                row['status'] != CrossDomainLinkStatus.suggested.key,
          )
          .length;
      while (decided > maxRecords) {
        var drop = -1;
        int? oldest;
        for (var i = 0; i < raw.length; i++) {
          final item = CrossDomainLink.fromJson(raw[i]);
          if (item == null || item.status == CrossDomainLinkStatus.suggested) {
            continue;
          }
          if (oldest == null || item.createdAtMs < oldest) {
            oldest = item.createdAtMs;
            drop = i;
          }
        }
        if (drop < 0) break;
        raw.removeAt(drop);
        decided--;
      }
    }

    if (restoreDatabase == null) return commit(upsert);
    final ok = await storage.commit(() async {
      upsert(restoreDatabase);
      return storage.save(restoreDatabase, quiet: true);
    });
    if (!ok) throw const ToolWriteException('联动记录恢复失败');
  }
}

/// 三条联动的开关（**默认全开**；缺省 / 脏值 → 开，不猜关）。
class CrossDomainSettings {
  /// 构造开关组。
  const CrossDomainSettings({
    this.expiryTodo = true,
    this.overdueBriefing = true,
    this.habitBreak = true,
  });

  /// 规则 ① 开关（物品 3 天内到期 → 待办建议）。
  final bool expiryTodo;

  /// 规则 ② 开关（待办逾期 → 次日简报置顶）。
  final bool overdueBriefing;

  /// 规则 ③ 开关（习惯连续中断 3 天 → 简报中性事实提示）。
  final bool habitBreak;

  /// 从轻偏好读开关（未设置 → 开）。
  static CrossDomainSettings fromPrefs(SettingsPrefs prefs) {
    return CrossDomainSettings(
      expiryTodo: prefs.getBool(SettingsPrefKeys.linkExpiryTodo) ?? true,
      overdueBriefing:
          prefs.getBool(SettingsPrefKeys.linkOverdueBriefing) ?? true,
      habitBreak: prefs.getBool(SettingsPrefKeys.linkHabitBreak) ?? true,
    );
  }

  /// 复制一份并替换给定字段。
  CrossDomainSettings copyWith({
    bool? expiryTodo,
    bool? overdueBriefing,
    bool? habitBreak,
  }) {
    return CrossDomainSettings(
      expiryTodo: expiryTodo ?? this.expiryTodo,
      overdueBriefing: overdueBriefing ?? this.overdueBriefing,
      habitBreak: habitBreak ?? this.habitBreak,
    );
  }
}

/// 规则 ① 的窗口（天）：到期日 − 今天 ∈ [0, 3]。
const int kCrossDomainExpiryWindowDays = 3;

/// 规则 ③ 的中断阈值（天）：连续无打卡满 3 天。
const int kCrossDomainHabitBreakDays = 3;

/// 建议卡 / 简报里最多同时呈现的联动条数（多了不刷屏）。
const int kCrossDomainMaxSuggestionsPerDay = 3;

/// 规则 ① 的待办标题前缀（标题总长 ≤ 50 字，见 `todoValidateTask`）。
const String kExpiryTodoTitlePrefix = '处理即将到期：';

/// 规则 ① 的建议待办标题（物品名超长时截断，标题总长 ≤ 50 字）。
String expiryTodoTitle(String itemName) {
  const maxName = 50 - kExpiryTodoTitlePrefix.length;
  final name = itemName.length > maxName
      ? itemName.substring(0, maxName)
      : itemName;
  return '$kExpiryTodoTitlePrefix$name';
}

String _expiryNote(CrossDomainLink link) =>
    '来自物品联动：${link.sourceName}，${link.sourceDate} 到期。';

/// 标题、截止和备注由联动时保存的物品名与到期日决定。重试绑定已有待办时
/// 也使用原始值，避免把用户在两次操作之间的编辑当成初始版本。
List<String> _todoChanges(CrossDomainLink link, TodoTask task) {
  final due = task['dueISO'] as String;
  return [
    if (task['title'] != expiryTodoTitle(link.sourceName))
      '标题已改为「${task['title']}」',
    if (due != link.sourceDate || task['dueTime'] != null)
      due.isEmpty ? '截止日期已取消' : '截止已改为 $due ${task['dueTime'] ?? ''}'.trim(),
    if (task['note'] != _expiryNote(link)) '备注已修改',
    if (task['done'] == true) '待办已完成',
    if (task['repeat'] != '') '已设置重复',
    if ((task['images'] as List?)?.isNotEmpty == true) '已添加图片',
    if (task['estimatedMinutes'] != null) '已填写预估时长',
    if (jsonEncode(task['reminder']) !=
        jsonEncode(todoNormalizeReminder(kTodoNewTaskDefaultReminder))) '提醒已修改',
  ];
}

/// 仅供测试在当前 Zone 登记 `void Function(String ruleKey)`，观测规则执行次数。
final Object debugCrossDomainRuleObserverKey = Object();

bool _debugObserveRule(CrossDomainRule rule) {
  final observer = Zone.current[debugCrossDomainRuleObserverKey];
  if (observer is void Function(String)) observer(rule.key);
  return true;
}

/// 规则 ① 的候选（**纯函数**）：3 天内到期、未处理、未「先别提醒」的物品。
/// 入口仅在调试断言内观测，用于验证恢复不执行规则，不影响结果。
///
/// ⚠️ `handledAt` 非空（已处理终局归档）与 `ackAt` 非空（用户已「先别提醒」）
/// 都不进候选——后者是用户明确说过不要提醒的，联动不再打扰。
List<ExpiryRecord> expiryTodoCandidates(
  List<ExpiryRecord> items,
  DateTime today, {
  int windowDays = kCrossDomainExpiryWindowDays,
}) {
  return [for (final row in _expiring(items, today, windowDays)) row.item];
}

// 计算一次，同时供筛选、排序、联动编号和文案使用。
List<({ExpiryRecord item, String date, int days})> _expiring(
  List<ExpiryRecord> items,
  DateTime today,
  int windowDays,
) {
  assert(_debugObserveRule(CrossDomainRule.expiryTodo));
  final out = <({ExpiryRecord item, String date, int days})>[];
  for (final item in items) {
    if (item.handledAt != null || item.ackAt != null) continue;
    final date = effectiveExpiryDate(item);
    if (date == null) continue;
    final days = remainingExpiryDays(date, today);
    if (days >= 0 && days <= windowDays) {
      out.add((item: item, date: date, days: days));
    }
  }
  return out..sort((a, b) => a.days.compareTo(b.days));
}

/// 规则 ② 的逾期待办（**纯函数**）：有到期日、已过期、未完成。
/// 入口仅在调试断言内观测，用于验证恢复不执行规则，不影响结果。
List<TodoRecord> overdueTodos(List<TodoRecord> todos, String todayKey) {
  assert(_debugObserveRule(CrossDomainRule.overdueBriefing));
  return todos
      .where(
        (todo) =>
            todo.completedAt == null &&
            todo.dueDate != null &&
            todo.dueDate!.compareTo(todayKey) < 0,
      )
      .toList(growable: false);
}

/// 规则 ③ 的中断习惯（**纯函数**）：有过打卡、且最近一次打卡距今已满 3 天无打卡。
/// 入口仅在调试断言内观测，用于验证恢复不执行规则，不影响结果。
///
/// 口径：`missed = 今天序数 − 最后打卡序数 − 1`（最后打卡日与今天之间**整日**
/// 无打卡的天数；今天还没过完，不计入中断）。`missed >= 3` 即「连续中断
/// 3 天」。从未打过卡的习惯不是「中断」（是「未开始」），不进候选。
List<Habit> habitBreakCandidates(
  List<Habit> habits,
  List<CheckIn> checkins,
  String todayKey, {
  int breakDays = kCrossDomainHabitBreakDays,
}) {
  assert(_debugObserveRule(CrossDomainRule.habitBreak));
  final todayOrd = habitDayOrdinal(todayKey);
  if (todayOrd == null) return const <Habit>[];
  final latest = <String, int>{};
  for (final checkin in checkins) {
    final day = habitDayOrdinal(checkin.dateKey);
    if (day == null || day > todayOrd) continue;
    final previous = latest[checkin.habitId];
    if (previous == null || previous < day) latest[checkin.habitId] = day;
  }
  final out = <Habit>[];
  for (final habit in habits) {
    final last = latest[habit.id];
    if (last != null && todayOrd - last - 1 >= breakDays) out.add(habit);
  }
  return out;
}

/// 规则 ③ 的中性事实文案（**只陈述打卡事实，不评价、不催促**）。
String habitBreakDetail(Habit habit, List<CheckIn> checkins, String todayKey) {
  final todayOrd = habitDayOrdinal(todayKey);
  String? lastKey;
  int? lastOrd;
  for (final checkin in checkins) {
    if (checkin.habitId != habit.id) continue;
    final ord = habitDayOrdinal(checkin.dateKey);
    if (ord == null || (todayOrd != null && ord > todayOrd)) continue;
    if (lastOrd == null || ord > lastOrd) {
      lastOrd = ord;
      lastKey = checkin.dateKey;
    }
  }
  if (lastKey == null || lastOrd == null || todayOrd == null) {
    return '「${habit.name}」最近没有打卡记录。';
  }
  final missed = todayOrd - lastOrd - 1;
  return '「${habit.name}」最近一次打卡是 $lastKey，之后 $missed 天没有打卡记录。';
}

/// 确认 / 撤销的结果（**成功与否都如实回**，不假报）。
class CrossDomainActionResult {
  /// 构造结果。
  const CrossDomainActionResult({
    required this.ok,
    required this.message,
    this.link,
    this.targetTodoId,
  });

  /// 是否成功。
  final bool ok;

  /// 可读结果（成功 / 失败原因；面向用户）。
  final String message;

  /// 动作后的联动记录（成功时）。
  final CrossDomainLink? link;

  /// 确认后生成的待办 id（确认成功时）。
  final String? targetTodoId;
}

/// 跨域联动引擎（**agent 层**；读经 [ToolServices] 端口，写只走命令层）。
class CrossDomainEngine {
  /// 构造引擎。
  CrossDomainEngine({
    required this.services,
    required this.links,
    required this.settings,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// 工具层数据仓储（端口注入）。
  final ToolServices services;

  /// 联动记录存储（持久）。
  final CrossDomainLinkStore links;

  /// 三条联动的开关。
  final CrossDomainSettings settings;

  final DateTime Function() _clock;

  /// 今天（设备本地日）。
  String get todayKey => todayIso(_clock());

  /// 列全部联动记录（新在前；设置页「联动记录」用）。
  Future<List<CrossDomainLink>> listLinks() => links.list();

  /// 规则 ① 扫描：为 3 天内到期的物品生成待确认建议（**只写联动记录，不写待办**）。
  ///
  /// ⚠️ 幂等：同一物品 + 同一到期日只留一条记录（确定性 id upsert；已确认 /
  /// 已忽略 / 已撤销的**不再重复建议**，避免每天刷同一条）。
  Future<List<CrossDomainLink>> scanExpirySuggestions({String? dateKey}) async {
    if (!settings.expiryTodo) return const <CrossDomainLink>[];
    final repository = links;
    if (repository is PersistedCrossDomainLinkRepository) {
      // 装载只在入队前等待。出队后仓储按当时的内存态执行读守卫，不能再经
      // session.load() 等待排在扫描后面的重载，连同联动读写也复用已装载入口。
      await repository.ensureReady();
      final expiry = services.expiry;
      if (expiry is PersistedExpiryRepository &&
          !identical(expiry.storage, repository.storage)) {
        await expiry.ensureReady();
      }
      return repository.storage.queue.submit(
        () => _scanExpirySuggestions(dateKey, loaded: repository),
      );
    }
    return _scanExpirySuggestions(dateKey);
  }

  Future<List<CrossDomainLink>> _scanExpirySuggestions(
    String? dateKey, {
    PersistedCrossDomainLinkRepository? loaded,
  }) async {
    final today = dateKey ?? todayKey;
    final now = _clock();
    final expiry = services.expiry;
    final items = loaded != null && expiry is PersistedExpiryRepository
        ? expiry.listLoaded(limit: null)
        : await expiry.list(limit: null);
    final candidates = _expiring(items, now, kCrossDomainExpiryWindowDays);
    final existing = loaded == null ? await links.list() : loaded._listLoaded();
    final byId = <String, CrossDomainLink>{
      for (final link in existing) link.id: link,
    };
    final out = <CrossDomainLink>[];
    final changes = <CrossDomainLink>[];
    for (final (:item, date: expiryDate, :days) in candidates) {
      final id = 'cd-${CrossDomainRule.expiryTodo.key}-${item.id}-$expiryDate';
      final prior = byId[id];
      final detail = '「${item.name}」$expiryDate 到期，还剩 $days 天。';
      if (prior != null) {
        if (prior.status != CrossDomainLinkStatus.suggested) continue;
        if (prior.sourceName == item.name &&
            prior.detail == detail &&
            prior.dateKey == today) {
          out.add(prior);
          continue;
        }
      }
      final link = CrossDomainLink(
        id: id,
        rule: CrossDomainRule.expiryTodo,
        status: CrossDomainLinkStatus.suggested,
        sourceId: item.id,
        sourceName: item.name,
        detail: detail,
        dateKey: today,
        createdAtMs: prior?.createdAtMs ?? now.millisecondsSinceEpoch,
        sourceDate: expiryDate,
      );
      if (loaded == null) {
        await links.save(link);
      } else {
        changes.add(link);
      }
      out.add(link);
    }
    if (loaded != null && changes.isNotEmpty) await loaded._saveLoaded(changes);
    out.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return out.take(kCrossDomainMaxSuggestionsPerDay).toList(growable: false);
  }

  /// 规则 ②③ 的简报附加块（**纯读、不写业务记录**；返回的条目由
  /// [LocalBriefingBuilder] 拼进当日简报：置顶的在前，其余在后）。
  ///
  /// 各规则独立标记读取失败，保留其他规则已生成的条目。
  Future<List<BriefingItem>> briefingExtras(String dateKey) async {
    final items = <BriefingItem>[];
    if (settings.overdueBriefing) {
      try {
        final overdue = overdueTodos(
          await services.todo.list(scope: 'overdue'),
          dateKey,
        );
        if (overdue.isNotEmpty) {
          final names = overdue.take(3).map((todo) => todo.title).join('、');
          final suffix = overdue.length > 3 ? '等 ${overdue.length} 项' : '';
          items.add(
            BriefingItem(
              title: '待办逾期提醒',
              detail: '已逾期 ${overdue.length} 项：$names$suffix',
              route: 'todo',
              pinned: true,
            ),
          );
        }
      } on Object {
        items.add(
          const BriefingItem(
            title: '待办逾期提醒',
            detail: BriefingCopy.readFailed,
            route: 'todo',
            state: BriefingBlockState.failed,
          ),
        );
      }
    }
    if (settings.habitBreak) {
      try {
        final habits = await _readHabits();
        final broken = habitBreakCandidates(habits.$1, habits.$2, dateKey);
        for (final habit in broken.take(kCrossDomainMaxSuggestionsPerDay)) {
          items.add(
            BriefingItem(
              title: '习惯打卡',
              detail: habitBreakDetail(habit, habits.$2, dateKey),
              route: 'habits',
            ),
          );
        }
      } on Object {
        items.add(
          const BriefingItem(
            title: '习惯打卡',
            detail: BriefingCopy.readFailed,
            route: 'habits',
            state: BriefingBlockState.failed,
          ),
        );
      }
    }
    return items;
  }

  /// 把本次简报里出现的规则 ②③ 附加块记成 `noted` 联动记录（**可查**）。
  ///
  /// ⚠️ 确定性 id（规则 + 来源 + 简报日）→ 同一日重复记是 upsert，不产生
  /// 重复记录；记失败**不抛**——简报已发出，记录缺失不影响简报本身
  /// （调用方仍应 try/catch，本方法内部也不抛）。
  Future<void> recordBriefingLinks(
    String dateKey,
    List<BriefingItem> extras,
  ) async {
    try {
      final now = _clock();
      if (extras.isEmpty) return;
      List<Habit>? broken;
      for (final item in extras) {
        if (item.state != BriefingBlockState.ok) continue;
        if (item.pinned) {
          await links.save(
            CrossDomainLink(
              id: 'cd-${CrossDomainRule.overdueBriefing.key}-overdue-$dateKey',
              rule: CrossDomainRule.overdueBriefing,
              status: CrossDomainLinkStatus.noted,
              sourceId: 'overdue',
              sourceName: '逾期待办',
              detail: item.detail,
              dateKey: dateKey,
              createdAtMs: now.millisecondsSinceEpoch,
              sourceDate: dateKey,
            ),
          );
        } else if (item.route == 'habits' && settings.habitBreak) {
          if (broken == null) {
            final habits = await _readHabits();
            broken = habitBreakCandidates(habits.$1, habits.$2, dateKey);
          }
          for (final habit in broken) {
            if (item.detail.contains('「${habit.name}」')) {
              await links.save(
                CrossDomainLink(
                  id: 'cd-${CrossDomainRule.habitBreak.key}-${habit.id}-$dateKey',
                  rule: CrossDomainRule.habitBreak,
                  status: CrossDomainLinkStatus.noted,
                  sourceId: habit.id,
                  sourceName: habit.name,
                  detail: item.detail,
                  dateKey: dateKey,
                  createdAtMs: now.millisecondsSinceEpoch,
                  sourceDate: dateKey,
                ),
              );
            }
          }
        }
      }
    } on Object {
      // 记录失败不影响简报（已发出）；不抛、不假装记上了。
    }
  }

  // 和扫描、待办写入共用队列。先装载，再在队列里重读状态，避免等待
  // 排在自身之后的重载。写联动失败时，下一次确认按稳定待办 ID 找回。
  Future<CrossDomainActionResult> _decide(
    String linkId,
    Future<CrossDomainActionResult> Function(CrossDomainLink?) action,
  ) async {
    final repository = links;
    final expiry = services.expiry;
    if (repository is PersistedCrossDomainLinkRepository) await repository.ensureReady();
    if (expiry is PersistedExpiryRepository) await expiry.ensureReady();
    Future<CrossDomainActionResult> apply() async {
      final link = repository is PersistedCrossDomainLinkRepository
          ? repository._listLoaded().where((e) => e.id == linkId).firstOrNull
          : await repository.find(linkId);
      return action(link);
    }
    final queue = services.todoCommands?.store.queue;
    return queue == null ? apply() : queue.submit(apply);
  }

  Future<void> _saveDecision(CrossDomainLink link) {
    final repository = links;
    return repository is PersistedCrossDomainLinkRepository
        ? repository._saveLoaded([link])
        : repository.save(link);
  }

  /// 确认一条待确认建议（规则 ①）：经命令层生成待办，**成功落库后**才把
  /// 联动记录置 `confirmed`（失败 → 记录保持 `suggested`，可再试）。
  Future<CrossDomainActionResult> confirm(
    String linkId, {
    String? expectedName,
  }) => _decide(linkId, (link) => _confirm(link, expectedName));

  Future<CrossDomainActionResult> _confirm(
    CrossDomainLink? link,
    String? expectedName,
  ) async {
    if (link == null) {
      return const CrossDomainActionResult(ok: false, message: '这条联动建议已经不在了。');
    }
    if (link.status != CrossDomainLinkStatus.suggested) {
      return CrossDomainActionResult(
        ok: false,
        message: '这条联动建议已经是「${link.status.label}」，不用重复确认。',
      );
    }
    if (link.rule != CrossDomainRule.expiryTodo) {
      return const CrossDomainActionResult(
        ok: false,
        message: '简报提示类联动不需要确认生成待办。',
      );
    }
    final commands = services.todoCommands;
    if (commands == null) {
      return const CrossDomainActionResult(
        ok: false,
        message: '待办写入通道还没接上，这条待办这次没能生成。',
      );
    }
    if (!settings.expiryTodo) {
      return const CrossDomainActionResult(
        ok: false,
        message: '物品联动已关闭，未生成待办。',
      );
    }
    if (expectedName != null && link.sourceName != expectedName) {
      return CrossDomainActionResult(
        ok: false,
        link: link,
        message: '物品名称已变更，请核对新建议。',
      );
    }
    final expiry = services.expiry;
    bool valid(ExpiryRecord? item) =>
        item != null &&
        item.name == link.sourceName &&
        effectiveExpiryDate(item) == link.sourceDate &&
        expiryTodoCandidates([item], _clock()).isNotEmpty;
    Future<CrossDomainActionResult> stale(ExpiryRecord? item) async {
      final eligible =
          item != null && expiryTodoCandidates([item], _clock()).isNotEmpty;
      final changed = eligible && effectiveExpiryDate(item) == link.sourceDate;
      final replacement = changed
          ? CrossDomainLink(
              id: link.id,
              rule: link.rule,
              status: link.status,
              sourceId: link.sourceId,
              sourceName: item.name,
              sourceDate: link.sourceDate,
              detail: '「${item.name}」${link.sourceDate} 到期。',
              dateKey: todayKey,
              createdAtMs: _clock().millisecondsSinceEpoch,
            )
          : link.copyWith(
              status: CrossDomainLinkStatus.dismissed,
              decidedAtMs: _clock().millisecondsSinceEpoch,
            );
      await _saveDecision(replacement);
      if (eligible && !changed) {
        final repository = links;
        await _scanExpirySuggestions(null, loaded:
            repository is PersistedCrossDomainLinkRepository ? repository : null);
      }
      return CrossDomainActionResult(
        ok: false,
        link: replacement,
        message: eligible
            ? '物品信息已变更，未生成待办。请核对联动记录中的新建议。'
            : '来源物品已不符合提醒条件，旧建议已关闭，未生成待办。',
      );
    }

    final item = expiry is PersistedExpiryRepository
        ? expiry.listLoaded(limit: null).where((e) => e.id == link.sourceId).firstOrNull
        : await expiry.find(link.sourceId);
    if (!valid(item)) return stale(item);
    final expiryDate = link.sourceDate!;
    final outcome = await commands.add(
      expiryLinkId: link.id,
      title: expiryTodoTitle(link.sourceName),
      dueISO: expiryDate,
      note: _expiryNote(link),
      source: todoSourceChat,
    );
    if (!outcome.ok) {
      return CrossDomainActionResult(
        ok: false,
        message: '这条待办没能生成（${outcome.reason}），建议还在，可再试一次。',
      );
    }
    String? targetTodoId;
    final data = outcome.data;
    if (data is Map) {
      final task = data['task'];
      if (task is Map) targetTodoId = task['id'] as String?;
    }
    final confirmed = link.copyWith(
      status: CrossDomainLinkStatus.confirmed,
      targetTodoId: targetTodoId,
      decidedAtMs: _clock().millisecondsSinceEpoch,
    );
    try {
      await _saveDecision(confirmed);
    } on ToolWriteException {
      return CrossDomainActionResult(
        ok: false,
        message: '待办已保存，联动记录更新失败。请重新确认以关联这条待办。',
        targetTodoId: targetTodoId,
      );
    }
    return CrossDomainActionResult(
      ok: true,
      message: '已生成待办「${expiryTodoTitle(link.sourceName)}」，到期日 $expiryDate。',
      link: confirmed,
      targetTodoId: targetTodoId,
    );
  }

  /// 忽略一条建议（规则 ① 待确认 / 规则 ②③ 已在简报提示的记录均可忽略；
  /// 同一物品 + 同一到期日**不再重复建议**）。
  Future<CrossDomainActionResult> dismiss(String linkId) => _decide(linkId, _dismiss);

  Future<CrossDomainActionResult> _dismiss(CrossDomainLink? link) async {
    if (link == null) {
      return const CrossDomainActionResult(ok: false, message: '这条联动记录已经不在了。');
    }
    if (link.status != CrossDomainLinkStatus.suggested &&
        link.status != CrossDomainLinkStatus.noted) {
      return CrossDomainActionResult(
        ok: false,
        message: '这条联动记录已经是「${link.status.label}」。',
      );
    }
    final dismissed = link.copyWith(
      status: CrossDomainLinkStatus.dismissed,
      decidedAtMs: _clock().millisecondsSinceEpoch,
    );
    await _saveDecision(dismissed);
    return CrossDomainActionResult(
      ok: true,
      message: '好的，这条联动建议已忽略，同一到期日不会再重复提醒。',
      link: dismissed,
    );
  }

  /// 一键撤销（规则 ① 已确认）：删除确认时生成的待办（走命令层 `delete`），
  /// 联动记录置 `undone`。
  ///
  /// ⚠️ 待办已被用户删掉 / 完成后再删 → 命令层回 `not_found`，此时待办
  /// 已不存在，同样记 `undone`（撤销的目标已达成，不算失败）；其它写
  /// 失败 → 记录保持 `confirmed`，如实回失败。
  Future<CrossDomainActionResult> undo(
    String linkId, {
    Future<bool> Function(List<String>)? confirmChanged,
  }) async {
    final link = await links.find(linkId);
    if (link == null) {
      return const CrossDomainActionResult(ok: false, message: '这条联动记录已经不在了。');
    }
    if (link.status != CrossDomainLinkStatus.confirmed) {
      return CrossDomainActionResult(
        ok: false,
        message: '只有「已确认」的联动可以撤销（当前是「${link.status.label}」）。',
      );
    }
    final targetTodoId = link.targetTodoId;
    final commands = services.todoCommands;
    var targetMissing = false;
    if (targetTodoId != null && targetTodoId.isNotEmpty) {
      if (commands == null) {
        return const CrossDomainActionResult(
          ok: false,
          message: '待办写入通道还没接上，这条联动这次没能撤销。',
        );
      }
      // 第一次检查和删除同处写队列。发现改动先退出队列，弹窗期间不占用写锁。
      var changes = <String>[];
      String? version;
      var outcome = await commands.delete(targetTodoId, matches: (task) {
        changes = _todoChanges(link, task);
        if (changes.isEmpty) return true;
        version = jsonEncode(task);
        return false;
      });
      if (outcome.reason == 'todo_changed') {
        if (confirmChanged == null || !await confirmChanged(changes)) {
          return const CrossDomainActionResult(ok: false, message: '待办已修改，已保留待办和联动记录。');
        }
        outcome = await commands.delete(targetTodoId,
          matches: (task) => jsonEncode(task) == version);
        if (outcome.reason == 'todo_changed') {
          return const CrossDomainActionResult(ok: false, message: '待办再次变化，请重新核对后撤销。');
        }
      }
      if (!outcome.ok && outcome.reason != CommandOutcome.reasonNotFound) {
        return CrossDomainActionResult(
          ok: false,
          message: '撤销没能完成（${outcome.reason}），生成的待办还在。',
        );
      }
      targetMissing = outcome.reason == CommandOutcome.reasonNotFound;
    }
    final undone = link.copyWith(
      status: CrossDomainLinkStatus.undone,
      decidedAtMs: _clock().millisecondsSinceEpoch,
    );
    await links.save(undone);
    final message = targetTodoId == null || targetTodoId.isEmpty
        ? '已撤销。'
        : targetMissing
        ? '已撤销；原待办此前已被删除。'
        : '已撤销，生成的待办已删除。';
    return CrossDomainActionResult(ok: true, message: message, link: undone);
  }

  /// 读习惯全量（经命令层 store；读失败 → 抛 [ToolReadException]，不伪装空库）。
  Future<(List<Habit>, List<CheckIn>)> _readHabits() async {
    final commands = services.habitsCommands;
    if (commands == null) {
      throw const ToolReadException('习惯存储还没接上，这条操作暂时用不了。');
    }
    final state = await commands.store.loadState();
    if (state.state != 'ok' && state.state != 'empty') {
      throw const ToolReadException('习惯数据读不出来（存储可能损坏）。');
    }
    return (state.habits, state.checkins);
  }
}

/// 规则 ① 的建议卡（**待确认卡**；点「生成待办」才落库，点「本次不用」只记忽略）。
CardPayload crossDomainSuggestionCard(CrossDomainLink link) {
  return CardPayload(
    kind: CardKind.query,
    module: CardModule.todo,
    linkId: link.id,
    summary: '联动建议 · ${link.detail}',
    statusLabel: '待确认',
    status: ToolStatus.needsInput,
    fields: <CardField>[
      CardField(label: '物品', value: link.sourceName),
      CardField(label: '到期日', value: link.sourceDate ?? link.dateKey),
      CardField(label: '建议待办', value: expiryTodoTitle(link.sourceName)),
    ],
    disclosures: const <CardDisclosure>[
      CardDisclosure(text: '点「生成待办」后才会记一条待办，不点不记。'),
    ],
    actions: <CardAction>[
      CardAction(
        id: 'link_confirm',
        label: '生成待办',
        payload: <String, Object>{
          'linkId': link.id,
          'sourceName': link.sourceName,
        },
      ),
      CardAction(
        id: 'link_dismiss',
        label: '本次不用',
        payload: <String, Object>{'linkId': link.id},
      ),
    ],
  );
}

/// 规则 ① 确认成功后的回执卡（带一键撤销）。
CardPayload crossDomainConfirmedCard(CrossDomainLink link) {
  return CardPayload(
    kind: CardKind.result,
    module: CardModule.todo,
    linkId: link.id,
    summary: '已生成待办「${expiryTodoTitle(link.sourceName)}」',
    statusLabel: '已确认',
    status: ToolStatus.ok,
    fields: <CardField>[
      CardField(label: '物品', value: link.sourceName),
      CardField(label: '到期日', value: link.sourceDate ?? link.dateKey),
    ],
    actions: <CardAction>[
      CardAction(
        id: 'link_undo',
        label: '撤销这条待办',
        payload: <String, Object>{'linkId': link.id},
      ),
    ],
  );
}
