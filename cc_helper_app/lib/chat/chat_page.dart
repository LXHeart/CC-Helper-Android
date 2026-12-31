// ============================================================================
// chat/chat_page.dart —— 对话主界面（消息流 + 输入区 + 降级横幅）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.1~§2.4 + §4 + §7（CHAT-AC-01/03/04/
//       05/06/07/16/17/19/21）+ docs/design/design-spec.md §2.1~§2.8
//
// 【纪律】
//   · UI **只消费** `chat_controller.dart` 的状态，**不直接碰存储与网络**
//     （development-plan.md §1.1 分层纪律）；
//   · edge-to-edge：target 35+ 由 Flutter 引擎承接 → 消费 `MediaQuery.padding`
//     + Scaffold 的 inset 收缩，输入区**不被键盘/系统栏遮挡**（CHAT-AC-21）。
//
// 【页面外壳（无顶栏）】
//   · 本页**不设 AppBar**：品牌字与数据中心 / 设置 / 「更多」溢出菜单已整体移除，
//     `bg` 底色铺到状态栏后面；状态栏样式改由包住 Scaffold 的
//     `AnnotatedRegion<SystemUiOverlayStyle>` 接管，顶部安全区由 body 外的
//     `SafeArea(top: true, bottom: false)` 承接；
//   · 设置 / 数据中心的进入路径：对话命令「打开设置」「打开数据中心」
//     （本地文法识别，见 `nav_intent.dart`）+ 无密钥降级横幅与空态引导的「去设置」
//     + 结果卡「查看」；「清空对话历史」迁到设置页「数据」组
//     （`clear_chat_history.dart`；AD-044 用户已确认）。
// ============================================================================

import 'dart:async';

import '../local_agent/local_assistant_page.dart' show LocalActionEditor;
import '../local_agent/routing.dart' show privateModeProvider;
import '../widgets/line_icons.dart';
import '../agent/tool_registry.dart' show ToolResult;
import '../memory/personal_memory_page.dart' show LocalAssistantEntry;

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../island/island_page.dart';
import '../agent/cards.dart';
import '../agent/daily_ritual.dart' show ritualOpenPlanActionId;
import '../agent/domain_models.dart';
import '../core_logic/core/core.dart' show coreNow;
import '../core_logic/todo/todo.dart';
import '../data_center/data_center_models.dart';
import '../data_center/data_center_record_deletion.dart';
import '../data_center/data_center_controller.dart' show habitsCommandsProvider;
import '../data_center/dc_writes.dart' show todoUndoExpiredCopy;
import '../data_center/module_detail_page.dart';
import '../data_center/module_list_page.dart';
import '../data_center/module_form_page.dart';
import '../ai/llm_client.dart';
import '../notify/notification_service.dart';
import '../notify/outreach_runtime.dart';
import '../notify/review_runtime.dart' show reviewPayloadPrefix, validReviewId;
import '../notify/habit_reminder.dart'
    show
        checkInHabitFromNotification,
        habitReminderNotificationIdFor,
        kHabitReminderActionId,
        parseHabitReminderNotification;
import '../settings/model_pool_page.dart';
import '../settings/model_calls.dart';
import '../settings/settings_widgets.dart' show confirmChangedTodoUndo;
import '../today/daily_plan_page.dart' show DailyPlanPage;
import '../tokens/app_tokens.dart';
import 'attachment.dart';
import '../settings/briefing_preferences.dart';
import 'chat_controller.dart';
import 'composer_rules.dart';
import 'chat_state.dart';
import 'starter_scenarios.dart';
import 'voice_playback_service.dart';
import 'voice_submission.dart';
import 'widgets/chat_composer.dart';
import 'widgets/connect_ai_card.dart';
import 'widgets/degradation_banner.dart';
import 'widgets/message_bubble.dart';
import 'widgets/processing_indicator.dart';
import 'widgets/result_card.dart';
import 'widgets/record_quick_actions.dart';
import 'widgets/scroll_to_latest_fab.dart';
import 'widgets/starter_scenarios.dart';
import 'widgets/voice_recording_overlay.dart';

/// todo「撤销完成」的撤销硬窗口（AD-032 引入 5 秒；AD-034 放宽为 15 秒，
/// 与命令层 `todoUndoMs` **同源引用**（0≤elapsed<todoUndoMs）。UI 侧置灰只是
/// 提前提示，两侧不一致时以命令层拒绝为准；三入口（聊天/数据中心/通知）一致。
const Duration _undoWindow = Duration(milliseconds: todoUndoMs);

/// 超窗后的置灰提示（AD-032 · B08-3 UI 侧；与数据中心写入侧同源口径）。
///
/// 已完成待办详情页不提供编辑入口，因此只陈述撤销不可用，不承诺不可达操作
///（AUDIT-09）。
const String _undoExpiredHint = todoUndoExpiredCopy;

const String _emptyGuideTitle = '你好，今天想先处理什么？';
const String _emptyGuideSubtitle = '把一件小事交给我，剩下的慢慢来。';

/// 居中时间分割行的标签（方向 C 原型 `.ts`；AD-046 §四④ 覆盖 design-spec
/// §2.2 的「每条泡下时间戳」）。
///
/// 每组用户消息与回复共享一行；昨天用相对日期，同日后续组省去“今天”。
String chatDayDividerLabel(
  DateTime now,
  DateTime time, {
  bool includeToday = true,
}) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  final clock = '$hour:$minute';
  if (_sameDay(time, now)) return includeToday ? '今天 $clock' : clock;
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  if (_sameDay(time, yesterday)) return '昨天 $clock';
  final year = time.year == now.year ? '' : '${time.year}年';
  return '$year${time.month}月${time.day}日 $clock';
}

/// 两个时刻是否同一自然日。
bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// 消息流的一个槽位：要么是时间分割行，要么是条目（指向 [ChatState.entries]
/// 的下标）。条目序号与高亮 / 落点定位保持 1:1。
class _FlowItem {
  const _FlowItem.entry(this.entryIndex) : dividerLabel = null;
  const _FlowItem.divider(this.dividerLabel) : entryIndex = null;

  /// 条目下标（分割行槽位为 null）。
  final int? entryIndex;

  /// 分割行标签（条目槽位为 null）。
  final String? dividerLabel;
}

/// 输入超限的**就地提示**（CHAT-AC-04 / design-spec §2.7：输入上限 2000，超限
/// 就地提示「超出上限，请精简」、保留输入、禁发）。
///
/// ⚠️ **落位说明**：这句原本由输入区自己的计数行渲染（与「2001/2000」同行）；
///   胶囊输入栏 M6 重写 `chat_composer.dart` 时该分支被移除，而输入区不在本波
///   可写清单内 → 先由本页在**胶囊正上方**恢复同一句提示。判定仍走
///   `evaluateComposer`（输入区同一条纯规则，不另抄阈值）。待输入区所有者把
///   提示收回计数行后，本页这一行即可删除。
const String _overLimitHint = '超出上限，请精简';

