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
//   · 选择困难：候选走 L1 管线（`kitPrepareCandidates` 去重 → 上限裁剪，
//     超 20 个在 note 披露）；同种子可复现（L1 的 `kitPickBySeed`）；
//     不给种子 → 真随机（note 如实披露「换一个」不保证换得掉）；
//   · 金融计算走 L1 的 `kitMortgagePlan` / `kitInvestPlan`（**几何月率**口径）；
//   · 开发者文本族走 L1 的 `dev*` 函数（Base64 / URL / 时间戳 / 进制 /
//     哈希 / UUID / JSON 格式化）。
// ============================================================================

import 'dart:math' as math;

import '../core_logic/core/core.dart';
import '../core_logic/kit/dev_tools.dart';
import '../core_logic/kit/kinship.dart';
import '../core_logic/kit/kinship_data.dart';
import '../core_logic/kit/kit.dart';
import '../core_logic/kit/lunar.dart';
import 'data_repositories.dart';
import 'domain_models.dart';

/// 温度单位（非线性，单独算）。
const List<String> _temperatureUnits = <String>['c', 'f', 'k'];

/// 货币关键字（含汇率 → 如实拒绝）。
const List<String> _currencyHints = <String>[
  'usd',
  'cny',
  'rmb',
  'jpy',
  'eur',
  'gbp',
  'krw',
  'hkd',
  '美元',
  '人民币',
  '日元',
  '欧元',
  '英镑',
  '港币',
  '韩元',
  '汇率',
  '块钱',
  '块钱换',
];

/// L1 单位 id → 中文名（**仅用于展示**；换算本身一律走 L1 的表）。
const Map<String, String> kitUnitNames = <String, String>{
  'mm': '毫米',
  'cm': '厘米',
  'm': '米',
  'km': '千米',
  'in': '英寸',
  'ft': '英尺',
  'li': '市里',
  'chi': '市尺',
  'g': '克',
  'kg': '千克',
  't': '吨',
  'jin': '斤',
  'liang': '两',
  'lb': '磅',
  'oz': '盎司',
  'mm2': '平方毫米',
  'cm2': '平方厘米',
  'm2': '平方米',
  'km2': '平方千米',
  'mu': '亩',
  'ft2': '平方英尺',
  'ml': '毫升',
  'l': '升',
  'm3': '立方米',
  'gal': '加仑',
  'cup': '杯',
  'b': '字节',
  'kb': '千字节',
  'mb': '兆字节',
  'gb': '吉字节',
  'tb': '太字节',
  'ms': '毫秒',
  's': '秒',
  'min': '分钟',
  'h': '小时',
  'd': '天',
  'wk': '周',
  'c': '摄氏度',
  'f': '华氏度',
  'k': '开尔文',
};

/// L1 实装的 kit 纯计算服务。
class L1KitService implements KitService {
  /// 构造服务（**无状态**）。
  const L1KitService();

  @override
  KitOutcome convert({
    required String from,
    required String to,
    required double value,
  }) {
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
    if (_temperatureUnits.contains(lowerFrom) &&
        _temperatureUnits.contains(lowerTo)) {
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
        error:
            '换算表里没有「$from → $to」这一项，支持的单位是长度、重量、面积、体积、'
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
      return KitOutcome(ok: false, value: '', error: '「$from → $to」这一项换不出来。');
    }
    return KitOutcome(
      ok: true,
      value: '${kitFmtNum(result)} ${_nameOf(lowerTo)}',
      note: '按固定换算表算的（${_nameOf(lowerFrom)} → ${_nameOf(lowerTo)}），不含汇率。',
    );
  }

