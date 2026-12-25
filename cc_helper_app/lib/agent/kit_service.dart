// ============================================================================
// agent/kit_service.dart —— kit 纯计算服务（**过渡期最小实现**）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §7（kit 计算/查询子集，AI 侧合并为 4 个工具 / 29 个动作；**图像族与二维码不纳入**）
//       + docs/requirements/kit/prd.md（KIT-B15 单位换算 / KIT-B16 日期间隔 /
//         KIT-B17 BMI / KIT-B18 选择困难）+ §7（金融计算 / 开发者文本族）
//
// 【范围】
//   · **注册表已含 kit 计算/查询能力**：AI 侧合并为 `kit.calc` / `kit.finance` /
//     `kit.text` / `kit.life` 4 个工具、共 29 个动作；交互型 5 个工具仅保留 UI；
//   · ⚠️ **本文件只保留六族过渡实现**（换算 · 日期间隔 · BMI · 选择困难 ·
//     金融计算 · 开发者文本族）：农历 / 亲戚称呼 / 随机类动作的实装在
//     `agent/l1_kit_service.dart`（`L1KinshipService` / `L1LunarService`），
//     **本文件不实现这些族**（保留不删，供过渡期调用与单测使用）；
//   · **不纳入**：图像四族 + 二维码（AD-009 定格）
//
// 【过渡期声明】
//   本文件是**批 2 过渡期的最小实现**；L1 实例的 `core_logic/kit/kit.dart`
//   （L1 `kit.js` 八族子集移植 + 金样本对照）就绪后，由适配器替换本实现，
//   工具层接口不变（口径以金样本为准，**不一致即移植缺陷**）。
//
// 【纪律】
//   · 纯计算、**零出网**；输入输出皆文本；
//   · **换算表不含汇率**（TOOL-AC-19：如实说明，不编造数值）；
//   · BMI 只给**数值 + 中性区间文案**，不出现「超重 / 肥胖 / 偏瘦」类评价标签
//     （weight B5.7 / TOOL-AC-18）；
//   · 表外 / 不存在如实报不支持，**不猜**。
// ============================================================================

import 'dart:convert';
import 'dart:math' as math;

import 'data_repositories.dart';
import 'date_utils.dart';
import 'domain_models.dart';

/// 单位维度。
enum _Dimension {
  /// 长度。
  length,

  /// 重量。
  weight,

  /// 面积。
  area,

  /// 体积。
  volume,

  /// 存储容量。
  storage,

  /// 时间。
  time,
}

/// 单位定义（线性单位用 [factor] 相对基准）。
class _UnitDef {
  const _UnitDef(this.id, this.name, this.dimension, this.factor);

  /// 单位 id。
  final String id;

  /// 单位名（中文）。
  final String name;

  /// 所属维度。
  final _Dimension dimension;

  /// 相对基准的换算系数（温度维度不用）。
  final double factor;
}