/// 键盘、附件栏或多行草稿改变视口时，只有正在看最新消息的用户跟随底边。
class _ChatScrollPhysics extends ScrollPhysics {
  const _ChatScrollPhysics({super.parent});

  @override
  _ChatScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _ChatScrollPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (!isScrolling &&
        oldPosition.viewportDimension != newPosition.viewportDimension &&
        oldPosition.extentAfter < 0.5) {
      return newPosition.maxScrollExtent;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

/// 对话主界面。
class ChatPage extends ConsumerStatefulWidget {
  /// 构造对话页。
  const ChatPage({super.key});

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();
  bool _nearBottom = true;
  final GlobalKey _localCard = GlobalKey();
  final _reviewKeys = <String, GlobalKey>{};
  final _seenReviews = <String>{};
  var _reviewCheckQueued = false;

  void _scheduleReviewVisibility() {
    if (_reviewCheckQueued || _reviewKeys.isEmpty) return;
    _reviewCheckQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reviewCheckQueued = false;
      if (!mounted ||
          !_foreground ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final screen = MediaQuery.of(context);
      for (final entry in _reviewKeys.entries) {
        final item = entry.value.currentContext;
        if (item == null || _seenReviews.contains(entry.key)) continue;
        final box = item.findRenderObject();
        final viewport = Scrollable.maybeOf(item)?.context.findRenderObject();
        if (box is! RenderBox ||
            !box.hasSize ||
            viewport is! RenderBox ||
            !viewport.hasSize) {
          continue;
        }
        final top = box.localToGlobal(Offset.zero).dy;
        final viewTop = viewport.localToGlobal(Offset.zero).dy;
        final first = math.max(viewTop, screen.padding.top + 64);
        final last = math.min(
          viewTop + viewport.size.height,
          screen.size.height - screen.viewInsets.bottom - 90,
        );
        if (top < first || top + math.min(box.size.height, 48) > last) continue;
        final id = entry.key;
        _seenReviews.add(id);
        unawaited(
          ref.read(chatControllerProvider.notifier).reviewVisible(id).then((
            saved,
          ) {
            if (!saved) _seenReviews.remove(id);
          }, onError: (Object _) => _seenReviews.remove(id)),
        );
      }
    });
  }

  void _checkVisibleCard() {
    if (!mounted || !_foreground || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final box = _localCard.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final screen = MediaQuery.of(context);
    if (top < screen.padding.top ||
        top + 48 > screen.size.height - screen.viewInsets.bottom - 90) {
      return;
    }
    final card = ref
        .read(chatControllerProvider)
        .entries
        .where((e) => e.localAnswer?.visible != null)
        .lastOrNull;
    if (card != null) {
      unawaited(
        ref.read(chatControllerProvider.notifier).localVisible(card.id),
      );
    }
  }

  VoiceRecordingDisplay _recordingDisplay = VoiceRecordingDisplay.hidden;
  final _liveTranscript = ValueNotifier<String?>('');
  double? _historyAnchor;

  /// 冷启动定位中（**定位期间不触发「上滚加载更早」**，否则视口会被顶走；
  /// 这正是 G-02「重启后视口停在固定偏移」的成因）。
  bool _initialising = true;

  /// 多候选卡当前选中的行（卡片条目 id → 行号）。
  final Map<String, int> _selectedCandidate = <String, int>{};

  /// 当前**高亮**的条目 id（通知点击落点的短暂高亮 · PRO-AC-03）。
  String? _highlightedEntryId;

  /// 落点条目的 **GlobalKey**（用于 `Scrollable.ensureVisible` 精确滚动）。
  GlobalKey? _focusKey;

  /// 通知响应订阅（**点击落点**：运行中路径）。
  StreamSubscription<NotificationResponse>? _notifySub;

  /// **待处理的落点响应**（冷启动：历史装载完成前先攒着 · C-B6-06）。
  final List<String?> _pendingPayloads = <String?>[];

  /// 历史是否已装载完成（**落点处理的前置**：有卡必有滚动高亮）。
  bool _historyReady = false;
  Timer? _briefingTimer;
  bool _foreground = true;
  bool _connectCardDismissed = false;
  bool _showConnectedCard = false;

  void _scheduleBriefing() {
    _briefingTimer?.cancel();
    if (!_historyReady || !_foreground) return;
    final now = ref.read(briefingClockProvider)();
    final at = ref.read(briefingPreferencesProvider).value?.next(now);
    if (at == null) return;
    _briefingTimer = Timer(at.difference(now), () {
      if (!mounted || !_foreground) return;
      _scheduleBriefing();
      unawaited(
        ref.read(chatControllerProvider.notifier).deliverBriefingIfNeeded(),
      );
    });
  }

  /// 输入区当前的**待发送附件**（输入区经 `onAttachmentChanged` 回报；
  /// 发送时随 `send(attachments:)` 交给控制器，发完即清）。
  ///
  /// ⚠️ 只存元数据；正文与图片由控制器在发送当轮现读。
  List<ChatAttachment> _pendingAttachments = const <ChatAttachment>[];

  @override
  void initState() {
    super.initState();
    // ⚠️ **批 6 / client-notify-b6**：生命周期观察者（触发源①：前台 / 回前台）。
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _scrollController.addListener(_onScroll);
    // 通知点击落点（**运行中**路径；冷启动路径由 `NotificationService.init` 缓冲）。
    _notifySub = NotificationInbox.instance
        .responsesFor(NotificationTarget.chat)
        .listen(_onNotificationResponse);
    // 进入对话页读第一页历史（上滚分页的第一页）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = ref.read(chatControllerProvider.notifier);
      // ⚠️ **批 6 / client-notify-b6**：首帧**历史装载完成后**再判定简报闸
      //   （时机口径：当日首次进入对话）→ 随后跑一趟前台扫描。
      unawaited(() async {
        await controller.initHistory();
        if (!mounted) return;
        // ⚠️ **C-B6-06**：先处理冷启动攒下的落点响应（卡片在场）→ 再扫描与简报。
        await _drainPendingPayloads();
        if (!mounted) return;
        if (!_foreground) return;
        _scheduleBriefing();
        await controller.onAppResumed();
      }());
    });
  }

