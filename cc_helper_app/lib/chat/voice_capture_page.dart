import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ai/llm_client.dart' show AgentAvailability;
import '../tokens/app_tokens.dart';
import '../local_agent/routing.dart'
    show privateModeProvider, voiceCancelEpochProvider;
import '../settings/model_pool.dart' show AiCapability;
import '../settings/model_pool_page.dart' show AiCapabilitiesPage;
import 'chat_controller.dart';
import 'nav_intent.dart';
import 'prompts.dart';
import 'voice_input.dart';
import 'voice_permission.dart';
import 'voice_polish_providers.dart';

/// 桌面小组件进入的独立语音对话页面。
///
/// 这里没有持续按压手势，因此用明确的发送和取消按钮结束录音。语音消息仍走
/// [ChatController.sendVoice]，识别期间页面保持挂载，避免提前销毁控制器。
class VoiceCapturePage extends ConsumerStatefulWidget {
  /// 创建语音对话页。
  const VoiceCapturePage({super.key});

  @override
  ConsumerState<VoiceCapturePage> createState() => _VoiceCapturePageState();
}

class _VoiceCapturePageState extends ConsumerState<VoiceCapturePage> {
  late final VoiceInputController _voice;
  String? _transcript;
  bool _submitting = false;
  bool _sent = false;
  bool _waitingForRoute = false;

  bool _stillVisible() {
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return false;
    if (route.isCurrent) return true;
    // 已被其他页面覆盖，只移除本页，不能关闭用户新打开的页面。
    Navigator.of(context).removeRoute(route);
    return false;
  }

