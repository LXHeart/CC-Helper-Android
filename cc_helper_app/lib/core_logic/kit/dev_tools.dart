// ============================================================================
// lib/core_logic/kit/dev_tools.dart —— L1 `utils/kit.js` 开发者工具族 + 文本族移植
// ----------------------------------------------------------------------------
// 【范围】§2.2 八族中的 **text 族**（开发者工具 + 文本工具）+ 哈希 / UUID / 进制：
//   · JSON 格式化 · Base64 · URL · 时间戳 · Cron · 颜色
//   · MD5 / SHA-1 / SHA-256 · UUID v4 · 进制转换
//   · 全角半角 · 去重排序 · 字数统计
//
// 【权威】原 JS 实现是权威；本文件逐值对齐（**不一致即移植缺陷**）。
//
// 【关键口径（照搬，不得简化）】
//   · **JSON 报错位置 = V8 自己报的**（只取 `position N`，行列自己算）→ 本文件
//     自带一个 **V8 口径的 JSON 解析器**（错误位置与 V8 逐条对齐）；
//   · **UTF-8 手写**（不用 TextEncoder / btoa）；孤立代理对 → U+FFFD；
//   · **时间一律带显式时区偏移**（不依赖设备默认时区）；
//   · **解析失败一律返回错误码**（E_XXX），**绝不返回半成品**；
//   · **进制转换用十进制数字数组**做算术（**不经过 double** → 任意精度）；
//   · **哈希**：MD5 / SHA-1 / SHA-256 **自己实现**（小程序逻辑层没有 Web Crypto）。
// ============================================================================

import 'dart:convert';
import 'dart:math' as math;

import '../core/core.dart';

// ============================================================================
// 6.1 JSON
// ============================================================================

/// JSON 族错误码。
const String devJsonErr = 'E_JSON';

/// `\u` 转义的 hex 段校验（**C04-4**：只认 4 位纯十六进制，不带符号）。
///
/// ⚠️ 不能只用 `int.tryParse(radix: 16)` —— Dart 的整数解析接受前导 `+`/`-`
///   （`\u+123` / `\u-123` 会静默过），比 V8 宽。
final RegExp _jsonHex4 = RegExp(r'^[0-9a-fA-F]{4}$');

/// 从引擎的报错文案里取 `position N`（**只认数字，不解析文案**）。
int devJsonPos(Object? msg) {
  final m = RegExp(r'position (\d+)')
      .firstMatch(msg == null ? '' : msg.toString());
  return m == null ? -1 : int.parse(m.group(1)!);
}

/// 位置 → 行/列（**1 起**）。位置未知或越界 → `{line: 0, col: 0}`。
Map<String, dynamic> devJsonLineCol(Object? src, Object? pos) {
  final s = src == null ? '' : src.toString();
  final p = pos is num ? pos.toInt() : -1;
  if (!(p >= 0) || p > s.length) {
    return <String, dynamic>{'line': 0, 'col': 0};
  }
  var line = 1;
  var col = 1;
  for (var i = 0; i < p; i++) {
    if (s.codeUnitAt(i) == 0x0A) {
      line++;
      col = 1;
    } else {
      col++;
    }
  }
  return <String, dynamic>{'line': line, 'col': col};
}

/// JSON 格式化 / 压缩（**错误位置与 V8 对齐**）。
Map<String, dynamic> devJsonFormat(Object? text, [Object? opts]) {
  final src = text?.toString() ?? '';
  Object? val;
  try {
    val = _V8Json.parse(src);
  } catch (e) {
    final pos = devJsonPos(e.toString());
    final lc = devJsonLineCol(src, pos);
    return <String, dynamic>{
      'ok': false,
      'err': devJsonErr,
      'out': '',
      'pos': pos,
      'line': lc['line'],
      'col': lc['col'],
    };
  }
  final o = opts is Map ? opts : null;
  final rawSpaces = o != null && o.containsKey('spaces') ? o['spaces'] : null;
  final sp = rawSpaces is num && rawSpaces.isFinite && rawSpaces >= 0
      ? rawSpaces.floor()
      : 2;
  final out = sp == 0 ? _jsJsonStringify(val) : _jsJsonStringifyPretty(val, sp);
  return <String, dynamic>{
    'ok': true,
    'out': out,
    'minified': sp == 0,
    'spaces': sp,
  };
}

/// **V8 口径**的 JSON 解析器（错误位置与 V8 逐条对齐）。
class _V8Json {
  _V8Json(this.src);

  final String src;
  int pos = 0;

  /// 解析入口。
  static Object? parse(String src) {
    final p = _V8Json(src);
    final v = p._value();
    p._ws();
    if (p.pos < src.length) {
      throw _V8JsonError(
        'Unexpected non-whitespace character after JSON at position ${p.pos}',
      );
    }
    return v;
  }

  void _ws() {
    while (pos < src.length) {
      final c = src.codeUnitAt(pos);
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
        pos++;
      } else {
        break;
      }
    }
  }

  Object? _value() {
    _ws();
    if (pos >= src.length) {
      throw const _V8JsonError('Unexpected end of JSON input');
    }
    final c = src[pos];
    switch (c) {
      case '{':
        return _object();
      case '[':
        return _array();
      case '"':
        return _string();
      default:
        if (c == '-' || _isDigit(c)) return _number();
        throw _V8JsonError(_unexpectedToken());
    }
  }

  String _unexpectedToken() {
    if (pos >= src.length) return 'Unexpected end of JSON input';
    final ch = src[pos];
    final snippet = src.length > 30 ? '${src.substring(0, 30)}...' : src;
    return 'Unexpected token \'$ch\', "$snippet" is not valid JSON';
  }

  Map<String, dynamic> _object() {
    final out = <String, dynamic>{};
    pos++; // {
    _ws();
    if (pos >= src.length) {
      throw const _V8JsonError('Unexpected end of JSON input');
    }
    if (src[pos] == '}') {
      pos++;
      return out;
    }
    while (true) {
      _ws();
      if (pos >= src.length) {
        throw const _V8JsonError('Unexpected end of JSON input');
      }
      if (src[pos] != '"') {
        throw _V8JsonError(
          'Expected double-quoted property name in JSON at position $pos',
        );
      }
      final key = _string();
      _ws();
      if (pos >= src.length) {
        throw const _V8JsonError('Unexpected end of JSON input');
      }
      if (src[pos] != ':') {
        throw _V8JsonError(
          'Expected \':\' after property name in JSON at position $pos',
        );
      }
      pos++;
      final value = _value();
      out[key] = value;
      final afterValue = pos;
      _ws();
      if (pos >= src.length) {
        throw _V8JsonError(
          'Expected \',\' or \'}\' after property value in JSON at position $afterValue',
        );
      }
      if (src[pos] == ',') {
        pos++;
        continue;
      }
      if (src[pos] == '}') {
        pos++;
        return out;
      }
      throw _V8JsonError(
        'Expected \',\' or \'}\' after property value in JSON at position $afterValue',
      );
    }
  }

  List<dynamic> _array() {
    final out = <dynamic>[];
    pos++; // [
    _ws();
    if (pos >= src.length) {
      throw const _V8JsonError('Unexpected end of JSON input');
    }
    if (src[pos] == ']') {
      pos++;
      return out;
    }
    while (true) {
      final value = _value();
      out.add(value);
      final afterValue = pos;
      _ws();
      if (pos >= src.length) {
        throw _V8JsonError(
          'Expected \',\' or \']\' after array element in JSON at position $afterValue',
        );
      }
      if (src[pos] == ',') {
        pos++;
        _ws();
        if (pos < src.length && src[pos] == ']') {
          throw _V8JsonError(_unexpectedToken());
        }
        continue;
      }
      if (src[pos] == ']') {
        pos++;
        return out;
      }
      throw _V8JsonError(
        'Expected \',\' or \']\' after array element in JSON at position $afterValue',
      );
    }
  }

  String _string() {
    pos++; // 开引号
    final buf = StringBuffer();
    while (true) {
      if (pos >= src.length) {
        throw _V8JsonError('Unterminated string in JSON at position $pos');
      }
      final c = src.codeUnitAt(pos);
      if (c == 0x22) {
        pos++;
        return buf.toString();
      }
      if (c == 0x5C) {
        pos++;
        if (pos >= src.length) {
          throw _V8JsonError('Unterminated string in JSON at position $pos');
        }
        final e = src[pos];
        switch (e) {
          case '"':
            buf.write('"');
          case '\\':
            buf.write('\\');
          case '/':
            buf.write('/');
          case 'b':
            buf.write('\b');
          case 'f':
            buf.write('\f');
          case 'n':
            buf.write('\n');
          case 'r':
            buf.write('\r');
          case 't':
            buf.write('\t');
          case 'u':
            if (pos + 4 >= src.length) {
              throw _V8JsonError('Bad Unicode escape in JSON at position $pos');
            }
            final hex = src.substring(pos + 1, pos + 5);
            // ⚠️ **C04-4：\u 只认 4 位纯十六进制**（`^[0-9a-fA-F]{4}$`）。
            //   旧实现直接 `int.tryParse(hex, radix: 16)` —— Dart 的整数解析
            //   **接受前导符号**（`\u+123` / `\u-123` 都能过）→ 比 V8 宽：
            //   · `\u+123` V8 直接拒绝（JSON 文法只允许 4 位 hex），我们却解成
            //     0x123 静默接受；
            //   · `\u-123` 解出负数 → `writeCharCode` 抛 RangeError → 被
            //     `devJsonFormat` 的泛 catch 吞掉 → position 丢失（-1/0/0）。
            //   → 先按正则校验再解析，两条畸形输入都归到 V8 同款错误位置。
            if (!_jsonHex4.hasMatch(hex)) {
              throw _V8JsonError('Bad Unicode escape in JSON at position $pos');
            }
            final code = int.parse(hex, radix: 16);
            buf.writeCharCode(code);
            pos += 4;
          default:
            throw _V8JsonError(
              'Bad escaped character in JSON at position $pos',
            );
        }
        pos++;
        continue;
      }
      if (c < 0x20) {
        throw _V8JsonError(
          'Bad control character in string literal in JSON at position $pos',
        );
      }
      buf.writeCharCode(c);
      pos++;
    }
  }

  num _number() {
    final start = pos;
    if (src[pos] == '-') {
      pos++;
      if (pos >= src.length || !_isDigit(src[pos])) {
        throw _V8JsonError(
          'No number after minus sign in JSON at position $pos',
        );
      }
    }
    if (src[pos] == '0') {
      pos++;
      if (pos < src.length && _isDigit(src[pos])) {
        throw _V8JsonError('Unexpected number in JSON at position $pos');
      }
    } else {
      while (pos < src.length && _isDigit(src[pos])) {
        pos++;
      }
    }
    if (pos < src.length && src[pos] == '.') {
      pos++;
      if (pos >= src.length || !_isDigit(src[pos])) {
        throw _V8JsonError(
          'Unterminated fractional number in JSON at position $pos',
        );
      }
      while (pos < src.length && _isDigit(src[pos])) {
        pos++;
      }
    }
    if (pos < src.length && (src[pos] == 'e' || src[pos] == 'E')) {
      pos++;
      if (pos < src.length && (src[pos] == '+' || src[pos] == '-')) pos++;
      if (pos >= src.length || !_isDigit(src[pos])) {
        throw _V8JsonError(
          'Exponent part is missing a number in JSON at position $pos',
        );
      }
      while (pos < src.length && _isDigit(src[pos])) {
        pos++;
      }
    }
    final text = src.substring(start, pos);
    final v = num.tryParse(text);
    if (v == null) {
      throw _V8JsonError('Unexpected number in JSON at position $start');
    }
    return v;
  }
}

