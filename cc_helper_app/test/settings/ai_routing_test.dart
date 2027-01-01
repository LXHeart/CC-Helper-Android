import 'dart:convert';
import 'dart:typed_data';

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/settings/model_calls.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/model_pool_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/voice_fakes.dart';
import '../support/fake_secure_secret_store.dart';

const _pool = ModelPoolConfig(
  providers: [
    PoolProvider(
      id: 'a',
      name: '甲',
      baseUrl: 'https://example.invalid',
      protocol: AiProtocol.chatCompletions,
      models: [
        PoolModel(id: 'A'),
        PoolModel(id: 'B', features: {ModelFeature.text, ModelFeature.asr}),
      ],
    ),
  ],
  assignments: {
    AiCapability.text: 'a::A',
    AiCapability.asr: 'a::B',
    AiCapability.polish: 'a::A',
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemorySettingsPrefs prefs;
  late ProviderContainer c;
  late FakeSecureSecretStore secrets;
  Future<void> prepare() async {
    secrets = FakeSecureSecretStore();
    prefs = MemorySettingsPrefs({
      'local_ai_mode_v1': 'cloud',
      kModelPoolPref: _pool.encode(),
    });
    c = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith((_) async => prefs),
        activeModelsProvider.overrideWith(
          (_) async => {'vl', 'asr', 'bge', 'zipformer'},
        ),
        secureSecretStoreProvider.overrideWithValue(secrets),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    await c.read(activeModelsProvider.future);
  }

  test('旧全局云端偏好不会扩展单项分配，安装本机模型也不改变选择', () async {
    await prepare();
    final pool = c.read(modelPoolProvider);
    expect(pool.assignments, _pool.assignments);
    expect(pool.assignmentFor(AiCapability.vision), isNull);
    expect(pool.assignmentFor(AiCapability.semantic), isNull);
    expect(pool.assignmentFor(AiCapability.tools), isNull);
    expect(pool.assignmentFor(AiCapability.asr), 'a::B');
    expect(c.read(voiceRoutingProvider).asr, isTrue);
    expect(c.read(voiceRoutingProvider).polish, isTrue);
  });

  test('图片和润色未分配时，即使文字模型可用也不读取任何云端密钥', () async {
    await prepare();
    await c
        .read(modelPoolProvider.notifier)
        .save(_pool.copyWith(assignments: {AiCapability.text: 'a::A'}));
    final client = c.read(poolLlmClientProvider);
    for (final purpose in [
      LlmPurpose.vision,
      LlmPurpose.polish,
      LlmPurpose.text,
    ]) {
      final request = LlmRequest(
        model: 'A',
        purpose: purpose,
        messages: [
          ChatMessage(
            role: 'user',
            content: '测试',
            images: purpose == LlmPurpose.text ? ['image'] : [],
          ),
        ],
      );
      expect(await client.chat(request).single, isA<Fail>());
    }
    expect(secrets.readLog, isEmpty);
  });

  test('只选本机的偏好无需供应商也可持久化，云端客户端不可绕过', () async {
    await prepare();
    await c
        .read(modelPoolProvider.notifier)
        .save(
          const ModelPoolConfig(assignments: {AiCapability.text: 'local::vl'}),
        );
    c.invalidate(modelPoolProvider);
    expect(c.read(modelPoolProvider).localFor(AiCapability.text), 'vl');
    const req = LlmRequest(
      model: 'A',
      messages: [ChatMessage(role: 'user', content: '测试')],
    );
    expect(await c.read(poolLlmClientProvider).chat(req).single, isA<Fail>());
    expect(secrets.readLog, isEmpty);
  });

  test('本机识别可以单独开启云端润色，按住后将润色改为仅本机会撤销润色', () async {
    await prepare();
    await c
        .read(modelPoolProvider.notifier)
        .save(
          _pool.copyWith(
            assignments: {
              AiCapability.asr: 'local::asr',
              AiCapability.polish: 'a::A',
            },
          ),
        );
    final asr = FakeAsrClient();
    final polish = FakeVoicePolisher();
    final controller = VoiceInputController(
      recorder: FakeVoiceRecorder(audio: Uint8List.fromList([1, 2, 3])),
      asrClient: asr,
      polisher: polish,
      routing: () => c.read(voiceRoutingProvider),
      localRecognition: (_) async => '我想去散步',
    );
    addTearDown(controller.dispose);
    await controller.press();
    await controller.release();
    expect(asr.callCount, 0);
    expect(polish.callCount, 1);
    await controller.press();
    await c
        .read(modelPoolProvider.notifier)
        .save(
          _pool.copyWith(
            assignments: {
              AiCapability.asr: 'local::asr',
              AiCapability.polish: 'local::vl',
            },
          ),
        );
    await controller.release();
    expect(asr.callCount, 0);
    expect(polish.callCount, 1);
  });

  test('语音识别与润色各自绑定，缺少模型时不能偷偷改用其他服务', () async {
    await prepare();
    expect(c.read(voiceRoutingProvider).asr, isTrue);
    final config = _pool.copyWith(
      assignments: {AiCapability.asr: 'a::B', AiCapability.polish: 'local::vl'},
    );
    await c.read(modelPoolProvider.notifier).save(config);
    expect(c.read(voiceRoutingProvider).asr, isTrue);
    expect(c.read(voiceRoutingProvider).polish, isFalse);
    await c
        .read(modelPoolProvider.notifier)
        .save(config.copyWith(assignments: {}));
    expect(c.read(voiceRoutingProvider).missingAsr, isTrue);
    expect(c.read(voiceRoutingProvider).asr, isFalse);
  });

  test('旧版本机偏好能迁移，逐项调整后重载仍生效', () async {
    await prepare();
    await prefs.setString('local_ai_mode_v1', 'local');
    final legacy = _pool.toJson()
      ..['preferences'] = {'text': 'cloud'}
      ..remove('routingVersion');
    await prefs.setString(kModelPoolPref, jsonEncode(legacy));
    c.invalidate(modelPoolProvider);
    final pool = c.read(modelPoolProvider);
    expect(pool.assignments, {
      AiCapability.text: 'local::vl',
      AiCapability.vision: 'local::vl',
      AiCapability.asr: 'local::asr',
      AiCapability.polish: 'local::vl',
    });
    await c
        .read(modelPoolProvider.notifier)
        .save(
          pool.copyWith(
            assignments: {...pool.assignments, AiCapability.text: 'a::A'},
          ),
        );
    c.invalidate(modelPoolProvider);
    expect(c.read(modelPoolProvider).assignmentFor(AiCapability.text), 'a::A');
    expect(c.read(modelPoolProvider).localFor(AiCapability.asr), 'asr');
  });

  testWidgets('待办理解需独立开启，云端未授权不可开启，换模型需重新选择', (tester) async {
    await prepare();
    tester.view.physicalSize = const Size(420, 2100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const AiCapabilitiesPage(initial: AiCapability.intent),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    const label = '用 AI 理解待办和闹钟';
    await tap('云端 · A · 甲');
    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, label))
          .onChanged,
      isNull,
    );
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tap(label);
    await tap('用 AI 理解日程');
    await tap('用 AI 理解笔记');
    await tap('用 AI 理解物品');
    await tap('用 AI 理解习惯');
    await tap('用 AI 理解体重');
    await tap('用 AI 理解睡眠');
    await tap('用 AI 理解预算');
    await tap('用 AI 理解订阅');
    await tap('用 AI 理解定时任务');
    await tap('用 AI 理解工具箱');
    await tap('保存');
    expect(c.read(modelPoolProvider).aiReminders, isTrue);
    expect(
      c.read(modelPoolProvider).allowsAction(ActionScope.schedule),
      isTrue,
    );
    expect(c.read(modelPoolProvider).allowsAction(ActionScope.ledger), isFalse);
    expect(c.read(modelPoolProvider).allowsAction(ActionScope.notes), isTrue);
    expect(c.read(modelPoolProvider).allowsAction(ActionScope.expiry), isTrue);
    for (final item in [
      ActionScope.habit,
      ActionScope.weight,
      ActionScope.sleep,
      ActionScope.budget,
      ActionScope.subscription,
      ActionScope.task,
      ActionScope.kit,
    ]) {
      expect(c.read(modelPoolProvider).allowsAction(item), isTrue);
    }
    await tap('意图识别');
    await tap('云端 · B · 甲');
    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, label))
          .value,
      isFalse,
    );
    await tap('保存');
    expect(c.read(modelPoolProvider).aiReminders, isFalse);
  });

  testWidgets('只保存云端分类不代表许可，授权后更换模型会重新确认', (tester) async {
    await prepare();
    tester.view.physicalSize = const Size(420, 2100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const AiCapabilitiesPage(initial: AiCapability.memoryClassify),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    const cap = AiCapability.memoryClassify;
    expect(find.text('本机 · Qwen3-VL-2B'), findsOneWidget);
    await tap('云端 · A · 甲');
    await tap('保存');
    expect(c.read(modelPoolProvider).assignmentFor(cap), 'a::A');
    expect(c.read(modelPoolProvider).permits(cap), isFalse);
    await tap(cap.label);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tap('保存');
    expect(c.read(modelPoolProvider).permits(cap), isTrue);
    await tap(cap.label);
    await tap('云端 · B · 甲');
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
    );
    await tap('保存');
    expect(c.read(modelPoolProvider).permits(cap), isFalse);
    await tap('偏好提取');
    await tap('本机规则提取偏好');
    await tap('保存');
    expect(c.read(modelPoolProvider).rulePreferences, isTrue);
    expect(
      c.read(modelPoolProvider).assignmentFor(AiCapability.preference),
      isNull,
    );
  });

  testWidgets('按消息追溯语音结果复用和对话，不统计重复步骤或别的消息', (tester) async {
    modelCalls.clear();
    addTearDown(modelCalls.clear);
    const voice = ModelPoolConfig(
      assignments: {
        AiCapability.captions: 'local::tinyasr',
        AiCapability.asr: 'local::tinyasr',
      },
    );
    modelCalls.record(
      voice,
      AiCapability.captions,
      ModelCallStatus.success,
      operationId: 'a',
      elapsed: const Duration(milliseconds: 12),
    );
    modelCalls.record(
      voice,
      AiCapability.asr,
      ModelCallStatus.reused,
      operationId: 'a',
    );
    modelCalls.record(
      _pool,
      AiCapability.polish,
      ModelCallStatus.success,
      operationId: 'a',
      tokens: 0,
    );
    modelCalls.rejectResult(AiCapability.polish, 'a');
    modelCalls.record(
      _pool,
      AiCapability.text,
      ModelCallStatus.success,
      operationId: 'b',
      tokens: 99,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const ModelCallsPage(operationId: 'a'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('调用 2 次'), findsOneWidget);
    expect(find.text('1 次有回执 · 共 0 Token'), findsOneWidget);
    expect(find.textContaining('复用结果'), findsOneWidget);
    expect(find.textContaining('结果未通过校验'), findsOneWidget);
    expect(find.textContaining('12 毫秒'), findsOneWidget);
    expect(find.textContaining('费用未知'), findsNWidgets(2));
    expect(find.textContaining('文字对话'), findsNothing);
  });

  for (final tokens in [AppTokens.light, AppTokens.dark]) {
    testWidgets('窄屏 ${tokens.id} 直接选择模型，保存云端模型不改变其他功能', (tester) async {
      await prepare();
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: buildTheme(tokens),
            home: const AiCapabilitiesPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      expect(find.textContaining('相关资料会直接发送'), findsOneWidget);
      await tap('文字对话');
      for (final choice in ['自动选择', '仅本机', '指定云端']) {
        expect(find.text(choice), findsNothing);
      }
      expect(find.text('本机 · Qwen3-VL-2B'), findsOneWidget);
      expect(find.text('本机 · Qwen3-ASR-0.6B'), findsNothing);
      await tap('云端 · B · 甲');
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, '云端 · B · 甲'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      await tap('保存');
      expect(find.text('保存'), findsNothing);
      expect(
        ModelPoolConfig.decode(prefs.getString(kModelPoolPref))
            .modelFor(AiCapability.text),
        'B',
      );
      expect(
        c.read(modelPoolProvider).assignmentFor(AiCapability.text),
        'a::B',
      );
      expect(find.text('运行模式'), findsNothing);
      final before = c.read(modelPoolProvider);
      await tap('文字对话');
      await tap('保存');
      expect(c.read(modelPoolProvider), same(before), reason: '未更改选择，不中断在途请求');
      expect(c.read(voiceRoutingProvider).asr, isTrue);
      c.invalidate(modelPoolProvider);
      await tester.pumpAndSettle();
      final pool = c.read(modelPoolProvider);
      expect(pool.providerFor(AiCapability.text)?.id, 'a');
      expect(pool.assignmentFor(AiCapability.text), 'a::B');
      expect(pool.assignmentFor(AiCapability.asr), 'a::B');
      expect(find.textContaining('云端 · B · 甲'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('各类业务均能直接选择模型，关闭语义检索不会启用其他能力', (tester) async {
    await prepare();
    tester.view.physicalSize = const Size(420, 2100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const AiCapabilitiesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final cap in AiCapability.values) {
      expect(find.text(cap.label), findsOneWidget, reason: cap.name);
    }
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await tap('记忆语义检索');
    expect(find.widgetWithText(ListTile, '云端 · A · 甲'), findsNothing);
    await tap('本机 · BGE-small-zh-v1.5');
    await tap('保存');
    expect(c.read(modelPoolProvider).localFor(AiCapability.semantic), 'bge');
    await tap('实时语音字幕');
    expect(find.widgetWithText(ListTile, '本机 · Qwen3-ASR-0.6B'), findsNothing);
    await tap('本机 · Zipformer');
    await tap('保存');
    await tap('记忆语义检索');
    await tap('只查关键词');
    await tap('保存');
    c.invalidate(modelPoolProvider);
    expect(c.read(modelPoolProvider).assignments, {
      ..._pool.assignments,
      AiCapability.captions: 'local::zipformer',
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('页面切换同名模型，重试不会读取新服务密钥，只有新请求命中正确的槽', (tester) async {
    await prepare();
    final initial = _pool.copyWith(
      providers: [
        ..._pool.providers,
        const PoolProvider(
          id: 'b',
          name: '乙',
          baseUrl: 'https://other.invalid',
          protocol: AiProtocol.chatCompletions,
          models: [PoolModel(id: 'A')],
        ),
      ],
    );
    await c.read(modelPoolProvider.notifier).save(initial);
    final pinned = c.read(modelPoolProvider);
    final client = c.read(poolLlmClientProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const AiCapabilitiesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['文字对话', '云端 · A · 乙', '保存']) {
      await tester.ensureVisible(find.text(label).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    Future<LlmEvent> send(ModelPoolConfig pool) => client
        .chat(
          LlmRequest(
            model: 'A',
            pinnedPool: pool,
            capability: AiCapability.text,
            messages: const [ChatMessage(role: 'user', content: '本机测试')],
          ),
        )
        .single;
    expect((await send(pinned) as Fail).error, isA<OutboundBlocked>());
    expect(secrets.readLog, isEmpty);
    expect((await send(c.read(modelPoolProvider)) as Fail).error, isA<NoKey>());
    expect(secrets.readLog, ['${kModelPoolSecretPrefix}b']);
    expect(modelCalls.value.first.status, ModelCallStatus.blocked);
  });

  testWidgets('调用记录区分未发出的步骤，统计回执并支持清空', (tester) async {
    modelCalls.clear();
    addTearDown(modelCalls.clear);
    modelCalls.record(
      _pool,
      AiCapability.text,
      ModelCallStatus.success,
      tokens: 417,
    );
    modelCalls.record(
      _pool,
      AiCapability.polish,
      ModelCallStatus.completeCommand,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppTokens.dark),
        home: const ModelCallsPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('调用 1 次'), findsOneWidget);
    expect(find.text('1 次有回执 · 共 417 Token'), findsOneWidget);
    expect(find.text('语音润色 · 保留原话，跳过润色'), findsOneWidget);
    expect(find.text('云端 · A · 甲 · 417 Token'), findsOneWidget);
    await tester.tap(find.text('清空记录'));
    await tester.pumpAndSettle();
    expect(find.text('暂无记录'), findsOneWidget);
  });
}