  @override
  KitOutcome dateDiff({required String from, required String to}) {
    final days = kitDaysFromToday(from, to);
    if (days == null) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '日期要写成 YYYY-MM-DD 才算得出间隔。',
      );
    }
    final weeks = days ~/ 7;
    final restDays = days - weeks * 7;
    final today = kitYmd(coreToday());
    final fromToday = kitDaysFromToday(today, from) ?? 0;
    final toToday = kitDaysFromToday(today, to) ?? 0;
    return KitOutcome(
      ok: true,
      value:
          '$from 到 $to 相隔 $days 天'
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
      note:
          '落在 $range（BMI = 体重(kg) ÷ 身高(m)²，按中国成人标准区间；'
          '这只是数值区间说明，不作健康结论）。',
    );
  }

  @override
  KitOutcome randomPick({required List<String> options, int? seed}) {
    if (options.isEmpty) {
      return const KitOutcome(ok: false, value: '', error: '至少给一个选项才选得出来。');
    }
    // ⚠️ B06-2：接 L1 候选管线（kitPrepareCandidates：**去重 → 上限裁剪**，
    //   F05-B8「同一个候选只算一次」，与小程序页面路径同源）；候选超
    //   kitMaxPickCandidates（20）个在 note **如实披露裁剪**，不默默丢。
    final prepared = kitPrepareCandidates(options);
    final items = (prepared['items']! as List).cast<String>();
    final total = prepared['total']! as int;
    final capped = prepared['capped'] == true;
    var head = '';
    if (total != options.length) {
      head += '重复候选只算一次（${options.length} → $total 个）；';
    }
    if (capped) {
      head += '候选共 $total 个，超出上限只取前 $kitMaxPickCandidates 个参与抽取；';
    }
    if (seed != null) {
      final picked = kitPickBySeed(items, seed);
      if (picked == null) {
        return const KitOutcome(ok: false, value: '', error: '这组选不了。');
      }
      return KitOutcome(
        ok: true,
        value: '${picked['item']}',
        note: '$head 按种子 $seed 选的，同一个种子结果可复现。',
      );
    }
    final index = math.Random().nextInt(items.length);
    return KitOutcome(
      ok: true,
      value: items[index],
      // ⚠️ 如实披露重抽语义：无种子的「换一个」是真随机重抽，**不保证**换得掉。
      note:
          '$head 从 $total 个候选里真随机抽的；再说一次「换一个」会重新随机抽'
          '一次，不保证换到不同的项。',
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
          return const KitOutcome(
            ok: false,
            value: '',
            error: '这段不是合法的 Base64，解不了。',
          );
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
          return const KitOutcome(
            ok: false,
            value: '',
            error: '这段不是合法的 URL 编码，解不了。',
          );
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
        return KitOutcome(
          ok: true,
          value: '${r['uuid']}',
          note: '随机 UUID（v4）。',
        );
      case 'json_format':
        final r = devJsonFormat(value, <String, dynamic>{'spaces': 2});
        if (r['ok'] != true) {
          return const KitOutcome(
            ok: false,
            value: '',
            error: '这段不是合法 JSON，格式化不了。',
          );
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
    final method = (_stringArg(args, 'method') ?? 'equal_payment')
        .toLowerCase();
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
        value:
            '等额本金：首月月供 ${_money(plan['first'])}，末月月供 ${_money(plan['last'])}，'
            '月供逐月递减',
        note:
            '总利息约 ${_money(plan['totalInterest'])}，总还款约 ${_money(plan['totalPay'])}；'
            '按 ${_trimNumber(rate)}% 年利率、${_trimNumber(years)} 年、$months 期测算'
            '（未计提前还款与浮动利率）。',
      );
    }
    return KitOutcome(
      ok: true,
      value: '等额本息：月供 ${_money(plan['first'])}，共 $months 期',
      note:
          '总还款约 ${_money(plan['totalPay'])}，其中利息约 ${_money(plan['totalInterest'])}；'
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
    if (monthly < 0 || monthly > kitInvestMaxMonthly) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: kitInvestAmountError,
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
        error: '年限换算成月后四舍五入，至少 1 期，最长 60 年。年化收益率须在 0–50% 之间。',
      );
    }
    return KitOutcome(
      ok: true,
      value:
          '按每月 ${_money(monthly)}、${_trimNumber(rate)}% 年化、'
          '${_trimNumber(years)} 年测算：期末约 ${_money(plan['future'])}',
      note:
          '本金合计 ${_money(plan['principal'])}，收益约 ${_money(plan['interest'])}；'
          '按月复利，共 ${plan['months']} 期，未计手续费与税费。',
    );
  }

  /// 时间戳换算。
  KitOutcome _timestamp(Map<String, Object> args, String value) {
    final direction = (_stringArg(args, 'direction') ?? 'to_unix')
        .toLowerCase();
    if (direction == 'to_unix') {
      final r = devDateTimeToMs(value);
      if (r['ok'] != true) {
        return const KitOutcome(
          ok: false,
          value: '',
          error: '日期要写成 YYYY-MM-DD。',
        );
      }
      final ms = coreJsNumber(r['ms']).toInt();
      return KitOutcome(
        ok: true,
        value: '${ms ~/ 1000}',
        note: '$value 的 Unix 时间戳（秒）。',
      );
    }
    // ⚠️ B06-1：**不硬传 unit:'s'** —— 按 L1 位数规则解析（≤10 位按秒、
    //   >10 位按毫秒，不猜；dev_tools.dart 的权威实现），并在 note 如实披露
    //   本次采用的单位。旧实现把 13 位毫秒时间戳乘 1000 → 算出错误日期还出
    //   ok 卡。
    final r = devTimestampToMs(value.trim());
    if (r['ok'] != true) {
      return const KitOutcome(ok: false, value: '', error: '时间戳要是一串数字。');
    }
    final ms = coreJsNumber(r['ms']).toInt();
    final bySeconds = r['unit']?.toString() == 's';
    return KitOutcome(
      ok: true,
      value: kitYmd(DateTime.fromMillisecondsSinceEpoch(ms)),
      note:
          '时间戳 $value 按${bySeconds ? '秒' : '毫秒'}解析'
          '（位数规则：≤10 位按秒、>10 位按毫秒），对应的本地日期。',
    );
  }

  /// 进制转换。
  KitOutcome _radix(Map<String, Object> args, String value) {
    // ⚠️ C04-2：进制域检查对齐 L1 支持集（devRadixBases = 2/8/10/16/32/36），
    //   不再用 2..36 宽域误导（fromBase=3 必失败却报「不是 3 进制能表示的数」）；
    //   `_intArg` 解析失败 → 如实报错，**不静默折缺省 10**（避免按错误进制
    //   「成功」转换的歧路；权威实现表外报 E_RADIX）。
    final fromBase = _intArg(args, 'fromBase');
    final toBase = _intArg(args, 'toBase');
    if (fromBase == null ||
        toBase == null ||
        !devRadixBases.contains(fromBase) ||
        !devRadixBases.contains(toBase)) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '进制只支持 2/8/10/16/32/36。',
      );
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
  String _nameOf(String unitId) => kitUnitNames[unitId] ?? unitId;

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