/// 是不是 ASCII 数字。
bool _isDigit(String ch) {
  final c = ch.codeUnitAt(0);
  return c >= 0x30 && c <= 0x39;
}

/// V8 口径的 JSON 解析异常（**只带文案**；位置从文案里取）。
class _V8JsonError implements Exception {
  /// 构造异常。
  const _V8JsonError(this.message);

  /// 报错文案（**与 V8 同形** → `position N` 可被取出）。
  final String message;

  @override
  String toString() => message;
}

/// JS `JSON.stringify(value)`（**键序 = 插入序**；非 ASCII 不转义）。
String _jsJsonStringify(Object? value) {
  final buf = StringBuffer();
  _writeJson(buf, value, -1, 0);
  return buf.toString();
}

/// JS `JSON.stringify(value, null, spaces)`。
String _jsJsonStringifyPretty(Object? value, int spaces) {
  final buf = StringBuffer();
  _writeJson(buf, value, spaces, 0);
  return buf.toString();
}

void _writeJson(StringBuffer buf, Object? value, int indent, int depth) {
  if (value == null) {
    buf.write('null');
    return;
  }
  if (value is bool) {
    buf.write(value ? 'true' : 'false');
    return;
  }
  if (value is num) {
    buf.write(_jsNumberToJson(value));
    return;
  }
  if (value is String) {
    buf.write(_jsJsonQuote(value));
    return;
  }
  if (value is List) {
    if (value.isEmpty) {
      buf.write('[]');
      return;
    }
    buf.write('[');
    for (var i = 0; i < value.length; i++) {
      if (i > 0) buf.write(',');
      if (indent >= 0) {
        buf.write('\n');
        buf.write(' ' * (indent * (depth + 1)));
      }
      _writeJson(buf, value[i], indent, depth + 1);
    }
    if (indent >= 0) {
      buf.write('\n');
      buf.write(' ' * (indent * depth));
    }
    buf.write(']');
    return;
  }
  if (value is Map) {
    if (value.isEmpty) {
      buf.write('{}');
      return;
    }
    buf.write('{');
    var first = true;
    value.forEach((Object? k, Object? v) {
      if (!first) buf.write(',');
      first = false;
      if (indent >= 0) {
        buf.write('\n');
        buf.write(' ' * (indent * (depth + 1)));
      }
      buf.write(_jsJsonQuote(k.toString()));
      buf.write(':');
      if (indent >= 0) buf.write(' ');
      _writeJson(buf, v, indent, depth + 1);
    });
    if (indent >= 0) {
      buf.write('\n');
      buf.write(' ' * (indent * depth));
    }
    buf.write('}');
    return;
  }
  buf.write('null');
}

/// JS 数字 → JSON 文本（`6.0` → `6`；非有限 → `null`）。
String _jsNumberToJson(num value) {
  if (value is int) return value.toString();
  if (value.isNaN || value.isInfinite) return 'null';
  if (value == value.roundToDouble() && value.abs() < 1e21) {
    return value.toInt().toString();
  }
  return value.toString();
}

/// JS `JSON.stringify` 的字符串转义（**非 ASCII 不转义**）。
String _jsJsonQuote(String s) {
  final buf = StringBuffer('"');
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    switch (c) {
      case 0x22:
        buf.write(r'\"');
      case 0x5C:
        buf.write(r'\\');
      case 0x08:
        buf.write(r'\b');
      case 0x0C:
        buf.write(r'\f');
      case 0x0A:
        buf.write(r'\n');
      case 0x0D:
        buf.write(r'\r');
      case 0x09:
        buf.write(r'\t');
      default:
        if (c < 0x20) {
          buf.write('\\u${c.toRadixString(16).padLeft(4, '0')}');
        } else {
          buf.writeCharCode(c);
        }
    }
  }
  buf.write('"');
  return buf.toString();
}

// ============================================================================
// 6.2 Base64
// ============================================================================

/// Base64 族错误码（非法字符 / 长度余 1）。
const String devB64Err = 'E_B64';

/// Base64 族错误码（非法 UTF-8）。
const String devB64Utf8Err = 'E_B64_UTF8';

/// Base64 字母表。
const String devB64Alphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

/// 字符串 → UTF-8 字节数组（**孤立代理对按 U+FFFD 处理**）。
List<int> devUtf8Bytes(Object? str) {
  final s = str == null ? '' : str.toString();
  final out = <int>[];
  var i = 0;
  while (i < s.length) {
    var cp = s.codeUnitAt(i);
    if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < s.length) {
      final lo = s.codeUnitAt(i + 1);
      if (lo >= 0xDC00 && lo <= 0xDFFF) {
        cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
        i++;
      }
    }
    if (cp >= 0xD800 && cp <= 0xDFFF) cp = 0xFFFD; // 孤立代理 → 替换字符
    if (cp < 0x80) {
      out.add(cp);
    } else if (cp < 0x800) {
      out
        ..add(0xC0 | (cp >> 6))
        ..add(0x80 | (cp & 0x3F));
    } else if (cp < 0x10000) {
      out
        ..add(0xE0 | (cp >> 12))
        ..add(0x80 | ((cp >> 6) & 0x3F))
        ..add(0x80 | (cp & 0x3F));
    } else {
      out
        ..add(0xF0 | (cp >> 18))
        ..add(0x80 | ((cp >> 12) & 0x3F))
        ..add(0x80 | ((cp >> 6) & 0x3F))
        ..add(0x80 | (cp & 0x3F));
    }
    i++;
  }
  return out;
}

/// UTF-8 字节数组 → 字符串；**非法字节序列返回 null**。
///
/// ⚠️ **C04-4：最短编码（overlong）也要拒**。原实现只查「首字节形状 /
///   续字节 10xxxxxx / ≤0x10FFFF / 非代理区」——**漏了最短编码长度**：
///   `%C0%80`（两字节编码 U+0000）、`%E0%80%AF`（三字节编码 U+002F）这类
///   **超长编码**都能解出字符。权威 `decodeURIComponent` 对它们**报错**
///   （UTF-8 well-formedness 要求最短形式）→ 这里按规范补三档下界：
///   · 2 字节（首字节 C2..DF）→ cp 必须 ≥ 0x80；
///   · 3 字节（首字节 E0..EF）→ cp 必须 ≥ 0x800；
///   · 4 字节（首字节 F0..F4）→ cp 必须 ≥ 0x10000。
///   `C0` / `C1` 两个首字节本身就不该出现（只能编码 < 0x80 的值）→ 直接非法。
///   ⚠️ 首字节按 **UTF-8 合法上界**收窄：`F5..F7` 编码 > 0x10FFFF → 非法
///   （`0xF8+` 本来就被首字节形状挡掉）。
///   ⚠️ **对 Base64 解码也一并生效**（`devBase64Decode` 复用本函数）：JS 侧的
///   同名函数**不查最短编码** → 若将来补金样本，overlong 的 base64 输入会与
///   JS 分歧。口径取舍：**按 UTF-8 规范从严**（overlong 不是合法 UTF-8，
///   解出字符等于把畸形数据当成功）；现有 goldens 无 overlong 输入（已核
///   `kit/devBase64Decode#168~178`），故不影响金样本对比。
String? devUtf8String(List<int> bytes) {
  final out = StringBuffer();
  var i = 0;
  while (i < bytes.length) {
    final b = bytes[i];
    var cp = 0;
    var extra = 0;
    var minCp = 0;
    if (b < 0x80) {
      cp = b;
      extra = 0;
    } else if (b >= 0xC2 && b <= 0xDF) {
      // ⚠️ 收窄：C0 / C1 只能编码 < 0x80 的值（overlong）→ 直接非法。
      cp = b & 0x1F;
      extra = 1;
      minCp = 0x80;
    } else if (b >= 0xE0 && b <= 0xEF) {
      cp = b & 0x0F;
      extra = 2;
      minCp = 0x800;
    } else if (b >= 0xF0 && b <= 0xF4) {
      // ⚠️ 收窄：F5..F7 编码 > 0x10FFFF（下面 cp 上界也会兜住，这里先挡）。
      cp = b & 0x07;
      extra = 3;
      minCp = 0x10000;
    } else {
      return null; // 非法首字节（含 C0 / C1 / F5..FF 与孤立续字节）
    }
    if (i + extra >= bytes.length) return null; // 续字节被截断
    for (var k = 1; k <= extra; k++) {
      final c = bytes[i + k];
      if ((c & 0xC0) != 0x80) return null; // 续字节不是 10xxxxxx
      cp = (cp << 6) | (c & 0x3F);
    }
    if (cp > 0x10FFFF) return null;
    if (cp < minCp) return null; // ⚠️ C04-4：超长编码（非最短形式）→ 非法
    if (cp >= 0xD800 && cp <= 0xDFFF) return null; // UTF-8 不编码代理区
    out.writeCharCode(cp);
    i += extra + 1;
  }
  return out.toString();
}

