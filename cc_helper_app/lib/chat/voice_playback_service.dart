import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

/// Maximum number of recent voice messages kept for same-process replay.
const int kVoicePlaybackMaxEntries = 10;

/// Maximum total encoded audio retained for replay (2 MiB).
const int kVoicePlaybackMaxBytes = 2 * 1024 * 1024;

/// A voice recording served from memory for playback.
// just_audio documents StreamAudioSource as experimental; this adapter is scoped
// to same-process Android playback and has regression coverage for byte ranges.
// ignore: experimental_member_use
class MemoryVoiceAudioSource extends StreamAudioSource {
  /// Creates a source over a playback-cache-owned audio buffer.
  // ignore: experimental_member_use
  MemoryVoiceAudioSource(this.bytes);

  /// Bytes retained by the in-memory playback cache.
  final Uint8List bytes;

  @override
  // ignore: experimental_member_use
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final from = (start ?? 0).clamp(0, bytes.length);
    final to = (end ?? bytes.length).clamp(from, bytes.length);
    final chunk = Uint8List.sublistView(bytes, from, to);
    // ignore: experimental_member_use
    return StreamAudioResponse(
      sourceLength: bytes.length,
      contentLength: chunk.length,
      offset: from,
      stream: Stream<List<int>>.value(chunk),
      contentType:
          bytes.length >= 12 && String.fromCharCodes(bytes, 8, 12) == 'WAVE'
          ? 'audio/wav'
          : 'audio/aac',
    );
  }
}

/// Owns bounded, process-local copies of sent audio and one playback engine.
/// Audio is never serialized, exported, logged, or written to disk.
class VoicePlaybackService {
  /// Creates an in-memory playback owner (inject [player] in tests).
  ///
  /// The platform player is created lazily on first playback so ordinary chat
  /// submission and widget tests do not initialize audio platform channels.
  VoicePlaybackService({this._player});

  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _playerSubscription;