  @override
  void dispose() {
    _briefingTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_notifySub?.cancel());
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _liveTranscript.dispose();
    super.dispose();
  }

  /// 生命周期：**回前台** → 扫描 + 简报闸（proactive §1.2 触发源①）。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _scheduleReviewVisibility();
    final controller = ref.read(chatControllerProvider.notifier);
    controller.briefingForeground = _foreground;
    _scheduleBriefing();
    if (_foreground && _historyReady) {
      unawaited(_resumeChat(controller));
    }
  }

  Future<void> _resumeChat(ChatController controller) async {
    if (_pendingPayloads.isNotEmpty) await _drainPendingPayloads();
    if (mounted && _foreground) await controller.onAppResumed();
  }

  /// 通知响应 → **点击落点**（找卡片 / 现读合成 / 降级定位最新）。
  ///
  /// ⚠️ **批 6 · C-B6-06**：历史**未装载完成**时先攒着 → 装载完成后再处理
  ///   （冷启动点击通知时，合成卡必然在流里 → 滚动定位 + 高亮不丢）。
  /// ⚠️ **批 9 S5**（落点最小改动，注释登记）：todo 子通知的 payload 带
  ///   `todo-reminder|` 前缀——其落点归 `TodoDeepLinkScope` 的**本地详情深链**
  ///   （PRO-AC-27「不跳对话」），这里**不处理也不做降级定位**（否则 todo 点击
  ///   会在对话里白白触发一次「定位最新」）。
  void _onNotificationResponse(NotificationResponse response) {
    if (!mounted) return;
    final payload = response.payload;
    if (response.actionId == kHabitReminderActionId) {
      unawaited(_handleHabitReminderAction(response));
      return;
    }
    final habitReminder = parseHabitReminderNotification(payload);
    if (habitReminder != null &&
        response.notificationResponseType ==
            NotificationResponseType.selectedNotification) {
      _openHabitReminder(habitReminder.habitId);
      return;
    }
    if (payload != null && payload.startsWith('todo-reminder|')) {
      return;
    }
    if (!_historyReady ||
        (!_foreground &&
            (payload?.startsWith(reviewPayloadPrefix) == true ||
                payload?.startsWith(suggestionPrefix) == true ||
                payload?.startsWith('expiry-alert|scheduled-task:follow-') ==
                    true))) {
      _pendingPayloads.add(payload);
      return;
    }
    unawaited(
      ref
          .read(chatControllerProvider.notifier)
          .handleNotificationPayload(payload),
    );
  }

  Future<void> _handleHabitReminderAction(NotificationResponse response) async {
    final reminder = parseHabitReminderNotification(response.payload);
    if (reminder == null) return;
    final outcome = await checkInHabitFromNotification(
      reminder,
      store: ref.read(habitsCommandsProvider).store,
    );
    if (!mounted) return;
    if (outcome.ok) {
      await FlutterLocalNotificationsPlugin().cancel(
        id: habitReminderNotificationIdFor(reminder.habitId),
      );
    }
    _openHabitReminder(reminder.habitId);
  }

  void _openHabitReminder(String habitId) {
    if (!mounted || habitId.isEmpty) return;
    Navigator.of(context).push(
      IslandRoute<void>(
        builder: (_) =>
            ModuleDetailPage(module: DataCenterModule.habits, id: habitId),
      ),
    );
  }

  /// 历史装载完成后 → 处理攒着的落点响应（**冷启动路径**）。
  Future<void> _drainPendingPayloads() async {
    _historyReady = true;
    if (_pendingPayloads.isEmpty) return;
    final payloads = List<String?>.of(_pendingPayloads);
    _pendingPayloads.clear();
    final controller = ref.read(chatControllerProvider.notifier);
    for (final payload in payloads) {
      if (!_foreground &&
          (payload?.startsWith(reviewPayloadPrefix) == true ||
              payload?.startsWith(suggestionPrefix) == true ||
              payload?.startsWith('expiry-alert|scheduled-task:follow-') ==
                  true)) {
        _pendingPayloads.add(payload);
        continue;
      }
      await controller.handleNotificationPayload(payload);
    }
    if (!mounted) return;
    // 聚焦兜底：条目已在流里、但监听未挂上 → 补一次定位（PRO-AC-03 的视图面）。
    final focus = ref.read(alertFocusProvider);
    if (focus != null && focus.isNotEmpty) _focusEntry(focus);
  }

  /// 滚动监听：到底判定 + 上滚加载更早历史。
  void _onScroll() {
    if (!_scrollController.hasClients) return;
    _scheduleReviewVisibility();
    final position = _scrollController.position;
    final nearBottom = position.maxScrollExtent - position.pixels < 80;
    if (_localCard.currentContext != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisibleCard());
    }
    if (nearBottom != _nearBottom) {
      setState(() => _nearBottom = nearBottom);
    }
    if (nearBottom) {
      ref.read(chatControllerProvider.notifier).markRead();
    }
    if (_initialising) return;
    final state = ref.read(chatControllerProvider);
    if (position.pixels <= 80 && state.hasMoreHistory && !state.loadingOlder) {
      _loadOlder();
    }
  }

  /// 加载更早历史（保持滚动位置不跳动）。
  Future<void> _loadOlder() async {
    _historyAnchor = _scrollController.position.maxScrollExtent;
    await ref.read(chatControllerProvider.notifier).loadOlder();
  }

  /// **无动画直达最新**（G-02 冷启动定位）。
  ///
  /// ⚠️ **为什么不能只跳一次**：`ListView.builder` 的未布局项是**估算高度**
  ///   → 跳一次后真实高度落定、最大滚动范围会变 → 视口又不在底部了。
  ///   → 落定后再校一次，最多 3 次（校准后即停在底部）。
  ///
  /// 没有用户消息时从顶部阅读简报与引导，避免自动滚动把操作按钮推到灵岛下方。
  void _jumpToLatest(int attempt) {
    if (!mounted || !_scrollController.hasClients) return;
    final state = ref.read(chatControllerProvider);
    if (!state.entries.any((entry) => entry.role == ChatRole.user)) {
      _nearBottom = true;
      _finishInitialPositioning();
      return;
    }
    final position = _scrollController.position;
    final distance = position.maxScrollExtent - position.pixels;
    if (distance <= 0.5) {
      _finishInitialPositioning();
      return;
    }
    position.jumpTo(position.maxScrollExtent);
    if (attempt >= 3) {
      _finishInitialPositioning();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _jumpToLatest(attempt + 1);
    });
  }

  /// 初始定位完成（**解除「上滚加载更早」的抑制 + 清未读角标**）。
  void _finishInitialPositioning() {
    if (!_initialising) return;
    setState(() {
      _initialising = false;
    });
    ref.read(chatControllerProvider.notifier).markRead();
  }

  /// 滚到底部。
  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
    ref.read(chatControllerProvider.notifier).markRead();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final state = ref.watch(chatControllerProvider);
    ref.read(chatControllerProvider.notifier).localViewReady =
        _nearBottom && _recordingDisplay == VoiceRecordingDisplay.hidden;
    final availability = ref.watch(connectivityProvider);
    final showBanner =
        availability != AgentAvailability.normal &&
        availability != AgentAvailability.noKey;
    ref.listen(briefingPreferencesProvider, (previous, next) {
      _scheduleBriefing();
      if (previous?.hasValue == true &&
          next.hasValue &&
          _foreground &&
          _historyReady) {
        unawaited(
          ref.read(chatControllerProvider.notifier).deliverBriefingIfNeeded(),
        );
      }
    });
    ref.listen<ChatState>(chatControllerProvider, (previous, next) {
      if (previous == null) return;
      final grew = next.entries.length > previous.entries.length;
      if (!grew) {
        // A submitted voice message receives its transcript in place. Keep the
        // user at the latest content when that bubble grows, without adding an
        // unread count or a second message.
        if (!_initialising &&
            _nearBottom &&
            previous.entries.isNotEmpty &&
            next.entries.isNotEmpty &&
            previous.entries.last.id == next.entries.last.id &&
            previous.entries.last.text != next.entries.last.text) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scrollToBottom();
          });
        }
        return;
      }
      final prepended =
          previous.entries.isNotEmpty &&
          next.entries.first.id != previous.entries.first.id;
      if (prepended) {
        _keepScrollAnchor();
        return;
      }
      if (!_initialising) {
        if (_showEmptyGuide(next)) return;
        if (_nearBottom) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scrollToBottom();
          });
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(chatControllerProvider.notifier).addUnread();
        });
        return;
      }
      // 【G-02 · 冷启动定位最新】首屏装载完历史 → **无动画直达最新**
      // （design-spec §2.7「定位到最新消息，无滚动动画直达」）。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _jumpToLatest(0);
      });
    });

    // ⚠️ **批 6 / client-notify-b6**：通知点击落点 → **滚动定位 + 短暂高亮**
    //   （PRO-AC-03 / AF-6）。
    ref.listen<String?>(alertFocusProvider, (previous, next) {
      if (next == null || next.isEmpty) return;
      // 仅在确认来信仍存在并实际点击通知时返回对话，尊重正在编辑页面的退出保护。
      if ((validReviewId(next) || next.startsWith('local-')) &&
          ModalRoute.of(context)?.isCurrent == false) {
        Navigator.of(context).popUntil(
          (route) =>
              route.isFirst ||
              route.popDisposition == RoutePopDisposition.doNotPop,
        );
      }
      _focusEntry(next);
    });

    final hasFailedEntry = state.entries.any(
      (entry) =>
          entry.role == ChatRole.user && entry.status == ChatStatus.failed,
    );
    // 超限判定走输入区同一条纯规则（`evaluateComposer`；语音可用性不参与超限
    // 判定，按 false 传入）——本页只负责把这句就地提示显示出来，见
    // [_overLimitHint] 的落位说明。
    final overLimit = evaluateComposer(
      text: state.draft,
      voiceAvailable: false,
    ).overLimit;
    final safeTop = MediaQuery.paddingOf(context).top;
    final islandTop = safeTop + 8;
    final onlyLocal = ref.watch(privateModeProvider);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _statusBarStyle(context),
      child: Stack(
        key: const Key('chat-page-layers'),
        fit: StackFit.expand,
        children: <Widget>[
          Scaffold(
            // 方向 C（C1）：对话页底 = 独立 bg-chat 令牌（原型 .chat 纯白）。
            backgroundColor: tokens.color('bg-chat'),
            body: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ChatComposer(
                  layoutBuilder: (composer, capsuleTopPadding) => Column(
                    children: <Widget>[
                      Expanded(
                        child: _buildMessageViewport(
                          state,
                          availability,
                          tokens,
                          capsuleTopPadding: overLimit
                              ? null
                              : capsuleTopPadding,
                        ),
                      ),
                      if (overLimit)
                        Padding(
                          key: const Key('chat-overlimit-hint'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sp4,
                          ),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              _overLimitHint,
                              style: TextStyle(
                                fontSize: AppFontScale.bodySmall.size,
                                color: tokens.color('danger'),
                              ),
                            ),
                          ),
                        ),
                      composer,
                    ],
                  ),
                  initialText: state.draft,
                  voiceAvailability: availability,
                  onDraftChanged: (value, _) =>
                      ref.read(chatControllerProvider.notifier).setDraft(value),
                  onSend: (value, origin) => _onSend(context, value, origin),
                  onVoiceSubmitted: _onVoiceSubmitted,
                  onTranscript: (text) => _liveTranscript.value = text,
                  onRecordingChanged: (display) {
                    if (!mounted || display == _recordingDisplay) return;
                    if (display == VoiceRecordingDisplay.hidden) {
                      _liveTranscript.value = '';
                    }
                    IslandLayer.of(context)
                        ?.setRecording(display != VoiceRecordingDisplay.hidden);
                    setState(() => _recordingDisplay = display);
                  },
                  onAttachmentChanged: (attachments) {
                    if (!mounted) return;
                    setState(() => _pendingAttachments = attachments);
                  },
                ),
                Positioned(
                  top: islandTop,
                  right: 0,
                  child: Semantics(
                    toggled: onlyLocal,
                    label: '本次仅本机',
                    button: true,
                    child: Tooltip(
                      message: '本次仅本机，禁止发送录音、问题和资料给云端',
                      child: InkWell(
                        key: const Key('chat-only-local'),
                        customBorder: const CircleBorder(),
                        onTap: () {
                          ref
                              .read(privateModeProvider.notifier)
                              .setEnabled(!onlyLocal);
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(
                                  onlyLocal
                                      ? '下一条按已选模型处理。'
                                      : '本次仅本机。录音、问题和资料均不上传，提交后开关自动关闭。',
                                ),
                              ),
                            );
                        },
                        child: Container(
                          width: 44,
                          height: 46,
                          decoration: onlyLocal
                              ? BoxDecoration(
                                  color: tokens.color('blue-bg'),
                                  shape: BoxShape.circle,
                                )
                              : null,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              LineIcon(
                                onlyLocal ? 'lock' : 'shield',
                                size: 18,
                                color: tokens.color(
                                  onlyLocal ? 'blue-d' : 'sub',
                                ),
                              ),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    onlyLocal ? '仅本机' : '隐私',
                                    style: TextStyle(
                                      fontSize: AppFontScale.micro.size,
                                      color: tokens.color(
                                        onlyLocal ? 'blue-d' : 'sub',
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (showBanner)
                  Positioned(
                    top: islandTop + 54,
                    left: 0,
                    right: 0,
                    child: DegradationBanner(
                      availability: availability,
                      retryAvailable: hasFailedEntry,
                      onAction: () => _onBannerAction(context, availability),
                    ),
                  ),
                if (IslandLayer.of(context) == null &&
                    ModalRoute.of(context) != null)
                  Positioned(
                    top: islandTop,
                    left: 0,
                    right: 0,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: IslandDock(route: ModalRoute.of(context)!),
                    ),
                  ),
              ],
            ),
          ),
          if (_recordingDisplay != VoiceRecordingDisplay.hidden)
            Positioned.fill(
              // 浮层位于 Scaffold 外，显式提供主题文字基线，避免继承诊断下划线。
              child: DefaultTextStyle(
                style: Theme.of(context).textTheme.bodyMedium!,
                child: ValueListenableBuilder<String?>(
                  valueListenable: _liveTranscript,
                  builder: (context, text, _) => VoiceRecordingOverlay(
                    transcript: text,
                    cancelArmed:
                        _recordingDisplay == VoiceRecordingDisplay.cancelArmed,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 状态栏样式（**顶栏移除后由本页接管**；四字段写法与原 AppBar 同源）。
  ///
  /// · `statusBarColor` 透明且关闭 Android 对比度强制 → 滚动消息与渐隐
  ///   实际透到状态栏后面（否则系统会再垫一层白色 scrim）；
  /// · 图标 / 文字明暗随主题（深色主题亮字、浅色主题暗字）；
  /// · 对比度加制取基线常量的同名字段。
  ///
  /// ⚠️ **不得整份套用** `SystemUiOverlayStyle.light / dark`：两个常量都带
  ///   `systemNavigationBarColor`，会改动系统导航栏颜色（超出本页职责）。
  SystemUiOverlayStyle _statusBarStyle(BuildContext context) {
    final base = Theme.of(context).brightness == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: base.statusBarIconBrightness,
      statusBarBrightness: base.statusBarBrightness,
      systemStatusBarContrastEnforced: false,
    );
  }

  /// 发送入口（**手打与语音直发共用**）。
  ///
  /// ⚠️ **本地导航命令先行**：`send()` 在入口同步做本地文法识别（纯本地正则 +
  ///   词表，零模型、零网络 → 无密钥与离线均可用）——命中时控制器**不追加消息、
  ///   不写历史、不动待确认项、不进 LLM 队列**，只返回目标 → 这里直接跳转；
  ///   未命中按普通对话发送，行为不变。
  /// ⚠️ 导航**不产生任何对话消息或卡片**（避免留下无意义历史）；草稿由输入区
  ///   既有路径清空（`_send` 先调 onSend 再清控制器）。
  /// ⚠️ 带附件时控制器**不识别导航指令**（按普通消息发送）；附件随发送交给
  ///   控制器后即清（手打与语音直发同一条路径）。
  void _onSend(BuildContext context, String value, DraftOrigin origin) {
    if (_showConnectedCard) _showConnectedCard = false;
    final attachments = _pendingAttachments;
    _pendingAttachments = const <ChatAttachment>[];
    final target = ref
        .read(chatControllerProvider.notifier)
        .send(
          value,
          source: origin == DraftOrigin.voice
              ? RecordSource.voice
              : RecordSource.chat,
          attachments: attachments,
        );
    if (target != null) _open(context, target.route);
  }

  /// Release commits the message immediately; recognition updates that same
  /// entry later. Snapshot the attachment before the composer clears its UI.
  void _onVoiceSubmitted(VoiceSubmission submission) {
    if (_showConnectedCard) _showConnectedCard = false;
    final attachments = _pendingAttachments;
    _pendingAttachments = const <ChatAttachment>[];
    final completion = ref
        .read(chatControllerProvider.notifier)
        .sendVoice(submission, attachments: attachments);
    unawaited(
      completion.then((target) {
        if (mounted && target != null) _open(context, target.route);
      }),
    );
  }

  /// 跳转到命名路由（设置 / 数据中心）。
  ///
  /// ⚠️ **只在对话页仍是当前路由时入栈**：同一句导航命令连发（或转场期间重复
  ///   触发）时 `isCurrent` 已为 false → 不叠出第二页（导航只跳一次）。
  void _open(BuildContext context, String route) {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pushNamed(route);
  }

  /// 从模型管理返回时，仅在文字对话已有可用模型时提示已连接。
  Future<void> _openConnectAi() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context)
        .push<void>(IslandRoute<void>(builder: (_) => const ModelPoolPage()));
    if (!mounted) return;
    final ready = await ref.read(textModelReadyProvider.future);
    if (mounted && ready) {
      setState(() {
        _connectCardDismissed = false;
        _showConnectedCard = true;
      });
    }
  }

  /// 横幅动作：无 key → 去设置；断网 / 降级 → **重发最近一条失败消息**。
  ///
  /// ⚠️ **B05-2 / S05-5**：旧实现只 `markRead()` 清未读角标（死按钮）；
  ///   现接控制器真实重试。没有失败条目时该按钮已被 `retryAvailable=false`
  ///   隐藏（见 build），不会走到空分支。
  void _onBannerAction(BuildContext context, AgentAvailability availability) {
    switch (availability) {
      case AgentAvailability.noKey:
        _open(context, '/settings');
      case AgentAvailability.offline:
      case AgentAvailability.llmDegraded:
        ref.read(chatControllerProvider.notifier).retryLatestFailed();
      case AgentAvailability.normal:
        break;
    }
  }

  /// 降级横幅在顶部预留的高度，灵动岛和消息流都从其下方开始。
  static const double _degradedBannerReserve = 72;

  bool _showEmptyGuide(ChatState state) {
    return state.historyError == null &&
        !state.hasMoreHistory &&
        !state.loadingOlder &&
        !state.entries.any((entry) => entry.role == ChatRole.user);
  }

  Widget _buildMessageViewport(
    ChatState state,
    AgentAvailability availability,
    AppTokenSet tokens, {
    required double? capsuleTopPadding,
  }) {
    const fadeDepth = 51.0;
    final overlap = capsuleTopPadding == null
        ? 0.0
        : capsuleTopPadding + fadeDepth;
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportHeight = constraints.maxHeight + overlap;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: <Widget>[
            // 将列表绘制到胶囊的圆角后方，底部留白让最新一条停在输入区上方。
            OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: viewportHeight,
              maxHeight: viewportHeight,
              child: ShaderMask(
                key: const Key('chat-message-fade'),
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) {
                  final fadeStart = overlap == 0
                      ? 1.0
                      : 1 - fadeDepth / bounds.height;
                  return LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const <Color>[
                      Colors.transparent,
                      Colors.black,
                      Colors.black,
                      Colors.transparent,
                    ],
                    stops: overlap == 0
                        ? const <double>[0, 0.18, 1, 1]
                        : <double>[0, fadeStart.clamp(0, 0.18), fadeStart, 1],
                  ).createShader(bounds);
                },
                child: _buildFlow(
                  state,
                  availability,
                  tokens,
                  overlap: overlap,
                ),
              ),
            ),
            _buildFabOverlay(
              visible: !_nearBottom && state.entries.isNotEmpty,
              unread: state.unread,
              onPressed: _scrollToBottom,
            ),
          ],
        );
      },
    );
  }

  /// 顶部为空态引导或历史提示，随后按天展示消息、简报和处理状态。
  ///
  /// ⚠️ **方向 C（AD-046 §四④）**：每条气泡不再带 micro 时间戳，时间呈
  ///   **居中分割行**——按天边界插入（[chatDayDividerLabel]）。
  Widget _buildFlow(
    ChatState state,
    AgentAvailability availability,
    AppTokenSet tokens, {
    required double overlap,
  }) {
    // ⚠️ **B05-3 / C03-4**：空流引导按可用性与读取状态分态——
    //   只在「条目为空 **且** 历史读取没有失败」时渲染引导；
    //   读失败只留错误行（§2.7「不说空会话」，错误行与引导同屏互相矛盾）。
    // The automatic daily briefing can be the first entry. It must not hide
    // the first-use examples before the user has sent their first message.
    final showGuide = _showEmptyGuide(state);
    final textReady =
        showGuide && ref.watch(textModelReadyProvider).asData?.value == true;
    final waitingForVoice = state.entries.any(
      (e) => e.voiceStatus != null && e.status == ChatStatus.queued,
    );
    final replying = state.entries.any(
      (e) =>
          e.role == ChatRole.agent &&
          e.status == ChatStatus.streaming &&
          e.text.isNotEmpty,
    );
    final extra = waitingForVoice || (state.processing && !replying) ? 1 : 0;
    final items = _flowItems(state);
    final reviewIds = state.entries
        .where((e) => validReviewId(e.id))
        .map((e) => e.id)
        .toSet();
    _reviewKeys.removeWhere((id, _) => !reviewIds.contains(id));
    _seenReviews.retainAll(reviewIds);
    final showBanner =
        availability != AgentAvailability.normal &&
        availability != AgentAvailability.noKey;
    final bannerTopPadding =
        MediaQuery.paddingOf(context).top +
        (showBanner ? _degradedBannerReserve : 0.0);
    return ListView.builder(
      key: const Key('chat-message-list'),
      controller: _scrollController,
      physics: showGuide ? null : const _ChatScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        64 + bannerTopPadding,
        AppSpacing.sp4,
        AppSpacing.sp3 + overlap,
      ),
      itemCount: items.length + 1 + extra,
      itemBuilder: (context, index) {
        if (index == 0) {
          return showGuide
              ? _buildEmptyGuide(textReady, availability, tokens)
              : _buildHistoryHeader(state, tokens);
        }
        final slot = index - 1;
        if (slot >= items.length) {
          final queued = state.entries.where(
            (e) => e.role == ChatRole.user && e.status == ChatStatus.queued,
          );
          return ProcessingIndicator(
            message:
                queued.firstOrNull?.voiceStatus == VoiceMessageStatus.processing
                ? '正在识别语音…'
                : queued.isNotEmpty
                ? '等上一条处理完…'
                : '正在思考…',
          );
        }
        final item = items[slot];
        final label = item.dividerLabel;
        if (label != null) {
          return Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 10),
            child: Text(
              label,
              key: Key('chat-day-divider-$slot'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                color: tokens.color('sub'),
              ),
            ),
          );
        }
        final offset = item.entryIndex!;
        final entry = state.entries[offset];
        final timing = modelCalls.timing(entry.id);
        if (timing != null && timing[TurnStage.frame] == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            timing.mark(TurnStage.frame);
          });
        }
        final answer = entry.localAnswer;
        if (answer != null) {
          return _highlight(
            entry.id,
            Builder(
              builder: (context) {
                if (answer.visible != null) {
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => _checkVisibleCard(),
                  );
                }
                return Card(
                  key: _localCard,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText(answer.text),
                        if (answer.actions.isNotEmpty)
                          const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final label in answer.actions.keys)
                              OutlinedButton(
                                onPressed: () async {
                                  final controller = ref.read(
                                    chatControllerProvider.notifier,
                                  );
                                  final editor = controller.takeEditor(
                                    entry.id,
                                    label,
                                  );
                                  if (editor == null) {
                                    await controller.chooseLocal(
                                      entry.id,
                                      label,
                                    );
                                    return;
                                  }
                                  final result = await Navigator.of(context)
                                      .push<ToolResult>(
                                        MaterialPageRoute(
                                          builder: (_) => LocalActionEditor(
                                            action: editor.$1,
                                            source: editor.$2,
                                          ),
                                        ),
                                      );
                                  if (result != null && mounted) {
                                    controller.showEditorResult(result);
                                  }
                                },
                                child: Text(label),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            tokens,
          );
        }
        // 结果卡片：**占满内容宽，不用气泡包裹**（design-spec §2.3）。
        if (entry.card != null) {
          return _highlight(entry.id, _buildCard(entry, entry.card!), tokens);
        }
        Widget bubble = MessageBubble(
          entry: entry,
          onRetry: () =>
              ref.read(chatControllerProvider.notifier).retry(entry.id),
          onAbandon: () =>
              ref.read(chatControllerProvider.notifier).abandon(entry.id),
          voicePlayback: ref.read(voicePlaybackServiceProvider),
        );
        if (validReviewId(entry.id)) {
          bubble = KeyedSubtree(
            key: _reviewKeys.putIfAbsent(entry.id, GlobalKey.new),
            child: bubble,
          );
          _scheduleReviewVisibility();
        }
        return _highlight(entry.id, bubble, tokens);
      },
    );
  }

  /// 用户消息开始一组；助手文本与结果卡随组。分页首项也标时间，
  /// 助手回复跨自然日时额外分隔，条目 id 与落点定位仍保持一一对应。
  List<_FlowItem> _flowItems(ChatState state) {
    final now = coreNow();
    final items = <_FlowItem>[];
    for (var i = 0; i < state.entries.length; i++) {
      final entry = state.entries[i];
      final created = entry.createdAt;
      final first = i == 0;
      final crossedDay =
          !first && !_sameDay(state.entries[i - 1].createdAt, created);
      if (first || entry.role == ChatRole.user || crossedDay) {
        items.add(
          _FlowItem.divider(
            chatDayDividerLabel(
              now,
              created,
              includeToday: first || crossedDay,
            ),
          ),
        );
      }
      items.add(_FlowItem.entry(i));
    }
    return items;
  }

  /// 落点**高亮**（短暂；通知点击落点后标出那一条 · PRO-AC-03）。
  Widget _highlight(String entryId, Widget child, AppTokenSet tokens) {
    if (_highlightedEntryId != entryId) return child;
    final key = _focusKey;
    final body = key == null ? child : KeyedSubtree(key: key, child: child);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.all(tokens.radius('r-md')),
        border: Border.all(color: tokens.color('blue-d'), width: 1.5),
        color: tokens.color('block'),
      ),
      padding: const EdgeInsets.all(4),
      child: body,
    );
  }

  /// 落点聚焦 → 滚动定位到该条目 + 短暂高亮。
  ///
  /// ⚠️ **条目可能尚未构建**（长列表）→ 先粗定位再 `ensureVisible`。
  void _focusEntry(String entryId) {
    final state = ref.read(chatControllerProvider);
    final index = state.entries.indexWhere((entry) => entry.id == entryId);
    if (index < 0) return;
    final key = GlobalKey();
    setState(() {
      _focusKey = key;
      _highlightedEntryId = entryId;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = key.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 250),
          alignment: 0.35,
        );
        return;
      }
      if (!_scrollController.hasClients) return;
      final max = _scrollController.position.maxScrollExtent;
      // 新来信可能在几张高度不定的简报之后，按行高估算会停在屏幕外。
      final estimate = index == state.entries.length - 1
          ? max
          : (index * 96).toDouble().clamp(0.0, max).toDouble();
      _scrollController.jumpTo(estimate);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = key.currentContext;
        if (ctx == null) return;
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 250),
          alignment: 0.35,
        );
      });
    });
    // 高亮 2 秒后撤掉（**短暂高亮**，不长期打扰）。
    unawaited(
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (!mounted) return;
        if (_highlightedEntryId != entryId) return;
        setState(() {
          _highlightedEntryId = null;
          _focusKey = null;
        });
      }),
    );
  }

  /// 结果卡片（结果 / 查询 / 多候选 / 待确认 / kit）。
  ///
  /// ⚠️ **B08-3（AD-032 引入 5 秒，AD-034 放宽为 15 秒）**：todo「撤销完成」卡接
  ///   **撤销硬窗口**——
  ///   窗口内可点（控制器走 `todo.uncomplete`，命令层同窗校验）；
  ///   超窗置灰并提示「已超时，可在数据中心编辑这条待办」（S10-2 契约定稿
  ///   文案；置灰只是提前提示，两侧不一致时以命令层拒绝为准）。窗口判定用
  ///   **卡片条目完成时刻**（条目 createdAt ≈ 工具落库完成时刻）。
  Widget _buildCard(ChatEntry entry, CardPayload card) {
    if (card.module == CardModule.briefing && card.kind == CardKind.result) {
      return _BriefingReceipt(id: entry.id, card: card);
    }
    final isTodoUndoCard = card.actions.any(
      (action) =>
          action.id == 'undo' && action.payload['module']?.toString() == 'todo',
    );
    if (!isTodoUndoCard) {
      return _resultCard(entry, card);
    }
    return _UndoWindowGate(
      completedAt: entry.createdAt,
      builder: (bool withinWindow) => _resultCard(
        entry,
        card,
        disabledActionIds: withinWindow ? null : const <String>{'undo'},
        disabledHint: withinWindow ? null : _undoExpiredHint,
      ),
    );
  }

  /// 组装 ResultCard（撤销窗口态的置灰参数可缺省）。
  Widget _resultCard(
    ChatEntry entry,
    CardPayload card, {
    Set<String>? disabledActionIds,
    String? disabledHint,
  }) {
    return ResultCard(
      card: card,
      selectedRowIndex: _selectedCandidate[entry.id],
      onSelectRow: entry.historyReadOnly
          ? null
          : (index) {
              setState(() => _selectedCandidate[entry.id] = index);
            },
      onAction: entry.historyReadOnly
          ? null
          : (action) => _onCardAction(entry, action),
      disabledActionIds: disabledActionIds,
      disabledHint: disabledHint,
      recordActionBuilder: card.supportsRecordActions
          ? (id) => RecordQuickActions(
              key: ValueKey('quick-${entry.id}-${card.module.name}-$id'),
              module: card.module,
              id: id,
            )
          : null,
    );
  }

  /// 「回到最新」浮钮的**覆盖层**（2026-12-07-c-5，用户参考图：单个浮动箭头）。
  ///
  /// 浮钮在输入区上方居中，不随消息一起滚动或渐隐。
  Widget _buildFabOverlay({
    required bool visible,
    required int unread,
    required VoidCallback onPressed,
  }) {
    return Align(
      key: const Key('chat-fab-overlay'),
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: ScrollToLatestFab(
          visible: visible,
          unread: unread,
          onPressed: onPressed,
        ),
      ),
    );
  }

  /// 导航前清除输入框焦点，避免返回时系统恢复输入法。
  void _onCardAction(ChatEntry entry, CardAction action) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (action.id == 'link_undo') {
      unawaited(
        ref
            .read(chatControllerProvider.notifier)
            .handleLinkAction(
              action.id,
              action.payload['linkId']?.toString() ?? '',
              confirmChanged: (changes) =>
                  confirmChangedTodoUndo(context, changes),
            ),
      );
      return;
    }
    if (action.id == 'confirm_accept') {
      final key = action.payload['confirmationId']?.toString() ?? '';
      final pending = ref.read(confirmationRegistryProvider).byId(key);
      final tool = pending?.toolId.split('.');
      final id = pending?.targetId;
      if (tool != null &&
          tool.length == 2 &&
          tool.last == 'delete' &&
          id != null) {
        final module = _moduleOf(tool.first);
        if (module != null) {
          unawaited(_confirmDeletion(module, id, key));
          return;
        }
      }
    }
    if (action.id == 'view_habits') {
      Navigator.of(context).push(
        IslandRoute<void>(
          builder: (_) => const ModuleListPage(module: DataCenterModule.habits),
        ),
      );
      return;
    }
    if (action.id == 'open_today') {
      _open(context, '/today');
      return;
    }
    if (action.id == 'edit') {
      final module = _moduleOf(action.payload['module']?.toString() ?? '');
      final id = action.payload['id']?.toString() ?? '';
      if (module == null || id.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('这张卡片没有可编辑的原记录，请到数据中心查看。')),
        );
        return;
      }
      unawaited(_editRecord(module, id));
      return;
    }
    if (action.id == 'view') {
      // 【批 3】结果卡片「查看」→ **深链直达对应详情页**（design-spec §4.1）。
      final module = action.payload['module']?.toString() ?? '';
      final id = action.payload['id']?.toString() ?? '';
      final target = _moduleOf(module);
      if (target != null && id.isNotEmpty) {
        Navigator.of(context).push(
          IslandRoute<void>(
            builder: (BuildContext context) =>
                ModuleDetailPage(module: target, id: id),
          ),
        );
        return;
      }
      Navigator.of(context).pushNamed('/data-center');
      return;
    }
    if (action.id == 'candidates_confirm') {
      final index = _selectedCandidate[entry.id];
      if (index == null) return;
      ref
          .read(chatControllerProvider.notifier)
          .onSelectCandidate(entry.id, index);
      return;
    }
    if (action.id == ritualOpenPlanActionId) {
      // P1-A 晨间卡「查看今日规划」（评审 C1）：视图层负责导航；控制器
      // 不持有 Navigator，所以这里直接打开（与 open_today 同层）。
      Navigator.of(context)
          .push(IslandRoute<void>(builder: (_) => const DailyPlanPage()));
      return;
    }
    ref.read(chatControllerProvider.notifier).onCardAction(action);
  }

  /// 用确认单绑定的记录准备撤销，实际删除仍由原工具执行。
  Future<void> _confirmDeletion(
    DataCenterModule module,
    String id,
    String confirmation,
  ) async {
    final outcome = await confirmAndDeleteDataCenterRecord(
      context: context,
      ref: ref,
      module: module,
      id: id,
      executeConfirmedTool: () =>
          ref.read(chatControllerProvider.notifier).confirmAndRun(confirmation),
    );
    if (!mounted ||
        outcome.deleted ||
        outcome.kind == RecordDeleteOutcomeKind.cancelled) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(outcome.message ?? '未找到原记录，请重新查询。')));
  }

  /// 按原记录 ID 编辑，成功后打开详情，保留对话中的原始回执。
  Future<void> _editRecord(DataCenterModule module, String id) async {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final saved = await Navigator.of(context).push<bool>(
      IslandRoute<bool>(
        builder: (context) => ModuleFormPage(module: module, id: id),
      ),
    );
    if (!mounted || saved != true) return;
    await Navigator.of(context).push<void>(
      IslandRoute<void>(
        builder: (context) => ModuleDetailPage(module: module, id: id),
      ),
    );
  }

  /// 顶部：更早历史提示 / 加载中 / 到底提示。
  Widget _buildHistoryHeader(ChatState state, AppTokenSet tokens) {
    if (state.historyError != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          state.historyError!,
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            color: tokens.color('danger'),
          ),
        ),
      );
    }
    if (state.loadingOlder) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          '正在加载更早消息…',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            color: tokens.color('sub'),
          ),
        ),
      );
    }
    if (!state.hasMoreHistory) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          '没有更早的消息了',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            color: tokens.color('sub'),
          ),
        ),
      );
    }
    return const SizedBox(height: 12);
  }

  Widget _buildEmptyGuide(
    bool textReady,
    AgentAvailability availability,
    AppTokenSet tokens,
  ) {
    if (!textReady && !_connectCardDismissed) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ConnectAiCard(
          connected: false,
          onPrimary: _openConnectAi,
          onLocal: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => const LocalAssistantEntry(showModels: true),
            ),
          ),
          onSkip: () => setState(() => _connectCardDismissed = true),
        ),
      );
    }
    if (textReady && _showConnectedCard && !_connectCardDismissed) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ConnectAiCard(
          connected: true,
          onPrimary: () => setState(() {
            _showConnectedCard = false;
            _connectCardDismissed = true;
          }),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            _emptyGuideTitle,
            key: const Key('chat-empty-title'),
            textAlign: TextAlign.start,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              height: 1.35,
              letterSpacing: -0.88,
              color: tokens.color('text'),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _emptyGuideSubtitle,
            key: const Key('chat-empty-subtitle'),
            textAlign: TextAlign.start,
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              height: AppFontScale.micro.lineHeight,
              color: tokens.color('sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp4),
          StarterScenarios(
            scenarios: starterScenarios(
              fullConversation:
                  textReady && availability == AgentAvailability.normal,
              today: coreNow(),
            ),
            disabled:
                ref.watch(chatControllerProvider).draft.isNotEmpty ||
                _pendingAttachments.isNotEmpty,
            onSelected: (scenario) {
              final controller = ref.read(chatControllerProvider.notifier);
              if (ref.read(chatControllerProvider).draft.isNotEmpty ||
                  _pendingAttachments.isNotEmpty) {
                return;
              }
              controller.setDraft(scenario.draft);
            },
          ),
        ],
      ),
    );
  }

  /// 卡片模块名 → 数据中心模块（**不认识的一律回首页**）。
  ///
  /// ⚠️ **S05-1**：补 notes / habits 分支——批 9 两个新域的「查看」
  ///   从「落八入口首页」改为**直达该条详情**（§2.3 第 6 条 / §4.1；
  ///   ModuleDetailPage 八模块均支持按 id 定位）。
  DataCenterModule? _moduleOf(String module) {
    switch (module) {
      case 'expiry':
        return DataCenterModule.expiry;
      case 'ledger':
        return DataCenterModule.ledger;
      case 'todo':
        return DataCenterModule.todo;
      case 'weight':
        return DataCenterModule.weight;
      case 'notes':
        return DataCenterModule.notes;
      case 'habit':
      case 'habits':
        return DataCenterModule.habits;
      case 'schedule':
        return DataCenterModule.schedule;
      case 'sleep':
        return DataCenterModule.sleep;
      default:
        return null;
    }
  }

  /// 保持滚动位置（更早历史加载完成后）。
  void _keepScrollAnchor() {
    final anchor = _historyAnchor;
    if (anchor == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      final delta = position.maxScrollExtent - anchor;
      if (delta > 0) position.jumpTo(position.pixels + delta);
    });
  }
}

