import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'retrieval.dart';

/// 同一前台会话复用只读词表，模型与会话归 Android 单线程队列管理。
class LocalRuntime {
  static const _channel = MethodChannel('cc/local_models');

  Future<WordPiece>? _tokenizer;

  /// 查询两种模型在本机的安装状态。
  Future<Map<String, bool>> status() async =>
      await _channel.invokeMapMethod<String, bool>('status') ?? {};

  /// 仅在用户点击后下载固定版本并自检。
  Future<void> install(String key) {
    if (key == 'bge') _tokenizer = null;
    return _channel.invokeMethod('install', {'key': key});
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
    final vocab = await _channel.invokeListMethod<String>('vocab', {
      'key': 'bge',
    });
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
      await _channel.invokeMethod<String>('plan', {
        'key': 'qwen',
        'prompt': prompt,
        'grammar': grammar,
      }) ??
      '';
}

/// 向用户显示有限错误原因，避免泄露输入内容。
String localFailure(Object error) => switch (error) {
  PlatformException(code: 'abi') => '无法加载本地模型组件，目前仅支持 ARM64 安卓设备。',
  PlatformException(code: 'wifi') => '请连接 Wi-Fi 后重新安装。',
  PlatformException(code: 'space') => '可用空间不足，请清理空间后重试。',
  PlatformException(code: 'integrity') => '文件校验失败，未启用这个模型。',
  PlatformException(code: 'hot') => '设备温度较高，已暂停本机模型。',
  PlatformException(code: 'download') => '下载或自检失败，未安装。请检查网络后重试。',
  PlatformException(code: 'delete') => '文件未完全删除，请重试。',
  PlatformException(code: 'cancelled') => '本次操作已停止。',
  _ => '模型不可用，仍可使用关键词和手动选择。',
};
