// ============================================================================
// test/chat/chat_cold_start_test.dart —— 冷启动定位最新（G-02）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.7「冷启动/进入：定位到最新消息，
//       **无滚动动画直达**（CHAT-AC-02）」
//       + docs/development/handoffs/2026-11-22-batch2/README.md §六（批 2 登记：
//         G-02 冷启动未自动定位到最新消息 → 批 3 UI 轮补）
//
// 【缺陷背景】
//   批 2 走查实测：重启后视口**停在固定偏移**、「回到最新」钮带未读角标。
//   根因有两条，本轮一并修：
//     ① 首屏装载历史时，视口从 0 开始 → **动画滚到底**会穿过顶部触发
//        「上滚加载更早」→ 视口被顶走（G-02 的直接症状）；
//     ② `ListView.builder` 的未布局项是**估算高度** → 跳一次后真实高度落定、
//        最大滚动范围变化 → 视口又不在底部。
//   → 本轮实现：**冷启动用 jump（无动画）直达最新 + 落定后校准（最多 3 次）
//     + 初始定位期间不触发「上滚加载更早」**。
// ============================================================================

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/widgets/scroll_to_latest_fab.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 假历史源（**分页**：每页 20 条；首页是最新一页，`hasMore = true`）。
///
/// ⚠️ **必须分页**：真实历史是分页读的（批 2 的 `PersistedChatHistorySource`），
///   而 G-02 的症状正是「首屏装载历史时触发了更早一页的加载 → 视口被顶走」。
///   一次给全量的话这条路径根本不会发生 → 测不出缺陷。
class _FakeHistorySource implements ChatHistorySource {
  _FakeHistorySource(this.entries);

  final List<ChatHistoryEntry> entries;

  /// 每页条数。
  static const int pageSize = 20;

  /// 被读了几次（用来断言「初始定位期间没有去拉更早一页」）。
  int calls = 0;

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    calls += 1;
    if (beforeId == null) {
      final start = entries.length > pageSize ? entries.length - pageSize : 0;
      return ChatHistoryPage(
        entries: entries.sublist(start),
        hasMore: start > 0,
      );
    }
    var index = -1;
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].id == beforeId) {
        index = i;
        break;
      }
    }
    if (index < 0) return ChatHistoryPage.empty;
    final start = (index - pageSize) < 0 ? 0 : index - pageSize;
    return ChatHistoryPage(
      entries: entries.sublist(start, index),
      hasMore: start > 0,
    );
  }
}

/// 等异步装载落定（**provider 的 future 不会自动排新帧** → 手动泵几帧）。
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('冷启动：视口直接落在最新消息（G-02）', (tester) async {
    final history = _FakeHistorySource(<ChatHistoryEntry>[
      for (var i = 1; i <= 60; i++)
        ChatHistoryEntry(
          id: 'h$i',
          role: i.isEven ? 'agent' : 'user',
          text: '历史第$i条',
          createdAt: DateTime(2026, 11, 22, 15, i),
        ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          settingsPrefsProvider.overrideWith(
            (ref) async =>
                MemorySettingsPrefs({SettingsPrefKeys.briefingEnabled: false}),
          ),
          chatHistoryProvider.overrideWithValue(history),
        ],
        child: const CcHelperApp(),
      ),
    );
    await _settle(tester);

    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    final position = scrollable.position;
    expect(
      position.maxScrollExtent - position.pixels,
      lessThan(1.0),
      reason: '冷启动应直接落在最新消息（无动画、无偏移）',
    );
    expect(find.text('历史第60条'), findsOneWidget, reason: '最新一条在视口里');
    expect(history.calls, 1, reason: '初始定位期间不去拉更早一页（否则视口被顶走）');
    expect(
      tester.getSize(find.byType(ScrollToLatestFab)).height,
      0,
      reason: '已经在最新 → 「回到最新」钮不占位（也不该有未读角标）',
    );
  });

  testWidgets('冷启动：历史很短时也落在底部（不越界）', (tester) async {
    final history = _FakeHistorySource(<ChatHistoryEntry>[
      ChatHistoryEntry(
        id: 'h1',
        role: 'user',
        text: '唯一一条',
        createdAt: DateTime(2026, 11, 22, 15, 1),
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          settingsPrefsProvider.overrideWith(
            (ref) async =>
                MemorySettingsPrefs({SettingsPrefKeys.briefingEnabled: false}),
          ),
          chatHistoryProvider.overrideWithValue(history),
        ],
        child: const CcHelperApp(),
      ),
    );
    await _settle(tester);

    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    final position = scrollable.position;
    expect(position.pixels, position.maxScrollExtent);
    expect(find.text('唯一一条'), findsOneWidget);
  });

  testWidgets('冷启动恢复卡片展示数据，但确认操作不恢复', (tester) async {
    final disk = FakeRawStore();
    final previousProcess = PersistedChatHistorySource(
      rawStore: disk,
      key: 'chat',
    );
    await previousProcess.append(
      ChatHistoryEntry(
        id: 'user-entry',
        role: 'user',
        text: '记一笔午餐35元',
        createdAt: DateTime(2026, 12, 6, 14),
      ),
    );
    await previousProcess.append(
      ChatHistoryEntry(
        id: 'card-entry',
        role: 'agent',
        text: '操作结果',
        createdAt: DateTime(2026, 12, 6, 15),
        card: const CardPayload(
          kind: CardKind.result,
          module: CardModule.ledger,
          summary: '已记一笔支出',
          statusLabel: '已完成',
          fields: <CardField>[CardField(label: '金额', value: '35元')],
          actions: <CardAction>[CardAction(id: 'delete', label: '删除')],
        ),
      ),
    );
    // A new history source over the same raw storage models a process restart.
    final history = PersistedChatHistorySource(rawStore: disk, key: 'chat');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          settingsPrefsProvider.overrideWith(
            (ref) async =>
                MemorySettingsPrefs({SettingsPrefKeys.briefingEnabled: false}),
          ),
          chatHistoryProvider.overrideWithValue(history),
        ],
        child: const CcHelperApp(),
      ),
    );
    await _settle(tester);

    final restoredState = ProviderScope.containerOf(
      tester.element(find.byType(CcHelperApp)),
    ).read(chatControllerProvider);
    expect(restoredState.entries, hasLength(2));
    final restoredCardEntry = restoredState.entries.singleWhere(
      (entry) => entry.card != null,
    );
    expect(
      restoredCardEntry.card?.summary,
      '已记一笔支出',
      reason: '历史卡片在本次 controller 重建后恢复',
    );
    expect(restoredCardEntry.historyReadOnly, isTrue);
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.text('已记一笔支出'), findsOneWidget);
    expect(find.text('35元'), findsOneWidget);
    expect(find.text('删除'), findsNothing);
  });
}
