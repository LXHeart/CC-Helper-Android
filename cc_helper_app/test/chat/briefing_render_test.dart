import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/briefing_card.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart' show Habit;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size, ValueKey;

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 引导句（期望值**照需求手写**：不从实现导出 → 口径改写必红）。
const String kGuidance = '今天的情况我整理在这儿了，想看哪一块直接说。';

/// 造一份**独立的**内存存储会话（每用例一份）。
Future<StorageSession> _buildSession() async {
  final store = FakeRawStore();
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

/// **记账型**历史源（既读得动，也记下写入 → 验证「文本入历史」口径）。
class _RecordingHistorySource implements ChatHistorySource, ChatHistoryWriter {
  /// 追加进来的历史条目。
  final List<ChatHistoryEntry> appended = <ChatHistoryEntry>[];

  @override
  Future<void> append(ChatHistoryEntry entry) async {
    appended.add(entry);
  }

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    return ChatHistoryPage.empty;
  }
}

void main() {
  testWidgets('早报只展示有数据的色块及日常安排入口，将原始内容写进历史', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final session = await _buildSession();
    await session.service.habitsStore.mutate(
      (habits, checkins) => (
        habits: [
          const Habit(
            id: 'habit-1',
            name: '读书',
            createdAtLocalDay: '2026-12-23',
          ),
        ],
        checkins: checkins,
      ),
    );
    final history = _RecordingHistorySource();
    final container = ProviderContainer(
      overrides: [
        briefingClockProvider.overrideWithValue(
          () => DateTime(2026, 12, 23, 7, 30),
        ),
        storageSessionProvider.overrideWithValue(session),
        keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
        llmClientProvider.overrideWithValue(ScriptedLlmClient()),
        chatHistoryProvider.overrideWithValue(history),
        notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
        notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
        settingsPrefsProvider.overrideWith(
          (ref) async => MemorySettingsPrefs(),
        ),
      ],
    );
    addTearDown(container.dispose);

    // ⚠️ **生产链**：走真实控制器入口（无 key 也照常 · PRO-AC-15）→
    //   简报条目由控制器合成 → 视图只负责呈现。
    //   （不用 `Future.delayed` 等待：widget 测试的假时钟里定时器**不会被
    //     自动推进** → 只能用 `tester.pump` 推进。）
    await container
        .read(chatControllerProvider.notifier)
        .deliverBriefingIfNeeded();

    // ⚠️ **渲染级断言**：泵起真实页面 → 简报卡进消息流。
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CcHelperApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(BriefingCard), findsOneWidget);
    expect(find.text('早报'), findsOneWidget);
    expect(find.text('07:30 · 12 月 23 日'), findsOneWidget);
    expect(find.text('本周（截至昨晚）记账'), findsNothing);
    expect(find.text('查看日常安排'), findsOneWidget);
    for (final tag in ['todo', 'schedule', 'sleep']) {
      expect(find.byKey(ValueKey('briefing-$tag')), findsNothing);
    }
    expect(find.byKey(const ValueKey('briefing-habits')), findsOneWidget);
    expect(history.appended.first.card!.rows.map((r) => r.tag), [
      'todo',
      'schedule',
      'habits',
      'sleep',
    ]);
    final entry = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((ChatEntry e) => e.card?.module == CardModule.briefing);
    expect(
      entry.text,
      kGuidance,
      reason: '`entry.text` 保留引导句（卡片及文本入历史 —— 这条链不动）',
    );

    // ④ **历史口径不变**：引导句入历史。
    await tester.pump();
    expect(
      history.appended.any((ChatHistoryEntry e) => e.text == kGuidance),
      isTrue,
      reason: '引导句**入历史**（卡片及文本入历史）',
    );
  });
}