/// todo「撤销完成」的撤销硬窗口闸（B08-3 · AD-032 UI 侧；AD-034 放宽 15 秒）。
///
/// 窗口内 `builder(true)`（可点）；窗口到点自动重建 → `builder(false)`
/// （置灰 + 提示）。窗口基准 = 卡片条目的完成时刻（`completedAt`）。
class _UndoWindowGate extends StatefulWidget {
  /// 构造窗口闸。
  const _UndoWindowGate({required this.completedAt, required this.builder});

  /// 卡片条目完成时刻（窗口起点）。
  final DateTime completedAt;

  /// 窗口状态 → 卡片（true = 窗口内可点）。
  final Widget Function(bool withinWindow) builder;

  @override
  State<_UndoWindowGate> createState() => _UndoWindowGateState();
}

class _UndoWindowGateState extends State<_UndoWindowGate> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(covariant _UndoWindowGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.completedAt != widget.completedAt) _arm();
  }

  /// 到点再置灰（已过窗的卡片直接呈现置灰态，不空排计时器）。
  void _arm() {
    _timer?.cancel();
    final elapsed = DateTime.now().difference(widget.completedAt);
    if (elapsed >= _undoWindow) return;
    _timer = Timer(_undoWindow - elapsed, () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final withinWindow =
        DateTime.now().difference(widget.completedAt) < _undoWindow;
    return widget.builder(withinWindow);
  }
}

