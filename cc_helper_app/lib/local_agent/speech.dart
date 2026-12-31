import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../ai/streaming_asr.dart';
import '../ai/tiny_asr.dart';

/// VoiceRecorder emits a mono PCM16 WAV with a 44-byte header.
Future<String> transcribeWav(
  String path,
  Uint8List audio, {
  String model = 'asr',
}) async {
  final (bytes, rate) = _pcm(audio);
  if (model == 'zipformer') {
    final stream = StreamingAsr(Future.value(Directory(path)), (_) {});
    for (var i = 0; i < bytes.length; i += 1600) {
      stream.add(
        Uint8List.sublistView(bytes, i, (i + 1600).clamp(0, bytes.length)),
        rate,
      );
    }
    return await stream.finish() ?? '';
  }
  return Isolate.run(() async {
    if (model == 'tinyasr') {
      final tiny = await TinyAsr.open(path);
      try {
        return tiny.transcribe(tinySamples(bytes, rate));
      } finally {
        tiny.close();
      }
    }
    if (model != 'asr') throw const FormatException();
    final recognizer = _openQwen(path);
    try {
      return _decode(recognizer, bytes, rate);
    } finally {
      recognizer.free();
    }
  });
}

(Uint8List, int) _pcm(Uint8List audio) {
  final data = ByteData.sublistView(audio);
  if (audio.length <= 44 ||
      data.getUint16(20, Endian.little) != 1 ||
      data.getUint16(22, Endian.little) != 1 ||
      data.getUint16(34, Endian.little) != 16 ||
      data.getUint32(40, Endian.little) != audio.length - 44) {
    throw const FormatException();
  }
  final rate = data.getUint32(24, Endian.little);
  if (rate < 8000 || rate > 48000) throw const FormatException();
  return (Uint8List.sublistView(audio, 44), rate);
}

/// 在独立线程加载识别模型，准备就绪后回传接收录音的端口。
typedef SpeechWorker = Future<String> Function(String, SendPort);

/// 录音期间只加载权重，松手后才将完整 WAV 交给同一工作线程。
class PreparedSpeech {
  /// 每次录音单独创建。目录必须经过原生校验。
  PreparedSpeech(
    Future<String> directory, {
    SpeechWorker worker = _prepareQwen,
  }) {
    _result = _start(directory, worker);
  }

  final _input = Completer<Uint8List?>();
  late final Future<String?> _result;
  bool _cancelled = false;

  /// 等待工作线程释放解码器，不将识别结果传给下一段录音。
  Future<void> get released => _result.then<void>((_) {});

  /// 加载未完成时也可丢弃这一轮。
  void cancel() {
    _cancelled = true;
    if (!_input.isCompleted) _input.complete(null);
  }

  /// null 表示预加载不可用，已开始识别的失败返回空串，避免重复解码。
  Future<String?> recognize(Uint8List audio) async {
    if (_input.isCompleted) throw StateError('录音已结束');
    _input.complete(audio);
    final text = await _result;
    return _cancelled ? '' : text;
  }

  Future<String?> _start(Future<String> directory, SpeechWorker worker) async {
    final ready = ReceivePort();
    var sent = false;
    try {
      final path = await directory;
      if (_cancelled) return null;
      ready.listen((port) async {
        final audio = await _input.future;
        sent = !_cancelled && audio != null;
        (port as SendPort).send(sent ? audio : null);
      });
      return await _runWorker(worker, path, ready.sendPort);
    } on Object {
      return sent ? '' : null;
    } finally {
      ready.close();
    }
  }
}

// 避免将 ReceivePort 或页面控制器捕获进 isolate。
Future<String> _runWorker(SpeechWorker worker, String path, SendPort ready) =>
    Isolate.run(() => worker(path, ready));

Future<String> _prepareQwen(String path, SendPort ready) async {
  final recognizer = _openQwen(path);
  final input = ReceivePort();
  try {
    ready.send(input.sendPort);
    final audio = await input.first;
    if (audio == null) return '';
    final wav = audio as Uint8List;
    try {
      final (bytes, rate) = _pcm(wav);
      return _decode(recognizer, bytes, rate);
    } finally {
      wav.fillRange(0, wav.length, 0);
    }
  } finally {
    input.close();
    recognizer.free();
  }
}

sherpa.OfflineRecognizer _openQwen(String path) {
  sherpa.initBindings();
  return sherpa.OfflineRecognizer(
    sherpa.OfflineRecognizerConfig(
      model: sherpa.OfflineModelConfig(
        tokens: '',
        numThreads: 2,
        debug: false,
        qwen3Asr: sherpa.OfflineQwen3AsrModelConfig(
          convFrontend: '$path/conv_frontend.onnx',
          encoder: '$path/encoder.int8.onnx',
          decoder: '$path/decoder.int8.onnx',
          tokenizer: path,
          maxTotalLen: 2048,
          maxNewTokens: 512,
        ),
      ),
    ),
  );
}

String _decode(sherpa.OfflineRecognizer recognizer, Uint8List bytes, int rate) {
  final data = ByteData.sublistView(bytes);
  final samples = Float32List(bytes.length ~/ 2);
  for (var i = 0; i < samples.length; i++) {
    samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  final stream = recognizer.createStream();
  try {
    stream.acceptWaveform(samples: samples, sampleRate: rate);
    recognizer.decode(stream);
    return recognizer.getResult(stream).text.trim();
  } finally {
    stream.free();
  }
}
