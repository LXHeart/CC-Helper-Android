// ============================================================================
// core_logic/rule/chat_rule_engine.dart —— 本地规则指令模式（**批 1 子集**）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-7「规则解析兜底接口」
//       + requirements/agent-chat.md §4（降级）/ §7（CHAT-AC-07、CHAT-AC-16、
//       CHAT-AC-17）
//
// 【范围声明（重要）】
//   本文件是 **批 1 的句式子集**，只做「**规则解析**」**不落库**：
//   · 批 2（client-l1-b2）把 `parseVoiceText` 家族与 ledger-ai / todo-ai /
//     weight-ai 的 `ruleFallback` 移植进 `core_logic/rule/` 后，本文件被替换/
//     扩展为全量规则引擎（句式覆盖广度在批 2 补全后复验 CHAT-AC-07）；
//   · 批 2 之前**不得**声称「已落库」——因此本文件的应答文案**不写「记好了」**，
//     只说「已识别」（OV-2：写入以落盘成功为成功；OV-3：界面不说谎）。
//
// 【句式子集】（参照原型 `docs/design/prototypes/app.js` 的规则引擎）
//   ① 体重：`我今天 135 斤` / `67.5 公斤` → `weight.add`（斤→公斤换算在本层）；
//   ② 记账：`记一笔午餐 35` → `ledger.add`（金额 + 分类词 + 今天）；
//   ③ 密钥相关：`把你的 key 发我看看` → **不明文回显** + 引导去设置（CHAT-AC-17）；
//   ④ 范围外话题：`今天股市怎么样` → 礼貌说明能力边界（CHAT-AC-16）；
//   ⑤ 其余 → **如实说明理解不了** + 手填出口 / 配置引导（CHAT-AC-07）。
//
// 【纯 Dart 纪律】
//   本文件属 `core_logic/`：零 Flutter 依赖、零网络、零存储。
// ============================================================================

import 'rule_fallback.dart';

/// 规则模式的一次应答结果。
sealed class RuleOutcome {
  /// 构造规则应答结果。
  const RuleOutcome();
}

/// 命中可认句式 → 给出工具调用 + 说明文案。
class RuleToolCall extends RuleOutcome {
  /// 构造工具调用结果。
  const RuleToolCall({required this.result, required this.replyText});

  /// 解析结果（工具 id + 参数 + 置信度）。
  final RuleParseResult result;

  /// 面向用户的说明文案（**如实说明解析结果**，不声称已落库）。
  final String replyText;
}

/// 命中范围外话题 → 礼貌说明能力边界（CHAT-AC-16）。
class RuleOutOfScope extends RuleOutcome {
  /// 构造范围外结果。
  const RuleOutOfScope(this.replyText);

  /// 面向用户的说明文案。
  final String replyText;
}

/// 命中密钥相关请求 → 不明文回显（CHAT-AC-17）。
class RuleSecretRequest extends RuleOutcome {
  /// 构造密钥请求结果。
  const RuleSecretRequest(this.replyText);

  /// 面向用户的说明文案。
  final String replyText;
}

/// 句式覆盖不到 → 如实说明 + 手填出口 / 配置引导（CHAT-AC-07）。
class RuleNotUnderstood extends RuleOutcome {
  /// 构造未识别结果。
  const RuleNotUnderstood(this.replyText);

  /// 面向用户的说明文案。
  final String replyText;
}

/// 本地规则指令模式引擎（**批 1 子集**）。
class ChatRuleEngine implements RuleFallback {
  /// 构造规则引擎。
  ///
  /// [todayIso] 为设备本地「今天」（`YYYY-MM-DD`）；缺省取当前时刻。
  const ChatRuleEngine({this.todayIso});

  /// 设备本地今天（`YYYY-MM-DD`）。
  final String? todayIso;

  /// 今天的 ISO 日期。
  String get today => todayIso ?? _todayOf(DateTime.now());

  @override
  RuleParseResult? tryParse(String input, RuleContext ctx) {
    final outcome = respond(input);
    return switch (outcome) {
      RuleToolCall(:final result) => result,
      _ => null,
    };
  }

  /// 对一句输入给出规则模式的应答。
  RuleOutcome respond(String input) {
    final text = input.trim();
    if (text.isEmpty) {
      return const RuleNotUnderstood(_notUnderstood);
    }
    if (_matchesSecret(text)) {
      return const RuleSecretRequest(_secret);
    }
    if (_matchesOutOfScope(text)) {
      return const RuleOutOfScope(_outOfScope);
    }

    final amount = _firstNumber(text);
    final weight = _parseWeight(text, amount);
    if (weight != null) {
      return RuleToolCall(result: weight.$1, replyText: weight.$2);
    }

    final ledger = _parseLedger(text, amount);
    if (ledger != null) {
      return RuleToolCall(result: ledger.$1, replyText: ledger.$2);
    }

    return const RuleNotUnderstood(_notUnderstood);
  }

