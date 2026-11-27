// ============================================================================
// agent/tools/date_arg.dart —— 工具层日期参数的**客户端解析**（批 9 · D00b）
// ----------------------------------------------------------------------------
// 依据：需求稿 §5.4 第一层（正确性）：相对日期一律由**客户端**按设备本地
//       「今天」换算，落库日期不依赖模型心算；歧义 / 认不出 → 追问一次、
//       未答不写入、不猜、不静默丢（CHAT-AC-38 / TOOL-AC-26 / OV-5）。
//
// 【口径】
//   · 解析函数复用已移植的 `todoAiResolveRelativeDate`（与小程序同源；
//     F-03 曾定位「已移植但未接入工具路径」——本文件就是接入点）；
//   · 覆盖词表：今天 / 明天 / 后天 / 大后天 / 昨天 / 前天 / 周末 /
//     下周（→ 下周一）/ 周X / 星期X / 礼拜X（本周已过 → 下周；下周X → 下周）；
//   · 「下下周」等词表外说法 → **不在词表 = 不猜** → [DateArgUnknown]，
//     由工具产出「追问一次具体日期」卡（不落库）；
//   · 已是 `YYYY-MM-DD` 的真实日期原样放行（模型拿到 system 注入的今天后
//     自己算好的日期也走同一校验口）。
// ============================================================================

import '../date_utils.dart';
import '../../core_logic/rule/rule_todo.dart' show todoAiResolveRelativeDate;

/// 一次日期参数的解析结果。
sealed class DateArgResolution {
  /// 构造解析结果。
  const DateArgResolution();
}

/// 参数本来就空（未提供日期）→ 按各工具自身的「缺日期」语义处理。
class DateArgAbsent extends DateArgResolution {
  /// 构造。
  const DateArgAbsent();
}

/// 解析成功 → 落库用的 `YYYY-MM-DD`。
class DateArgResolved extends DateArgResolution {
  /// 构造。
  const DateArgResolved(this.iso);

  /// 解析出的设备本地日（`YYYY-MM-DD`）。
  final String iso;
}

/// 认不出（词表外 / 非真实日期）→ **不猜**：工具追问一次，未答不落库。
class DateArgUnknown extends DateArgResolution {
  /// 构造。
  const DateArgUnknown(this.raw);

  /// 原始入参（原样带回，便于卡片复述）。
  final String raw;
}

/// 解析工具日期参数（[raw] 为空 → [DateArgAbsent]）。
///
/// ⚠️ 「真实日期」以 [parseIsoDate] 为准（2 月 30 日这类不存在的日期
///   算 unknown → 追问，不猜、不静默改）。
DateArgResolution resolveDateArg(Object? raw, String todayIso) {
  if (raw == null) return const DateArgAbsent();
  final text = raw.toString().trim();
  if (text.isEmpty) return const DateArgAbsent();
  final explicit = parseIsoDate(text);
  if (explicit != null) return DateArgResolved(formatIsoDate(explicit));
  final relative = todoAiResolveRelativeDate(text, todayIso);
  if (relative.isNotEmpty) return DateArgResolved(relative);
  return DateArgUnknown(text);
}

/// 归一化时刻入参（`H:mm` / `HH:mm` → 严格 `HH:mm`；认不出 → null）。
///
/// ⚠️ 模型常把「七点」写成 `7:00` / `19:0` —— 小时补零是**客户端宽容解析**；
///   「7点」「早上七点」这类自然语言**不在此解析**（模型必须先追问上下午，
///   CHAT-AC-43 的提示词规则），非数字形状一律 null。
String? normalizeTimeArg(Object? raw) {
  if (raw == null) return null;
  final text = raw.toString().trim();
  final m = RegExp(r'^(\d{1,2}):(\d{1,2})$').firstMatch(text);
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(h)}:${two(min)}';
}