// ============================================================================
// 批 8 补齐：农历与亲戚关系族的 L1 实装（AI 侧现由 `kit.life` 的 `lunar` / `kinship` 动作承载）
// ----------------------------------------------------------------------------
// 【为什么这两族不走 `KitService` 端口】
//   `lib/agent/data_repositories.dart` 的 `KitService` 端口**不在本席的可写
//   范围**（本批可写：l1_kit_service / kit_tools / 注册表）→ 这两族是
//   **无状态纯计算**，直接调 `core_logic/kit/` 的 L1 实现（与其它六族**同源、
//   同纪律**：查表、不出网、不另造第二套算法）。
//
// 【口径】
//   · 农历：**查表法**（表外一律如实报不支持，**不猜、不给近似值**；
//     TOOL-AC-20）；
//   · 亲戚关系：**词表驱动**（L1 只认原子 id / 词条 id，中文在
//     `core_logic/kit/kinship_data.dart`）；算不了 / 超 4 层 / 词表外
//     → **如实失败**，不给空白。
// ============================================================================

/// 干支 60（0 = 甲子）。
const List<String> _lunarGanzhiNames = <String>[
  '甲子',
  '乙丑',
  '丙寅',
  '丁卯',
  '戊辰',
  '己巳',
  '庚午',
  '辛未',
  '壬申',
  '癸酉',
  '甲戌',
  '乙亥',
  '丙子',
  '丁丑',
  '戊寅',
  '己卯',
  '庚辰',
  '辛巳',
  '壬午',
  '癸未',
  '甲申',
  '乙酉',
  '丙戌',
  '丁亥',
  '戊子',
  '己丑',
  '庚寅',
  '辛卯',
  '壬辰',
  '癸巳',
  '甲午',
  '乙未',
  '丙申',
  '丁酉',
  '戊戌',
  '己亥',
  '庚子',
  '辛丑',
  '壬寅',
  '癸卯',
  '甲辰',
  '乙巳',
  '丙午',
  '丁未',
  '戊申',
  '己酉',
  '庚戌',
  '辛亥',
  '壬子',
  '癸丑',
  '甲寅',
  '乙卯',
  '丙辰',
  '丁巳',
  '戊午',
  '己未',
  '庚申',
  '辛酉',
  '壬戌',
  '癸亥',
];

