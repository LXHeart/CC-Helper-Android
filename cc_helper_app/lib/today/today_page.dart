import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/date_utils.dart';
import '../chat/chat_controller.dart' show storageSessionProvider;
import '../data_center/data_center_controller.dart' hide todayIso;
import '../data_center/data_center_models.dart';
import '../data_center/module_detail_page.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import '../widgets/round_icon_button.dart';
import 'today_items.dart';

/// Local, source-linked view of things the user can handle today.
///
/// 视觉依据：docs/design/redesign-2026-12-06/proposal-c.md §2 C2 / C4 / C5
/// 与原型镜头 today（preview-c/index.html:75-85，shots-chat.js:145-165）——
/// 每段一张无描边白卡（card / r-xl 22）、行间分隔线左缩进 54、
/// 行图标 todo/box/flame 纯黑线性、底栏 ghost 胶囊整宽钮。
class TodayPage extends ConsumerStatefulWidget {
  /// Creates the today page without making any model request.
  const TodayPage({super.key});

  @override
  ConsumerState<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<TodayPage>
    with WidgetsBindingObserver {
  late String _dateKey;
  Timer? _midnight;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _dateKey = todayIso();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnight();
    // A notification may have changed the disk while this page was closed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        if (mounted) unawaited(_refresh());
      },
    );
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      // The session deliberately caches read failures. Retry must use its
      // guarded disk reload before invalidating projections, just like DC.
      await ref.read(storageSessionProvider).reloadFromDisk();
      if (!mounted) return;
      setState(() => _dateKey = todayIso());
      ref.invalidate(todoListProvider);
      ref.invalidate(expiryListProvider);
      ref.invalidate(habitsListProvider);
    } finally {
      _refreshing = false;
      if (mounted) _scheduleMidnight();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  @override
  void dispose() {
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final todos = ref.watch(todoListProvider);
    final expiry = ref.watch(expiryListProvider);
    final habits = ref.watch(habitsListProvider);
    return Scaffold(
      // 标题走全局 appBarTheme（18/600 居中，app_theme.dart 波次1已改）。
      appBar: AppBar(
        title: const Text('今天'),
        // 原型 topbar 左侧是 40px 圆形卡底返回钮；本页经 chat pushNamed
        // 进入才是二级页，作根路由（如测试）时不出现，保持 AppBar 原行为。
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
            semanticLabel: '刷新今天',
            onPressed: _refresh,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          // 横向边距交给各块自理（原型 .scroll 无横向 padding）。
          padding: const EdgeInsets.only(top: 4),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(_dateKey, style: TextStyle(color: tokens.color('sub'))),
                  const SizedBox(height: AppSpacing.sp2),
                  Text(
                    '从原记录整理，点开即可处理。完成、改期或打卡后，这里会同步更新。',
                    style: TextStyle(color: tokens.color('text-2')),
                  ),
                ],
              ),
            ),
            _section(
              '到期与逾期待办',
              todos.when(
                skipLoadingOnRefresh: false,
                data: (data) => _rows(
                  data.failed ? null : todayTodos(data.value!, _dateKey),
                  data.error,
                  '今天没有到期或逾期的待办',
                ),
                loading: _loading,
                error: (_, _) => _error('待办读取失败'),
              ),
            ),
            _section(
              '物品到期',
              expiry.when(
                skipLoadingOnRefresh: false,
                data: (data) => _rows(
                  data.failed
                      ? null
                      : todayExpiry(
                          data.value!.records,
                          _dateKey,
                          data.value!.threshold,
                        ),
                  data.error,
                  '没有临期或过期的物品',
                ),
                loading: _loading,
                error: (_, _) => _error('物品读取失败'),
              ),
            ),
            _section(
              '今天的习惯',
              habits.when(
                skipLoadingOnRefresh: false,
                data: (data) => _rows(
                  data.failed
                      ? null
                      : todayHabits(
                          data.value!.habits,
                          data.value!.checkins,
                          _dateKey,
                        ),
                  data.error,
                  '今天没有尚未打卡的习惯',
                ),
                loading: _loading,
                error: (_, _) => _error('习惯读取失败'),
              ),
            ),
            Padding(
              // 原型底部 .pad：6px 16px 28px（shots-chat.js:162）。
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sp4,
                6,
                AppSpacing.sp4,
                28,
              ),
              child: TextButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed('/data-center'),
                // ghost：bg block、r999、高 48、16/600 主文字色（index.html:98-103）。
                style: TextButton.styleFrom(
                  backgroundColor: tokens.color('block'),
                  foregroundColor: tokens.color('text'),
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                  ),
                  textStyle: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: tokens.color('text'),
                  ),
                ),
                child: const Text('查看全部记录与未安排待办'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, Widget content) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      // .sec-title：14/600、sub 色、padding 18px 16px 8px（index.html:75）。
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
            // 原型 letter-spacing .02em（随字号换算）。
            letterSpacing: AppFontScale.bodySmall.size * 0.02,
            color: AppTokens.of(Theme.of(context).brightness).color('sub'),
          ),
        ),
      ),
      content,
    ],
  );

  Widget _loading() => const Padding(
    padding: EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
    child: Text('正在读取…'),
  );

  Widget _error(String message) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
    child: Row(
      children: <Widget>[
        Expanded(child: Text(message)),
        TextButton(onPressed: _refresh, child: const Text('重试')),
      ],
    ),
  );

  Widget _rows(List<TodayItem>? items, String? error, String empty) {
    if (error != null) return _error(error);
    if (items == null || items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
        child: Text(empty),
      );
    }
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Padding(
      // .grp margin：左右 16、下 14（index.html:78），与提示行/底钮同一版心。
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
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final (index, item) in items.indexed) ...<Widget>[
                if (index > 0) _divider(tokens),
                _row(item, tokens),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 行间分隔线：左缩进 54（= 行左 16 + 图标 24 + 间距 14）、右 16（index.html:80）。
  Widget _divider(AppTokenSet tokens) => Padding(
    padding: const EdgeInsets.only(
      left: AppSpacing.sp4 + 24 + 14,
      right: AppSpacing.sp4,
    ),
    child: Container(height: 1, color: tokens.color('line')),
  );

  Widget _row(TodayItem item, AppTokenSet tokens) {
    // 行图标键取自原型镜头 today（todo/box/flame，shots-chat.js:149-159）；
    // 其余模块不会进今天页（TodayItem 只产自三段投影）。
    final icon = switch (item.module) {
      DataCenterModule.todo => 'todo',
      DataCenterModule.expiry => 'box',
      _ => 'flame',
    };
    return InkWell(
      key: ValueKey<String>('today-${item.module.name}-${item.id}'),
      onTap: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ModuleDetailPage(module: item.module, id: item.id),
          ),
        );
        if (mounted) await _refresh();
      },
      // .row：最小高 58、左右 16、上下 10（index.html:79）。
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: 10,
        ),
        child: Row(
          children: <Widget>[
            // C2：24 栅格线性图标，色跟主文字（shots-chat.js:149-159）。
            LineIcon(icon, color: tokens.color('text')),
            // 图标–文字间距 14（原型 gap；54 分隔缩进即由它构成）。
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    item.title,
                    style: TextStyle(
                      fontSize: AppFontScale.rowTitle.size,
                      fontWeight: AppFontScale.rowTitle.weight,
                      height: AppFontScale.rowTitle.lineHeight,
                      color: tokens.color('text'),
                    ),
                  ),
                  // .rt small：13px、sub 色、上距 2（index.html:83）。
                  const SizedBox(height: 2),
                  Text(
                    item.reason,
                    style: TextStyle(
                      fontSize: AppFontScale.micro.size,
                      height: 1.45,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
            // .rchev：18px、faint 色（index.html:85）。
            LineIcon('chev', size: 18, color: tokens.color('faint')),
          ],
        ),
      ),
    );
  }
}
