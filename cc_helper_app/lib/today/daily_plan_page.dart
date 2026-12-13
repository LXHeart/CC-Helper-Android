// ============================================================================
// today/daily_plan_page.dart —— 「今日规划」页（P1-A · PA-2A 步骤 8）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//     §3 步骤 8（:62）、§4 测试 8（:77）、§5 纪律 #1 / #2 / #5 / #6 / #7 / #10
//     / #13、§7 验收 #3 / #4 / #5 / #6；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第二章 §3.1（空的一天只在今日页显示一行）、§3.2（标题行 / Top3 勾选 /
//     晚间复盘卡 / 明天继续 / 不用了）、§3.3（空闲 N 的分项展开）、
//     §3.4（顺延只逐条点、连续顺延只如实标天数）、§3.5（排不下与移走项）、
//     §4（只呈现事实、不评价、不催办）；总则「不说谎」。
//
// 【职责】只做**呈现与用户动作入口**：
//   · 草稿（X/Y/Z/N 标题行、Top3 默认勾选、空闲 N 分项、超量提示、件数辅提示、
//     晚间 A/B + 三句话 + 逐条未完成项）全部来自聚合层
//     `agent/daily_ritual.dart` 的 `DailyRitual`（数字与文案由纯计算模块
//     `core_logic/ritual/daily_ritual_logic.dart` 算好）；本文件不重算任何口径。
//   · 写动作只有两类，且都不直碰业务存储：
//       ① 待办 / 日程的确认与顺延 → `LocalDailyRitualBuilder.confirmPlan` /
//          `postponeTodo` / `rescheduleSchedule`（内部只走命令层
//          `TodoCommands` / `ScheduleCommands`）；
//       ② 用户勾选 / 「不用了」/ 晚间复盘数 → agent 层
//          `DailyRitualDraftPort`（内部再走 `DailyPlanStore`：独立键、仅当日
//          有效、不进备份）；本文件不 import、也不 mutate 存储类型。
//   · **打开页面不写任何提醒 / 待办 / 日程**（设计 §4 第 1 条）；只写草稿键。
//
// 【分层】本文件在界面层：
//   · 不 import `package:flutter`（经 `package:material_ui`）；颜色 / 间距 / 圆角
//     一律走 `tokens/app_tokens.dart`，不写裸色值；
//   · 读业务数据只经聚合层（聚合层再经 `RawStore`）；写业务数据只经命令层；
//   · **不 import / 不 mutate 存储类型**（评审 C4）：草稿读 / 写收进 agent 层
//     `DailyRitualDraftPort`（`dailyPlanDraftPortProvider`），页面只拿这个端口；
//     服务包经 `toolServicesProvider` 注入，不自己 `buildPersistedToolServices`。
//     ⚠️ **C4 残余（明确保留，不在本批消除）**：`dailyPlanDraftPortProvider`
//     仍定义在本文件，且本文件仍 import `dailyPlanStoreProvider` 来组装端口。
//     不把 provider 移进 `agent/daily_ritual.dart` 的原因：agent 层目前不依赖
//     `flutter_riverpod`（纯 Dart 可单测）；为这一个 provider 引入 UI 框架依赖
//     会把分层反向拉脏。也不放 `storage/storage_session.dart`：storage 层不能
//     反向 import agent 的 `DailyRitualDraftPort`（成环）。故按评审给出的
//     「或明确记录残余」处理：页面**只用端口、不拿 `DailyPlanStore` 类型**，
//     存储实例只出现在 provider 接线处。
//
// 【草稿与勾选】
//   · 默认勾选 = 当前 Top3（`morning.todo.top3`）；草稿里已有 `selected`（用户
//     今天改过）→ 用草稿里的；
//   · 勾选变化**立即**写回草稿键（`recommended` 同写为当前 Top3）；写失败如实
//     提示「只在当前页面有效」，不谎称已保存；
//   · 一次最多 3 件：已选满再勾第 4 件 → 提示先取消一件（不静默替换，不做
//     「自动把某件挤出去」的用户没要求过的决定）。
//
// 【顺延】
//   · 「明天继续」/「移到明天」都**逐条**调用 `postponeTodo`（明天 = 今天 + 1），
//     没有批量入口（设计 §4 第 4 条）；成功后重读，失败如实回原因。
//   · 「不用了」写进当日草稿键（`dismissed`）：重开页面仍不出现，次日随草稿
//     一起失效（设计 §3.2「关闭本条，不再追问」；评审 C5）。
//
// 【改期】日程「改期到明天」只给非重复、单日、开始日 = 今天的日程（评审
//   C13）；失败文案按码分流（[dailyPlanRescheduleReasonText]）：`ritual_*`
//   → 待办码表（评审 M2 补的人类文案），其余日程码 → 日程码表——不把内部码
//   展示给用户，也不把日程的错误说成「待办」（评审 M5）。
//
// 【晚间「已顺延 N 天」】≥ [kDailyPlanPostponeMarkDays] 天用 `warn` 描边标出；
//   只陈述事实，不出现「尽快 / 别再拖」类催办语（工单 §5 纪律 #7）。
//
// 【不在本文件】草稿怎么算（core_logic/ritual）、何时生成与推送（步骤 5 / 6）、
//   设置页（步骤 7）、今天页入口行与通知深链（本步另两处）。
// ============================================================================

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/daily_ritual.dart'
    show
        DailyRitual,
        DailyRitualCopy,
        DailyRitualDraftPort,
        DailyRitualDraftRead,
        DailyRitualPhase,
        LocalDailyRitualBuilder,
        RitualItemKind,
        RitualPlanItem,
        ritualPickReminderLabel,
        ritualReminderLabel;
