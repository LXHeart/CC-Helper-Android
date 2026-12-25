// ============================================================================
// test/chat/voice_styles_test.dart —— 极简声纹（原型 voice-styles）
// ----------------------------------------------------------------------------
// 场景：短语音与长语音各一条；短按切换播放；按满半秒只弹「转文字」；
//       点击后展开转写；无内存音源时仍保留已有转写入口。
// ============================================================================

import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/voice_playback_service.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';

class _SilentPlayer extends AudioPlayer {
  bool isPlaying = false;

  @override
  Stream<PlayerState> get playerStateStream =>
      const Stream<PlayerState>.empty();

  @override
  bool get playing => isPlaying;

  @override
  Future<void> stop() async => isPlaying = false;

  @override
  Future<void> pause() async => isPlaying = false;

  @override
  Future<void> seek(Duration? position, {int? index}) async {}

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async => null;

  @override
  Future<void> play() async => isPlaying = true;

  @override
  Future<void> dispose() async {}
}

class _ControllablePlayer extends _SilentPlayer {
  final StreamController<PlayerState> _states =
      StreamController<PlayerState>.broadcast();
  int playCalls = 0;
  int pauseCalls = 0;

  @override
  Stream<PlayerState> get playerStateStream => _states.stream;

  @override
  Future<void> play() async {
    playCalls += 1;
    isPlaying = true;
  }

  @override
  Future<void> pause() async {
    pauseCalls += 1;
    isPlaying = false;
  }

  void complete() {
    isPlaying = false;
    _states.add(PlayerState(false, ProcessingState.completed));
  }

  @override
  Future<void> dispose() async {
    await _states.close();
  }
}

ChatEntry _voice(String id, int seconds, String text) => ChatEntry(
  id: id,
  role: ChatRole.user,
  text: text,
  status: ChatStatus.done,
  createdAt: DateTime(2026, 12, 21),
  voiceDuration: Duration(seconds: seconds),
  voiceStatus: VoiceMessageStatus.ready,
);

Widget _app(ChatEntry entry, {VoicePlaybackService? playback}) => MaterialApp(
  theme: buildTheme(AppTokens.light),
  home: Scaffold(
    body: MessageBubble(entry: entry, voicePlayback: playback),
  ),
);

void main() {
  testWidgets('短按播放，按满半秒只弹转文字且不触发播放', (tester) async {
    final playback = VoicePlaybackService(player: _SilentPlayer());
    final entry = _voice('short', 8, '明天下午三点，提醒我给花浇水。');
    playback.retain(entry.id, Uint8List.fromList(<int>[1, 2, 3]));
    await tester.pumpWidget(_app(entry, playback: playback));

    final button = find.byKey(const Key('chat-voice-play-short'));
    expect(tester.getSize(button), const Size(180, 52));
    await tester.tap(button);
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(playback.playingEntryId.value, 'short');

    await tester.tap(button);
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);

    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(milliseconds: 499));
    expect(find.text('转文字'), findsNothing);
    await gesture.up();
    await tester.pump();
    expect(
      playback.playingEntryId.value,
      'short',
      reason: '未满半秒按点按处理，进入播放而不是转文字',
    );

    await tester.longPress(button);
    await tester.pumpAndSettle();
    expect(find.text('转文字'), findsOneWidget);
    expect(playback.playingEntryId.value, 'short', reason: '长按只弹菜单，不应顺带切换播放态');
  });

  testWidgets('长语音长按转文字后展开全文', (tester) async {
    final entry = _voice('long', 32, '这周日我们去露营，提醒我周六下午整理帐篷、头灯和药箱，出发前再检查一下电池。');
    await tester.pumpWidget(_app(entry));
    expect(find.text('32″'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('chat-voice-play-long'))),
      const Size(224, 52),
    );
    expect(find.byKey(const Key('chat-voice-transcript-long')), findsNothing);

    await tester.longPress(
      find.byKey(const Key('chat-voice-playback-row-long')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('转文字'));
    await tester.pumpAndSettle();

    final transcript = find.byKey(const Key('chat-voice-transcript-long'));
    expect(transcript, findsOneWidget);
    expect(find.text('这周日我们去露营，提醒我周六下午整理帐篷、头灯和药箱，出发前再检查一下电池。'), findsOneWidget);
    expect(find.text('本机没有这条语音的录音'), findsOneWidget);
  });

  testWidgets('长语音可播放、暂停续播，播放结束回到初始按钮', (tester) async {
    final player = _ControllablePlayer();
    final playback = VoicePlaybackService(player: player);
    final entry = _voice(
      'long-play',
      32,
      '这周日我们去露营，提醒我周六下午整理帐篷、头灯和药箱，出发前再检查一下电池。',
    );
    playback.retain(entry.id, Uint8List.fromList(<int>[1, 2, 3]));
    await tester.pumpWidget(_app(entry, playback: playback));

    final button = find.byKey(const Key('chat-voice-play-long-play'));
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    await tester.tap(button);
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(player.playCalls, 1);

    await tester.tap(button);
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(player.pauseCalls, 1);

    await tester.tap(button);
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(player.playCalls, 2, reason: '同一音源应直接续播');

    player.complete();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(playback.playingEntryId.value, isNull);
  });

  testWidgets('无音源时保留已有转写，播放保持不可用', (tester) async {
    final entry = _voice('cached', 8, '明天上午十点提醒我取快递');
    await tester.pumpWidget(_app(entry));
    final button = tester.widget<GestureDetector>(
      find.byKey(const Key('chat-voice-play-cached')),
    );
    expect(button.onTap, isNull);
    expect(find.text('本机没有这条语音的录音'), findsOneWidget);

    await tester.longPress(
      find.byKey(const Key('chat-voice-playback-row-cached')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('转文字'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('chat-voice-transcript-cached')),
      findsOneWidget,
    );
    expect(find.text('明天上午十点提醒我取快递'), findsOneWidget);
  });
}
