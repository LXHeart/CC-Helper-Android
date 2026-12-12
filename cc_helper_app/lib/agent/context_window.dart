// ============================================================================
// agent/context_window.dart —— 对话上下文窗口：上限与 token 粗估（纯 Dart）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-8（对话体验：多会话 + 上下文裁剪可见化）。
//
//
// · 请求组装只带用户所选档位对应的最近 N 条对话：可选档位固定为
//   [kContextWindowChoices]（8 / 12 / 20 三档），默认档为
//   [kContextWindowMaxEntries]（12 条，原 D-AF2-01 魔法数 12 在此具名——
//   改默认档只改这一处）；读取或解析档位一律经 [resolveContextWindowEntries]，
//   缺省与非法值统一回退默认档；
// · 超出时**不静默截断**：组装方产出 [ContextWindowReport]（带了几条、
// 掉了几条、约多少 token），由控制器记入 [ChatState.contextReport]，
// 设置页「对话」组与对话页输入区上方的提示行据此如实呈现。
//
//
// · 只是**展示用粗估**（不作计费、不作服务端用量依据）：中文 / 日文假名 /
// 全角字符约 1.5 字 1 token，拉丁字符约 4 字符 1 token；
// · 空串 = 0 token；非空文本按公式计（公式下限已 ≥1，无需另设下限）。
// ============================================================================

/// 请求组装的上下文窗口默认档上限（条数；原 D-AF2-01 口径 12 条，改默认档只改此一处）。
const int kContextWindowMaxEntries = 12;

/// 设置页可选的上下文窗口档位（条数；固定三档，含默认档 [kContextWindowMaxEntries]）。
const List<int> kContextWindowChoices = <int>[8, 12, 20];

/// 解析持久化的上下文窗口档位：属于 [kContextWindowChoices] 时原样返回，
/// 否则（含 `null`、非整数、或不在三档内的数值）统一回退为
/// [kContextWindowMaxEntries]。
int resolveContextWindowEntries(Object? raw) {
  if (raw is int && kContextWindowChoices.contains(raw)) {
    return raw;
  }
  return kContextWindowMaxEntries;
}

/// 估算一段文本的 token 数（**展示用粗估**，见文件头口径）。
int estimateTokens(String text) {
  if (text.isEmpty) return 0;
  var cjk = 0;
  var other = 0;
  for (final rune in text.runes) {
    if ((rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0xF900 && rune <= 0xFAFF) ||
        (rune >= 0x3040 && rune <= 0x30FF) ||
        (rune >= 0xFF00 && rune <= 0xFFEF)) {
      cjk++;
    } else {
      other++;
    }
  }
  return (cjk / 1.5).ceil() + (other / 4).ceil();
}

/// 一次请求组装的上下文裁剪报告（**只读值对象**；不进持久化）。
class ContextWindowReport {
  /// 构造裁剪报告。
  const ContextWindowReport({
    required this.included,
    required this.available,
    required this.estimatedTokens,
    required this.limit,
  });

  /// 本轮实际带上的历史条数。
  final int included;

  /// 组装时对话里可用的历史总条数。
  final int available;

  /// 本轮请求全文的估算 token 数（system + 历史 + 当轮内容）。
  final int estimatedTokens;

  /// 当时的窗口上限（条数）。
  final int limit;

  /// 被裁掉的条数（0 = 没裁）。
  int get dropped => available - included;

  /// 是否发生裁剪（超限）。
  bool get truncated => dropped > 0;
}

/// 当前会话的历史统计（**只读值对象**；不进持久化）。
class ChatHistoryStats {
  /// 构造历史统计。
  const ChatHistoryStats({
    required this.entryCount,
    required this.estimatedTokens,
  });

  /// 空统计（0 条）。
  static const ChatHistoryStats empty = ChatHistoryStats(
    entryCount: 0,
    estimatedTokens: 0,
  );

  /// 历史总条数（当前会话）。
  final int entryCount;

  /// 全部历史文本的估算 token 数。
  final int estimatedTokens;
}