/// 可换算单位表（**不含汇率**；TOOL-AC-19）。
const List<_UnitDef> _units = <_UnitDef>[
  // 长度（基准 = 米）
  _UnitDef('mm', '毫米', _Dimension.length, 0.001),
  _UnitDef('cm', '厘米', _Dimension.length, 0.01),
  _UnitDef('m', '米', _Dimension.length, 1),
  _UnitDef('km', '千米', _Dimension.length, 1000),
  _UnitDef('in', '英寸', _Dimension.length, 0.0254),
  _UnitDef('ft', '英尺', _Dimension.length, 0.3048),
  _UnitDef('mi', '英里', _Dimension.length, 1609.344),
  // 重量（基准 = 千克）
  _UnitDef('mg', '毫克', _Dimension.weight, 0.000001),
  _UnitDef('g', '克', _Dimension.weight, 0.001),
  _UnitDef('kg', '千克', _Dimension.weight, 1),
  _UnitDef('t', '吨', _Dimension.weight, 1000),
  _UnitDef('jin', '斤', _Dimension.weight, 0.5),
  _UnitDef('lb', '磅', _Dimension.weight, 0.45359237),
  _UnitDef('oz', '盎司', _Dimension.weight, 0.028349523125),
  // 面积（基准 = 平方米）
  _UnitDef('cm2', '平方厘米', _Dimension.area, 0.0001),
  _UnitDef('m2', '平方米', _Dimension.area, 1),
  _UnitDef('km2', '平方千米', _Dimension.area, 1000000),
  _UnitDef('mu', '亩', _Dimension.area, 2000 / 3),
  _UnitDef('ha', '公顷', _Dimension.area, 10000),
  _UnitDef('ft2', '平方英尺', _Dimension.area, 0.09290304),
  _UnitDef('in2', '平方英寸', _Dimension.area, 0.00064516),
  // 体积（基准 = 升）
  _UnitDef('ml', '毫升', _Dimension.volume, 0.001),
  _UnitDef('l', '升', _Dimension.volume, 1),
  _UnitDef('m3', '立方米', _Dimension.volume, 1000),
  _UnitDef('cup', '杯', _Dimension.volume, 0.24),
  _UnitDef('tbsp', '汤匙', _Dimension.volume, 0.015),
  // 存储（基准 = 字节，1024 进位）
  _UnitDef('b', '字节', _Dimension.storage, 1),
  _UnitDef('kb', '千字节', _Dimension.storage, 1024),
  _UnitDef('mb', '兆字节', _Dimension.storage, 1024 * 1024),
  _UnitDef('gb', '吉字节', _Dimension.storage, 1024 * 1024 * 1024),
  _UnitDef('tb', '太字节', _Dimension.storage, 1024 * 1024 * 1024 * 1024),
  // 时间（基准 = 秒）
  _UnitDef('s', '秒', _Dimension.time, 1),
  _UnitDef('min', '分钟', _Dimension.time, 60),
  _UnitDef('h', '小时', _Dimension.time, 3600),
  _UnitDef('d', '天', _Dimension.time, 86400),
  _UnitDef('w', '周', _Dimension.time, 604800),
];

/// 温度单位（单独处理，非线性）。
const List<String> _temperatureUnits = <String>['c', 'f', 'k'];

/// 货币关键字（**换算表不含汇率** → 如实拒绝）。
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