  AudioPlayer get _engine {
    final player = _player ??= AudioPlayer();
    _playerSubscription ??= player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        playingEntryId.value = null;
      }
    });
    return player;
  }

  final LinkedHashMap<String, Uint8List> _audio =
      LinkedHashMap<String, Uint8List>();

  /// Entry ID currently playing, or null when playback is idle/paused.
  final ValueNotifier<String?> playingEntryId = ValueNotifier<String?>(null);

  /// Revision for widgets that also depend on cache availability.
  final ValueNotifier<int> cacheRevision = ValueNotifier<int>(0);

  Future<void> _playerTail = Future<void>.value();
  Future<void>? _disposeFuture;
  String? _loadedEntryId;
  int _retainedBytes = 0;
  bool _disposed = false;
  bool _notifiersDisposed = false;

  /// Whether this message has an in-memory replay copy.
  bool hasAudio(String entryId) => _audio.containsKey(entryId);

  /// 只在当前气泡可见且播放中读取播放器的真实进度。
  Stream<Duration>? positionsFor(String id) => playingEntryId.value == id
      ? Stream<Duration>.periodic(
          const Duration(milliseconds: 100),
          (_) => _player?.position ?? Duration.zero,
        ).distinct()
      : null;

  /// Number of retained audio messages.
  int get retainedEntries => _audio.length;

  /// Total encoded bytes retained in memory.
  int get retainedBytes => _retainedBytes;

  /// Stores a fresh owned copy, dropping the oldest entries to stay within caps.
  void retain(String entryId, Uint8List audio) {
    if (_disposed || audio.isEmpty || audio.length > kVoicePlaybackMaxBytes) {
      audio.fillRange(0, audio.length, 0);
      return;
    }
    final copy = Uint8List.fromList(audio);
    _removeCachedEntry(entryId);
    while (_audio.isNotEmpty &&
        (_audio.length >= kVoicePlaybackMaxEntries ||
            _retainedBytes + audio.length > kVoicePlaybackMaxBytes)) {
      _removeCachedEntry(_audio.keys.first);
    }
    _audio[entryId] = copy;
    _retainedBytes += copy.length;
    _notifyCacheChanged();
  }

  /// Starts, resumes or pauses playback for one retained entry.
  Future<void> toggle(String entryId) => _enqueuePlayerOperation(() async {
    if (_disposed) return;
    final player = _engine;
    if (playingEntryId.value == entryId) {
      await player.pause();
      playingEntryId.value = null;
      return;
    }

    final bytes = _audio.remove(entryId);
    if (bytes == null) return;
    _audio[entryId] = bytes;
    _notifyCacheChanged();

    try {
      if (_loadedEntryId == entryId) {
        if (player.processingState == ProcessingState.completed) {
          await player.seek(Duration.zero);
        }
        playingEntryId.value = entryId;
        _startPlayback(entryId);
        return;
      }
      await player.stop();
      _loadedEntryId = null;
      playingEntryId.value = null;
      // Set before source loading so concurrent eviction queues a stop before
      // the backing byte buffer can be zeroed.
      _loadedEntryId = entryId;
      await player.setAudioSource(MemoryVoiceAudioSource(bytes));
      await player.seek(Duration.zero);
      playingEntryId.value = entryId;
      _startPlayback(entryId);
    } on Object {
      if (playingEntryId.value == entryId) playingEntryId.value = null;
      try {
        await player.stop();
      } on Object {
        // Keep the owned bytes for a later retry; player errors are not fatal.
      }
      playingEntryId.value = null;
      if (_loadedEntryId == entryId) _loadedEntryId = null;
    }
  });

  /// Removes one message's replay copy, stopping its source before wiping bytes.
  Future<void> remove(String entryId) async {
    final bytes = _audio.remove(entryId);
    if (bytes == null) return;
    _retainedBytes -= bytes.length;
    _notifyCacheChanged();
    if (_loadedEntryId == entryId || playingEntryId.value == entryId) {
      if (playingEntryId.value == entryId) playingEntryId.value = null;
      try {
        await _enqueuePlayerOperation(() async {
          try {
            final player = _player;
            if (player != null) await player.stop();
          } finally {
            if (_loadedEntryId == entryId) _loadedEntryId = null;
          }
        });
      } finally {
        bytes.fillRange(0, bytes.length, 0);
      }
    } else {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  /// Stops playback and zeroes every retained audio buffer.
  Future<void> clear() async {
    if (_disposed) {
      final disposal = _disposeFuture;
      if (disposal != null) await disposal;
      return;
    }
    final buffers = _audio.values.toList(growable: false);
    _audio.clear();
    _retainedBytes = 0;
    _notifyCacheChanged();
    playingEntryId.value = null;
    await _enqueuePlayerOperation(() async {
      final player = _player;
      if (player == null) {
        for (final bytes in buffers) {
          bytes.fillRange(0, bytes.length, 0);
        }
        return;
      }
      try {
        await player.stop();
      } finally {
        _loadedEntryId = null;
        for (final bytes in buffers) {
          bytes.fillRange(0, bytes.length, 0);
        }
      }
    });
  }

  /// Releases audio buffers, playback resources and notifiers.
  Future<void> dispose() {
    final existing = _disposeFuture;
    if (existing != null) return existing;
    _disposed = true;
    final buffers = _audio.values.toList(growable: false);
    _audio.clear();
    _retainedBytes = 0;
    playingEntryId.value = null;
    final stopping = _enqueuePlayerOperation(() async {
      final player = _player;
      if (player == null) {
        for (final bytes in buffers) {
          bytes.fillRange(0, bytes.length, 0);
        }
        return;
      }
      try {
        await player.stop();
      } finally {
        _loadedEntryId = null;
        for (final bytes in buffers) {
          bytes.fillRange(0, bytes.length, 0);
        }
      }
    });
    final disposal = stopping.then((_) async {
      await _playerSubscription?.cancel();
      if (!_notifiersDisposed) {
        _notifiersDisposed = true;
        playingEntryId.dispose();
        cacheRevision.dispose();
      }
      await _player?.dispose();
    });
    _disposeFuture = disposal;
    return disposal;
  }

  void _removeCachedEntry(String entryId) {
    final bytes = _audio.remove(entryId);
    if (bytes == null) return;
    _retainedBytes -= bytes.length;
    if (_loadedEntryId == entryId || playingEntryId.value == entryId) {
      if (playingEntryId.value == entryId) playingEntryId.value = null;
      unawaited(
        _enqueuePlayerOperation(() async {
          try {
            final player = _player;
            if (player != null) await player.stop();
          } finally {
            if (_loadedEntryId == entryId) _loadedEntryId = null;
            bytes.fillRange(0, bytes.length, 0);
          }
        }).catchError((Object _) {
          bytes.fillRange(0, bytes.length, 0);
        }),
      );
    } else {
      bytes.fillRange(0, bytes.length, 0);
    }
    _notifyCacheChanged();
  }

  void _startPlayback(String entryId) {
    unawaited(
      _engine.play().catchError((Object _) {
        if (playingEntryId.value == entryId) playingEntryId.value = null;
      }),
    );
  }

  Future<void> _enqueuePlayerOperation(Future<void> Function() operation) {
    final next = _playerTail.then((_) => operation());
    _playerTail = next.catchError((Object _) {});
    return next;
  }

  void _notifyCacheChanged() {
    if (_disposed || _notifiersDisposed) return;
    cacheRevision.value++;
  }
}

/// App-scoped playback service. Its lifetime is the current process only.
final Provider<VoicePlaybackService> voicePlaybackServiceProvider =
    Provider<VoicePlaybackService>((ref) {
      final service = VoicePlaybackService();
      ref.onDispose(() => service.dispose());
      return service;
    });
