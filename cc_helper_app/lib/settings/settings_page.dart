// ============================================================================
// settings/settings_page.dart —— 设置页（**十四分组**）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2（八分组：智能助手 / 通知 / 瘦了么 /
//         保质期 / 显示 / 语言 / 数据 / 隐私与关于）
//       + docs/design/design-spec.md §3（信息架构顺序、布局模式、各分组内容）
//       + docs/design/redesign-2026-12-06/proposal-c.md §5.3（方向 C 波次：
//         「临期阈值」后新增第九分组「桌面小组件」入口 → 画廊页）
//       + docs/android/architecture/development-plan.md §4 批 3
//       + docs/android/requirements/personal-agent-design-2026-12-10.md 第四章
//         §9-C7「定时任务中心：设置页 + 今日页双入口」（PA-2B 步骤 8 新增
//         「定时任务」组；组数与组顺序的既有钉子随本批更新，见
//         `test/settings/settings_widget_gallery_entry_test.dart`）。
//
// 【分组顺序（design-spec §3.1 定稿 + 方向 C §5.3 增补 + P1-C）】
//   我的 CC → 智能助手 → 定时任务 → 通知 → 跨域联动 → 瘦了么 → 健康 → 保质期 →
//   桌面小组件 → 显示 → 语言 → 数据 → 对话 → 隐私与关于
//
// 【纪律】
//   · **本页不产生任何业务记录**（aux-ui §2）；
//   · 密钥管理与检查位于模型管理页，已有密钥不回显（OV-7 / AUX-AC-01/02）；
//   · 模型管理页提供**备份排除说明**（AF-3：密钥不随系统自动备份迁移）；
//   · 单位切换 = **显示换算不重算**（B1.2/B1.7 / AUX-AC-04）；
//   · 失败**就地报错**，不用成功提示假装（OV-2 / design-spec §3.4）；
//   · 「使用数据」开关**不出现**（OQ-12：不虚设）。
//
// 【D-B3-05 · 就地反馈锚定到触发操作的那一行】
//   批 3 走查发现：成功提示固定渲染在**通知组末尾** → 跨组操作（显示单位 /
//   主题 / 语言…）的反馈落在视口上方，**看不见**。现在反馈由组构建器传入
//   **行锚点**（`组 id.行 id`），渲染在**触发操作的那一行下方** → 反馈与
//   操作在**同一视口**，不滚动也能看见（主题行同路径一并修）。
// ============================================================================

import 'dart:async';

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../app.dart';
import '../brand/brand_personalization_page.dart';
import '../brand/brand_preferences.dart';
import '../island/island_hints_page.dart';
import '../island/island_modules_page.dart';
import '../agent/context_window.dart';
import '../chat/chat_archives_page.dart';
import '../chat/chat_controller.dart';
import '../chat/clear_chat_history.dart';
import '../chat/experience_retention.dart';
import '../chat/start_new_topic.dart';
import '../chat/attachment_cache.dart';
import '../chat/notes_egress_prefs.dart' show notesEgressStoreProvider;
import '../memory/personal_memory_controller.dart'
    show personalMemoriesProvider;
import '../memory/personal_memory_page.dart';
import '../notify/dnd_window.dart' show parseHhMmToMinute;
import '../notify/notify_prefs.dart' show NotifySessionMemory, loadNotifyPrefs;
import '../core_logic/weight/weight_settings_rules.dart'
    show weightValidateHeightCm, weightValidateTargetKg;
import '../storage/backup.dart';
import '../theme/app_theme.dart';
import '../today/schedule_grouping_setting.dart';
import '../today/scheduled_task_center_page.dart'
    show
        ScheduledTaskCenterPage,
        kScheduledTaskCenterBoundaryNote,
        scheduledTaskListProvider;
import '../notify/scheduled_task_engine.dart' show kScheduledTaskTimingNote;
import '../tokens/app_tokens.dart';
import 'auto_backup_controller.dart';
import '../records/record_image_store.dart';
import 'data_ops.dart';
import 'cross_domain_links_page.dart';
import 'health_settings_page.dart';
import 'key_store.dart';
import 'model_pool_page.dart';
import 'background_budget.dart';
import 'background_budget_page.dart';
import 'app_update_rows.dart';
import 'battery_optimization.dart';
import '../notify/todo_alarm_bridge.dart'
    show AlarmReceipt, MethodChannelTodoAlarmBridge;
import 'notification_permission.dart';
import 'note_history_page.dart' show NoteHistorySettingsPage;
import 'record_list_page.dart';
import 'settings_controller.dart';
import 'settings_models.dart';
import 'settings_store.dart'
    show chatContextWindowProvider, settingsPrefsProvider, SettingsPrefKeys;
import 'strict_ui_preferences.dart';
import '../chat/voice_playback_service.dart';
import 'briefing_settings_page.dart';
import 'settings_widgets.dart';
import 'widget_gallery_page.dart';
import 'voice_haptics.dart';
import 'voice_haptics_page.dart';

/// 组内的一行（**带行 id** → 就地反馈的锚点；D-B3-05）。
///
/// ⚠️ 之所以给行编号：设置页的反馈**贴在触发操作的那一行下方**（D-B3-05），
///   锚点 = `组 id.行 id`（组 id 见各组构建器）。
class _Row {
  /// 构造一行。
  const _Row(this.id, this.widget);

  /// 行 id（**组内唯一**；锚点 = `组 id.行 id`）。
  final String id;

  /// 行控件。
  final Widget widget;
}

enum _Section {
  overview('设置', ''),
  notifications('通知与规划', 'calendar'),
  links('跨域联动', 'todo'),
  expiry('物品提醒设置', 'box'),
  display('显示与语言', 'sun'),
  data('数据与备份', 'file'),
  chat('对话历史与上下文', 'note'),
  privacy('隐私与关于', 'shield');

  const _Section(this.title, this.icon);
  final String title;
  final String icon;
}

/// 总览和各设置页共用设置状态与写入逻辑。
class SettingsPage extends ConsumerStatefulWidget {
  /// 构造设置页。
  const SettingsPage({super.key}) : _section = null;

  /// 主导航使用分层总览，独立嵌入时仍可直接展示所有设置项。
  const SettingsPage.overview({super.key}) : _section = _Section.overview;
  const SettingsPage._(this._section);
  final _Section? _section;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage>
    with WidgetsBindingObserver {
  /// 就地反馈的**锚点**（`组 id.行 id`）——反馈贴在**触发操作的那一行下方**
  /// （D-B3-05：跨组操作的反馈必须落在**操作行所在视口**里）。
  String? _feedbackAnchor;

  /// 就地反馈文本（成功说明 / 失败原因；null = 本次没有要显示的反馈）。
  String? _feedbackText;
  String? _errorCode;

  /// 就地反馈是否走危险色（失败原因行；OV-2 不用成功提示假装）。
  bool _feedbackDanger = false;

  /// 本地动作是否在跑（**防重复操作**）。
  bool _busy = false;
  bool _readingBackup = false;

  // 数据组在长列表中，预构建的缓存行不等于用户已经看到了它。
  final GlobalKey _dataGroupKey = GlobalKey();
  bool _dataGroupVisible = false;

  /// **系统通知权限状态**（批 6 / client-notify-b6：三态如实显示）。
  ///
  /// ⚠️ null = **还没读到**（显示「状态未知」，不假装已允许）。
  NotificationPermissionState? _notificationPermission;

  /// **准点提醒授权状态**（批 6 / client-notify-b6：null = 还没读到）。
  bool? _exactAlarmAllowed;
  AlarmReceipt? _lastAlarm;
  Map<String, bool?> _alarmDisplay = const {};

  /// **电池优化白名单状态**（批 P0-3 · 提醒必达：null = 还没读到）。
  bool? _batteryOptimizationIncluded;

  @override
  void initState() {
    super.initState();
    // ⚠️ **批 6 / client-notify-b6**：从系统设置返回时**刷新授权状态**
    //   （AUX-AC-13「返回后授权状态如实更新」）。
    WidgetsBinding.instance.addObserver(this);
    if (widget._section == null || widget._section == _Section.notifications) {
      unawaited(_refreshNotificationStates());
    }
  }

  @override
  void dispose() {
    if (_readingBackup) unawaited(cancelBackupRead());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!mounted) return;
    if (widget._section == null || widget._section == _Section.notifications) {
      unawaited(_refreshNotificationStates());
    }
    // 主会话 2026-12-14 工程处置：到期询问只在设置页打开时提供；不把自动备份
    // 接进 app.dart / 对话 onAppResumed，设置页未打开时不会被询问。
    unawaited(_checkAutomaticBackup());
  }

  bool get _settingsInForeground =>
      mounted &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;