/// 过渡期 kit 纯计算服务。
///
/// ⚠️ **⚠️ 仅限本实现自身的历史单测；不得用于生产、不得用于新测试。**
///   · 生产绑定是 `agent/l1_kit_service.dart` 的 `L1KitService`
///     （`persisted_data.dart` 的 `buildPersistedToolServices` 注入）；
///   · 本实现与 L1 **已实质漂移**（换算表含 `mi` / `mg` / `ha` / `in2` /
///     `tbsp`，而 L1 是 `li` / `chi` / `liang` / `gal` / `wk`；小数位与文案也
///     各自一套）——新测试挂在它上面 = **测的不是生产代码**（B06-3 / C11-1）；
///   · 新增 kit 工具级测试请用 `L1KitService`（见 `test/agent/kit_tools_test.dart`
///     与 `test/agent/kit_lunar_kinship_tools_test.dart` 的换挂）。
class TransitionalKitService implements KitService {
  /// 构造服务。
  const TransitionalKitService();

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
    if (_temperatureUnits.contains(lowerFrom) &&
        _temperatureUnits.contains(lowerTo)) {
      final celsius = lowerFrom == 'c'
          ? value
          : lowerFrom == 'f'
          ? (value - 32) * 5 / 9
          : value - 273.15;
      final result = lowerTo == 'c'
          ? celsius
          : lowerTo == 'f'
          ? celsius * 9 / 5 + 32
          : celsius + 273.15;
      return KitOutcome(
        ok: true,
        value: '${_trimNumber(result)} °${lowerTo.toUpperCase()}',
        note: '温度换算按公式换算，不含风速、湿度等环境影响。',
      );
    }
    final fromUnit = _unitOf(lowerFrom);
    final toUnit = _unitOf(lowerTo);
    if (fromUnit == null || toUnit == null) {
      return KitOutcome(
        ok: false,
        value: '',
        error:
            '换算表里没有「$from → $to」这一项，支持的单位是长度、重量、面积、体积、'
            '温度、存储和时间的常用单位（不含汇率）。',
      );
    }
    if (fromUnit.dimension != toUnit.dimension) {
      return KitOutcome(
        ok: false,
        value: '',
        error: '「$from」和「$to」不是同一类单位，换不到一起。',
      );
    }
    final result = value * fromUnit.factor / toUnit.factor;
    return KitOutcome(
      ok: true,
      value: '${_trimNumber(result)} ${toUnit.name}',
      note: '按固定换算表算的（${fromUnit.name} → ${toUnit.name}），不含汇率。',
    );
  }

  @override
  KitOutcome dateDiff({required String from, required String to}) {
    final start = parseIsoDate(from);
    final end = parseIsoDate(to);
    if (start == null || end == null) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: '日期要写成 YYYY-MM-DD 才算得出间隔。',
      );
    }
    final days = daysBetween(start, end);
    final weeks = days ~/ 7;
    final restDays = days - weeks * 7;
    final today = DateTime.now();
    final fromToday = daysBetween(today, start);
    final toToday = daysBetween(today, end);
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
    final meters = heightCm / 100;
    final value = weightKg / (meters * meters);
    final rounded = (value * 10).round() / 10;
    return KitOutcome(
      ok: true,
      value: 'BMI ${_trimNumber(rounded)}',
      note:
          '落在 ${bmiBand(rounded)}（BMI = 体重(kg) ÷ 身高(m)²，按中国成人标准区间；'
          '这只是数值区间说明，不作健康结论）。',
    );
  }

  @override
  KitOutcome randomPick({required List<String> options, int? seed}) {
    if (options.isEmpty) {
      return const KitOutcome(ok: false, value: '', error: '至少给一个选项才选得出来。');
    }
    final random = seed == null ? math.Random() : math.Random(seed);
    final picked = options[random.nextInt(options.length)];
    return KitOutcome(
      ok: true,
      value: picked,
      note: seed == null
          ? '从 ${options.length} 个选项里随机选的；再说一次「换一个」可以重选。'
          : '按种子 $seed 选的，同一个种子结果可复现。',
    );
  }

  @override
  KitOutcome finance(Map<String, Object> args) {
    final type = _stringArg(args, 'type') ?? 'mortgage';
    if (type == 'compound') {
      return _compound(args);
    }
    return _mortgage(args);
  }

  @override
  KitOutcome text(Map<String, Object> args) {
    final action = (_stringArg(args, 'action') ?? '').toLowerCase();
    final value = _stringArg(args, 'value') ?? '';
    switch (action) {
      case 'base64_encode':
        return KitOutcome(
          ok: true,
          value: base64.encode(utf8.encode(value)),
          note: 'Base64 编码（UTF-8 文本进、Base64 文本出）。',
        );
      case 'base64_decode':
        try {
          final decoded = utf8.decode(base64.decode(value.trim()));
          return KitOutcome(ok: true, value: decoded, note: 'Base64 解码。');
        } on Object {
          return const KitOutcome(
            ok: false,
            value: '',
            error: '这段不是合法的 Base64，解不了。',
          );
        }
      case 'url_encode':
        return KitOutcome(
          ok: true,
          value: Uri.encodeComponent(value),
          note: 'URL 编码（百分号转义）。',
        );
      case 'url_decode':
        try {
          return KitOutcome(
            ok: true,
            value: Uri.decodeComponent(value),
            note: 'URL 解码。',
          );
        } on Object {
          return const KitOutcome(
            ok: false,
            value: '',
            error: '这段不是合法的 URL 编码，解不了。',
          );
        }
      case 'timestamp':
        return _timestamp(args, value);
      case 'radix':
        return _radix(args, value);
      case 'hash':
        return KitOutcome(
          ok: true,
          value: sha256Hex(value),
          note: 'SHA-256 摘要（十六进制，${value.length} 个字符输入）。',
        );
      case 'uuid':
        return KitOutcome(ok: true, value: _uuidV4(), note: '随机 UUID（v4）。');
      case 'json_format':
        try {
          final decoded = jsonDecode(value);
          return KitOutcome(
            ok: true,
            value: const JsonEncoder.withIndent('  ').convert(decoded),
            note: 'JSON 格式化（缩进两格）。',
          );
        } on Object {
          return const KitOutcome(
            ok: false,
            value: '',
            error: '这段不是合法 JSON，格式化不了。',
          );
        }
      default:
        return const KitOutcome(
          ok: false,
          value: '',
          error: '支持的文本操作：Base64 编解码、URL 编解码、时间戳、进制转换、哈希、UUID、JSON 格式化。',
        );
    }
  }

  /// 房贷计算（等额本息 / 等额本金）。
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
    if (principal <= 0 || years <= 0) {
      return const KitOutcome(ok: false, value: '', error: '贷款金额和年限都要大于 0。');
    }
    final months = (years * 12).round();
    final monthlyRate = rate / 100 / 12;
    final method = (_stringArg(args, 'method') ?? 'equal_payment')
        .toLowerCase();
    if (method == 'equal_principal') {
      final base = principal / months;
      final first = base + principal * monthlyRate;
      final last = base + base * monthlyRate;
      final totalInterest = principal * monthlyRate * (months + 1) / 2;
      return KitOutcome(
        ok: true,
        value:
            '等额本金：首月月供 ${_money(first)}，末月月供 ${_money(last)}，'
            '月供逐月递减',
        note:
            '总利息约 ${_money(totalInterest)}，总还款约 ${_money(principal + totalInterest)}；'
            '按 ${_trimNumber(rate)}% 年利率、${_trimNumber(years)} 年、$months 期测算（未计提前还款与浮动利率）。',
      );
    }
    final factor = math.pow(1 + monthlyRate, months);
    final payment = monthlyRate == 0
        ? principal / months
        : principal * monthlyRate * factor / (factor - 1);
    final total = payment * months;
    return KitOutcome(
      ok: true,
      value: '等额本息：月供 ${_money(payment)}，共 $months 期',
      note:
          '总还款约 ${_money(total)}，其中利息约 ${_money(total - principal)}；'
          '按 ${_trimNumber(rate)}% 年利率、${_trimNumber(years)} 年测算（未计提前还款与浮动利率）。',
    );
  }

  /// 复利定投计算。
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
    final months = (years * 12).round();
    final monthlyRate = rate / 100 / 12;
    var balance = 0.0;
    var invested = 0.0;
    for (var i = 0; i < months; i++) {
      balance = balance * (1 + monthlyRate) + monthly;
      invested += monthly;
    }
    final gain = balance - invested;
    return KitOutcome(
      ok: true,
      value:
          '按每月 ${_money(monthly)}、${_trimNumber(rate)}% 年化、'
          '${_trimNumber(years)} 年测算：期末约 ${_money(balance)}',
      note:
          '本金合计 ${_money(invested)}，收益约 ${_money(gain)}；按每月复利一次测算，'
          '未计手续费与税费。',
    );
  }

  /// 时间戳换算。
  KitOutcome _timestamp(Map<String, Object> args, String value) {
    final direction = (_stringArg(args, 'direction') ?? 'to_unix')
        .toLowerCase();
    if (direction == 'to_unix') {
      final date = parseIsoDate(value);
      if (date == null) {
        return const KitOutcome(
          ok: false,
          value: '',
          error: '日期要写成 YYYY-MM-DD。',
        );
      }
      final stamp = date.millisecondsSinceEpoch ~/ 1000;
      return KitOutcome(
        ok: true,
        value: '$stamp',
        note: '$value 的 Unix 时间戳（秒）。',
      );
    }
    final stamp = int.tryParse(value.trim());
    if (stamp == null) {
      return const KitOutcome(ok: false, value: '', error: '时间戳要是一串数字。');
    }
    final date = DateTime.fromMillisecondsSinceEpoch(stamp * 1000);
    return KitOutcome(
      ok: true,
      value: formatIsoDate(date),
      note: '时间戳 $stamp 对应的本地日期。',
    );
  }

  /// 进制转换。
  KitOutcome _radix(Map<String, Object> args, String value) {
    final fromBase = _intArg(args, 'fromBase') ?? 10;
    final toBase = _intArg(args, 'toBase') ?? 16;
    if (fromBase < 2 || fromBase > 36 || toBase < 2 || toBase > 36) {
      return const KitOutcome(ok: false, value: '', error: '进制要在 2 到 36 之间。');
    }
    final parsed = int.tryParse(value.trim(), radix: fromBase);
    if (parsed == null) {
      return KitOutcome(
        ok: false,
        value: '',
        error: '「$value」不是 $fromBase 进制能表示的数。',
      );
    }
    return KitOutcome(
      ok: true,
      value: parsed.toRadixString(toBase).toUpperCase(),
      note: '$fromBase 进制 → $toBase 进制。',
    );
  }

  /// 是否货币相关（含汇率）。
  bool _isCurrency(String unit) {
    for (final hint in _currencyHints) {
      if (unit.contains(hint)) return true;
    }
    return false;
  }

  /// 查单位定义。
  _UnitDef? _unitOf(String id) {
    for (final unit in _units) {
      if (unit.id == id) return unit;
    }
    return null;
  }
}

