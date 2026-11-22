// ============================================================================
// agent/l1_kit_service.dart —— kit 纯计算服务的**L1 实装**（批 2 收尾）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §7（kit 纯计算族；**零出网**、输入输出皆文本）
//       + docs/requirements/kit/prd.md（KIT-B15~B18）+ docs/android/architecture/
//         development-plan.md §2.2（`kit.js` → `core_logic/kit/` 移植）
//
// 【本文件是什么】
//   `data_repositories.dart` 的 `KitService` 端口的**实装**：底层数学与数据表
//   **全部来自 L1**（`core_logic/kit/kit.dart` + `core_logic/kit/dev_tools.dart`，
//   与金样本同源）→ **不另造第二套换算表 / 公式**。
//
// 【为什么还留 `kit_service.dart` 的过渡期实现】
//   `TransitionalKitService` 是批 2 早期的**最小实现**（工具层开发期自测用），
//   **保留不删**；生产的绑定改用本文件（见 `chat/chat_controller.dart` 的
//   `toolServicesProvider`）。
//
// 【口径（照搬，勿改）】
//   · **换算表不含汇率**（TOOL-AC-19）→ 涉及货币如实说明，**不编数**；
//   · **只做同类单位互换**；跨类如实拒绝；
//   · BMI 只给**数值 + 中性区间文案**（**不出现「超重 / 肥胖 / 偏瘦」**，
//     TOOL-AC-18 / weight B5.7）→ 用 L1 的 `kitBmiLevel().range`（区间文本）；
//   · 选择困难：**同种子可复现**（L1 的 `kitPickBySeed`）；不给种子 → 真随机；
//   · 金融计算走 L1 的 `kitMortgagePlan` / `kitInvestPlan`（**几何月率**口径）；
//   · 开发者文本族走 L1 的 `dev*` 函数（Base64 / URL / 时间戳 / 进制 /
//     哈希 / UUID / JSON 格式化）。
// ============================================================================

import 'dart:math' as math;

import '../core_logic/core/core.dart';
import '../core_logic/kit/dev_tools.dart';
import '../core_logic/kit/kit.dart';
import 'data_repositories.dart';
import 'domain_models.dart';

/// 温度单位（非线性，单独算）。
const List<String> _temperatureUnits = <String>['c', 'f', 'k'];

/// 货币关键字（含汇率 → 如实拒绝）。
const List<String> _currencyHints = <String>[
  'usd', 'cny', 'rmb', 'jpy', 'eur', 'gbp', 'krw', 'hkd',
  '美元', '人民币', '日元', '欧元', '英镑', '港币', '韩元', '汇率', '块钱', '块钱换',
];

/// L1 单位 id → 中文名（**仅用于展示**；换算本身一律走 L1 的表）。
const Map<String, String> _unitNames = <String, String>{
  'mm': '毫米', 'cm': '厘米', 'm': '米', 'km': '千米',
  'in': '英寸', 'ft': '英尺', 'li': '市里', 'chi': '市尺',
  'g': '克', 'kg': '千克', 't': '吨', 'jin': '斤', 'liang': '两',
  'lb': '磅', 'oz': '盎司',
  'mm2': '平方毫米', 'cm2': '平方厘米', 'm2': '平方米', 'km2': '平方千米',
  'mu': '亩', 'ft2': '平方英尺',
  'ml': '毫升', 'l': '升', 'm3': '立方米', 'gal': '加仑', 'cup': '杯',
  'b': '字节', 'kb': '千字节', 'mb': '兆字节', 'gb': '吉字节', 'tb': '太字节',
  'ms': '毫秒', 's': '秒', 'min': '分钟', 'h': '小时', 'd': '天', 'wk': '周',
  'c': '摄氏度', 'f': '华氏度', 'k': '开尔文',
};

/// L1 实装的 kit 纯计算服务。
class L1KitService implements KitService {
  /// 构造服务（**无状态**）。
  const L1KitService();