  @override
  void initState() {
    super.initState();
    _voice = createVoiceInput(ref)..addListener(_onVoiceChanged);
    _voice.onTranscript = (text) {
      if (mounted) setState(() => _transcript = text);
    };
    _voice.onSubmitted = (submission) {
      _sent = true;
      final message = Completer<ChatNavTarget?>();
      final send = ref
          .read(chatControllerProvider.notifier)
          .sendVoice(submission, onMessage: () => message.complete(null));
      // 普通消息定稿后即返回对话。导航必须等控制器按提交顺序核对完目标。
      final destination = Future.any([send, message.future])
          .onError((Object _, StackTrace _) => null);
      unawaited(
        submission.result.then<void>(
          (_) async {
            if (!mounted || !_stillVisible()) return;
            setState(() => _waitingForRoute = true);
            final target = await destination;
            if (!mounted || !_stillVisible()) return;
            if (_voice.warning.isNotEmpty) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(_voice.warning)));
            }
            if (target != null) {
              unawaited(
                Navigator.of(context)
                    .pushReplacementNamed<void, void>(target.route),
              );
            } else {
              Navigator.of(context).pop();
            }
          },
          onError: (Object error, StackTrace stack) {
            if (mounted && _stillVisible()) {
              Navigator.of(context).pop();
            }
          },
        ),
      );
    };
    WidgetsBinding.instance.addPostFrameCallback((_) => _startRecording());
  }

  @override
  void dispose() {
    _voice.removeListener(_onVoiceChanged);
    _voice.dispose();
    super.dispose();
  }

  void _onVoiceChanged() {
    if (mounted) setState(() {});
  }

  void _startRecording({bool userInitiated = false}) {
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent == false ||
        _submitting ||
        _sent ||
        (ref.read(privateModeProvider) && ref.read(voiceRoutingProvider).asr) ||
        ref.read(voiceRoutingProvider).missingAsr) {
      return;
    }
    if (_voice.state.phase != VoiceInputPhase.idle &&
        _voice.state.phase != VoiceInputPhase.failed) {
      return;
    }
    if (_voice.state.permissionDenied && !userInitiated) return;
    final availability = voiceAvailability(
      ref.read(voiceRoutingProvider),
      ref.read(connectivityProvider),
    );
    if (availability == AgentAvailability.noKey ||
        availability == AgentAvailability.offline) {
      return;
    }
    _transcript = null;
    unawaited(_voice.press());
  }

  Future<void> _submit() async {
    if (_submitting || _voice.state.phase != VoiceInputPhase.recording) return;
    setState(() => _submitting = true);
    await _voice.release();
    if (!mounted || _sent) return;
    setState(() => _submitting = false);
  }

  Future<void> _cancel() async {
    if (_voice.state.phase == VoiceInputPhase.recording) {
      await _voice.cancel();
    }
    if (mounted && _stillVisible()) Navigator.of(context).pop();
  }

  Future<void> _openMicrophoneSettings() async {
    final opened = await openAppSettings();
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('请在系统设置中允许 CC 使用麦克风。')));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    ref.listen(voiceCancelEpochProvider, (_, _) => unawaited(_voice.cancel()));
    ref.listen(privateModeProvider, (_, enabled) {
      if (!enabled) return;
      _voice.restrictToDevice();
      if (ref.read(voiceRoutingProvider).asr) unawaited(_voice.cancel());
    });
    ref.listen<AgentAvailability>(connectivityProvider, (previous, next) {
      _startRecording();
    });
    ref.listen(voiceRoutingProvider, (previous, next) {
      if (!next.missingAsr && _voice.state.phase == VoiceInputPhase.idle) {
        _startRecording();
      }
    });
    final phase = _voice.state.phase;
    final recording = phase == VoiceInputPhase.recording;
    final processing =
        phase == VoiceInputPhase.recognizing ||
        phase == VoiceInputPhase.polishing ||
        _submitting;
    final failed = phase == VoiceInputPhase.failed;
    final route = ref.watch(voiceRoutingProvider);
    final localOnly = ref.watch(privateModeProvider);
    final requireLocal = localOnly && route.asr;
    final availability = voiceAvailability(
      route,
      ref.watch(connectivityProvider),
    );
    final status = switch (phase) {
      VoiceInputPhase.recording => '正在聆听',
      _ when _waitingForRoute => '等待前一条消息处理完，可关闭此页',
      _ when processing => '请稍候',
      _ when requireLocal => '本次仅在本机处理，请先选择本机识别模型。',
      VoiceInputPhase.failed => _voice.state.message ?? '没有听清，请再试一次',
      _ when route.missingAsr => route.missingMessage,
      _ when availability == AgentAvailability.noKey =>
        ChatCopy.voiceBlockedNoKey,
      _ when availability == AgentAvailability.offline =>
        ChatCopy.voiceBlockedOffline,
      _ => '准备开始',
    };
    final transcript = _transcript?.trim() ?? '';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && (!processing || _waitingForRoute)) unawaited(_cancel());
      },
      child: Scaffold(
        backgroundColor: tokens.color('bg-chat'),
        appBar: AppBar(
          backgroundColor: tokens.color('bg-chat'),
          foregroundColor: tokens.color('text'),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: '取消录音',
            onPressed: processing && !_waitingForRoute
                ? null
                : () => unawaited(_cancel()),
            icon: const Icon(Icons.close),
          ),
          title: const Text('语音对话'),
          actions: [
            TextButton.icon(
              onPressed: processing || localOnly
                  ? null
                  : () =>
                        ref.read(privateModeProvider.notifier).setEnabled(true),
              icon: Icon(localOnly ? Icons.lock : Icons.lock_outline),
              label: Text(localOnly ? '已限本机' : '仅本机'),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sp5,
              AppSpacing.sp7,
              AppSpacing.sp5,
              AppSpacing.sp5,
            ),
            child: Column(
              children: <Widget>[
                const Spacer(),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tokens.color(
                      recording
                          ? 'green'
                          : failed
                          ? 'danger'
                          : 'block2',
                    ),
                  ),
                  child: Icon(
                    recording ? Icons.mic : Icons.mic_none,
                    size: 48,
                    color: tokens.color(recording ? 'bg-chat' : 'sub'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sp5),
                Text(
                  status,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: AppFontScale.h3.size,
                    fontWeight: AppFontScale.h3.weight,
                    color: tokens.color('text'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sp3),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 96,
                    maxHeight: 220,
                  ),
                  child: SingleChildScrollView(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sp3,
                      vertical: AppSpacing.sp3,
                    ),
                    child: Text(
                      transcript.isEmpty
                          ? (recording ? '说完后点击下方发送' : ' ')
                          : transcript,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppFontScale.body.size,
                        height: AppFontScale.body.lineHeight,
                        color: tokens.color(
                          transcript.isEmpty ? 'sub' : 'text',
                        ),
                      ),
                    ),
                  ),
                ),
                if ((route.missingAsr || requireLocal) && !processing)
                  TextButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AiCapabilitiesPage(
                            initial: AiCapability.asr,
                          ),
                        ),
                      );
                      if (mounted) _startRecording(userInitiated: true);
                    },
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('选择模型'),
                  ),
                if (failed && !processing && _voice.state.permissionDenied)
                  TextButton.icon(
                    onPressed: _openMicrophoneSettings,
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('去系统设置开启麦克风'),
                  ),
                if (failed && !processing)
                  TextButton.icon(
                    onPressed: () => _startRecording(userInitiated: true),
                    icon: const Icon(Icons.refresh),
                    label: const Text('重新录音'),
                  ),
                const Spacer(),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: processing
                            ? null
                            : () => unawaited(_cancel()),
                        child: const Text('取消'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sp3),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: recording && !_submitting
                            ? () => unawaited(_submit())
                            : null,
                        icon: const Icon(Icons.send_outlined),
                        label: Text(_submitting ? '请稍候' : '发送'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
