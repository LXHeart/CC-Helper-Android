// ============================================================================
// test/chat/chat_nav_command_test.dart —— 对话页导航命令的**界面层**断言
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.1 / §2.7（对话页无顶栏后的页面进入路径）
//       + requirements/agent-chat.md §2.2（发送入口）
//       + 胶囊输入栏方案 M2（本地导航文法）/ M5（send() 接导航）/ M7（页面外壳）
//
// 【口径】
//   · 导航靠**纯本地文法**识别（`nav_intent.dart`：正则 + 词表）——零模型、
//     零网络，**无密钥与离线均可用**；
//   · 命中时**不进消息流 / 不写历史 / 不动待确认项 / 不进 LLM 队列**，只跳一次；
//   · 文法不命中的句子按普通对话发送（条目入流）；
//   · 手打与语音直发共用同一入口（语音用例用**假 ASR + 假整理器**，整理器走
//     `voicePolisherProvider` 覆盖 → 全程不发任何外网请求）。
// ============================================================================

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/confirmations.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/data_center_page.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/attachment_model_pool.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';
import 'voice_fakes.dart';

/// 一段「纯文本回复」脚本（普通消息走 LLM 路径时用）。
final List<LlmEvent> _plainReply = <LlmEvent>[
  const TextDelta('收到。'),
  const Done(),
];

/// 整个应用（对话页为根路由）。
Widget _app(List<Override> overrides) {
  return ProviderScope(overrides: overrides, child: const CcHelperApp());
}

/// 内存后端的存储会话（数据中心页读计数用；与 test/settings 同口径）。
Future<StorageSession> _session() async {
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

/// 对话条目的可比较快照（id + 角色 + 文本）。
///
/// ⚠️ 冷启动时对话页自己的前台扫描 / 简报闸会先写入条目（`onAppResumed`），
///    所以「导航不入流」不能断言「条目为空」，要断言**导航前后逐条一致**。
List<String> _snapshotEntries(ProviderContainer container) => <String>[
  for (final entry in container.read(chatControllerProvider).entries)
    '${entry.id}|${entry.role.name}|${entry.text}',
];

/// 导航类用例共用：导航前后条目逐条一致，且没有任何用户条目。
void _expectStreamUntouched(
  ProviderContainer container,
  List<String> before, {
  required String reason,
}) {
  expect(_snapshotEntries(container), before, reason: '$reason：导航前后条目逐条一致');
  expect(
    container
        .read(chatControllerProvider)
        .entries
        .where((ChatEntry entry) => entry.role == ChatRole.user),
    isEmpty,
    reason: '$reason：导航命令不作为消息入流（没有用户条目）',
  );
}

/// 输入一句话并点发送（等待落定）。
Future<void> _typeAndSend(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('chat-input')), text);
  await tester.pumpAndSettle();
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

/// 输入框当前文本（对话页被别的路由盖住时也能读）。
String _inputText(WidgetTester tester) {
  return tester
      .widget<TextField>(
        find.byKey(const Key('chat-input'), skipOffstage: false),
      )
      .controller!
      .text;
}