  @override
  KitOutcome convert({required String from, required String to, required double value}) {
    final lowerFrom = from.trim().toLowerCase();
    final lowerTo = to.trim().toLowerCase();
    if (lowerFrom.isEmpty || lowerTo.isEmpty) {
      return const KitOutcome(ok: false, value: '', error: '要写清楚从哪个单位换成哪个单位。');
    }
    if (_isCurrency(lowerFrom) || _isCurrency(lowerTo)) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '换算表里不含汇率，美元兑人民币这类要实时汇率的换算算不了，也不编数给你。',
      );
    }
    // 温度（非线性，单独算）。
    if (_temperatureUnits.contains(lowerFrom) && _temperatureUnits.contains(lowerTo)) {
      final result = kitConvertTemp(value, lowerFrom, lowerTo);
      if (result == null) {
        return const KitOutcome(ok: false, value: '', error: '温度换算不了。');
      }
      return KitOutcome(
        ok: true,
        value: '${kitFmtTemp(result)} °${lowerTo.toUpperCase()}',
        note: '温度换算按公式换算，不含风速、湿度等环境影响。',
      );
    }
    final fromCat = _catOf(lowerFrom);
    final toCat = _catOf(lowerTo);
    if (fromCat == null || toCat == null) {
      return KitOutcome(
        ok: false,
        value: '',
        error: '换算表里没有「$from → $to」这一项，支持的单位是长度、重量、面积、体积、'
            '温度、存储和时间的常用单位（不含汇率）。',
      );
    }
    if (fromCat != toCat) {
      return KitOutcome(
        ok: false,
        value: '',
        error: '「$from」和「$to」不是同一类单位，换不到一起。',
      );
    }
    final result = kitConvert(value, fromCat, lowerFrom, lowerTo);
    if (result == null) {
      return KitOutcome(
        ok: false,
        value: '',
        error: '「$from → $to」这一项换不出来。',
      );
    }
    return KitOutcome(
      ok: true,
      value: '${kitFmtNum(result)} ${_nameOf(lowerTo)}',
      note: '按固定换算表算的（${_nameOf(lowerFrom)} → ${_nameOf(lowerTo)}），不含汇率。',
    );
  }

  @override
  KitOutcome dateDiff({required String from, required String to}) {
    final diff = kitDateDiff(from, to);
    if (diff == null) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '日期要写成 YYYY-MM-DD 才算得出间隔。',
      );
    }
    final days = diff['days']! as int;
    final weeks = days ~/ 7;
    final restDays = days - weeks * 7;
    final today = kitYmd(coreToday());
    final fromToday = kitDaysFromToday(today, from) ?? 0;
    final toToday = kitDaysFromToday(today, to) ?? 0;
    return KitOutcome(
      ok: true,
      value: '$from 到 $to 相隔 $days 天'
          '${weeks > 0 ? '（约 $weeks 周${restDays > 0 ? ' $restDays 天' : ''}）' : ''}',
      note: '按自然日计算（不含时分秒）；$from 距今天 $fromToday 天，$to 距今天 $toToday 天。',
    );
  }

  @override
  KitOutcome bmi({required double weightKg, required double heightCm}) {
    if (heightCm <= 0) {
      return const KitOutcome(ok: false, value: '', error: '身高要大于 0 才算得出 BMI。');
    }
    if (weightKg <= 0) {
      return const KitOutcome(ok: false, value: '', error: '体重要大于 0 才算得出 BMI。');
    }
    final value = kitCalcBMI(weightKg, heightCm);
    if (value == null) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '身高或体重超出可计算的范围（身高 30–250 厘米、体重 2–300 公斤）。',
      );
    }
    final level = kitBmiLevel(value);
    final range = level == null ? '' : '${level['range']}';
    return KitOutcome(
      ok: true,
      value: 'BMI ${kitFmtNum(value, 1)}',
      // ⚠️ **中性区间文案**（只给区间，不给评价标签；TOOL-AC-18）。
      note: '落在 $range（BMI = 体重(kg) ÷ 身高(m)²，按中国成人标准区间；'
          '这只是数值区间说明，不作健康结论）。',
    );
  }

  @override
  KitOutcome randomPick({required List<String> options, int? seed}) {
    if (options.isEmpty) {
      return const KitOutcome(ok: false, value: '', error: '至少给一个选项才选得出来。');
    }
    if (seed != null) {
      final picked = kitPickBySeed(options, seed);
      if (picked == null) {
        return const KitOutcome(ok: false, value: '', error: '这组选不了。');
      }
      return KitOutcome(
        ok: true,
        value: '${picked['item']}',
        note: '按种子 $seed 选的，同一个种子结果可复现。',
      );
    }
    final index = math.Random().nextInt(options.length);
    return KitOutcome(
      ok: true,
      value: options[index],
      note: '从 ${options.length} 个选项里随机选的；再说一次「换一个」可以重选。',
    );
  }

  @override
  KitOutcome finance(Map<String, Object> args) {
    final type = (_stringArg(args, 'type') ?? 'mortgage').toLowerCase();
    if (type == 'compound') return _compound(args);
    return _mortgage(args);
  }

  @override
  KitOutcome text(Map<String, Object> args) {
    final action = (_stringArg(args, 'action') ?? '').toLowerCase();
    final value = _stringArg(args, 'value') ?? '';
    switch (action) {
      case 'base64_encode':
        final r = devBase64Encode(value);
        if (r['ok'] != true) {
          return const KitOutcome(ok: false, value: '', error: '这段编不成 Base64。');
        }
        return KitOutcome(
          ok: true,
          value: '${r['out']}',
          note: 'Base64 编码（UTF-8 文本进、Base64 文本出）。',
        );
      case 'base64_decode':
        final r = devBase64Decode(value);
        if (r['ok'] != true) {
          return const KitOutcome(ok: false, value: '', error: '这段不是合法的 Base64，解不了。');
        }
        return KitOutcome(ok: true, value: '${r['out']}', note: 'Base64 解码。');
      case 'url_encode':
        final r = devUrlEncode(value);
        if (r['ok'] != true) {
          return const KitOutcome(ok: false, value: '', error: '这段编不成 URL 编码。');
        }
        return KitOutcome(
          ok: true,
          value: '${r['out']}',
          note: 'URL 编码（百分号转义）。',
        );
      case 'url_decode':
        final r = devUrlDecode(value);
        if (r['ok'] != true) {
          return const KitOutcome(ok: false, value: '', error: '这段不是合法的 URL 编码，解不了。');
        }
        return KitOutcome(ok: true, value: '${r['out']}', note: 'URL 解码。');
      case 'timestamp':
        return _timestamp(args, value);
      case 'radix':
        return _radix(args, value);
      case 'hash':
        final r = devHash(value, 'sha256');
        if (r['ok'] != true) {
          return const KitOutcome(ok: false, value: '', error: '这段算不出摘要。');
        }
        return KitOutcome(
          ok: true,
          value: '${r['hex']}',
          note: 'SHA-256 摘要（十六进制，${value.length} 个字符输入）。',
        );
      case 'uuid':
        final bytes = List<int>.generate(16, (_) => math.Random().nextInt(256));
        final r = devUuidV4(bytes);
        if (r['ok'] != true) {
          return const KitOutcome(ok: false, value: '', error: '生成不了 UUID。');
        }
        return KitOutcome(ok: true, value: '${r['uuid']}', note: '随机 UUID（v4）。');
      case 'json_format':
        final r = devJsonFormat(value, <String, dynamic>{'spaces': 2});
        if (r['ok'] != true) {
          return const KitOutcome(ok: false, value: '', error: '这段不是合法 JSON，格式化不了。');
        }
        return KitOutcome(
          ok: true,
          value: '${r['out']}',
          note: 'JSON 格式化（缩进两格）。',
        );
      default:
        return const KitOutcome(
          ok: false,
          value: '',
          error: '支持的文本操作：Base64 编解码、URL 编解码、时间戳、进制转换、哈希、UUID、JSON 格式化。',
        );
    }
  }

  /// 房贷（等额本息 / 等额本金）——走 L1 的 `kitMortgagePlan`。
  KitOutcome _mortgage(Map<String, Object> args) {
    final principal = _doubleArg(args, 'principal');
    final years = _doubleArg(args, 'years');
    final rate = _doubleArg(args, 'rate');
    if (principal == null || years == null || rate == null) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '房贷要三个数：贷款金额（元）、年限（年）、年利率（%）。',
      );
    }
    final method = (_stringArg(args, 'method') ?? 'equal_payment').toLowerCase();
    final plan = kitMortgagePlan(<String, dynamic>{
      'principal': principal,
      'years': years,
      'annualRate': rate,
      'method': method == 'equal_principal' ? 'principal' : 'equal',
    });
    if (plan == null) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '这几个数算不了（年限 1–50 年、年利率 0–30%）。',
      );
    }
    final months = plan['months']! as int;
    if (method == 'equal_principal') {
      return KitOutcome(
        ok: true,
        value: '等额本金：首月月供 ${_money(plan['first'])}，末月月供 ${_money(plan['last'])}，'
            '月供逐月递减',
        note: '总利息约 ${_money(plan['totalInterest'])}，总还款约 ${_money(plan['totalPay'])}；'
            '按 ${_trimNumber(rate)}% 年利率、${_trimNumber(years)} 年、$months 期测算'
            '（未计提前还款与浮动利率）。',
      );
    }
    return KitOutcome(
      ok: true,
      value: '等额本息：月供 ${_money(plan['first'])}，共 $months 期',
      note: '总还款约 ${_money(plan['totalPay'])}，其中利息约 ${_money(plan['totalInterest'])}；'
          '按 ${_trimNumber(rate)}% 年利率、${_trimNumber(years)} 年测算'
          '（未计提前还款与浮动利率）。',
    );
  }

  /// 复利定投 —— 走 L1 的 `kitInvestPlan`（**几何月率**口径）。
  KitOutcome _compound(Map<String, Object> args) {
    final monthly = _doubleArg(args, 'monthly');
    final years = _doubleArg(args, 'years');
    final rate = _doubleArg(args, 'rate');
    if (monthly == null || years == null || rate == null) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '定投要三个数：每月投入（元）、年限（年）、年化收益率（%）。',
      );
    }
    final plan = kitInvestPlan(<String, dynamic>{
      'monthly': monthly,
      'years': years,
      'annualRate': rate,
    });
    if (plan == null) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '这几个数算不了（年限 1–60 年、年化收益率 0–50%）。',
      );
    }
    return KitOutcome(
      ok: true,
      value: '按每月 ${_money(monthly)}、${_trimNumber(rate)}% 年化、'
          '${_trimNumber(years)} 年测算：期末约 ${_money(plan['future'])}',
      note: '本金合计 ${_money(plan['principal'])}，收益约 ${_money(plan['interest'])}；'
          '按每月复利一次测算，未计手续费与税费。',
    );
  }

  /// 时间戳换算。
  KitOutcome _timestamp(Map<String, Object> args, String value) {
    final direction = (_stringArg(args, 'direction') ?? 'to_unix').toLowerCase();
    if (direction == 'to_unix') {
      final r = devDateTimeToMs(value);
      if (r['ok'] != true) {
        return const KitOutcome(ok: false, value: '', error: '日期要写成 YYYY-MM-DD。');
      }
      final ms = coreJsNumber(r['ms']).toInt();
      return KitOutcome(
        ok: true,
        value: '${ms ~/ 1000}',
        note: '$value 的 Unix 时间戳（秒）。',
      );
    }
    final r = devTimestampToMs(value.trim(), <String, dynamic>{'unit': 's'});
    if (r['ok'] != true) {
      return const KitOutcome(ok: false, value: '', error: '时间戳要是一串数字。');
    }
    final ms = coreJsNumber(r['ms']).toInt();
    return KitOutcome(
      ok: true,
      value: kitYmd(DateTime.fromMillisecondsSinceEpoch(ms)),
      note: '时间戳 $value 对应的本地日期。',
    );
  }

  /// 进制转换。
  KitOutcome _radix(Map<String, Object> args, String value) {
    final fromBase = _intArg(args, 'fromBase') ?? 10;
    final toBase = _intArg(args, 'toBase') ?? 16;
    if (fromBase < 2 || fromBase > 36 || toBase < 2 || toBase > 36) {
      return const KitOutcome(ok: false, value: '', error: '进制要在 2 到 36 之间。');
    }
    final r = devRadixConvertTo(value.trim(), fromBase, toBase);
    if (r['ok'] != true) {
      return KitOutcome(
        ok: false,
        value: '',
        error: '「$value」不是 $fromBase 进制能表示的数。',
      );
    }
    return KitOutcome(
      ok: true,
      value: '${r['value']}',
      note: '$fromBase 进制 → $toBase 进制。',
    );
  }

  /// 单位 id 属于哪一类（**查 L1 的表**；找不到 → null）。
  String? _catOf(String unitId) {
    for (final cat in kitUnitCats()) {
      if (kitUnitOf(cat, unitId) != null) return cat;
    }
    return null;
  }

  /// 单位中文名（查不到 → 原样回显 id）。
  String _nameOf(String unitId) => _unitNames[unitId] ?? unitId;

  /// 是否货币相关（含汇率）。
  bool _isCurrency(String unit) {
    for (final hint in _currencyHints) {
      if (unit.contains(hint)) return true;
    }
    return false;
  }
}

/// 取字符串参数。
String? _stringArg(Map<String, Object> args, String key) {
  final value = args[key];
  if (value is String) return value;
  return null;
}

/// 取数值参数（数字或可解析的字符串）。
double? _doubleArg(Map<String, Object> args, String key) {
  final value = args[key];
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

/// 取整数参数。
int? _intArg(Map<String, Object> args, String key) {
  final value = args[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

/// 去掉多余的尾零（保留最多 4 位小数）。
String _trimNumber(double value) {
  if (value == value.roundToDouble() && value.abs() < 1e15) {
    return value.toStringAsFixed(0);
  }
  final text = value.toStringAsFixed(4);
  var trimmed = text;
  while (trimmed.contains('.') && trimmed.endsWith('0')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  if (trimmed.endsWith('.')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  return trimmed;
}

/// 金额格式（`¥` + 两位小数）。
String _money(Object? value) => '¥${coreJsNumber(value).toStringAsFixed(2)}';
