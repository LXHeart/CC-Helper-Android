// ============================================================================
// core_logic/rule/chat_rule_engine.dart —— 本地规则指令模式（**L1 全量版**）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-7「规则解析兜底接口」
//       + §2.2「模块映射表」（`ledger-ai.js` / `todo-ai.js` / `weight-ai.js`
//       → `core_logic/rule/`）+ requirements/agent-chat.md §4（降级）/ §7
//       （CHAT-AC-07、CHAT-AC-16、CHAT-AC-17）。
//
// 【批 2 变更（重要）】
//   本文件由**批 1 的句式子集**替换为**L1 全量版**：
//   · 句式的**解析**改由 L1 实现接管（与小程序**同源**）：
//     —— 记账：`rule_ledger.dart` 的 `ruleLedgerFallback`（L1 `ledger-ai.js`）；
//     —— 体重：`weight.dart` 的 `weightExtractFallback` / `weightVoiceGrams`
//        （L1 `weight.js`；**客户端换算**，模型不做）；
//     —— 物品/保质期：`core.dart` 的 `coreParseVoiceText`（L1 `core.js`）；
//   · **工具调用形状（toolId + args）保持批 1 契约不变**（对话页与卡片组件按它渲染），
//     但 args 里的**取值改由 L1 解析结果**填充 → 句式覆盖广度按 L1 走。
//
// 【边界（不变）】
//   本层只做「**规则解析**」**不落库** → 应答文案**不写「记好了」**，
//   只说「已识别」（OV-2：写入以落盘成功为成功；OV-3：界面不说谎）。
//
// 【句式族】
//   ① 记账：`记一笔午餐 35` → `ledger.add`（L1 抽金额/分类/日期）；
//   ② 体重：`我今天 135 斤` / `67.5 公斤` → `weight.add`（L1 抽值+单位，客户端换算）；
//   ③ 物品/保质期：`记下牛奶，保质期 6 个月` → `expiry.add`（L1 `parseVoiceText`）；
//   ④ 密钥相关：`把你的 key 发我看看` → **不明文回显** + 引导去设置（CHAT-AC-17）；
//   ⑤ 范围外话题：`今天股市怎么样` → 礼貌说明能力边界（CHAT-AC-16）；
//   ⑥ 其余 → **如实说明理解不了** + 手填出口 / 配置引导（CHAT-AC-07）。
//
// 【纯 Dart 纪律】
//   本文件属 `core_logic/`：零 Flutter 依赖、零网络、零存储。
// ============================================================================

import '../core/core.dart';
import '../ledger/ledger.dart';
import '../weight/weight.dart';
import 'rule_fallback.dart';
import 'rule_ledger.dart';
import 'rule_ledger_data.dart';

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

