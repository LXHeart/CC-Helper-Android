// ============================================================================
// agent/briefing.dart —— 今日简报（**本地聚合**，不调 LLM）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §2（方案 A 进入播报 · AD-008；
//       AD-010 ① 简报 = 本地聚合，**不依赖 LLM**）
//       + docs/requirements/project/prd.md **F9.3**（四概览字段与聚合口径 · 权威）
//       + docs/requirements/project/prd.md F9.5（读取失败不伪装为 0）
//       + 2026-11-23 批 6 派发简报 §三·9（频控 / 时机 / 内容 / 呈现）
//
// 【归属】批 6（client-notify-b6）；批 0 只落了签名级 stub，本批**实装**。
//
// 【口径全记录】
//   · **频控**：每自然日一次，键 = 本地日 `todayIso()`（**agent 层时钟链**）；
//     写失败**如实处理**（宁重发不静默吞——重发罕见且无害）；
//   · **时机**：当日首次进入对话（历史装载完成后判定）；开关关 = 整段跳过；
//   · **内容**：F9.3 四块**逐项**经 `ToolServices` 五端口现算；
//     某块读失败 → 该块如实标「读取失败」，其余块照常，**绝不伪装为 0**；
//   · **呈现**：agent 角色条目挂简报卡片（`CardModule.briefing`）+ **固定模板**
//     引导句（中性陈述、无催办语气 PE-1/PE-3；体重 / 记账块**不评价**）；
//   · **不依赖 key**（PRO-AC-15）：全程零网络请求。
//
// 【F9.3 口径落点备注】
//   · 物品「管理中」= `handledAt` 为空的**全部**物品（含时间充足与日期无效）
//     → = 已过期 + 即将到期 + 时间充足 + 日期无效（**不是**工具层 `managed` 一项）；
//   · 记账金额**整数分累加**后再格式化（元），不用浮点元累加；
//   · 体重按 `(date, createdAt)` 有序取最近两条；**少于 2 条隐藏「较上次」**，
//     0 差值显示 0，**不把缺测补 0**。
// ============================================================================

import '../core_logic/habit/habit.dart' show habitStreak;
import '../core_logic/sleep/sleep.dart' show sleepFormatChange, sleepFormatDuration;
import '../memory/weekly_summary.dart';
import '../storage/envelope.dart' show CheckIn, Habit;
import '../storage/storage_service.dart' show HabitsStore;
import 'cards.dart';
import 'data_repositories.dart';
import 'date_utils.dart';
import 'domain_models.dart';
import 'tools/weight_tools.dart' show kWeightUnitFactors, weightUnitLabel;

/// 简报块的**数据状态**（**读失败 ≠ 0** · PRO-AC-10）。
enum BriefingBlockState {
  /// 读到了。
  ok,

  /// **读不出来**（如实标「读取失败」，不伪装为 0）。
  failed,
}

/// 简报条目。
class BriefingItem {
  /// 构造简报条目。
  const BriefingItem({
    required this.title,
    required this.detail,
    required this.route,
    this.state = BriefingBlockState.ok,
    this.pinned = false,
  });

  /// 条目标题。
  final String title;

  /// 条目详情。
  final String detail;

  /// 点击落点路由（对话页内的定位标识；= 数据中心模块名）。
  final String route;

  /// 本块的数据状态（**读失败 → failed**）。
  final BriefingBlockState state;

  /// 是否置顶（P1-5 规则 ②：逾期待办的简报块置顶；默认不置顶）。
  final bool pinned;

  /// 复制一份并替换给定字段。
  BriefingItem copyWith({
    String? title,
    String? detail,
    String? route,
    BriefingBlockState? state,
    bool? pinned,
  }) {
    return BriefingItem(
      title: title ?? this.title,
      detail: detail ?? this.detail,
      route: route ?? this.route,
      state: state ?? this.state,
      pinned: pinned ?? this.pinned,
    );
  }
}

/// 今日简报。
class Briefing {
  /// 构造今日简报。
  const Briefing({
    required this.dateKey,
    required this.items,
    required this.guidance,
  });

  /// 自然日（`YYYY-MM-DD`，频控键）。
  final String dateKey;

  /// 简报条目。
  final List<BriefingItem> items;

  /// 固定模板引导句。
  final String guidance;
}

/// 简报生成器（本地聚合）。
abstract class BriefingBuilder {
  /// 聚合今日简报。
  Future<Briefing> build();

