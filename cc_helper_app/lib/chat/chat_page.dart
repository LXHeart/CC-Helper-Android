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

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/cards.dart';
import '../agent/daily_ritual.dart' show ritualOpenPlanActionId;
import '../brand/brand_card.dart';
import '../agent/domain_models.dart';
import '../core_logic/core/core.dart' show coreNow;
import '../core_logic/todo/todo.dart';
import '../data_center/data_center_models.dart';
import '../data_center/dc_writes.dart' show todoUndoExpiredCopy;
import '../data_center/module_detail_page.dart';
import '../data_center/module_form_page.dart';
import '../ai/llm_client.dart';
import '../notify/notification_service.dart';
import '../today/daily_plan_page.dart' show DailyPlanPage;
import '../tokens/app_tokens.dart';
import 'attachment.dart';
import 'chat_controller.dart';
import 'composer_rules.dart';
import 'prompts.dart';
import 'chat_state.dart';
import 'starter_scenarios.dart';
import 'voice_playback_service.dart';
import 'voice_submission.dart';
import 'widgets/brand_mascot_overlay.dart';
import 'widgets/chat_composer.dart';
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

/// 有 key 空流的中性欢迎句已被方向 C 空态 hero 替代（原型 `chat-empty`：
/// 居中 logo + 「我是 CC」+ 副标），无密钥引导文案仍在 `ChatCopy.noKeyGuide`。

/// 空态引导里的**页面入口提示行**（无密钥与有密钥两种空态都常驻）。
///
/// ⚠️ 顶栏移除后，设置 / 数据中心的入口藏进对话 → 用一句固定提示保证入口
///   仍可发现。与 [ChatCopy] 的落位口径同上：先落本文件私有常量。
const String _emptyGuideNavHint = '直接对我说「打开设置」或「打开数据中心」，我来帮你打开。';

/// 空态 hero 副标（方向 C 原型 `chat-empty` `.hs`；八域口径如实列举）。
const String _emptyGuideSubtitle = '记账、待办、物品保质期、体重、笔记、习惯、日程、睡眠，都可以直接对我说。';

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

/// 不记模式（设计 1.3.5）开启时、输入区上方的**常驻提示行**。
///
/// 范围口径与设置页「对话」组的说明行一致（不存记忆、不进历史、不进备份）；
/// 「你确认过的业务操作照常生效」属设置页说明行的补充，常驻提示行按一行长度
/// 只列三项。
const String _incognitoHint = '不记模式：这次对话不存记忆、不进历史、不进备份';

