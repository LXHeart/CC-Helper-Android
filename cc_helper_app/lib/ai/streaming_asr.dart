import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'tiny_asr.dart';

enum _InputEnd { finish, cancel }

/// 一次按住期间的中文听写。每次回调都是当前整段文字，停顿只分句。
class StreamingAsr {
  /// 加载模型时先收下开头的音频。加载前由原生端校验已下载的模型和词表。
  StreamingAsr(Future<Directory> directory, this._onText, {this.tiny = false}) {
    _result = _run(directory);
  }

  /// 使用录音开始时锁定的字幕模型。
  final bool tiny;
  final _loading = Stopwatch()..start();

  /// 从开始预热到解码器能接收首帧。包含模型目录校验，通常与录音重叠。
  Duration? get loadTime => _loading.isRunning ? null : _loading.elapsed;
  final void Function(String?) _onText;
  final _frames = StreamController<(Uint8List, int)>();
  late final Future<String?> _result;
  bool _cancelled = false;

  /// 在手势等待期间模型加载是否已经失败。
  bool get unavailable => _frames.isClosed;

  /// 按录音顺序输入单声道、16 位小端 PCM。
  void add(Uint8List bytes, int sampleRate) {
    if (!_frames.isClosed) _frames.add((bytes, sampleRate));
  }

  /// 停录时只排空剩余音频。null 表示本机识别不可用，提示用户重试。
  Future<String?> finish() {
    unawaited(_frames.close());
    return _result.timeout(
      const Duration(seconds: 3),
      onTimeout: () {
        cancel();
        return null;
      },
    );
  }

  /// 立即停止交付，丢弃尚未解码的音频。
  void cancel() {
    _cancelled = true;
    unawaited(_frames.close());
  }

  Future<String?> _run(Future<Directory> directory) async {
    final replies = ReceivePort();
    StreamSubscription<(Uint8List, int)>? frames;
    try {
      final path = (await directory).path;
      if (_cancelled) return null;
      replies.listen((Object? message) {
        if (message is SendPort) {
          _loading.stop();
          frames = _frames.stream.listen(
            (frame) {
              if (!_cancelled) message.send(frame);
            },
            onDone: () =>
                message.send(_cancelled ? _InputEnd.cancel : _InputEnd.finish),
          );
        } else if (message is String && !_cancelled) {
          _onText(message);
        }
      });
      return await _startWorker(path, replies.sendPort, tiny);
    } on Object {
      // 资源不可用或设备不支持时，录音仍可交给原有识别服务。
      if (!_cancelled) _onText(null);
      return null;
    } finally {
      replies.close();
      await frames?.cancel();
      unawaited(_frames.close());
    }
  }
}

// 须在独立的作用域创建闭包，否则会捕获上面的 StreamSubscription，无法发往 isolate。
Future<String> _startWorker(String path, SendPort output, bool tiny) =>
    Isolate.run(
      () => tiny ? _tinyStream(path, output) : _recognize(path, output),
    );

Future<String> _tinyStream(String path, SendPort output) async {
  final recognizer = await TinyAsr.open(path);
  final input = ReceivePort();
  try {
    var latest = '';
    output.send(input.sendPort);
    await for (final Object? frame in input) {
      if (frame == _InputEnd.cancel) return '';
      if (frame == _InputEnd.finish) return recognizer.push(null);
      final (bytes, rate) = frame! as (Uint8List, int);
      final text = recognizer.push(tinySamples(bytes, rate));
      if (text != latest) output.send(latest = text);
    }
    return '';
  } finally {
    input.close();
    recognizer.close();
  }
}

Future<String> _recognize(String path, SendPort output) async {
  sherpa.initBindings();
  final recognizer = sherpa.OnlineRecognizer(
    sherpa.OnlineRecognizerConfig(
      model: sherpa.OnlineModelConfig(
        // 同一窗口内并行计算，音频窗口和最终补帧仍按原顺序完整解码。
        numThreads: Platform.numberOfProcessors >= 4 ? 2 : 1,
        zipformer2Ctc: sherpa.OnlineZipformer2CtcModelConfig(
          model: '$path/model.int8.onnx',
        ),
        tokens: '$path/tokens.txt',
        debug: false,
      ),
      // 短停顿保留上下文，避免吞掉下一句开头。每个解码窗口仍立即出字。
      rule2MinTrailingSilence: 1,
      rule3MinUtteranceLength: 65,
    ),
  );
  final input = ReceivePort();
  sherpa.OnlineStream? speech;
  try {
    speech = recognizer.createStream();
    var completed = '';
    var latest = '';
    var sampleRate = 16000;
    output.send(input.sendPort);
    await for (final Object? frame in input) {
      if (frame == _InputEnd.cancel) return '';
      final finishing = frame == _InputEnd.finish;
      if (finishing) {
        // 说完立刻抬手时补齐模型的最后一个窗口，避免截掉末尾。
        speech.acceptWaveform(
          samples: Float32List(sampleRate * 8 ~/ 10),
          sampleRate: sampleRate,
        );
        speech.inputFinished();
      } else {
        final (bytes, rate) = frame! as (Uint8List, int);
        sampleRate = rate;
        final pcm = ByteData.sublistView(bytes);
        final samples = Float32List(bytes.length ~/ 2);
        for (var i = 0; i < samples.length; i++) {
          samples[i] = pcm.getInt16(i * 2, Endian.little) / 32768;
        }
        speech.acceptWaveform(samples: samples, sampleRate: rate);
      }
      while (recognizer.isReady(speech)) {
        recognizer.decode(speech);
        final text = recognizer.getResult(speech).text.trim();
        if (text.isNotEmpty) {
          final current = completed.isEmpty ? text : '$completed，$text';
          if (current != latest) {
            latest = current;
            output.send(latest);
          }
        }
        if (!finishing && recognizer.isEndpoint(speech)) {
          completed = latest;
          recognizer.reset(speech);
        }
      }
      if (finishing) break;
    }
    return latest;
  } finally {
    input.close();
    speech?.free();
    recognizer.free();
  }
}
