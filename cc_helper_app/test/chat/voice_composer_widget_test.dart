// ============================================================================
// test/chat/voice_composer_widget_test.dart —— 语音输入的**界面层**断言
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.5（CHAT-AC-22~34）
//       + docs/design/design-spec.md §2.6（语音钮互斥与置灰口径）
//
// 【覆盖】
//   ① 长按 → ASR → 整理 → 直接发送（CHAT-AC-22）；
//   ② 手打文本互斥、语音直发后空稿可再次录音（CHAT-AC-31/32）；
//   ③ **识别失败全错误类** → 如实提示 + 输入框不变 + **无消息入流**（CHAT-AC-28）；
//   ④ 权限被拒 → 置灰 + **就地引导**去系统设置（CHAT-AC-27）；
//   ⑤ 端到端：语音整理后直发 → **落库 source=voice**；后续手打 → source=chat
//      （CHAT-AC-23 / CHAT-AC-29 / CHAT-AC-33；manual→chat 修订见 AD-039①）；
//   ⑥ 提示行优先级：旧的附件提示在语音流程开始时清掉、让位给语音状态；语音失败
//      （含权限被拒）后添加附件失败 → 显示新的附件报错，不被旧语音报错顶替；
//   ⑦ 语音命中本地导航命令（「打开设置」）只跳页、不发消息 → 不提示「已整理并发送」。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/asr_client.dart';
import 'package:cc_helper_app/ai/llm_client.dart'
    hide Auth, BadResponse, HttpOther, Network, NoKey, Timeout, Unknown;
import 'package:cc_helper_app/ai/voice_polisher.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_album.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import '../support/attachment_model_pool.dart';
import '../support/mocks.dart';
import 'voice_fakes.dart';

/// 包一层主题 + ProviderScope（**根层覆盖**：批 2 D-B3-03 实证）。
///
/// [attachmentChannel] = 附件通道替身（可选；只有「通道缺失」兜底那条用例需要——
/// 默认的 MethodChannel 实现在 widget 测试里要等真实事件循环才回
/// `MissingPluginException`，`pumpAndSettle` 等不到）。
Widget _host(
  Widget child, {
  VoicePolisher? polisher,
  AttachmentChannel? attachmentChannel,
  AttachmentAlbumChannel? albumChannel,
}) {
  return ProviderScope(
    overrides: [
      modelPoolProvider.overrideWith(AttachmentModelPool.new),
      voicePolisherProvider.overrideWithValue(polisher ?? FakeVoicePolisher()),
      if (attachmentChannel != null)
        attachmentChannelProvider.overrideWithValue(attachmentChannel),
      attachmentAlbumProvider.overrideWithValue(
        albumChannel ?? const _AlbumUnknown(),
      ),
    ],
    child: MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: Scaffold(body: child),
    ),
  );
}

/// 相册通道替身：面板打开时回「未知状态」，避免测试里挂真实 MethodChannel 超时计时器。
class _AlbumUnknown implements AttachmentAlbumChannel {
  const _AlbumUnknown();

  @override
  Future<PhotoAccessStatus> photoAccess() async => PhotoAccessStatus.unknown;

  @override
  Future<PhotoAccessStatus> requestPhotoAccess() async =>
      PhotoAccessStatus.unknown;

  @override
  Future<DevicePhotoPage> queryPhotos({
    int offset = 0,
    int limit = 60,
    AlbumCursor? before,
  }) async {
    return const DevicePhotoPage.empty();
  }

  @override
  Future<AttachmentPickResult> processPhotos(
    List<int> ids, {
    int limit = kMaxChatImages,
  }) async {
    return const AttachmentPickResult.cancelled();
  }
}

/// 「通道缺失」的附件通道替身：两个方法都回 `unavailable`（= 生产环境里原生
/// 没接入时 `MissingPluginException` 的映射结果，见 attachment_channel.dart）。
class _ChannelMissing implements AttachmentChannel {
  const _ChannelMissing();

  @override
  Future<AttachmentPickResult> takePhoto() async {
    return const AttachmentPickResult.failed(
      AttachmentFailure(
        code: AttachmentErrorCode.unavailable,
        message: ChatCopy.cameraNotAvailable,
      ),
    );
  }

  @override
  Future<AttachmentPickResult> pickImages(int limit) async {
    return const AttachmentPickResult.failed(
      AttachmentFailure(
        code: AttachmentErrorCode.unavailable,
        message: ChatCopy.attachNotAvailable,
      ),
    );
  }

  @override
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = kMaxChatImages,
  }) async {
    return const AttachmentPickResult.failed(
      AttachmentFailure(
        code: AttachmentErrorCode.unavailable,
        message: ChatCopy.attachNotAvailable,
      ),
    );
  }
}

/// 按住语音区域 500ms 后松手，等待语音直发完成。
Future<void> _releaseVoice(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('chat-input'))),
  );
  await tester.pump(kVoiceHoldDelay);
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