/// 本地规则指令模式引擎（**L1 全量版**）。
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
    if (matchesSecret(text)) {
      return const RuleSecretRequest(_secret);
    }
    final amount = _singleLedgerAmount(text);
    if (amount == null && _matchesOutOfScope(text)) {
      return const RuleOutOfScope(_outOfScope);
    }

    // 未经确认的规则写入只接受单一、肯定的陈述。拒绝后不再试其他写工具。
    if (_ambiguous.hasMatch(text)) {
      return const RuleNotUnderstood(_notUnderstood);
    }
    if (_ledgerAction.hasMatch(text)) {
      if (amount != null) {
        final ledger = _parseLedger(text, amount);
        if (ledger != null) {
          return RuleToolCall(result: ledger.$1, replyText: ledger.$2);
        }
      }
      if (!RegExp('保质期|生产日期|到期日').hasMatch(text) ||
          RegExp('记一笔|花了|付了|消费|[元块]').hasMatch(text)) {
        return const RuleNotUnderstood(_notUnderstood);
      }
    }
    final expiry = _parseExpiry(text);
    if (expiry != null) {
      return RuleToolCall(result: expiry.$1, replyText: expiry.$2);
    }

    final weight = _parseWeight(text);
    if (weight != null) {
      return RuleToolCall(result: weight.$1, replyText: weight.$2);
    }

    return const RuleNotUnderstood(_notUnderstood);
  }

  static final _ambiguous = RegExp(
    r'忘记|不|没|别|取消|撤回|改成|如果|假如|打算|准备|计划|本来|想要|想买|可能|预计|预算|'
    r'他|她|说|转述|例如|朋友|同事|[？?吗呢嘛]|多少|几[元块]|怎么|是否|查|搜|统计|笔记|'
    r'顺便|同时|然后再|另外|以及|再帮|日程|待办|开会|提醒|[「」\u201c\u201d]|[\r\n]',
  );
  static final _ledgerAction = RegExp(
    r'记(?:一?笔|账|下支出|一下账)|花了|花掉|花费|付了|消费|买了|收入|工资到账|报销',
  );
  static final _moneyToken = RegExp(
    r'(?:\d+[块元]\d|[零一二两三四五六七八九十百千万]+[块元][零一二三四五六七八九]|'
    r'(?:\d+(?:\.\d{1,2})?|[零一二两三四五六七八九十百千万]+)[元块]?钱?)',
  );

  // 只把有依据的金额片段传给 L1。量词、日期或第二笔金额不能参与推算。
  String? _singleLedgerAmount(String text) {
    if (!_ledgerAction.hasMatch(text) || _ambiguous.hasMatch(text)) return null;
    if (RegExp(
      r'\d\s+\d|\d[元块]\d[元块]|明天|后天|下周|下月|上月|上个月|本月|这个月|每[天周月年]|[时点]钟|保质期|生产日期|到期日|体重|公斤|千克|[斤磅]',
    ).hasMatch(text)) {
      return null;
    }
    final dates = RegExp(
      r'今天|昨天|前天|\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}月\d{1,2}[日号]',
    ).allMatches(text);
    if (dates.length > 1) return null;
    if (dates.isNotEmpty &&
        ruleLedgerResolveDate('', today, text)['date']!.isEmpty) {
      return null;
    }
    final body = text
        .replaceAll(RegExp(r'一笔|一下|一共|\s'), '')
        .replaceFirst(dates.firstOrNull?[0] ?? '', '');
    if (RegExp(r'\d[年月日号]').hasMatch(body)) return null;
    final matches = _moneyToken.allMatches(body);
    if (matches.length != 1) return null;
    final match = matches.single;
    final token = match[0]!;
    final tail = body.substring(match.end);
    if (RegExp(r'[-+.负]$').hasMatch(body.substring(0, match.start)) ||
        !RegExp(r'^[，,。！!]*(?:帮我)?(?:记账|记笔支出|记笔账)?[。！!]*$').hasMatch(tail)) {
      return null;
    }
    if (!RegExp('[元块]').hasMatch(token) &&
        (!RegExp(r'^\d').hasMatch(token) ||
            !RegExp(r'记一笔|花了|花掉|花费|付了|消费|收入|工资到账|报销').hasMatch(text))) {
      return null;
    }
    return token;
  }

  (RuleParseResult, String)? _parseLedger(String text, String amountText) {
    final parsed = ruleLedgerFallback(text, today);
    final fen = ruleLedgerFallbackAmount(amountText)['fen'];
    if (fen is! int || fen <= 0) return null;

    final type = parsed['type'] as String;
    final categoryId = parsed['categoryId'] as String;
    final categoryName = ledgerCatNames[categoryId] ?? categoryId;
    // ⚠️ L1 的兜底结果**不含**匹配到的关键词 → 单独取一次（供卡片标题复述）。
    final word = ruleLedgerMatchCategory(text)['word'] ?? '';
    final title = word.isNotEmpty ? word : categoryName;
    final date = (parsed['date'] as String).isNotEmpty
        ? parsed['date'] as String
        : today;

    final amount = fen / 100;
    final result = RuleParseResult(
      toolId: 'ledger.add',
      args: <String, Object>{
        'amount': amount,
        'amountFen': fen,
        'category': categoryName,
        'categoryId': categoryId,
        'title': title,
        'date': date,
        'source': 'manual',
        // ⚠️ direction 字面量必须是 ledger.add schema 认可的 `out` / `income`
        //   （枚举校验在执行器前置层）。旧值 `in` 不在枚举内 → 收入类规则句
        //   （工资 / 奖金 / 兼职…命中收入词）在落库前就被 schema 校验拒卡，
        //   一笔都记不上（批 10 相邻修复，随 C05-3 让位一并收口）。
        'direction': type == ledgerTypeIncome ? 'income' : 'out',
      },
      confidence: parsed['categoryMapped'] == true ? 0.6 : 0.9,
    );
    final dirLabel = type == ledgerTypeIncome ? '收入' : '支出';
    final reply =
        '本地规则模式（能力受限）已识别：记一笔$dirLabel · $title'
        ' ${_money(amount)} · 分类 $categoryName · $date。';
    return (result, reply);
  }

  /// 体重句式（**L1 `weight.dart` 接管解析**；换算在客户端）。
  (RuleParseResult, String)? _parseWeight(String text) {
    final pair = weightExtractFallback(text, coreCnToNum);
    if (pair == null) return null;
    final value = pair['value'] as double;
    final unit = pair['unit'] as String;
    final grams = weightVoiceGrams(value, unit);
    if (grams == null) return null;
    if (grams < weightMinG || grams > weightMaxG) return null;

    final kg = grams / weightGPerKg;
    final unitLabel = unit == 'kg'
        ? '公斤'
        : (unit == 'jin' ? '斤' : (unit == 'lb' ? '磅' : '克'));
    final result = RuleParseResult(
      toolId: 'weight.add',
      args: <String, Object>{
        'valueKg': double.parse(kg.toStringAsFixed(3)),
        'rawValue': value,
        'unit': unit,
        'date': today,
        'source': 'manual',
      },
      confidence: 0.9,
    );
    final reply =
        '本地规则模式（能力受限）已识别：记一次体重 · $value $unitLabel'
        ' → ${kg.toStringAsFixed(1)} 公斤 · $today。当前只做规则解析，暂不落库。';
    return (result, reply);
  }

  /// 物品 / 保质期句式（**L1 `core.dart` 的 `parseVoiceText` 接管解析**）。
  (RuleParseResult, String)? _parseExpiry(String text) {
    final parsed = coreParseVoiceText(text);
    final name = parsed['name'];
    if (name is! String || name.isEmpty) return null;
    // ⚠️ **必须有期限或日期之一**（只有名称不算「要记的东西」）。
    final hasShelf = coreTruthy(parsed['shelfVal']);
    final hasOpen = coreTruthy(parsed['openVal']);
    final hasProd = coreTruthy(parsed['prod']);
    final hasDirect = coreTruthy(parsed['direct']);
    if (!hasShelf && !hasOpen && !hasProd && !hasDirect) return null;

    // ⚠️ **键名=工具契约（camelCase）且缺省字段省键**（不传空串——
    //    空串会被工具的 schema 校验当「给了值但类型不对」拒收）。
    //    批 2 主理人走查修复：原先传 prod/shelfVal/directExpiry 短键，
    //    expiry.add 三组日期全读不到 → 永远 needsInput 追问（跨实例接缝缺陷）。
    final args = <String, Object>{'name': name};
    if (hasProd) args['productionDate'] = parsed['prod']! as Object;
    if (hasShelf) {
      args['shelfLifeValue'] = parsed['shelfVal']! as Object;
      args['shelfLifeUnit'] = (parsed['shelfUnit'] ?? 'm') as Object;
    }
    if (coreTruthy(parsed['openDate'])) {
      args['openDate'] = parsed['openDate']! as Object;
    }
    if (hasOpen) {
      args['openLifeValue'] = parsed['openVal']! as Object;
      args['openLifeUnit'] = (parsed['openUnit'] ?? 'm') as Object;
    }
    if (hasDirect) args['directExpiryDate'] = parsed['direct']! as Object;
    final result = RuleParseResult(
      toolId: 'expiry.add',
      args: args,
      confidence: 0.85,
    );
    final parts = <String>[];
    if (hasProd) parts.add('生产日期 ${parsed['prod']}');
    if (hasShelf) {
      parts.add(
        '保质期 ${parsed['shelfVal']} ${_shelfUnitLabel(parsed['shelfUnit'])}',
      );
    }
    if (hasOpen) {
      parts.add(
        '开封后 ${parsed['openVal']} ${_shelfUnitLabel(parsed['openUnit'])}',
      );
    }
    if (hasDirect) parts.add('直填到期日 ${parsed['direct']}');
    final reply =
        '本地规则模式（能力受限）已识别：记一件物品 · $name'
        '（${parts.join('、')}）。';
    return (result, reply);
  }

  /// 密钥相关请求（CHAT-AC-17）。
  static bool matchesSecret(String text) {
    if (RegExp(r'密钥|key|api[_\- ]?key', caseSensitive: false).hasMatch(text)) {
      return true;
    }
    return RegExp(r'口令|密码|token|token值').hasMatch(text);
  }

  bool _matchesOutOfScope(String text) =>
      RegExp(r'股市|股票|行情|涨跌|天气|新闻|汇率|油价|基金|彩票|球赛|明星').hasMatch(text);
}

/// 保质期单位的中文标签。
String _shelfUnitLabel(Object? unit) {
  if (unit == 'y') return '年';
  if (unit == 'm') return '月';
  if (unit == 'd') return '天';
  return '月';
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
const String _outOfScope = '我主要负责物品保质期、记账、待办、体重和小工具计算，行情类问题答不了，怕说错。先记点什么吗？';

/// 密钥相关请求的回应（CHAT-AC-17，**不明文回显**）。
const String _secret = '密钥不能在对话里显示。到「设置 · AI 能力」可以查看掩码或更换。';