  /// 该自然日是否已发过简报（频控判定）。
  Future<bool> alreadySent(String dateKey);

  /// 标记该自然日**已发过**（批 6 扩展：频控写入）。
  Future<void> markSent(String dateKey);
}

/// 简报频控**存储口**（实现：轻偏好；单测：内存）。
abstract class BriefingFrequency {
  /// 该自然日是否已发过。
  Future<bool> alreadySent(String dateKey);

  /// 标记已发过。
  Future<void> markSent(String dateKey);
}

/// 今日简报的**文案**（**固定模板**；中性陈述、无催办语气 · PE-1/PE-3）。
class BriefingCopy {
  const BriefingCopy._();

  /// 引导句（**不调 LLM**；无 key 也照常播报 · PRO-AC-15）。
  static const String guidance = '今天的情况我整理在这儿了，想看哪一块直接说。';

  /// 物品块标题。
  static const String expiryTitle = '物品';

  /// 记账块标题。
  static const String ledgerTitle = '今日记账';

  /// 待办块标题。
  static const String todoTitle = '待办';

  /// 体重块标题。
  static const String weightTitle = '瘦了么';

  /// P1-2 摘要层：本周回顾块标题（有已生成的周摘要时才出现）。
  static const String weeklyTitle = '本周回顾';

  /// 周摘要块内容（中性事实行，换行连接）。
  static String weeklyDetail(WeeklySummary summary) =>
      summary.lines.join(' · ');

  /// 睡眠块标题（P1-4）。
  static const String sleepTitle = '睡眠';

  /// 运动块标题（P1-4）。
  static const String exerciseTitle = '运动';

  /// 某块**读取失败**时的如实标记（**绝不伪装为 0** · PRO-AC-10）。
  static const String readFailed = '读取失败';

  /// 简报卡摘要行。
  static String summary(String dateKey) => '今日简报 · $dateKey';

  /// 物品块内容（F9.3：已过期 / 即将到期 / 管理中）。
  static String expiryDetail({
    required int expired,
    required int expiring,
    required int managed,
  }) => '已过期 $expired 件 · 即将到期 $expiring 件 · 管理中 $managed 件';

  /// 记账块内容（F9.3：今日支出 / 收入 / 笔数；**整数分累加**）。
  static String ledgerDetail({
    required int expenseFen,
    required int incomeFen,
    required int count,
  }) => '支出 ${yuan(expenseFen)} · 收入 ${yuan(incomeFen)} · $count 笔';

  /// 待办块内容（F9.3：今日到期 / 已逾期）。
  static String todoDetail({required int dueToday, required int overdue}) =>
      '今日到期 $dueToday 项 · 已逾期 $overdue 项';

  /// 体重块内容（F9.3：今日体重 / 上次记录 + 较上次；**不评价**）。
  static String weightDetail({
    required bool isToday,
    required String dateKey,
    required String valueText,
    String? deltaText,
  }) {
    final parts = <String>[
      isToday ? '今日体重 $valueText' : '上次记录 $valueText（$dateKey）',
    ];
    if (!isToday) parts.add('今天还没记');
    if (deltaText != null) parts.add('较上次 $deltaText');
    return parts.join(' · ');
  }

  /// 睡眠块内容（P1-4：昨晚时长 + 起止时刻 + 较上次；**不评价**）。
  static String sleepDetail({
    required bool isToday,
    required String dateKey,
    required String valueText,
    required String rangeText,
    String? deltaText,
  }) {
    final parts = <String>[
      isToday ? '昨晚睡眠 $valueText（$rangeText）' : '上次记录 $valueText（$dateKey）',
    ];
    if (!isToday) parts.add('昨晚还没有记录');
    if (deltaText != null) parts.add('较上次 $deltaText');
    return parts.join(' · ');
  }

  /// 运动块内容（P1-4：今天累计次数 / 分钟 + 连续天数；**不评价**）。
  static String exerciseDetail({
    required bool checkedToday,
    int? count,
    int? minutes,
    int? streak,
  }) {
    if (!checkedToday) return '今天还没运动';
    final parts = <String>['今天运动 $count 次 · $minutes 分钟'];
    if (streak != null && streak > 0) parts.add('连续 $streak 天');
    return parts.join(' · ');
  }

  /// 分 → 元（**两位小数**；从整数分格式化，F9.3）。
  static String yuan(int fen) {
    final negative = fen < 0;
    final abs = negative ? -fen : fen;
    final text = '${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
    return negative ? '-$text' : text;
  }
}

