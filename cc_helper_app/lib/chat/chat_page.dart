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
// ============================================================================

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/cards.dart';
import '../agent/domain_models.dart';
import '../data_center/data_center_models.dart';
import '../data_center/module_detail_page.dart';
import '../ai/llm_client.dart';
import '../tokens/app_tokens.dart';
import 'chat_controller.dart';
import 'composer_rules.dart';
import 'prompts.dart';
import 'chat_state.dart';
import 'widgets/chat_composer.dart';
import 'widgets/degradation_banner.dart';
import 'widgets/message_bubble.dart';
import 'widgets/processing_indicator.dart';
import 'widgets/result_card.dart';
import 'widgets/scroll_to_latest_fab.dart';

/// 对话主界面。
class ChatPage extends ConsumerStatefulWidget {
  /// 构造对话页。
  const ChatPage({super.key});

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final ScrollController _scrollController = ScrollController();
  bool _nearBottom = true;
  double? _historyAnchor;

  /// 冷启动定位中（**定位期间不触发「上滚加载更早」**，否则视口会被顶走；
  /// 这正是 G-02「重启后视口停在固定偏移」的成因）。
  bool _initialising = true;

  /// 多候选卡当前选中的行（卡片条目 id → 行号）。
  final Map<String, int> _selectedCandidate = <String, int>{};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    // 进入对话页读第一页历史（上滚分页的第一页）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(chatControllerProvider.notifier).initHistory();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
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
  void _jumpToLatest(int attempt) {
    if (!mounted || !_scrollController.hasClients) return;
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
      if (!grew) return;
      final prepended = previous.entries.isNotEmpty &&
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

    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: _buildAppBar(context, tokens),
      body: Column(
        children: <Widget>[
          DegradationBanner(
            availability: availability,
            onAction: () => _onBannerAction(context, availability),
          ),
          Expanded(
            child: Stack(
              children: <Widget>[
                Positioned.fill(child: _buildFlow(state, tokens)),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: ScrollToLatestFab(
                    visible: !_nearBottom && state.entries.isNotEmpty,
                    unread: state.unread,
                    onPressed: _scrollToBottom,
                  ),
                ),
              ],
            ),
          ),
          ChatComposer(
            initialText: state.draft,
            voiceAvailability: availability,
            onDraftChanged: (value, _) =>
                ref.read(chatControllerProvider.notifier).setDraft(value),
            // ⚠️ **来源按发起通道判定**（AD-012 ⑬）：语音稿（含部分编辑）→ `voice`；
            //   手打 → `manual`；整段清空后按新发起通道重判。
            onSend: (value, origin) => ref
                .read(chatControllerProvider.notifier)
                .send(
                  value,
                  source: origin == DraftOrigin.voice
                      ? RecordSource.voice
                      : RecordSource.manual,
                ),
          ),
        ],
      ),
    );
  }

  /// 顶栏（品牌字 + 数据中心 / 设置入口）。
  PreferredSizeWidget _buildAppBar(BuildContext context, AppTokenSet tokens) {
    return AppBar(
      backgroundColor: tokens.color('bg'),
      foregroundColor: tokens.color('text'),
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 16,
      title: Text(
        'CC Helper',
        style: TextStyle(
          fontSize: AppFontScale.h2.size,
          fontWeight: FontWeight.w700,
          color: tokens.color('text'),
        ),
      ),
      actions: <Widget>[
        IconButton(
          tooltip: '数据中心',
          icon: Icon(Icons.storage_outlined, color: tokens.color('primary-deep')),
          onPressed: () => _open(context, '/data-center'),
        ),
        IconButton(
          tooltip: '设置',
          icon: Icon(Icons.settings_outlined, color: tokens.color('primary-deep')),
          onPressed: () => _open(context, '/settings'),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  /// 跳转占位路由。
  void _open(BuildContext context, String route) {
    Navigator.of(context).pushNamed(route);
  }

  /// 横幅动作：无 key → 去设置；断网 / 降级 → 重试。
  void _onBannerAction(BuildContext context, AgentAvailability availability) {
    switch (availability) {
      case AgentAvailability.noKey:
        _open(context, '/settings');
      case AgentAvailability.offline:
      case AgentAvailability.llmDegraded:
        ref.read(chatControllerProvider.notifier).markRead();
      case AgentAvailability.normal:
        break;
    }
  }

  /// 消息流（顶部 = 更早历史提示，其后 = 消息，末尾 = 进行中指示）。
  Widget _buildFlow(ChatState state, AppTokenSet tokens) {
    final guideCount = state.entries.isEmpty ? 1 : 0;
    final extra = state.processing ? 1 : 0;
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: state.entries.length + 1 + extra + guideCount,
      itemBuilder: (context, index) {
        if (index == 0) return _buildHistoryHeader(state, tokens);
        if (guideCount == 1 && index == 1) return _buildEmptyGuide(tokens);
        final offset = index - 1 - guideCount;
        if (offset >= state.entries.length) return const ProcessingIndicator();
        final entry = state.entries[offset];
        // 结果卡片：**占满内容宽，不用气泡包裹**（design-spec §2.3）。
        if (entry.card != null) {
          return _buildCard(entry, entry.card!);
        }
        final previous = offset >= 1 ? state.entries[offset - 1] : null;
        final showAvatar =
            entry.role == ChatRole.agent && (previous == null || previous.role != ChatRole.agent);
        return MessageBubble(
          entry: entry,
          showAvatar: showAvatar,
          onRetry: () => ref.read(chatControllerProvider.notifier).retry(entry.id),
          onAbandon: () => ref.read(chatControllerProvider.notifier).abandon(entry.id),
        );
      },
    );
  }

  /// 结果卡片（结果 / 查询 / 多候选 / 待确认 / kit）。
  Widget _buildCard(ChatEntry entry, CardPayload card) {
    return ResultCard(
      card: card,
      selectedRowIndex: _selectedCandidate[entry.id],
      onSelectRow: (index) {
        setState(() => _selectedCandidate[entry.id] = index);
      },
      onAction: (action) => _onCardAction(entry, action),
    );
  }

  /// 卡片动作 → 「查看」走占位深链路由（批 3 数据中心页面就绪后替换），
  /// 其余交控制器执行。
  void _onCardAction(ChatEntry entry, CardAction action) {
    if (action.id == 'view') {
      // 【批 3】结果卡片「查看」→ **深链直达对应详情页**（design-spec §4.1）。
      final module = action.payload['module']?.toString() ?? '';
      final id = action.payload['id']?.toString() ?? '';
      final target = _moduleOf(module);
      if (target != null && id.isNotEmpty) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (BuildContext context) => ModuleDetailPage(module: target, id: id),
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
      ref.read(chatControllerProvider.notifier).onSelectCandidate(entry.id, index);
      return;
    }
    ref.read(chatControllerProvider.notifier).onCardAction(action);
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
            color: tokens.color('text-sub'),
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
            color: tokens.color('text-sub'),
          ),
        ),
      );
    }
    return const SizedBox(height: 12);
  }

  /// 空流引导（无 key 时的固定引导消息，CHAT-AC-01）。
  Widget _buildEmptyGuide(AppTokenSet tokens) {
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: tokens.color('tag-bg'),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.notifications_none, size: 16, color: tokens.color('primary-deep')),
          ),
          const SizedBox(height: 12),
          Text(
            '你好，我是 CC Helper。',
            style: TextStyle(
              fontSize: AppFontScale.h3.size,
              fontWeight: AppFontScale.h3.weight,
              color: tokens.color('text'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            ChatCopy.noKeyGuide,
            style: TextStyle(
              fontSize: AppFontScale.body.size,
              color: tokens.color('text-sub'),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            ChatCopy.noKeyPrivacy,
            style: TextStyle(
              fontSize: AppFontScale.body.size,
              color: tokens.color('text-sub'),
            ),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => _open(context, '/settings'),
            style: TextButton.styleFrom(
              foregroundColor: tokens.color('primary-deep'),
              minimumSize: const Size(44, 44),
            ),
            child: const Text('去设置'),
          ),
        ],
      ),
    );
  }

  /// 卡片模块名 → 数据中心模块（**不认识的一律回首页**）。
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