import '../chat/chat_controller.dart' show toolServicesProvider;
import '../core_logic/ritual/daily_ritual_logic.dart'
    show
        RitualMorning,
        RitualTodoPick,
        kRitualTopPickCount,
        ritualFreeBreakdownLines,
        ritualOverloadText,
        ritualUnplannedText;
import '../data_center/dc_writes.dart' show scheduleReasonText, todoReasonText;
import '../notify/daily_ritual_trigger.dart' show PrefsDailyRitualFrequency;
import '../settings/settings_store.dart'
    show readDailyRitualSettings, settingsPrefsProvider;
import '../storage/storage_session.dart' show dailyPlanStoreProvider;
import '../tokens/app_tokens.dart';
import '../widgets/round_icon_button.dart';

/// 连续顺延达到多少天时在晚间卡上**标出**（设计 §3.4「≥3 天时标出」）。
///
/// 标出 ≠ 催办：只把同一句事实换个描边（`warn` 色），文案不加任何催促。
const int kDailyPlanPostponeMarkDays = 3;

/// 日程「改期到明天」失败 → 一句人类文案（**不把内部码展示给用户**）。
///
/// 失败可能来自两条路（评审 M5）：
///   · 聚合层自己先拒（`ritual_*`：`ritual_unavailable` 写入通道未接 /
///     `ritual_item_invalid` 结束日算不出次日）→ 走 [todoReasonText]（评审 M2
///     已在那张码表里补了仪式三码的人类文案，对话与页面同一句）；
///   · 命令层 `ScheduleCommands.update` 回码（`schedule_start_date_invalid` /
///     notFound / readFailed / saveFailed / …）→ 走 [scheduleReasonText]：
///     按「日程」说事（不说成「待办」），`schedule_start_date_invalid` 也有
///     日程侧文案，不会从默认分支漏出内部码。
String dailyPlanRescheduleReasonText(String code) {
  if (code.startsWith('ritual_')) return todoReasonText(code);
  return scheduleReasonText(code);
}

// ---------------------------------------------------------------------------
// Provider（页面依赖的注入缝；单测替换时钟 / 直接读草稿键）
// ---------------------------------------------------------------------------

/// 「今日规划」页的时钟（与 `today_page.dart` 的 `scheduleClockProvider` 同款
/// 注入缝：单测固定本地日；生产 = 真实时钟）。
///
/// ⚠️ 草稿存储的「今天」取 `coreNow()`（`StorageService` 逐 store 同源）；
///   单测要把本 Provider 与 `coreNow` 设成同一个固定时刻，否则勾选会因
///   「草稿不属于今天」而写不进去。
final dailyPlanClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 当日草稿读写口（agent 层 `DailyRitualDraftPort`；页面不 import 存储类型、
/// 也不直接 mutate `DailyPlanStore`）。
final dailyPlanDraftPortProvider = Provider<DailyRitualDraftPort>((ref) {
  return DailyRitualDraftPort(ref.read(dailyPlanStoreProvider));
});

