// ============================================================================
// test/chat/chat_incognito_test.dart —— 不记模式：状态与 UI + 生效闸口
//                                                   （PA-1B · 步骤 9 / 10）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/personal-agent-design-2026-12-10.md 1.3.5
//       （开关位置 / 开启时输入区上方一行常驻提示 / 开启与关闭都要有明确状态
//         反馈，不静默切换 / 只在本次对话生效）
//       + docs/development/personal-agent-2026-12-10/workorders/PA-1B.md
//         §4 步骤 9、§5 步骤 9（测试计划 ①②）
//
// 【覆盖】
//   ① 开关默认关；开启后输入区上方出现常驻提示行（按 Key 查找，文案含
//      「不记模式」与「不存记忆 / 不进历史 / 不进备份」三项范围）；关闭后
//      提示行消失并给出状态反馈；开启同样给反馈（不静默切换）；
//   ② 状态不持久化：重建 controller（invalidate）回到默认关；新容器（等价
//      杀进程重进）默认关；切换本身不产生消息条目、不写聊天历史；
//   附加：与输入超限提示行、PA-0C 的裁剪提示行同处输入区上方时上下排列、
//        互不重叠（超限提示仍紧接输入区上沿）。
//
// 【生效闸口组（PA-1B · 步骤 10，评审 P2 双写口）】
//   ① 开启期间发送一轮（fake LLM）：`StorageKeys.chat` 键保持缺席；
//   ② 规则路（未配 key）与 LLM 路都不产生候选提议、`preferences` 键无新条目；
//   ③ 开启期间用户确认的业务写（fake 工具链 ledger.add）照常落库；
//   ④ 关闭后新一轮正常写历史，且之前不记的轮次不补记（历史只含新轮）；
//   ⑤ 全程无「你刚才在不记模式下说了……」类残留文案；
//   ⑥ 语音路径（评审 P2）：开启时发语音 → 转写与发送照常、`StorageKeys.chat`
//      无新条目（`_persistVoiceEntry` 的 append 口被闸）；关闭后语音正常落盘。
//
// ⚠️ 候选检测的「跳过」在检测路本身接线前（工单 §4 步骤 11/12）只能从
//   存储侧断言「没有偏好写入」；检测接线后本组断言仍须成立。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 开启时的常驻提示行文案（`chat_page.dart` 私有常量的对外可观察文案）。
const String _hintCopy = '不记模式：这次对话不存记忆、不进历史、不进备份';

/// 开启 / 关闭的即时状态反馈文案（SnackBar）。
const String _onFeedback = '已开启不记模式：这次对话不存记忆、不进历史、不进备份';
const String _offFeedback = '已关闭不记模式：之后的消息恢复正常记录';

Finder _toggle() => find.byKey(const Key('chat-incognito-toggle'));
Finder _toggleRow() => find.byKey(const Key('chat-incognito-toggle-row'));
Finder _hint() => find.byKey(const Key('chat-incognito-hint'));
Finder _feedback() => find.byType(SnackBar);
Finder _composer() => find.byKey(const Key('chat-composer'));

/// 包一层主题 + ProviderScope（与 `chat_page_shell_test.dart` 同款根层覆盖）。
Widget _host({ScriptedLlmClient? llm, ChatHistorySource? history}) {
  return ProviderScope(
    overrides: <Override>[
      llmClientProvider.overrideWithValue(llm ?? ScriptedLlmClient()),
      keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      chatHistoryProvider.overrideWithValue(
        history ?? InMemoryChatHistorySource(),
      ),
    ],
    child: MaterialApp(
      theme: buildTheme(AppTokens.light),
      darkTheme: buildTheme(AppTokens.dark),
      themeMode: ThemeMode.light,
      home: const ChatPage(),
    ),
  );
}

/// controller 级用例的容器（无界面；与页面测试同一组覆盖）。
ProviderContainer _container({
  ScriptedLlmClient? llm,
  ChatHistorySource? history,
}) {
  return ProviderContainer(
    overrides: <Override>[
      llmClientProvider.overrideWithValue(llm ?? ScriptedLlmClient()),
      keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      chatHistoryProvider.overrideWithValue(
        history ?? InMemoryChatHistorySource(),
      ),
    ],
  );
}

/// 页面里正在被观察的对话状态（不做值拷贝，只读）。
ChatState _state(WidgetTester tester) {
  return ProviderScope.containerOf(tester.element(find.byType(ChatPage)))
      .read(chatControllerProvider);
}