/// 生肖 12（0 = 鼠；= 干支序号 % 12）。
const List<String> _lunarZodiacNames = <String>[
  '鼠',
  '牛',
  '虎',
  '兔',
  '龙',
  '蛇',
  '马',
  '羊',
  '猴',
  '鸡',
  '狗',
  '猪',
];

/// 节气 24（**公历年内时间序**：0 小寒 … 23 冬至；与 L1 的表序一致）。
const List<String> _lunarTermNames = <String>[
  '小寒',
  '大寒',
  '立春',
  '雨水',
  '惊蛰',
  '春分',
  '清明',
  '谷雨',
  '立夏',
  '小满',
  '芒种',
  '夏至',
  '小暑',
  '大暑',
  '立秋',
  '处暑',
  '白露',
  '秋分',
  '寒露',
  '霜降',
  '立冬',
  '小雪',
  '大雪',
  '冬至',
];

/// 农历月名（下标 = 农历月号 1..12；十一月 = 冬月，十二月 = 腊月）。
const List<String> _lunarMonthNames = <String>[
  '',
  '正月',
  '二月',
  '三月',
  '四月',
  '五月',
  '六月',
  '七月',
  '八月',
  '九月',
  '十月',
  '冬月',
  '腊月',
];

/// 农历日名（下标 = 农历日号 1..30）。
const List<String> _lunarDayNames = <String>[
  '',
  '初一',
  '初二',
  '初三',
  '初四',
  '初五',
  '初六',
  '初七',
  '初八',
  '初九',
  '初十',
  '十一',
  '十二',
  '十三',
  '十四',
  '十五',
  '十六',
  '十七',
  '十八',
  '十九',
  '二十',
  '廿一',
  '廿二',
  '廿三',
  '廿四',
  '廿五',
  '廿六',
  '廿七',
  '廿八',
  '廿九',
  '三十',
];

/// 十二星座（0 = 白羊，按黄道顺序）。
const List<String> _lunarConstellationNames = <String>[
  '白羊',
  '金牛',
  '双子',
  '巨蟹',
  '狮子',
  '处女',
  '天秤',
  '天蝎',
  '射手',
  '摩羯',
  '水瓶',
  '双鱼',
];

/// 公历日期的**严格格式**（`YYYY-MM-DD`；4 位年 / 2 位月 / 2 位日）。
///
/// ⚠️ **格式非法 → 追问一次**（不猜）；**格式合法但日期不存在** → 如实失败。
final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// 纯计算结果状态。
enum KitComputeStatus {
  /// 成功。
  ok,

  /// 需追问（歧义阶梯第 2 级：缺必填 / 语义不明 → **追问一次**）。
  needsInput,

  /// 失败（如实报不支持；**不猜、不给近似值**）。
  failed,
}

/// 纯计算结果（**三态**）。
class KitComputeOutcome<T> {
  /// 构造成功结果。
  const KitComputeOutcome.ok(T value, {this.note})
    : status = KitComputeStatus.ok,
      data = value,
      error = null,
      question = null,
      field = null;

  /// 构造需追问结果。
  const KitComputeOutcome.needsInput(this.question, {this.field})
    : status = KitComputeStatus.needsInput,
      data = null,
      note = null,
      error = null;

  /// 构造失败结果。
  const KitComputeOutcome.failed(this.error)
    : status = KitComputeStatus.failed,
      data = null,
      note = null,
      question = null,
      field = null;

  /// 结果状态。
  final KitComputeStatus status;

  /// 成功时的结构化数据。
  final T? data;

  /// 口径说明（成功时随卡披露）。
  final String? note;

  /// 失败原因（失败时随卡呈现）。
  final String? error;

  /// 追问文案（需追问时）。
  final String? question;

  /// 追问的字段名（需追问时）。
  final String? field;
}

/// 农历查询结果（结构化；**展示用**）。
class LunarResult {
  /// 构造农历查询结果。
  const LunarResult({
    required this.iso,
    required this.lunarYear,
    required this.lunarMonth,
    required this.lunarDay,
    required this.isLeapMonth,
    required this.ganzhiYear,
    required this.ganzhiMonth,
    required this.ganzhiDay,
    required this.zodiac,
    required this.termToday,
    required this.termPrev,
    required this.termPrevDays,
    required this.termNext,
    required this.termNextDays,
    required this.constellation,
  });