/// Base64 编码（**UTF-8 安全**）。
Map<String, dynamic> devBase64Encode(Object? text, [Object? opts]) {
  final bytes = devUtf8Bytes(text ?? '');
  final urlSafe = opts is Map && opts['urlSafe'] == true;
  final buf = StringBuffer();
  var i = 0;
  while (i < bytes.length) {
    final b0 = bytes[i];
    final b1 = i + 1 < bytes.length ? bytes[i + 1] : -1;
    final b2 = i + 2 < bytes.length ? bytes[i + 2] : -1;
    final n = (b0 << 16) | ((b1 < 0 ? 0 : b1) << 8) | (b2 < 0 ? 0 : b2);
    buf
      ..write(devB64Alphabet[(n >> 18) & 63])
      ..write(devB64Alphabet[(n >> 12) & 63])
      ..write(b1 < 0 ? '=' : devB64Alphabet[(n >> 6) & 63])
      ..write(b2 < 0 ? '=' : devB64Alphabet[n & 63]);
    i += 3;
  }
  var out = buf.toString();
  if (urlSafe) {
    out = out
        .replaceAll('+', '-')
        .replaceAll('/', '_')
        .replaceFirst(RegExp(r'=+$'), '');
  }
  return <String, dynamic>{'ok': true, 'out': out, 'urlSafe': urlSafe};
}

/// Base64 解码 → 字符串（**接受 URL-safe 与空白**）。
Map<String, dynamic> devBase64Decode(Object? text) {
  var s = text?.toString() ?? '';
  s = s.replaceAll(RegExp(r'\s'), '').replaceAll('-', '+').replaceAll('_', '/');
  s = s.replaceFirst(RegExp(r'=+$'), '');
  if (!RegExp(r'^[A-Za-z0-9+/]*$').hasMatch(s)) {
    return <String, dynamic>{'ok': false, 'err': devB64Err, 'out': ''};
  }
  if (s.length % 4 == 1) {
    return <String, dynamic>{'ok': false, 'err': devB64Err, 'out': ''};
  }
  final bytes = <int>[];
  var i = 0;
  while (i < s.length) {
    final c0 = devB64Alphabet.indexOf(s[i]);
    final c1 = i + 1 < s.length ? devB64Alphabet.indexOf(s[i + 1]) : -1;
    final c2 = i + 2 < s.length ? devB64Alphabet.indexOf(s[i + 2]) : -1;
    final c3 = i + 3 < s.length ? devB64Alphabet.indexOf(s[i + 3]) : -1;
    final n =
        (c0 << 18) | (c1 << 12) | ((c2 < 0 ? 0 : c2) << 6) | (c3 < 0 ? 0 : c3);
    bytes.add((n >> 16) & 255);
    if (c2 >= 0) bytes.add((n >> 8) & 255);
    if (c3 >= 0) bytes.add(n & 255);
    i += 4;
  }
  final out = devUtf8String(bytes);
  if (out == null) {
    return <String, dynamic>{'ok': false, 'err': devB64Utf8Err, 'out': ''};
  }
  return <String, dynamic>{'ok': true, 'out': out};
}

// ============================================================================
// 6.3 URL
// ============================================================================

/// URL 族错误码。
const String devUrlErr = 'E_URL';

/// `encodeURIComponent` 语义（**不转义的字符集照搬**）。
Map<String, dynamic> devUrlEncode(Object? text) {
  final s = text?.toString() ?? '';
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    if (_isUriUnreserved(c)) {
      buf.writeCharCode(c);
      continue;
    }
    if (c >= 0xD800 && c <= 0xDFFF) {
      // ⚠️ 孤立代理 → `encodeURIComponent` 会抛 → 如实报错，不给半截串。
      final ok =
          c <= 0xDBFF &&
          i + 1 < s.length &&
          s.codeUnitAt(i + 1) >= 0xDC00 &&
          s.codeUnitAt(i + 1) <= 0xDFFF;
      if (!ok) {
        return <String, dynamic>{'ok': false, 'err': devUrlErr, 'out': ''};
      }
      final cp =
          0x10000 + ((c - 0xD800) << 10) + (s.codeUnitAt(i + 1) - 0xDC00);
      i++;
      _writeUtf8Percent(buf, cp);
      continue;
    }
    _writeUtf8Percent(buf, c);
  }
  return <String, dynamic>{'ok': true, 'out': buf.toString()};
}

bool _isUriUnreserved(int c) {
  if (c >= 0x41 && c <= 0x5A) return true; // A-Z
  if (c >= 0x61 && c <= 0x7A) return true; // a-z
  if (c >= 0x30 && c <= 0x39) return true; // 0-9
  return c == 0x2D || // -
      c == 0x5F || // _
      c == 0x2E || // .
      c == 0x21 || // !
      c == 0x7E || // ~
      c == 0x2A || // *
      c == 0x27 || // '
      c == 0x28 || // (
      c == 0x29; // )
}

void _writeUtf8Percent(StringBuffer buf, int cp) {
  for (final b in devUtf8Bytes(String.fromCharCode(cp))) {
    buf.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
  }
}

/// `decodeURIComponent` 语义（**非法百分号序列 → 如实报错**）。
Map<String, dynamic> devUrlDecode(Object? text) {
  final s = text?.toString() ?? '';
  final bytes = <int>[];
  var i = 0;
  while (i < s.length) {
    final c = s.codeUnitAt(i);
    if (c == 0x25) {
      // %
      if (i + 2 >= s.length) {
        return <String, dynamic>{'ok': false, 'err': devUrlErr, 'out': ''};
      }
      final hex = s.substring(i + 1, i + 3);
      final v = int.tryParse(hex, radix: 16);
      if (v == null || !RegExp(r'^[0-9a-fA-F]{2}$').hasMatch(hex)) {
        return <String, dynamic>{'ok': false, 'err': devUrlErr, 'out': ''};
      }
      bytes.add(v);
      i += 3;
      continue;
    }
    if (c < 0x80) {
      bytes.add(c);
      i++;
      continue;
    }
    // 非 ASCII 字符：按 UTF-8 编码后再解码（等价于 decodeURIComponent）。
    var cp = c;
    var consumed = 1;
    if (c >= 0xD800 && c <= 0xDBFF && i + 1 < s.length) {
      final lo = s.codeUnitAt(i + 1);
      if (lo >= 0xDC00 && lo <= 0xDFFF) {
        cp = 0x10000 + ((c - 0xD800) << 10) + (lo - 0xDC00);
        consumed = 2;
      }
    }
    bytes.addAll(devUtf8Bytes(String.fromCharCode(cp)));
    i += consumed;
  }
  final out = devUtf8String(bytes);
  if (out == null) {
    return <String, dynamic>{'ok': false, 'err': devUrlErr, 'out': ''};
  }
  return <String, dynamic>{'ok': true, 'out': out};
}

/// 解析 URL 的 query：**保序、保留重复键**；`+` 还原成空格。
Map<String, dynamic> devUrlQuery(Object? url) {
  final s = url == null ? '' : url.toString();
  final hash = s.indexOf('#');
  final noHash = hash >= 0 ? s.substring(0, hash) : s;
  final q = noHash.indexOf('?');
  final path = q >= 0 ? noHash.substring(0, q) : noHash;
  final qs = q >= 0 ? noHash.substring(q + 1) : '';
  final items = <Map<String, dynamic>>[];
  var bad = false;
  if (qs.isNotEmpty) {
    for (final p in qs.split('&')) {
      if (p.isEmpty) continue;
      final eq = p.indexOf('=');
      final rawK = eq < 0 ? p : p.substring(0, eq);
      final rawV = eq < 0 ? '' : p.substring(eq + 1);
      final dk = devUrlDecode(rawK.replaceAll('+', ' '));
      final dv = devUrlDecode(rawV.replaceAll('+', ' '));
      final itemBad = !(dk['ok'] == true && dv['ok'] == true);
      if (itemBad) bad = true;
      items.add(<String, dynamic>{
        'k': dk['ok'] == true ? dk['out'] : rawK,
        'v': dv['ok'] == true ? dv['out'] : rawV,
        'rawK': rawK,
        'rawV': rawV,
        'bad': itemBad,
      });
    }
  }
  return <String, dynamic>{
    'ok': !bad,
    'err': bad ? devUrlErr : '',
    'path': path,
    'items': items,
  };
}