  bool get _dataGroupInView {
    final object = _dataGroupKey.currentContext?.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize) {
      return false;
    }
    final viewport = RenderAbstractViewport.maybeOf(object);
    if (viewport == null) return false;
    final rect = MatrixUtils.transformRect(
      object.getTransformTo(viewport),
      object.paintBounds,
    );
    return rect.overlaps(viewport.paintBounds);
  }

  // 只响应从不可见到可见的切换。布局变化、弹窗关闭或重建都不会反复询问。
  Future<void> _observeDataGroup() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!_settingsInForeground) return;
    final visible = _dataGroupInView;
    if (_dataGroupVisible == visible) return;
    _dataGroupVisible = visible;
    if (visible) await _checkAutomaticBackup();
  }

  Future<void> _checkAutomaticBackup() async {
    if (widget._section != null && widget._section != _Section.data) return;
    if (!_settingsInForeground || _busy) return;
    await ref
        .read(autoBackupControllerProvider.notifier)
        .checkDue(isForeground: () => _settingsInForeground && !_busy);
  }

  Future<void> _backupNow() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(autoBackupControllerProvider.notifier)
          .checkDue(isForeground: () => _settingsInForeground, force: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // 最近一次登记通过独立通道读取，不能阻塞通知权限和电池引导。
  Future<void> _refreshAlarmReceipt() async {
    final receipt = await MethodChannelTodoAlarmBridge().lastScheduleResult();
    if (mounted && receipt != _lastAlarm) setState(() => _lastAlarm = receipt);
  }

  Future<void> _refreshNotificationStates() async {
    unawaited(_refreshAlarmReceipt());
    final permission = await NotificationPermission.readEnabled();
    final exact = await NotificationPermission.canScheduleExact();
    final battery = await BatteryOptimization.readIncluded();
    final alarmDisplay = await NotificationPermission.alarmDisplay();
    if (!mounted) return;
    setState(() {
      _notificationPermission = permission;
      _exactAlarmAllowed = exact;
      _alarmDisplay = alarmDisplay;
      _batteryOptimizationIncluded = switch (battery) {
        BatteryOptimizationState.included => true,
        BatteryOptimizationState.excluded => false,
        BatteryOptimizationState.unknown => null,
      };
    });
    // ⚠️ **批 P0-3 · 提醒必达**：未加入白名单 → **一次性**引导（只展示一次；
    //   读不出来（unknown）不引导，不假装未加入；本次已展示 → 不再叠加第二条，
    //   但**不直接 return**，要把机会留给下面的准点引导）。
    if (battery == BatteryOptimizationState.excluded &&
        !NotifySessionMemory.batteryGuideShown) {
      final prefs = await loadNotifyPrefs();
      final shown = await prefs.hasShownBatteryGuide();
      if (!mounted) return;
      if (!shown) {
        NotifySessionMemory.batteryGuideShown = true;
        await prefs.markBatteryGuideShown();
        if (!mounted) return;
        setState(() {
          _feedbackAnchor = 'notify.batteryOptimization';
          _feedbackDanger = false;
          _feedbackText = BatteryOptimization.guideCopy;
        });
        return;
      }
    }
    // ⚠️ **批 P0-3 · 提醒必达**：未授权准点 → **一次性**引导（只展示一次；
    //   与电池引导同口径：本次已展示电池引导时不再叠加，下一回再说；
    //   `canScheduleExact` 读不出来回 false，与「准时提醒」行现有「去授权」
    //   口径一致，不另立三态）。
    if (exact == false && !NotifySessionMemory.exactAlarmGuideShown) {
      final prefs = await loadNotifyPrefs();
      final shown = await prefs.hasShownExactAlarmGuide();
      if (!mounted || shown) return;
      NotifySessionMemory.exactAlarmGuideShown = true;
      await prefs.markExactAlarmGuideShown();
      if (!mounted) return;
      setState(() {
        _feedbackAnchor = 'notify.exactAlarm';
        _feedbackDanger = false;
        _feedbackText = NotificationPermission.exactAlarmGuideCopy;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final async = ref.watch(settingsProvider);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: SettingsTopBar(
        title: widget._section?.title ?? '设置',
        centerTitle: false,
      ),
      body: SafeArea(
        child: async.when(
          // ⚠️ **批 10 · C09-1**：`_load` 的 catch 返回**带 `loadError` 的 data**
          //   （不抛）→ 旧实现 data 分支不看它，整页照渲染八分组的**默认值**
          //   （密钥「未配置」、阈值「7 天」……其实是读不出来）→ 失败态永远
          //   不可达。现在 **先查 loadError**：非空即渲染 `_buildFailure`
          //   （读不出来就说读不出来，OV-3）。
          data: (SettingsState state) => state.loadError != null
              ? _buildFailure(tokens, message: state.loadError)
              : _buildBody(tokens, state),
          loading: () => _buildLoading(tokens),
          error: (Object error, StackTrace stack) => _buildFailure(tokens),
        ),
      ),
    );
  }

  Widget _sectionRow(_Section section) => SettingsRow(
    title: section.title,
    icon: section.icon,
    onTap: () =>
        Navigator.of(context)
            .push<void>(IslandRoute(builder: (_) => SettingsPage._(section))),
  );

  List<Widget> _groups(AppTokenSet tokens, SettingsState state) =>
      switch (widget._section) {
        _Section.overview => [
          _aiGroup(),
          SettingsGroup(
            title: '提醒',
            children: [
              _sectionRow(_Section.notifications),
              _sectionRow(_Section.expiry),
              _sectionRow(_Section.links),
            ],
          ),
          _scheduledTaskGroup(),
          SettingsGroup(title: '数据', children: [_sectionRow(_Section.data)]),
          _healthGroup(tokens),
          SettingsGroup(title: '我的记忆', children: [_memoryRow()]),
          _personalizationGroup(tokens, state),
          _widgetGroup(),
          SettingsGroup(
            title: '应用设置',
            children: [
              _sectionRow(_Section.display),
              _sectionRow(_Section.chat),
              _sectionRow(_Section.privacy),
            ],
          ),
        ],
        _Section.notifications => [_notifyGroup(tokens, state)],
        _Section.links => [_crossDomainGroup(tokens, state)],
        _Section.expiry => [_expiryGroup(tokens, state)],
        _Section.display => [
          _displayGroup(tokens, state),
          _languageGroup(tokens, state),
        ],
        _Section.data => [_dataGroup(tokens, state)],
        _Section.chat => [_chatGroup(tokens, state)],
        _Section.privacy => [_aboutGroup()],
        null => [
          _aiGroup(),
          _personalizationGroup(tokens, state),
          _scheduledTaskGroup(),
          _notifyGroup(tokens, state),
          _crossDomainGroup(tokens, state),
          _weightGroup(tokens, state),
          _healthGroup(tokens),
          _expiryGroup(tokens, state),
          _widgetGroup(),
          _displayGroup(tokens, state),
          _languageGroup(tokens, state),
          _dataGroup(tokens, state),
          _chatGroup(tokens, state),
          _aboutGroup(),
        ],
      };

  /// 主体（单列分组）。
  Widget _buildBody(AppTokenSet tokens, SettingsState state) {
    final groups = ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp2,
        AppSpacing.sp4,
        AppSpacing.sp8,
      ),
      children: _groups(tokens, state),
    );
    // 首次布局（含大屏直接显示数据组）和滚动落定后再判断，避免列表预加载误弹。
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (event) {
        if (event.depth == 0) unawaited(_observeDataGroup());
        return false;
      },
      child: NotificationListener<ScrollEndNotification>(
        onNotification: (event) {
          if (event.depth == 0) unawaited(_observeDataGroup());
          return false;
        },
        child: groups,
      ),
    );
  }

  Widget _personalizationGroup(AppTokenSet tokens, SettingsState state) {
    final haptic = ref.watch(voiceHapticStrengthProvider);
    void open(Widget page) {
      Navigator.of(context).push<void>(IslandRoute(builder: (_) => page));
    }

    return SettingsGroup(
      title: widget._section == _Section.overview ? '个性化' : '我的 CC',
      children: [
        SettingsRow(
          title: '头像与图标',
          icon: 'image',
          description: '分别更换，也可使用同一张',
          onTap: () => open(const BrandPersonalizationPage()),
        ),
        SettingsRow(
          title: '早报与晚报',
          icon: 'sun',
          description: '播报时间、内容与顺序',
          onTap: () => open(const BriefingSettingsPage()),
        ),
        SettingsRow(
          title: '灵动岛提示',
          icon: 'bell',
          description: '选择轮播内容和提前时间',
          onTap: () => open(const IslandHintsPage()),
        ),
        SettingsRow(
          title: widget._section == _Section.overview ? '模块显示管理' : '模块管理',
          icon: 'widgets',
          description: '管理灵动岛的显示与顺序',
          onTap: () => open(const IslandModulesPage()),
        ),
        SettingsRow(
          title: '显示开发文本工具',
          icon: 'filter',
          description: '关闭后在目录、搜索和收藏中隐藏开发文本工具，保留收藏记录',
          trailing: _switch(
            tokens,
            value: !state.devToolsHidden,
            onChanged: (bool value) => _runAction(
              () =>
                  ref.read(settingsProvider.notifier).setDevToolsHidden(!value),
              anchor: 'personalization.devTools',
            ),
          ),
        ),
        SettingsRow(
          title: '语音震动',
          icon: 'voice',
          description: '长按开始录音时反馈',
          valueText: haptic.when(
            data: (v) => v.label,
            loading: () => '读取中',
            error: (_, _) => '读取失败',
          ),
          onTap: () => open(const VoiceHapticsPage()),
        ),
      ],
    );
  }

  /// 加载态（**加载态 ≠ 空态**；ux-spec 铁律 1）。
  Widget _buildLoading(AppTokenSet tokens) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sp6),
        child: Text(
          '正在读取设置…',
          style: TextStyle(
            fontSize: AppFontScale.body.size,
            color: tokens.color('sub'),
          ),
        ),
      ),
    );
  }

  /// 失败态（**读不出来就说读不出来**；OV-3）。
  Widget _buildFailure(AppTokenSet tokens, {String? message}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sp6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              message ?? '设置读取失败',
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                color: tokens.color('text'),
              ),
            ),
            const SizedBox(height: AppSpacing.sp3),
            TextButton(
              onPressed: () => ref.read(settingsProvider.notifier).reload(),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('blue-d'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  // ── AI 服务 ────────────────────────────────────────────────────────────

  Widget _aiGroup() {
    final pool = ref.watch(visibleModelPoolProvider);
    final model = ref.watch(budgetModelProvider);
    return SettingsGroup(
      title: '智能助手',
      children: <Widget>[
        SettingsRow(
          title: '模型管理',
          icon: 'brain',
          description: '本地模型下载与云端供应商',
          onTap: _busy
              ? null
              : () => Navigator.of(context).push<void>(
                  IslandRoute<void>(builder: (_) => const ModelPoolPage()),
                ),
        ),
        SettingsRow(
          title: 'AI 能力',
          icon: 'spark',
          description: '为每项功能选择模型或关闭',
          valueText: pool.assignments.isEmpty
              ? '未配置'
              : '已选 ${pool.assignments.length} 项',
          onTap: _busy
              ? null
              : () => Navigator.of(context).push<void>(
                  IslandRoute<void>(builder: (_) => const AiCapabilitiesPage()),
                ),
        ),
        SettingsRow(
          title: '模型用量与调用记录',
          icon: 'history',
          description: '查看本次运行使用的模型和处理结果',
          onTap: _busy
              ? null
              : () => Navigator.of(context).push<void>(
                  IslandRoute<void>(builder: (_) => const ModelCallsPage()),
                ),
        ),
        SettingsRow(
          title: '后台思考预算',
          icon: 'wallet',
          description: model == null
              ? '请先为后台思考或主动聊天选择模型'
              : model.localOnly
              ? '设置本机调用次数和免打扰时段'
              : '按后台模型估算每月费用或用量',
          valueText: switch (ref.watch(backgroundBudgetProvider)) {
            AsyncData(:final value) when value.enabled =>
              value.usableFor(model?.assignment, model?.endpoint)
                  ? '已确认'
                  : '需重新确认',
            AsyncData() => '未开启',
            AsyncError() => '读取失败',
            _ => null,
          },
          onTap: _busy
              ? null
              : () => Navigator.of(context).push<void>(
                  IslandRoute<void>(
                    builder: (_) => const BackgroundBudgetPage(),
                  ),
                ),
        ),
        if (widget._section != _Section.overview) _memoryRow(),
      ],
    );
  }

  Widget _memoryRow() {
    final memories = ref.watch(personalMemoriesProvider);
    final memoryRead = memories.asData?.value;
    final memoryCount = memoryRead != null && memoryRead.readable
        ? '${memoryRead.items.length} 条'
        : null;
    return SettingsRow(
      title: widget._section == _Section.overview ? '查看我的记忆' : '个人记忆',
      icon: 'brain',
      description: widget._section == _Section.overview
          ? '查看、编辑、停用或忘记'
          : '查看、修改或忘记；逐条选择是否用于 AI 对话',
      valueText: memoryCount,
      onTap: _busy
          ? null
          : () => Navigator.of(context).push<void>(
              IslandRoute<void>(builder: (_) => const PersonalMemoryPage()),
            ),
    );
  }

  Widget _scheduledTaskGroup() {
    final read = ref.watch(scheduledTaskListProvider).value;
    final count = read != null && read.ok ? read.tasks.length : null;
    final tokens = PineTokens.of(Theme.of(context).brightness);
    return SettingsGroup(
      tokens: tokens,
      title: '定时任务',
      onHelp: _showScheduledTaskHelp,
      children: _rows('scheduledTask', <_Row>[
        _Row(
          'center',
          SettingsRow(
            tokens: tokens,
            title: '定时任务中心',
            icon: 'calendar',
            valueText: count == null ? null : '$count 条',
            onTap: _busy ? null : _openScheduledTaskCenter,
          ),
        ),
      ]),
    );
  }

  void _showScheduledTaskHelp() {
    final tokens = PineTokens.of(Theme.of(context).brightness);
    showDialog<void>(
      context: context,
      barrierColor: tokens.mask('mask'),
      builder: (dialogContext) => AlertDialog(
        backgroundColor: tokens.color('card'),
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          '定时任务说明',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: tokens.color('text'),
          ),
        ),
        contentTextStyle: TextStyle(
          fontSize: 14,
          height: 1.55,
          color: tokens.color('sub'),
        ),
        content: const Text(
          '你可以在任务中心暂停、恢复、编辑或删除任务。任务按本地规则发提醒、建待办或日程，'
          '不调用 AI，与个人记忆分开管理。\n\n'
          '$kScheduledTaskCenterBoundaryNote\n\n'
          '$kScheduledTaskTimingNote',
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: tokens.color('blue'),
              foregroundColor: tokens.color('chart-text'),
            ),
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  /// 打开定时任务中心页；返回后重读任务数（入口行右值不显示过期计数）。
  Future<void> _openScheduledTaskCenter() async {
    await Navigator.of(context).push<void>(
      IslandRoute<void>(builder: (_) => const ScheduledTaskCenterPage()),
    );
    if (!mounted) return;
    ref.invalidate(scheduledTaskListProvider);
  }

  // ── 通知 ──────────────────────────────────────────────────────────────

  /// 通知组（**行 UI 落批 3；行为验收归批 6**）。
  ///
  /// ⚠️ **批 10 · AD-030（AUX-AC-19 裁定=补实现）**：通知组补两行——
  ///   「**待办到期提醒**」总开关（默认开，只管 todo 发布链）；「待办默认
  ///   提醒时机」已随提醒体系改造移除（新建待办固定默认提前 10 分钟）。
  ///   同时把原「到期提醒」行**改标为
  ///   「物品到期提醒」**（语义收窄：该键只控物品扫描链，见
  ///   `alert_orchestrator.dart` 的总开关判定）。
  Widget _notifyGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '通知',
      children: _rows('notify', <_Row>[
        _Row(
          'reminder',
          SettingsRow(
            title: '物品到期提醒',
            icon: 'box',
            description: '关闭后不再推送物品到期提醒与补报（不影响待办提醒）',
            trailing: _switch(
              tokens,
              value: state.notifyEnabled,
              onChanged: (bool value) => _runAction(
                () =>
                    ref.read(settingsProvider.notifier).setNotifyEnabled(value),
                anchor: 'notify.reminder',
              ),
            ),
          ),
        ),
        _Row(
          'todoReminder',
          SettingsRow(
            title: '待办到期提醒',
            icon: 'todo',
            description: '关闭后不再推送待办提醒；重新开启后按当时计划再排',
            trailing: _switch(
              tokens,
              value: state.todoReminderEnabled,
              onChanged: (bool value) => _runAction(
                () => ref
                    .read(settingsProvider.notifier)
                    .setTodoReminderEnabled(value),
                anchor: 'notify.todoReminder',
              ),
            ),
          ),
        ),
        _Row(
          'dndWindow',
          SettingsRow(
            title: '免打扰时段',
            icon: 'moon',
            description: '时段内静默，解除后按下一个扫描窗口送达',
            valueText: '${state.dndStart}–${state.dndEnd}',
            onTap: _busy ? null : () => _editDndWindow(state),
          ),
        ),
        _Row(
          'dnd',
          SettingsRow(
            title: '免打扰开关',
            icon: 'moon',
            description: '开启后按上面的时段静默',
            trailing: _switch(
              tokens,
              value: state.dndEnabled,
              onChanged: (bool value) => _runAction(
                () => ref.read(settingsProvider.notifier).setDndEnabled(value),
                anchor: 'notify.dnd',
              ),
            ),
          ),
        ),
        // ⚠️ **PA-2A 步骤 7 · 每日规划仪式**（晨间规划 + 晚间复盘）：
        //   · 开关默认开；关 = 晨晚**整段跳过**（推送与入口都不出现），
        //     但**不删**已生成的当日草稿（设计 §3.1）；
        //   · 时刻 / 窗口改后经步骤 6 的排程入口按新值重排两条每日任务
        //     （见 `SettingsController.setRitual*` 的 `_rescheduleDailyRitual`）。
        //   ⚠️ anchor 用 `notify.` 前缀：三行都落在本「通知」组内，与
        //     `notify.dnd` 同口径（`组 id.行 id` → 反馈才贴得到本行
        //     下方，D-B3-05）；不新开分组（既有用例钉死组数与组顺序）。
        _Row(
          'ritualEnabled',
          SettingsRow(
            title: '每日规划仪式',
            icon: 'sun',
            description: '关闭后晨间规划与晚间复盘整段跳过；已生成的当日草稿不会被删除',
            trailing: _switch(
              tokens,
              value: state.ritualEnabled,
              onChanged: (bool value) => _runAction(
                () =>
                    ref.read(settingsProvider.notifier).setRitualEnabled(value),
                anchor: 'notify.ritualEnabled',
                successNote: value ? '已开启每日规划仪式。' : '已关闭每日规划仪式。',
              ),
            ),
          ),
        ),
        _Row(
          'ritualPushTime',
          SettingsRow(
            title: '仪式推送时刻',
            icon: 'clock',
            description: '晨间规划与晚间复盘各自的通知时刻；改动后按新时刻重排',
            valueText:
                '${state.ritualMorningPushTime} / ${state.ritualEveningPushTime}',
            onTap: _busy ? null : () => _editRitualPushTimes(state),
          ),
        ),
        _Row(
          'ritualWindow',
          SettingsRow(
            title: '仪式可用窗口',
            icon: 'clock',
            description: '算空闲时间用：日程占用与待办预估都从这段里扣',
            valueText: '${state.ritualWindowStart}–${state.ritualWindowEnd}',
            onTap: _busy ? null : () => _editRitualWindow(state),
          ),
        ),
        _Row(
          'permission',
          SettingsRow(
            title: '系统通知权限',
            icon: 'bell',
            description: '未允许时收不到通知（提醒数据仍照常记录）',
            // ⚠️ **批 6 / client-notify-b6**：状态**如实显示**（三态），
            //   返回设置页时重读（OV-3：读不出来就说读不出来）。
            valueText: _notificationPermission?.label ?? '状态未知',
            onTap: _busy ? null : _openNotificationSettings,
          ),
        ),
        _Row(
          'exactAlarm',
          SettingsRow(
            title: '准时提醒',
            icon: 'alert',
            description: [
              ?_lastAlarm?.label,
              '部分真我手机会显示待办的下次闹钟时间。后台受限时，提醒可能延迟。',
            ].join(' '),
            // ⚠️ **批 6 · S-B6-03**：三态与权限行一致（null = 「状态未知」，
            //   **不假装未授权**；OV-3）。
            valueText: NotificationPermission.exactAlarmLabel(
              _exactAlarmAllowed,
            ),
            onTap: _busy ? null : _openExactAlarmSettings,
          ),
        ),
        for (final key in ['fullScreen', 'overApps'])
          if (_alarmDisplay[key] != null)
            _Row(
              key,
              SettingsRow(
                title: key == 'fullScreen' ? '锁屏闹钟全屏显示' : '使用其他应用时弹出闹钟',
                icon: 'bell',
                description: key == 'fullScreen'
                    ? '允许全屏通知，锁屏或息屏时可以直接关闭闹钟。'
                    : '可选。在系统设置中允许 CC Helper 显示在其他应用上层。未允许时可从通知关闭闹钟。',
                valueText: _alarmDisplay[key]! ? '已允许' : '未允许',
                onTap: _busy
                    ? null
                    : () async {
                        final opened =
                            await NotificationPermission.openAlarmDisplay(
                              overApps: key == 'overApps',
                            );
                        if (!mounted || opened) return;
                        setState(() {
                          _feedbackAnchor = 'notify.$key';
                          _feedbackDanger = true;
                          _feedbackText = '未能打开系统设置，请在应用的特殊权限中查看。';
                        });
                      },
              ),
            ),
        _Row(
          'batteryOptimization',
          SettingsRow(
            title: '电池优化白名单',
            icon: 'shield',
            description: '未加入时系统可能在后台杀掉应用，提醒收不到',
            // ⚠️ **批 P0-3 · 提醒必达**：三态与准时提醒行一致（null = 「状态未知」，
            //   **不假装未加入**；OV-3）。
            valueText: BatteryOptimization.labelOf(
              _batteryOptimizationIncluded,
            ),
            onTap: _busy ? null : _openBatteryOptimizationSettings,
          ),
        ),
      ]),
    );
  }

  /// 组内行 + **就地反馈**（**反馈贴在触发操作的那一行下方**；D-B3-05）。
  ///
  /// · 锚点命中本组某一行 → 紧跟该行（**操作行所在视口内可见**，不滚到别处）；
  /// · 锚点就是本组（组级反馈）→ 落在组末尾；
  /// · 锚点在别的组 → 本组**不显示**（跨组提示的老毛病不许复现）。
  ///
  /// ⚠️ **OBS-B4-01（批 5 · 设置行热区）**：**整行（含上下左右 padding 区）
  ///   是该行唯一的点击目标**（Material 标准 ListTile 式全行热区）→ 点行上沿 /
  ///   点文字以外的横向留白都应触发同一行。
  ///   实测（2026-11-23，client-storage-b5）：`SettingsRow` 的 `InkWell`
  ///   **本就包住整行** → 该契约成立；本批用行为级 widget 用例把它**钉死**
  ///   （`test/settings/settings_row_hitarea_test.dart`），防后续重构把热区
  ///   缩回文字区。
  ///   本批**真修**的一处：组内**行间 1dp 分隔线**原是独立 widget → 不属于
  ///   任何一行的热区 → 「瞄准行上沿」的点击落在分隔线上就**无响应**
  ///   （走查「行上段点击无响应」的机械成因）→ 现在分隔线画在**该行盒顶部
  ///   1dp、在行的 InkWell 内**（`settings_widgets.dart`）→ 点分隔线 = 点
  ///   **下方那一行**（不误触发上一行）；视觉使用 1dp `line-2` 全宽细线。

  ///   ⚠️ **已知残余**：分组卡 `Container(clipBehavior: Clip.antiAlias)`
  ///   → **卡片圆角外**的一小条（每组末行四角，`r-xl` 半径的楔形）不参与
  ///   命中（属**卡形状**，非行本身）；去掉它需要放开组卡的 clip → 会让
  ///   涟漪溢出圆角 → **扭曲视觉** → 本批**如实留档**，不强行改。
  ///   ⚠️ **本方法不改动行的命中结构**（行组件在 `settings_widgets.dart`）；
  ///   锚点提示仍渲染在**触发行下方** → 提示出现后该行**仍是全行可点**。
  List<Widget> _rows(String groupId, List<_Row> rows) {
    final anchor = _feedbackAnchor;
    final text = _feedbackText;
    if (anchor == null || text == null) {
      return rows.map((row) => row.widget).toList();
    }
    final out = <Widget>[];
    var placed = false;
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (anchor == '$groupId.${row.id}') {
        placed = true;
        // SettingsGroup 只能给直接子节点 SettingsRow 注入分隔线；先给锚点行
        // 设置正确的组内位置，再包入反馈 Column，避免非首行反馈期间丢失线条。
        final anchoredRow = row.widget is SettingsRow
            ? (row.widget as SettingsRow).copyWith(topDivider: i > 0)
            : row.widget;
        out.add(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[anchoredRow, _feedbackBlock()],
          ),
        );
        continue;
      }
      out.add(row.widget);
    }
    if (!placed && anchor == groupId) out.add(_feedbackBlock());
    return out;
  }

  /// 就地反馈块（**贴在行下**；失败走危险色，成功给事实说明）。
  ///
  /// ⚠️ **批 P0-3 · 提醒必达**：反馈**可关闭**（点「关闭」清掉本条提示；
  ///   一次性引导本身只出现一次，关掉后不再重现）。
  Widget _feedbackBlock() {
    final note = SettingsNoteText(
      text: _feedbackText ?? '',
      danger: _feedbackDanger,
    );
    final showDetails =
        _feedbackDanger &&
        _errorCode != null &&
        const {'data.export', 'data.import'}.contains(_feedbackAnchor);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: showDetails
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [note, _ErrorDetails(_errorCode!)],
                  )
                : note,
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () {
              if (!mounted) return;
              setState(() {
                _feedbackAnchor = null;
                _feedbackText = null;
                _feedbackDanger = false;
              });
            },
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  /// 免打扰时段（默认 22:00–08:00）。
  Future<void> _editDndWindow(SettingsState state) async {
    final start = await showSettingsTime(
      context,
      title: '免打扰开始',
      initial: state.dndStart,
    );
    if (!mounted || start == null) return;
    final end = await showSettingsTime(
      context,
      title: '免打扰结束',
      initial: state.dndEnd,
    );
    if (!mounted || end == null) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setDndWindow(start, end),
      anchor: 'notify.dndWindow',
      successNote: '免打扰时段已更新。',
    );
  }

  /// 仪式推送时刻（默认 07:30 / 20:00；PA-2A 步骤 7）。
  ///
  /// 晨 / 晚各弹一次时间选择（形态同免打扰时段的两问）；两端都选了才写。
  /// 写成功后由控制器经步骤 6 的排程入口按新时刻重排两条每日任务。
  Future<void> _editRitualPushTimes(SettingsState state) async {
    final morning = await showSettingsTime(
      context,
      title: '晨间规划推送时刻',
      initial: state.ritualMorningPushTime,
    );
    if (!mounted || morning == null) return;
    final evening = await showSettingsTime(
      context,
      title: '晚间复盘推送时刻',
      initial: state.ritualEveningPushTime,
    );
    if (!mounted || evening == null) return;
    await _runAction(
      () => ref
          .read(settingsProvider.notifier)
          .setRitualPushTimes(morning: morning, evening: evening),
      anchor: 'notify.ritualPushTime',
      // ⚠️ 只陈述**已落盘的偏好**：重排是否排上由排程入口如实回码、不在这里
      //   许诺（排程失败不反推设置保存，见控制器 `_rescheduleDailyRitual`）。
      successNote: '推送时刻已改为 $morning / $evening。',
    );
  }

  /// 仪式可用窗口（默认 08:00–22:00；PA-2A 步骤 7）。
  ///
  /// ⚠️ **起点必须早于终点**：窗口是空闲 N 的被减数，倒置 / 空窗口会让 N 恒
  ///   为 0 → 选择结果非法时**就地报错、不写**（OV-5 不猜；不是保存失败）。
  Future<void> _editRitualWindow(SettingsState state) async {
    final start = await showSettingsTime(
      context,
      title: '可用窗口开始',
      initial: state.ritualWindowStart,
    );
    if (!mounted || start == null) return;
    final end = await showSettingsTime(
      context,
      title: '可用窗口结束',
      initial: state.ritualWindowEnd,
    );
    if (!mounted || end == null) return;
    final startMinute = parseHhMmToMinute(start);
    final endMinute = parseHhMmToMinute(end);
    if (startMinute == null || endMinute == null || startMinute >= endMinute) {
      _setError('结束时刻要晚于开始时刻，窗口没有保存。', anchor: 'notify.ritualWindow');
      return;
    }
    await _runAction(
      () => ref
          .read(settingsProvider.notifier)
          .setRitualWindow(start: start, end: end),
      anchor: 'notify.ritualWindow',
      // ⚠️ 同推送时刻：只说「偏好已存」，重排结果不在这里许诺。
      successNote: '可用窗口已改为 $start–$end。',
    );
  }

  /// 去系统通知设置。
  ///
  /// ⚠️ **D-B6-07 · 同族核对结论**：插件 `openAppNotificationSettings` 的返回 bool =
  /// **导航成败**（`resolveActivity` 为空 / 抛错才 false；成功 `startActivity` 即 true）
  /// → **不是** D-B6-05 那类语义错位 → 原文案「已跳到系统通知设置。」/「没能跳到…」
  /// **如实**，保留。
  Future<void> _openNotificationSettings() async {
    final opened = await ref
        .read(notificationActionsProvider)
        .openNotificationSettings();
    if (!mounted) return;
    setState(() {
      _feedbackAnchor = 'notify.permission';
      _feedbackDanger = !opened;
      _feedbackText = opened
          ? '已跳到系统通知设置。'
          : '没能跳到系统通知设置。请手动到「设置 → 应用 → CC → 通知」里打开。';
    });
  }

  /// 去系统「闹钟和提醒」特殊权限页（AUX-AC-13）。
  ///
  /// ⚠️ **批 6 / client-notify-b6 · fix-attempt-2 · D-B6-07**：插件回的 bool 是
  ///   **返回时的授权现状**（不是导航成败）→ **三态如实**（granted /
  ///   returnedWithoutGrant / failed）→ 文案按态给：
  ///   · granted → 已授权准点提醒；
  ///   · **回来了但没授权（导航成功 · 最常见）→ 中性如实说明，不说「跳不过去」、
  ///     也不走危险色**（OV-2：只有失败才用失败样式）；
  ///   · failed（真跳不动）→ 手动路径说明 + 危险色。
  Future<void> _openExactAlarmSettings() async {
    final result = await ref
        .read(notificationActionsProvider)
        .requestExactAlarmsPermission();
    if (!mounted) return;
    final feedback = NotificationPermission.exactAlarmFeedback(result);
    setState(() {
      _feedbackAnchor = 'notify.exactAlarm';
      _feedbackDanger = feedback.danger;
      _feedbackText = feedback.text;
    });
    // ⚠️ **批 6 / client-notify-b6**：返回后**重读授权状态**（如实更新）。
    await _refreshNotificationStates();
  }

  /// 去系统「电池优化」列表页（批 P0-3 · 提醒必达）。
  ///
  /// ⚠️ 跳过去由用户在列表里自行改（**不直接索权**）；跳不动 → 手动路径
  ///   说明 + 危险色（OV-2：失败才用失败样式）；返回后**重读白名单状态**。
  Future<void> _openBatteryOptimizationSettings() async {
    final opened = await BatteryOptimization.openSettings();
    if (!mounted) return;
    setState(() {
      _feedbackAnchor = 'notify.batteryOptimization';
      _feedbackDanger = !opened;
      _feedbackText = opened
          ? '已跳到系统设置。在列表里找到「CC」，改成「不优化」。'
          : BatteryOptimization.manualPathHint;
    });
    // 返回后重读授权状态（如实更新）。
    await _refreshNotificationStates();
  }

  // ── 瘦了么 ────────────────────────────────────────────────────────────

  /// 瘦了么组（**显示单位 = 换算不重算**）。
  // ── 跨域联动（P1-5）─────────────────────────────────────────────────

  /// 跨域联动组（**三条规则各一个开关 + 联动记录入口**）。
  ///
  /// ⚠️ 开关关 = 该条联动**整段跳过**（不生成建议、不进简报、不留记录）；
  ///   联动一律「建议 + 用户确认」，**不静默写库**。
  Widget _crossDomainGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '跨域联动',
      children: _rows('crossDomain', <_Row>[
        _Row(
          'linkExpiryTodo',
          SettingsRow(
            title: '物品到期 → 待办建议',
            icon: 'box',
            description: '物品 3 天内到期时给一条待办建议，点确认后才记待办',
            trailing: _switch(
              tokens,
              value: state.linkExpiryTodo,
              onChanged: (bool value) => _runAction(
                () => ref
                    .read(settingsProvider.notifier)
                    .setLinkExpiryTodo(value),
                anchor: 'crossDomain.linkExpiryTodo',
              ),
            ),
          ),
        ),
        _Row(
          'linkOverdueBriefing',
          SettingsRow(
            title: '待办逾期 → 简报置顶',
            icon: 'todo',
            description: '逾期的待办在次日简报里置顶提醒',
            trailing: _switch(
              tokens,
              value: state.linkOverdueBriefing,
              onChanged: (bool value) => _runAction(
                () => ref
                    .read(settingsProvider.notifier)
                    .setLinkOverdueBriefing(value),
                anchor: 'crossDomain.linkOverdueBriefing',
              ),
            ),
          ),
        ),
        _Row(
          'linkHabitBreak',
          SettingsRow(
            title: '习惯中断 → 简报提示',
            icon: 'sun',
            description: '习惯连续 3 天没打卡时，简报给一条事实提示（不评价）',
            trailing: _switch(
              tokens,
              value: state.linkHabitBreak,
              onChanged: (bool value) => _runAction(
                () => ref
                    .read(settingsProvider.notifier)
                    .setLinkHabitBreak(value),
                anchor: 'crossDomain.linkHabitBreak',
              ),
            ),
          ),
        ),
        _Row(
          'linkRecords',
          SettingsRow(
            title: '联动记录',
            icon: 'todo',
            description: '查看建议、已确认与已撤销的联动记录；已确认的待办可一键撤销',
            valueText: '查看记录',
            onTap: _busy
                ? null
                : () => Navigator.of(context).push<void>(
                    IslandRoute<void>(
                      builder: (_) => const CrossDomainLinksPage(),
                    ),
                  ),
          ),
        ),
      ]),
    );
  }

  Widget _weightGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '瘦了么',
      children: _rows('weight', <_Row>[
        _Row(
          'unit',
          SettingsRow(
            title: '显示单位',
            icon: 'scale',
            description: '历史记录不重算，按新单位换算显示',
            valueText: weightUnitLabel(state.weightUnit),
            onTap: _busy ? null : () => _editWeightUnit(state),
          ),
        ),
        _Row(
          'height',
          SettingsRow(
            title: '身高',
            icon: 'user',
            valueText: state.heightCm == null
                ? '未设置'
                : '${state.heightCm!.toStringAsFixed(0)} 厘米',
            onTap: _busy ? null : () => _editHeight(state),
          ),
        ),
        _Row(
          'targetWeight',
          SettingsRow(
            title: '目标体重',
            icon: 'chart',
            valueText: state.targetWeightKg == null
                ? '未设置'
                : '${state.targetWeightKg!.toStringAsFixed(1)} 公斤',
            onTap: _busy ? null : () => _editTargetWeight(state),
          ),
        ),
        _Row(
          'targetDate',
          SettingsRow(
            title: '目标日期',
            icon: 'calendar',
            valueText: state.targetDate ?? '未设置',
            onTap: _busy ? null : () => _editTargetDate(state),
          ),
        ),
      ]),
    );
  }

  Widget _healthGroup(AppTokenSet tokens) {
    return SettingsGroup(
      title: '健康',
      children: <Widget>[
        SettingsRow(
          title: '健康记录与设备',
          icon: 'scale',
          description: '体重、睡眠与手表和手环的同步状态',
          onTap: () => Navigator.of(context).push<void>(
            IslandRoute<void>(
              builder: (_) => Consumer(
                builder: (context, ref, _) {
                  final state = ref.watch(settingsProvider).value;
                  return HealthSettingsPage(
                    controls: state == null
                        ? null
                        : _weightGroup(
                            AppTokens.of(Theme.of(context).brightness),
                            state,
                          ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 显示单位（AUX-AC-04）。
  Future<void> _editWeightUnit(SettingsState state) async {
    final picked = await showSettingsChoice<String>(
      context,
      title: '显示单位',
      description: '只改显示口径，已记录的数据不重算。',
      options: kWeightUnitOptions,
      selected: state.weightUnit,
      labelOf: weightUnitLabel,
    );
    if (!mounted || picked == null || picked == state.weightUnit) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setWeightUnit(picked),
      anchor: 'weight.unit',
      successNote: '显示单位已切换为${weightUnitLabel(picked)}（历史记录未重算）。',
    );
  }

  /// 身高。
  Future<void> _editHeight(SettingsState state) async {
    final entered = await showSettingsTextInput(
      context,
      title: '身高',
      description: '填厘米；留空表示不设。',
      label: '厘米',
      initialValue: state.heightCm?.toStringAsFixed(0) ?? '',
    );
    if (!mounted || entered == null) return;
    if (entered.isEmpty) {
      await _runAction(
        () => ref.read(settingsProvider.notifier).setHeightCm(null),
        anchor: 'weight.height',
        successNote: '身高已清除。',
      );
      return;
    }
    final value = double.tryParse(entered);
    // ⚠️ **批 10 · B07-2**：身高校验与 `weight.settings` 工具**同源同错**
    //   （core_logic/weight/weight_settings_rules.dart：50–250 整数厘米闭集
    //   + 同一句失败文案）。旧实现只拒「null 或 ≤0」→ 0.5 / 123.4 / 300 厘米
    //   都能存进来，还会进 BMI 计算产出荒谬结果。
    final check = weightValidateHeightCm(value);
    if (check['ok'] != true) {
      _setError(check['error']! as String, anchor: 'weight.height');
      return;
    }
    final heightCm = (check['heightCm']! as int).toDouble();
    await _runAction(
      () => ref.read(settingsProvider.notifier).setHeightCm(heightCm),
      anchor: 'weight.height',
      successNote: '身高已保存。',
    );
  }

  /// 目标体重。
  Future<void> _editTargetWeight(SettingsState state) async {
    final entered = await showSettingsTextInput(
      context,
      title: '目标体重',
      description: '填公斤；留空表示不设。',
      label: '公斤',
      initialValue: state.targetWeightKg?.toStringAsFixed(1) ?? '',
    );
    if (!mounted || entered == null) return;
    if (entered.isEmpty) {
      await _runAction(
        () => ref.read(settingsProvider.notifier).setTargetWeightKg(null),
        anchor: 'weight.targetWeight',
        successNote: '目标体重已清除。',
      );
      return;
    }
    final value = double.tryParse(entered);
    // ⚠️ **批 10 · B07-2**：目标体重同源校验（10.0–500.0 公斤闭集 + 工具同句
    //   文案）。⚠️ 存储口径**沿用既有 0.1kg 粒度**（`saveProfile` →
    //   `weightNormSettings` 取到克后由记录层按 0.1kg 显示；不扩大本次范围）。
    final check = weightValidateTargetKg(value);
    if (check['ok'] != true) {
      _setError(check['error']! as String, anchor: 'weight.targetWeight');
      return;
    }
    // 与工具同口径：闭集已先拒绝越界值 → 这里只按 0.1kg 粒度落到存储。
    final grams =
        ((check['grams']! as int) / kSettingsTargetWeightPrecisionG).round() *
        kSettingsTargetWeightPrecisionG;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setTargetWeightKg(grams / 1000),
      anchor: 'weight.targetWeight',
      successNote: '目标体重已保存。',
    );
  }

  /// 目标日期。
  Future<void> _editTargetDate(SettingsState state) async {
    final picked = await showSettingsDate(context, initial: state.targetDate);
    if (!mounted || picked == null) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setTargetDate(picked),
      anchor: 'weight.targetDate',
      successNote: '目标日期已保存。',
    );
  }

  // ── 保质期 ────────────────────────────────────────────────────────────

  /// 保质期组（**临期阈值 3/7/15/30** + **到期巡检提醒**，两套提前天数并列）。
  Widget _expiryGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '保质期',
      children: _rows('expiry', <_Row>[
        _Row(
          'threshold',
          SettingsRow(
            title: '临期阈值',
            icon: 'box',
            description: '剩余天数不超过这个数就算「即将到期」',
            valueText: '${state.threshold} 天',
            onTap: _busy ? null : () => _editThreshold(state),
          ),
        ),
        _Row(
          'checkAhead',
          SettingsRow(
            title: '到期巡检提醒',
            icon: 'bell',
            description:
                '每天首次打开 APP 时检查一次，有提前天数内到期的物品就提醒一次；'
                '与临期阈值提醒各自独立，不随备份迁移',
            valueText: '${state.expiryCheckAheadDays} 天',
            onTap: _busy ? null : () => _editExpiryCheckAhead(state),
          ),
        ),
      ]),
    );
  }

  /// 临期阈值。
  Future<void> _editThreshold(SettingsState state) async {
    final picked = await showSettingsChoice<int>(
      context,
      title: '临期阈值',
      options: kExpiryThresholdOptions,
      selected: state.threshold,
      labelOf: (int days) => '$days 天',
    );
    if (!mounted || picked == null || picked == state.threshold) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setThreshold(picked),
      anchor: 'expiry.threshold',
      successNote: '临期阈值已改为 $picked 天。',
    );
  }

  /// 到期巡检提醒（PA-2B 步骤 9：提前 N 天，默认 3；轻偏好键）。
  ///
  /// ⚠️ 与上面的临期阈值是**两套独立的提前天数**（副文案已如实说明）：
  ///   既有临期提醒链（`alert_orchestrator` 分档）原样不动。
  Future<void> _editExpiryCheckAhead(SettingsState state) async {
    final picked = await showSettingsChoice<int>(
      context,
      title: '到期巡检提醒',
      options: kExpiryCheckAheadOptions,
      selected: state.expiryCheckAheadDays,
      labelOf: (int days) => '$days 天',
    );
    if (!mounted || picked == null || picked == state.expiryCheckAheadDays) {
      return;
    }
    await _runAction(
      () => ref.read(settingsProvider.notifier).setExpiryCheckAheadDays(picked),
      anchor: 'expiry.checkAhead',
      successNote: '到期巡检提醒已改为提前 $picked 天。',
    );
  }

  // ── 桌面小组件 ────────────────────────────────────────────────────────

  /// 桌面小组件组（位于保质期与显示之间，方向 C · 提案 §5.3）。
  ///
  /// ⚠️ 原型 `.grp` 无组标题（shots-settings.js:27 单行独立卡）→ 本组
  ///   `title: null` 直出无标题白卡，行值取 [kWidgetGalleryItems] 的实际条数，
  ///   与隐私口径行「桌面小组件与通知可见性」
  ///   （[_aboutGroup]）**并存不互替**——那行讲锁屏可见性，本行进画廊。
  Widget _widgetGroup() {
    return SettingsGroup(
      children: <Widget>[
        SettingsRow(
          title: '桌面小组件',
          icon: 'widgets',
          valueText: '${kWidgetGalleryItems.length} 个',
          onTap: _busy
              ? null
              : () => Navigator.of(context).push<void>(
                  IslandRoute<void>(builder: (_) => const WidgetGalleryPage()),
                ),
        ),
      ],
    );
  }

  // ── 显示 ──────────────────────────────────────────────────────────────

  /// 显示组（**主题三档**；批 4 落完整状态机与持久化；另含「日常安排分组」行）。
  Widget _displayGroup(AppTokenSet tokens, SettingsState state) {
    final mode = ref.watch(appThemeModeProvider);
    return SettingsGroup(
      title: '显示',
      children: _rows('display', <_Row>[
        _Row(
          'theme',
          SettingsRow(
            title: '主题',
            icon: 'sun',
            description: '跟随系统时随系统深浅色自动切换',
            valueText: _themeLabel(mode),
            onTap: _busy ? null : () => _editTheme(mode),
          ),
        ),
        _Row(
          'schedule-grouping',
          ScheduleGroupingSetting(enabled: !_busy, topDivider: true),
        ),
        _Row(
          'conflictBuffer',
          SettingsRow(
            title: '冲突判定缓冲',
            icon: 'clock',
            description: '今天页时间轴判定两段时间冲突时，两侧各留出的缓冲分钟数',
            valueText: '${state.todayConflictBufferMinutes} 分钟',
            onTap: _busy ? null : () => _editConflictBuffer(state),
          ),
        ),
      ]),
    );
  }

  /// 主题档位文案（**单一实现**在 `app_theme.dart` 的 `appThemeModeLabel`，
  /// 入口页也要显示同一句 → 不在此处另抄一份）。
  String _themeLabel(AppThemeMode mode) => appThemeModeLabel(mode);

  /// 冲突判定缓冲（默认 0 分钟；可配 15 分钟）。
  Future<void> _editConflictBuffer(SettingsState state) async {
    final picked = await showSettingsChoice<int>(
      context,
      title: '冲突判定缓冲',
      description: '两段时间相隔不超过缓冲分钟数就算冲突；默认 0 分钟。',
      options: kTodayConflictBufferOptions,
      selected: state.todayConflictBufferMinutes,
      labelOf: (int minutes) => '$minutes 分钟',
    );
    if (!mounted ||
        picked == null ||
        picked == state.todayConflictBufferMinutes) {
      return;
    }
    await _runAction(
      () => ref
          .read(settingsProvider.notifier)
          .setTodayConflictBufferMinutes(picked),
      anchor: 'display.conflictBuffer',
      successNote: '冲突判定缓冲已改为 $picked 分钟。',
    );
  }

  /// 主题三档（**选中即生效**；design-spec §3.3）。
  ///
  /// ⚠️ **即时生效**（AUX-AC-16）：`setMode` 同步改状态 → `MaterialApp` 立刻
  ///   按新档重绘（不重启、不退出重进）；档位同时落**轻偏好独立键**
  ///   → 重启后保持（AUX-AC-18）。
  /// ⚠️ 提示**贴在主题行下方**（D-B3-05）：不落到别的组去。
  Future<void> _editTheme(AppThemeMode mode) async {
    final picked = await showSettingsChoice<AppThemeMode>(
      context,
      title: '主题',
      options: AppThemeMode.values,
      selected: mode,
      labelOf: _themeLabel,
    );
    if (!mounted || picked == null || picked == mode) return;
    await ref.read(appThemeModeProvider.notifier).setMode(picked);
    if (!mounted) return;
    setState(() {
      _feedbackAnchor = 'display.theme';
      _feedbackDanger = false;
      _feedbackText = '主题已切到${_themeLabel(picked)}。';
    });
  }

  // ── 语言 ──────────────────────────────────────────────────────────────

  /// 语言组（**界面语言**；对话语言跟随界面语言，OQ-05）。
  Widget _languageGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '语言',
      children: _rows('language', <_Row>[
        _Row(
          'interface',
          SettingsRow(
            title: '界面语言',
            icon: 'globe',
            description: '对话语言跟随界面语言；会话里临时换语言只对当次有效',
            valueText: state.language.label,
            onTap: _busy ? null : () => _editLanguage(state),
          ),
        ),
      ]),
    );
  }

  /// 界面语言。
  Future<void> _editLanguage(SettingsState state) async {
    final picked = await showSettingsChoice<InterfaceLanguage>(
      context,
      title: '界面语言',
      options: InterfaceLanguage.values,
      selected: state.language,
      labelOf: (InterfaceLanguage language) => language.label,
    );
    if (!mounted || picked == null || picked == state.language) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setLanguage(picked),
      anchor: 'language.interface',
      successNote: '界面语言已切换。',
    );
  }

  // ── 数据 ──────────────────────────────────────────────────────────────
  static const _restoreModelNote = '模型、分配和密钥沿用本机设置，请在 AI 能力中核对。导入的后台预算需重新确认。';
  static const _restoreWarning = '恢复将覆盖下列对应数据。写入前自动保存回滚快照，失败时用它还原。';

  /// 数据组（**导出 + 恢复 + 自动备份 + 每条笔记标签上限 + 模块级清空九行 + 清空对话历史 +
  ///   清空全部**）。
  ///
  /// ⚠️ **AUX-AC-14 口径更新（胶囊输入栏 M8）**：「清空对话历史」入口**从对话
  ///   顶栏溢出菜单迁到本组**（对话页去顶栏后原入口不可达）。清空对话仍是
  ///   **独立动作**，清理当前对话、归档话题及附件缓存。
  /// ⚠️ 清空笔记 / 清空习惯走 S1 的 `ModuleKey.notes / habits` 分派
  ///   （习惯清空**含全部打卡**，HABIT-AC-05；AUX-AC-21 候选口径）。
  ///   ⚠️ P1-1：日程清空走 `ModuleKey.schedule` 分派（独立键整键清空；
  ///   关联待办不级联删除）。
  ///   ⚠️ P1-3：清空预算与订阅走 `ModuleKey.ledgerBudget` 分派（独立键
  ///   整键清空；**账目记录本身不动**）。
  Widget _dataGroup(AppTokenSet tokens, SettingsState state) {
    final autoBackup = ref.watch(autoBackupControllerProvider);
    final settings = autoBackup?.temporarySettings == null ? null : autoBackup;
    final canCheck =
        autoBackup == null || autoBackup.due || autoBackup.count == null;
    return SettingsGroup(
      key: _dataGroupKey,
      title: '数据',
      note: '清空都不可撤销，会先请你确认；取消则什么都不改。',
      children: _rows('data', <_Row>[
        _Row(
          'export',
          SettingsRow(
            title: '导出数据',
            icon: 'down',
            // ⚠️ **P0-5**：对话历史已进备份（`chat`；最近 500 条、
            //   约 512KB 以内；正文和附件信息限量，图片单独打包，不含密钥）→
            //   行描述与通道 sheet 同口径写明。
            // ⚠️ **P1-1**：日程已进备份（九类业务数据）；**P1-4**：睡眠已进备份；
            //   **P1-3**：预算与订阅已进备份（`ledgerBudget` 独立键）。
            description:
                'JSON 含业务数据、应用设置、个人记忆、偏好与对话历史（最近 500 条，文字和附件信息约 512KB 以内）。记录和对话图片另计，备份不含密钥。'
                '联动记录已包含在内。',
            valueText: '导出',
            onTap: _busy ? null : _exportBackup,
          ),
        ),
        _Row(
          'import',
          SettingsRow(
            title: '导入备份恢复',
            icon: 'file',
            description: _restoreWarning,
            valueText: _readingBackup ? '取消读取' : '选文件',
            onTap: _readingBackup ? cancelBackupRead : _busy ? null : _importBackup,
          ),
        ),
        _Row(
          'autoBackup',
          SettingsRow(
            title: '自动备份',
            icon: 'refresh',
            description: _autoBackupDescription(autoBackup),
            danger: autoBackup?.failure != null || autoBackup?.cleanupPending == true || (autoBackup?.invalidCount ?? 0) > 0,
            showChevron: canCheck,
            onTap: !_busy && canCheck ? _checkAutomaticBackup : null,
          ),
        ),
        if (autoBackup?.cleanupPending == true)
          _Row(
            'pruneBackups',
            SettingsRow(
              title: '清理多余备份',
              icon: 'refresh',
              description: '仅保留最近 ${autoBackup!.keep} 份，删除更早的备份，不生成新备份。',
              onTap: _busy ? null : () => ref
                  .read(autoBackupControllerProvider.notifier)
                  .retryCleanup(isForeground: () => _settingsInForeground),
            ),
          ),
        _Row(
          'backupNow',
          SettingsRow(
            title: '立即备份',
            icon: 'file',
            description: '保存到本机应用目录，按保留份数轮换。',
            onTap: _busy ? null : _backupNow,
          ),
        ),
        _Row(
          'autoBackupCycle',
          SettingsRow(
            title: '自动备份周期',
            icon: 'calendar',
            description: settings?.temporarySettings == true
                ? '设置存储不可用，周期和保留份数仅本次运行有效。'
                : '默认每 7 天一次，到期后打开应用时自动备份。',
            valueText: settings?.cycle.label,
            onTap: _busy || settings == null
                ? null
                : () => _editAutoBackupSetting<AutoBackupCycle>(
                    title: '自动备份周期',
                    anchor: 'data.autoBackupCycle',
                    selected: settings.cycle,
                    options: AutoBackupCycle.options,
                    labelOf: (cycle) => cycle.label,
                    save: ref
                        .read(autoBackupControllerProvider.notifier)
                        .setCycle,
                  ),
          ),
        ),
        _Row(
          'autoBackupRetention',
          SettingsRow(
            title: '保留份数',
            icon: 'file',
            description: '下次备份时自动清理超出份数的旧备份。',
            valueText: settings == null ? null : '${settings.keep} 份',
            onTap: _busy || settings == null
                ? null
                : () => _editAutoBackupSetting<int>(
                    title: '保留份数',
                    anchor: 'data.autoBackupRetention',
                    selected: settings.keep,
                    options: AutoBackupStatus.retentionOptions,
                    labelOf: (count) => '$count 份',
                    save: ref
                        .read(autoBackupControllerProvider.notifier)
                        .setRetentionCount,
                  ),
          ),
        ),
        // ⚠️ **PA-0B-gap · Q2**（设计 2.10 Q2 拍板「上限由用户在设置里自选，
        //   默认 3 个」）：每条笔记标签上限做成设置项，**落在既有「数据」组内**
        //   （分组顺序见 `settings_widget_gallery_entry_test`）。上限存于
        //   SharedPreferences，独立于应用内导出的 24 键。
        _Row(
          'recordList',
          SettingsRow(
            title: '列表显示',
            icon: 'list',
            description: '八类记录列表共用的每页行数与分页开关，默认每页 10 条',
            valueText:
                '${state.recordListSettings.rowsPerPage} 条 · '
                '${state.recordListSettings.paginated ? '分页' : '不分页'}',
            onTap: _busy
                ? null
                : () => Navigator.of(context).push<void>(
                    IslandRoute<void>(
                      builder: (BuildContext context) => const RecordListPage(),
                    ),
                  ),
          ),
        ),
        _Row(
          'noteMaxTags',
          SettingsRow(
            title: '每条笔记标签上限',
            icon: 'tag',
            description: '此上限不随备份迁移，未设置时为 3 个',
            valueText: '${state.noteMaxTags} 个',
            onTap: _busy ? null : () => _editNoteMaxTags(state),
          ),
        ),
        _Row(
          'noteHistory',
          SettingsRow(
            title: '笔记操作记录',
            icon: 'file',
            description: '修改前完整内容 · 默认保留 10 条',
            valueText: '${state.noteHistoryLimit} 条',
            onTap: _busy
                ? null
                : () => Navigator.of(context).push<void>(
                    IslandRoute<void>(
                      builder: (BuildContext context) =>
                          const NoteHistorySettingsPage(),
                    ),
                  ),
          ),
        ),
        if (widget._section == _Section.data)
          const _Row(
            'businessLabel',
            Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Text('清除业务数据'),
            ),
          ),
        _Row(
          'clearLedger',
          SettingsRow(
            title: '清空记账',
            icon: 'trash',
            onTap: _busy ? null : () => _clearModule(ModuleKey.ledger),
          ),
        ),
        _Row(
          'clearCompletedTodos',
          SettingsRow(
            title: '清除已完成待办',
            icon: 'trash',
            onTap: _busy ? null : () => _clearModule(ModuleKey.completedTodos),
          ),
        ),
        _Row(
          'clearItems',
          SettingsRow(
            title: '清空物品',
            icon: 'trash',
            onTap: _busy ? null : () => _clearModule(ModuleKey.items),
          ),
        ),
        _Row(
          'clearWeights',
          SettingsRow(
            title: '清空体重记录',
            icon: 'trash',
            onTap: _busy ? null : () => _clearModule(ModuleKey.weights),
          ),
        ),
        // ⚠️ 批 9 · S3（AD-019）：数据组扩为六行——S1 只做了机械补全（文案表），
        //   两行新 UI 由本片补上；行为经 `DataOps.clearModule` → storage 层单键清空。
        _Row(
          'clearNotes',
          SettingsRow(
            title: '清空笔记',
            icon: 'trash',
            onTap: _busy ? null : () => _clearModule(ModuleKey.notes),
          ),
        ),
        _Row(
          'clearHabits',
          SettingsRow(
            title: '清空习惯',
            icon: 'trash',
            description: '含全部打卡记录',
            onTap: _busy ? null : () => _clearModule(ModuleKey.habits),
          ),
        ),
        _Row(
          'clearSchedule',
          SettingsRow(
            title: '清空日程',
            icon: 'trash',
            description: '关联的待办不会一起删',
            onTap: _busy ? null : () => _clearModule(ModuleKey.schedule),
          ),
        ),
        // ⚠️ P1-4：睡眠是第八类业务数据（独立信封键）；清空走同一分派。
        _Row(
          'clearSleep',
          SettingsRow(
            title: '清空睡眠记录',
            icon: 'trash',
            onTap: _busy ? null : () => _clearModule(ModuleKey.sleep),
          ),
        ),
        // ⚠️ P1-3：预算与订阅是独立键；清空只清预算 / 订阅 / 待确认账单，
        //   账目记录本身不动。
        _Row(
          'clearLedgerBudget',
          SettingsRow(
            title: '清空预算与订阅',
            icon: 'trash',
            description: '账目记录不受影响',
            onTap: _busy ? null : () => _clearModule(ModuleKey.ledgerBudget),
          ),
        ),
        // AD-044：「清空对话历史」是独立动作，不走九项模块级清空的
        // `DataOps.clearModule`。实现见 chat/clear_chat_history.dart。
        _Row(
          'clearChatHistory',
          SettingsRow(
            title: '清空对话历史',
            icon: 'history',
            description: '含当前对话、归档话题与附件缓存',
            danger: true,
            onTap: _busy ? null : _clearChatHistory,
          ),
        ),
        _Row(
          'clearMemory',
          SettingsRow(
            title: '清空个人记忆与偏好',
            icon: 'trash',
            danger: true,
            description: '含个人记忆、学习到的偏好和周摘要',
            onTap: _busy ? null : _clearMemory,
          ),
        ),
        _Row(
          'keyAndCache',
          SettingsRow(
            title: '密钥与缓存',
            icon: 'settings',
            description: '前往模型管理设置密钥，附件和语音缓存可单独清理',
            onTap: _busy
                ? null
                : () => Navigator.of(context).push(
                    IslandRoute<void>(builder: (_) => const ModelPoolPage()),
                  ),
          ),
        ),
        _Row(
          'cache',
          SettingsRow(
            title: '清理本机缓存',
            icon: 'trash',
            danger: true,
            description: '待发送附件和语音回放',
            onTap: _busy ? null : _clearCache,
          ),
        ),
        _Row(
          'clearAll',
          SettingsRow(
            title: '清空全部数据',
            icon: 'alert',
            description: '含业务数据、个人记忆、对话与归档，保留密钥和应用设置',
            danger: true,
            onTap: _busy ? null : _clearAll,
          ),
        ),
      ]),
    );
  }

  /// 已知份数来自目录，不能用保留上限代替。上次生成失败时保留到期提示，
  /// 到期后可再次点按重试。
  String _autoBackupDescription(AutoBackupStatus? status) {
    if (status == null) return '点按检查自动备份状态';
    final count = status.count;
    if (count == null) return status.failure ?? '自动备份状态未知，点按重试。';
    final last = status.lastBackupAt;
    final lines = <String>[
      ?status.failure,
      if (status.invalidCount > 0)
        '有 ${status.invalidCount} 份备份损坏或无法读取，已保留原文件，不计入可用份数。',
      if (status.cleanupPending && status.failure == null)
        '还有 ${count - status.keep} 份旧备份待清理，可点下方清理多余备份。',
    ];
    if (last == null) {
      lines.add('尚无本机备份，可点立即备份');
    } else if (status.due) {
      final days = status.checkedAt.difference(last).inDays;
      lines.add('已 $days 天未自动备份');
    } else {
      final time = last
          .toLocal()
          .toIso8601String()
          .substring(0, 16)
          .replaceFirst('T', ' ');
      lines.add('上次自动备份：$time（本地保留 $count 份）');
    }
    if (last != null && !status.coverageKnown) {
      lines.add('上次备份未记录裁剪情况，对话和归档的保留范围未知。');
    }
    if (last != null && status.chatTextTruncated) {
      lines.add('上次备份中部分消息正文已截断（每条最多 50000 字）。');
    }
    if (last != null && status.chatListTruncated) {
      lines.add('上次备份中的对话历史已截断（最近 500 条、约 512KB 以内）。');
    }
    final notice = status.archiveNotice;
    if (last != null && notice != null) lines.add('上次备份：$notice');
    if (last != null && !status.due) {
      lines.add('建议导出一份到系统分享 / 文件保存，换机时用得上');
    }
    return lines.join('\n');
  }

  Future<void> _editAutoBackupSetting<T>({
    required String title,
    required String anchor,
    required T selected,
    required List<T> options,
    required String Function(T) labelOf,
    required Future<bool> Function(T) save,
  }) async {
    final picked = await showSettingsChoice<T>(
      context,
      title: title,
      options: options,
      selected: selected,
      labelOf: labelOf,
    );
    if (!mounted || _busy || picked == null || picked == selected) return;
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    final ok = await save(picked);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!ok) {
        _feedbackAnchor = anchor;
        _feedbackDanger = true;
        _feedbackText = '$title保存失败，仍为「${labelOf(selected)}」。';
      }
    });
  }

  /// 每条笔记标签上限（**选中即生效**；PA-0B-gap Q2：闭集
  /// [kNoteMaxTagsOptions] = 3 / 5 / 10，仿「临期阈值」行 + 选项弹层模式）。
  ///
  /// ⚠️ 写侧再经 `setNoteMaxTags` 闭集校验（闭集外拒绝不猜，OV-5）；写成功
  ///   后控制器 invalidate `noteMaxTagsProvider` → 对话链（工具校验）与
  ///   界面链（表单）读同一上限（同一口径，工单 §8 风险 2）。
  /// ⚠️ 选中当前值 / 取消 → 无动作（不重复写，OV-5 幂等）。
  Future<void> _editNoteMaxTags(SettingsState state) async {
    final picked = await showSettingsChoice<int>(
      context,
      title: '每条笔记标签上限',
      options: kNoteMaxTagsOptions,
      selected: state.noteMaxTags,
      labelOf: (int n) => '$n 个',
    );
    if (!mounted || picked == null || picked == state.noteMaxTags) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setNoteMaxTags(picked),
      anchor: 'data.noteMaxTags',
      successNote: '每条笔记标签上限已改为 $picked 个。',
    );
  }

  // ── 对话 ──────────────────────────────────────────────────────────────
  /// 对话组（P1-8 · 多会话 + 上下文裁剪可见化；PA-0C-gap Q1 补齐三档窗口设置）。
  ///
  /// ⚠️ 入口在**本组**是唯一入口（Q5 已定 2026-12-10，用户拍板；与「清空对话
  ///   历史」迁到设置页同口径 M8：对话页去顶栏后，会话管理动作归设置页）。
  /// ⚠️ 「上下文窗口」行控制每次出网组装携带的历史上限（8 / 12 / 20 三档，
  ///   默认 12，落轻偏好 `cc_helper.chat_context_window`）；切换不改本地历史，
  ///   也不清空或改写既有 `ChatState.contextReport`（拍板项 F）。
  /// ⚠️ 「对话历史」「最近一次发送」两行是**只读信息行**（不可点、无 chevron）：
  ///   数值来自 `chatHistoryStatsProvider` / `ChatState.contextReport`，
  ///   读不出来如实写「读不出来」，不伪装 0 条；「带了 N 条历史」是最近一次
  ///   **成功组装**的请求的实测值，不是上限本身。
  Widget _chatGroup(AppTokenSet tokens, SettingsState state) {
    final stats = ref.watch(chatHistoryStatsProvider);
    final archives = ref.watch(chatArchivesProvider);
    final windowEntries = ref.watch(chatContextWindowProvider);
    final report = ref.watch(
      chatControllerProvider.select((value) => value.contextReport),
    );
    final archiveCount = archives.asData?.value.length;
    return SettingsGroup(
      title: '对话',
      note:
          '新开话题会把当前对话归档。备份最多取最近 10 个归档话题，每个最多取最近 500 条。'
          '合计超过 512 KiB 时，从最旧的话题起整项略过，备份结果会提示。',
      children: _rows('chat', <_Row>[
        _Row(
          'newTopic',
          SettingsRow(
            title: '新开话题',
            icon: 'plus',
            description: '把当前对话归档为只读，开启一段新对话；旧话题可查看，不删除',
            valueText: '归档',
            onTap: _busy ? null : _startNewTopic,
          ),
        ),
        _Row(
          'archives',
          SettingsRow(
            title: '已归档的话题',
            icon: 'history',
            description:
                '备份最多取最近 10 个归档话题，每个最多取最近 500 条。'
                '合计超过 512 KiB 时，从最旧的话题起整项略过，备份结果会提示。',
            valueText: archiveCount == null ? null : '$archiveCount 个',
            onTap: _busy ? null : _openArchives,
          ),
        ),
        _Row(
          'contextWindowLimit',
          SettingsRow(
            title: '上下文窗口',
            icon: 'filter',
            description: '只影响每次发送带上几条历史，本地历史始终完整保存',
            valueText: '$windowEntries 条',
            onTap: _busy ? null : () => _editContextWindow(windowEntries),
          ),
        ),
        _Row(
          'historyStats',
          SettingsRow(
            title: '对话历史',
            icon: 'chat',
            description: '当前会话的消息条数与 token 粗估（仅展示用，不作计费依据）',
            valueText: stats.when(
              data: (value) => value.entryCount == 0
                  ? '还没有对话记录'
                  : '共 ${value.entryCount} 条 · 约 ${value.estimatedTokens} token',
              loading: () => '读取中…',
              error: (_, _) => '读不出来',
            ),
            showChevron: false,
          ),
        ),
        _Row(
          'contextWindow',
          SettingsRow(
            title: '最近一次发送',
            icon: 'chat',
            description: report == null
                ? '还没发送过消息；上下文上限 $windowEntries 条'
                : report.truncated
                ? '已超限：最早的 ${report.dropped} 条没带上，仅带最近 ${report.limit} 条；完整历史仍在本地'
                : '上下文上限 ${report.limit} 条；超出时只带最近的 ${report.limit} 条',
            valueText: report == null
                ? '尚未发送'
                : '带了 ${report.included} 条历史 · 约 ${report.estimatedTokens} token',
            showChevron: false,
          ),
        ),
        // ⚠️ **PA-1B 裁决 6**（设计 1.3.3 / 1.3.5 / Q1 / Q2 / Q7）：组内追加三行、
        //   既有五行与组位置一律不动（设置页「加行不加组」，组数 / 组名清单
        //   与 `settings_widget_gallery_entry_test` 的 `groups[6]` 均不受影响）。
        //   · 阈值为「进上下文的过滤线」档位，不改任何已存偏好的可信度；
        //   · 过期时长只在**生成候选提议时**读取换算（已生成条目不跟着改）。
        _Row(
          'prefConfidenceThreshold',
          SettingsRow(
            title: '偏好可信度阈值',
            icon: 'filter',
            description: '低于此可信度的偏好不进对话上下文，仍留在记忆页；只影响之后的发送',
            valueText: state.prefConfidenceThreshold,
            onTap: _busy
                ? null
                : () => _editPreferenceConfidenceThreshold(state),
          ),
        ),
        _Row(
          'candidateTtlDays',
          SettingsRow(
            title: '候选提议过期时长',
            icon: 'history',
            description: '对话里检测到的候选偏好按此天数过期；已生成的条目不跟着改',
            valueText: '${state.candidateTtlDays} 天',
            onTap: _busy ? null : () => _editCandidateTtlDays(state),
          ),
        ),
      ]),
    );
  }

  /// 偏好可信度阈值档位（**选中即生效**；PA-1B 裁决 6：
  /// [kPreferenceConfidenceThresholdOptions] = 0.3 / 0.5 / 0.7，默认 0.5）。
  ///
  /// ⚠️ 写侧再经 `setPrefConfidenceThreshold` 闭集校验（闭集外拒绝不猜，OV-5）；
  ///   写成功后 `chat_controller` 下次组装请求时经 `settingsPrefsProvider`
  ///   现读档位 → 发送侧过滤线随之移动（不缓存、无需额外失效信号）。
  /// ⚠️ 选中当前值 / 取消 → 无动作（不重复写，OV-5 幂等）。
  /// ⚠️ 该档位**不改任何已存偏好的可信度**（裁决 10②：候选提议固定 0.5）。
  Future<void> _editPreferenceConfidenceThreshold(SettingsState state) async {
    final current = resolvePreferenceConfidenceThreshold(
      state.prefConfidenceThreshold,
    );
    final picked = await showSettingsChoice<double>(
      context,
      title: '偏好可信度阈值',
      description: '低于阈值的偏好不进对话上下文，仍保留在记忆页；只影响之后的发送。',
      options: kPreferenceConfidenceThresholdOptions,
      selected: current,
      labelOf: preferenceConfidenceThresholdCode,
    );
    if (!mounted || picked == null || picked == current) return;
    await _runAction(
      () => ref
          .read(settingsProvider.notifier)
          .setPrefConfidenceThreshold(picked),
      anchor: 'chat.prefConfidenceThreshold',
      successNote:
          '偏好可信度阈值已改为 ${preferenceConfidenceThresholdCode(picked)}，'
          '下次发送生效。',
    );
  }

  /// 候选提议过期时长档位（**选中即生效**；PA-1B 裁决 6：
  /// [kPreferenceCandidateTtlDayOptions] = 30 / 90 / 180 天，默认 90）。
  ///
  /// ⚠️ 该档位**只在生成候选提议时**读取（`expiresAt = now + N 天`）；
  ///   已生成条目的过期时间不跟着改（裁决 6）。
  /// ⚠️ 写侧闭集校验 + 落盘失败就地报错（OV-2），与窗口档位行同口径。
  Future<void> _editCandidateTtlDays(SettingsState state) async {
    final picked = await showSettingsChoice<int>(
      context,
      title: '候选提议过期时长',
      description: '对话里检测到的候选偏好按此天数过期；已生成的条目不跟着改。',
      options: kPreferenceCandidateTtlDayOptions,
      selected: state.candidateTtlDays,
      labelOf: (int days) => '$days 天',
    );
    if (!mounted || picked == null || picked == state.candidateTtlDays) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setCandidateTtlDays(picked),
      anchor: 'chat.candidateTtlDays',
      successNote: '候选提议过期时长已改为 $picked 天，只在之后生成提议时生效。',
    );
  }

  /// 上下文窗口档位（PA-0C-gap Q1 · 8 / 12 / 20 三档，默认 12）。
  ///
  /// ⚠️ 切换只落轻偏好键 `cc_helper.chat_context_window`（拍板项 A），不改任何
  ///   已存对话历史，也不清空或改写既有 `ChatState.contextReport`（拍板项 F：
  ///   旧报告保留到下次成功组装后自然刷新）。
  /// ⚠️ 落盘失败返回 `false` 且不改状态 → 就地报错，不假报成功（OV-2）。
  Future<void> _editContextWindow(int current) async {
    final picked = await showSettingsChoice<int>(
      context,
      title: '上下文窗口',
      description: '只影响每次发送带上几条历史，本地历史始终完整保存。',
      options: kContextWindowChoices,
      selected: current,
      labelOf: (int entries) => '$entries 条',
    );
    if (!mounted ||
        picked == null ||
        picked == ref.read(chatContextWindowProvider)) {
      return;
    }
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    final ok = await ref
        .read(chatContextWindowProvider.notifier)
        .setEntries(picked);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackAnchor = 'chat.contextWindowLimit';
      _feedbackDanger = !ok;
      _feedbackText = ok ? '上下文窗口已改为 $picked 条，下次发送生效。' : '上下文窗口保存失败，档位未改。';
    });
  }

  /// 新开话题（P1-8；强确认 → 归档 → 内存流重置）。
  ///
  /// ⚠️ 在途轮次先挡在确认框外（[hasInFlightChatTurn]）：确认框打开期间
  ///   新起一轮时，[startNewTopic] 归档前再复核一次 → 仍返回 busy。
  /// ⚠️ 不走 `refreshSilently()`：归档不触碰任何设置状态；统计与归档列表
  ///   由 `invalidate` 刷新。
  Future<void> _startNewTopic() async {
    if (hasInFlightChatTurn(ref.read(chatControllerProvider))) {
      setState(() {
        _feedbackAnchor = 'chat.newTopic';
        _feedbackDanger = true;
        _feedbackText = '有消息正在处理，等它完成再开新话题。';
      });
      return;
    }
    final confirmed = await showStrongConfirm(
      context,
      title: kNewTopicTitle,
      scopeLines: kNewTopicScopeLines,
      confirmLabel: kNewTopicConfirmLabel,
      destructive: false,
    );
    if (!mounted || !confirmed) return;
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    final result = await startNewTopic(ref);
    if (!mounted) return;
    ref.invalidate(chatHistoryStatsProvider);
    ref.invalidate(chatArchivesProvider);
    setState(() {
      _busy = false;
      _feedbackAnchor = 'chat.newTopic';
      _feedbackDanger =
          result.outcome == NewTopicOutcome.failed ||
          result.outcome == NewTopicOutcome.busy;
      _feedbackText = switch (result.outcome) {
        NewTopicOutcome.ok => '旧对话已归档，新话题开始了。',
        NewTopicOutcome.empty => '当前对话是空的，没有可归档的内容。',
        NewTopicOutcome.busy => '有消息正在处理，等它完成再开新话题。',
        NewTopicOutcome.failed => result.reason ?? '归档没完成，旧对话原样保留。',
      };
    });
  }

  /// 打开已归档的话题列表。
  void _openArchives() {
    Navigator.of(
      context,
    ).push<void>(IslandRoute<void>(builder: (_) => const ChatArchivesPage()));
  }

  /// 从选文件起占用数据组，防止重复提交恢复操作。
  Future<void> _importBackup() async {
    if (_busy) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final ops = ref.read(restoreDataOpsProvider);
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    try {
      setState(() => _readingBackup = true);
      final file = await ops.pickBackupFile();
      if (!mounted) return;
      setState(() => _readingBackup = false);
      final json = file.json;
      if (json == null) {
        if (file.error != null) _setError(file.error!, anchor: 'data.import');
        return;
      }
      final preview = await ops.inspectBackupJson(json);
      if (!mounted) return;
      if (!preview.ok) {
        _errorCode = preview.reasonCode;
        _setError(preview.reason!, anchor: 'data.import');
        return;
      }
      // 在确认前和执行前各检查一次。没有活动对话键的备份不影响在途轮次。
      bool chatBusy() {
        if (!preview.willRestoreChat ||
            !hasInFlightChatTurn(container.read(chatControllerProvider))) {
          return false;
        }
        _setError('有消息正在处理，等它完成再恢复。', anchor: 'data.import');
        return true;
      }

      if (chatBusy()) return;
      final time = preview.exportedAt
          ?.toLocal()
          .toIso8601String()
          .split('.')
          .first;
      final confirmed = await showStrongConfirm(
        context,
        title: '要恢复这份备份吗？',
        scopeLines: <String>[
          _restoreWarning,
          _restoreModelNote,
          if (preview.willRestoreChat) '当前对话将被整体替换，备份之后的新消息也会被覆盖。',
          time == null
              ? '导出时间：备份中未记录'
              : '导出时间：${time.replaceFirst('T', ' ')}（本地时间）',
          '备份键数：${preview.keyCount}',
          ...preview.lines,
        ],
        confirmLabel: '确认恢复',
      );
      if (!mounted || !confirmed || chatBusy()) return;
      if (preview.willRestoreChat) {
        container
            .read(chatControllerProvider.notifier)
            .cancelPendingVoiceSubmissions();
      }
      // 只提交一次，弹窗重建只订阅同一个 Future。写入和回滚期间不能误触其他操作。
      final restoring = _restoreAndRefresh(container, ops, json);
      final tokens = AppTokens.of(Theme.of(context).brightness);
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierColor: tokens.mask('mask'),
        builder: (_) => _RestoreResultDialog(restoring),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _readingBackup = false;
        });
      }
    }
  }

  /// 存储层已统一通知各域。这里补上设置页中不会自动重读的缓存和对话流。
  Future<RestoreOutcome> _restoreAndRefresh(
    ProviderContainer container,
    DataOps ops,
    String json,
  ) async {
    final result = await ops.restoreBackup(json);
    if (!result.ok) return result;
    try {
      if (result.restored('settings')) {
        container.invalidate(settingsPrefsProvider);
        container.invalidate(strictUiPreferencesProvider);
        container.invalidate(brandAppearanceProvider);
        final prefs = await container.read(settingsPrefsProvider.future);
        await container
            .read(appThemeModeProvider.notifier)
            .setMode(
              AppThemeMode.fromName(
                prefs.getString(SettingsPrefKeys.themeMode),
              ),
            );
        container.invalidate(settingsProvider);
        container.invalidate(autoBackupControllerProvider);
        if (mounted) {
          await container
              .read(autoBackupControllerProvider.notifier)
              .checkDue(isForeground: () => _settingsInForeground);
        }
      }
      if (result.restored('chat')) {
        // 被替换的确认卡不再可见。重建时复用保留草稿的入口。
        container.read(confirmationRegistryProvider).clear();
        resetChatStreamAfterHistoryChange(container);
        final chat = container.read(chatControllerProvider.notifier);
        container.invalidate(chatHistoryStatsProvider);
        await chat.initHistory();
      }
      if (result.restored('chat.archives')) {
        container.invalidate(chatArchivesProvider);
      }
      if (result.restored('scheduledTasks')) {
        container.invalidate(scheduledTaskListProvider);
      }
      if (const [
        'threshold',
        'notify',
        'dnd',
        'weightSettings',
      ].any(result.restored)) {
        await container.read(settingsProvider.notifier).refreshSilently();
      }
    } on StateError {
      // 容器可能已随应用释放。页面仍在时如实上报刷新失败，不覆盖落盘结果。
      if (mounted) {
        _setError('备份已恢复，界面刷新未完成，请重新打开应用。', anchor: 'data.import');
      }
    }
    return result;
  }

  /// 导出数据（AUX-AC-05；**不含密钥**；**三通道**）。
  ///
  /// ⚠️ **通道选择**：点「导出」先出**通道选择**（底部 sheet）→ 再执行该通道；
  ///   **取消选通道 = 什么都不做**（不落任何东西）。
  /// ⚠️ **失败如实降级**（OV-2）：通道失败 → 就地报错，**不假报成功**。
  Future<void> _exportBackup() async {
    final ops = DataOps(
      session: ref.read(storageSessionProvider),
      images: ref.read(recordImageStoreProvider),
      keyStore: ref.read(fileKeyStoreProvider),
    );
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    // ⚠️ **通道选择**（三通道；文案如实，不承诺做不到的事）。
    final channel = await _pickExportChannel();
    if (!mounted) return;
    if (channel == null) {
      // 取消选通道 → **什么都没改**。
      setState(() {
        _busy = false;
        _feedbackAnchor = 'data.export';
        _feedbackDanger = false;
        _feedbackText = '已取消导出，什么都没改。';
      });
      return;
    }
    var outcome = await ops.exportBackup();
    if (!mounted) return;
    if (!outcome.ok && outcome.missingImages.isNotEmpty) {
      final rescue = await showStrongConfirm(
        context,
        title: '缺少图片，无法完整导出',
        scopeLines: [
          '缺少 ${outcome.missingImages.length} 张图片。救援备份会保留文字和其余图片，本机记录不变。',
          ...outcome.missingImages.toSet(),
          '也可以取消，找回图片后再完整导出。',
        ],
        confirmLabel: '导出救援备份',
      );
      if (!mounted) return;
      if (rescue) outcome = await ops.exportBackup(rescue: true);
    }
    if (!outcome.ok || outcome.json == null) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _feedbackAnchor = 'data.export';
        _feedbackDanger = true;
        _errorCode = outcome.reasonCode;
        _feedbackText = outcome.reason ?? '导出没完成。';
      });
      return;
    }
    final json = outcome.json!;
    if (!mounted) return;
    final result = await ops.exporter.run(channel, json);
    if (!mounted) return;
    // ⚠️ **D-B7-03**：**三态可区分**（成功 / 用户取消 / 调起失败）→
    //   「用户取消」是**中性**（分享面板确实调起过 → 不能说「没能调起来」）。
    final feedback = exportChannelFeedback(
      channel: channel,
      ok: result.ok,
      reason: result.reason,
      byteSize: exportJsonLength(json),
    );
    setState(() {
      _busy = false;
      _feedbackAnchor = 'data.export';
      _feedbackDanger = feedback.danger;
      _feedbackText = [
        feedback.text,
        if (result.ok && outcome.missingImages.isNotEmpty)
          '救援备份缺少 ${outcome.missingImages.length} 张图片。',
        if (result.ok && outcome.chatTextTruncated) '部分消息正文已截断（每条最多 50000 字）。',
        if (result.ok && outcome.chatListTruncated)
          '对话历史已截断（最近 500 条、约 512KB 以内）。',
        if (result.ok && outcome.archiveNotice != null) outcome.archiveNotice!,
      ].join('\n');
    });
  }

  /// 导出通道选择（**底部 sheet**；用既有令牌组件；取消 = null）。
  Future<ExportChannel?> _pickExportChannel() async {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return showModalBottomSheet<ExportChannel>(
      context: context,
      barrierColor: tokens.mask('mask'),
      backgroundColor: tokens.color('card'),
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sp4,
                  0,
                  AppSpacing.sp4,
                  AppSpacing.sp1,
                ),
                child: Text(
                  '数据要导出到哪儿？',
                  style: TextStyle(
                    fontSize: AppFontScale.h3.size,
                    fontWeight: FontWeight.w700,
                    height: AppFontScale.h3.lineHeight,
                    color: tokens.color('text'),
                    fontFamilyFallback: AppFontScale.sansStack,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sp4,
                  0,
                  AppSpacing.sp4,
                  AppSpacing.sp2,
                ),
                child: Text(
                  // ⚠️ **P0-5**：与行描述同口径（含对话历史；上限与排除项写明）。
                  '导出为 JSON 文本，含业务数据、应用设置、个人记忆、偏好与对话历史（最近 500 条，文字和附件信息约 512KB 以内）。记录和对话图片另计，备份不含密钥。',
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    color: tokens.color('sub'),
                  ),
                ),
              ),
              for (final option in ExportChannel.values)
                ListTile(
                  title: Text(
                    _exportChannelTitle(option),
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      color: tokens.color('text'),
                      fontFamilyFallback: AppFontScale.sansStack,
                    ),
                  ),
                  subtitle: Text(
                    _exportChannelHint(option),
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      height: AppFontScale.bodySmall.lineHeight,
                      color: tokens.color('sub'),
                      fontFamilyFallback: AppFontScale.sansStack,
                    ),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(option),
                ),
              const SizedBox(height: AppSpacing.sp2),
            ],
          ),
        );
      },
    );
  }

  /// 导出通道标题。
  String _exportChannelTitle(ExportChannel channel) {
    switch (channel) {
      case ExportChannel.clipboard:
        return '复制到剪贴板';
      case ExportChannel.share:
        return '系统分享';
      case ExportChannel.file:
        return '保存为文件';
    }
  }

  /// 导出通道说明（**如实**：不承诺做不到的事）。
  String _exportChannelHint(ExportChannel channel) {
    switch (channel) {
      case ExportChannel.clipboard:
        return '把 JSON 复制到剪贴板，可自己粘贴到任意地方。';
      case ExportChannel.share:
        return '调起系统分享，把数据发给别的应用或自己。';
      case ExportChannel.file:
        return '选一个位置存成 .json 文件（系统文件界面）。';
    }
  }

  /// 模块级清空（AUX-AC-14：**只清自己那一个域**）。
  Future<void> _clearModule(ModuleKey module) async {
    final confirmed = await showStrongConfirm(
      context,
      title: _clearTitle(module),
      scopeLines: _clearScopeLines(module),
      confirmLabel: _clearConfirmLabel(module),
    );
    if (!mounted || !confirmed) return;
    final ops = DataOps(
      session: ref.read(storageSessionProvider),
      images: ref.read(recordImageStoreProvider),
      keyStore: ref.read(fileKeyStoreProvider),
    );
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    final outcome = await ops.clearModule(module);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackAnchor = 'data.${_clearScopeId(module)}';
      _feedbackDanger = !outcome.ok || outcome.reason != null;
      _feedbackText = outcome.ok
          ? outcome.reason ?? _clearDoneNote(module, outcome.removed)
          : (outcome.reason ?? '清空没完成。');
    });
    // ⚠️ **批 10 · C09-4**：清空成功后走 `refreshSilently()`（**不置 loading**）
    //   → 页面不再被换成中央「正在读取设置…」再换回来（整页闪一下）。
    //   模块级清空其实不触碰任何设置状态，这次重读只为与存储真值对齐。
    if (outcome.ok) await ref.read(settingsProvider.notifier).refreshSilently();
  }

  /// 清空对话历史（CHAT-AC-08/09；与 [_clearModule] **同构**）。
  ///
  /// ⚠️ **强确认保留**（AD-007 确认门）：取消 = 什么都不做（CHAT-AC-09）。
  /// ⚠️ **失败如实报错**（OV-2：不假报成功）——没清成时历史原样保留，
  ///    反馈贴在本行下方（锚点 `data.clearChatHistory`）。
  /// 入口在设置页「数据」组（AD-044，见 [_dataGroup]）。
  /// ⚠️ 不走 `refreshSilently()`：清对话不触碰任何设置状态。
  Future<void> _clearChatHistory() async {
    final confirmed = await showStrongConfirm(
      context,
      title: kClearChatTitle,
      scopeLines: kClearChatScopeLines,
      confirmLabel: kClearChatConfirmLabel,
    );
    if (!mounted || !confirmed) return;
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    final choice = await experienceChoice(
      context,
      ref.read(storageSessionProvider).service,
    );
    if (!mounted) return;
    if (!choice.proceed) {
      setState(() => _busy = false);
      return;
    }
    final outcome = await clearChatHistory(
      ref,
      experienceDecision: choice.decision,
    );
    if (mounted && outcome != ChatHistoryClearOutcome.failed) {
      ref.invalidate(chatArchivesProvider);
      ref.invalidate(chatHistoryStatsProvider);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackAnchor = 'data.clearChatHistory';
      _feedbackDanger = outcome != ChatHistoryClearOutcome.ok;
      _feedbackText = switch (outcome) {
        ChatHistoryClearOutcome.ok => '对话历史与附件缓存已清空。',
        ChatHistoryClearOutcome.attachmentCleanupFailed =>
          '对话历史已清空，但附件或语音缓存未能全部删除。',
        ChatHistoryClearOutcome.failed => '对话历史没清掉（保存失败）；历史原样保留。',
      };
    });
  }

  Future<void> _clearCache() async {
    final ok = await showStrongConfirm(
      context,
      title: '清理本机缓存？',
      scopeLines: const [
        '将移除待发送的附件和本机语音回放缓存。清理后，已发送的语音将无法回放。',
        '保留对话、归档、已发送的聊天图片、记录图片与密钥。',
      ],
      confirmLabel: '清理缓存',
    );
    if (!mounted || !ok) return;
    if (hasInFlightChatTurn(ref.read(chatControllerProvider))) {
      _setError('请等当前消息处理完再清理。', anchor: 'data.cache');
      return;
    }
    final directory = ref.read(attachmentCacheDirectoryProvider);
    final playback = ref.read(voicePlaybackServiceProvider);
    final notifier = ref.read(attachmentCacheClearedProvider.notifier);
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    var cleared = false;
    try {
      final voiceCleared = await playback.clear();
      final attachmentsCleared = await clearAttachmentArtifacts(
        cacheDirectory: directory,
      );
      if (attachmentsCleared) notifier.noteCleared();
      cleared = voiceCleared && attachmentsCleared;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _feedbackAnchor = 'data.cache';
          _feedbackDanger = !cleared;
          _feedbackText = cleared ? '本机缓存已清理。' : '缓存清理未完成，请重试。';
        });
      }
    }
  }

  Future<void> _clearMemory() async {
    final confirmed = await showStrongConfirm(
      context,
      title: '清空个人记忆与偏好？',
      scopeLines: const [
        '会删除个人记忆、学习到的偏好、周摘要、临时线索、待发建议和学到的作息节奏，并关闭回顾时补记重要经历。此操作不可撤销。',
        '保留原对话、归档、笔记和已约定的提醒。已授予的自动记忆等权限仍有效，可到「个人记忆」右上角的「主动建议与临时记忆」管理。',
        '不会删除本机自动备份或导出的文件。恢复旧备份可能带回已删除的记忆。可在「数据与备份」调整保留份数，已导出的文件请在文件管理器中删除。',
      ],
      confirmLabel: '清空个人记忆与偏好',
    );
    if (!mounted || !confirmed) return;
    setState(() => _busy = true);
    final ok = await ref
        .read(storageSessionProvider)
        .service
        .clearPersonalData(conversations: false);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackAnchor = 'data.clearMemory';
      _feedbackDanger = !ok;
      _feedbackText = ok ? '个人记忆与偏好已清空。' : '清空失败，请检查存储后重试。';
    });
  }

  Future<void> _clearAll() async {
    final confirmed = await showStrongConfirm(
      context,
      title: '要清空全部数据吗？',
      scopeLines: const <String>[
        '会被清掉：物品、记账、待办、体重记录、笔记、习惯（含全部打卡）、日程、睡眠、预算与订阅、定时任务、每日规划草稿、记录图片、个人记忆、联动记录、对话历史、归档话题、临时状态与附件缓存文件。',
        '保留应用和模型密钥。如需删除密钥，请进入模型管理。',
        '不会被清掉：设置与偏好（显示单位、临期阈值、免打扰、各开关）。',
        '不会被清掉：本机自动备份，可能仍含清空前的个人记忆、笔记等数据。',
        '此操作不可撤销。',
      ],
      confirmLabel: '清空全部数据',
    );
    if (!mounted || !confirmed) return;
    // ⚠️ **先取后等**（与 `clearChatHistory` 同口径）：`ref` 绑定在本页 Element
    //   上，下面的 `await`（清数据 + 删附件缓存，都是真实 IO）期间用户可能已经
    //   返回离开设置页 → 之后再用 `ref` 会抛 `StateError`（数据已清、附件缓存
    //   却不删、无反馈）。对 `ref` 的读取**全部**放在第一个 `await` 之前：
    //   `container` 随应用存活、不随本页卸载而失效。
    // ⚠️ 这些读取里只有取容器要碰 `BuildContext`，而它已在确认对话框的 `await`
    //   之后 → 用本页的 `context`（与 `ref.context` 是同一个 Element），由上面
    //   的 `mounted` 守卫兜底：lint `use_build_context_synchronously` 只认
    //   「`State.context` + `State.mounted`」，`ref.context` 配不上会报。
    final container = ProviderScope.containerOf(context, listen: false);
    // 确认后立即截断在途语音，避免清空 IO 期间或完成后迟到的识别结果重新写入。
    container
        .read(chatControllerProvider.notifier)
        .cancelPendingVoiceSubmissions();
    if (hasInFlightChatTurn(container.read(chatControllerProvider))) {
      _setError('有消息正在处理，等它完成再清空。', anchor: 'data.clearAll');
      return;
    }
    final playback = ref.read(voicePlaybackServiceProvider);
    final registry = ref.read(confirmationRegistryProvider);
    final cacheDirectory = ref.read(attachmentCacheDirectoryProvider);
    final ops = DataOps(
      chatHistory: container.read(restoreDataOpsProvider).chatHistory,
      session: ref.read(storageSessionProvider),
      images: ref.read(recordImageStoreProvider),
      keyStore: ref.read(fileKeyStoreProvider),
    );
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    final outcome = await ops.clearAll();
    var voiceCleared = true;
    if (outcome.ok) {
      registry.clear();
      resetChatStreamAfterHistoryChange(container);
      voiceCleared = await playback.clear();
      if (mounted) {
        ref.invalidate(chatHistoryStatsProvider);
        ref.invalidate(chatArchivesProvider);
        ref.invalidate(scheduledTaskListProvider);
      }
    }
    var attachmentsCleared = true;
    if (outcome.ok) {
      attachmentsCleared = await clearAttachmentArtifacts(
        cacheDirectory: cacheDirectory,
      );
    }
    // 附件缓存目录已删 → 输入区待发送附件的缓存文件已不存在：通知输入区同步
    // 摘掉附件条（见 `chat/attachment_cache.dart` 的
    // `attachmentCacheClearedProvider`；清空失败或缓存没删净时不通知）。
    // ⚠️ **先通知、再判 `mounted`**：删附件缓存是真实 IO，走完时用户可能已经
    //   返回对话页（本页已卸载）——那时输入区还在，附件条却指向已删的文件。
    //   通知只经**事先取出的容器**发（不经本页的 `ref`）；就地反馈才归本页。
    // ⚠️ 只兜「容器已随整棵树释放」这一种情况（那时输入区已不在，无从也无需
    //   通知），不吞其它异常（与 `clear_chat_history.dart` 同口径）。
    if (outcome.ok && attachmentsCleared) {
      try {
        container.read(attachmentCacheClearedProvider.notifier).noteCleared();
      } on StateError {
        // 容器已释放 → 输入区已不在，没有可摘的附件条。
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackAnchor = 'data.clearAll';
      _feedbackDanger =
          !outcome.ok ||
          !attachmentsCleared ||
          !voiceCleared ||
          outcome.reason != null;
      _feedbackText = !outcome.ok
          ? (outcome.reason ?? '清空没完成。')
          : !voiceCleared
          ? '数据及对话已清空，部分本机文件清理失败，请重试清理缓存。'
          : attachmentsCleared
          ? outcome.reason ?? '已清空全部数据（含对话与归档，保留密钥）。'
          : outcome.reason == null
          ? '数据及对话已清空，但附件缓存未能全部删除。'
          : '数据及对话已清空，部分记录图片和附件缓存未能删除。';
    });
    // 重新读取保留的设置，避免清空后的页面闪烁。
    if (outcome.ok) await ref.read(settingsProvider.notifier).refreshSilently();
  }

  /// 清空域的行 id（**就地反馈锚点**用；与组内行 id 一一对应）。
  String _clearScopeId(ModuleKey module) {
    switch (module) {
      case ModuleKey.ledger:
        return 'clearLedger';
      case ModuleKey.completedTodos:
        return 'clearCompletedTodos';
      case ModuleKey.items:
        return 'clearItems';
      case ModuleKey.weights:
        return 'clearWeights';
      // ⚠️ 批 9 S1 机械补全（ModuleKey 六值穷举性；AD-019/AD-020）；
      //   「数据」组两行新 UI 与文案已由 S3 补齐并复核（见 _dataGroup）。
      case ModuleKey.notes:
        return 'clearNotes';
      case ModuleKey.habits:
        return 'clearHabits';
      case ModuleKey.schedule:
        return 'clearSchedule';
      case ModuleKey.sleep:
        return 'clearSleep';
      case ModuleKey.ledgerBudget:
        return 'clearLedgerBudget';
    }
  }

  /// 清空域的标题。
  String _clearTitle(ModuleKey module) {
    switch (module) {
      case ModuleKey.ledger:
        return '要清空记账吗？';
      case ModuleKey.completedTodos:
        return '要清除已完成待办吗？';
      case ModuleKey.items:
        return '要清空物品吗？';
      case ModuleKey.weights:
        return '要清空体重记录吗？';
      // ⚠️ 批 9 S1 机械补全（同上；S3 已复核：文案与行一致、写明对象 §2.5）。
      case ModuleKey.notes:
        return '要清空笔记吗？';
      case ModuleKey.habits:
        return '要清空习惯吗？';
      case ModuleKey.schedule:
        return '要清空日程吗？';
      case ModuleKey.sleep:
        return '要清空睡眠记录吗？';
      case ModuleKey.ledgerBudget:
        return '要清空预算与订阅吗？';
    }
  }

  /// 清空域的确认按钮文案（**必须写明对象**）。
  String _clearConfirmLabel(ModuleKey module) {
    switch (module) {
      case ModuleKey.ledger:
        return '清空记账';
      case ModuleKey.completedTodos:
        return '清除已完成待办';
      case ModuleKey.items:
        return '清空物品';
      case ModuleKey.weights:
        return '清空体重记录';
      // ⚠️ 批 9 S1 机械补全（同上；S3 已复核：文案与行一致、写明对象 §2.5）。
      case ModuleKey.notes:
        return '清空笔记';
      case ModuleKey.habits:
        return '清空习惯';
      case ModuleKey.schedule:
        return '清空日程';
      case ModuleKey.sleep:
        return '清空睡眠记录';
      case ModuleKey.ledgerBudget:
        return '清空预算与订阅';
    }
  }

  /// 清空域的范围说明（**写清受影响与不受影响项**；OV-6）。
  ///
  /// ⚠️ 批 9 · S3 文案复核（AD-019 六类化）：旧四行的「不会被清掉」清单补上
  ///   笔记 / 习惯（S1 机械补全时新行还没有 UI，旧清单未含它们 → 如实补齐）。
  List<String> _clearScopeLines(ModuleKey module) {
    switch (module) {
      case ModuleKey.ledger:
        return const <String>[
          '会被清掉：全部记账记录。',
          '不会被清掉：物品、待办、体重记录、笔记、习惯、日程、睡眠、预算与订阅与密钥。',
          '此操作不可撤销。',
        ];
      case ModuleKey.completedTodos:
        return const <String>[
          '会被清掉：已完成的待办。',
          '不会被清掉：还没完成的待办、记账、物品、体重记录、笔记、习惯、日程、睡眠与密钥。',
          '此操作不可撤销。',
        ];
      case ModuleKey.items:
        return const <String>[
          '会被清掉：全部物品记录（含分类归属）。',
          '不会被清掉：记账、待办、体重记录、笔记、习惯、日程、睡眠与密钥。',
          '此操作不可撤销。',
        ];
      case ModuleKey.weights:
        return const <String>[
          '会被清掉：全部体重记录。',
          '不会被清掉：体重设置（单位 / 身高 / 目标）、物品、记账、待办、笔记、习惯、日程、睡眠与密钥。',
          '此操作不可撤销。',
        ];
      // ⚠️ 习惯范围按 HABIT-AC-05 写明含全部打卡（AUX-AC-21 候选口径）。
      case ModuleKey.notes:
        return const <String>[
          '会被清掉：全部笔记。',
          '不会被清掉：物品、记账、待办、体重记录、习惯、日程、睡眠与密钥。',
          '此操作不可撤销。',
        ];
      case ModuleKey.habits:
        return const <String>[
          '会被清掉：全部习惯及其全部打卡记录。',
          '不会被清掉：物品、记账、待办、体重记录、笔记、日程、睡眠与密钥。',
          '此操作不可撤销。',
        ];
      // ⚠️ P1-1：日程清空只清日程键本身；关联待办不级联删除。
      case ModuleKey.schedule:
        return const <String>[
          '会被清掉：全部日程事件（提醒安排一并取消）。',
          '不会被清掉：物品、记账、待办、体重记录、笔记、习惯与密钥。',
          '此操作不可撤销。',
        ];
      case ModuleKey.sleep:
        return const <String>[
          '会被清掉：全部睡眠记录。',
          '不会被清掉：物品、记账、待办、体重记录、笔记、习惯与密钥。',
          '此操作不可撤销。',
        ];
      case ModuleKey.ledgerBudget:
        return const <String>[
          '会被清掉：全部预算、订阅登记与待确认账单。',
          '不会被清掉：账目记录、物品、待办、体重记录、笔记、习惯与密钥。',
          '此操作不可撤销。',
        ];
    }
  }

  /// 清空完成提示（**如实报条数**）。
  String _clearDoneNote(ModuleKey module, int? removed) {
    switch (module) {
      case ModuleKey.ledger:
        return '记账已清空。';
      case ModuleKey.completedTodos:
        return removed == null ? '已完成的待办已清除。' : '已清除 $removed 条已完成的待办。';
      case ModuleKey.items:
        return '物品已清空。';
      case ModuleKey.weights:
        return '体重记录已清空。';
      // ⚠️ 批 9 S1 机械补全（同上；S3 已复核：文案与行一致、写明对象 §2.5）。
      case ModuleKey.notes:
        return '笔记已清空。';
      case ModuleKey.habits:
        return '习惯及其打卡记录已清空。';
      case ModuleKey.schedule:
        return '日程已清空。';
      case ModuleKey.sleep:
        return '睡眠记录已清空。';
      case ModuleKey.ledgerBudget:
        return '预算与订阅已清空。';
    }
  }

  // ── 隐私与关于 ────────────────────────────────────────────────────────

  /// 隐私与关于组（**出网口径 + 笔记出网说明重置 + 本机数据声明 + 版本**）。
  ///
  /// ⚠️ 批 9 S7 新增「笔记出网说明重置」一行（AD-024 / §6.3：同端点不重复
  ///   说明、设置页可重置、换端点重新说明）——本片在 lib/settings/ 只加这一行。
  /// ⚠️ 行走 `_rows('about', …)`（D-B3-05：就地反馈贴在触发行下方）。
  Widget _aboutGroup() {
    return SettingsGroup(
      title: '隐私与关于',
      children: _rows('about', <_Row>[
        const _Row('version', AppUpdateRows()),
        const _Row(
          'egressScope',
          SettingsRow(
            title: '对话出网口径',
            icon: 'shield',
            // ⚠️ **批 10 · B07-3**（design-spec §3.2 隐私与关于行完整清单）：
            //   出网面已扩到语音、笔记与附件 → 常驻披露必须跟上，否则用户按旧文案
            //   以为「只有打的字会出去」。
            description:
                '选用云端模型时，消息与相关上下文由设备直接发给所选服务商。'
                '当次附上的照片、PDF 页面图和文档正文也会随问题发送；只带当次问题需要的上下文。'
                '个人记忆默认仅在本机保存，只有你逐条启用后，相关内容才会用于 AI 对话。',
          ),
        ),
        const _Row(
          'egressVoice',
          SettingsRow(
            title: '语音出网口径',
            icon: 'mic',
            description:
                '开启实时语音字幕后，录音过程中会显示临时文字。上滑取消会丢弃本次录音和文字。'
                '已发送的录音保存在本机供回放，清理缓存会删除录音。只有为语音识别选择云端模型时才上传录音。'
                '转写文字按语音润色和对话等功能各自的设置处理，超长时回到输入框由你编辑。',
          ),
        ),
        const _Row(
          'egressNotes',
          SettingsRow(
            title: '笔记出网口径',
            icon: 'note',
            // AD-024：默认本地、明确请求（「按笔记回答」）才按命中出网、首次说明。
            description:
                '已存笔记默认只在本机。你明确要求「按笔记回答」并选用云端模型时，'
                '只有命中的笔记内容才会随问题发给所选服务商，首次会先说明再发送。'
                '存笔记本身不上传。',
          ),
        ),
        const _Row(
          'egressWidget',
          SettingsRow(
            title: '桌面小组件与通知可见性',
            icon: 'home',
            // design-spec §3.2：提醒锁屏与 widget 桌面内容可见，受系统设置影响，
            // 不谎称「永不离开设备」；同时如实说明投影内容范围（不含密钥/笔记正文）。
            description:
                '桌面小组件与通知会显示待办标题、物品名与计数等摘要——'
                '锁屏与桌面上别人可能看到，受系统通知/锁屏设置影响。'
                '小组件内容只在本机生成，不含模型密钥与笔记正文。',
          ),
        ),
        _Row(
          'notesEgressReset',
          SettingsRow(
            title: '笔记出网说明重置',
            icon: 'refresh',
            description: '清除「按笔记回答」的已说明记录，下次会重新说明再发送',
            onTap: _busy ? null : _resetNotesEgress,
          ),
        ),
        const _Row(
          'localData',
          SettingsRow(
            title: '本机数据声明',
            icon: 'lock',
            // 这里列举数据中心的八类数据。「等业务数据」还包括预算与订阅、
            // 定时任务等。系统备份范围由 Android 规则和用户设置决定，
            // 与应用内导出的 24 键清单分开说明。
            description:
                '物品、记账、待办、体重、笔记、习惯、日程、睡眠等业务数据只存在这台设备上，'
                '应用自身不上传、也不做云同步。'
                '但系统的自动备份（云备份 / 设备迁移）可能包含这些业务数据——'
                '是否包含取决于你的系统备份设置；'
                '可在「系统设置 → 系统 → 备份」里关闭备份或排除本应用。'
                '模型密钥不在备份范围内。',
          ),
        ),
      ]),
    );
  }

  /// 重置笔记出网说明（批 9 S7：清空端点指纹记录；重置后首次「按笔记回答」
  ///   会重新弹说明，允许才发送命中内容）。
  Future<void> _resetNotesEgress() async {
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    var ok = true;
    try {
      final store = await ref.read(notesEgressStoreProvider.future);
      await store.resetAll();
    } on Object {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackAnchor = 'about.notesEgressReset';
      _feedbackDanger = !ok;
      _feedbackText = ok ? '已重置笔记出网说明，下次「按笔记回答」会重新说明。' : '重置没完成，可以再试一次。';
    });
  }

  // ── 通用件 ────────────────────────────────────────────────────────────

  /// 开关：选中态蓝轨白滑块，关态 sw-off 轨道配 text-2 滑块。
  /// 描边继承全局无描边主题（方向 C 真源 §8）。
  Widget _switch(
    AppTokenSet tokens, {
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Switch(
      value: value,
      onChanged: _busy ? null : onChanged,
      // 选中：蓝色轨道 + 白色滑块（深底纯白字豁免 V22）。
      activeThumbColor: tokens.color('chart-text'),
      activeTrackColor: tokens.color('blue'),
      // 关态：sw-off 轨道 + text-2 滑块，无描边。
      inactiveThumbColor: tokens.color('text-2'),
      inactiveTrackColor: tokens.color('sw-off'),
    );
  }

  /// 统一的写入通道（**失败就地报错，成功给事实提示**）。
  ///
  /// ⚠️ **D-B3-05 修复**：提示**贴在触发操作的那一行下方**（`anchor` =
  ///   `组 id.行 id`），不再固定落在通知组末尾 → 跨组操作（显示单位 / 主题 /
  ///   语言…）的反馈落在**操作行所在视口**里，看得见、不用往上翻。
  /// ⚠️ 失败**就地报错**、不假报成功（OV-2）。
  Future<void> _runAction(
    Future<void> Function() action, {
    required String anchor,
    String? successNote,
  }) async {
    setState(() {
      _busy = true;
      _clearFeedback();
    });
    await action();
    if (!mounted) return;
    final state = ref.read(settingsProvider).value;
    final error = state?.actionError;
    setState(() {
      _busy = false;
      _feedbackAnchor = anchor;
      _feedbackDanger = error != null;
      _feedbackText = error ?? successNote;
    });
  }

  /// 就地错误（**贴在出错的那一行下方**；OV-2）。
  void _setError(String message, {required String anchor}) {
    setState(() {
      _feedbackAnchor = anchor;
      _feedbackDanger = true;
      _feedbackText = message;
    });
  }

  /// 清掉当前反馈（**新动作开始前先清**，避免旧提示留在别的行上）。
  void _clearFeedback() {
    _feedbackAnchor = null;
    _feedbackText = null;
    _errorCode = null;
    _feedbackDanger = false;
  }
}