  /// 公历日期（`YYYY-MM-DD`）。
  final String iso;

  /// 农历年（如 `2026`）。
  final int lunarYear;

  /// 农历月号（1..12）。
  final int lunarMonth;

  /// 农历日号（1..30）。
  final int lunarDay;

  /// 是否闰月。
  final bool isLeapMonth;

  /// 年柱（干支）。
  final String ganzhiYear;

  /// 月柱（干支；**节气月柱**口径）。
  final String ganzhiMonth;

  /// 日柱（干支）。
  final String ganzhiDay;

  /// 生肖。
  final String zodiac;

  /// 当天的节气名（**不是节气日则为空串**）。
  final String termToday;

  /// **所在节气**名（当天之前最近的那个节气；引擎 `prevTermIndex`）。
  ///
  /// ⚠️ **引擎口径**：节气表按**公历年**逐张存 24 个 → 年初几天（还没到本年
  ///   第一个节气「小寒」）**表内没有上一个节气** → 空串（**如实空着，不外推**）。
  final String termPrev;

  /// 距**所在节气**的天数（引擎 `prevTermDays`；-1 = 表内没有）。
  final int termPrevDays;

  /// 下一个节气名（本年表内没有则空串 → 跨年）。
  final String termNext;

  /// 距下一个节气的天数（-1 = 无）。
  final int termNextDays;

  /// 星座。
  final String constellation;

  /// 农历日期文字（含闰月标记）。
  String get lunarText {
    final month = lunarMonth >= 1 && lunarMonth < _lunarMonthNames.length
        ? _lunarMonthNames[lunarMonth]
        : '$lunarMonth 月';
    final day = lunarDay >= 1 && lunarDay < _lunarDayNames.length
        ? _lunarDayNames[lunarDay]
        : '$lunarDay 日';
    return '${isLeapMonth ? '闰' : ''}$month$day';
  }
}

/// L1 农历服务（**查表**；表外 / 不存在日期如实报不支持 —— TOOL-AC-20）。
class L1LunarService {
  /// 构造服务（**无状态**）。
  const L1LunarService();

  /// 查农历。
  ///
  /// [date] 公历日期（`YYYY-MM-DD`）；**null / 空** → [todayIso]（设备本地今天）。
  /// [todayIso] 设备本地今天（由调用方给，**不另造时钟**）。
  ///
  /// ⚠️ **TOOL-AC-20 硬要求**：
  ///   · **格式非法**（不是 `YYYY-MM-DD`）→ **追问一次**（不猜）；
  ///   · 格式合法但**这一天不存在**（如 `2026-02-30`）→ 如实失败；
  ///   · **表外**（1900-01-31 ~ 2100-12-31 之外）→ 如实失败；
  ///   · 任何失败**都不给近似值**（不猜、不回落成今天）。
  KitComputeOutcome<LunarResult> lunar({String? date, String? todayIso}) {
    final text = (date ?? '').trim();
    if (text.isEmpty) {
      final today = (todayIso ?? '').trim();
      if (today.isEmpty) {
        return const KitComputeOutcome<LunarResult>.failed(
          '不知道要查哪一天，说个日期（YYYY-MM-DD）就行。',
        );
      }
      return _lunarOf(today);
    }
    final matched = _isoDatePattern.firstMatch(text);
    if (matched == null) {
      return const KitComputeOutcome<LunarResult>.needsInput(
        '日期要写成 YYYY-MM-DD（比如 2026-02-28），要查哪一天？',
        field: 'date',
      );
    }
    final year = int.parse(matched.group(1)!);
    final month = int.parse(matched.group(2)!);
    final day = int.parse(matched.group(3)!);
    if (!lunarIsValidYmd(year, month, day)) {
      return KitComputeOutcome<LunarResult>.failed(
        '公历里没有 $year 年 $month 月 $day 日这一天，换个存在的日期再算。',
      );
    }
    return _lunarOf(text);
  }

