import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'speech.dart';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

import 'retrieval.dart';

/// 同一前台会话复用只读词表，模型与会话归 Android 单线程队列管理。
class LocalRuntime {
  static const _channel = MethodChannel('cc/local_models');

  Future<WordPiece>? _tokenizer;

  static int _serial = 0;
  static final _streams = <int, StreamController<List<int>>>{};
  static final _phases = <int, void Function(String, int)>{};

  /// 文件校验只在本次请求期间显示，不跨取消或重试。
  static final verification = ValueNotifier<int?>(null);

  Future<T> _tracked<T>(
    Future<T> Function(int ticket) operation, {
    void Function(String, int)? onPhase,
  }) async {
    _listen();
    final ticket = ++_serial;
    _phases[ticket] = onPhase ?? (phase, percent) {
      verification.value = phase == 'digest' ? percent : null;
    };
    try {
      return await operation(ticket);
    } finally {
      _phases.remove(ticket);
      if (onPhase == null) verification.value = null;
    }
  }

  static void _listen() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'phase') {
        final args = call.arguments as List;
        _phases[args[0]]?.call(args[1] as String, args[2] as int);
      }
      if (call.method == 'piece') {
        final args = call.arguments as List;
        _streams[args.first]?.add(args.last as Uint8List);
      }
    });
  }

  /// 以 UTF-8 流接收本机文字或看图回答，返回完整结果。
  Future<String> generate(
    String prompt,
    List<Uint8List> images,
    void Function(String) onText,
  ) async {
    _listen();
    final request = ++_serial;
    final stream = _streams[request] = StreamController<List<int>>();
    final sub = stream.stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(onText);
    try {
      final bytes = await _tracked((ticket) => _channel.invokeMethod<Uint8List>('chat', {
        'ticket': ticket,
        'key': 'vl',
        'request': request,
        'prompt': prompt,
        'images': images,
      }));
      if (bytes == null || bytes.isEmpty) throw const FormatException();
      return utf8.decode(bytes, allowMalformed: true).trim();
    } finally {
      _streams.remove(request);
      await stream.close();
      await sub.cancel();
    }
  }

  /// 润色只需要一份完整文本。超时或用户取消时，仅中止此请求。
  Stream<String> polish(
    String prompt, {
    required int limit,
    required Duration timeout,
  }) {
    final request = ++_serial;
    late final StreamController<String> output;
    var pending = false;
    Future<void> stop() async {
      if (!pending) return;
      pending = false;
      try {
        await _channel.invokeMethod<void>('cancelPolish', {'request': request});
      } on MissingPluginException {
        // 宿主已退出。
      } on PlatformException {
        // 不影响原转写的交付。
      }
    }

    Future<void> run() async {
      pending = true;
      try {
        final bytes = await _tracked(
          (ticket) => _channel
              .invokeMethod<Uint8List>('polish', {
                'ticket': ticket,
                'request': request,
                'key': 'vl',
                'prompt': prompt,
                'limit': limit,
              })
              .timeout(timeout),
        );
        if (!pending) return;
        if (bytes == null || bytes.isEmpty) throw const FormatException();
        final text = utf8.decode(bytes).trim();
        // 推理达到输出上限时，原生层在残句末尾追加省略号。
        if (text.endsWith('…')) throw const FormatException();
        output.add(text);
      } on Object catch (error) {
        if (!pending) return;
        if (error is TimeoutException) unawaited(stop());
        output.addError(error);
      } finally {
        pending = false;
        unawaited(output.close());
      }
    }

    output = StreamController<String>(
      onListen: () => unawaited(run()),
      onCancel: () => unawaited(stop()),
    );
    return output.stream;
  }

  /// 整段识别和实时字幕都只能读取已经过原生校验的模型。
  Future<String> _speechPath(String key) async {
    final path = await _tracked((ticket) =>
        _channel.invokeMethod<String>('asr', {'key': key, 'ticket': ticket}));
    if (path == null || path.isEmpty) throw const FormatException();
    return path;
  }

  /// 返回已校验的 Zipformer 模型和词表路径。
  Future<Directory> streamingDirectory() async =>
      Directory(await _speechPath('zipformer'));

  /// 仅在校验通过后向解码器提供 TinyASR 文件目录。
  Future<Directory> tinyDirectory() async =>
      Directory(await _speechPath('tinyasr'));

  /// 对完整录音单独定稿，实时字幕可以选择其他模型。
  Future<String> recognizeSpeech(String? key, Uint8List audio) async {
    if (key == 'asr') return recognize(audio);
    if (key != 'tinyasr' && key != 'zipformer') throw const FormatException();
    return transcribeWav(await _speechPath(key!), audio, model: key);
  }

  PreparedSpeech? _prepared;
  Future<void>? _decoderReleased;

  /// 录音期间预加载模型。清理函数只释放对应录音的资源。
  void Function() prepareRecognition() {
    _prepared?.cancel();
    // 连续取消再按住时，等上次加载退出，避免同时分配两份模型权重。
    final ready = _decoderReleased;
    final current = _prepared = PreparedSpeech(
      ready == null
          ? _speechPath('asr')
          : ready.then((_) => _speechPath('asr')),
    );
    _decoderReleased = current.released;
    return () {
      current.cancel();
      if (identical(_prepared, current)) _prepared = null;
    };
  }

  /// 松手后仍校验本机文件和设备状态。预加载失败时沿用原来的整段识别。
  Future<String> recognize(Uint8List audio) async {
    final pending = _prepared;
    _prepared = null;
    try {
      final path = await _speechPath('asr');
      final text = await pending?.recognize(audio);
      return text ?? await transcribeWav(path, audio);
    } finally {
      pending?.cancel();
    }
  }

  /// 查询模型在本机的安装状态。
  Future<Map<String, bool>> status() async =>
      await _channel.invokeMapMethod<String, bool>('status') ?? {};

  /// 由原生工作线程逐个核验待校验的文件，已校验且未变动的文件直接复用结论。
  Future<Map<String, bool>> verify({bool force = false}) async =>
      await _tracked<Map<String, bool>?>((ticket) => _channel.invokeMapMethod<String, bool>('verify', {
        'ticket': ticket,
        'force': force,
      })) ??
      {};

  /// 各模型大小、未完成的下载和手机剩余空间，单位为字节。
  Future<Map<String, int>> storage() async =>
      await _channel.invokeMapMethod<String, int>('storage') ?? {};

  /// 只清理尚未安装的部分文件。
  Future<void> discard(String key) =>
      _channel.invokeMethod('discard', {'key': key});

  /// 仅在用户点击后下载固定版本并自检。
  Future<void> install(String key, {void Function(String, int)? onPhase}) async {
    if (key == 'bge') _tokenizer = null;
    await _tracked((ticket) => _channel.invokeMethod<void>('install', {
      'key': key, 'ticket': ticket,
    }), onPhase: onPhase);
  }

  /// 删除模型，不改业务数据。
  Future<void> delete(String key) {
    if (key == 'bge') _tokenizer = null;
    return _channel.invokeMethod('delete', {'key': key});
  }

  /// 仅中断在途请求，允许下一次复用已加载的权重。
  Future<void> cancel() => _end('cancel');

  /// 页面离开、后台或内存不足时清空词表和原生资源。
  Future<void> release() {
    _tokenizer = null;
    return _end('release');
  }

  Future<void> _end(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // 无 Android 宿主时仍支持手工查找。
    } on PlatformException {
      // 页面同时关闭。
    }
  }

  Future<WordPiece> _loadTokenizer() async {
    final vocab = await _tracked((ticket) => _channel.invokeListMethod<String>('vocab', {
      'key': 'bge',
      'ticket': ticket,
    }));
    if (vocab == null || vocab.length != 21128) throw const FormatException();
    return WordPiece(vocab);
  }

  /// 并发请求共享词表加载，失败后允许重试。
  Future<Embed> encoder() async {
    final pending = _tokenizer ??= _loadTokenizer();
    final WordPiece tokenizer;
    try {
      tokenizer = await pending;
    } catch (_) {
      if (identical(_tokenizer, pending)) _tokenizer = null;
      rethrow;
    }
    return (String text) async {
      final vector = await _channel.invokeMethod<Float32List>('embed', {
        'key': 'bge',
        'ids': tokenizer.encode(text),
      });
      if (vector == null || vector.length != 512) throw const FormatException();
      return vector;
    };
  }

  /// 只返回已完整解码的分类代号。
  Future<String> classify(String prompt, String grammar) async =>
      await _tracked<String?>((ticket) => _channel.invokeMethod<String>('plan', {
        'ticket': ticket,
        'key': 'vl',
        'prompt': prompt,
        'grammar': grammar,
      })) ??
      '';
}

/// 向用户显示有限错误原因，避免泄露输入内容。
String localFailure(Object error) => switch (error) {
  PlatformException(code: 'abi') => '此设备不支持所选模型。可尝试 Zipformer 或 TinyASR。',
  PlatformException(code: 'wifi') => '请连接 Wi-Fi 后重新安装。',
  PlatformException(code: 'space') => '可用空间不足，请清理空间后重试。',
  PlatformException(code: 'integrity') => '文件校验失败，请到本地模型页修复或重新安装。',
  PlatformException(code: 'hot') => '设备温度较高，已暂停本机模型。',
  PlatformException(code: 'rateLimit') => '下载服务暂时限流，请稍后重试。已下载的部分会保留。',
  PlatformException(code: 'download') => '下载或自检失败，未安装。请检查网络后重试。',
  PlatformException(code: 'delete') => '文件未完全删除，请重试。',
  PlatformException(code: 'cancelled') => '本次操作已停止。',
  _ => '模型不可用，仍可使用关键词和手动选择。',
};