/// 真实存储会话（FakeRawStore 承载）——不记模式要断言「写没写某个存储键」，
/// 必须走 `PersistedChatHistorySource` / `PreferenceStore` 的真实写通道，
/// 不能只看内存历史源。
Future<StorageSession> _storageSession(FakeRawStore raw) async {
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    ),
  );
  await session.load();
  return session;
}

/// 闸口用例的容器（存储会话 + 假 LLM；key 传 null = 未配 key 的本地规则模式）。
ProviderContainer _gateContainer(
  StorageSession session,
  LlmClient llm, {
  String? key = 'sk-test',
}) {
  return ProviderContainer(
    overrides: <Override>[
      storageSessionProvider.overrideWithValue(session),
      llmClientProvider.overrideWithValue(llm),
      keyStoreProvider.overrideWithValue(FakeKeyStore(key)),
    ],
  );
}

/// 让控制器内部 `unawaited` 的异步链（发送队列 / 历史写 / 工具轮）跑完。
Future<void> _settle() => pumpEventQueue(times: 60);

/// 等到条件成立再继续（有上界；条件永不成立时交给后续断言如实报错）。
///
/// 模型流 / 工具轮的链路比单条流式回复长，固定 settle 次数在不同负载下
/// 可能不够 → 关键节点先等条件，再补一轮 [settle] 让历史链落定。
Future<void> _settleUntil(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 界面上的全部文本（断言「无残留文案」用）。
Iterable<String> _visibleTexts(ProviderContainer container) =>
    container.read(chatControllerProvider).entries.map((entry) => entry.text);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('不记模式 · 状态模型', () {
    test('默认关；copyWith 只改 incognito，其余字段不受影响', () {
      expect(ChatState.empty.incognito, isFalse, reason: '进程内默认关');
      final on = ChatState.empty.copyWith(incognito: true);
      expect(on.incognito, isTrue);
      final other = ChatState.empty.copyWith(draft: '草稿');
      expect(other.incognito, isFalse, reason: '改别的字段不把开关带开');
      expect(on.copyWith(draft: '草稿').incognito, isTrue, reason: '改别的字段不把开关带关');
    });

    test('不持久化：重建 controller 回到默认关，且切换不写消息 / 历史', () async {
      final history = InMemoryChatHistorySource();
      final container = _container(history: history);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      expect(container.read(chatControllerProvider).incognito, isFalse);
      chat.setIncognito(true);
      expect(container.read(chatControllerProvider).incognito, isTrue);
      // 开关是纯状态：不产生可见条目、不追加历史（重置开关 ≠ 一轮对话）。
      expect(container.read(chatControllerProvider).entries, isEmpty);
      expect(history.length, 0);

      // 控制器重建（invalidate 触发 build）→ 回到默认关。
      container.invalidate(chatControllerProvider);
      expect(
        container.read(chatControllerProvider).incognito,
        isFalse,
        reason: 'build() 从 ChatState.empty 重建，不读任何持久化值',
      );

      // 新容器 = 杀进程重进的等价物 → 同样默认关。
      final fresh = _container();
      addTearDown(fresh.dispose);
      expect(fresh.read(chatControllerProvider).incognito, isFalse);
    });
  });

  group('不记模式 · 输入区开关与提示行', () {
    testWidgets('默认关：开关显示「关」，没有提示行与反馈', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      expect(_state(tester).incognito, isFalse);
      expect(_toggle(), findsOneWidget, reason: '开关常驻在输入区附近');
      expect(
        find.descendant(of: _toggle(), matching: find.text('不记模式：关')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _toggle(), matching: find.text('不记模式：开')),
        findsNothing,
      );
      expect(_hint(), findsNothing, reason: '没开就不占位');
      expect(find.text(_hintCopy), findsNothing);
      expect(_feedback(), findsNothing, reason: '默认态不弹反馈');
    });

    testWidgets('开启：输入区上方出现常驻提示行（含范围文案）并给反馈；关闭：提示行消失并给反馈', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      await tester.tap(_toggle());
      await tester.pumpAndSettle();

      expect(_state(tester).incognito, isTrue, reason: '控制器状态已开启');
      expect(_hint(), findsOneWidget, reason: '常驻提示行按 Key 可查');
      expect(
        find.descendant(of: _hint(), matching: find.textContaining('不记模式')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _hint(), matching: find.text(_hintCopy)),
        findsOneWidget,
      );
      for (final scope in <String>['不存记忆', '不进历史', '不进备份']) {
        expect(
          find.descendant(of: _hint(), matching: find.textContaining(scope)),
          findsOneWidget,
          reason: '提示行如实写明范围：$scope',
        );
      }
      expect(
        find.descendant(of: _toggle(), matching: find.text('不记模式：开')),
        findsOneWidget,
        reason: '开关同时用文字写明状态（不只用颜色表意）',
      );
      // 开启也要有明确反馈（设计 1.3.5：不静默切换）。
      expect(
        find.descendant(of: _feedback(), matching: find.text(_onFeedback)),
        findsOneWidget,
      );

      // 提示行在输入区上方；开关行也在输入区上方（与设计「输入区附近」一致）。
      final hintRect = tester.getRect(_hint());
      final toggleRect = tester.getRect(_toggleRow());
      final composerRect = tester.getRect(_composer());
      expect(hintRect.height, greaterThan(0));
      expect(
        toggleRect.bottom,
        lessThanOrEqualTo(hintRect.top),
        reason: '开关行在提示行之上（既有的「超限提示紧接输入区上沿」口径不被打断）',
      );
      expect(hintRect.bottom, lessThanOrEqualTo(composerRect.top));

      await tester.tap(_toggle());
      await tester.pumpAndSettle();

      expect(_state(tester).incognito, isFalse);
      expect(_hint(), findsNothing, reason: '关闭后常驻提示行消失');
      expect(find.text(_hintCopy), findsNothing);
      expect(
        find.descendant(of: _toggle(), matching: find.text('不记模式：关')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _feedback(), matching: find.text(_offFeedback)),
        findsOneWidget,
        reason: '关闭也要有明确的状态反馈',
      );
      expect(
        find.descendant(of: _feedback(), matching: find.text(_onFeedback)),
        findsNothing,
        reason: '旧反馈已被替换，不叠两条',
      );
    });

    testWidgets('与超限提示行共存：两行上下排列、不重叠，超限提示仍紧接输入区上沿', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chat-input')), 'a' * 2001);
      await tester.pump();
      final overLimit = find.byKey(const Key('chat-overlimit-hint'));
      expect(overLimit, findsOneWidget, reason: '前提：超限提示行在场');

      await tester.tap(_toggle());
      await tester.pumpAndSettle();

      expect(_hint(), findsOneWidget);
      expect(overLimit, findsOneWidget, reason: 'PA-1B 加行不挤掉既有提示行');
      final hintRect = tester.getRect(_hint());
      final overLimitRect = tester.getRect(overLimit);
      final composerRect = tester.getRect(_composer());
      expect(
        hintRect.bottom,
        lessThanOrEqualTo(overLimitRect.top),
        reason: '不记模式提示行排在既有提示行之上，互不重叠',
      );
      expect(
        overLimitRect.bottom,
        moreOrLessEquals(composerRect.top, epsilon: 0.5),
        reason: '既有口径保留：超限提示紧接输入区上沿',
      );
    });

    testWidgets('与 PA-0C 裁剪提示行共存：两行都在场、上下排列不重叠', (tester) async {
      final history = InMemoryChatHistorySource();
      for (var i = 0; i < 14; i++) {
        await history.append(
          ChatHistoryEntry(
            id: 'h$i',
            role: i.isEven ? 'user' : 'agent',
            text: '历史消息 $i',
            createdAt: DateTime(2026, 12, 1, 8, i),
          ),
        );
      }
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      await tester.pumpWidget(_host(llm: llm, history: history));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('chat-input')), '你好');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final truncated = find.byKey(const Key('chat-context-truncated-hint'));
      expect(
        _state(tester).contextReport?.truncated,
        isTrue,
        reason: '前提：14 条历史 + 当轮 > 上下文窗口（12 条）',
      );
      expect(truncated, findsOneWidget);

      await tester.tap(_toggle());
      await tester.pumpAndSettle();

      expect(_hint(), findsOneWidget);
      expect(truncated, findsOneWidget, reason: 'PA-1B 加行不挤掉 PA-0C 的裁剪提示行');
      final hintRect = tester.getRect(_hint());
      final truncatedRect = tester.getRect(truncated);
      expect(
        hintRect.bottom,
        lessThanOrEqualTo(truncatedRect.top),
        reason: '不记模式提示行在裁剪提示行之上，互不重叠',
      );
    });
  });

  group('不记模式 · 生效闸口（历史双写口 / 候选检测 / 业务写）', () {
    test('开启期间发送一轮：chat 键保持缺席；关闭后新一轮正常写、旧轮不补记', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final chatBefore = raw.disk[StorageKeys.chat];
      final preferencesBefore = raw.disk[StorageKeys.preferences];
      expect(chatBefore, isNull, reason: '前提：开跑前历史键本来就空');
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('不记轮的回复'), const Done()],
          <LlmEvent>[const TextDelta('正常轮的回复'), const Done()],
        ],
      );
      final container = _gateContainer(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.setIncognito(true);
      chat.send('不记轮的这句话');
      await _settleUntil(() => _visibleTexts(container).contains('不记轮的回复'));
      await _settle();

      // 消息照常上屏，但存储无痕（杀进程重进的存储侧等价断言）。
      expect(
        _visibleTexts(container),
        containsAll(<String>['不记轮的这句话', '不记轮的回复']),
        reason: '不记模式只关写盘，不关对话本身',
      );
      // 备份只读同名 `StorageKeys.chat` 键（`exportBackup` 内读取）→ 键缺席
      //   即「不进备份」同时成立。
      expect(
        raw.disk[StorageKeys.chat],
        chatBefore,
        reason: '不进历史：StorageKeys.chat 键保持缺席/不变',
      );
      expect(
        raw.writeLog,
        isNot(contains(StorageKeys.chat)),
        reason: '连写尝试都不发生（文本 user / agent 两条路径都走 _historyAppend）',
      );
      expect(
        raw.disk[StorageKeys.preferences],
        preferencesBefore,
        reason: '不记模式不产生候选提议 → preferences 键无新条目',
      );
      // 前置守卫：不记模式下的请求不得带出内部候选 schema（该 schema 在工单
      //   §4 步骤 11 才接线；接线后本断言仍须成立）。
      expect(llm.callCount, 1, reason: '前提：这一轮确实发出了模型请求');
      expect(
        llm.requests.last.tools.any(
          (schema) => schema.id == 'preference.candidate',
        ),
        isFalse,
      );

      // 关闭后新一轮正常记录；之前不记的轮次不补记。
      chat.setIncognito(false);
      chat.send('正常轮的这句话');
      await _settleUntil(() => _visibleTexts(container).contains('正常轮的回复'));
      await _settle();

      expect(raw.has(StorageKeys.chat), isTrue);
      final persisted = await container.read(chatHistoryProvider).loadOlder();
      expect(persisted.entries.map((entry) => entry.text).toList(), <String>[
        '正常轮的这句话',
        '正常轮的回复',
      ], reason: '历史只含关闭后新一轮的 user + agent 两条，不补记旧轮');

      // 全程无残留提示（设计 1.4「不记模式不留痕」）。
      for (final text in _visibleTexts(container)) {
        expect(text.contains('不记模式'), isFalse);
        expect(text.contains('你刚才'), isFalse);
      }
    });

    test('规则模式（未配 key）开启期间：chat 与 preferences 键都不落盘、零偏好条目', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final chatBefore = raw.disk[StorageKeys.chat];
      final preferencesBefore = raw.disk[StorageKeys.preferences];
      final llm = ScriptedLlmClient();
      final container = _gateContainer(session, llm, key: null);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.setIncognito(true);
      // 规则路候选会命中的句式（「以后别…」）——不记模式下不得转成提议。
      chat.send('以后别在我睡觉时打电话');
      await _settle();

      expect(llm.callCount, 0, reason: '未配 key → 本地规则模式，零模型请求');
      expect(
        raw.disk[StorageKeys.chat],
        chatBefore,
        reason: '规则路的用户消息与回复都不进历史',
      );
      expect(
        raw.disk[StorageKeys.preferences],
        preferencesBefore,
        reason: '不记模式不产生候选提议 → preferences 键无新条目',
      );
      final preferences = await session.service.preferenceStore.loadState();
      expect(preferences.readable, isTrue);
      expect(preferences.items, isEmpty, reason: '不记模式全程无偏好条目（含 pending 候选）');
      for (final text in _visibleTexts(container)) {
        expect(text.contains('不记模式'), isFalse);
        expect(text.contains('你刚才'), isFalse);
      }
    });

    test('开启期间：用户确认的业务写照常落库；偏好候选无产出；chat 键仍不落盘', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final chatBefore = raw.disk[StorageKeys.chat];
      final preferencesBefore = raw.disk[StorageKeys.preferences];
      final memoryBefore = raw.disk[StorageKeys.personalMemory];
      final weeklyBefore = raw.disk[StorageKeys.weeklySummaries];
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          toolCallEvents('c1', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
          }),
          <LlmEvent>[const TextDelta('记好了。'), const Done()],
        ],
      );
      final container = _gateContainer(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.setIncognito(true);
      chat.send('顺手记一笔午餐 35');
      await _settleUntil(
        () => container
            .read(chatControllerProvider)
            .entries
            .any((entry) => entry.card != null),
      );
      await _settle();

      // 业务写（toolExecutor 链）不受不记模式影响：用户的即时指令照常落库。
      final records = await container.read(toolServicesProvider).ledger.list();
      expect(records.map((record) => record.amountCents).toList(), <int>[
        3500,
      ], reason: '业务动作是显式指令、不是记忆沉淀 → 照常落库');
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .any((entry) => entry.card != null),
        isTrue,
        reason: '工具结果卡照常出现在对话里',
      );

      // 不记模式不产生候选提议：偏好层零写入（条目与冷却表都为空）。
      expect(raw.disk[StorageKeys.preferences], preferencesBefore);
      final preferences = await session.service.preferenceStore.loadState();
      expect(preferences.readable, isTrue);
      expect(preferences.items, isEmpty);
      expect(preferences.rejectedCandidates, isEmpty);
      // 记忆三层（事实 / 偏好 / 周摘要）在对话内都没有写路径。
      expect(raw.disk[StorageKeys.personalMemory], memoryBefore);
      expect(raw.disk[StorageKeys.weeklySummaries], weeklyBefore);

      // 业务写不绕过历史闸口：本轮仍不留痕。
      expect(raw.disk[StorageKeys.chat], chatBefore);
      expect(raw.writeLog, isNot(contains(StorageKeys.chat)));
    });

    test('开启期间发语音：转写与发送照常但不落历史；关闭后语音正常落盘', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final chatBefore = raw.disk[StorageKeys.chat];
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('收到。'), const Done()],
          <LlmEvent>[const TextDelta('收到。'), const Done()],
        ],
      );
      final container = _gateContainer(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.setIncognito(true);
      final result = Completer<VoiceSubmissionResult>();
      final delivery = chat.sendVoice(
        VoiceSubmission(
          duration: const Duration(seconds: 3),
          result: result.future,
        ),
      );
      // `sendVoice` 同步插入语音气泡并立即走 `_persistVoiceEntry(append: true)`
      //   ——这一步先于文本路径、绕过 `_historyAppend` 的方法入口闸。
      //   ⚠️ 此刻不能立刻断言「没写过 chat 键」：首次落盘是 unawaited 的异步
      //   写链，同步段结束时写盘本来就还没发生，断言恒真（评审 T4）。等本轮
      //   结算后再断言写日志——闸口缺失时那时必然已留下写记录。

      result.complete(const VoiceSubmissionResult.success('今天有点累'));
      await delivery;
      await _settleUntil(() => llm.received.isNotEmpty);
      await _settle();

      expect(
        raw.writeLog,
        isNot(contains(StorageKeys.chat)),
        reason: '语音首次落盘的 append 口被闸住（结算后仍无写尝试）',
      );
      expect(llm.received, <String>['今天有点累'], reason: '转写与发送照常，不记模式不影响对话本身');
      expect(_visibleTexts(container), contains('今天有点累'));
      expect(
        raw.disk[StorageKeys.chat],
        chatBefore,
        reason: '转写完成后的 replace 更新不会把未落盘条目新写成条目',
      );

      // 关闭后发语音正常落盘。
      chat.setIncognito(false);
      final secondResult = Completer<VoiceSubmissionResult>();
      final secondDelivery = chat.sendVoice(
        VoiceSubmission(
          duration: const Duration(seconds: 3),
          result: secondResult.future,
        ),
      );
      secondResult.complete(const VoiceSubmissionResult.success('明天要带伞'));
      await secondDelivery;
      await _settleUntil(() => llm.received.length >= 2);
      await _settle();

      final persisted = await container.read(chatHistoryProvider).loadOlder();
      final texts = persisted.entries.map((entry) => entry.text).toList();
      expect(texts, contains('明天要带伞'), reason: '关闭后语音正常落盘');
      expect(texts, isNot(contains('今天有点累')), reason: '不记轮次不补记');
      expect(raw.has(StorageKeys.chat), isTrue);
    });
  });
}