  /// 按 `YYYY-MM-DD` 查（**已确认是合法日期**）。
  KitComputeOutcome<LunarResult> _lunarOf(String iso) {
    final parts = iso.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final day = int.parse(parts[2]);
    final raw = lunarFromDate(year, month, day);
    if (raw['ok'] != true) {
      final err = raw['err'];
      if (err == 'E_LUNAR_DATE') {
        return KitComputeOutcome<LunarResult>.failed(
          '公历里没有 $year 年 $month 月 $day 日这一天，换个存在的日期再算。',
        );
      }
      return KitComputeOutcome<LunarResult>.failed(
        '农历数据表只覆盖 1900-01-31 ~ 2100-12-31，$iso 超范围了，算不了。',
      );
    }
    final ganzhiYear = _lunarGanzhiNames[(raw['ganzhiYear']! as int) % 60];
    final ganzhiMonthIndex = raw['ganzhiMonth']! as int;
    final ganzhiDayIndex = raw['ganzhiDay']! as int;
    final termIndex = raw['termIndex']! as int;
    final prevTermIndex = raw['prevTermIndex']! as int;
    final prevTermDays = raw['prevTermDays']! as int;
    final nextTermIndex = raw['nextTermIndex']! as int;
    final nextTermDays = raw['nextTermDays']! as int;
    return KitComputeOutcome<LunarResult>.ok(
      LunarResult(
        iso: iso,
        lunarYear: raw['lunarYear']! as int,
        lunarMonth: raw['lunarMonth']! as int,
        lunarDay: raw['lunarDay']! as int,
        isLeapMonth: raw['isLeapMonth']! as bool,
        ganzhiYear: ganzhiYear,
        // ⚠️ 月柱 / 日柱在 L1 里是**序号**；表外（-1）→ 如实给空串，不硬凑。
        ganzhiMonth: ganzhiMonthIndex >= 0
            ? _lunarGanzhiNames[ganzhiMonthIndex % 60]
            : '',
        ganzhiDay: ganzhiDayIndex >= 0
            ? _lunarGanzhiNames[ganzhiDayIndex % 60]
            : '',
        zodiac: _lunarZodiacNames[(raw['zodiac']! as int) % 12],
        termToday: termIndex >= 0 ? _lunarTermNames[termIndex] : '',
        // ⚠️ **所在节气**：引擎给的**上一个**节气（表内没有就是没有 → 空串，
        //   **不外推、不编**）。
        termPrev: prevTermIndex >= 0 ? _lunarTermNames[prevTermIndex] : '',
        termPrevDays: prevTermDays,
        termNext: nextTermIndex >= 0 ? _lunarTermNames[nextTermIndex] : '',
        termNextDays: nextTermDays,
        constellation:
            _lunarConstellationNames[(raw['constellation']! as int) % 12],
      ),
      note:
          '农历年与生肖以正月初一为界；干支月按节气（八字口径），年柱与月柱的年界不同。'
          '星座分界按主流口径，边界日各网站略有差异。数据表覆盖 1900-01-31 ~ 2100-12-31。',
    );
  }
}

/// 亲戚关系查询结果（结构化；**展示用**）。
class KinshipResult {
  /// 构造亲戚关系查询结果。
  const KinshipResult({
    required this.callLabel,
    required this.call,
    required this.reverseLabel,
    required this.reverseCall,
    required this.chainText,
    required this.termIds,
    required this.reverseIds,
    required this.reverseSupported,
  });

  /// 「我该叫他 / 她」的行标题。
  final String callLabel;

  /// 我该叫他 / 她什么（**可能多档**）。
  final String call;

  /// 「他 / 她该叫我」的行标题。
  final String reverseLabel;

  /// 他 / 她该叫我什么（**可能多档**；不支持时给如实说明）。
  final String reverseCall;

  /// 关系链文字（如「爸爸的哥哥」）。
  final String chainText;

  /// 主词条 id 列表（**L1 口径**；调试 / 二次消费用）。
  final List<String> termIds;

  /// 反向词条 id 列表（**L1 口径**）。
  final List<String> reverseIds;

  /// 反向是否可算（`reverseOk`）。
  final bool reverseSupported;
}

/// L1 亲戚关系服务（**词表驱动**；算不了如实说 —— 不猜、不给空白）。
class L1KinshipService {
  /// 构造服务（**无状态**）。
  const L1KinshipService();

