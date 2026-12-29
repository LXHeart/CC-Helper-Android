import 'dart:typed_data';

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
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
        PoolModel(id: 'B'),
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
      modeKey: 'hybrid',
      kModelPoolPref: _pool.encode(),
    });
    c = ProviderContainer(
      overrides: [
        settingsPrefsProvider.overrideWith((_) async => prefs),
        activeModelsProvider.overrideWith((_) async => {'vl', 'asr'}),
        secureSecretStoreProvider.overrideWithValue(secrets),
      ],
    );
    addTearDown(c.dispose);
    await c.read(settingsPrefsProvider.future);
    await c.read(activeModelsProvider.future);
  }

  test('三种全局模式、四项功能与处理偏好逐一组合，旧版选择不变', () async {
    await prepare();
    expect(AiMode.values.map((m) => m.label), ['纯本地', '自动混合', '仅云端']);
    for (final raw in ['auto', 'hybrid']) {
      expect(readMode(MemorySettingsPrefs({modeKey: raw})), AiMode.auto);
    }
    expect(readMode(MemorySettingsPrefs({modeKey: 'bad'})), AiMode.local);
    for (final cap in AiCapability.values) {
      expect(c.read(modelPoolProvider).preference(cap), AiMode.auto);
      for (final item in AiMode.values) {
        final config = ModelPoolConfig.decode(
          _pool.copyWith(preferences: {cap: item}).encode(),
        );
        expect(config.assignments, _pool.assignments);
        expect(config.modeFor(AiMode.local, cap), AiMode.local);
        expect(config.modeFor(AiMode.cloud, cap), AiMode.cloud);
        expect(config.modeFor(AiMode.auto, cap).name, item.name);
      }
    }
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
          const ModelPoolConfig(preferences: {AiCapability.text: AiMode.local}),
        );
    c.invalidate(modelPoolProvider);
    expect(
      c.read(modelPoolProvider).preference(AiCapability.text),
      AiMode.local,
    );
    const req = LlmRequest(
      model: 'A',
      messages: [ChatMessage(role: 'user', content: '测试')],
    );
    expect(await c.read(poolLlmClientProvider).chat(req).single, isA<Fail>());
    expect(secrets.readLog, isEmpty);
  });

  test('本机识别可以单独开启云端润色，按住后改为纯本地会撤销润色', () async {
    await prepare();
    await c
        .read(modelPoolProvider.notifier)
        .save(
          _pool.copyWith(
            preferences: {
              AiCapability.asr: AiMode.local,
              AiCapability.polish: AiMode.cloud,
            },
          ),
        );
    final asr = FakeAsrClient();
    final polish = FakeVoicePolisher();
    final controller = VoiceInputController(
      recorder: FakeVoiceRecorder(audio: Uint8List.fromList([1, 2, 3])),
      asrClient: asr,
      polisher: polish,
      canUpload: () => c.read(voiceRoutingProvider).asr,
      useCloud: () => c.read(voiceRoutingProvider).asr,
      canPolish: () => c.read(voiceRoutingProvider).polish,
      localRecognition: (_) async => '我想去散步',
    );
    addTearDown(controller.dispose);
    await controller.press();
    await controller.release();
    expect(asr.callCount, 0);
    expect(polish.callCount, 1);
    await controller.press();
    await prefs.setString(modeKey, 'local');
    c.invalidate(aiModeProvider);
    await controller.release();
    expect(asr.callCount, 0);
    expect(polish.callCount, 1);
  });

  test('指定云端识别可覆盖本机优先，缺少模型时不能偷偷改用其他服务', () async {
    await prepare();
    expect(c.read(voiceRoutingProvider).asr, isFalse);
    final config = _pool.copyWith(
      preferences: {
        AiCapability.asr: AiMode.cloud,
        AiCapability.polish: AiMode.local,
      },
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

  testWidgets('窄屏深色页面选择云端模型，切换全局模式再恢复独立分配', (tester) async {
    await prepare();
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: buildTheme(AppTokens.dark),
          home: const ModelPoolPage(),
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

    await tap('文字对话');
    await tap('指定云端');
    await tap('B · 甲');
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'B · 甲'),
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
    expect(c.read(modelPoolProvider).assignmentFor(AiCapability.text), 'a::B');
    expect(find.textContaining('上传对话和文档'), findsOneWidget);
    await tap('运行模式');
    await tap('纯本地');
    expect(find.textContaining('云端暂不生效'), findsWidgets);
    expect(c.read(voiceRoutingProvider).asr, isFalse);
    await tap('运行模式');
    await tap('仅云端');
    expect(find.text('未分配可用的云端模型'), findsOneWidget);
    await tap('运行模式');
    await tap('自动混合');
    c.invalidate(modelPoolProvider);
    await tester.pumpAndSettle();
    final pool = c.read(modelPoolProvider);
    expect(pool.preference(AiCapability.text), AiMode.cloud);
    expect(pool.assignmentFor(AiCapability.text), 'a::B');
    expect(pool.preference(AiCapability.asr), AiMode.auto);
    expect(find.textContaining('云端 · B · 甲'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