/// BMI 的中性区间文案（**不出现评价性标签**，weight B5.7）。
String bmiBand(double value) {
  if (value < 18.5) return '低于 18.5 区间';
  if (value < 24) return '18.5–23.9 区间';
  if (value < 28) return '24.0–27.9 区间';
  return '28.0 及以上区间';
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
String _money(double value) => '¥${value.toStringAsFixed(2)}';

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

/// SHA-256 摘要（十六进制小写）。
String sha256Hex(String input) {
  final bytes = utf8.encode(input);
  final h = List<int>.filled(8, 0);
  h[0] = 0x6a09e667;
  h[1] = 0xbb67ae85;
  h[2] = 0x3c6ef372;
  h[3] = 0xa54ff53a;
  h[4] = 0x510e527f;
  h[5] = 0x9b05688c;
  h[6] = 0x1f83d9ab;
  h[7] = 0x5be0cd19;

  final message = <int>[...bytes, 0x80];
  while (message.length % 64 != 56) {
    message.add(0);
  }
  final bitLength = bytes.length * 8;
  for (var i = 7; i >= 0; i--) {
    message.add((bitLength >> (i * 8)) & 0xff);
  }

  final w = List<int>.filled(64, 0);
  for (var chunk = 0; chunk < message.length; chunk += 64) {
    for (var i = 0; i < 16; i++) {
      final base = chunk + i * 4;
      w[i] =
          (message[base] << 24) |
          (message[base + 1] << 16) |
          (message[base + 2] << 8) |
          message[base + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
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
      final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (hh + s1 + ch + _kSha256[i] + w[i]) & 0xffffffff;
      final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;
      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }
    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }
  final buffer = StringBuffer();
  for (final value in h) {
    buffer.write(value.toRadixString(16).padLeft(8, '0'));
  }
  return buffer.toString();
}

/// 32 位右循环。
int _rotr(int value, int bits) {
  const mask = 0xffffffff;
  final v = value & mask;
  return ((v >> bits) | (v << (32 - bits))) & mask;
}

/// SHA-256 常量表（标准 K）。
const List<int> _kSha256 = <int>[
  0x428a2f98,
  0x71374491,
  0xb5c0fbcf,
  0xe9b5dba5,
  0x3956c25b,
  0x59f111f1,
  0x923f82a4,
  0xab1c5ed5,
  0xd807aa98,
  0x12835b01,
  0x243185be,
  0x550c7dc3,
  0x72be5d74,
  0x80deb1fe,
  0x9bdc06a7,
  0xc19bf174,
  0xe49b69c1,
  0xefbe4786,
  0x0fc19dc6,
  0x240ca1cc,
  0x2de92c6f,
  0x4a7484aa,
  0x5cb0a9dc,
  0x76f988da,
  0x983e5152,
  0xa831c66d,
  0xb00327c8,
  0xbf597fc7,
  0xc6e00bf3,
  0xd5a79147,
  0x06ca6351,
  0x14292967,
  0x27b70a85,
  0x2e1b2138,
  0x4d2c6dfc,
  0x53380d13,
  0x650a7354,
  0x766a0abb,
  0x81c2c92e,
  0x92722c85,
  0xa2bfe8a1,
  0xa81a664b,
  0xc24b8b70,
  0xc76c51a3,
  0xd192e819,
  0xd6990624,
  0xf40e3585,
  0x106aa070,
  0x19a4c116,
  0x1e376c08,
  0x2748774c,
  0x34b0bcb5,
  0x391c0cb3,
  0x4ed8aa4a,
  0x5b9cca4f,
  0x682e6ff3,
  0x748f82ee,
  0x78a5636f,
  0x84c87814,
  0x8cc70208,
  0x90befffa,
  0xa4506ceb,
  0xbef9a3f7,
  0xc67178f2,
];

/// 生成 UUID v4（随机）。
String _uuidV4() {
  final random = math.Random();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}
