import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'settings_widgets.dart';
import 'strict_ui_preferences.dart';
import 'voice_haptics.dart';

/// Recording feedback controls with an actual native preview action.
class VoiceHapticsPage extends ConsumerStatefulWidget {
  /// Opens vibration preferences.
  const VoiceHapticsPage({super.key});
  @override
  ConsumerState<VoiceHapticsPage> createState() => _VoiceHapticsPageState();
}

class _VoiceHapticsPageState extends ConsumerState<VoiceHapticsPage> {
  bool _busy = false;
  String? _feedback;
  bool _error = false;

  Future<void> _save(VoiceHapticStrength value) async {
    setState(() {
      _busy = true;
      _feedback = null;
    });
    final ok = await ref.read(voiceHapticStrengthProvider.notifier).save(value);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = !ok;
      _feedback = ok ? null : '没有保存成功，请重试。';
    });
  }

  Future<void> _preview(VoiceHapticStrength value) async {
    setState(() {
      _busy = true;
      _feedback = null;
    });
    final result = await ref.read(voiceHapticsProvider).play(value);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result == VoiceHapticResult.unavailable;
      _feedback = switch (result) {
        VoiceHapticResult.requested => '已发出${value.label}档震动，请感受手机反馈。',
        VoiceHapticResult.off => '震动已关闭。',
        VoiceHapticResult.systemDisabled => '系统触感反馈已关闭，请在系统设置中开启。',
        VoiceHapticResult.unavailable => '这台设备暂时无法提供震动反馈。',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(Theme.of(context).brightness);
    final value = ref.watch(voiceHapticStrengthProvider);
    return Scaffold(
      appBar: const SettingsTopBar(title: '语音震动'),
      body: SafeArea(
        child: value.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('震动设置读取失败'),
                TextButton(
                  onPressed: () {
                    ref.invalidate(strictUiPreferencesProvider);
                    ref.invalidate(voiceHapticStrengthProvider);
                  },
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
          data: (strength) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                '按住开始录音时，用一次短震动确认。',
                style: TextStyle(color: t.color('sub'), fontSize: 14),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Center(
                  child: LineIcon('voice', size: 70, color: t.color('text')),
                ),
              ),
              const Text('震动强度'),
              const SizedBox(height: 12),
              Material(
                color: t.color('card'),
                borderRadius: BorderRadius.all(t.radius('r-lg')),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    children: [
                      for (final option in VoiceHapticStrength.values)
                        Expanded(
                          child: Semantics(
                            selected: option == strength,
                            child: InkWell(
                              key: Key('haptic-${option.name}'),
                              borderRadius: BorderRadius.all(t.radius('r-md')),
                              onTap: _busy ? null : () => _save(option),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: option == strength
                                      ? t.color('block2')
                                      : t.color('card'),
                                  borderRadius: BorderRadius.all(
                                    t.radius('r-md'),
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    option.label,
                                    style: TextStyle(
                                      color: t.color('text'),
                                      fontWeight: option == strength
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  strength == VoiceHapticStrength.off
                      ? '长按录音时不震动'
                      : '当前：${strength.label}档反馈',
                  style: TextStyle(color: t.color('sub'), fontSize: 14),
                ),
              ),
              const SizedBox(height: 22),
              FilledButton(
                key: const Key('haptic-preview'),
                onPressed: _busy || strength == VoiceHapticStrength.off
                    ? null
                    : () => _preview(strength),
                child: const Text('试一下'),
              ),
              if (_feedback != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _feedback!,
                    key: const Key('haptic-feedback'),
                    style: TextStyle(color: t.color(_error ? 'danger' : 'sub')),
                  ),
                ),
              const SizedBox(height: 28),
              Material(
                color: t.color('card'),
                borderRadius: BorderRadius.all(t.radius('r-xl')),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '什么时候会震动？',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '长按并真正开始录音时，短震动一次。普通点按、未获麦克风权限或录音启动失败时不会触发。',
                        style: TextStyle(
                          color: t.color('sub'),
                          fontSize: 14,
                          height: 1.7,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '强度会适配手机的震动能力，并遵循系统触感设置。',
                style: TextStyle(
                  color: t.color('sub'),
                  fontSize: 12,
                  height: 1.7,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