/// 不记模式的**即时状态反馈**（设计 1.3.5：开启 / 关闭都要有明确反馈，
/// 不静默切换）。
///
/// ⚠️ 反馈只走临时 SnackBar：**不往消息流里写系统消息**——设计 1.4 明确不在
///   任何 UI 留「你刚才在不记模式下说了……」式的残留提示。
const String _incognitoOnFeedback = '已开启不记模式：这次对话不存记忆、不进历史、不进备份';
const String _incognitoOffFeedback = '已关闭不记模式：之后的消息恢复正常记录';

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
  VoiceRecordingDisplay _recordingDisplay = VoiceRecordingDisplay.hidden;
  double? _historyAnchor;

  /// 空态引导的定位锚点（冷启动时把引导**顶部**对齐视口顶，而不是跳到底部）。
  final GlobalKey _emptyGuideAnchor = GlobalKey();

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

  /// 输入区当前的**待发送附件**（输入区经 `onAttachmentChanged` 回报；
  /// 发送时随 `send(attachment:)` 交给控制器，发完即清）。
  ///
  /// ⚠️ 只存元数据；正文与图片由控制器在发送当轮现读。
  ChatAttachment? _pendingAttachment;

  @override
  void initState() {
    super.initState();
    // ⚠️ **批 6 / client-notify-b6**：生命周期观察者（触发源①：前台 / 回前台）。
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScroll);
    // 通知点击落点（**运行中**路径；冷启动路径由 `NotificationService.init` 缓冲）。
    _notifySub = NotificationInbox.instance.responses.listen(
      _onNotificationResponse,
    );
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
        await controller.onAppResumed();
      }());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_notifySub?.cancel());
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  /// 生命周期：**回前台** → 扫描 + 简报闸（proactive §1.2 触发源①）。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!mounted) return;
    unawaited(ref.read(chatControllerProvider.notifier).onAppResumed());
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
    if (payload != null && payload.startsWith('todo-reminder|')) {
      return;
    }
    if (!_historyReady) {
      _pendingPayloads.add(payload);
      return;
    }
    unawaited(
      ref
          .read(chatControllerProvider.notifier)
          .handleNotificationPayload(payload),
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
    final position = _scrollController.position;
    final nearBottom = position.maxScrollExtent - position.pixels < 80;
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
  /// ⚠️ **没有对话时不「跳到底」**：空态列表 = 可选的简报条目 + 空态引导
  ///   （hero 品牌卡 + 例句卡 + 入口提示行），引导在小屏上比视口高（800×600
  ///   实测引导约 571 vs 视口 447）。跳到底会把 hero 品牌卡顶出视口上方
  ///   （实测 center y=-48 → `chat_empty_logo` 点击落空），引导也变成从中间
  ///   开始读。→ 判定口径同 [_showEmptyGuide] 的最后一条：没有任何用户消息
  ///   就把引导**顶部**对齐视口顶。
  ///
  /// ⚠️ **首屏不挂「回到最新」浮钮**：引导顶部对齐后列表本就不在底部，若按
  ///   `_nearBottom` 判据挂浮钮，浮钮会正好压在例句卡上（实测浮钮 383–427
  ///   盖住 `starter-weight` 的中心 396 → 点击被浮钮吃掉）。首屏是我们自己
  ///   选的落点、用户还没滚动 → 视为「已在目标位置」（用户一动列表，
  ///   [_onScroll] 会重新判定）。
  void _jumpToLatest(int attempt) {
    if (!mounted || !_scrollController.hasClients) return;
    final state = ref.read(chatControllerProvider);
    if (!state.entries.any((entry) => entry.role == ChatRole.user)) {
      final guideContext = _emptyGuideAnchor.currentContext;
      if (guideContext != null) {
        unawaited(Scrollable.ensureVisible(guideContext));
      }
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
    final availability = ref.watch(connectivityProvider);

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

    // ⚠️ **无顶栏**：状态栏样式由这里接管（原 AppBar 内的 AnnotatedRegion 随
    //   顶栏一起移除；全应用此前只有 AppBar 在写状态栏样式）。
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
                Column(
                  children: <Widget>[
                    Expanded(
                      child: Stack(
                        children: <Widget>[
                          ShaderMask(
                            key: const Key('chat-message-fade'),
                            blendMode: BlendMode.dstIn,
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[Colors.transparent, Colors.black],
                              // Older messages scroll behind the status bar and
                              // fade into the white page background through the
                              // first content rows below the top inset.
                              stops: <double>[0, 0.18],
                            ).createShader(bounds),
                            child: _buildFlow(state, availability, tokens),
                          ),
                          // 「回到最新」浮钮覆盖层：消息流一直铺到输入区上沿，
                          // 浮钮只占圆钮本身、浮在消息内容上（不占位、不铺整行）。
                          _buildFabOverlay(
                            visible: !_nearBottom && state.entries.isNotEmpty,
                            unread: state.unread,
                            onPressed: _scrollToBottom,
                          ),
                        ],
                      ),
                    ),
                    // ⚠️ **P1-D · 不记模式**：按次开关放在输入区上沿、既有提示行
                    //   **之上**——既有口径要求「超限提示紧接输入区上沿」
                    //   （`chat_page_shell_test` 有几何断言），开关行不能插在
                    //   两者之间；与 PA-0C 的裁剪提示行上下排列、不重叠。
                    Padding(
                      key: const Key('chat-incognito-toggle-row'),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _incognitoToggle(tokens, state.incognito),
                      ),
                    ),
                    // 开启时：输入区上方一行常驻提示（形态同超限 / 裁剪提示行）。
                    // 不记模式「不留痕」：这里只陈述范围，不回顾任何已说的话。
                    if (state.incognito)
                      Padding(
                        key: const Key('chat-incognito-hint'),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            _incognitoHint,
                            style: TextStyle(
                              fontSize: AppFontScale.bodySmall.size,
                              color: tokens.color('sub'),
                            ),
                          ),
                        ),
                      ),
                    if (overLimit)
                      Padding(
                        key: const Key('chat-overlimit-hint'),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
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
                    // ⚠️ **P1-8 · 裁剪可见化**：最近一次成功组装的请求超限时，
                    //   在输入区上方给一行提示（而非静默截断）；详情（带了几条 /
                    //   约多少 token）在设置页「对话」组可查。不超限时不占位。
                    if (state.contextReport case final report?
                        when report.truncated)
                      Padding(
                        key: const Key('chat-context-truncated-hint'),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            '本轮只带了最近 ${report.limit} 条历史，'
                            '最早的 ${report.dropped} 条没带上（设置页可查详情）',
                            style: TextStyle(
                              fontSize: AppFontScale.bodySmall.size,
                              color: tokens.color('sub'),
                            ),
                          ),
                        ),
                      ),
                    ChatComposer(
                      initialText: state.draft,
                      voiceAvailability: availability,
                      onDraftChanged: (value, _) => ref
                          .read(chatControllerProvider.notifier)
                          .setDraft(value),
                      onSend: (value, origin) =>
                          _onSend(context, value, origin),
                      onVoiceSubmitted: _onVoiceSubmitted,
                      onRecordingChanged: (display) {
                        if (!mounted || display == _recordingDisplay) return;
                        setState(() => _recordingDisplay = display);
                      },
                      onAttachmentChanged: (attachment) {
                        if (!mounted) return;
                        setState(() => _pendingAttachment = attachment);
                      },
                    ),
                  ],
                ),
                // 品牌浮层图标（用户 2026-12-07 裁决 ①②③）：整卡圆角方、
                // **固定挂顶部正中**、**下面无任何文字**、**不避让遮挡**
                // （首条消息照常从顶部开始，头像直接压在消息上）。
                //
                // ⚠️ **位置口径**：放在 Scaffold body 的 Stack 层 → 浮在消息流
                //   **之上**且**不占布局**（滚动时不动、不把消息往下推）。
                // ⚠️ **与降级横幅的碰撞**（本轮实测后修正）：横幅也在顶部
                //   （Positioned top=安全区）。同层重叠会①盖住图标、②横幅吃掉
                //   图标点击（图标变成点不动的死控件）——「按钮可见即有效」。
                //   → **降级态浮层让位横幅**（下移 [_degradedBannerReserve]），
                //   正常态仍按裁决固定在正中不挪位（压消息文字照旧）。
                // ⚠️ **空态不挂**（原型 brand-empty 镜头）：空态由 hero 位置的品牌
                //   整卡承担入口 → 同屏只出现**一个**品牌图标。
                if (!_showEmptyGuide(state))
                  Positioned(
                    top:
                        MediaQuery.paddingOf(context).top +
                        (availability == AgentAvailability.normal
                            ? 0.0
                            : _degradedBannerReserve),
                    left: 0,
                    right: 0,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: BrandMascotOverlay(
                        onTap: () => _open(context, '/hub'),
                      ),
                    ),
                  ),
                Positioned(
                  top: MediaQuery.paddingOf(context).top,
                  left: 0,
                  right: 0,
                  child: DegradationBanner(
                    availability: availability,
                    retryAvailable: hasFailedEntry,
                    onAction: () => _onBannerAction(context, availability),
                  ),
                ),
              ],
            ),
          ),
          if (_recordingDisplay != VoiceRecordingDisplay.hidden)
            // 方向 C：浮层整屏（遮罩 + 顶部头像胶囊 + 底部穹顶），指针穿透。
            Positioned.fill(
              // 浮层位于 Scaffold 外，显式提供主题文字基线，避免继承诊断下划线。
              child: DefaultTextStyle(
                style: Theme.of(context).textTheme.bodyMedium!,
                child: VoiceRecordingOverlay(
                  cancelArmed:
                      _recordingDisplay == VoiceRecordingDisplay.cancelArmed,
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

  /// 不记模式开关（**按次生效**；开 / 关都给一句即时反馈，不静默切换）。
  ///
  /// 状态本体在控制器（`setIncognito`，进程内、不持久化），本页只读
  /// [ChatState.incognito] 并转发点击。反馈只走临时 SnackBar（见
  /// [_incognitoOnFeedback] 的落位说明：不往消息流里写系统消息）。
  void _onToggleIncognito(bool enabled) {
    ref.read(chatControllerProvider.notifier).setIncognito(enabled);
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('chat-incognito-feedback'),
          content: Text(enabled ? _incognitoOnFeedback : _incognitoOffFeedback),
        ),
      );
  }

  /// 不记模式的小开关（胶囊形按钮；开 / 关状态**同时用文字写明**，不只用
  /// 颜色表意 · DoD 38 / V9）。
  ///
  /// ⚠️ 热区按 design-spec §7.1 撑到 ≥44dp（`ConstrainedBox` 定高 + 文字居中）；
  ///   只消费令牌色，不写裸色值。
  Widget _incognitoToggle(AppTokenSet tokens, bool active) {
    return Semantics(
      button: true,
      toggled: active,
      child: Material(
        color: active ? tokens.color('blue-bg') : tokens.color('block'),
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('chat-incognito-toggle'),
          onTap: () => _onToggleIncognito(!active),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp3),
              child: Center(
                widthFactor: 1,
                child: Text(
                  active ? '不记模式：开' : '不记模式：关',
                  style: TextStyle(
                    fontSize: AppFontScale.micro.size,
                    height: AppFontScale.micro.lineHeight,
                    color: active
                        ? tokens.color('blue-d')
                        : tokens.color('sub'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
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
    final attachment = _pendingAttachment;
    _pendingAttachment = null;
    final target = ref
        .read(chatControllerProvider.notifier)
        .send(
          value,
          source: origin == DraftOrigin.voice
              ? RecordSource.voice
              : RecordSource.chat,
          attachment: attachment,
        );
    if (target != null) _open(context, target.route);
  }

  /// Release commits the message immediately; recognition updates that same
  /// entry later. Snapshot the attachment before the composer clears its UI.
  void _onVoiceSubmitted(VoiceSubmission submission) {
    final attachment = _pendingAttachment;
    _pendingAttachment = null;
    final completion = ref
        .read(chatControllerProvider.notifier)
        .sendVoice(submission, attachment: attachment);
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
    Navigator.of(context).pushNamed(route);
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

  /// 降级横幅在顶部预留的高度（**横幅在场时**，消息流与浮层都往下让）。
  ///
  /// ⚠️ **为什么浮层也要让**：横幅是**满宽**的，横幅在场时若浮层仍压在横幅上
  ///   → ① 横幅中间的字被图标盖住；② 横幅吃掉浮层的点击 → 图标变成点不动的
  ///   死控件。两者都违反「按钮可见即有效」。
  /// ⚠️ 用户「浮层不避让遮挡」裁的是**消息文字**（首条消息照常从顶部开始、
  ///   头像直接压在消息上）——这条**照样成立**：正常态浮层仍压首条消息。
  static const double _degradedBannerReserve = 72;

  /// 是否显示空态引导（**空态 = 只有品牌 hero，不挂顶部浮层**）。
  ///
  /// ⚠️ **为什么空态不挂浮层**：原型 brand-empty 镜头的空态是「hero 位置放品牌
  ///   整卡」，**不同时**在顶部再挂一枚浮层图标 → 同屏只出现**一个**品牌图标。
  ///   非空态（已有消息）才由顶部浮层图标承担入口。
  /// ⚠️ 判定条件与 [_buildFlow] 内部的口径**必须一致** → 收敛到本方法一处。
  bool _showEmptyGuide(ChatState state) {
    return state.historyError == null &&
        !state.hasMoreHistory &&
        !state.loadingOlder &&
        !state.entries.any((entry) => entry.role == ChatRole.user);
  }

  /// 消息流（顶部 = 更早历史提示，其后 = 按天时间分割行 + 消息，末尾 = 进行中
  /// 指示 / 空流引导）。
  ///
  /// ⚠️ **方向 C（AD-046 §四④）**：每条气泡不再带 micro 时间戳，时间呈
  ///   **居中分割行**——按天边界插入（[chatDayDividerLabel]）。
  Widget _buildFlow(
    ChatState state,
    AgentAvailability availability,
    AppTokenSet tokens,
  ) {
    // ⚠️ **B05-3 / C03-4**：空流引导按可用性与读取状态分态——
    //   只在「条目为空 **且** 历史读取没有失败」时渲染引导；
    //   读失败只留错误行（§2.7「不说空会话」，错误行与引导同屏互相矛盾）。
    // The automatic daily briefing can be the first entry. It must not hide
    // the first-use examples before the user has sent their first message.
    final showGuide = _showEmptyGuide(state);
    final guideCount = showGuide ? 1 : 0;
    final extra = state.processing ? 1 : 0;
    final items = _flowItems(state);
    final bannerTopPadding =
        MediaQuery.paddingOf(context).top +
        (availability == AgentAvailability.normal
            ? 0.0
            : _degradedBannerReserve);
    return ListView.builder(
      key: const Key('chat-message-list'),
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(16, 12 + bannerTopPadding, 16, 12),
      itemCount: items.length + 1 + extra + guideCount,
      itemBuilder: (context, index) {
        if (index == 0) {
          return showGuide
              ? const SizedBox.shrink()
              : _buildHistoryHeader(state, tokens);
        }
        if (guideCount == 1 && index == items.length + 1) {
          return _buildEmptyGuide(availability, tokens);
        }
        final slot = index - 1;
        if (slot >= items.length) return const ProcessingIndicator();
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
        // 结果卡片：**占满内容宽，不用气泡包裹**（design-spec §2.3）。
        if (entry.card != null) {
          return _highlight(entry.id, _buildCard(entry, entry.card!), tokens);
        }
        return _highlight(
          entry.id,
          MessageBubble(
            entry: entry,
            onRetry: () =>
                ref.read(chatControllerProvider.notifier).retry(entry.id),
            onAbandon: () =>
                ref.read(chatControllerProvider.notifier).abandon(entry.id),
            voicePlayback: ref.read(voicePlaybackServiceProvider),
          ),
          tokens,
        );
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
      final estimate = (index * 96).toDouble().clamp(0.0, max).toDouble();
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
  /// 位置 = 消息流 Stack 的次层：消息流与 ChatComposer 之间**不留占位带**，
  /// 消息流一直铺到输入区上沿；浮钮作为单个圆钮浮在消息内容上（不参与
  /// 滚动），水平居中，热区下沿距消息流底 20dp。可见与否都不改变消息流
  /// 视口高度，钮两侧行内的消息照常可见、可点、可滚。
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

  /// 卡片动作 → 「查看」走占位深链路由（批 3 数据中心页面就绪后替换），
  /// 其余交控制器执行。
  void _onCardAction(ChatEntry entry, CardAction action) {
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
          MaterialPageRoute<void>(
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
          .push(MaterialPageRoute<void>(builder: (_) => const DailyPlanPage()));
      return;
    }
    ref.read(chatControllerProvider.notifier).onCardAction(action);
  }

  /// Editing stays bound to the card's exact record and works without a key.
  /// A successful save opens the current record; the original receipt remains
  /// a historical account of the earlier operation.
  Future<void> _editRecord(DataCenterModule module, String id) async {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (context) => ModuleFormPage(module: module, id: id),
      ),
    );
    if (!mounted || saved != true) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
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

  /// 空流引导（**按可用性分态** · B05-3 / C03-4 · 方向 C 空态 hero）：
  /// 居中 hero（88dp 品牌整卡 + 「我是 CC」+ 副标，原型 `brand-empty`）
  /// + 例句卡 + 入口提示行；无 key 分态**保留**规则模式引导、隐私行与「去设置」
  /// （CHAT-AC-01；原型未画该分支，不得删成单一形态）。
  Widget _buildEmptyGuide(AgentAvailability availability, AppTokenSet tokens) {
    final noKey = availability == AgentAvailability.noKey;
    return Padding(
      // 冷启动定位锚点：引导**顶部**对齐视口顶（见 [_jumpToLatest]）。
      key: _emptyGuideAnchor,
      padding: const EdgeInsets.only(top: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          // 88px 品牌整卡圆角方（原型 brand-empty 的 .brand-logo；
          // 圆角与透明外沿已烘焙在位图里 → 不叠二次裁剪，见 brand_card.dart）。
          //
          // ⚠️ **空态的入口图标就是这张卡**（原型 brand-empty 镜头：空态不再另挂
          //   顶部浮层 → 同屏只一个品牌图标）→ 可点进入口页，并挂 Hero 共享元素
          //   → 与入口页大头像「原位放大」接续。
          Semantics(
            button: true,
            label: 'CC · 打开入口页',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(context, '/hub'),
              child: const BrandCard(
                role: BrandImageRole.chatIcon,
                key: Key('chat-empty-logo'),
                size: 88,
                heroTag: kCcBrandHeroTag,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '我是 CC',
            key: const Key('chat-empty-title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.h3.size,
              fontWeight: AppFontScale.h3.weight,
              color: tokens.color('text'),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _emptyGuideSubtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              height: AppFontScale.bodySmall.lineHeight,
              color: tokens.color('sub'),
            ),
          ),
          if (noKey) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              ChatCopy.noKeyGuide,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('sub'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sp4),
          StarterScenarios(
            scenarios: starterScenarios(
              fullConversation: availability == AgentAvailability.normal,
              today: coreNow(),
            ),
            disabled:
                ref.watch(chatControllerProvider).draft.isNotEmpty ||
                _pendingAttachment != null,
            onSelected: (scenario) {
              final controller = ref.read(chatControllerProvider.notifier);
              if (ref.read(chatControllerProvider).draft.isNotEmpty ||
                  _pendingAttachment != null) {
                return;
              }
              controller.setDraft(scenario.draft);
            },
          ),
          // 页面入口提示行（两种空态都有；无密钥与离线同样可用）。
          const SizedBox(height: 8),
          Text(
            _emptyGuideNavHint,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('sub'),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sp2,
            children: <Widget>[
              for (final (label, route) in <(String, String)>[
                ('今天', '/today'),
                ('个人记忆', '/personal-memory'),
              ])
                TextButton(
                  onPressed: () => _open(context, route),
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.color('blue-d'),
                    minimumSize: const Size(44, 44),
                  ),
                  child: Text(label),
                ),
            ],
          ),
          if (noKey) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              ChatCopy.noKeyPrivacy,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                color: tokens.color('sub'),
              ),
            ),
            const SizedBox(height: 16),
            TextButton(
              key: const Key('chat-no-key-settings'),
              onPressed: () => _open(context, '/settings'),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('blue-d'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('去设置'),
            ),
          ],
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
