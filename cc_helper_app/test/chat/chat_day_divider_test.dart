// ============================================================================
// test/chat/chat_day_divider_test.dart —— 居中时间分割行（方向 C · AD-046 §四④）
// ----------------------------------------------------------------------------
// 语义定版：当日 = 「今天 HH:mm」、非当日 = 「M月d日 HH:mm」；分割行按对话组与跨日边界
// 插入，取代每条气泡下的 micro 时间戳。历史落点 / 高亮定位不经槽位序号，
// 不受分割行影响。
// ============================================================================

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';

/// 假历史源（单页、无更早历史 → 首条即会话起点，起分割行）。
class _FakeHistorySource implements ChatHistorySource {
  _FakeHistorySource(this.entries);

  final List<ChatHistoryEntry> entries;

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    return ChatHistoryPage(entries: entries, hasMore: false);
  }
}

void main() {
  test('分割行标签：当日 =「今天 HH:mm」、昨天/跨年日期完整可读', () {
    final now = DateTime(2026, 12, 6, 9, 12);
    expect(chatDayDividerLabel(now, DateTime(2026, 12, 6, 9, 12)), '今天 09:12');
    expect(chatDayDividerLabel(now, DateTime(2026, 12, 6, 15, 5)), '今天 15:05');
    expect(
      chatDayDividerLabel(
        now,
        DateTime(2026, 12, 6, 15, 5),
        includeToday: false,
      ),
      '15:05',
    );
    expect(chatDayDividerLabel(now, DateTime(2026, 12, 5, 20, 8)), '昨天 20:08');
    expect(
      chatDayDividerLabel(DateTime(2027, 1, 1), DateTime(2026, 12, 31, 20, 8)),
      '昨天 20:08',
    );
    expect(
      chatDayDividerLabel(now, DateTime(2026, 12, 3, 20, 8)),
      '12月3日 20:08',
    );
    expect(
      chatDayDividerLabel(now, DateTime(2025, 1, 2, 7, 30)),
      '2025年1月2日 07:30',
    );
  });

  testWidgets('消息流按天插入居中分割行，取代每条气泡的时间戳', (tester) async {
    final lastYear = DateTime.now().year - 1;
    final firstLabel = '$lastYear年11月20日 09:12';
    final history = _FakeHistorySource(<ChatHistoryEntry>[
      ChatHistoryEntry(
        id: 'old1',
        role: 'user',
        text: '前天的一条',
        createdAt: DateTime(lastYear, 11, 20, 9, 12),
      ),
      ChatHistoryEntry(
        id: 'old2',
        role: 'agent',
        text: '前一天的回复',
        createdAt: DateTime(lastYear, 11, 22, 20, 8),
      ),
      ChatHistoryEntry(
        id: 'old3',
        role: 'user',
        text: '今天的一条',
        createdAt: DateTime.now(),
      ),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          chatHistoryProvider.overrideWithValue(history),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 消息都在场。
    expect(find.text('前天的一条'), findsOneWidget);
    expect(find.text('前一天的回复'), findsOneWidget);
    expect(find.text('今天的一条'), findsOneWidget);

    // 三条消息跨三天 → 三个分割行；标签按定版语义。
    expect(find.text(firstLabel), findsOneWidget);
    expect(find.text('$lastYear年11月22日 20:08'), findsOneWidget);
    expect(find.textContaining('今天 '), findsOneWidget);

    // 每条气泡下不再有 HH:mm 时间戳（方向 C 只保留分割行）。
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            RegExp(r'^\d{2}:\d{2}$').hasMatch(widget.data ?? ''),
      ),
      findsNothing,
      reason: 'AD-046 §四④：每条 micro 时间戳由居中分割行取代',
    );

    // 分割行是浅色次文字（sub 令牌），非正文黑。
    final divider = tester.widget<Text>(find.text(firstLabel));
    expect(divider.style!.fontSize, AppFontScale.micro.size);
    expect(divider.style!.color, AppTokens.light.color('sub'));
  });

  testWidgets('同天每条用户消息起组，助手回复沿用所属组时间', (tester) async {
    final base = DateTime.now();
    final history = _FakeHistorySource(<ChatHistoryEntry>[
      ChatHistoryEntry(id: 'a1', role: 'user', text: '今天第一条', createdAt: base),
      ChatHistoryEntry(
        id: 'a2',
        role: 'agent',
        text: '今天第二条',
        createdAt: base.add(const Duration(seconds: 30)),
      ),
      ChatHistoryEntry(
        id: 'a3',
        role: 'user',
        text: '今天第三条',
        createdAt: base.add(const Duration(minutes: 3)),
      ),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          chatHistoryProvider.overrideWithValue(history),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Text &&
            (w.key?.toString().contains('chat-day-divider-') ?? false),
      ),
      findsNWidgets(2),
    );
    expect(
      find.textContaining('今天 '),
      findsOneWidget,
      reason: '当日首组带今天，后续组显示HH:mm',
    );
    expect(
      find.text(
        chatDayDividerLabel(
          base,
          base.add(const Duration(minutes: 3)),
          includeToday: false,
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('今天第一条'), findsOneWidget);
    expect(find.text('今天第二条'), findsOneWidget);
  });
}