/// 本地聚合的简报生成器（**四块逐项现算**；零网络请求）。
class LocalBriefingBuilder implements BriefingBuilder {
  /// 构造生成器。
  ///
  /// [weeklySummary] = P1-2 摘要层：已生成的本周摘要（本地规则聚合，
  /// 不调 LLM）；有值时在体重块后、睡眠块前插入「本周回顾」一块，无值时保持原六块。
  LocalBriefingBuilder({
    required this.services,
    required this.frequency,
    this.weeklySummary,
    DateTime Function()? clock,
    this.extrasProvider,
    this.ledgerBudgetExtrasProvider,
  }) : _clock = clock ?? DateTime.now;

  /// 工具层数据仓储（五端口）。
  final ToolServices services;

  /// 频控存储口。
  final BriefingFrequency frequency;

  /// 本周摘要（可选；无值 = 不追加回顾块）。
  final WeeklySummary? weeklySummary;

  /// 跨域联动附加块提供方（P1-5 规则 ②③：逾期置顶 + 习惯中断中性提示）。
  ///
  /// ⚠️ 只做**聚合呈现**，不产生业务行动；提供方返回的条目按 `pinned` 分流：
  ///   置顶的放最前，其余追加在四块之后。提供方抛错 → 如实标一块「读取失败」
  ///   （F9.5：读失败 ≠ 0），其余四块照常。
  final Future<List<BriefingItem>> Function(String dateKey)? extrasProvider;

  /// 记账闭环附加块提供方（PA-0D-gap Q3：待确认账单提醒；生产实现
  /// `ledgerBudgetBriefingExtras`）。
  ///
  /// ⚠️ 与 [extrasProvider] 同一附加块机制：只做**聚合呈现**，不产生业务
  ///   行动（**只提醒、不自动入账**）；条目追加在跨域联动附加块之后。
  ///   提供方抛错 → 如实标一块「读取失败」（F9.5：读失败 ≠ 0），其余块照常。
  final Future<List<BriefingItem>> Function(String dateKey)?
  ledgerBudgetExtrasProvider;

  final DateTime Function() _clock;

  @override
  Future<Briefing> build() async {
    final dateKey = todayIso(_clock());
    final items = <BriefingItem>[
      await _expiryItem(),
      await _ledgerItem(dateKey),
      await _todoItem(dateKey),
      await _weightItem(dateKey),
      if (weeklySummary != null) _weeklyItem(weeklySummary!),
      // ⚠️ P1-4：睡眠 / 运动追加在后 —— 原有四块的顺序与下标不动（既有单测
      //   按下标取块；新增块只在末尾加）。
      await _sleepItem(dateKey),
      await _exerciseItem(dateKey),
    ];
    final extras = await _extras(dateKey);
    final pinned = extras.where((item) => item.pinned).toList();
    final rest = extras.where((item) => !item.pinned).toList();
    return Briefing(
      dateKey: dateKey,
      items: <BriefingItem>[...pinned, ...items, ...rest],
      guidance: BriefingCopy.guidance,
    );
  }

  @override
  Future<bool> alreadySent(String dateKey) => frequency.alreadySent(dateKey);

  @override
  Future<void> markSent(String dateKey) => frequency.markSent(dateKey);

  /// 物品块（F9.3：已过期 / 即将到期 / 管理中）。
  Future<BriefingItem> _expiryItem() async {
    try {
      final counts = await services.expiry.stats();
      // ⚠️ F9.3「管理中」= `handledAt` 为空的**全部**物品（含时间充足与日期无效）。
      final managed =
          counts.expired + counts.expiring + counts.managed + counts.invalid;
      return BriefingItem(
        title: BriefingCopy.expiryTitle,
        detail: BriefingCopy.expiryDetail(
          expired: counts.expired,
          expiring: counts.expiring,
          managed: managed,
        ),
        route: 'expiry',
      );
    } on Object {
      return _failed(BriefingCopy.expiryTitle, 'expiry');
    }
  }