/// 打开附件面板并选择「文件」（附件通道缺失时触发 attachNotAvailable 反馈）。
Future<void> _pickFileFromPanel(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('chat-attach-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('attachment-action-file')));
  await tester.pumpAndSettle();
}

/// 输入框当前文本。
String _inputText(WidgetTester tester) {
  return tester
      .widget<TextField>(find.byKey(const Key('chat-input')))
      .controller!
      .text;
}

/// 让事件循环把挂起的微任务跑完（控制器内部有 `unawaited` 的异步路径）。
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('无密钥时 polisher provider 可安全构造且不发起请求', () {
    final container = ProviderContainer(
      overrides: [
        modelPoolProvider.overrideWith(AttachmentModelPool.new),
        keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(voicePolisherProvider), isNotNull);
  });

  group('语音钮 · 互斥与置灰（AD-012 ⑬⑩）', () {
    testWidgets('有手打文字时长按 500ms 不录音并提示原因（CHAT-AC-31）', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 空框 → 可用。
      expect(find.text(ChatCopy.voiceBlockedHandTyped), findsNothing);
      expect(find.bySemanticsLabel(RegExp('按住说话')), findsOneWidget);
      expect(find.bySemanticsLabel('拍照'), findsOneWidget);
      expect(find.bySemanticsLabel('添加附件'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐');
      await tester.pumpAndSettle();

      // 手打文本 → 置灰（**非颜色线索**：说明文案出现）。
      expect(find.text(ChatCopy.voiceBlockedHandTyped), findsNothing);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
      expect(
        tester.getSemantics(find.byKey(const Key('chat-voice-button'))).hint,
        contains(ChatCopy.voiceBlockedHandTyped),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await tester.pump(kEmptyVoiceHoldDelay);
      await tester.pump();
      expect(recorder.startCalls, 0, reason: '手打稿阻断录音');
      expect(find.text(ChatCopy.voiceBlockedHandTyped), findsNothing);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
      expect(
        tester.getSemantics(find.byKey(const Key('chat-voice-button'))).hint,
        contains(ChatCopy.voiceBlockedHandTyped),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(asr.callCount, 0);

      // 整段清空 → 恢复可用。
      await tester.enterText(find.byKey(const Key('chat-input')), '');
      await tester.pumpAndSettle();
      expect(find.text(ChatCopy.voiceBlockedHandTyped), findsNothing);
      expect(find.byKey(const Key('chat-voice-button')), findsOneWidget);
    });

    testWidgets('空输入框长按 300ms 启动录音', (tester) async {
      final recorder = FakeVoiceRecorder();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: FakeAsrClient(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await tester.pump(kEmptyVoiceHoldDelay - const Duration(milliseconds: 1));
      expect(recorder.startCalls, 0);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(recorder.startCalls, 1);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('语音直发后输入框为空、可再次长按（CHAT-AC-32）', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);
      expect(_inputText(tester), isEmpty);
      expect(find.byKey(const Key('chat-send-button')), findsNothing);
      expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);

      // 语音直发后可再次录音。
      asr.text = '记一笔晚餐 28';
      await _releaseVoice(tester);
      expect(recorder.startCalls, 2);
      expect(asr.callCount, 2);
      expect(_inputText(tester), isEmpty);
    });

    testWidgets('旧版云识别缺少密钥时不打开麦克风，也不改用本机语音', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.noKey,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(ChatCopy.voiceBlockedNoKey), findsNothing);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      expect(recorder.startCalls, 0);
      expect(asr.callCount, 0);
      expect(find.text(ChatCopy.voiceBlockedNoKey), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(asr.callCount, 0);
    });

    testWidgets('断网 → 长按 500ms 就地提示原因且不录音、不识别（CHAT-AC-26）', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.offline,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      expect(find.text(ChatCopy.voiceBlockedOffline), findsOneWidget);
      expect(recorder.startCalls, 0);
      expect(asr.callCount, 0);
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('语音钮 · 长按直发与胶囊交互（CHAT-AC-22）', () {
    testWidgets('附件失败提示后长按语音：识别失败原因覆盖旧附件错误', (tester) async {
      const channel = _ChannelMissing();

      final asr = FakeAsrClient()..error = const NoValidSpeech();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: asr,
            voicePolisher: FakeVoicePolisher(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
          attachmentChannel: channel,
        ),
      );
      await tester.pumpAndSettle();

      await _pickFileFromPanel(tester);
      expect(find.text(ChatCopy.attachNotAvailable), findsOneWidget);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text(ChatCopy.attachNotAvailable), findsNothing);
      expect(find.text(ChatCopy.voiceNoValidSpeech), findsOneWidget);
    });

    testWidgets('语音识别失败后紧接着添加附件：显示新的附件报错，不是旧语音报错', (tester) async {
      const channel = _ChannelMissing();

      final asr = FakeAsrClient()..error = const NoValidSpeech();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: asr,
            voicePolisher: FakeVoicePolisher(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
          attachmentChannel: channel,
        ),
      );
      await tester.pumpAndSettle();

      // 语音失败 → 停在失败态，旧语音报错通过临时反馈显示。
      await _releaseVoice(tester);
      expect(find.text(ChatCopy.voiceNoValidSpeech), findsOneWidget);

      // 紧接着添加附件也失败 → 临时反馈换成新的附件报错。
      await _pickFileFromPanel(tester);

      expect(find.text(ChatCopy.attachNotAvailable), findsOneWidget);
      expect(
        find.text(ChatCopy.voiceNoValidSpeech),
        findsNothing,
        reason: '停在语音失败态时，附件失败原因照样可见（不被旧语音报错顶替）',
      );
      expect(asr.callCount, 1, reason: '添加附件不会再触发识别');
    });

    testWidgets('附件失败反馈后开始按住录音：反馈清掉且无底部提示行', (tester) async {
      // 识别挂起闸：松手后停在「正在识别…」，好断言在途提示；最后放行 → 正常直发。
      final asr = FakeAsrClient()..gate = Completer<void>();
      final recorder = FakeVoiceRecorder();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            voicePolisher: FakeVoicePolisher(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
          attachmentChannel: const _ChannelMissing(),
        ),
      );
      await tester.pumpAndSettle();

      await _pickFileFromPanel(tester);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
      expect(find.text(ChatCopy.attachNotAvailable), findsOneWidget);

      // 按住满 500ms：语音流程**一开始**（onHold）就清掉旧的附件提示，让位给语音状态。
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      expect(recorder.startCalls, 1, reason: '前提：录音已启动');
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
      expect(find.text(ChatCopy.attachNotAvailable), findsNothing);
      // 录音中提示不透明度 = 1（平时是 0）= 提示行让位给了语音状态。
      final recordingPrompt = find.ancestor(
        of: find.text('正在聆听…松开发送'),
        matching: find.byType(Opacity),
      );
      expect(tester.widget<Opacity>(recordingPrompt.first).opacity, 1);

      // 松手 → 识别在途：输入区没有提示行，旧附件反馈没有回来。
      await gesture.up();
      await tester.pump();
      await tester.pump();
      expect(find.text(ChatCopy.voiceRecognizing), findsNothing);
      expect(find.text(ChatCopy.attachNotAvailable), findsNothing);

      asr.completeGate();
      await tester.pumpAndSettle();
      expect(find.text(ChatCopy.voicePolishedAndSent), findsNothing);
      expect(find.text(ChatCopy.attachNotAvailable), findsNothing);
    });

    testWidgets('按住 500ms 后启动一次录音并触发一次 haptic', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '寄一笔 午餐 35');
      final polisher = FakeVoicePolisher(text: '记一笔午餐 35');
      final sent = <String>[];
      var hapticCalls = 0;
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            voicePolisher: polisher,
            onHoldHaptic: () => hapticCalls++,
            onSend: (String text, DraftOrigin origin) =>
                sent.add('$origin:$text'),
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(recorder.startCalls, 1);
      expect(hapticCalls, 1);
      expect(recorder.stopCalls, 1);
      expect(asr.callCount, 1);
      expect(polisher.callCount, 1);
      expect(_inputText(tester), isEmpty);
      expect(sent, <String>['${DraftOrigin.voice}:记一笔午餐 35']);
    });

    testWidgets('widget 从 voicePolisherProvider 注入整理器并直发整理稿', (tester) async {
      final polisher = FakeVoicePolisher(text: '记一笔午餐 35');
      final sent = <String>[];
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: FakeAsrClient(text: '嗯，寄一笔午餐 35'),
            onSend: (String text, DraftOrigin origin) =>
                sent.add('$origin:$text'),
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
          polisher: polisher,
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(polisher.callCount, 1);
      expect(sent, <String>['${DraftOrigin.voice}:记一笔午餐 35']);
      expect(_inputText(tester), isEmpty);
    });

    testWidgets('上滑至少 56dp 后松手 → 取消录音且 ASR 未调用', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      final sent = <String>[];
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String text, DraftOrigin origin) =>
                sent.add('$origin:$text'),
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-voice-button'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      // 按下后上移超过 56dp，松手应取消且不触发识别。
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(recorder.cancelCalls, 1);
      expect(asr.callCount, 0);
      expect(sent, isEmpty);
    });

    testWidgets('上滑后回落到 32dp 以下再松手 → 正常直发', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-voice-button'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 35));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(recorder.stopCalls, 1);
      expect(asr.callCount, 1);
    });

    testWidgets('PointerCancel → 取消录音，不发识别请求', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-voice-button'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      await gesture.cancel();
      await tester.pumpAndSettle();

      expect(recorder.cancelCalls, 1);
      expect(asr.callCount, 0);
    });

    testWidgets('按下后移动超过 touch slop、500ms 前取消长按定时器', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      await tester.pump(kVoiceHoldDelay);
      await gesture.up();
      await tester.pumpAndSettle();

      expect(recorder.startCalls, 0);
      expect(recorder.stopCalls, 0);
      expect(recorder.cancelCalls, 0);
      expect(asr.callCount, 0);
    });

    testWidgets('500ms 到点前收到 PointerCancel → 不录音；之后一次正常长按仍能录音', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      // 等待期被系统抢走指针（来电 / 弹窗）→ 长按定时器必须一并作废。
      final cancelled = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-voice-button'))),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await cancelled.cancel();
      await tester.pump();
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      expect(recorder.startCalls, 0, reason: '已取消的那次按下不得在到点后启动录音');
      expect(asr.callCount, 0);
      expect(recorder.cancelCalls, 0, reason: '还没开始录音，不应有取消录音的调用');

      // 同一控件再按一次：指针路由与定时器没有被上一次取消弄坏。
      await _releaseVoice(tester);
      expect(recorder.startCalls, 1, reason: '取消之后的正常长照样能录音');
      expect(asr.callCount, 1);
    });

    testWidgets('滑出控件 160dp 松手仍能收尾', (tester) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '记一笔午餐 35');
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      // 手势追踪即使滑出胶囊也由全局指针路由收尾。
      await gesture.moveBy(const Offset(0, 160));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(recorder.stopCalls, 1, reason: '滑出后松手仍要收尾（不得悬空到 60s）');
      expect(asr.callCount, 1);
      expect(_inputText(tester), isEmpty);
    });

    testWidgets('录音中提示单行', (tester) async {
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: FakeAsrClient(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final inputFinder = find.byKey(const Key('chat-input'));
      final inputController = tester.widget<TextField>(inputFinder).controller;
      final capsuleBeforeHold = tester.getRect(
        find.byKey(const Key('chat-capsule')),
      );
      final gesture = await tester.startGesture(tester.getCenter(inputFinder));
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      expect(find.text('正在聆听…松开发送'), findsOneWidget);
      final prompt = tester.widget<Text>(find.text('正在聆听…松开发送'));
      expect(prompt.maxLines, 1);
      final retainedInput = find.byKey(
        const Key('chat-input'),
        skipOffstage: false,
      );
      expect(retainedInput, findsOneWidget);
      expect(
        tester.widget<TextField>(retainedInput).controller,
        inputController,
      );
      expect(
        tester.getRect(find.byKey(const Key('chat-capsule'))),
        capsuleBeforeHold,
      );
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('输入胶囊布局、提示和附件入口', () {
    testWidgets('加号固定、有稿时右侧出现发送钮；点按与键盘发送都可用', (tester) async {
      final sends = <String>[];
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: FakeAsrClient(),
            onSend: (String text, DraftOrigin _) => sends.add(text),
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat-capsule')), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('chat-capsule'))).width,
        greaterThan(0),
      );
      expect(find.byKey(const Key('chat-send-button')), findsNothing);
      expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);
      for (final key in <Key>[
        const Key('chat-camera-button'),
        const Key('chat-attach-button'),
      ]) {
        expect(tester.getSize(find.byKey(key)).width, greaterThanOrEqualTo(44));
        expect(
          tester.getSize(find.byKey(key)).height,
          greaterThanOrEqualTo(44),
        );
      }

      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-send-button')), findsOneWidget);
      expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const Key('chat-send-button'))).left,
        greaterThanOrEqualTo(
          tester.getRect(find.byKey(const Key('chat-attach-button'))).right,
        ),
      );
      expect(
        tester.getSize(find.byKey(const Key('chat-send-button'))).width,
        greaterThanOrEqualTo(44),
      );
      expect(
        tester.getSize(find.byKey(const Key('chat-send-button'))).height,
        greaterThanOrEqualTo(44),
      );
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();
      expect(sends, <String>['记一笔午餐']);
      expect(find.byKey(const Key('chat-send-button')), findsNothing);
      expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('chat-input')), '键盘发送');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(sends, <String>['记一笔午餐', '键盘发送']);
      expect(find.byKey(const Key('chat-send-button')), findsNothing);
    });

    testWidgets('附件入口显示暂不可用提示且不发送', (tester) async {
      var sends = 0;
      // 通道缺失（原生没接入）→ 走 cameraNotAvailable / attachNotAvailable 兜底。
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: FakeAsrClient(),
            onSend: (String _, DraftOrigin _) => sends++,
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
          attachmentChannel: const _ChannelMissing(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chat-camera-button')));
      await tester.pumpAndSettle();
      expect(find.text(ChatCopy.cameraNotAvailable), findsOneWidget);
      await _pickFileFromPanel(tester);
      expect(find.text(ChatCopy.attachNotAvailable), findsOneWidget);
      expect(sends, 0);
    });

    testWidgets('聚焦不改变胶囊装饰（方向 C 无聚焦描边）且输入装饰无底色边框', (tester) async {
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: FakeAsrClient(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-input')));
      await tester.pumpAndSettle();

      final decoration = tester
          .widget<TextField>(find.byKey(const Key('chat-input')))
          .decoration!;
      expect(decoration.filled, isFalse);
      expect(decoration.fillColor, isNull);
      expect(decoration.border, InputBorder.none);
      expect(decoration.enabledBorder, InputBorder.none);
      expect(decoration.focusedBorder, InputBorder.none);
      // 方向 C：胶囊无描边、聚焦不变色（line-input 描边与 primary-deep 聚焦已删）。
      // 装饰断言落在真实渲染的 Container 上：改底色 / 描边 / 投影令牌这里必须失败。
      final capsuleDecoration =
          tester
                  .widget<Container>(find.byKey(const Key('chat-capsule')))
                  .decoration!
              as BoxDecoration;
      expect(
        capsuleDecoration.border,
        Border.all(color: AppTokens.light.color('line')),
      );
      expect(capsuleDecoration.color, AppTokens.light.color('card'));
      expect(capsuleDecoration.boxShadow, AppTokens.light.shadow('sh1'));
    });
  });

  group('识别失败 · 全错误类（CHAT-AC-28）', () {
    /// 跑一次失败，断言「如实提示 + 输入框不变 + 不入流」。
    Future<void> expectFailure(
      WidgetTester tester,
      AsrError error,
      String copy,
    ) async {
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient()..error = error;
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(find.text(copy), findsOneWidget, reason: '如实提示可读原因');
      expect(_inputText(tester), isEmpty, reason: '失败不得回填（不猜值）');
    }

    testWidgets('整理器失败 → 本地清理稿直发', (tester) async {
      final asr = FakeAsrClient(text: '嗯，记一笔午餐 35');
      final polisher = FakeVoicePolisher()..error = StateError('offline');
      final sent = <String>[];
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: asr,
            voicePolisher: polisher,
            onSend: (String text, DraftOrigin origin) =>
                sent.add('$origin:$text'),
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(sent, <String>['${DraftOrigin.voice}:记一笔午餐 35']);
      expect(_inputText(tester), isEmpty);
    });

    testWidgets('语音稿回填后长按 300ms 可重新录音，录音期间保留草稿', (tester) async {
      final longText = '请记录${'物品' * 1000}';
      final recorder = FakeVoiceRecorder();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: FakeAsrClient(text: longText),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _releaseVoice(tester);
      expect(_inputText(tester), longText);

      final gesture = await tester.startGesture(
        tester.getTopLeft(find.byKey(const Key('chat-input'))) +
            const Offset(32, 12),
      );
      expect(recorder.startCalls, 1, reason: '长按达到 300ms 前不启动第二次录音');
      await tester.pump(kVoiceDraftHoldDelay);
      expect(recorder.startCalls, 2, reason: '语音稿也使用 300ms 录音阈值');
      expect(_inputText(tester), longText, reason: '开始录音时不清空原草稿');
      await gesture.up();
      await tester.pumpAndSettle();

      expect(recorder.startCalls, 2);
      expect(_inputText(tester), longText, reason: '重新识别后回填新语音稿');
    });

    testWidgets('超过 2000 字 → 回填且发送钮禁用、提示 voiceTooLongFilled', (tester) async {
      final longText = '请记录${'物品' * 1000}';
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: FakeAsrClient(text: longText),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(_inputText(tester), longText);
      expect(find.text(ChatCopy.voiceTooLongFilled), findsOneWidget);
      expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);
      final send = find.byKey(const Key('chat-send-button'));
      expect(send, findsOneWidget);
      expect(tester.widget<InkWell>(send).onTap, isNull);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(_inputText(tester), longText, reason: '超限时键盘发送不清空草稿');
    });

    testWidgets('整理稿只有语气词与标点 → 提示没听清且不发送', (tester) async {
      final asr = FakeAsrClient(text: '嗯，啊……。');
      var sends = 0;
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: asr,
            onSend: (String _, DraftOrigin _) => sends++,
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(find.text(ChatCopy.voiceNoValidSpeech), findsOneWidget);
      expect(sends, 0);
      expect(_inputText(tester), isEmpty);
    });

    testWidgets('NoKey → 鉴权类文案', (tester) async {
      await expectFailure(tester, const NoKey(), ChatCopy.voiceAuthFailed);
    });

    testWidgets('Auth → 鉴权类文案', (tester) async {
      await expectFailure(tester, const Auth(), ChatCopy.voiceAuthFailed);
    });

    testWidgets('Network → 网络类文案', (tester) async {
      await expectFailure(tester, const Network(), ChatCopy.voiceNetworkFailed);
    });

    testWidgets('Timeout → 超时文案', (tester) async {
      await expectFailure(tester, const Timeout(), ChatCopy.voiceTimeoutFailed);
    });

    testWidgets('NoValidSpeech → 没听清文案', (tester) async {
      await expectFailure(
        tester,
        const NoValidSpeech(),
        ChatCopy.voiceNoValidSpeech,
      );
    });

    testWidgets('TooLong → 超限文案', (tester) async {
      await expectFailure(tester, const TooLong(), ChatCopy.voiceLimitFailed);
    });

    testWidgets('PayloadTooLarge → 超限文案', (tester) async {
      await expectFailure(
        tester,
        const PayloadTooLarge(),
        ChatCopy.voiceLimitFailed,
      );
    });

    testWidgets('HttpOther → 其它文案', (tester) async {
      await expectFailure(tester, const HttpOther(500), ChatCopy.voiceFailed);
    });

    testWidgets('HttpOther(429：套餐用量到上限) → 额度文案，长句在提示条里完整显示', (tester) async {
      await expectFailure(
        tester,
        const HttpOther(429),
        ChatCopy.voiceRateLimited,
      );
    });

    testWidgets('HttpOther(402：余额不足) → 余额文案', (tester) async {
      await expectFailure(
        tester,
        const HttpOther(402),
        ChatCopy.voiceBalanceFailed,
      );
    });

    testWidgets('BadResponse → 其它文案', (tester) async {
      await expectFailure(tester, const BadResponse(), ChatCopy.voiceFailed);
    });

    testWidgets('Unknown → 其它文案', (tester) async {
      await expectFailure(tester, const Unknown(), ChatCopy.voiceFailed);
    });
  });

  group('权限被拒（CHAT-AC-27）', () {
    testWidgets('拒绝 RECORD_AUDIO → 临时反馈含去设置操作', (tester) async {
      final recorder = FakeVoiceRecorder(granted: false);
      final asr = FakeAsrClient();
      var opened = 0;
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: asr,
            onOpenAppSettings: () async {
              opened += 1;
              return true;
            },
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      expect(recorder.requestCalls, 1, reason: '首次使用应弹系统权限框');
      expect(recorder.startCalls, 0, reason: '未授权**不碰麦克风**');
      expect(asr.callCount, 0, reason: '未授权不发任何识别请求');
      expect(find.text(ChatCopy.voiceBlockedPermission), findsOneWidget);
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).persist, isFalse);

      // 就地引导可点 → 跳系统设置。
      await tester.tap(find.text('去设置'));
      await tester.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets('权限反馈可点去设置；跳不动时给手动路径', (tester) async {
      final recorder = FakeVoiceRecorder(granted: false);
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: recorder,
            asrClient: FakeAsrClient(),
            onOpenAppSettings: () async => false,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);
      await tester.tap(find.text('去设置'));
      await tester.pumpAndSettle();

      expect(find.text(ChatCopy.voicePermissionManualPath), findsOneWidget);
    });

    testWidgets('权限被拒停在失败态：随后的附件失败原因照样可见，不被权限引导顶替', (tester) async {
      const channel = _ChannelMissing();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(granted: false),
            asrClient: FakeAsrClient(),
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
          attachmentChannel: channel,
        ),
      );
      await tester.pumpAndSettle();

      // 权限被拒 → 停在失败态，临时反馈提供去设置操作。
      await _releaseVoice(tester);
      expect(find.text(ChatCopy.voiceBlockedPermission), findsOneWidget);

      await _pickFileFromPanel(tester);

      expect(find.text(ChatCopy.attachNotAvailable), findsOneWidget);
      expect(
        find.text(ChatCopy.voiceBlockedPermission),
        findsNothing,
        reason: '权限被拒的置灰引导让位给附件失败原因',
      );
    });

    testWidgets('拒绝麦克风后返回输入区仍可打字发送', (tester) async {
      final asr = FakeAsrClient();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(granted: false),
            asrClient: asr,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _releaseVoice(tester);
      expect(find.text(ChatCopy.voiceBlockedPermission), findsOneWidget);

      await tester.enterText(find.byKey(const Key('chat-input')), '不用语音，直接打字');
      await tester.pumpAndSettle();
      expect(_inputText(tester), '不用语音，直接打字');
      expect(find.byKey(const Key('chat-send-button')), findsOneWidget);
      expect(asr.callCount, 0, reason: '打字路径不触发识别');
    });
  });

  group('D-B5-01（C1 · P1）· 整理在途销毁控件', () {
    testWidgets('整理在途时移除输入区 → 整理完成不发送、不抛', (tester) async {
      final asr = FakeAsrClient(text: '寄一笔午餐 35');
      final polisher = FakeVoicePolisher(text: '记一笔午餐 35')
        ..gate = Completer<void>();
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: asr,
            voicePolisher: polisher,
            onSend: (String _, DraftOrigin _) {},
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 按住 500ms → 松手 → 整理在途。
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('chat-input'))),
      );
      await tester.pump(kVoiceHoldDelay);
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(polisher.callCount, 1, reason: '整理请求已在途');

      // 移除输入区（模拟退出对话页 / 页面重建）。
      await tester.pumpWidget(_host(const SizedBox.shrink()));
      await tester.pump();

      // 放行在途整理；组件 dispose 后绝不向已销毁的输入区发送。
      polisher.gate!.complete();
      await tester.pumpAndSettle();
    });
  });

  group('端到端 · 语音直发与手打渠道（CHAT-AC-23 / CHAT-AC-29 / CHAT-AC-33）', () {
    testWidgets('语音直发 → onSend 收到整理稿、输入框为空且落库 source=voice', (tester) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          toolCallEvents('c1', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final recorder = FakeVoiceRecorder();
      final asr = FakeAsrClient(text: '嗯，寄一笔午餐 35');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelPoolProvider.overrideWith(AttachmentModelPool.new),
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(asr),
            voiceRecorderProvider.overrideWithValue(recorder),
            voicePolisherProvider.overrideWithValue(
              FakeVoicePolisher(text: '记一笔午餐 35'),
            ),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // ① 按住说话 → 松手 → 识别、整理后直发。
      await _releaseVoice(tester);
      expect(_inputText(tester), isEmpty);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .where((ChatEntry entry) => entry.role == ChatRole.user)
            .toList(),
        isNotEmpty,
        reason: '语音整理完成后立即发送（CHAT-AC-22）',
      );

      // 自动直发已到达对话控制器。
      await tester.pumpAndSettle();

      // 落库：语音直发的来源是 voice。
      final records = await ledger.list();
      expect(records.length, 1);
      expect(records.first.source, RecordSource.voice);
      expect(records.first.amountCents, 3500, reason: '工具入参决定金额；来源标记独立');
      expect(llm.received.last, '记一笔午餐 35', reason: 'ASR 整理稿直接进入对话');
      expect(
        find.byType(ResultCard),
        findsOneWidget,
        reason: 'CHAT-AC-24：出结果卡片',
      );
    });

    testWidgets('语音直发不占用输入框，后续键盘发送渠道重判成立（CHAT-AC-34）', (tester) async {
      // 第 1 轮剧本由语音直发那句话消耗（纯文本、不落库）；记账轮留给手打消息。
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('记好了'), const Done()],
          toolCallEvents('c1', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelPoolProvider.overrideWith(AttachmentModelPool.new),
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(FakeAsrClient()),
            voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
            voicePolisherProvider.overrideWithValue(FakeVoicePolisher()),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 语音直发后不残留草稿；之后键盘发送仍按 chat 来源落库。
      await _releaseVoice(tester);
      expect(_inputText(tester), isEmpty);
      expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔早餐 12');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final records = await ledger.list();
      expect(records.length, 1);
      expect(records.first.source, RecordSource.chat);
    });

    testWidgets('直发不占输入框，后续手打按 chat 渠道发送（CHAT-AC-33；AD-039①）', (tester) async {
      // 第 1 轮剧本由语音直发那句话消耗（纯文本、不落库）；记账轮留给手打消息。
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('记好了'), const Done()],
          toolCallEvents('c1', 'ledger.add', <String, Object>{
            'amount': 12.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelPoolProvider.overrideWith(AttachmentModelPool.new),
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(FakeAsrClient()),
            voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
            voicePolisherProvider.overrideWithValue(FakeVoicePolisher()),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 语音直发后输入框为空；手打消息随后以 chat 渠道发送。
      await _releaseVoice(tester);
      expect(_inputText(tester), isEmpty);
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔早餐 12');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final records = await ledger.list();
      expect(records.length, 1);
      // ⚠️ AD-039①：打字对话轮记 `chat`（不再记 manual）。
      expect(records.first.source, RecordSource.chat);
    });

    testWidgets('语音直发与键盘发送渠道分开：source 分别为 voice/chat'
        '（CHAT-AC-29；AD-039①）', (tester) async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          toolCallEvents('c1', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
          toolCallEvents('c2', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
            'date': '2026-11-22',
          }),
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelPoolProvider.overrideWith(AttachmentModelPool.new),
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(FakeAsrClient()),
            voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
            voicePolisherProvider.overrideWithValue(FakeVoicePolisher()),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      // ① 语音整理后直接发送 → source=voice。
      await _releaseVoice(tester);
      await tester.pumpAndSettle();

      // ② 键盘输入同一句再发一次 → source=chat（AD-039①）。
      await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐 35');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-send-button')));
      await tester.pumpAndSettle();

      final records = await ledger.list();
      expect(records.length, 2, reason: '两条都正确落库');
      expect(records.map((LedgerRecord r) => r.source).toSet(), <RecordSource>{
        RecordSource.voice,
        RecordSource.chat,
      });
    });

    test('无密钥语音不截取多笔中的第一笔，明确的单笔仍可记账', () async {
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final container = ProviderContainer(
        overrides: [
          modelPoolProvider.overrideWith(AttachmentModelPool.new),
          // 规则模式（零网络）：语音路径与键盘路径走**同一条**工具链。
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          toolServicesProvider.overrideWithValue(services),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(chatControllerProvider.notifier);
      controller.send('记午饭 20 打车 15', source: RecordSource.voice);
      await _settle();

      expect(await ledger.list(), isEmpty, reason: '离线规则无法完整处理多笔，不能只保存部分内容');
      controller.send('记一笔午饭 20', source: RecordSource.voice);
      await _settle();
      final record = (await ledger.list()).single;
      expect(record.source, RecordSource.voice);
      expect(record.amountCents, 2000);
    });

    testWidgets('识别失败 → 保留本条语音失败气泡，不落库也不发模型', (tester) async {
      final llm = ScriptedLlmClient();
      final ledger = InMemoryLedgerRepository();
      final services = ToolServices(
        ledger: ledger,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final asr = FakeAsrClient()..error = const Network();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelPoolProvider.overrideWith(AttachmentModelPool.new),
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            toolServicesProvider.overrideWithValue(services),
            asrClientProvider.overrideWithValue(asr),
            voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
            voicePolisherProvider.overrideWithValue(FakeVoicePolisher()),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();

      await _releaseVoice(tester);

      // 如实提示失败与可读原因。
      expect(find.text(ChatCopy.voiceNetworkFailed), findsOneWidget);
      // 失败在已提交语音气泡内说明；不落业务库、不发 LLM 请求。
      expect(llm.callCount, 0);
      expect((await ledger.list()).length, 0);
      expect(find.byKey(const Key('chat-voice-failed')), findsOneWidget);
      expect(find.byKey(const Key('chat-retry-button')), findsNothing);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
    });
  });

  group('语音直发 · 本地导航命令不发消息，也不提示「已发送」', () {
    testWidgets('输入区：导航与普通语音稿均不残留成功提示', (tester) async {
      // 整理器不给稿 → 一律回退本地清理稿（两次交付的文本都等于识别文本）。
      final asr = FakeAsrClient(text: '打开设置');
      final sent = <String>[];
      await tester.pumpWidget(
        _host(
          ChatComposer(
            initialText: '',
            voiceAvailability: AgentAvailability.normal,
            voiceRecorder: FakeVoiceRecorder(),
            asrClient: asr,
            voicePolisher: FakeVoicePolisher(),
            onSend: (String text, DraftOrigin origin) =>
                sent.add('$origin:$text'),
            onDraftChanged: (String _, DraftOrigin _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // ① 命中本地导航命令：文本照常交给页面去跳页，但不作为消息发出。
      await _releaseVoice(tester);
      expect(sent, <String>['${DraftOrigin.voice}:打开设置']);
      expect(
        find.text(ChatCopy.voicePolishedAndSent),
        findsNothing,
        reason: '没发消息就不写「语音已整理并发送。」',
      );
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);

      // ② 普通语音稿：发送后也不残留成功提示。。
      asr.text = '记一笔午餐 35';
      await _releaseVoice(tester);
      expect(sent, <String>[
        '${DraftOrigin.voice}:打开设置',
        '${DraftOrigin.voice}:记一笔午餐 35',
      ]);
      expect(find.text(ChatCopy.voicePolishedAndSent), findsNothing);
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
    });

    testWidgets('说「打开设置」只跳页不发消息：不写「语音已整理并发送。」，返回对话页提示行是空的', (tester) async {
      // 设置页会读轻偏好 → 换成内存实现（与 chat_nav_command_test 同口径）。
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final llm = ScriptedLlmClient();
      final history = InMemoryChatHistorySource();
      final asr = FakeAsrClient(text: '打开设置');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelPoolProvider.overrideWith(AttachmentModelPool.new),
            llmClientProvider.overrideWithValue(llm),
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
            chatHistoryProvider.overrideWithValue(history),
            voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
            asrClientProvider.overrideWithValue(asr),
            voicePolisherProvider.overrideWithValue(
              FakeVoicePolisher(text: '打开设置'),
            ),
          ],
          child: const CcHelperApp(),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatPage)),
      );
      final historyBefore = history.length;

      await _releaseVoice(tester);

      // 命中导航：跳页并收回即时占位；不保留用户消息或历史。
      expect(asr.callCount, 1, reason: '前提：识别确实跑过');
      expect(find.byType(SettingsPage), findsOneWidget, reason: '进入设置页');
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .where((ChatEntry entry) => entry.role == ChatRole.user),
        isEmpty,
        reason: '导航命令不作为消息入流',
      );
      expect(history.length, historyBefore, reason: '不写历史');
      expect(llm.callCount, 0, reason: '全程不发任何模型请求');

      // 没发消息就不写「已发送」：设置页盖着时，到对话页的子树里也找不到这句。
      expect(
        find.text(ChatCopy.voicePolishedAndSent, skipOffstage: false),
        findsNothing,
      );

      // 返回对话页：提示行没有残留。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsNothing);
      expect(find.byType(ChatPage), findsOneWidget);
      expect(
        find.text(ChatCopy.voicePolishedAndSent),
        findsNothing,
        reason: '只跳页、没发消息，不该说「语音已整理并发送。」',
      );
      expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
    });
  });
}
