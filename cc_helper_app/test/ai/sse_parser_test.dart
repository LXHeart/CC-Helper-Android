// ============================================================================
// test/ai/sse_parser_test.dart —— SSE 帧解析单测
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-3（SSE 自解）
//       + §1.4 测试三层 ①（纯 Dart 单测：契约解析）
//
// 【夹具口径】
//   `test/fixtures/sse_openai_compatible_sample.txt` 是**按 OpenAI 兼容
//   text/event-stream 线格式逐字节构造**的合成夹具（**非线上抓包**——真实抓包
//   待 AF-2 联调拿到真 key 后补）。详见 `test/fixtures/README.md`。
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/ai/sse_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SseParser', () {
    test('CC-0068 未闭合、多行和连续短帧分别受限', () {
      final parser = SseParser(maxFrameUnits: 8)..addText('data:123');
      expect(() => parser.addText('4'), throwsA(isA<SseLimitExceeded>()));
      expect(() => SseParser(maxFrameUnits: 10)..addText('data:x\ndata:y'),
          throwsA(isA<SseLimitExceeded>()));
      final total = SseParser(maxFrameUnits: 8, maxResponseUnits: 16)
        ..addText('data:x\n\ndata:y\n\n');
      expect(total.takeFrames().map((e) => e.data), ['x', 'y']);
      expect(() => total.addText('d'), throwsA(isA<SseLimitExceeded>()));
    });
    test('按空行切帧：多帧 + [DONE] 哨兵', () {
      final parser = SseParser();
      parser.addText(
        'data: {"a":1}\n'
        '\n'
        'data: {"b":2}\n'
        '\n'
        'data: [DONE]\n'
        '\n',
      );
      final frames = parser.takeFrames();
      expect(frames.length, 3);
      expect(frames[0].data, '{"a":1}');
      expect(frames[1].data, '{"b":2}');
      expect(frames[2].data, '[DONE]');
    });

    test('多行 data 用 \\n 连接', () {
      final parser = SseParser();
      parser.addText('data: 第一行\ndata: 第二行\n\n');
      final frames = parser.takeFrames();
      expect(frames.length, 1);
      expect(frames.single.data, '第一行\n第二行');
    });

    test('注释行（心跳）被忽略', () {
      final parser = SseParser();
      parser.addText(': ping\n\ndata: 1\n\n');
      final frames = parser.takeFrames();
      expect(frames.length, 1);
      expect(frames.single.data, '1');
    });

    test('冒号后无空格也是合法分隔', () {
      final parser = SseParser();
      parser.addText('data:abc\n\n');
      expect(parser.takeFrames().single.data, 'abc');
    });

    test('CRLF 行尾与裸 CR 行尾都能切帧', () {
      final parser = SseParser();
      parser.addText('data: x\r\n\r\ndata: y\r\r');
      // 末尾的 `\r` 可能是被切开的 `\r\n` → 先不闭合，等流尾再收。
      expect(parser.takeFrames().length, 1);
      parser.flush();
      final frames = parser.takeFrames();
      expect(frames.length, 1);
      expect(frames[0].data, 'y');
    });

    test('跨块切断：任意字节边界喂入结果一致', () {
      const source = 'data: {"a":1}\n\ndata: {"b":2}\n\ndata: [DONE]\n\n';
      final whole = SseParser()..addText(source);
      final expected = whole.takeFrames().map((frame) => frame.data).toList();

      for (var cut = 1; cut < source.length; cut++) {
        final parser = SseParser()
          ..addText(source.substring(0, cut))
          ..addText(source.substring(cut));
        final actual = parser.takeFrames().map((frame) => frame.data).toList();
        expect(actual, expected, reason: '在第 $cut 个字符处切断会改变解析结果');
      }
    });

    test('逐字节分块保留事件名、空 data 和跨帧 id，单独的 CR 等下一块', () {
      final parser = SseParser();
      for (final byte in utf8.encode(
        'id: 7\r\nevent: 更新\rdata: 🍎\r\ndata:\r\n\r',
      )) {
        parser.addBytes([byte]);
      }
      expect(parser.takeFrames(), isEmpty);
      parser.addText('\ndata: 尾');
      final first = parser.takeFrames().single;
      expect((first.id, first.event, first.data), ('7', '更新', '🍎\n'));
      parser.flush();
      final last = parser.takeFrames().single;
      expect((last.id, last.event, last.data), ('7', null, '尾'));
    });

    test('夹具：字节流解析出预期帧序列', () {
      final bytes = File('test/fixtures/sse_openai_compatible_sample.txt')
          .readAsBytesSync();
      final parser = SseParser();
      // 按 7 字节切块喂入（刻意打断多字节汉字与帧边界）。
      for (var i = 0; i < bytes.length; i += 7) {
        final end = (i + 7) > bytes.length ? bytes.length : i + 7;
        parser.addBytes(bytes.sublist(i, end));
      }
      parser.flush();
      final frames = parser.takeFrames();
      expect(frames.length, 7);
      expect(frames.first.data, contains('"role":"assistant"'));
      expect(frames[2].data, contains('¥35.00'));
      expect(frames[3].data, contains('call_fixture_1'));
      expect(frames[3].data, contains('ledger.add'));
      expect(frames[5].data, contains('"finish_reason":"tool_calls"'));
      expect(frames.last.data, '[DONE]');
    });

    test('夹具：UTF-8 多字节不被拆成乱码', () {
      final bytes = File('test/fixtures/sse_openai_compatible_sample.txt')
          .readAsBytesSync();
      final parser = SseParser()..addBytes(bytes);
      parser.flush();
      final frames = parser.takeFrames();
      final decoded = jsonDecode(frames[1].data) as Map<String, Object?>;
      final choices = decoded['choices']! as List<Object?>;
      final delta =
          (choices.first! as Map<String, Object?>)['delta']!
              as Map<String, Object?>;
      expect(delta['content'], '记好了');
    });
  });
}