// ============================================================================
// 6.4 时间戳
// ============================================================================

/// 时间戳族错误码。
const String devTsErr = 'E_TS';

/// 时区偏移（分钟）：**显式传参优先**，缺省 = 设备当前偏移。
int _devTzOffset(Object? opts) {
  if (opts is Map) {
    final v = opts['tzOffsetMinutes'];
    if (v is num && v.isFinite) return v.toInt();
  }
  // ⚠️ **符号**：JS 的 `getTimezoneOffset()` = UTC - 本地（UTC+8 → -480），
  //   故 `-getTimezoneOffset()` = 本地 - UTC（+480）；
  //   Dart 的 `timeZoneOffset` **本身就是**「本地 - UTC」（UTC+8 → +8:00）→ **不再取负**。
  return DateTime.now().timeZoneOffset.inMinutes;
}

/// 时间戳 → 毫秒（**位数规则写死**：≤ 10 位按秒，> 10 位按毫秒）。
Map<String, dynamic> devTimestampToMs(Object? input, [Object? opts]) {
  final s = (input == null ? '' : input.toString()).trim();
  if (!RegExp(r'^\d+$').hasMatch(s)) {
    return <String, dynamic>{'ok': false, 'err': devTsErr, 'ms': 0, 'unit': ''};
  }
  var unit = 'ms';
  if (opts is Map && opts['unit'] == 's') {
    unit = 's';
  } else if (opts is Map && opts['unit'] == 'ms') {
    unit = 'ms';
  } else {
    unit = s.length <= 10 ? 's' : 'ms';
  }
  final n = double.tryParse(s);
  if (n == null || !n.isFinite) {
    return <String, dynamic>{
      'ok': false,
      'err': devTsErr,
      'ms': 0,
      'unit': unit,
    };
  }
  return <String, dynamic>{
    'ok': true,
    'ms': n * (unit == 's' ? 1000 : 1),
    'unit': unit,
  };
}

/// 毫秒 → 墙上时间文本（`YYYY-MM-DD HH:mm:ss`），**按给定偏移**。
Map<String, dynamic> devFormatDateTime(Object? ms, [Object? opts]) {
  final tz = _devTzOffset(opts);
  final n = coreJsNumber(ms);
  if (!n.isFinite) {
    return <String, dynamic>{
      'ok': false,
      'err': devTsErr,
      'out': '',
      'tzOffsetMinutes': tz,
    };
  }
  final wall = DateTime.fromMillisecondsSinceEpoch(
    (n + tz * 60000).toInt(),
    isUtc: true,
  );
  String p2(int x) => (x < 10 ? '0' : '') + x.toString();
  String p4(int x) {
    var s = x.toString();
    while (s.length < 4) {
      s = '0$s';
    }
    return s;
  }

  final out =
      '${p4(wall.year)}-${p2(wall.month)}-${p2(wall.day)} '
      '${p2(wall.hour)}:${p2(wall.minute)}:${p2(wall.second)}';
  return <String, dynamic>{'ok': true, 'out': out, 'tzOffsetMinutes': tz};
}

/// 日期时间 → 毫秒（**按给定偏移**解释墙上时间）。
Map<String, dynamic> devDateTimeToMs(Object? input, [Object? opts]) {
  final tz = _devTzOffset(opts);
  final s = (input == null ? '' : input.toString()).trim();
  final m = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2})(?::(\d{2}))?)?$',
  ).firstMatch(s);
  if (m == null) {
    return <String, dynamic>{
      'ok': false,
      'err': devTsErr,
      'ms': 0,
      'tzOffsetMinutes': tz,
    };
  }
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final da = int.parse(m.group(3)!);
  final hh = m.group(4) == null ? 0 : int.parse(m.group(4)!);
  final mi = m.group(5) == null ? 0 : int.parse(m.group(5)!);
  final ss = m.group(6) == null ? 0 : int.parse(m.group(6)!);
  if (mo < 1 || mo > 12 || da < 1 || da > 31 || hh > 23 || mi > 59 || ss > 59) {
    return <String, dynamic>{
      'ok': false,
      'err': devTsErr,
      'ms': 0,
      'tzOffsetMinutes': tz,
    };
  }
  final wall = DateTime.utc(y, mo, da, hh, mi, ss);
  if (wall.year != y || wall.month != mo || wall.day != da) {
    return <String, dynamic>{
      'ok': false,
      'err': devTsErr,
      'ms': 0,
      'tzOffsetMinutes': tz,
    };
  }
  return <String, dynamic>{
    'ok': true,
    'ms': wall.millisecondsSinceEpoch - tz * 60000,
    'tzOffsetMinutes': tz,
  };
}

/// 相对时间（**返回结构化结果，文字由 i18n 渲染**）。
Map<String, dynamic> devRelativeTime(
  Object? ms,
  Object? nowMs, [
  Object? opts,
]) {
  final tz = _devTzOffset(opts);
  final diff = coreJsNumber(ms) - coreJsNumber(nowMs);
  if (!diff.isFinite) {
    return <String, dynamic>{
      'ok': false,
      'err': devTsErr,
      'num': 0,
      'unit': 'now',
      'past': false,
      'diffMs': 0,
    };
  }
  final abs = diff.abs();
  final past = diff < 0;
  if (abs < 60000) {
    return <String, dynamic>{
      'ok': true,
      'num': 0,
      'unit': 'now',
      'past': past,
      'diffMs': diff,
    };
  }
  if (abs < 3600000) {
    return <String, dynamic>{
      'ok': true,
      'num': (abs / 60000).floor(),
      'unit': 'minute',
      'past': past,
      'diffMs': diff,
    };
  }
  if (abs < 86400000) {
    return <String, dynamic>{
      'ok': true,
      'num': (abs / 3600000).floor(),
      'unit': 'hour',
      'past': past,
      'diffMs': diff,
    };
  }
  final a = DateTime.fromMillisecondsSinceEpoch(
    (coreJsNumber(ms) + tz * 60000).toInt(),
    isUtc: true,
  );
  final b = DateTime.fromMillisecondsSinceEpoch(
    (coreJsNumber(nowMs) + tz * 60000).toInt(),
    isUtc: true,
  );
  // ⚠️ **先分出「较早 / 较晚」再算整月差**（两个方向必须对称）。
  final aFirst = a.millisecondsSinceEpoch <= b.millisecondsSinceEpoch;
  final earlier = aFirst ? a : b;
  final later = aFirst ? b : a;
  var months = (later.year - earlier.year) * 12 + (later.month - earlier.month);
  if (later.day < earlier.day) months -= 1;
  if (months < 0) months = -months;
  if (months >= 12) {
    return <String, dynamic>{
      'ok': true,
      'num': (months / 12).floor(),
      'unit': 'year',
      'past': past,
      'diffMs': diff,
    };
  }
  if (months >= 1) {
    return <String, dynamic>{
      'ok': true,
      'num': months,
      'unit': 'month',
      'past': past,
      'diffMs': diff,
    };
  }
  return <String, dynamic>{
    'ok': true,
    'num': (abs / 86400000).floor(),
    'unit': 'day',
    'past': past,
    'diffMs': diff,
  };
}

// ============================================================================
// 6.5 Cron
// ============================================================================

/// Cron 族错误码。
const String devCronErr = 'E_CRON';

/// Cron「4 年内无匹配」错误码。
const String devCronNone = 'E_CRON_NONE';

/// Cron 字段定义（分 / 时 / 日 / 月 / 周）。
const List<Map<String, dynamic>> devCronFields = <Map<String, dynamic>>[
  <String, dynamic>{'name': 'minute', 'min': 0, 'max': 59},
  <String, dynamic>{'name': 'hour', 'min': 0, 'max': 23},
  <String, dynamic>{'name': 'dom', 'min': 1, 'max': 31},
  <String, dynamic>{'name': 'month', 'min': 1, 'max': 12},
  <String, dynamic>{'name': 'dow', 'min': 0, 'max': 7},
];

/// Cron 搜索上限（天）。
const int devCronMaxDays = 366 * 4;

/// 解析一个 cron 字段（合法 → **去重升序**数组；非法 → null）。
List<int>? devCronField(Object? spec, Map<String, dynamic> def) {
  final min = def['min']! as int;
  final max = def['max']! as int;
  final out = <int>[];
  for (final part in spec.toString().split(',')) {
    if (part.isEmpty) return null;
    var body = part;
    var step = 1;
    final slash = part.indexOf('/');
    if (slash >= 0) {
      body = part.substring(0, slash);
      final st = part.substring(slash + 1);
      if (!RegExp(r'^\d+$').hasMatch(st)) return null;
      step = int.parse(st);
      if (step < 1) return null;
    }
    int lo;
    int hi;
    if (body == '*') {
      lo = min;
      hi = max;
    } else {
      final dash = body.indexOf('-');
      if (dash > 0) {
        final a = body.substring(0, dash);
        final b = body.substring(dash + 1);
        if (!RegExp(r'^\d+$').hasMatch(a) || !RegExp(r'^\d+$').hasMatch(b)) {
          return null;
        }
        lo = int.parse(a);
        hi = int.parse(b);
      } else {
        if (!RegExp(r'^\d+$').hasMatch(body)) return null;
        lo = int.parse(body);
        hi = slash >= 0 ? max : lo;
      }
    }
    if (lo < min || hi > max || lo > hi) return null;
    for (var v = lo; v <= hi; v += step) {
      out.add(v);
    }
  }
  return out;
}

