// FFI lookupFunction signatures below already include explicit Dart and C types.
// ignore_for_file: specify_nonobvious_property_types

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

// TinyASR C API v10. Inference and decompression run only in a worker isolate.
typedef _Handle = Pointer<Void>;
typedef _Bytes = Pointer<Uint8>;
typedef _String = Pointer<Utf8>;

final _lib = DynamicLibrary.open(
  Platform.isMacOS ? 'libtinyasr.dylib' : 'libtinyasr.so',
);
final _load = _lib
    .lookupFunction<
      _Handle Function(_Bytes, Size, _Bytes, Size, _Handle, Size),
      _Handle Function(_Bytes, int, _Bytes, int, _Handle, int)
    >('tinyasr_load');
final _threads = _lib
    .lookupFunction<
      Void Function(_Handle, Uint32),
      void Function(_Handle, int)
    >('tinyasr_set_threads');
final _release = _lib
    .lookupFunction<Void Function(_Handle), void Function(_Handle)>(
      'tinyasr_free',
    );
final _newSession = _lib
    .lookupFunction<
      _Handle Function(_Handle, _String, _Handle, Uint32, Int32, _Handle, Size),
      _Handle Function(_Handle, _String, _Handle, int, int, _Handle, int)
    >('tinyasr_session_new');
final _push = _lib
    .lookupFunction<
      _String Function(_Handle, Pointer<Float>, Size),
      _String Function(_Handle, Pointer<Float>, int)
    >('tinyasr_session_push');
final _finish = _lib
    .lookupFunction<_String Function(_Handle), _String Function(_Handle)>(
      'tinyasr_session_finish',
    );
final _freeSession = _lib
    .lookupFunction<Void Function(_Handle), void Function(_Handle)>(
      'tinyasr_session_free',
    );
final _newFile = _lib
    .lookupFunction<
      _Handle Function(_Handle, _String, Uint32, _Handle, Size),
      _Handle Function(_Handle, _String, int, _Handle, int)
    >('tinyasr_file_new');
final _pushFile = _lib
    .lookupFunction<
      Void Function(_Handle, Pointer<Float>, Size),
      void Function(_Handle, Pointer<Float>, int)
    >('tinyasr_file_push');
final _finishFile = _lib
    .lookupFunction<Void Function(_Handle), void Function(_Handle)>(
      'tinyasr_file_finish',
    );
final _next = _lib
    .lookupFunction<_String Function(_Handle), _String Function(_Handle)>(
      'tinyasr_file_next',
    );
final _freeFile = _lib
    .lookupFunction<Void Function(_Handle), void Function(_Handle)>(
      'tinyasr_file_free',
    );

void _setContext(_Handle handle, String kind, Arena arena) {
  final bias = _lib
      .lookupFunction<
        Void Function(_Handle, _String, _String, _String, Float),
        void Function(_Handle, _String, _String, _String, double)
      >('tinyasr_${kind}_set_context');
  bias(
    handle,
    '记一笔 待办 提醒 记账 日程 取消 支出 收入 购物清单 计时器'.toNativeUtf8(allocator: arena),
    nullptr,
    nullptr,
    0,
  );
}

String _words(Object? data) =>
    (data as List?)?.map((w) => w['text'] as String).join() ?? '';

/// A single verified Chinese model. The caller owns [close] in a finally block.
class TinyAsr {
  TinyAsr._(this._model);
  final _Handle _model;
  _Handle _session = nullptr;
  String _committed = '';
  String _partial = '';

  /// Inflate directly into bounded native buffers without creating files in the cache.
  static Future<TinyAsr> open(String directory) async {
    final arena = Arena();
    Future<_Bytes> read(String name, int size) async {
      final ptr = arena<Uint8>(size);
      final bytes = ptr.asTypedList(size);
      var offset = 0;
      await for (final chunk in File(
        '$directory/$name.gz',
      ).openRead().transform(gzip.decoder)) {
        bytes.setAll(offset, chunk);
        offset += chunk.length;
      }
      if (offset != size) throw const FormatException();
      return ptr;
    }

    try {
      const zh = 49852403, vad = 2204103;
      final model = _load(
        await read('zh.tzf', zh),
        zh,
        await read('silero_vad.onnx', vad),
        vad,
        nullptr,
        0,
      );
      if (model == nullptr) throw const FormatException();
      _threads(model, 2);
      return TinyAsr._(model);
    } finally {
      arena.releaseAll();
    }
  }

  /// Streams use a corrected partial. Only committed words survive finish.
  String push(Float32List? samples) => using((arena) {
    if (_session == nullptr) {
      _session = _newSession(
        _model,
        'zh'.toNativeUtf8(allocator: arena),
        nullptr,
        4,
        0,
        nullptr,
        0,
      );
      if (_session == nullptr) throw const FormatException();
      _setContext(_session, 'session', arena);
    }
    final _String data;
    if (samples == null) {
      data = _finish(_session);
    } else {
      final pcm = arena<Float>(samples.length);
      pcm.asTypedList(samples.length).setAll(0, samples);
      data = _push(_session, pcm, samples.length);
    }
    for (final event in jsonDecode(data.toDartString()) as List) {
      switch (event['type']) {
        case 'commit':
          _committed += _words(event['words']);
          _partial = '';
        case 'replace':
          _committed = _words(event['words']);
          _partial = '';
        case 'partial':
          _partial = _words(event['open']) + _words(event['tail']);
      }
    }
    return samples == null ? _committed : _committed + _partial;
  });

  /// Run the full-context pass on the actual recording, never on partial text.
  String transcribe(Float32List samples) => using((arena) {
    final file = _newFile(
      _model,
      'zh'.toNativeUtf8(allocator: arena),
      4,
      nullptr,
      0,
    );
    if (file == nullptr) throw const FormatException();
    try {
      _setContext(file, 'file', arena);
      final pcm = arena<Float>(samples.length);
      pcm.asTypedList(samples.length).setAll(0, samples);
      _pushFile(file, pcm, samples.length);
      _finishFile(file);
      final text = StringBuffer();
      while (true) {
        final segment = _next(file);
        if (segment == nullptr) break;
        text.write(_words(jsonDecode(segment.toDartString()) as List));
      }
      return text.toString().trim();
    } finally {
      _freeFile(file);
    }
  });

  /// Free recognizers before the shared model.
  void close() {
    _freeSession(_session);
    _release(_model);
  }
}

/// TinyASR requires 16 kHz mono PCM. Never interpret other rates as 16 kHz.
Float32List tinySamples(Uint8List audio, int rate) {
  if (rate != 16000 || audio.length.isOdd) throw const FormatException();
  final data = ByteData.sublistView(audio);
  return Float32List(audio.length ~/ 2)..setAll(
    0,
    Iterable.generate(
      audio.length ~/ 2,
      (i) => data.getInt16(2 * i, Endian.little) / 32768,
    ),
  );
}
