import 'dart:isolate';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// VoiceRecorder emits a mono PCM16 WAV with a 44-byte header.
Future<String> transcribeWav(String path, Uint8List audio) =>
    Isolate.run(() => _decode(path, audio));

String _decode(String path, Uint8List audio) {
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
  final samples = Float32List((audio.length - 44) ~/ 2);
  for (var i = 0; i < samples.length; i++) {
    samples[i] = data.getInt16(44 + i * 2, Endian.little) / 32768;
  }
  sherpa.initBindings();
  final recognizer = sherpa.OfflineRecognizer(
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
  try {
    final stream = recognizer.createStream();
    try {
      stream.acceptWaveform(samples: samples, sampleRate: rate);
      recognizer.decode(stream);
      return recognizer.getResult(stream).text.trim();
    } finally {
      stream.free();
    }
  } finally {
    recognizer.free();
  }
}