/// 仪式草稿生成器（聚合层；只读 + 动作经命令层）。
///
/// 依赖 `settingsPrefsProvider` 的解析结果：设置页改了可用窗口 / 开关后，
/// 本 Provider 重算，下次 `build` 按新窗口算空闲 N（设置写入更新同一份轻偏好，
/// `readDailyRitualSettings` 每次 build 现读）。
final dailyPlanBuilderProvider = FutureProvider<LocalDailyRitualBuilder>((
  Ref ref,
) async {
  final prefs = await ref.watch(settingsPrefsProvider.future);
  return LocalDailyRitualBuilder(
    // 会话服务包经 agent 装配 Provider 注入（不在本页自建）。
    services: ref.read(toolServicesProvider),
    // 页面自身**不消费频控键**（打开页面不等于「已推送」）；这里给的是
    // 真实轻偏好实现，避免未来误用内存假频控。
    frequency: PrefsDailyRitualFrequency(prefs),
    settingsProvider: () => readDailyRitualSettings(prefs),
    clock: ref.read(dailyPlanClockProvider),
  );
});

// ---------------------------------------------------------------------------
// 页面
// ---------------------------------------------------------------------------

/// 「今日规划」页：晨间草稿卡 + 晚间复盘卡。
///
/// 入口：今天页顶部入口行（`today/today_page.dart`）与晨 / 晚通知正文点击
/// （`notify/todo_deep_link.dart` 的 `openDailyPlanPage`，设计 §3.1）。
class DailyPlanPage extends ConsumerStatefulWidget {
  /// 构造页面（无参数：两相位一次算齐，页面自己按本地日取今天）。
  const DailyPlanPage({super.key});

  @override
  ConsumerState<DailyPlanPage> createState() => _DailyPlanPageState();
}

/// 一次装载的结果（晨间 / 晚间草稿 + 当日草稿键）。
typedef _DailyPlanData = ({
  DailyRitual morning,
  DailyRitual evening,
  DailyRitualDraftRead draft,
});

class _DailyPlanPageState extends ConsumerState<DailyPlanPage> {
  /// 装载结果；null = 首次装载未完成。
  _DailyPlanData? _data;

  /// 装载失败（读取异常；草稿 / 域的读失败仍按产物如实标，不走这里）。
  String? _error;

  /// 是否正在装载（含动作后的重读）。
  bool _loading = true;

  /// 用户勾选的 3 件（默认 = Top3；草稿有 `selected` 时以草稿为准）。
  List<RitualPlanItem> _selection = const <RitualPlanItem>[];

  /// 是否展开「空闲怎么算」的两行分项。
  bool _showBreakdown = false;

  /// 本页已点「不用了」的晚间条目（设计 :292：关闭本条、不再追问；写进
  /// 当日草稿键，重开页面仍不出现，次日随草稿失效）。
  final Set<String> _dismissedEvening = <String>{};

  /// 是否有动作在途（逐条顺延 / 确认；防重复点按）。
  bool _busy = false;

  /// 在途动作对应的条目 id（逐个禁用按钮；null = 无）。
  String? _busyId;

  @override
  void initState() {
    super.initState();
    unawaited(_reload(initial: true));
  }

  /// 重新装载（开放页面 / 动作成功后）。[initial] = 首帧前调用，不 setState。
  Future<void> _reload({bool initial = false}) async {
    if (!initial && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final builder = await ref.read(dailyPlanBuilderProvider.future);
      final morning = await builder.build(DailyRitualPhase.morning);
      final evening = await builder.build(DailyRitualPhase.evening);
      final draft = await ref.read(dailyPlanDraftPortProvider).load();
      if (!mounted) return;
      setState(() {
        _data = (morning: morning, evening: evening, draft: draft);
        _selection = _selectionOf(morning, draft);
        _dismissedEvening
          ..clear()
          ..addAll(draft.dismissed);
        _loading = false;
      });
      // 傍晚复盘数 A / B 落草稿（步骤 4：内容 = 推荐 3 件 + 勾选 + 复盘数）。
      // 草稿读不出来 / 数字读失败时不写（不猜、不覆盖坏档）。
      await _persistEveningSnapshot(evening, draft);
    } on Object {
      if (!mounted) return;
      setState(() {
        _error = '今天的规划没能算出来，请重试。';
        _loading = false;
      });
    }
  }

  /// 把晚间复盘数 A / B 写回草稿（只在读得出来且数字都有值时；已有不重写）。
  Future<void> _persistEveningSnapshot(
    DailyRitual evening,
    DailyRitualDraftRead draft,
  ) async {
    if (!draft.readable) return;
    final part = evening.evening;
    if (part == null) return;
    final completed = part.completedCount;
    final dueToday = part.dueTodayCount;
    if (completed == null || dueToday == null) return;
    if (draft.eveningCompleted == completed &&
        draft.eveningDueToday == dueToday) {
      return;
    }
    try {
      await ref
          .read(dailyPlanDraftPortProvider)
          .saveEveningSnapshot(completed: completed, dueToday: dueToday);
    } on Object {
      // 草稿写失败不改已算好的展示（页面不谎称已保存；勾选写失败另有提示）。
    }
  }