  /// 记账块（F9.3：今日支出 / 收入 / 笔数；按**记账业务日期**归属）。
  Future<BriefingItem> _ledgerItem(String dateKey) async {
    try {
      final entries = await services.ledger.list(dateKey: dateKey);
      var expense = 0;
      var income = 0;
      for (final entry in entries) {
        if (entry.direction == LedgerDirection.out) {
          expense += entry.amountCents;
        } else {
          income += entry.amountCents;
        }
      }
      return BriefingItem(
        title: BriefingCopy.ledgerTitle,
        detail: BriefingCopy.ledgerDetail(
          expenseFen: expense,
          incomeFen: income,
          count: entries.length,
        ),
        route: 'ledger',
      );
    } on Object {
      return _failed(BriefingCopy.ledgerTitle, 'ledger');
    }
  }

  /// 待办块（F9.3：今日到期 / 已逾期；**不含已完成**）。
  Future<BriefingItem> _todoItem(String dateKey) async {
    try {
      final dueToday = await services.todo.list(scope: 'today');
      final overdue = await services.todo.list(scope: 'overdue');
      return BriefingItem(
        title: BriefingCopy.todoTitle,
        detail: BriefingCopy.todoDetail(
          dueToday: dueToday.length,
          overdue: overdue.length,
        ),
        route: 'todo',
      );
    } on Object {
      return _failed(BriefingCopy.todoTitle, 'todo');
    }
  }

  /// 体重块（F9.3：今日体重 / 上次记录 + 较上次；**不评价**）。
  Future<BriefingItem> _weightItem(String dateKey) async {
    try {
      final entries = await services.weight.list();
      final profile = await services.weight.profile();
      final unit = profile.unit;
      final factor = kWeightUnitFactors[unit] ?? kWeightUnitFactors['kg']!;
      if (entries.isEmpty) {
        return const BriefingItem(
          title: BriefingCopy.weightTitle,
          detail: '还没有体重记录',
          route: 'weight',
        );
      }
      final latest = entries.first;
      final isToday = latest.dateKey == dateKey;
      final valueText =
          '${(latest.grams / factor).toStringAsFixed(1)}${weightUnitLabel(unit)}';
      String? deltaText;
      if (entries.length >= 2) {
        // ⚠️ **先整数克相减**，再按当前显示单位换算为 1 位小数（F9.3）。
        final deltaGrams = entries[0].grams - entries[1].grams;
        final delta = deltaGrams / factor;
        final sign = delta > 0 ? '+' : '';
        deltaText = '$sign${delta.toStringAsFixed(1)}${weightUnitLabel(unit)}';
      }
      return BriefingItem(
        title: BriefingCopy.weightTitle,
        detail: BriefingCopy.weightDetail(
          isToday: isToday,
          dateKey: latest.dateKey,
          valueText: valueText,
          deltaText: deltaText,
        ),
        route: 'weight',
      );
    } on Object {
      return _failed(BriefingCopy.weightTitle, 'weight');
    }
  }

  /// P1-2：本周回顾块（已生成的周摘要原文引用，不再加工、不评价）。
  BriefingItem _weeklyItem(WeeklySummary summary) {
    return BriefingItem(
      title: BriefingCopy.weeklyTitle,
      detail: BriefingCopy.weeklyDetail(summary),
      route: 'memory',
    );
  }

  /// 读失败 → 如实标「读取失败」（**不伪装为 0**）。
  BriefingItem _failed(String title, String route) {
    return BriefingItem(
      title: title,
      detail: BriefingCopy.readFailed,
      route: route,
      state: BriefingBlockState.failed,
    );
  }

  /// 睡眠块（P1-4：昨晚睡眠 / 上次记录 + 较上次；**不评价**）。
  Future<BriefingItem> _sleepItem(String dateKey) async {
    try {
      final repo = services.sleep;
      if (repo == null) {
        throw const ToolReadException('睡眠存储还没接上。');
      }
      final entries = await repo.list();
      if (entries.isEmpty) {
        return const BriefingItem(
          title: BriefingCopy.sleepTitle,
          detail: '还没有睡眠记录',
          route: 'sleep',
        );
      }
      final latest = entries.first;
      final isToday = latest.dateKey == dateKey;
      String? deltaText;
      if (entries.length >= 2) {
        deltaText = sleepFormatChange(entries[0].minutes - entries[1].minutes);
      }
      return BriefingItem(
        title: BriefingCopy.sleepTitle,
        detail: BriefingCopy.sleepDetail(
          isToday: isToday,
          dateKey: latest.dateKey,
          valueText: sleepFormatDuration(latest.minutes),
          rangeText: '${latest.bedtime}–${latest.wakeTime}',
          deltaText: deltaText,
        ),
        route: 'sleep',
      );
    } on Object {
      return _failed(BriefingCopy.sleepTitle, 'sleep');
    }
  }

