// ============================================================================
// ai/sse_parser.dart —— SSE 帧解析（纯 Dart，可单测）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-3「LLM 客户端接口」
//
// 【职责】
//   把 **SSE 字节流**切成**一帧一帧**的事件（`event` / `id` / `data`），
//   供 `dio_llm_client.dart` 映射为 `LlmEvent`。本文件**不碰网络**，
//   只做字节 → 帧的切分，因此可被 `flutter_test` 与纯 Dart test 双跑。
//
// 【协议口径】（W3C EventSource 的 text/event-stream）
//   · 帧以**空行**分隔；帧内每行是 `field: value`；
//   · `data` 可多行 → 拼接时用 `\n` 连接；
//   · 以 `:` 开头的行是**注释**（心跳）→ 忽略；
//   · 冒号后**可选**一个空格（`data:x` 与 `data: x` 等价）；
//   · 行尾支持 `\n` / `\r\n` / `\r`；
//   · `id` 是**最后事件 id**，跨帧持续（规范语义）；`retry` 忽略（本客户端不重连）。
//
// 【两个必须处理对的坑】
//   ① **UTF-8 多字节被块边界切开**：汉字 3 字节，块边界落中间会出现替换字符
//      → 必须用**增量解码器**（`startChunkedConversion`），不能逐块 `utf8.decode`；
//   ② **`\r\n` 被块边界切开**：行尾 `\r` 落在块末时必须**等下一块**再判，
//      否则一次换行会被当成两次（多切出一个空行 → 提前 dispatch）。
// ============================================================================

import 'dart:convert';

/// 一条 SSE 帧。
class SseFrame {
  /// 构造 SSE 帧。
  const SseFrame({required this.data, this.event, this.id = ''});

  /// 帧的数据（多行 `data` 已用 `\n` 连接）。
  final String data;

  /// 事件名（缺省 = `message`；本客户端只用 `data`，事件名仅保留原值）。
  final String? event;

  /// 最后事件 id（规范语义：跨帧持续）。
  final String id;
}

class _TextSink implements Sink<String> {
  _TextSink(this.onText);

  final void Function(String) onText;

  @override
  void add(String data) => onText(data);

  @override
  void close() {}
}

/// 上游响应超限。丢弃此次解析器，调用方关闭传输。
class SseLimitExceeded implements Exception {
  /// 不包含服务器正文。
  const SseLimitExceeded();
}

/// SSE 增量解析器。每次喂入字节或文本后可取走已闭合的帧，流尾调用 [flush]。
class SseParser {
  /// 按解码后的 UTF-16 码元限制缓存，包含注释、字段和行尾（单帧中 CRLF 计一次）。
  SseParser({this.maxFrameUnits = 1 << 20, this.maxResponseUnits = 8 << 20});

  /// 单帧上限。
  final int maxFrameUnits;
  /// 整次响应上限。
  final int maxResponseUnits;
  int _responseUnits = 0;
  int _frameUnits = 0;
  final _pending = StringBuffer();
  bool _pendingCr = false;
  final _data = <String>[];

  /// 当前帧的事件名。
  String? _event;

  /// 最后事件 id（跨帧持续）。
  String _lastId = '';

  /// 已闭合的帧。
  final List<SseFrame> _frames = <SseFrame>[];

  late final ByteConversionSink _decoder = const Utf8Decoder(
    allowMalformed: true,
  ).startChunkedConversion(_TextSink(addText));

  /// 增量解码 UTF-8，保留跨块的多字节字符。
  void addBytes(List<int> bytes) {
    // 即使传输层一次交付整个大包，也不分配与整包等大的解码字符串。
    const block = 64 * 1024;
    for (var offset = 0; offset < bytes.length; offset += block) {
      _decoder.addSlice(bytes, offset, (offset + block).clamp(0, bytes.length), false);
    }
  }

  /// 仅扫描新到的字符。半行等遇到行尾时再拼接一次。
  void addText(String text) {
    if (text.isEmpty) return;
    _responseUnits += text.length;
    if (_responseUnits > maxResponseUnits) throw const SseLimitExceeded();
    var start = 0;
    if (_pendingCr) {
      _pendingCr = false;
      _finishLine();
      if (text.codeUnitAt(0) == _lf) start++;
    }
    for (var i = start; i < text.length; i++) {
      if (++_frameUnits > maxFrameUnits) throw const SseLimitExceeded();
      final unit = text.codeUnitAt(i);
      if (unit != _lf && unit != _cr) continue;
      _pending.write(text.substring(start, i));
      if (unit == _cr && i + 1 == text.length) {
        _pendingCr = true;
        return;
      }
      _finishLine();
      if (unit == _cr && text.codeUnitAt(i + 1) == _lf) i++;
      start = i + 1;
    }
    if (start < text.length) _pending.write(text.substring(start));
  }

  void _finishLine() {
    _handleLine(_pending.toString());
    _pending.clear();
  }

  /// 流结束，收尾最后一行并闭合最后一帧。
  void flush() {
    if (_pendingCr || _pending.isNotEmpty) _finishLine();
    _pendingCr = false;
    _dispatch();
  }

  /// 取走已闭合的帧。
  List<SseFrame> takeFrames() {
    if (_frames.isEmpty) return const <SseFrame>[];
    final result = List<SseFrame>.of(_frames);
    _frames.clear();
    return result;
  }

  /// 处理一行（不含行尾）。
  void _handleLine(String line) {
    if (line.isEmpty) {
      _dispatch();
      return;
    }
    if (line.startsWith(':')) {
      // 注释 / 心跳 → 忽略。
      return;
    }
    final colon = line.indexOf(':');
    final String field;
    var value = '';
    if (colon < 0) {
      field = line;
    } else {
      field = line.substring(0, colon);
      value = line.substring(colon + 1);
      if (value.startsWith(' ')) value = value.substring(1);
    }
    switch (field) {
      case 'data':
        _data.add(value);
      case 'event':
        _event = value;
      case 'id':
        _lastId = value;
      default:
        // `retry` 与未知字段 → 忽略（规范允许）。
        break;
    }
  }

  /// 闭合一帧（空行触发）。
  void _dispatch() {
    _frameUnits = 0;
    final eventName = _event;
    _event = null;
    if (_data.isEmpty) return;
    _frames.add(
      SseFrame(data: _data.join('\n'), event: eventName, id: _lastId),
    );
    _data.clear();
  }

  /// 换行符（LF）。
  static const int _lf = 0x0A;

  /// 回车符（CR）。
  static const int _cr = 0x0D;
}
