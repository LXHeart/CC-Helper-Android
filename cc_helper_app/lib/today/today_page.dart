import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/date_utils.dart';
import '../chat/chat_controller.dart' show storageSessionProvider;
import '../data_center/data_center_controller.dart' hide todayIso;
import '../data_center/module_detail_page.dart';
import '../tokens/app_tokens.dart';
import 'today_items.dart';

/// Local, source-linked view of things the user can handle today.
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
      appBar: AppBar(
        title: const Text('今天'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新今天',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.sp4),
          children: <Widget>[
            Text(_dateKey, style: TextStyle(color: tokens.color('text-sub'))),
            const SizedBox(height: AppSpacing.sp2),
            const Text('从原记录整理，点开即可处理。完成、改期或打卡后，这里会同步更新。'),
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
            TextButton(
              onPressed: () => Navigator.of(context).pushNamed('/data-center'),
              child: const Text('查看全部记录与未安排待办'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, Widget content) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sp6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.sp2),
        content,
      ],
    ),
  );

  Widget _loading() => const Padding(
    padding: EdgeInsets.all(AppSpacing.sp4),
    child: Text('正在读取…'),
  );

  Widget _error(String message) => Row(
    children: <Widget>[
      Expanded(child: Text(message)),
      TextButton(onPressed: _refresh, child: const Text('重试')),
    ],
  );

  Widget _rows(List<TodayItem>? items, String? error, String empty) {
    if (error != null) return _error(error);
    if (items == null || items.isEmpty) return Text(empty);
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Column(
      children: <Widget>[
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sp2),
            child: Material(
              color: tokens.color('surface'),
              borderRadius: BorderRadius.all(tokens.radius('r-lg')),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                key: ValueKey<String>('today-${item.module.name}-${item.id}'),
                contentPadding: const EdgeInsets.all(AppSpacing.sp4),
                title: Text(item.title),
                subtitle: Text('${item.reason}\n查看并处理'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ModuleDetailPage(module: item.module, id: item.id),
                    ),
                  );
                  if (mounted) await _refresh();
                },
              ),
            ),
          ),
      ],
    );
  }
}
