// ============================================================================
// test/notify/todo_deep_link_test.dart —— todo 子通知**正文深链**落点（批 9 S5 · §4.2）
// ----------------------------------------------------------------------------
// 依据：工程设计 §4.2（正文点击 → 该待办**本地详情**；冷启动/运行中同可达；
//       对象已删除 → 诚实失效态；不跳对话，PRO-AC-27 / PRO-AC-59）+ AD-025。
//
// 【分层纪律】
//   · 组件层：收件箱响应 → 深链接线 → 详情页路由与**诚实态**；
//   · 真机冷启动的 OS 层证据（app launch details）归模拟器走查（§8.2）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/data_center/module_detail_page.dart'
    show ModuleDetailPage;
import 'package:cc_helper_app/notify/notification_service.dart';
import 'package:cc_helper_app/notify/todo_deep_link.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import 'reminder_engine_fakes.dart' show seedTask;

Future<StorageSession> _buildSession(FakeRawStore store) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NotificationInbox.instance.reset();
  });

  /// 推一条收件箱响应（模拟通知正文点击，运行中路径）。
  void tapNotification({required String? payload}) {
    NotificationInbox.instance.push(
      NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        id: 42,
        payload: payload,
      ),
    );
  }

  testWidgets('正文点击 → 本地待办详情（不跳对话；PRO-AC-27）', (tester) async {
    final store = FakeRawStore();
    final session = await _buildSession(store);
    await seedTask(
      session.service.todoStore,
      id: 't-1',
      title: '买菜',
      reminder: <String, dynamic>{'mode': 'atDeadline'},
    );
    Widget home() => ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        settingsPrefsProvider.overrideWith(
          (Ref ref) async => MemorySettingsPrefs(),
        ),
      ],
      child: TodoDeepLinkScope(
        child: MaterialApp(
          navigatorKey: todoDeepLinkNavigatorKey,
          home: const Text('首页'),
        ),
      ),
    );
    await tester.pumpWidget(home());
    expect(find.text('首页'), findsOneWidget);

    tapNotification(payload: 'todo-reminder|t-1|1|1');
    await tester.pumpAndSettle();

    // 详情页在栈顶（标题 = 任务标题）；对话页没有被打开。
    expect(find.byType(ModuleDetailPage), findsOneWidget);
    expect(find.text('买菜'), findsWidgets);
    expect(find.text('首页'), findsNothing);
    todoDeepLinkNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(home());
    await tester.pumpAndSettle();
    expect(find.byType(ModuleDetailPage), findsNothing);
    expect(find.text('首页'), findsOneWidget);
  });

  testWidgets('对象已删除 → 诚实失效态（不伪造空任务、不跳对话；PRO-AC-59）', (tester) async {
    final store = FakeRawStore();
    final session = await _buildSession(store);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(),
          ),
        ],
        child: TodoDeepLinkScope(
          child: MaterialApp(
            navigatorKey: todoDeepLinkNavigatorKey,
            home: const Text('首页'),
          ),
        ),
      ),
    );

    tapNotification(payload: 'todo-reminder|t-gone|1|1');
    await tester.pumpAndSettle();

    expect(find.byType(ModuleDetailPage), findsOneWidget);
    expect(
      find.textContaining('已经不在了'),
      findsWidgets,
      reason: '诚实失效态（详情页既有口径）',
    );
  });

  testWidgets('expiry 载荷 / 空 payload 不触发深链', (tester) async {
    final store = FakeRawStore();
    final session = await _buildSession(store);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(),
          ),
        ],
        child: TodoDeepLinkScope(
          child: MaterialApp(
            navigatorKey: todoDeepLinkNavigatorKey,
            home: const Text('首页'),
          ),
        ),
      ),
    );
    tapNotification(payload: 'expiry|item-1|bucket-a');
    tapNotification(payload: null);
    tapNotification(payload: 'todo-group-summary|all');
    await tester.pumpAndSettle();
    expect(find.byType(ModuleDetailPage), findsNothing);
    expect(find.text('首页'), findsOneWidget);
  });
}