  /// 运动块（P1-4：今天累计次数 / 分钟 + 连续天数；**不评价**）。
  Future<BriefingItem> _exerciseItem(String dateKey) async {
    try {
      final commands = services.habitsCommands;
      if (commands == null) {
        throw const ToolReadException('习惯存储还没接上。');
      }
      final state = await commands.store.loadState();
      if (HabitsStore.isReadError(state.state)) {
        throw const ToolReadException('习惯数据读不出来。');
      }
      Habit? exercise;
      for (final habit in state.habits) {
        if (habit.kind == 'exercise') {
          exercise = habit;
          break;
        }
      }
      if (exercise == null) {
        return const BriefingItem(
          title: BriefingCopy.exerciseTitle,
          detail: '今天还没运动',
          route: 'habits',
        );
      }
      CheckIn? todayCheckin;
      for (final checkin in state.checkins) {
        if (checkin.habitId == exercise.id && checkin.dateKey == dateKey) {
          todayCheckin = checkin;
          break;
        }
      }
      if (todayCheckin == null) {
        return const BriefingItem(
          title: BriefingCopy.exerciseTitle,
          detail: '今天还没运动',
          route: 'habits',
        );
      }
      final maps = <Map<String, dynamic>>[
        for (final c in state.checkins)
          <String, dynamic>{
            'habitId': c.habitId,
            'dateKey': c.dateKey,
            'updatedAt': c.updatedAt,
          },
      ];
      final streak = habitStreak(exercise.toMap(), maps, dateKey);
      return BriefingItem(
        title: BriefingCopy.exerciseTitle,
        detail: BriefingCopy.exerciseDetail(
          checkedToday: true,
          count: todayCheckin.count ?? 0,
          minutes: todayCheckin.amount ?? 0,
          streak: streak,
        ),
        route: 'habits',
      );
    } on Object {
      return _failed(BriefingCopy.exerciseTitle, 'habits');
    }
  }

  /// 附加块 = 两来源**顺序拼接、各自 try/catch 如实标失败**：
  /// ① 跨域联动（P1-5；无提供方 → 空；抛错 → 「联动提醒」失败块）；
  /// ② 记账闭环待确认账单（PA-0D-gap Q3；无提供方 → 空；抛错 →
  ///    「待确认账单」失败块，与生产实现 `ledgerBudgetBriefingExtras`
  ///    自身的读失败口径同文案）。两来源都缺 → 空列表（与既有六 / 七块
  ///    行为完全一致，附加块机制零侵入）。
  Future<List<BriefingItem>> _extras(String dateKey) async {
    final provider = extrasProvider;
    final ledgerProvider = ledgerBudgetExtrasProvider;
    if (provider == null && ledgerProvider == null) {
      return const <BriefingItem>[];
    }
    final items = <BriefingItem>[];
    if (provider != null) {
      try {
        items.addAll(await provider(dateKey));
      } on Object {
        items.add(_failed('联动提醒', 'cross_domain'));
      }
    }
    if (ledgerProvider != null) {
      try {
        items.addAll(await ledgerProvider(dateKey));
      } on Object {
        items.add(_failed('待确认账单', 'ledger'));
      }
    }
    return items;
  }
}

/// 简报 → **结果卡片**（`CardModule.briefing`；唯一卡片模型）。
CardPayload briefingCard(Briefing briefing) {
  return CardPayload(
    kind: CardKind.query,
    module: CardModule.briefing,
    summary: BriefingCopy.summary(briefing.dateKey),
    statusLabel: '已汇总',
    status: ToolStatus.ok,
    fields: <CardField>[
      for (final item in briefing.items)
        CardField(label: item.title, value: item.detail, numeric: false),
    ],
    // ⚠️ **批 6 / client-notify-b6 · fix-attempt-2（D-B6-05）**：
    //   引导句必须走 **pageHint 通道**才可见 —— 卡片条目在流里**只画卡片、不画
    //   气泡文本**（chat_page：`entry.card != null` → 不渲染 entry.text）
    //   → 只写进 entry.text 的话**设备上零呈现**（走查 TC-B6-101 实测）。
    //   → 与提醒卡 / 落点卡同通道（`result_card` 渲染 `card.pageHint`）。
    pageHint: briefing.guidance,
    actions: const <CardAction>[CardAction(id: 'open_today', label: '查看今天的事项')],
  );
}
