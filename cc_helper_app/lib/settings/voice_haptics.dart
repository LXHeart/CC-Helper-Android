import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'strict_ui_preferences.dart';

/// Discrete, device-adapted recording feedback levels.
enum VoiceHapticStrength {
  /// No vibration request.
  off('关闭'),

  /// A subtle pulse.
  light('轻'),

  /// Default pulse.
  medium('中'),

  /// More noticeable pulse.
  strong('强');

  const VoiceHapticStrength(this.label);

  /// Setting label.
  final String label;

  /// Existing installations start with medium feedback.
  static VoiceHapticStrength parse(String? value) {
    for (final item in values) {
      if (item.name == value) return item;
    }
    return medium;
  }
}

/// Storage key shared by settings and the recording gesture.
const String voiceHapticStrengthKey = 'cc.voice.hapticStrength.v1';

/// Last successfully read or saved vibration strength.
final voiceHapticStrengthProvider =
    AsyncNotifierProvider<VoiceHapticStrengthNotifier, VoiceHapticStrength>(
      VoiceHapticStrengthNotifier.new,
      retry: (_, _) => null,
    );

/// Serial writes keep the visible value in step with disk.
class VoiceHapticStrengthNotifier extends AsyncNotifier<VoiceHapticStrength> {
  Future<void> _tail = Future.value();
  int _generation = 0;

  @override
  Future<VoiceHapticStrength> build() async {
    _generation++;
    final prefs = await ref.watch(strictUiPreferencesProvider.future);
    return VoiceHapticStrength.parse(prefs.getString(voiceHapticStrengthKey));
  }

  /// Returns false when persistence failed; no speculative success state.
  Future<bool> save(VoiceHapticStrength strength) {
    final operation = _tail.then((_) async {
      if (!ref.mounted || !state.hasValue) return false;
      final generation = _generation;
      try {
        final prefs = await ref.read(strictUiPreferencesProvider.future);
        if (!ref.mounted || generation != _generation) return false;
        await prefs.setString(voiceHapticStrengthKey, strength.name);
        if (!ref.mounted || generation != _generation) return false;
        state = AsyncData(strength);
        return true;
      } on Object {
        return false;
      }
    });
    _tail = operation.then((_) {});
    return operation;
  }
}

/// Native feedback outcome; a successful API call is not a measured sensation.
enum VoiceHapticResult {
  /// Sent to the vibration service.
  requested,

  /// User chose off.
  off,

  /// System touch feedback is disabled.
  systemDisabled,

  /// Device or channel cannot provide vibration.
  unavailable,
}

/// Injectable native channel for recording feedback and the settings preview.
class VoiceHaptics {
  /// Uses the Android channel registered by MainActivity.
  const VoiceHaptics();

  /// Channel contract is exercised without starting microphone capture.
  static const MethodChannel channel = MethodChannel('cc_helper/voice_haptics');

  /// Never throws into the voice pipeline or requests feedback when off.
  Future<VoiceHapticResult> play(VoiceHapticStrength strength) async {
    if (strength == VoiceHapticStrength.off) return VoiceHapticResult.off;
    try {
      final result = await channel.invokeMethod<String>('vibrate', {
        'strength': strength.name,
      });
      return switch (result) {
        'requested' => VoiceHapticResult.requested,
        'systemDisabled' => VoiceHapticResult.systemDisabled,
        _ => VoiceHapticResult.unavailable,
      };
    } on Object {
      return VoiceHapticResult.unavailable;
    }
  }
}

/// The same service serves both settings preview and recording start.
final voiceHapticsProvider = Provider<VoiceHaptics>(
  (ref) => const VoiceHaptics(),
);