/// 解析 5 段 cron 表达式（分 时 日 月 周）。
Map<String, dynamic> devCronParse(Object? expr) {
  final s = (expr == null ? '' : expr.toString()).trim();
  if (s.isEmpty) {
    return <String, dynamic>{'ok': false, 'err': devCronErr, 'field': -1};
  }
  final parts = s.split(RegExp(r'\s+'));
  if (parts.length != 5) {
    return <String, dynamic>{'ok': false, 'err': devCronErr, 'field': -1};
  }
  final sets = <List<int>>[];
  for (var i = 0; i < 5; i++) {
    var arr = devCronField(parts[i], devCronFields[i]);
    if (arr == null) {
      return <String, dynamic>{'ok': false, 'err': devCronErr, 'field': i};
    }
    if (i == 4) {
      arr = arr.map((int v) => v == 7 ? 0 : v).toList();
    }
    final uniq = <int>[];
    for (final v in arr) {
      if (!uniq.contains(v)) uniq.add(v);
    }
    uniq.sort();
    sets.add(uniq);
  }
  return <String, dynamic>{
    'ok': true,
    'sets': sets,
    'expr': s,
    'domRestricted': parts[2] != '*',
    'dowRestricted': parts[4] != '*',
  };
}

/// 下次 N 次运行时间（毫秒时间戳数组）。
Map<String, dynamic> devCronNext(
  Object? expr,
  Object? fromMs,
  Object? n, [
  Object? opts,
]) {
  final p = devCronParse(expr);
  if (p['ok'] != true) {
    return <String, dynamic>{
      'ok': false,
      'err': devCronErr,
      'field': p['field'],
      'times': <dynamic>[],
    };
  }
  final tz = _devTzOffset(opts);
  final wantNum = coreJsNumber(n);
  final want = math.max(1, math.min(10, (wantNum == 0 ? 1 : wantNum.floor())));
  final from = coreJsNumber(fromMs);
  if (!from.isFinite) {
    return <String, dynamic>{
      'ok': false,
      'err': devCronErr,
      'field': -1,
      'times': <dynamic>[],
    };
  }
  final sets = (p['sets']! as List).cast<List<int>>();
  final minuteSet = <int, bool>{};
  final hourSet = <int, bool>{};
  final monthSet = <int, bool>{};
  final domSet = <int, bool>{};
  final dowSet = <int, bool>{};
  for (final v in sets[0]) {
    minuteSet[v] = true;
  }
  for (final v in sets[1]) {
    hourSet[v] = true;
  }
  for (final v in sets[2]) {
    domSet[v] = true;
  }
  for (final v in sets[3]) {
    monthSet[v] = true;
  }
  for (final v in sets[4]) {
    dowSet[v] = true;
  }
  final times = <int>[];
  final wallFrom = from + tz * 60000;
  final wallMin = (wallFrom / 60000).floor() * 60000 + 60000;
  final startDay = (wallMin / 86400000).floor() * 86400000;
  for (var d = 0; d < devCronMaxDays && times.length < want; d++) {
    final dayBase = startDay + d * 86400000;
    final dd = DateTime.fromMillisecondsSinceEpoch(
      dayBase.toInt(),
      isUtc: true,
    );
    if (!monthSet.containsKey(dd.month)) continue;
    final domOk = p['domRestricted'] == true
        ? domSet.containsKey(dd.day)
        : true;
    final dowOk = p['dowRestricted'] == true
        ? dowSet.containsKey(dd.weekday % 7)
        : true;
    // ⚠️ 标准 cron 语义：两者**都**被限定 → 取「或」。
    final dayOk = (p['domRestricted'] == true && p['dowRestricted'] == true)
        ? (domOk || dowOk)
        : (domOk && dowOk);
    if (!dayOk) continue;
    for (var hi = 0; hi < 24 && times.length < want; hi++) {
      if (!hourSet.containsKey(hi)) continue;
      for (var mi = 0; mi < 60 && times.length < want; mi++) {
        if (!minuteSet.containsKey(mi)) continue;
        final wallMs = dayBase + hi * 3600000 + mi * 60000;
        if (wallMs < wallMin) continue;
        final utcMs = wallMs - tz * 60000;
        if (utcMs <= from) continue;
        times.add(utcMs);
      }
    }
  }
  if (times.isEmpty) {
    return <String, dynamic>{
      'ok': false,
      'err': devCronNone,
      'field': -1,
      'times': <dynamic>[],
    };
  }
  return <String, dynamic>{
    'ok': true,
    'times': times,
    'tzOffsetMinutes': tz,
    'expr': p['expr'],
  };
}

// ============================================================================
// 6.6 颜色
// ============================================================================

/// 颜色族错误码。
const String devColorErr = 'E_COLOR';

/// RGB(0–255) → `#RRGGBB`（大写）。
String devRgbToHex(Object? r, Object? g, Object? b) {
  String p2(Object? x) {
    final v = coreJsNumber(x);
    final clamped = v < 0 ? 0 : (v > 255 ? 255 : v);
    final s = clamped.toInt().toRadixString(16).toUpperCase();
    return (s.length < 2 ? '0' : '') + s;
  }

  return '#${p2(r)}${p2(g)}${p2(b)}';
}

/// RGB → HSL（`h` 0–360，`s`/`l` 0–100）。
List<int> devRgbToHsl(Object? r, Object? g, Object? b) {
  final R = coreJsNumber(r) / 255;
  final G = coreJsNumber(g) / 255;
  final B = coreJsNumber(b) / 255;
  final max = math.max(R, math.max(G, B));
  final min = math.min(R, math.min(G, B));
  final l = (max + min) / 2;
  var h = 0.0;
  var s = 0.0;
  if (max != min) {
    final d = max - min;
    s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
    if (max == R) {
      h = (G - B) / d + (G < B ? 6 : 0);
    } else if (max == G) {
      h = (B - R) / d + 2;
    } else {
      h = (R - G) / d + 4;
    }
    h *= 60;
  }
  return <int>[coreJsRound(h), coreJsRound(s * 100), coreJsRound(l * 100)];
}

/// HSL → RGB（0–255 取整）。
List<int> devHslToRgb(Object? h, Object? s, Object? l) {
  final H = ((coreJsNumber(h) % 360) + 360) % 360;
  final S = math.max(0, math.min(100, coreJsNumber(s))) / 100;
  final L = math.max(0, math.min(100, coreJsNumber(l))) / 100;
  final c = (1 - (2 * L - 1).abs()) * S;
  final x = c * (1 - ((H / 60) % 2 - 1).abs());
  final m = L - c / 2;
  List<double> rgb;
  if (H < 60) {
    rgb = <double>[c, x, 0];
  } else if (H < 120) {
    rgb = <double>[x, c, 0];
  } else if (H < 180) {
    rgb = <double>[0, c, x];
  } else if (H < 240) {
    rgb = <double>[0, x, c];
  } else if (H < 300) {
    rgb = <double>[x, 0, c];
  } else {
    rgb = <double>[c, 0, x];
  }
  return <int>[
    coreJsRound((rgb[0] + m) * 255),
    coreJsRound((rgb[1] + m) * 255),
    coreJsRound((rgb[2] + m) * 255),
  ];
}

/// 解析颜色字面量 → HEX / RGB / HSL。
Map<String, dynamic> devColorParse(Object? input) {
  final s = (input == null ? '' : input.toString()).trim();
  Map<String, dynamic> fail() => <String, dynamic>{
    'ok': false,
    'err': devColorErr,
    'hex': '',
    'rgb': null,
    'hsl': null,
  };

  if (s.isEmpty) return fail();
  String? hex;
  final h = RegExp(r'^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$').firstMatch(s);
  if (h != null) {
    final t = h.group(1)!;
    hex = t.length == 3 ? '#${t[0]}${t[0]}${t[1]}${t[1]}${t[2]}${t[2]}' : '#$t';
  } else {
    final rgb = RegExp(
      r'^rgb\s*\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*\)$',
      caseSensitive: false,
    ).firstMatch(s);
    final hsl = RegExp(
      r'^hsl\s*\(\s*(-?\d{1,3})\s*,\s*(\d{1,3})%\s*,\s*(\d{1,3})%\s*\)$',
      caseSensitive: false,
    ).firstMatch(s);
    if (rgb != null) {
      final r = int.parse(rgb.group(1)!);
      final g = int.parse(rgb.group(2)!);
      final b = int.parse(rgb.group(3)!);
      if (r > 255 || g > 255 || b > 255) return fail();
      hex = devRgbToHex(r, g, b);
    } else if (hsl != null) {
      final hh = int.parse(hsl.group(1)!);
      final ss = int.parse(hsl.group(2)!);
      final ll = int.parse(hsl.group(3)!);
      if (ss > 100 || ll > 100) return fail();
      final rgb2 = devHslToRgb(hh, ss, ll);
      hex = devRgbToHex(rgb2[0], rgb2[1], rgb2[2]);
    } else {
      return fail();
    }
  }
  final rgb3 = _devHexToRgb(hex);
  if (rgb3 == null) return fail();
  return <String, dynamic>{
    'ok': true,
    'hex': hex.toUpperCase(),
    'rgb': rgb3,
    'hsl': devRgbToHsl(rgb3[0], rgb3[1], rgb3[2]),
  };
}