  /// 算称呼。
  ///
  /// [chain] 对话入参的**步进词**（中文，如「爸爸」「哥哥」）、**称呼别名**
  /// （如「姥爷」「伯伯」，C04-1 移植自小程序 ALIASES）或**原子键**
  /// （`f` / `m` / `ob` / `lb` / `os` / `ls` / `xb` / `xs` / `h` / `w` /
  /// `s` / `d`）。
  /// [mySex] 我方性别（1 男 / 0 女 / -1 未知）。
  ///
  /// ⚠️ **中文 → 原子的映射只此一处**：先查**称呼别名表**
  ///   （`kinTermAliases`，命中 → `kinChainOfTerm` 展开成原子链，可能多段），
  ///   再查**步进词表**（`kinChainAliases`，一词一原子）；L1 只认原子 id。
  ///   两条表的先后**不影响结果**（同义项展开后同一条链，如「丈夫」两表都有）。
  KitComputeOutcome<KinshipResult> kinship({
    required List<String> chain,
    int mySex = kinSexUnknown,
  }) {
    // ① 中文 → 原子 id（**映射只此一处**）。
    //    ⚠️ **空段忽略**（有意归一化，不改行为）：链里的空串 / 纯空白段跳过
    //      （`["f",""]` 按 `["f"]` 算）——与 JS 的串入参口径一致
    //      （`split(',').map(trim).filter(Boolean)` 也会过滤空段）。
    //      → 空段**不报错**；**非空且不认识**的词才如实失败。
    final atoms = <String>[];
    for (final raw in chain) {
      final text = raw.trim();
      if (text.isEmpty) continue;
      // ①-a **称呼别名**（「姥爷」「伯伯」…）→ 词条 id → 规范原子链。
      //   ⚠️ 一个别名可展开**多段**（「姥爷」= `K.ANC_MF` = `m,f`）。
      final termId = kinTermAliases[text];
      if (termId != null) {
        final canonical = kinChainOfTerm(termId);
        if (canonical.isNotEmpty) {
          atoms.addAll(canonical.split(',').map((String s) => s.trim()));
          continue;
        }
        // 词条存在但链为空 = 只有 `K.SELF` → 当作空段（自己），不报错。
        continue;
      }
      final alias = kinChainAliases[text];
      if (alias != null) {
        atoms.add(alias);
        continue;
      }
      if (kinAtoms.containsKey(text)) {
        atoms.add(text);
        continue;
      }
      return KitComputeOutcome<KinshipResult>.failed(
        '${kinErrText[kinErrAtom]}「$text」不认识。'
        '可以说：${kinChainAliases.keys.join('、')}；'
        '也可以直接说称呼：${kinTermAliases.keys.join('、')}。',
      );
    }

    // ② 交给 L1（**词表真相源**；算不出 / 超 4 层 / 词表外 → 如实失败）。
    final resolved = kinResolve(atoms, mySex: mySex);
    if (resolved['ok'] != true) {
      final err = resolved['err']! as String;
      return KitComputeOutcome<KinshipResult>.failed(kinErrText[err] ?? err);
    }

    final termIds = (resolved['termIds']! as List<Object?>).cast<String>();
    final reverseIds = (resolved['reverseIds']! as List<Object?>)
        .cast<String>();
    final reverseSupported = resolved['reverseOk']! as bool;
    final sex = resolved['sex']! as int;
    final callLabel = switch (sex) {
      1 => '我该叫他',
      0 => '我该叫她',
      _ => '我该叫他/她',
    };
    final reverseLabel = switch (sex) {
      1 => '他该叫我',
      0 => '她该叫我',
      _ => '他/她该叫我',
    };
    return KitComputeOutcome<KinshipResult>.ok(
      KinshipResult(
        callLabel: callLabel,
        call: _joinTerms(termIds),
        reverseLabel: reverseLabel,
        reverseCall: reverseIds.isEmpty ? '这一层暂时不支持反查' : _joinTerms(reverseIds),
        chainText: _chainText(resolved['chain']! as String),
        termIds: termIds,
        reverseIds: reverseIds,
        reverseSupported: reverseSupported,
      ),
      note: '$kinNoteScope$kinNoteAssumption',
    );
  }

  /// 词条 id 列表 → 中文（多档用「或」连接）。
  String _joinTerms(List<String> ids) =>
      ids.map((String id) => kinTerms[id] ?? id).join('或');

  /// 规范关系链 → 中文文字（如「爸爸的哥哥」）。
  String _chainText(String canonical) {
    if (canonical.isEmpty) return kinTerms['K.SELF'] ?? '自己';
    return canonical
        .split(',')
        .map((String atom) => kinAtomNames[atom] ?? atom)
        .join('的');
  }
}
