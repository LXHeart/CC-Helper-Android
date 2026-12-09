// ============================================================================
// test/settings/notes_egress_reset_row_test.dart —— 「笔记出网说明重置」行
// （批 9 S7 · AD-024 / §6.3 · **NOTE-AC-14 候选层**的设置重置面）
// ----------------------------------------------------------------------------
// 断言：
//   ① 隐私与关于组有「笔记出网说明重置」行；
//   ② 点行 → 清空「已说明」记录 + 行下就地反馈「已重置…」；
//   ③ 反馈是固定短语（不夹带任何笔记内容 · NOTE-AC-13 纪律）；
//   ④ 重置后首次「按笔记回答」会重新说明（端点对照在 notes_sentinel_test）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/notes_egress_prefs.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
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
  // 视口拉高：隐私与关于组在页面最底部，整页铺开免滚动（行为直给）。
  Future<ProviderContainer> pumpSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final session = await _buildSession(FakeRawStore());
    final container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        themePrefsProvider.overrideWith((ref) async => MemoryThemePrefs()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('【候选层 NOTE-AC-14】重置行存在；点行清空已说明记录并就地反馈', (tester) async {
    final container = await pumpSettings(tester);

    // 预置一条已说明记录（模拟此前允许过一次出网）。
    final store = await container.read(notesEgressStoreProvider.future);
    await store.markExplained('fp-sentinel');
    expect(await store.explainedCount(), 1);

    // 行存在（隐私与关于组）。
    final row = find.text('笔记出网说明重置');
    expect(row, findsOneWidget);
    expect(find.text('清除「按笔记回答」的已说明记录，下次会重新说明再发送'), findsOneWidget);

    // 点行 → 重置 + 就地反馈（反馈贴在行下方，视口内可见）。
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(await store.explainedCount(), 0, reason: '已说明记录清空');
    expect(find.text('已重置笔记出网说明，下次「按笔记回答」会重新说明。'), findsOneWidget);
  });

  testWidgets('【候选层 NOTE-AC-14】反馈是固定短语，不夹带任何笔记内容', (tester) async {
    await pumpSettings(tester);
    final row = find.text('笔记出网说明重置');
    await tester.tap(row);
    await tester.pumpAndSettle();
    // 反馈文案是固定短语（NOTE-AC-13 纪律：不夹带哨兵 / 内容）。
    expect(find.textContaining('SEN'), findsNothing);
    expect(find.text('已重置笔记出网说明，下次「按笔记回答」会重新说明。'), findsOneWidget);
  });
}
