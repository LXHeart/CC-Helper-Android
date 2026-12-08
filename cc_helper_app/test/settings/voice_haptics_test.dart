import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/strict_ui_preferences.dart';
import 'package:cc_helper_app/settings/voice_haptics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailPrefs extends MemorySettingsPrefs {
  @override
  Future<void> setString(String key, String value) async =>
      throw StateError('disk');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(VoiceHaptics.channel, null),
  );

  test(
    'off never reaches native; other levels send exact saved strength',
    () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(VoiceHaptics.channel, (call) async {
            calls.add(call);
            return 'requested';
          });
      const haptics = VoiceHaptics();
      expect(
        await haptics.play(VoiceHapticStrength.off),
        VoiceHapticResult.off,
      );
      expect(calls, isEmpty);
      for (final strength in [
        VoiceHapticStrength.light,
        VoiceHapticStrength.medium,
        VoiceHapticStrength.strong,
      ]) {
        expect(await haptics.play(strength), VoiceHapticResult.requested);
        expect(calls.last.method, 'vibrate');
        expect(calls.last.arguments, {'strength': strength.name});
      }
    },
  );

  test(
    'system-disabled and native failure are not reported as a pulse',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        VoiceHaptics.channel,
        (_) async => 'systemDisabled',
      );
      expect(
        await const VoiceHaptics().play(VoiceHapticStrength.strong),
        VoiceHapticResult.systemDisabled,
      );
      messenger.setMockMethodCallHandler(
        VoiceHaptics.channel,
        (_) async => throw PlatformException(code: 'fail'),
      );
      expect(
        await const VoiceHaptics().play(VoiceHapticStrength.strong),
        VoiceHapticResult.unavailable,
      );
    },
  );

  test('strength persists across fresh containers, initially medium', () async {
    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer();
    expect(
      await c.read(voiceHapticStrengthProvider.future),
      VoiceHapticStrength.medium,
    );
    expect(
      await c
          .read(voiceHapticStrengthProvider.notifier)
          .save(VoiceHapticStrength.off),
      isTrue,
    );
    c.dispose();
    final next = ProviderContainer();
    addTearDown(next.dispose);
    expect(
      await next.read(voiceHapticStrengthProvider.future),
      VoiceHapticStrength.off,
    );
  });

  test('failed save keeps original strength', () async {
    final c = ProviderContainer(
      overrides: [
        strictUiPreferencesProvider.overrideWith((_) async => _FailPrefs()),
      ],
    );
    addTearDown(c.dispose);
    await c.read(voiceHapticStrengthProvider.future);
    expect(
      await c
          .read(voiceHapticStrengthProvider.notifier)
          .save(VoiceHapticStrength.strong),
      isFalse,
    );
    expect(
      c.read(voiceHapticStrengthProvider).requireValue,
      VoiceHapticStrength.medium,
    );
  });
}
