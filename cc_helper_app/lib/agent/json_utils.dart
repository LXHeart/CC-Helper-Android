// ============================================================================
// agent/json_utils.dart —— 工具参数的规范化与 schema 校验（纯 Dart）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-6
//       （`ToolSpec.jsonSchema` = OpenAI function parameters schema；
//        「参数校验」是工具执行引擎的公共前置层）
//
// 【口径】
//   · **规范化 JSON**（canonical JSON）：键按字典序、数值归一 → 同一组参数
//     在不同路径（规则兜底 / LLM 成功路径）下能算出**同一个指纹**，
//     这是幂等去重（TOOL-AC-21）与双写消解的技术基础；
//   · **schema 校验**：只支持工具层用得到的子集
//     （type / properties / required / enum / minimum / maximum /
//     items / additionalProperties 忽略）→ 校验不过**不落库**、如实失败
//     （agent-tools §2.3 / OV-2）。
// ============================================================================

import 'dart:convert';

/// 规范化 JSON 串（键排序、数值归一）。
///
/// 用途：参数指纹 / 幂等键。**不做业务语义归一**（业务身份由工具的
/// `businessKey` 负责，见 `tool_registry.dart`）。
String canonicalJson(Object? value) {
  final buffer = StringBuffer();
  _writeCanonical(buffer, value);
  return buffer.toString();
}

/// 写规范化 JSON。
void _writeCanonical(StringBuffer buffer, Object? value) {
  if (value == null) {
    buffer.write('null');
    return;
  }
  if (value is num) {
    buffer.write(_canonicalNumber(value));
    return;
  }
  if (value is bool) {
    buffer.write(value ? 'true' : 'false');
    return;
  }
  if (value is String) {
    buffer.write(jsonEncode(value));
    return;
  }
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    buffer.write('{');
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) buffer.write(',');
      buffer.write(jsonEncode(keys[i]));
      buffer.write(':');
      _writeCanonical(buffer, value[keys[i]]);
    }
    buffer.write('}');
    return;
  }
  if (value is Iterable) {
    buffer.write('[');
    var first = true;
    for (final item in value) {
      if (!first) buffer.write(',');
      first = false;
      _writeCanonical(buffer, item);
    }
    buffer.write(']');
    return;
  }
  buffer.write(jsonEncode(value.toString()));
}

/// 数值规范化（整数不带小数点；小数去掉多余的尾零）。
String _canonicalNumber(num value) {
  if (value is int) return value.toString();
  if (value.isNaN || value.isInfinite) return '0';
  if (value == value.roundToDouble() && value.abs() < 1e15) {
    return value.toStringAsFixed(0);
  }
  var text = value.toStringAsFixed(6);
  while (text.contains('.') && text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  if (text.endsWith('.')) text = text.substring(0, text.length - 1);
  return text;
}

/// 参数指纹（规范化 JSON 的短摘要）。
String fingerprint(Object? value) {
  final json = canonicalJson(value);
  var hash = 0x811c9dc5;
  for (var i = 0; i < json.length; i++) {
    hash ^= json.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0x3fffffff;
  }
  return '${hash.toRadixString(16)}-${json.length}';
}

/// schema 校验结果。
class SchemaValidation {
  /// 构造校验结果。
  const SchemaValidation.ok() : error = null;

  /// 构造校验失败结果。
  const SchemaValidation.failed(this.error);

  /// 是否通过。
  bool get isValid => error == null;

  /// 失败原因（面向用户的中文）。
  final String? error;
}

/// 按 OpenAI function parameters schema 校验参数。
///
/// 只覆盖工具层用得到的子集；未登记的关键字**忽略**（不误伤合法参数）。
///
/// [askable] = 可**追问一次**的字段名（歧义阶梯第 2/3 级）：这些字段缺失
/// **不算校验失败**（由工具产出追问卡），其余必填字段缺失 → 校验失败。
SchemaValidation validateAgainstSchema(
  Map<String, Object> schema,
  Map<String, Object> args, {
  Set<String> askable = const <String>{},
}) {
  final properties = schema['properties'];
  final required = schema['required'];
  if (required is List) {
    for (final key in required) {
      final name = key.toString();
      if (askable.contains(name)) continue;
      if (!args.containsKey(name) || args[name] == null) {
        return SchemaValidation.failed('参数不对：缺少「$name」。');
      }
    }
  }
  if (properties is Map) {
    for (final entry in properties.entries) {
      final name = entry.key.toString();
      if (!args.containsKey(name)) continue;
      final value = args[name];
      if (value == null) continue;
      final spec = entry.value;
      if (spec is! Map) continue;
      final error = _checkValue(name, spec, value);
      if (error != null) return SchemaValidation.failed(error);
    }
  }
  return const SchemaValidation.ok();
}

/// 校验单个值。
String? _checkValue(String name, Map<Object?, Object?> spec, Object? value) {
  final type = spec['type'];
  if (type is String) {
    switch (type) {
      case 'string':
        if (value is! String) return '参数不对：「$name」应该是文字。';
      case 'number':
        if (value is! num) return '参数不对：「$name」应该是数字。';
      case 'integer':
        if (value is! int) return '参数不对：「$name」应该是整数。';
      case 'boolean':
        if (value is! bool) return '参数不对：「$name」应该是是/否。';
      case 'array':
        if (value is! List) return '参数不对：「$name」应该是列表。';
      case 'object':
        if (value is! Map) return '参数不对：「$name」应该是一组字段。';
    }
  }
  final enumValues = spec['enum'];
  if (enumValues is List && !enumValues.contains(value)) {
    final options = enumValues.map((item) => item.toString()).join(' / ');
    return '参数不对：「$name」只能是 $options 之一。';
  }
  if (value is num) {
    final minimum = spec['minimum'];
    if (minimum is num && value < minimum) {
      return '参数不对：「$name」不能小于 $minimum。';
    }
    final maximum = spec['maximum'];
    if (maximum is num && value > maximum) {
      return '参数不对：「$name」不能大于 $maximum。';
    }
  }
  if (value is List) {
    final items = spec['items'];
    if (items is Map) {
      for (final item in value) {
        final error = _checkValue('$name[]', items, item);
        if (error != null) return error;
      }
    }
  }
  return null;
}

/// 宽松取数（数字或可解析的字符串）。
double? asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

/// 宽松取整数。
int? asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

/// 宽松取文本。
String? asString(Object? value) {
  if (value is String) return value;
  if (value is num || value is bool) return value.toString();
  return null;
}

/// 宽松取布尔。
bool? asBool(Object? value) {
  if (value is bool) return value;
  if (value is String) {
    if (value == 'true') return true;
    if (value == 'false') return false;
  }
  return null;
}
