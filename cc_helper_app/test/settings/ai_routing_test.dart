import 'dart:convert';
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
      'local_ai_mode_v1': 'cloud',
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

  test('旧版仅云端不再覆盖功能分配，四项选择分别保存', () async {
    await prepare();
    for (final cap in AiCapability.values) {
      expect(c.read(modelPoolProvider).preference(cap), AiMode.auto);
      for (final item in AiMode.values) {
        final config = ModelPoolConfig.decode(
          _pool.copyWith(preferences: {cap: item}).encode(),
        );
        expect(config.assignments, _pool.assignments);
        expect(config.preference(cap), item);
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

  test('本机识别可以单独开启云端润色，按住后将润色改为仅本机会撤销润色', () async {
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
    await c
        .read(modelPoolProvider.notifier)
        .save(
          _pool.copyWith(
            preferences: {
              AiCapability.asr: AiMode.local,
              AiCapability.polish: AiMode.local,
            },
          ),
        );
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

  test('旧版本机偏好能迁移，逐项调整后重载仍生效', () async {
    await prepare();
    await prefs.setString('local_ai_mode_v1', 'local');
    final legacy =
        _pool.copyWith(preferences: {AiCapability.text: AiMode.cloud}).toJson()
          ..remove('routingVersion');
    await prefs.setString(kModelPoolPref, jsonEncode(legacy));
    c.invalidate(modelPoolProvider);
    final pool = c.read(modelPoolProvider);
    expect(pool.preferences, hasLength(4));
    expect(pool.preferences.values, everyElement(AiMode.local));
    expect(pool.assignments, _pool.assignments);
    await c
        .read(modelPoolProvider.notifier)
        .save(
          pool.copyWith(
            preferences: {...pool.preferences, AiCapability.text: AiMode.auto},
          ),
        );
    c.invalidate(modelPoolProvider);
    expect(
      c.read(modelPoolProvider).preference(AiCapability.text),
      AiMode.auto,
    );
    expect(
      c.read(modelPoolProvider).preference(AiCapability.asr),
      AiMode.local,
    );
  });

  for (final tokens in [AppTokens.light, AppTokens.dark]) {
    testWidgets('窄屏 ${tokens.id} 三种选择可读，保存云端模型不改变其他功能', (tester) async {
      await prepare();
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: buildTheme(tokens),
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
      for (final choice in AiMode.values) {
        await tap(choice.label);
        for (final chip in tester.widgetList<ChoiceChip>(
          find.byType(ChoiceChip),
        )) {
          final bg = chip.color!.resolve({
            if (chip.selected) WidgetState.selected,
          })!;
          final label = tester.widget<RichText>(
            find
                .descendant(
                  of: find.byWidget(chip),
                  matching: find.byType(RichText),
                )
                .first,
          );
          final fg = label.text.style!.color!;
          expect(fg, chip.labelStyle!.color);
          final values = [bg.computeLuminance(), fg.computeLuminance()]..sort();
          expect(
            (values.last + 0.05) / (values.first + 0.05),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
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
      expect(
        c.read(modelPoolProvider).assignmentFor(AiCapability.text),
        'a::B',
      );
      expect(find.textContaining('上传对话和文档'), findsOneWidget);
      expect(find.text('运行模式'), findsNothing);
      expect(c.read(voiceRoutingProvider).asr, isFalse);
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
}
