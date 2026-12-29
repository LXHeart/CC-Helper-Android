import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../ai/voice_recorder.dart' show kVoiceMaxBufferBytes;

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

/// 最近录音保留在内存中，已发送的语音按消息 ID 在本机单独保存。
class VoicePlaybackService {
  /// 测试可只注入播放器，跳过本机文件读写。
  ///
  /// The platform player is created lazily on first playback so ordinary chat
  /// submission and widget tests do not initialize audio platform channels.
  VoicePlaybackService({this._player, this.directory});

  /// 应用私有目录。回放文件不进入聊天 JSON 或备份。
  final Future<Directory> Function()? directory;
  final _files = <String, File>{};
  // 采样率由设备决定，完整 WAV 可能大于内存回放预算。
  static const int _maxFileBytes = kVoiceMaxBufferBytes + 44;
  static final _validId = RegExp(r'^(?:private-)?m[0-9]{1,20}$');

  Future<Directory> _folder() async {
    final root = await directory!();
    return Directory('${root.path}/voice_replay');
  }

  /// capture 返回后输入会被清零，异步写入使用独立副本。
  Future<void> save(String id, Uint8List audio) async {
    if (_disposed || audio.isEmpty || audio.length > _maxFileBytes) return;
    if (directory == null || !_validId.hasMatch(id)) {
      retain(id, audio);
      return;
    }
    final copy = Uint8List.fromList(audio);
    await _enqueuePlayerOperation(() async {
      try {
        final folder = await _folder();
        await folder.create(recursive: true);
        final file = File('${folder.path}/$id.wav');
        final temporary = File('${file.path}.tmp');
        try {
          await temporary.writeAsBytes(copy, flush: true);
          await temporary.rename(file.path);
        } on FileSystemException {
          if (await temporary.exists()) await temporary.delete();
          rethrow;
        }
        if (!_disposed) _files[id] = file;
        _notifyCacheChanged();
      } on Object {
        // 存储不可用时仍可在当前会话回放，识别和发送继续。
        retain(id, copy);
      } finally {
        copy.fillRange(0, copy.length, 0);
      }
    });
  }

  /// 历史分页只检查文件，点播放时才由播放器读取音频。
  Future<void> restore(Iterable<String> ids) async {
    if (_disposed || directory == null) return;
    await _enqueuePlayerOperation(() async {
      try {
        final folder = await _folder();
        for (final id in ids.where(_validId.hasMatch)) {
          final file = File('${folder.path}/$id.wav');
          final stat = await file.stat();
          if (_disposed) return;
          if (stat.type == FileSystemEntityType.file &&
              stat.size > 0 &&
              stat.size <= _maxFileBytes) {
            _files[id] = file;
          } else {
            _files.remove(id);
          }
        }
        _notifyCacheChanged();
      } on Object {
        // 旧记录或目录不可读时仍然展示消息和转写。
      }
    });
  }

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

  /// 本机是否有可回放的原声。
  bool hasAudio(String entryId) =>
      _audio.containsKey(entryId) || _files.containsKey(entryId);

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
    final file = _files[entryId];
    if (bytes == null && file == null) return;
    if (bytes != null) _audio[entryId] = bytes;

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
      await player.setAudioSource(
        file == null
            ? MemoryVoiceAudioSource(bytes!)
            : AudioSource.file(file.path),
      );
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
      if (file != null && !await file.exists()) {
        _files.remove(entryId);
        _notifyCacheChanged();
      }
    }
  });

  /// 导航指令和已删除归档不再保留录音，包括尚未加载的历史。
  Future<bool> remove(String id) async {
    var removed = true;
    await _enqueuePlayerOperation(() async {
      try {
        if (_loadedEntryId == id) {
          await _player?.stop();
          _loadedEntryId = null;
          playingEntryId.value = null;
        }
        _removeCachedEntry(id);
        _files.remove(id);
        if (directory != null && _validId.hasMatch(id)) {
          final folder = await _folder();
          final file = File('${folder.path}/$id.wav');
          if (await file.exists()) await file.delete();
        }
      } on Object {
        removed = false;
      }
      _notifyCacheChanged();
    });
    return removed;
  }

  /// 清空对话或明确清理回放缓存时才删除文件，释放播放器时保留。
  Future<bool> clear() async {
    if (_disposed) return false;
    var cleared = true;
    await _enqueuePlayerOperation(() async {
      final buffers = _audio.values.toList(growable: false);
      _audio.clear();
      _retainedBytes = 0;
      try {
        await _player?.stop();
        if (directory != null) {
          final folder = await _folder();
          if (await folder.exists()) await folder.delete(recursive: true);
        }
      } on Object {
        cleared = false;
      } finally {
        _files.clear();
        _loadedEntryId = null;
        playingEntryId.value = null;
        for (final bytes in buffers) {
          bytes.fillRange(0, bytes.length, 0);
        }
        _notifyCacheChanged();
      }
    });
    return cleared;
  }

  /// Releases audio buffers, playback resources and notifiers.
  Future<void> dispose() {
    final existing = _disposeFuture;
    if (existing != null) return existing;
    _disposed = true;
    _files.clear();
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

/// 文件后端由应用入口注入，内存会话不创建录音文件。
final voicePlaybackDirectoryProvider = Provider<Future<Directory> Function()?>(
  (ref) => null,
);

/// 应用共用一个播放器。
final Provider<VoicePlaybackService> voicePlaybackServiceProvider =
    Provider<VoicePlaybackService>((ref) {
      final service = VoicePlaybackService(
        directory: ref.watch(voicePlaybackDirectoryProvider),
      );
      ref.onDispose(() => service.dispose());
      return service;
    });