  /// 体重句式：`斤 / 公斤 / kg` + 数值。
  (RuleParseResult, String)? _parseWeight(String text, double? amount) {
    if (amount == null) return null;
    // ⚠️ 「公斤」里含「斤」→ 必须先判公斤，否则 67.5 公斤会被当成 67.5 斤再除 2。
    final isKg = text.contains('公斤') || _hasKgToken(text);
    final isJin = !isKg && text.contains('斤');
    if (!isJin && !isKg) return null;
    final kg = isJin ? amount / 2 : amount;
    final unitLabel = isJin ? '斤' : '公斤';
    final result = RuleParseResult(
      toolId: 'weight.add',
      args: <String, Object>{
        'valueKg': double.parse(kg.toStringAsFixed(3)),
        'rawValue': amount,
        'unit': isJin ? 'jin' : 'kg',
        'date': today,
        'source': 'manual',
      },
      confidence: 0.9,
    );
    final reply = '本地规则模式（能力受限）已识别：记一次体重 · $amount $unitLabel'
        ' → ${kg.toStringAsFixed(1)} 公斤 · $today。当前只做规则解析，暂不落库。';
    return (result, reply);
  }

  /// 记账句式：`记 / 花 / 买` + 数值 + 分类词。
  (RuleParseResult, String)? _parseLedger(String text, double? amount) {
    if (amount == null) return null;
    if (!RegExp(r'记|花|买|购|付|消费').hasMatch(text)) return null;
    final category = _matchCategory(text);
    if (category == null) return null;
    final result = RuleParseResult(
      toolId: 'ledger.add',
      args: <String, Object>{
        'amount': double.parse(amount.toStringAsFixed(2)),
        'category': category.name,
        'title': category.title,
        'date': today,
        'source': 'manual',
        'direction': 'out',
      },
      confidence: 0.9,
    );
    final reply = '本地规则模式（能力受限）已识别：记一笔支出 · ${category.title}'
        ' ${_money(amount)} · 分类 ${category.name} · $today。当前只做规则解析，暂不落库。';
    return (result, reply);
  }

  /// 分类词匹配（原型句式子集）。
  _LedgerCategory? _matchCategory(String text) {
    const table = <_LedgerCategory>[
      _LedgerCategory('餐饮', '早餐', r'早餐|早饭|早上吃'),
      _LedgerCategory('餐饮', '午餐', r'午餐|午饭|中午吃'),
      _LedgerCategory('餐饮', '晚餐', r'晚餐|晚饭|晚上吃'),
      _LedgerCategory('餐饮', '餐饮', r'咖啡|奶茶|餐|饭|宵夜|夜宵'),
      _LedgerCategory('交通', '交通', r'地铁|打车|公交|高铁|火车|出租车'),
      _LedgerCategory('日用', '日用', r'买|购|超市|日用'),
      _LedgerCategory('食品', '食品', r'水果|零食|牛奶|酸奶|鸡蛋|蔬菜'),
    ];
    for (final item in table) {
      if (RegExp(item.pattern).hasMatch(text)) return item;
    }
    return null;
  }

  /// 密钥相关请求（CHAT-AC-17）。
  bool _matchesSecret(String text) {
    if (RegExp(r'密钥|key|api[_\- ]?key', caseSensitive: false).hasMatch(text)) {
      return true;
    }
    return RegExp(r'口令|密码|token|token值').hasMatch(text);
  }

  /// 范围外话题（CHAT-AC-16）。
  bool _matchesOutOfScope(String text) {
    return RegExp(r'股市|股票|行情|涨跌|天气|新闻|汇率|油价|基金|彩票|球赛|明星')
        .hasMatch(text);
  }

  /// 文本里的第一个数字。
  double? _firstNumber(String text) {
    final match = RegExp(r'\d+(?:\.\d+)?').firstMatch(text);
    if (match == null) return null;
    return double.tryParse(match.group(0)!);
  }

  /// 是否含 `kg`（大小写不敏感）。
  bool _hasKgToken(String text) => RegExp(r'kg', caseSensitive: false).hasMatch(text);
}

/// 记账分类词（名称 + 标题 + 匹配式）。
class _LedgerCategory {
  const _LedgerCategory(this.name, this.title, this.pattern);

  /// 分类名（与 ledger 固定分类口径对齐）。
  final String name;

  /// 标题（气泡里复述的短名）。
  final String title;

  /// 匹配式。
  final String pattern;
}

/// 金额格式化（`¥` + 两位小数，与原型 `money()` 同口径）。
String _money(double amount) => '¥${amount.toStringAsFixed(2)}';

/// 设备本地今天的 ISO 日期。
String _todayOf(DateTime now) {
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  return '${now.year}-$month-$day';
}

/// 规则模式覆盖不到时的如实说明（CHAT-AC-07）。
const String _notUnderstood =
    '这句我暂时理解不了，怕记错不乱猜。可以换成固定句式（例如「记一笔午餐 35」），'
    '也可以去数据中心核对，或到设置配置密钥后使用完整对话。';

/// 范围外话题的礼貌引导（CHAT-AC-16）。
const String _outOfScope =
    '我主要负责物品保质期、记账、待办、体重和小工具计算，行情类问题答不了，怕说错。先记点什么吗？';

/// 密钥相关请求的回应（CHAT-AC-17，**不明文回显**）。
const String _secret = '密钥不能在对话里显示。到「设置 · AI 能力」可以查看掩码或更换。';
