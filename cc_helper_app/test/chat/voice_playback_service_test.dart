import 'dart:async';
import 'dart:typed_data';

import 'package:cc_helper_app/chat/voice_playback_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

class _FakeAudioPlayer extends AudioPlayer {
  bool isPlaying = false;
  int stopCalls = 0;
  int pauseCalls = 0;
  bool failPlayback = false;
  Completer<void>? stopGate;
  final states = StreamController<PlayerState>.broadcast();
  AudioSource? source;

  @override
  Stream<PlayerState> get playerStateStream => states.stream;

  @override
  bool get playing => isPlaying;

  @override
  Future<void> stop() async {
    stopCalls++;
    await stopGate?.future;
    isPlaying = false;
    source = null;
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    isPlaying = false;
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {}

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    this.source = source;
    return null;
  }

  @override
  Future<void> play() async {
    if (failPlayback) throw StateError('fake player failure');
    isPlaying = true;
  }

  @override
  Future<void> dispose() async {
    await states.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'AAC source responds with correct full and ranged byte windows',
    () async {
      final bytes = Uint8List.fromList(<int>[0, 1, 2, 3, 4, 5]);
      final source = MemoryVoiceAudioSource(bytes);

      final full = await source.request();
      expect(full.contentType, 'audio/aac');
      expect(full.sourceLength, 6);
      expect(full.contentLength, 6);
      expect(full.offset, 0);
      expect(await full.stream.expand((chunk) => chunk).toList(), bytes);

      final range = await source.request(2, 5);
      expect(range.sourceLength, 6);
      expect(range.contentLength, 3);
      expect(range.offset, 2);
      expect(await range.stream.expand((chunk) => chunk).toList(), <int>[
        2,
        3,
        4,
      ]);
    },
  );

  test('WAV 回放请求任意区间都返回正确的媒体类型', () async {
    final bytes = Uint8List(48)..setAll(8, 'WAVE'.codeUnits);
    final source = MemoryVoiceAudioSource(bytes);
    final range = await source.request(44, 48);
    expect(range.contentType, 'audio/wav');
    expect(range.contentLength, 4);
  });

  test('cache is bounded, evicts oldest, and zeros copies on clear', () async {
    final player = _FakeAudioPlayer();
    final service = VoicePlaybackService(player: player);
    final input = Uint8List.fromList(<int>[1, 2, 3]);
    service.retain('one', input);
    service.retain('two', Uint8List.fromList(<int>[4, 5]));
    expect(service.retainedEntries, 2);
    expect(service.retainedBytes, 5);
    expect(input, <int>[1, 2, 3], reason: 'cache must own a separate copy');

    await service.clear();
    expect(service.retainedEntries, 0);
    expect(service.retainedBytes, 0);
    expect(service.hasAudio('one'), isFalse);
    expect(player.stopCalls, 1);
    await service.dispose();
  });

  test('cache refuses entries above the total memory budget and wipes rejected copy', () async {
    final service = VoicePlaybackService(player: _FakeAudioPlayer());
    final oversized = Uint8List(kVoicePlaybackMaxBytes + 1)
      ..fillRange(0, kVoicePlaybackMaxBytes + 1, 9);
    service.retain('large', oversized);
    expect(service.retainedEntries, 0);
    expect(service.retainedBytes, 0);
    expect(oversized, everyElement(0));
    await service.dispose();
  });

  test('toggle loads in-memory source, pauses current entry, and replay is session-only', () async {
    final player = _FakeAudioPlayer();
    final service = VoicePlaybackService(player: player);
    service.retain(
      'voice-1',
      Uint8List.fromList(<int>[0xff, 0xf1, 0x50, 0x80]),
    );
    await service.toggle('voice-1');
    expect(player.source, isA<MemoryVoiceAudioSource>());
    expect(player.isPlaying, isTrue);
    expect(service.playingEntryId.value, 'voice-1');

    await service.toggle('voice-1');
    expect(player.pauseCalls, 1);
    expect(player.isPlaying, isFalse);

    await service.clear();
    expect(service.hasAudio('voice-1'), isFalse);
    expect(service.playingEntryId.value, isNull);
    await service.dispose();
  });

  test(
    'same ID replacement is owned, counted once, and old bytes are wiped',
    () async {
      final player = _FakeAudioPlayer();
      final service = VoicePlaybackService(player: player);
      final firstInput = Uint8List.fromList(<int>[1, 2, 3]);
      service.retain('same', firstInput);
      await service.toggle('same');
      final oldSource = player.source! as MemoryVoiceAudioSource;
      final replacement = Uint8List.fromList(<int>[4, 5]);
      service.retain('same', replacement);
      await Future<void>.delayed(Duration.zero);
      expect(service.retainedEntries, 1);
      expect(service.retainedBytes, 2);
      expect(service.hasAudio('same'), isTrue);
      expect(oldSource.bytes, everyElement(0));
      expect(replacement, <int>[4, 5]);
      expect(firstInput, <int>[1, 2, 3]);
      await service.dispose();
    },
  );

  test('eviction waits for active source stop before zeroing bytes', () async {
    final player = _FakeAudioPlayer();
    final service = VoicePlaybackService(player: player);
    service.retain('active', Uint8List.fromList(<int>[1, 2, 3]));
    await service.toggle('active');
    final source = player.source! as MemoryVoiceAudioSource;
    player.stopGate = Completer<void>();
    for (var i = 0; i < kVoicePlaybackMaxEntries - 1; i++) {
      service.retain('entry-$i', Uint8List.fromList(<int>[i + 1]));
    }
    final last = Uint8List.fromList(<int>[9]);
    service.retain('last', last);
    expect(service.hasAudio('active'), isFalse);
    expect(source.bytes, <int>[
      1,
      2,
      3,
    ], reason: 'source remains readable until stop resolves');
    player.stopGate!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(source.bytes, everyElement(0));
    expect(service.retainedEntries, kVoicePlaybackMaxEntries);
    await service.dispose();
  });

  test('playback errors leave cache available and clear stops before wiping source', () async {
    final player = _FakeAudioPlayer();
    final service = VoicePlaybackService(player: player);
    service.retain('voice', Uint8List.fromList(<int>[1, 2, 3]));
    player.failPlayback = true;
    await service.toggle('voice');
    await Future<void>.delayed(Duration.zero);
    expect(service.hasAudio('voice'), isTrue);
    expect(service.playingEntryId.value, isNull);
    final source = player.source! as MemoryVoiceAudioSource;
    player.stopGate = Completer<void>();
    final clearing = service.clear();
    expect(source.bytes, <int>[1, 2, 3]);
    player.stopGate!.complete();
    await clearing;
    expect(source.bytes, everyElement(0));
    expect(player.stopCalls, greaterThanOrEqualTo(2));
    await service.dispose();
  });
}