class _BriefingReceipt extends ConsumerWidget {
  const _BriefingReceipt({required this.id, required this.card});
  final String id;
  final CardPayload card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(chatControllerProvider.notifier);
    final pending = controller.briefingProposalId == id;
    final prefs = ref.watch(briefingPreferencesProvider).value;
    final undo = prefs?.undo;
    final canUndo =
        undo != null &&
        undo.id == id &&
        !prefs!.needsReset(undo.before.period) &&
        prefs.configs[undo.before.period]?.version == undo.version;
    final expired = prefs != null && card.statusLabel == '已更新' && !canUndo;
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  card.summary,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                expired
                    ? '撤销已失效'
                    : canUndo
                    ? '已更新'
                    : card.statusLabel,
                style: TextStyle(fontSize: 12, color: tokens.color('green')),
              ),
            ],
          ),
          for (final field in card.fields)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text(
                    field.label,
                    style: TextStyle(color: tokens.color('sub')),
                  ),
                  Text(field.value),
                ],
              ),
            ),
          if (expired) const Text('简报设置已变更或撤销记录不可用。'),
          if (pending || canUndo)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                spacing: 10,
                children: [
                  if (pending) ...[
                    FilledButton(
                      onPressed: () => controller.changeBriefing(id, 'apply'),
                      child: const Text('确认修改'),
                    ),
                    TextButton(
                      onPressed: () => controller.changeBriefing(id, 'cancel'),
                      child: const Text('取消'),
                    ),
                  ] else if (canUndo)
                    OutlinedButton(
                      onPressed: () => controller.changeBriefing(id, 'undo'),
                      child: const Text('撤销修改'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