/// `#RRGGBB` → `[r, g, b]`（非法 → null）。
List<int>? _devHexToRgb(String? hex) {
  if (hex == null) return null;
  final h = hex.replaceFirst('#', '');
  if (h.length != 6) return null;
  final r = int.tryParse(h.substring(0, 2), radix: 16);
  final g = int.tryParse(h.substring(2, 4), radix: 16);
  final b = int.tryParse(h.substring(4, 6), radix: 16);
  if (r == null || g == null || b == null) return null;
  return <int>[r, g, b];
}

/// 对角色（色相 + 180°）。
Map<String, dynamic> devColorComplement(Object? input) {
  final c = devColorParse(input);
  if (c['ok'] != true) {
    return <String, dynamic>{
      'ok': false,
      'err': devColorErr,
      'hex': '',
      'rgb': null,
      'hsl': null,
    };
  }
  final hsl = (c['hsl']! as List).cast<int>();
  final h = (hsl[0] + 180) % 360;
  final rgb2 = devHslToRgb(h, hsl[1], hsl[2]);
  return <String, dynamic>{
    'ok': true,
    'hex': devRgbToHex(rgb2[0], rgb2[1], rgb2[2]),
    'rgb': rgb2,
    'hsl': devRgbToHsl(rgb2[0], rgb2[1], rgb2[2]),
  };
}

// ============================================================================
// 6.9 哈希族 / UUID v4 / 进制转换
// ============================================================================

/// 支持的哈希算法（**顺序即界面展示顺序**）。
const List<String> devHashAlgs = <String>['md5', 'sha1', 'sha256'];

/// 哈希族错误码。
const String devHashErr = 'E_HASH_ALG';

/// 十六进制数字表（小写）。
const String _hexLower = '0123456789abcdef';

/// 32 位循环左移。
int _devRotl32(int x, int n) => ((x << n) | (x >> (32 - n))) & 0xFFFFFFFF;

/// 32 位循环右移。
int _devRotr32(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xFFFFFFFF;

/// 字节数组 → 小写十六进制。
String devBytesToHex(List<int> bytes) {
  final buf = StringBuffer();
  for (final b in bytes) {
    final v = b & 255;
    buf
      ..write(_hexLower[v >> 4])
      ..write(_hexLower[v & 15]);
  }
  return buf.toString();
}

/// Merkle–Damgård 填充（`0x80` + 零 + **64 位原长**）。
List<int> _devHashPad(List<int> bytes, bool bigEndianLen) {
  final len = bytes.length;
  final lo = (len << 3) & 0xFFFFFFFF;
  final hi = (len ~/ 536870912) & 0xFFFFFFFF;
  final zeros = (56 - ((len + 1) % 64) + 64) % 64;
  final out = List<int>.from(bytes)..add(0x80);
  for (var i = 0; i < zeros; i++) {
    out.add(0);
  }
  if (bigEndianLen) {
    out
      ..add((hi >> 24) & 255)
      ..add((hi >> 16) & 255)
      ..add((hi >> 8) & 255)
      ..add(hi & 255)
      ..add((lo >> 24) & 255)
      ..add((lo >> 16) & 255)
      ..add((lo >> 8) & 255)
      ..add(lo & 255);
  } else {
    out
      ..add(lo & 255)
      ..add((lo >> 8) & 255)
      ..add((lo >> 16) & 255)
      ..add((lo >> 24) & 255)
      ..add(hi & 255)
      ..add((hi >> 8) & 255)
      ..add((hi >> 16) & 255)
      ..add((hi >> 24) & 255);
  }
  return out;
}

/// MD5 的 T 表（RFC 1321 §3）。
const List<int> _md5T = <int>[
  0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, //
  0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
  0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
  0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
  0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
  0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
  0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
  0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
  0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
  0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
  0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
  0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
  0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
  0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
  0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
  0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
];

/// MD5 每步的循环左移位数（RFC 1321 §3）。
const List<int> _md5S = <int>[
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, //
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];

/// SHA-256 的 64 个 K 常数（RFC 6234 §6.1）。
const List<int> _sha256K = <int>[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, //
  0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
  0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
  0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
  0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
  0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

/// 32 位字数组 → 字节数组（**小端**，MD5 用）。
List<int> _devWordsToBytesLE(List<int> words) {
  final out = <int>[];
  for (final w in words) {
    final v = w & 0xFFFFFFFF;
    out
      ..add(v & 255)
      ..add((v >> 8) & 255)
      ..add((v >> 16) & 255)
      ..add((v >> 24) & 255);
  }
  return out;
}

/// 32 位字数组 → 字节数组（**大端**，SHA-1 / SHA-256 用）。
List<int> _devWordsToBytesBE(List<int> words) {
  final out = <int>[];
  for (final w in words) {
    final v = w & 0xFFFFFFFF;
    out
      ..add((v >> 24) & 255)
      ..add((v >> 16) & 255)
      ..add((v >> 8) & 255)
      ..add(v & 255);
  }
  return out;
}

/// MD5（RFC 1321 §3）→ 16 字节。
List<int> devMd5Bytes(List<int> input) {
  final msg = _devHashPad(input, false);
  var a0 = 0x67452301;
  var b0 = 0xefcdab89;
  var c0 = 0x98badcfe;
  var d0 = 0x10325476;
  for (var off = 0; off < msg.length; off += 64) {
    final m = <int>[];
    for (var i = 0; i < 16; i++) {
      final j = off + i * 4;
      m.add(
        (msg[j] | (msg[j + 1] << 8) | (msg[j + 2] << 16) | (msg[j + 3] << 24)) &
            0xFFFFFFFF,
      );
    }
    var a = a0;
    var b = b0;
    var c = c0;
    var d = d0;
    for (var i = 0; i < 64; i++) {
      int f;
      int g;
      if (i < 16) {
        f = (b & c) | (~b & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | (~d & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | ~d);
        g = (7 * i) % 16;
      }
      final t = (f + a + _md5T[i] + m[g]) & 0xFFFFFFFF;
      a = d;
      d = c;
      c = b;
      b = (b + _devRotl32(t, _md5S[i])) & 0xFFFFFFFF;
    }
    a0 = (a0 + a) & 0xFFFFFFFF;
    b0 = (b0 + b) & 0xFFFFFFFF;
    c0 = (c0 + c) & 0xFFFFFFFF;
    d0 = (d0 + d) & 0xFFFFFFFF;
  }
  return _devWordsToBytesLE(<int>[a0, b0, c0, d0]);
}

/// SHA-1（RFC 3174 §6.1）→ 20 字节。
List<int> devSha1Bytes(List<int> input) {
  final msg = _devHashPad(input, true);
  var h0 = 0x67452301;
  var h1 = 0xefcdab89;
  var h2 = 0x98badcfe;
  var h3 = 0x10325476;
  var h4 = 0xc3d2e1f0;
  for (var off = 0; off < msg.length; off += 64) {
    final w = <int>[];
    for (var i = 0; i < 16; i++) {
      final j = off + i * 4;
      w.add(
        ((msg[j] << 24) | (msg[j + 1] << 16) | (msg[j + 2] << 8) | msg[j + 3]) &
            0xFFFFFFFF,
      );
    }
    for (var i = 16; i < 80; i++) {
      w.add(_devRotl32(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1));
    }
    var a = h0;
    var b = h1;
    var c = h2;
    var d = h3;
    var e = h4;
    for (var i = 0; i < 80; i++) {
      int f;
      int k;
      if (i < 20) {
        f = (b & c) | (~b & d);
        k = 0x5a827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ed9eba1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8f1bbcdc;
      } else {
        f = b ^ c ^ d;
        k = 0xca62c1d6;
      }
      final t = (_devRotl32(a, 5) + f + e + k + w[i]) & 0xFFFFFFFF;
      e = d;
      d = c;
      c = _devRotl32(b, 30);
      b = a;
      a = t;
    }
    h0 = (h0 + a) & 0xFFFFFFFF;
    h1 = (h1 + b) & 0xFFFFFFFF;
    h2 = (h2 + c) & 0xFFFFFFFF;
    h3 = (h3 + d) & 0xFFFFFFFF;
    h4 = (h4 + e) & 0xFFFFFFFF;
  }
  return _devWordsToBytesBE(<int>[h0, h1, h2, h3, h4]);
}

/// SHA-256（RFC 6234 §6.2）→ 32 字节。
List<int> devSha256Bytes(List<int> input) {
  final msg = _devHashPad(input, true);
  var h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, //
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  for (var off = 0; off < msg.length; off += 64) {
    final w = <int>[];
    for (var i = 0; i < 16; i++) {
      final j = off + i * 4;
      w.add(
        ((msg[j] << 24) | (msg[j + 1] << 16) | (msg[j + 2] << 8) | msg[j + 3]) &
            0xFFFFFFFF,
      );
    }
    for (var i = 16; i < 64; i++) {
      final x = w[i - 15];
      final y = w[i - 2];
      final s0 = (_devRotr32(x, 7) ^ _devRotr32(x, 18) ^ (x >> 3)) & 0xFFFFFFFF;
      final s1 =
          (_devRotr32(y, 17) ^ _devRotr32(y, 19) ^ (y >> 10)) & 0xFFFFFFFF;
      w.add((s1 + w[i - 7] + s0 + w[i - 16]) & 0xFFFFFFFF);
    }
    var a = h[0];
    var b = h[1];
    var c = h[2];
    var d = h[3];
    var e = h[4];
    var f = h[5];
    var g = h[6];
    var hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 =
          (_devRotr32(e, 6) ^ _devRotr32(e, 11) ^ _devRotr32(e, 25)) &
          0xFFFFFFFF;
      final ch = ((e & f) ^ (~e & g)) & 0xFFFFFFFF;
      final t1 = (hh + s1 + ch + _sha256K[i] + w[i]) & 0xFFFFFFFF;
      final s0 =
          (_devRotr32(a, 2) ^ _devRotr32(a, 13) ^ _devRotr32(a, 22)) &
          0xFFFFFFFF;
      final mj = ((a & b) ^ (a & c) ^ (b & c)) & 0xFFFFFFFF;
      final t2 = (s0 + mj) & 0xFFFFFFFF;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & 0xFFFFFFFF;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xFFFFFFFF;
    }
    h = <int>[
      (h[0] + a) & 0xFFFFFFFF,
      (h[1] + b) & 0xFFFFFFFF,
      (h[2] + c) & 0xFFFFFFFF,
      (h[3] + d) & 0xFFFFFFFF,
      (h[4] + e) & 0xFFFFFFFF,
      (h[5] + f) & 0xFFFFFFFF,
      (h[6] + g) & 0xFFFFFFFF,
      (h[7] + hh) & 0xFFFFFFFF,
    ];
  }
  return _devWordsToBytesBE(h);
}

/// 哈希：文本 → 摘要（**HEX 小写**）。
Map<String, dynamic> devHash(Object? text, Object? alg) {
  final a = (alg == null ? '' : alg.toString()).toLowerCase();
  if (!devHashAlgs.contains(a)) {
    return <String, dynamic>{
      'ok': false,
      'err': devHashErr,
      'alg': a,
      'hex': '',
      'bytes': 0,
    };
  }
  final bytes = devUtf8Bytes(text ?? '');
  late final List<int> digest;
  if (a == 'md5') {
    digest = devMd5Bytes(bytes);
  } else if (a == 'sha1') {
    digest = devSha1Bytes(bytes);
  } else {
    digest = devSha256Bytes(bytes);
  }
  return <String, dynamic>{
    'ok': true,
    'alg': a,
    'hex': devBytesToHex(digest),
    'bytes': bytes.length,
    'digest': digest,
  };
}

/// 三个算法一次算完。
Map<String, dynamic> devHashAll(Object? text) {
  final bytes = devUtf8Bytes(text ?? '');
  return <String, dynamic>{
    'bytes': bytes.length,
    'md5': devBytesToHex(devMd5Bytes(bytes)),
    'sha1': devBytesToHex(devSha1Bytes(bytes)),
    'sha256': devBytesToHex(devSha256Bytes(bytes)),
  };
}

/// UUID 族错误码。
const String devUuidErr = 'E_UUID';

/// UUID v4：16 字节随机 → `8-4-4-4-12`（RFC 9562 §5.4）。
Map<String, dynamic> devUuidV4(Object? bytes) {
  if (bytes is! List || bytes.length != 16) {
    return <String, dynamic>{'ok': false, 'err': devUuidErr, 'uuid': ''};
  }
  final b = <int>[];
  for (final raw in bytes) {
    if (raw is! num ||
        !raw.isFinite ||
        raw.floor() != raw ||
        raw < 0 ||
        raw > 255) {
      return <String, dynamic>{'ok': false, 'err': devUuidErr, 'uuid': ''};
    }
    b.add(raw.toInt());
  }
  b[6] = (b[6] & 0x0f) | 0x40; // version = 4
  b[8] = (b[8] & 0x3f) | 0x80; // variant = 10xx
  final hex = devBytesToHex(b);
  return <String, dynamic>{
    'ok': true,
    'uuid':
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20, 32)}',
    'version': 4,
    'variant': '10',
  };
}