/// 按住输入区 500ms 后松手，等待语音直发完成。
Future<void> _releaseVoice(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('chat-input'))),
  );
  await tester.pump(kVoiceHoldDelay);
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('对话命令 → 页面跳转（纯本地识别）', () {
    testWidgets('输入「打开设置」点发送 → 进设置页；不入流、不写历史、零模型调用', (tester) async {
      final llm = ScriptedLlmClient(responses: <List<LlmEvent>>[_plainReply]);
      final history = InMemoryChatHistorySource();
      await tester.pumpWidget(
        _app(<Override>[
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          chatHistoryProvider.overrideWithValue(history),
        ]),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      final before = _snapshotEntries(container);
      final historyBefore = history.length;

      await _typeAndSend(tester, '打开设置');

      expect(find.byType(SettingsPage), findsOneWidget, reason: '进入设置页');
      expect(find.byType(DataCenterPage), findsNothing);
      _expectStreamUntouched(container, before, reason: '导航不产生任何对话消息或卡片');
      expect(history.length, historyBefore, reason: '不写历史');
      expect(llm.callCount, 0, reason: '本地识别，不进 LLM 队列');
      expect(_inputText(tester), isEmpty, reason: '草稿由输入区既有路径清空');
    });

    testWidgets('输入「打开数据中心」点发送 → 进数据中心页；对话无新增条目', (tester) async {
      final llm = ScriptedLlmClient();
      final session = await _session();
      await tester.pumpWidget(
        _app(<Override>[
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          storageSessionProvider.overrideWithValue(session),
        ]),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      final before = _snapshotEntries(container);

      await _typeAndSend(tester, '打开数据中心');

      expect(find.byType(DataCenterPage), findsOneWidget, reason: '进入数据中心页');
      expect(find.byType(SettingsPage), findsNothing);
      _expectStreamUntouched(container, before, reason: '「打开数据中心」');
      expect(_inputText(tester), isEmpty);
      expect(llm.callCount, 0);
    });

    testWidgets('从对话打开本机助手，导航不调用云服务或写聊天历史', (tester) async {
      final llm = ScriptedLlmClient();
      final history = InMemoryChatHistorySource();
      await tester.pumpWidget(
        _app(<Override>[
          storageSessionProvider.overrideWithValue(await _session()),
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          chatHistoryProvider.overrideWithValue(history),
        ]),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
        listen: false,
      );
      final before = _snapshotEntries(container);
      final historyBefore = history.length;
      await _typeAndSend(tester, '打开本机助手');
      expect(find.text('找记忆'), findsOneWidget);
      _expectStreamUntouched(container, before, reason: '只跳转');
      expect(history.length, historyBefore);
      expect(llm.callCount, 0);
    });

    testWidgets('无密钥（规则模式）下同样跳转：不走规则引擎、不入流', (tester) async {
      final llm = ScriptedLlmClient();
      final history = InMemoryChatHistorySource();
      await tester.pumpWidget(
        _app(<Override>[
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          chatHistoryProvider.overrideWithValue(history),
        ]),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      expect(
        find.byKey(const Key('connect-ai-card')),
        findsOneWidget,
        reason: '前提：无密钥首屏连接引导',
      );
      final before = _snapshotEntries(container);
      final historyBefore = history.length;

      await _typeAndSend(tester, '打开设置');

      expect(find.byType(SettingsPage), findsOneWidget, reason: '无密钥也能跳');
      _expectStreamUntouched(container, before, reason: '规则模式不会把这句当普通消息应答');
      expect(history.length, historyBefore);
      expect(llm.callCount, 0);
    });

    testWidgets('变体与裸目标同样命中：带后缀 / 词间标点 / 前置词 / 只说目标名', (tester) async {
      final session = await _session();
      const cases = <(String, Type)>[
        ('打开设置页', SettingsPage),
        ('打开，设置', SettingsPage),
        ('帮我打开设置', SettingsPage),
        ('设置', SettingsPage),
        ('去数据中心看看', DataCenterPage),
        ('数据中心', DataCenterPage),
      ];
      await tester.pumpWidget(
        _app(<Override>[
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          storageSessionProvider.overrideWithValue(session),
        ]),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      final before = _snapshotEntries(container);

      for (final (String phrase, Type page) in cases) {
        await _typeAndSend(tester, phrase);

        expect(find.byType(page), findsOneWidget, reason: '「$phrase」→ $page');
        _expectStreamUntouched(container, before, reason: '「$phrase」不入流');
        expect(_inputText(tester), isEmpty);

        // 回到对话页再试下一句。
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(ChatPage), findsOneWidget);
      }
    });
  });

  group('导航只跳一次', () {
    testWidgets('同一句命令连发两次 → 只入栈一页；返回一次即回到对话页', (tester) async {
      await tester.pumpWidget(
        _app(<Override>[
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
        ]),
      );
      await tester.pumpAndSettle();

      // 连发：两次发送之间不经过任何一帧（转场尚未开始）。
      final composer = tester.widget<ChatComposer>(find.byType(ChatComposer));
      composer.onSend('打开设置', DraftOrigin.handTyped);
      composer.onSend('打开设置', DraftOrigin.handTyped);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsPage), findsOneWidget, reason: '只入栈一页');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byType(SettingsPage),
        findsNothing,
        reason: '返回一次就回到对话页（没有叠出第二页）',
      );
      expect(find.byType(ChatPage), findsOneWidget);
    });
  });

  group('文法不命中 → 按普通对话发送', () {
    testWidgets('怎么打开设置 / 打开设置和数据中心 / 设置提醒我明天九点起床 / OK 都入流，不跳转', (
      tester,
    ) async {
      final llm = ScriptedLlmClient(responses: <List<LlmEvent>>[_plainReply]);
      final history = InMemoryChatHistorySource();
      const phrases = <String>[
        '怎么打开设置',
        '不要打开设置',
        '打开设置和数据中心',
        '设置提醒我明天九点起床',
        'OK',
      ];
      await tester.pumpWidget(
        _app(<Override>[
          modelPoolProvider.overrideWith(AttachmentModelPool.new),
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          chatHistoryProvider.overrideWithValue(history),
        ]),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );

      for (final phrase in phrases) {
        await _typeAndSend(tester, phrase);
        expect(
          find.byType(SettingsPage),
          findsNothing,
          reason: '「$phrase」不跳设置',
        );
        expect(
          find.byType(DataCenterPage),
          findsNothing,
          reason: '「$phrase」不跳数据中心',
        );
        expect(
          find.byType(ChatPage),
          findsOneWidget,
          reason: '「$phrase」后仍在对话页',
        );
      }

      final userTexts = container
          .read(chatControllerProvider)
          .entries
          .where((ChatEntry entry) => entry.role == ChatRole.user)
          .map((ChatEntry entry) => entry.text)
          .toList();
      expect(userTexts, phrases, reason: '每一句都作为普通消息入流');
      expect(llm.received, phrases, reason: '每一句都走 LLM 队列');
      expect(
        (await history.loadOlder()).entries.map(
          (ChatHistoryEntry entry) => entry.text,
        ),
        containsAll(phrases),
        reason: '普通消息照常写历史',
      );
      expect(_inputText(tester), isEmpty);
    });
  });

  group('与待确认项的关系', () {
    testWidgets('有待确认项时说「打开设置」：只跳转，待确认项原样保留（既不取消也不确认）', (tester) async {
      final container = ProviderContainer(
        overrides: <Override>[
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      const pending = PendingConfirmation(
        confirmationId: 'confirm-nav-1',
        toolId: 'expiry.delete',
        args: <String, Object>{'id': 'item-1'},
        messageId: 'message-1',
        question: '要删除这件物品吗？',
        targetId: 'item-1',
      );
      final registry = container.read(confirmationRegistryProvider);
      registry.put(pending);
      expect(registry.pending, hasLength(1), reason: '前提：待确认项在册');
      final before = _snapshotEntries(container);

      await _typeAndSend(tester, '打开设置');

      expect(find.byType(SettingsPage), findsOneWidget, reason: '照常跳转');
      expect(registry.pending, hasLength(1), reason: '不取消待确认项');
      expect(registry.pending.single, same(pending));
      _expectStreamUntouched(container, before, reason: '「打开设置」不作为「确认」文本入流');
    });
  });

  group('语音直发', () {
    testWidgets('对着手机说「打开设置」（假 ASR + 假整理器）同样跳转；不发任何模型请求', (tester) async {
      final llm = ScriptedLlmClient();
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '打开设置');
      final polisher = FakeVoicePolisher(text: '打开设置');
      final history = InMemoryChatHistorySource();
      await tester.pumpWidget(
        _app(<Override>[
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          chatHistoryProvider.overrideWithValue(history),
          voiceRecorderProvider.overrideWithValue(recorder),
          modelPoolProvider.overrideWith(AttachmentModelPool.new),
          asrClientProvider.overrideWithValue(asr),
          voicePolisherProvider.overrideWithValue(polisher),
        ]),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      final before = _snapshotEntries(container);
      final historyBefore = history.length;

      await _releaseVoice(tester);

      expect(recorder.startCalls, 1, reason: '前提：长按确实启动了录音');
      expect(asr.callCount, 1, reason: '前提：识别确实跑过');
      expect(polisher.callCount, 0, reason: '完整导航指令可直接执行，跳过润色');
      expect(
        find.byType(SettingsPage),
        findsOneWidget,
        reason: '语音直发的导航命令同样跳转',
      );
      _expectStreamUntouched(container, before, reason: '语音导航同样不产生对话消息');
      expect(history.length, historyBefore);
      expect(llm.callCount, 0, reason: '全程不发任何模型请求');
      expect(_inputText(tester), isEmpty, reason: '直发不占用输入框');
    });
  });
}
