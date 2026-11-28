// ============================================================================
// test/core_logic/dev_tools_strict_decode_test.dart —— 手写解码器**严格化**（C04-4）
// ----------------------------------------------------------------------------
// 依据：C04-4（批 10 S10-7）——手写解码器对畸形输入比权威宽松，两条路径
//       都可经 `kit.text` 的 `json_format` / `url_decode` 到达。
//
// 【权威口径（不启动 Node，直接按规范写期望值）】
//   · **`\u` 转义**：JSON 文法（RFC 8259 §7）= `\u` + **恰好 4 位 hex**。
//     → `"\u+123"` / `"\u-123"` / `"\u 123"` **必须失败**（V8 同款：
//       `Bad Unicode escape` 或 `Bad escaped character`，E_JSON）；
//     → `\u00e9` / `\uD83D\uDE00` 正常解（后者是合法代理对）。
//   · **UTF-8 最短编码**：Unicode 3.9 / RFC 3629 well-formedness 要求
//     **最短形式**。→ 超长编码（`C0 80` = U+0000 双字节、`E0 80 AF` =
//     U+002F 三字节、`F0 80 80 AF` = U+002F 四字节）**必须失败**；
//     `decodeURIComponent('%C0%80')` 在 V8 抛 URIError → Dart 侧 `ok:false`。
//   · **合法边界**：`C2 80`（U+0080，双字节最小）、`E0 A0 80`（U+0800，
//     三字节最小）、`F0 90 80 80`（U+10000，四字节最小）**必须成功**。
// ============================================================================