/// 校验一个字符串**结构上**是不是 UUID v4。
bool devUuidIsV4(Object? str) {
  final t = (str == null ? '' : str.toString()).trim().toLowerCase();
  if (!RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
      .hasMatch(t)) {
    return false;
  }
  if (t[14] != '4') return false; // 版本位
  if (!'89ab'.contains(t[19])) return false; // 变体位必须是 10xx
  return true;
}

/// 支持的进制（**顺序 = 界面展示顺序**）。
const List<int> devRadixBases = <int>[2, 8, 10, 16, 32, 36];

/// 进制族错误码。
const String devRadixErr = 'E_RADIX';

/// 输入字符数上限。
const int devRadixMaxInput = 512;

/// 中间十进制数字数组的位数上限。
const int devRadixMaxDec = 1024;

/// 输出位数上限。
const int devRadixMaxOut = 4096;

/// 大于 10 的进制用字母表示（大写）。
const String _radixAlphabet = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

/// 一个字符在给定进制下的数值；非法 → -1。
int _devRadixDigitValue(String ch, int base) {
  var v = -1;
  final c = ch.codeUnitAt(0);
  if (c >= 0x30 && c <= 0x39) {
    v = c - 48;
  } else if (c >= 0x41 && c <= 0x5A) {
    v = c - 55;
  } else if (c >= 0x61 && c <= 0x7A) {
    v = c - 87;
  }
  return (v >= 0 && v < base) ? v : -1;
}

/// 十进制数字数组（**低位在前**）去掉**高位**的 0。
List<int> _devDecTrim(List<int> d) {
  var n = d.length;
  while (n > 1 && d[n - 1] == 0) {
    n--;
  }
  return d.sublist(0, n);
}

/// 十进制数字数组 × 小整数 `m`，再加 `a`。
List<int> _devDecMulAdd(List<int> d, int m, int a) {
  final out = <int>[];
  var carry = a;
  for (final digit in d) {
    final v = digit * m + carry;
    out.add(v % 10);
    carry = v ~/ 10;
  }
  while (carry > 0) {
    out.add(carry % 10);
    carry = carry ~/ 10;
  }
  return out;
}

/// 十进制数字数组 ÷ 小整数 `dv` → `{q, r}`。
Map<String, dynamic> _devDecDivSmall(List<int> d, int dv) {
  final out = <int>[];
  var rem = 0;
  for (var i = d.length - 1; i >= 0; i--) {
    final cur = rem * 10 + d[i];
    out.add(cur ~/ dv);
    rem = cur % dv;
  }
  return <String, dynamic>{'q': _devDecTrim(out.reversed.toList()), 'r': rem};
}

/// 字符串（`base` 进制）→ `{digits, neg}`；非法 → null。
Map<String, dynamic>? _devRadixParse(String str, int base) {
  var s = str.replaceAll(RegExp(r'\s'), '');
  if (s.isEmpty) return null;
  var neg = false;
  if (s.startsWith('-')) {
    neg = true;
    s = s.substring(1);
  } else if (s.startsWith('+')) {
    s = s.substring(1);
  }
  if (base == 16 && (s.startsWith('0x') || s.startsWith('0X'))) {
    s = s.substring(2);
  } else if (base == 2 && (s.startsWith('0b') || s.startsWith('0B'))) {
    s = s.substring(2);
  } else if (base == 8 && (s.startsWith('0o') || s.startsWith('0O'))) {
    s = s.substring(2);
  }
  if (s.isEmpty) return null;
  if (s.length > devRadixMaxInput) return null;
  var d = <int>[0];
  for (var i = 0; i < s.length; i++) {
    final v = _devRadixDigitValue(s[i], base);
    if (v < 0) return null;
    d = _devDecMulAdd(d, base, v);
    if (d.length > devRadixMaxDec) return null;
  }
  return <String, dynamic>{'digits': _devDecTrim(d), 'neg': neg};
}

/// 十进制数字数组 → `base` 进制字符串（不含符号）；位数超限 → null。
String? _devRadixFormat(List<int> digits, int base) {
  if (digits.length == 1 && digits[0] == 0) return '0';
  final out = <String>[];
  var d = digits;
  while (true) {
    final r = _devDecDivSmall(d, base);
    out.add(_radixAlphabet[r['r']! as int]);
    d = (r['q']! as List).cast<int>();
    if (d.length == 1 && d[0] == 0) break;
    if (out.length > devRadixMaxOut) return null;
  }
  return out.reversed.join();
}

/// 进制转换：字符串（`fromBase` 进制）→ **全部支持进制**的表示。
Map<String, dynamic> devRadixConvert(Object? text, Object? fromBase) {
  final base = coreJsNumber(fromBase);
  if (!devRadixBases.contains(base.toInt())) {
    return <String, dynamic>{
      'ok': false,
      'err': devRadixErr,
      'list': <dynamic>[],
    };
  }
  final b = base.toInt();
  final parsed = _devRadixParse(text?.toString() ?? '', b);
  if (parsed == null) {
    return <String, dynamic>{
      'ok': false,
      'err': devRadixErr,
      'list': <dynamic>[],
    };
  }
  final digits = (parsed['digits']! as List).cast<int>();
  final neg = parsed['neg']! as bool;
  final isZero = digits.length == 1 && digits[0] == 0;
  final list = <Map<String, dynamic>>[];
  for (var i = 0; i < devRadixBases.length; i++) {
    final target = devRadixBases[i];
    final s = _devRadixFormat(digits, target);
    if (s == null) {
      return <String, dynamic>{
        'ok': false,
        'err': devRadixErr,
        'list': <dynamic>[],
      };
    }
    list.add(<String, dynamic>{
      'base': target,
      'idx': i,
      'value': (neg && !isZero) ? '-$s' : s,
    });
  }
  return <String, dynamic>{
    'ok': true,
    'from': b,
    'negative': neg,
    'digits': digits.length,
    'list': list,
  };
}