  /// 默认勾选：草稿里改过 → 照草稿；否则 = 当前 Top3（设计 §3.2）。
  List<RitualPlanItem> _selectionOf(
    DailyRitual morning,
    DailyRitualDraftRead draft,
  ) {
    final saved = draft.selected;
    if (saved != null) return List<RitualPlanItem>.of(saved);
    final part = morning.morning;
    if (part == null) return const <RitualPlanItem>[];
    return <RitualPlanItem>[
      for (final pick in part.todo.top3)
        RitualPlanItem(
          kind: RitualItemKind.todo,
          id: pick.id,
          title: pick.title,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      appBar: AppBar(
        primary: true,
        automaticallyImplyLeading: false,
        centerTitle: true,
        title: const Text('今日规划'),
        leading: Navigator.of(context).canPop()
            ? RoundIconButton(
                icon: 'back',
                semanticLabel: '返回',
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null,
        actions: <Widget>[
          RoundIconButton(
            icon: 'refresh',
            iconSize: 20,
            semanticLabel: '刷新今日规划',
            onPressed: _loading ? null : _reload,
          ),
        ],
      ),
      body: SafeArea(top: true, bottom: true, child: _body(tokens)),
    );
  }

  Widget _body(AppTokenSet tokens) {
    final error = _error;
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
        child: Row(
          children: <Widget>[
            Expanded(child: Text(error)),
            TextButton(onPressed: _reload, child: const Text('重试')),
          ],
        ),
      );
    }
    final data = _data;
    if (data == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
        child: Text('正在读取…'),
      );
    }
    return ListView(
      key: const Key('daily-plan-list'),
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      children: <Widget>[
        _morningSection(tokens, data.morning),
        ..._scheduleSections(tokens, data.morning),
        _eveningSection(tokens, data.evening),
      ],
    );
  }

  // ── 晨间草稿卡 ──────────────────────────────────────────────────────────

  Widget _morningSection(AppTokenSet tokens, DailyRitual ritual) {
    final part = ritual.morning;
    final children = <Widget>[];
    if (ritual.quiet) {
      // 三域全空（设计 §3.1）：不推，今日页**只显示这一行**（不再画标题行）。
      children.add(
        Text(
          '今天没有待办、日程与习惯',
          key: const ValueKey<String>('daily-plan-quiet'),
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: 1.45,
            color: tokens.color('sub'),
          ),
        ),
      );
      return _section('晨间规划', children);
    }
    children.add(
      Text(
        ritual.title,
        key: const ValueKey<String>('daily-plan-morning-title'),
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          fontWeight: FontWeight.w500,
          height: 1.5,
          color: tokens.color('text'),
        ),
      ),
    );
    if (part != null) {
      final draft = _data?.draft;
      if (draft != null && !draft.readable) {
        // 草稿键读不出来：如实标（勾选可能不保存），仍按推荐给出默认勾选。
        children.add(const SizedBox(height: AppSpacing.sp2));
        children.add(
          Text(
            '今天的草稿读不出来，勾选可能不会保存。',
            key: const ValueKey<String>('daily-plan-draft-read-failed'),
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              height: 1.45,
              color: tokens.color('warn'),
            ),
          ),
        );
      }
      children.addAll(_pickSection(tokens, part));
      children.addAll(_breakdownSection(tokens, part));
      children.addAll(_overloadSection(tokens, part));
      final unplanned = ritualUnplannedText(part);
      if (unplanned.isNotEmpty) {
        children.add(const SizedBox(height: AppSpacing.sp2));
        children.add(
          Text(
            unplanned,
            key: const ValueKey<String>('daily-plan-unplanned'),
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              height: 1.45,
              color: tokens.color('sub'),
            ),
          ),
        );
      }
      children.add(const SizedBox(height: AppSpacing.sp2));
      children.add(
        Text(
          DailyRitualCopy.morningNote,
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: 1.45,
            color: tokens.color('faint'),
          ),
        ),
      );
      children.add(
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const ValueKey<String>('daily-plan-confirm'),
            onPressed: _busy || _selection.isEmpty ? null : _confirm,
            child: const Text(DailyRitualCopy.confirmLabel),
          ),
        ),
      );
    }
    return _section('晨间规划', children);
  }

  /// Top3 勾选区（默认勾选推荐；用户可取消 / 勾选别的候选）。
  List<Widget> _pickSection(AppTokenSet tokens, RitualMorning part) {
    final out = <Widget>[const SizedBox(height: AppSpacing.sp2)];
    if (part.todo.failed) {
      out.add(
        Text(
          '待办${DailyRitualCopy.readFailed}，今天先不勾选 3 件。',
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: 1.45,
            color: tokens.color('sub'),
          ),
        ),
      );
      return out;
    }
    final ranked = part.todo.ranked;
    if (ranked.isEmpty) {
      out.add(
        Text(
          '今天没有到期或逾期的待办。',
          style: TextStyle(
            fontSize: AppFontScale.micro.size,
            height: 1.45,
            color: tokens.color('sub'),
          ),
        ),
      );
    }
    for (final pick in ranked) {
      out.add(
        _pickRow(
          tokens,
          id: pick.id,
          title: pick.title,
          subtitle: _pickSubtitle(pick),
        ),
      );
    }
    // 草稿里有、但已不在今日候选里的件：仍列出（标题快照），可取消勾选。
    final rankedIds = <String>{for (final pick in ranked) pick.id};
    for (final item in _selection) {
      if (rankedIds.contains(item.id)) continue;
      out.add(
        _pickRow(tokens, id: item.id, title: item.title, subtitle: '已不在今日候选里'),
      );
    }
    out.add(
      Text(
        '已选 ${_selection.length} / $kRitualTopPickCount 件',
        key: const ValueKey<String>('daily-plan-selected-count'),
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          height: 1.45,
          color: tokens.color('sub'),
        ),
      ),
    );
    return out;
  }

  /// 一件候选的副行：只陈述事实（逾期 / 到期时刻 / 预估）。
  String _pickSubtitle(RitualTodoPick pick) {
    final when = pick.overdue
        ? '已逾期（${pick.dueISO}）'
        : pick.dueTime != null
        ? '今天到期 ${pick.dueTime}'
        : '今天到期';
    final parts = <String>[
      when,
      if (pick.estimatedMinutes != null) '预估 ${pick.estimatedMinutes} 分钟',
      '提醒：${ritualPickReminderLabel(pick.reminder)}',
    ];
    return parts.join(' · ');
  }

  Widget _pickRow(
    AppTokenSet tokens, {
    required String id,
    required String title,
    required String subtitle,
  }) {
    final checked = _selection.any((RitualPlanItem item) => item.id == id);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Checkbox(
            key: ValueKey<String>('daily-plan-pick-check-$id'),
            value: checked,
            onChanged: (_) => _togglePick(id: id, title: title),
          ),
          Expanded(
            child: InkWell(
              key: ValueKey<String>('daily-plan-pick-$id'),
              onTap: () => _togglePick(id: id, title: title),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                        color: tokens.color('text'),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: AppFontScale.micro.size,
                        height: 1.4,
                        color: tokens.color('sub'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 空闲 N 的分项（两行；展开才出现，设计 §3.3）。
  List<Widget> _breakdownSection(AppTokenSet tokens, RitualMorning part) {
    final out = <Widget>[
      const SizedBox(height: AppSpacing.sp1),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const ValueKey<String>('daily-plan-breakdown-toggle'),
          onPressed: () => setState(() => _showBreakdown = !_showBreakdown),
          child: Text(
            _showBreakdown
                ? '${DailyRitualCopy.freeBreakdownLabel}（收起）'
                : DailyRitualCopy.freeBreakdownLabel,
          ),
        ),
      ),
    ];
    if (!_showBreakdown) return out;
    final lines = ritualFreeBreakdownLines(part);
    for (final (index, line) in lines.indexed) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.sp2,
            bottom: AppSpacing.sp1,
          ),
          child: Text(
            line,
            key: ValueKey<String>('daily-plan-breakdown-$index'),
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              height: 1.45,
              color: tokens.color('sub'),
            ),
          ),
        ),
      );
    }
    return out;
  }

  /// 超量：只呈现事实（排不下 + 具体移走项），逐项给「移到明天」。
  List<Widget> _overloadSection(AppTokenSet tokens, RitualMorning part) {
    final overload = ritualOverloadText(part);
    if (overload.isEmpty) return const <Widget>[];
    final out = <Widget>[
      const SizedBox(height: AppSpacing.sp2),
      Text(
        overload,
        key: const ValueKey<String>('daily-plan-overload'),
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          height: 1.45,
          color: tokens.color('warn'),
        ),
      ),
    ];
    for (final suggestion in part.moveSuggestions) {
      final pick = suggestion.todo;
      out.add(
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: ValueKey<String>('daily-plan-move-${pick.id}'),
            onPressed: _busy ? null : () => _postpone(pick.id, pick.title),
            child: Text('把「${pick.title}」移到明天'),
          ),
        ),
      );
    }
    return out;
  }

  /// 今天的日程（设计 §3.4「日程改期到明天」的用户入口；评审 C6 / T6）。
  ///
  /// 只在日程域读到且今天有事件时出现。**只有**「非重复、单日、开始日 =
  /// 今天」的事件给「改期到明天」（逐条、只走 `ScheduleCommands.update`，
  /// 时刻与 `linkedTodoId` 不变）；重复 / 跨天事件改系列起点或整段都不会让
  /// 今天这一场消失 → 不给按钮，只如实说明（评审 C13）。
  ///
  /// ⚠️ 本批没有「确认日程提醒」的入口：`_confirm` 只确认待办选集，晨间卡
  /// payload 也只有待办 id（评审 C14）。因此这里不承诺「确认后会落日程提醒」，
  /// 只显示当前提醒 + 一句缺口说明。
  List<Widget> _scheduleSections(AppTokenSet tokens, DailyRitual ritual) {
    final part = ritual.morning;
    if (part == null || part.schedule.failed || part.schedule.items.isEmpty) {
      return const <Widget>[];
    }
    final children = <Widget>[
      const SizedBox(height: AppSpacing.sp2),
      Text(
        '「确认今日计划」只落待办提醒；日程提醒不在本页确认。',
        key: const ValueKey<String>('daily-plan-schedule-note'),
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          height: 1.45,
          color: tokens.color('sub'),
        ),
      ),
    ];
    for (final item in part.schedule.items) {
      final reminder = item.reminder == null
          ? '未配置（本页不落日程提醒）'
          : ritualReminderLabel(item.reminder);
      final when = item.allDay
          ? '全天'
          : (item.startMinute == null || item.endMinute == null)
          ? '时刻算不出来'
          : '${_hhmm(item.startMinute!)}–${_hhmm(item.endMinute!)}';
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      item.title,
                      key: ValueKey<String>('daily-plan-schedule-${item.id}'),
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                        color: tokens.color('text'),
                      ),
                    ),
                    Text(
                      '$when · 提醒：$reminder',
                      style: TextStyle(
                        fontSize: AppFontScale.micro.size,
                        height: 1.4,
                        color: tokens.color('sub'),
                      ),
                    ),
                  ],
                ),
              ),
              if (item.reschedulable)
                TextButton(
                  key: ValueKey<String>('daily-plan-reschedule-${item.id}'),
                  onPressed: _busy
                      ? null
                      : () => _reschedule(item.id, item.title),
                  child: Text(_busyId == item.id ? '改期中…' : '改期到明天'),
                )
              else
                Text(
                  '重复或跨天的日程不在这里改期',
                  key: ValueKey<String>(
                    'daily-plan-reschedule-locked-${item.id}',
                  ),
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    color: tokens.color('sub'),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return <Widget>[_section('今天的日程', children)];
  }

  /// 分钟数 → `HH:mm`（日程副行展示用）。
  static String _hhmm(int minute) {
    final h = (minute ~/ 60).toString().padLeft(2, '0');
    final m = (minute % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// 日程改期到明天（只经 `LocalDailyRitualBuilder.rescheduleSchedule`）。
  Future<void> _reschedule(String id, String title) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _busyId = id;
    });
    try {
      final builder = await ref.read(dailyPlanBuilderProvider.future);
      final outcome = await builder.rescheduleSchedule(id);
      if (!mounted) return;
      if (!outcome.ok) {
        // 日程改期有自己的失败来源（命令层日程码 + 聚合层 ritual_* 码）
        // → 按码分流，不让 notFound / readFailed / saveFailed 说成「待办」、
        // 也不让 schedule_start_date_invalid 漏出内部码（评审 M5）。
        _snack(dailyPlanRescheduleReasonText(outcome.reason));
        return;
      }
      _snack('已把「$title」改期到明天。');
      await _reload();
    } on Object {
      if (mounted) _snack('改期没有完成，请重试。');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyId = null;
        });
      }
    }
  }

  // ── 晚间复盘卡 ──────────────────────────────────────────────────────────

  Widget _eveningSection(AppTokenSet tokens, DailyRitual ritual) {
    final part = ritual.evening;
    final children = <Widget>[
      Text(
        ritual.title,
        key: const ValueKey<String>('daily-plan-evening-title'),
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          fontWeight: FontWeight.w500,
          height: 1.5,
          color: tokens.color('text'),
        ),
      ),
    ];
    if (part != null) {
      for (final line in part.factLines) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              line.text,
              key: ValueKey<String>('daily-plan-fact-${line.kind.name}'),
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                height: 1.45,
                color: tokens.color('sub'),
              ),
            ),
          ),
        );
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sp3),
          child: Text(
            '今天到期没完成',
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: FontWeight.w600,
              color: tokens.color('text'),
            ),
          ),
        ),
      );
      final dueItems = part.dueItems;
      final visible = <RitualTodoPick>[
        for (final pick in dueItems)
          if (!_dismissedEvening.contains(pick.id)) pick,
      ];
      if (visible.isEmpty) {
        // 读失败 ≠ 0：待办域读不出来时不能说「今天没有」（设计 :303）。
        // 全部被「不用了」关闭时也不能说「今天没有」（设计 :292 只要求
        // 关闭本条）——如实说都已关闭（评审 C15）。
        final emptyText = part.todoFailed
            ? '待办${DailyRitualCopy.readFailed}，无法列出今天到期项'
            : dueItems.isEmpty
            ? '今天没有到期没完成的待办'
            : '今天到期项都已标「不用了」';
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              emptyText,
              key: const ValueKey<String>('daily-plan-due-empty'),
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                height: 1.45,
                color: tokens.color('sub'),
              ),
            ),
          ),
        );
      }
      for (final pick in visible) {
        children.add(_dueRow(tokens, pick));
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sp2),
          child: Text(
            DailyRitualCopy.eveningNote,
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              height: 1.45,
              color: tokens.color('faint'),
            ),
          ),
        ),
      );
    }
    return _section('晚间复盘', children);
  }

  /// 一条未完成项：名字 + 事实性的「已顺延 N 天」（≥3 标出、不催办）+
  /// 逐条的「明天继续」/「不用了」。
  Widget _dueRow(AppTokenSet tokens, RitualTodoPick pick) {
    final busy = _busy;
    return Container(
      key: ValueKey<String>('daily-plan-due-${pick.id}'),
      padding: const EdgeInsets.only(top: AppSpacing.sp2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '「${pick.title}」',
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: FontWeight.w500,
              height: 1.4,
              color: tokens.color('text'),
            ),
          ),
          if (pick.postponeCount > 0) ...<Widget>[
            const SizedBox(height: 2),
            if (pick.postponeCount >= kDailyPlanPostponeMarkDays)
              Container(
                key: ValueKey<String>('daily-plan-postponed-mark-${pick.id}'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp2,
                  vertical: 1,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: tokens.color('warn')),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '已顺延 ${pick.postponeCount} 天',
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    height: 1.4,
                    color: tokens.color('warn'),
                  ),
                ),
              )
            else
              Text(
                '已顺延 ${pick.postponeCount} 天',
                style: TextStyle(
                  fontSize: AppFontScale.micro.size,
                  height: 1.4,
                  color: tokens.color('sub'),
                ),
              ),
          ],
          Row(
            children: <Widget>[
              TextButton(
                key: ValueKey<String>('daily-plan-continue-${pick.id}'),
                onPressed: busy ? null : () => _postpone(pick.id, pick.title),
                child: Text(_busyId == pick.id ? '顺延中…' : '明天继续'),
              ),
              TextButton(
                key: ValueKey<String>('daily-plan-dismiss-${pick.id}'),
                onPressed: busy ? null : () => _dismissEvening(pick.id),
                child: const Text('不用了'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 动作 ────────────────────────────────────────────────────────────────

  /// 勾选 / 取消一件（最多 3 件；变化立即写草稿键）。
  Future<void> _togglePick({required String id, required String title}) async {
    final exists = _selection.any((RitualPlanItem item) => item.id == id);
    if (!exists && _selection.length >= kRitualTopPickCount) {
      _snack('已选 $kRitualTopPickCount 件，先取消一件再换。');
      return;
    }
    final next = exists
        ? <RitualPlanItem>[
            for (final item in _selection)
              if (item.id != id) item,
          ]
        : <RitualPlanItem>[
            ..._selection,
            RitualPlanItem(kind: RitualItemKind.todo, id: id, title: title),
          ];
    setState(() => _selection = next);
    await _saveSelection(next);
  }

  /// 把勾选写回当日草稿键（`recommended` 同写为当前 Top3）。
  Future<void> _saveSelection(List<RitualPlanItem> next) async {
    final part = _data?.morning.morning;
    if (part == null) return;
    final recommended = <RitualPlanItem>[
      for (final pick in part.todo.top3)
        RitualPlanItem(
          kind: RitualItemKind.todo,
          id: pick.id,
          title: pick.title,
        ),
    ];
    try {
      final result = await ref
          .read(dailyPlanDraftPortProvider)
          .saveSelection(recommended: recommended, selected: next);
      if (!mounted) return;
      if (!result.ok) {
        _snack(
          '草稿没保存成功（${_draftReasonText(result.reason)}），'
          '这次勾选只在当前页面有效。',
        );
      }
    } on Object {
      if (mounted) _snack('草稿没保存成功，这次勾选只在当前页面有效。');
    }
  }

  /// 「确认今日计划」：为勾选的每一件落一条提醒（只经命令层）。
  Future<void> _confirm() async {
    if (_busy || _selection.isEmpty) return;
    setState(() => _busy = true);
    try {
      final builder = await ref.read(dailyPlanBuilderProvider.future);
      final items = <RitualPlanItem>[
        for (final item in _selection)
          RitualPlanItem(
            kind: item.kind,
            id: item.id,
            title: item.title,
            // 透传（当前页面没有改提醒的入口；保留字段，避免以后加了入口
            // 在确认时被这里悄悄抹掉）。
            reminder: item.reminder,
          ),
      ];
      final results = await builder.confirmPlan(items);
      if (!mounted) return;
      final failed = <String>[
        for (final result in results)
          if (!result.outcome.ok) result.outcome.reason,
      ];
      if (failed.isEmpty) {
        // C3：确认结果如实说明最终落下的提醒配置（逐件没改过 = 沿用原配置）。
        final labels = <String>{
          for (final result in results) ritualReminderLabel(result.reminder),
        };
        final note = labels.length == 1 ? '（${labels.single}）' : '';
        _snack('已为 ${results.length} 件落好提醒$note。');
      } else {
        _snack('有 ${failed.length} 件没落上提醒：${todoReasonText(failed.first)}');
      }
      await _reload();
    } on Object {
      if (mounted) _snack('确认没有完成，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 逐条顺延到明天（只经 `LocalDailyRitualBuilder.postponeTodo`）。
  Future<void> _postpone(String id, String title) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _busyId = id;
    });
    try {
      final builder = await ref.read(dailyPlanBuilderProvider.future);
      final outcome = await builder.postponeTodo(id);
      if (!mounted) return;
      if (!outcome.ok) {
        _snack(todoReasonText(outcome.reason));
        return;
      }
      _snack('已把「$title」顺延到明天。');
      await _reload();
    } on Object {
      if (mounted) _snack('顺延没有完成，请重试。');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyId = null;
        });
      }
    }
  }

  /// 「不用了」：关闭本条直至草稿失效（写当日草稿键；次日随草稿一起失效）。
  Future<void> _dismissEvening(String id) async {
    setState(() => _dismissedEvening.add(id));
    try {
      final result = await ref
          .read(dailyPlanDraftPortProvider)
          .saveDismissed(_dismissedEvening);
      if (!mounted) return;
      if (!result.ok) {
        _snack('这条本次先不显示；草稿没保存成功，重开页面可能还会出现。');
        return;
      }
      _snack('已关闭这条，今天不再追问。');
    } on Object {
      if (mounted) {
        _snack('这条本次先不显示；草稿没保存成功，重开页面可能还会出现。');
      }
    }
  }

  /// 草稿写入结果的原因码 → 用户可读文案（`DailyPlanStore.mutate` 的回码）。
  String _draftReasonText(String code) {
    return switch (code) {
      'busy' => '正在整理其它数据',
      'readFailed' => '草稿读不出来',
      'notToday' => '已跨过午夜、草稿不再属于今天',
      'invalidDraft' => '草稿内容不合法',
      _ => '写入失败',
    };
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ── 版式 ────────────────────────────────────────────────────────────────

  /// 分区外壳（与今天页同版心 / 同卡片形态：无描边 r-xl 卡片）。
  Widget _section(String title, List<Widget> children) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            18,
            AppSpacing.sp4,
            AppSpacing.sp2,
          ),
          child: Text(
            title,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: FontWeight.w600,
              letterSpacing: AppFontScale.bodySmall.size * 0.02,
              color: tokens.color('sub'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            0,
            AppSpacing.sp4,
            14,
          ),
          child: Material(
            color: tokens.color('card'),
            borderRadius: BorderRadius.all(tokens.radius('r-xl')),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sp4,
                AppSpacing.sp3,
                AppSpacing.sp4,
                AppSpacing.sp3,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: children,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