/// 执行期间阻止返回。完成后让长清单独立滚动，关闭按钮始终可见。
class _RestoreResultDialog extends StatelessWidget {
  const _RestoreResultDialog(this.restoring);

  final Future<RestoreOutcome> restoring;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return FutureBuilder<RestoreOutcome>(
      future: restoring,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return PopScope(
            canPop: false,
            child: AlertDialog(
              backgroundColor: tokens.color('card'),
              title: const Text('正在恢复备份…'),
              content: const LinearProgressIndicator(),
            ),
          );
        }
        final result = snapshot.data;
        return AlertDialog(
          backgroundColor: tokens.color('card'),
          title: Text(switch (result?.reasonCode) {
            'snapshotCommitUnknown' => '恢复结果待核实',
            _ => result?.ok == true ? '恢复完成' : '恢复未完成',
          }),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (result == null || !result.ok)
                  SettingsNoteText(
                    text: result?.reason ?? '无法确认恢复结果，请检查本机数据。',
                    danger: true,
                  ),
                if (result?.reasonCode case final String code)
                  if (result?.ok == false) _ErrorDetails(code),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.sp2),
                  child: Text('密钥不在备份中，本机密钥已保留'),
                ),
                if (result?.ok == true)
                  const Text(_SettingsPageState._restoreModelNote),
                if (result != null)
                  for (final line in result.lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.sp1,
                      ),
                      child: Text(line),
                    ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('完成'),
            ),
          ],
        );
      },
    );
  }
}

class _ErrorDetails extends StatelessWidget {
  const _ErrorDetails(this.code);
  final String code;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        code.endsWith('ReadFailed')
            ? '请重新打开应用，确认对应数据可以读取后再试。'
            : '请核对备份文件和可用存储空间后重试。',
      ),
      ExpansionTile(
        title: const Text('错误详情'),
        children: [SelectableText(code)],
      ),
    ],
  );
}