import 'package:cc_helper_app/core_logic/kit/dev_tools.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('C04-4 · JSON 的 \\u 转义只认 4 位纯十六进制', () {
    test('带符号的 \\u 一律失败（E_JSON）——Dart 的 int.tryParse 会接受符号，必须挡', () {
      // 每条畸形输入都要返回 E_JSON 失败，且**不得**抛出 RangeError。
      for (final src in <String>[
        r'"\u+123"',
        r'"\u-123"',
        r'"\u 123"',
        r'"\u12"',
        r'"\uZZZZ"',
        r'"\u12G4"',
      ]) {
        final result = devJsonFormat(src);
        expect(result['ok'], isFalse, reason: '「$src」应失败（V8 也拒绝）');
        expect(result['err'], devJsonErr, reason: '「$src」应报 E_JSON');
      }
    });

    test('畸形 \\u 的失败位置不再丢失（不被泛 catch 吞成 -1/0/0）', () {
      final result = devJsonFormat(r'"\u-123"');
      expect(result['ok'], isFalse);
      // ⚠️ 旧实现写 charCode(负值) 抛 RangeError → 泛 catch 吞掉 → pos=-1。
      //   现在走 _V8JsonError（文案带 position N）→ pos 是真实位置。
      expect(result['pos'], isA<int>());
      expect(
        result['pos'],
        greaterThanOrEqualTo(0),
        reason: '畸形转义必须给出真实错误位置（不是吞成 -1）',
      );
    });

    test('合法 \\u 转义照常解（4 位 hex；含合法代理对）', () {
      final e9 = devJsonFormat(r'"\u00e9"');
      expect(e9['ok'], isTrue);
      expect(e9['out'], '"é"');

      final upper = devJsonFormat(r'"\u00E9"');
      expect(upper['ok'], isTrue, reason: '大写 hex 同样合法');

      // 😀 = U+1F600 = \uD83D\uDE00（合法代理对）。
      final emoji = devJsonFormat(r'"\uD83D\uDE00"');
      expect(emoji['ok'], isTrue, reason: '合法代理对应接受');
    });

    test('\\u 的 4 位边界：\\u0000 合法（NUL 在字符串里是允许的转义）', () {
      final result = devJsonFormat(r'"a\u0000b"');
      expect(result['ok'], isTrue);
    });
  });

  group('C04-4 · UTF-8 最短编码（拒 overlong）', () {
    test('两字节超长编码 C0/C1 首字节 → null（C0 80 = U+0000 的双字节写法）', () {
      expect(
        devUtf8String(<int>[0xC0, 0x80]),
        isNull,
        reason: 'C0 80 是 U+0000 的超长编码（U+0000 只该是 0x00）',
      );
      expect(
        devUtf8String(<int>[0xC1, 0xBF]),
        isNull,
        reason: 'C1 BF 是 U+007F 的超长编码',
      );
    });

    test('三字节 / 四字节超长编码 → null（cp < 最短下界）', () {
      expect(
        devUtf8String(<int>[0xE0, 0x80, 0xAF]),
        isNull,
        reason: 'E0 80 AF 是 U+002F 的超长三字节写法',
      );
      expect(
        devUtf8String(<int>[0xE0, 0x9F, 0xBF]),
        isNull,
        reason: '三字节下界前一个（U+07FF 用三字节写 = 超长）',
      );
      expect(
        devUtf8String(<int>[0xF0, 0x80, 0x80, 0xAF]),
        isNull,
        reason: 'F0 80 80 AF 是 U+002F 的超长四字节写法',
      );
      expect(
        devUtf8String(<int>[0xF0, 0x8F, 0xBF, 0xBF]),
        isNull,
        reason: '四字节下界前一个（U+FFFF 用四字节写 = 超长）',
      );
    });

    test('**合法最短形式**的边界值照常解（C2 80 / E0 A0 80 / F0 90 80 80）', () {
      expect(
        devUtf8String(<int>[0xC2, 0x80]),
        '\u0080',
        reason: '2 字节最小合法 = U+0080',
      );
      expect(
        devUtf8String(<int>[0xE0, 0xA0, 0x80]),
        '\u0800',
        reason: '3 字节最小合法 = U+0800',
      );
      expect(
        devUtf8String(<int>[0xF0, 0x90, 0x80, 0x80]),
        '\u{10000}',
        reason: '4 字节最小合法 = U+10000',
      );
    });

    test('首字节 F5..FF 整段非法（编码 > 0x10FFFF 或不是首字节）', () {
      for (final lead in <int>[0xF5, 0xF8, 0xFC, 0xFE, 0xFF]) {
        expect(
          devUtf8String(<int>[lead, 0x80, 0x80, 0x80]),
          isNull,
          reason: '首字节 0x${lead.toRadixString(16)} 不是合法 UTF-8 首字节',
        );
      }
    });

    test('孤立续字节非法（0x80..0xBF 不能当首字节）', () {
      for (final b in <int>[0x80, 0x9F, 0xBF]) {
        expect(devUtf8String(<int>[b]), isNull);
      }
    });

    test('代理区 / 超上界仍拒（既有口径不被本次改动放松）', () {
      // U+D800 的三字节编码（ED A0 80）→ 代理区，必须拒。
      expect(devUtf8String(<int>[0xED, 0xA0, 0x80]), isNull);
      // U+110000 的四字节编码（F4 90 80 80）→ 超 0x10FFFF。
      expect(devUtf8String(<int>[0xF4, 0x90, 0x80, 0x80]), isNull);
    });
  });

  group('C04-4 · devUrlDecode 的权威口径（decodeURIComponent 语义）', () {
    test('%C0%80 → 失败（V8 的 decodeURIComponent 抛 URIError）', () {
      final result = devUrlDecode('%C0%80');
      expect(result['ok'], isFalse, reason: 'overlong 序列不是合法 UTF-8');
      expect(result['err'], devUrlErr);
      expect(result['out'], '');
    });

    test('其他 overlong / 非法序列同样失败', () {
      for (final raw in <String>[
        '%C1%BF', // U+007F 的超长两字节
        '%E0%80%AF', // U+002F 的超长三字节
        '%F0%80%80%AF', // U+002F 的超长四字节
        '%F5%80%80%80', // 首字节越界
        '%ED%A0%80', // 代理区
        '%80', // 孤立续字节
      ]) {
        final result = devUrlDecode(raw);
        expect(result['ok'], isFalse, reason: '「$raw」应失败');
        expect(result['err'], devUrlErr);
      }
    });

    test('合法边界与常规输入照常解（不回退）', () {
      expect(devUrlDecode('%C2%80')['out'], '\u0080');
      expect(devUrlDecode('%E0%A0%80')['out'], '\u0800');
      expect(devUrlDecode('%F0%90%80%80')['out'], '\u{10000}');
      expect(devUrlDecode('%E4%B8%AD%E6%96%87')['out'], '中文');
      expect(devUrlDecode('a%20b')['out'], 'a b');
      expect(devUrlDecode('%ZZ')['ok'], isFalse, reason: '非 hex 仍失败');
    });

    test('Base64 解码同样拒 overlong（复用 devUtf8String）', () {
      // wIA= 解码 = C0 80（U+0000 的超长两字节）。
      final result = devBase64Decode('wIA=');
      expect(
        result['ok'],
        isFalse,
        reason: 'Base64 解出的字节流若含 overlong → 不是合法 UTF-8',
      );
      expect(result['err'], devB64Utf8Err);
    });
  });
}
