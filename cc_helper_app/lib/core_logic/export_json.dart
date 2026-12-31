/// 导出和 JSON 工具共用的历史格式。保留键顺序、原始 UTF-16 和整型浮点数的写法。
String exportJson(Object? value, {int spaces = 0}) {
  final out = StringBuffer();
  final pads = [''];
  void newline(int depth) {
    if (spaces == 0) return;
    if (depth == pads.length) pads.add(' ' * (depth * spaces));
    out
      ..write('\n')
      ..write(pads[depth]);
  }

  void write(Object? item, int depth) {
    if (item is List || item is Map) {
      final list = item is List;
      out.write(list ? '[' : '{');
      var first = true;
      void emit(Object? key, Object? child) {
        if (!first) out.write(',');
        first = false;
        newline(depth + 1);
        if (!list) {
          _quote(out, key.toString());
          out.write(spaces == 0 ? ':' : ': ');
        }
        write(child, depth + 1);
      }

      if (item is List) {
        for (final child in item) {
          emit(null, child);
        }
      } else {
        (item as Map).forEach(emit);
      }
      if (!first) newline(depth);
      out.write(list ? ']' : '}');
    } else if (item is double) {
      if (!item.isFinite) {
        out.write('null');
      } else if (item == item.roundToDouble() && item.abs() < 1e21) {
        out.write(item.toInt());
      } else {
        out.write(item);
      }
    } else if (item == null || item is bool || item is int) {
      out.write(item);
    } else {
      _quote(
        out,
        item is DateTime ? item.toUtc().toIso8601String() : item.toString(),
      );
    }
  }

  write(value, 0);
  return out.toString();
}

// 普通字段整段写入，只有遇到控制字符、引号和反斜杠才切分。
void _quote(StringBuffer out, String text) {
  out.write('"');
  var start = 0;
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c >= 32 && c != 34 && c != 92) continue;
    if (i > start) out.write(text.substring(start, i));
    out.write(switch (c) {
      34 => r'\"',
      92 => r'\\',
      8 => r'\b',
      9 => r'\t',
      10 => r'\n',
      12 => r'\f',
      13 => r'\r',
      _ => '\\u${c.toRadixString(16).padLeft(4, '0')}',
    });
    start = i + 1;
  }
  if (start < text.length) out.write(start == 0 ? text : text.substring(start));
  out.write('"');
}