/// 进制转换（只取一个目标进制）。
Map<String, dynamic> devRadixConvertTo(
  Object? text,
  Object? fromBase,
  Object? toBase,
) {
  final r = devRadixConvert(text, fromBase);
  if (r['ok'] != true) {
    return <String, dynamic>{'ok': false, 'err': devRadixErr, 'value': ''};
  }
  final t = coreJsNumber(toBase);
  final list = (r['list']! as List).cast<Map<String, dynamic>>();
  for (final item in list) {
    if (item['base'] == t) {
      return <String, dynamic>{'ok': true, 'value': item['value']};
    }
  }
  return <String, dynamic>{'ok': false, 'err': devRadixErr, 'value': ''};
}

// ============================================================================
// 6.10 文本工具族（全角半角 · 去重排序 · 字数统计）
// ============================================================================

/// 文本族错误码（输入太长）。
const String devTextErr = 'E_TEXT';

/// 输入上限（UTF-16 码元数）。
const int devTextMaxInput = 100000;

/// 全角/半角偏移量（U+FF01–U+FF5E ↔ U+0021–U+007E）。
const int devFullOffset = 0xFEE0;

/// 全角区起点。
const int devFullStart = 0xFF01;

/// 全角区终点。
const int devFullEnd = 0xFF5E;

/// 半角区起点。
const int devHalfStart = 0x0021;

/// 半角区终点。
const int devHalfEnd = 0x007E;

/// 表意空格。
const int devIdeoSpace = 0x3000;

/// 半角空格。
const int devAsciiSpace = 0x0020;

/// 全角半角的两个方向（**下标 = 方向语义**）。
const List<String> devFwDirs = <String>['toHalf', 'toFull'];

/// 空白码位集合（= JavaScript `\s` 的全集）。
const List<int> devWsCp = <int>[
  0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680, //
  0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007,
  0x2008, 0x2009, 0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF,
];

/// 汉字（**CJK 表意文字**）码位区间（12 段 · Unicode `PropList-18.0.0.txt`）。
const List<List<int>> devHanRanges = <List<int>>[
  <int>[0x3400, 0x4DBF],
  <int>[0x4E00, 0x9FFF],
  <int>[0xF900, 0xFA6D],
  <int>[0xFA70, 0xFAD9],
  <int>[0x20000, 0x2A6DF],
  <int>[0x2A700, 0x2B81E],
  <int>[0x2B820, 0x2CEAD],
  <int>[0x2CEB0, 0x2EBE0],
  <int>[0x2EBF0, 0x2EE5D],
  <int>[0x2F800, 0x2FA1D],
  <int>[0x30000, 0x3134A],
  <int>[0x31350, 0x33479],
];

/// 字符串 → **码位数组**（一个 Unicode 码位一个数）。
List<int> devCodePoints(Object? s) {
  final str = s == null ? '' : s.toString();
  final out = <int>[];
  var i = 0;
  while (i < str.length) {
    var cp = str.codeUnitAt(i);
    if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < str.length) {
      final lo = str.codeUnitAt(i + 1);
      if (lo >= 0xDC00 && lo <= 0xDFFF) {
        cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
        i++;
      }
    }
    out.add(cp);
    i++;
  }
  return out;
}

/// 码位 → 字符串（孤立代理对也能原样还原）。
String devCpToStr(int cp) {
  if (cp <= 0xFFFF) return String.fromCharCode(cp);
  final v = cp - 0x10000;
  return String.fromCharCodes(<int>[0xD800 + (v >> 10), 0xDC00 + (v & 0x3FF)]);
}

/// **码位序**比较两个码位数组。
int devCmpCodePoints(List<int> a, List<int> b) {
  final n = a.length < b.length ? a.length : b.length;
  for (var i = 0; i < n; i++) {
    if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
  }
  if (a.length == b.length) return 0;
  return a.length < b.length ? -1 : 1;
}

/// 码位是不是空白。
bool devIsWsCp(int cp) => devWsCp.contains(cp);

/// 去首尾空白（用 [devWsCp] 那套码位）。
String devTrimWs(Object? s) {
  final cps = devCodePoints(s);
  var a = 0;
  var b = cps.length;
  while (a < b && devIsWsCp(cps[a])) {
    a++;
  }
  while (b > a && devIsWsCp(cps[b - 1])) {
    b--;
  }
  final buf = StringBuffer();
  for (var i = a; i < b; i++) {
    buf.write(devCpToStr(cps[i]));
  }
  return buf.toString();
}

/// 比较键用的小写化（**Unicode 默认大小写映射**）。
String devToLower(Object? s) => (s == null ? '' : s.toString()).toLowerCase();

/// 码位是不是汉字。
bool devIsHanCp(int cp) {
  for (final r in devHanRanges) {
    if (cp >= r[0] && cp <= r[1]) return true;
  }
  return false;
}

/// 全角 → 半角（**只认那两组映射**）。
Map<String, dynamic> devFullToHalf(Object? text) {
  final s = text?.toString() ?? '';
  if (s.length > devTextMaxInput) {
    return <String, dynamic>{
      'ok': false,
      'err': devTextErr,
      'text': '',
      'changed': 0,
      'count': 0,
    };
  }
  final cps = devCodePoints(s);
  var changed = 0;
  final buf = StringBuffer();
  for (final cp0 in cps) {
    var cp = cp0;
    if (cp >= devFullStart && cp <= devFullEnd) {
      cp -= devFullOffset;
      changed++;
    } else if (cp == devIdeoSpace) {
      cp = devAsciiSpace;
      changed++;
    }
    buf.write(devCpToStr(cp));
  }
  return <String, dynamic>{
    'ok': true,
    'text': buf.toString(),
    'changed': changed,
    'count': cps.length,
  };
}

/// 半角 → 全角（**只认那两组映射**）。
Map<String, dynamic> devHalfToFull(Object? text) {
  final s = text?.toString() ?? '';
  if (s.length > devTextMaxInput) {
    return <String, dynamic>{
      'ok': false,
      'err': devTextErr,
      'text': '',
      'changed': 0,
      'count': 0,
    };
  }
  final cps = devCodePoints(s);
  var changed = 0;
  final buf = StringBuffer();
  for (final cp0 in cps) {
    var cp = cp0;
    if (cp >= devHalfStart && cp <= devHalfEnd) {
      cp += devFullOffset;
      changed++;
    } else if (cp == devAsciiSpace) {
      cp = devIdeoSpace;
      changed++;
    }
    buf.write(devCpToStr(cp));
  }
  return <String, dynamic>{
    'ok': true,
    'text': buf.toString(),
    'changed': changed,
    'count': cps.length,
  };
}

/// 去重 + 排序（**按行**）。
Map<String, dynamic> devDedupeSort(Object? text, [Object? opts]) {
  final o = opts is Map ? opts : null;
  final ignoreCase =
      o == null || !o.containsKey('ignoreCase') || o['ignoreCase'] == true;
  final doTrim = o == null || !o.containsKey('trim') || o['trim'] == true;
  final s = text?.toString() ?? '';
  if (s.length > devTextMaxInput) {
    return <String, dynamic>{
      'ok': false,
      'err': devTextErr,
      'lines': <dynamic>[],
      'total': 0,
      'blank': 0,
      'dup': 0,
      'unique': 0,
    };
  }
  final norm = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final raw = norm.split('\n');
  final kept = <String>[];
  final keys = <List<int>>[];
  final seen = <String, bool>{};
  var blank = 0;
  var dup = 0;
  for (final rawLine in raw) {
    var line = rawLine;
    if (doTrim) line = devTrimWs(line);
    if (line.isEmpty) {
      blank++;
      continue;
    }
    final key = ignoreCase ? devToLower(line) : line;
    if (seen.containsKey(key)) {
      dup++;
      continue;
    }
    seen[key] = true;
    kept.add(line);
    keys.add(devCodePoints(key));
  }
  final order = List<int>.generate(kept.length, (int i) => i);
  order.sort((int a, int b) {
    final c = devCmpCodePoints(keys[a], keys[b]);
    return c;
  });
  final lines = order.map((int i) => kept[i]).toList();
  return <String, dynamic>{
    'ok': true,
    'lines': lines,
    'total': raw.length,
    'blank': blank,
    'dup': dup,
    'unique': lines.length,
  };
}

/// 字数统计（**一次给多个口径**）。
Map<String, dynamic> devCharCount(Object? text) {
  final s = text?.toString() ?? '';
  if (s.length > devTextMaxInput) {
    return <String, dynamic>{
      'ok': false,
      'err': devTextErr,
      'codePoints': 0,
      'utf16': 0,
      'chars': 0,
      'spaces': 0,
      'words': 0,
      'han': 0,
      'lines': 0,
      'bytes': 0,
    };
  }
  final cps = devCodePoints(s);
  var spaces = 0;
  var han = 0;
  var words = 0;
  var inWord = false;
  for (final cp in cps) {
    if (devIsWsCp(cp)) {
      spaces++;
      inWord = false;
      continue;
    }
    if (!inWord) {
      inWord = true;
      words++;
    }
    if (devIsHanCp(cp)) han++;
  }
  final norm = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final lines = s.isEmpty ? 0 : norm.split('\n').length;
  return <String, dynamic>{
    'ok': true,
    'codePoints': cps.length,
    'utf16': s.length,
    'chars': cps.length - spaces,
    'spaces': spaces,
    'words': words,
    'han': han,
    'lines': lines,
    'bytes': devUtf8Bytes(s).length,
  };
}

/// JSON 兜底导出（给工具层用；**不是**金样本路径）。
String devJsonEncode(Object? value) => jsonEncode(value);
