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

/// 增量解码器的收集槽（把解码出的字符攒起来一次性取走）。
class _CollectingSink implements Sink<String> {
  final StringBuffer buffer = StringBuffer();

  @override
  void add(String data) {
    buffer.write(data);
  }

  @override
  void close() {}
}

/// SSE 增量解析器（喂字节 → 吐帧）。
///
/// 用法：把响应体分块喂进 [addBytes] / [addText]，再用 [takeFrames] 取走
/// **已闭合**的帧；流结束时调 [flush] 收尾。
class SseParser {
  /// 构造解析器。
  SseParser() {
    _decoder = const Utf8Decoder(allowMalformed: true)
        .startChunkedConversion(_sink);
  }

  /// 未闭合的半行缓冲（跨块切断时保留）。
  String _pending = '';

  /// 当前帧累积的 `data` 行（每行以 `\n` 结尾，便于多行拼接）。
  final StringBuffer _data = StringBuffer();

  /// 当前帧的事件名。
  String? _event;

  /// 最后事件 id（跨帧持续）。
  String _lastId = '';

  /// 已闭合的帧。
  final List<SseFrame> _frames = <SseFrame>[];

  /// UTF-8 增量解码槽。
  final _CollectingSink _sink = _CollectingSink();

  /// UTF-8 增量解码器（跨块保留半个字符）。
  late final ByteConversionSink _decoder;

  /// 喂入一段字节（按 UTF-8 **增量**解码；非法字节按替换字符处理）。
  ///
  /// ⚠️ 必须走增量解码：`utf8.decode` 逐块调用会把跨块的多字节汉字拆坏
  ///    （→ 增量文本出现乱码）。
  void addBytes(List<int> bytes) {
    if (bytes.isEmpty) return;
    _decoder.add(bytes);
    final text = _sink.buffer.toString();
    _sink.buffer.clear();
    addText(text);
  }

  /// 喂入一段文本。
  void addText(String text) {
    if (text.isEmpty) return;
    _pending += text;
    _consume(finalComplete: false);
  }

  /// 流结束：收尾（把残留半行按一行处理，并闭合最后一帧）。
  void flush() {
    _consume(finalComplete: true);
  }

  /// 取走已闭合的帧（取走后内部清空）。
  List<SseFrame> takeFrames() {
    if (_frames.isEmpty) return const <SseFrame>[];
    final result = List<SseFrame>.of(_frames);
    _frames.clear();
    return result;
  }

  /// 消费缓冲里的完整行。
  void _consume({required bool finalComplete}) {
    final buffer = _pending;
    var lineStart = 0;
    var i = 0;
    while (i < buffer.length) {
      final unit = buffer.codeUnitAt(i);
      if (unit == _lf) {
        _handleLine(buffer.substring(lineStart, i));
        i += 1;
        lineStart = i;
      } else if (unit == _cr) {
        // 行尾是 `\r` 或 `\r\n`；若 `\r` 落在缓冲末尾且还没到流尾，
        // 等下一块再判（否则 `\r\n` 被拆到两块时会误当成两次换行）。
        if (i == buffer.length - 1 && !finalComplete) break;
        _handleLine(buffer.substring(lineStart, i));
        i += 1;
        if (i < buffer.length && buffer.codeUnitAt(i) == _lf) i += 1;
        lineStart = i;
      } else {
        i += 1;
      }
    }
    _pending = buffer.substring(lineStart);
    if (!finalComplete) return;
    if (_pending.isNotEmpty) {
      final rest = _pending;
      _pending = '';
      _handleLine(rest);
    }
    _dispatch();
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
        _data.write(value);
        _data.write('\n');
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
    final raw = _data.toString();
    _data.clear();
    final eventName = _event;
    _event = null;
    if (raw.isEmpty) {
      // 没有 data（或 data 为空串）→ 不产生帧（规范语义）。
      return;
    }
    final data = raw.endsWith('\n') ? raw.substring(0, raw.length - 1) : raw;
    _frames.add(SseFrame(data: data, event: eventName, id: _lastId));
  }

  /// 换行符（LF）。
  static const int _lf = 0x0A;

  /// 回车符（CR）。
  static const int _cr = 0x0D;
}
