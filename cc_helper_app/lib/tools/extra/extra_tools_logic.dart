import 'dart:math' as math;

/// 安全求值：角度制默认开启；只接受数值、已列出的函数及运算符。
double evaluateScientific(String expression, {bool degrees = true}) =>
    _ExpressionParser(expression, degrees).evaluate();

class _ExpressionParser {
  _ExpressionParser(String source, this.degrees)
    : source = source.replaceAll('×', '*').replaceAll('÷', '/');

  final String source;
  final bool degrees;
  int position = 0;
  int depth = 0;
  static final RegExp _letter = RegExp(r'^[a-zA-Z]$');
  static final RegExp _number = RegExp(
    r'(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?',
  );

  double evaluate() {
    if (source.trim().isEmpty) throw const FormatException('请输入表达式');
    if (source.length > 512) throw const FormatException('表达式最多 512 个字符');
    final value = _sum();
    _space();
    if (position != source.length) _fail('无法识别的字符或缺少运算符');
    return _finite(value);
  }

  Never _fail(String message) =>
      throw FormatException('$message（位置 ${position + 1}）');

  void _space() {
    while (position < source.length && source[position].trim().isEmpty) {
      position++;
    }
  }

  bool _eat(String char) {
    _space();
    if (position < source.length && source[position] == char) {
      position++;
      return true;
    }
    return false;
  }

  double _finite(double value) {
    if (!value.isFinite) _fail('结果超出范围或函数定义域');
    return value;
  }

  double _sum() {
    var value = _product();
    while (true) {
      if (_eat('+')) {
        value = _finite(value + _product());
      } else if (_eat('-')) {
        value = _finite(value - _product());
      } else {
        return value;
      }
    }
  }

  double _product() {
    var value = _unary();
    while (true) {
      if (_eat('*')) {
        value = _finite(value * _unary());
      } else if (_eat('/')) {
        final divisor = _unary();
        if (divisor == 0) _fail('不能除以零');
        value = _finite(value / divisor);
      } else {
        return value;
      }
    }
  }

  double _unary() {
    depth++;
    if (depth > 64) _fail('表达式嵌套过深');
    try {
      if (_eat('+')) return _unary();
      if (_eat('-')) return -_unary();
      return _power();
    } finally {
      depth--;
    }
  }

  double _power() {
    final value = _primary();
    if (_eat('^')) return _finite(math.pow(value, _unary()).toDouble());
    return value;
  }

  double _primary() {
    if (_eat('(')) {
      final value = _sum();
      if (!_eat(')')) _fail('缺少右括号');
      return value;
    }
    _space();
    final match = _number.matchAsPrefix(source, position);
    if (match != null) {
      position = match.end;
      return _finite(double.parse(match.group(0)!));
    }
    if (_eat('π')) return math.pi;
    final start = position;
    while (position < source.length &&
        _letter.hasMatch(source[position])) {
      position++;
    }
    final name = source.substring(start, position).toLowerCase();
    if (name == 'pi') return math.pi;
    if (name == 'e') return math.e;
    if (name.isEmpty) _fail('缺少数值');
    if (!const ['sin', 'cos', 'tan', 'sqrt', 'ln', 'log', 'abs'].contains(name)) {
      _fail(name.isEmpty ? '缺少数值' : '不支持的函数 $name');
    }
    if (!_eat('(')) _fail('函数后请使用括号');
    final value = _sum();
    if (!_eat(')')) _fail('缺少右括号');
    final angle = degrees ? value * math.pi / 180 : value;
    if (name == 'tan' && math.cos(angle).abs() < 1e-12) {
      _fail('正切在该角度没有定义');
    }
    return _finite(switch (name) {
      'sin' => math.sin(angle),
      'cos' => math.cos(angle),
      'tan' => math.tan(angle),
      'sqrt' => math.sqrt(value),
      'ln' => math.log(value),
      'log' => math.log(value) / math.ln10,
      _ => value.abs(),
    });
  }
}

/// 用于输出有限数值，保留最多十二位有效数字。
String formatToolNumber(double value) {
  if (!value.isFinite) throw const FormatException('数值必须有限');
  if (value == 0) return '0';
  if (value.abs() < 1e15 && value == value.truncateToDouble()) {
    return value.toStringAsFixed(0);
  }
  final text = value.toStringAsPrecision(12);
  if (text.contains('e')) return text;
  if (!text.contains('.')) return text;
  return text
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

/// 综合所得年度估算结果；年终奖按并入综合所得计算。
class IncomeTaxResult {
  /// 创建年度汇总。
  const IncomeTaxResult({
    required this.taxableIncome,
    required this.rate,
    required this.annualTax,
    required this.monthlyTakeHome,
  });

  /// 全年应纳税所得额。
  final double taxableIncome;

  /// 最高适用边际税率，零应税收入时为零。
  final double rate;

  /// 全年个税。
  final double annualTax;

  /// 扣除个人五险一金与税款后，含年终奖摊销的月均收入。
  final double monthlyTakeHome;
}

/// 按七级综合所得税率估算，不含年终奖单独计税或其他减免。
IncomeTaxResult estimateIncomeTax({
  required double monthlySalary,
  double monthlyInsurance = 0,
  double monthlyDeduction = 0,
  double annualBonus = 0,
}) {
  for (final value in [monthlySalary, monthlyInsurance, monthlyDeduction, annualBonus]) {
    if (!value.isFinite || value < 0 || value > 1e12) {
      throw const FormatException('金额须为 0 至一万亿元之间的有限数值');
    }
  }
  if (monthlyInsurance > monthlySalary) {
    throw const FormatException('个人五险一金不能超过月薪');
  }
  final gross = monthlySalary * 12 + annualBonus;
  final taxable = math
      .max(0.0, gross - 60000 - 12 * (monthlyInsurance + monthlyDeduction))
      .toDouble();
  const bands = <(double, double, double)>[
    (36000, 0.03, 0),
    (144000, 0.10, 2520),
    (300000, 0.20, 16920),
    (420000, 0.25, 31920),
    (660000, 0.30, 52920),
    (960000, 0.35, 85920),
    (double.infinity, 0.45, 181920),
  ];
  final band = bands.firstWhere((band) => taxable <= band.$1);
  final tax = taxable * band.$2 - band.$3;
  return IncomeTaxResult(
    taxableIncome: taxable,
    rate: taxable == 0 ? 0 : band.$2,
    annualTax: tax,
    monthlyTakeHome: (gross - monthlyInsurance * 12 - tax) / 12,
  );
}

/// 非负时分秒转总秒数；允许分钟或秒超过 59，统一自动进位。
int durationSeconds(int hours, int minutes, int seconds) {
  if ([hours, minutes, seconds].any((value) => value < 0 || value > 1000000)) {
    throw const FormatException('时分秒须为 0 至 1000000 的整数');
  }
  return hours * 3600 + minutes * 60 + seconds;
}

/// 两个时长相加或相减，结果允许为负。
int calculateDuration(int first, int second, {bool subtract = false}) =>
    subtract ? first - second : first + second;

/// 将总秒数输出为带符号的时分秒。
String formatDuration(int totalSeconds) {
  final value = totalSeconds.abs();
  final hours = (value ~/ 3600).toString().padLeft(2, '0');
  final minutes = (value ~/ 60 % 60).toString().padLeft(2, '0');
  final seconds = (value % 60).toString().padLeft(2, '0');
  return '${totalSeconds < 0 ? '-' : ''}$hours:$minutes:$seconds';
}

/// 时刻推算结果。
class ClockResult {
  /// 创建目标时刻与跨天数。
  const ClockResult(this.time, this.dayOffset);

  /// 目标时刻，二十四小时制。
  final String time;

  /// 相对起始日期的偏移，可为负。
  final int dayOffset;
}

/// 起始时刻加减分钟，按每自然日 1440 分钟计算。
ClockResult shiftClock(String start, int deltaMinutes) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(start.trim());
  if (match == null) throw const FormatException('起始时刻请使用 HH:mm');
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour > 23 || minute > 59 || deltaMinutes.abs() > 1000000000) {
    throw const FormatException('时刻或增减时长超出范围');
  }
  final total = hour * 60 + minute + deltaMinutes;
  final within = total % 1440;
  return ClockResult(
    '${(within ~/ 60).toString().padLeft(2, '0')}:${(within % 60).toString().padLeft(2, '0')}',
    (total - within) ~/ 1440,
  );
}

const String _financialDigits = '零壹贰叁肆伍陆柒捌玖';
const String _ordinaryDigits = '零一二三四五六七八九';

String _chineseInteger(int number, bool financial) {
  if (number == 0) return '零';
  final digits = financial ? _financialDigits : _ordinaryDigits;
  final units = financial ? ['', '拾', '佰', '仟'] : ['', '十', '百', '千'];
  final groups = <int>[];
  var rest = number;
  while (rest > 0) {
    groups.add(rest % 10000);
    rest ~/= 10000;
  }
  var output = '';
  var gap = false;
  for (var g = groups.length - 1; g >= 0; g--) {
    final group = groups[g];
    if (group == 0) {
      if (output.isNotEmpty) gap = true;
      continue;
    }
    if (output.isNotEmpty && (gap || group < 1000)) output += '零';
    var chunk = '';
    var zero = false;
    final omitLeadingTen =
        !financial &&
        output.isEmpty &&
        g == groups.length - 1 &&
        group >= 10 &&
        group < 20;
    for (var p = 3; p >= 0; p--) {
      final divisor = math.pow(10, p).toInt();
      final digit = group ~/ divisor % 10;
      if (digit == 0) {
        if (chunk.isNotEmpty) zero = true;
      } else {
        if (zero) chunk += '零';
        if (!(omitLeadingTen && p == 1 && digit == 1)) chunk += digits[digit];
        chunk += units[p];
        zero = false;
      }
    }
    output += '$chunk${['', '万', '亿'][g]}';
    gap = false;
  }
  return output;
}

/// 精确字符串金额转换；整数最多十二位，人民币最多两位小数，不做隐式舍入。
String numberToChinese(String input, {bool financial = true}) {
  final match = RegExp(r'^([+-]?)(\d+)(?:\.(\d*))?$').firstMatch(input.trim());
  if (match == null) throw const FormatException('请输入十进制数字，不支持科学计数法');
  final integerText = match.group(2)!.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final fraction = match.group(3) ?? '';
  if (integerText.length > 12 || fraction.length > (financial ? 2 : 8)) {
    throw FormatException(financial ? '整数最多十二位，小数最多两位' : '整数最多十二位，小数最多八位');
  }
  final integer = int.parse(integerText);
  final negative = match.group(1) == '-' && (integer != 0 || fraction.contains(RegExp('[1-9]')));
  final prefix = negative ? '负' : '';
  final whole = _chineseInteger(integer, financial);
  if (!financial) {
    final decimals = fraction.split('').map((digit) => _ordinaryDigits[int.parse(digit)]).join();
    return '$prefix$whole${fraction.isEmpty ? '' : '点$decimals'}';
  }
  final cents = int.parse(fraction.padRight(2, '0'));
  if (cents == 0) return '$prefix$whole元整';
  final jiao = cents ~/ 10;
  final fen = cents % 10;
  final part = '${jiao > 0 ? '${_financialDigits[jiao]}角' : integer > 0 ? '零' : ''}'
      '${fen > 0 ? '${_financialDigits[fen]}分' : ''}';
  return '$prefix$whole元$part';
}

/// 密码生成设置；勾选的每一类都会在结果中至少出现一次。
class PasswordOptions {
  /// 默认十六位，开启四类并排除易混淆字符。
  const PasswordOptions({
    this.length = 16,
    this.uppercase = true,
    this.lowercase = true,
    this.digits = true,
    this.symbols = true,
    this.excludeConfusing = true,
  });

  /// 密码长度，六至六十四位。
  final int length;

  /// 包含大写字母。
  final bool uppercase;

  /// 包含小写字母。
  final bool lowercase;

  /// 包含数字。
  final bool digits;

  /// 包含符号。
  final bool symbols;

  /// 排除 0、O、I、l、1。
  final bool excludeConfusing;

  /// 按选项生成且已应用易混字符过滤的字符池列表。
  List<String> get characterGroups {
    final groups = <String>[
      if (uppercase) 'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
      if (lowercase) 'abcdefghijklmnopqrstuvwxyz',
      if (digits) '0123456789',
      if (symbols) '!@\$%&*+-=?_.,:;()[]{}~',
    ];
    return groups
        .map((group) => excludeConfusing ? group.replaceAll(RegExp('[0OIl1]'), '') : group)
        .toList();
  }
}

/// 默认使用安全随机源，测试可注入可复现随机源。
String generatePassword(PasswordOptions options, {math.Random? random}) {
  final groups = options.characterGroups;
  if (options.length < 6 || options.length > 64 || groups.isEmpty) {
    throw const FormatException('长度须为 6–64，且至少勾选一类字符');
  }
  final rng = random ?? math.Random.secure();
  final pool = groups.join();
  final characters = <String>[
    for (final group in groups) group[rng.nextInt(group.length)],
  ];
  while (characters.length < options.length) {
    characters.add(pool[rng.nextInt(pool.length)]);
  }
  characters.shuffle(rng);
  return characters.join();
}

/// 基于实际字符池与长度的粗略强度估算，不替代泄露检查。
String passwordStrength(String password) {
  if (password.isEmpty || password.split('').toSet().length < password.length * 0.3) return '弱';
  var pool = 0;
  if (password.contains(RegExp('[A-Z]'))) pool += 26;
  if (password.contains(RegExp('[a-z]'))) pool += 26;
  if (password.contains(RegExp('[0-9]'))) pool += 10;
  if (password.contains(RegExp('[^A-Za-z0-9]'))) pool += 24;
  final bits = password.length * math.log(math.max(1, pool)) / math.ln2;
  return bits < 35 ? '弱' : bits < 60 ? '中' : bits < 90 ? '强' : '很强';
}

/// 随机整数；区间限制在正负十亿以内，避免平台整数精度和随机源上限差异。
List<int> generateRandomNumbers({
  required int minimum,
  required int maximum,
  required int count,
  bool allowDuplicates = true,
  math.Random? random,
}) {
  final range = maximum - minimum + 1;
  if (minimum < -1000000000 || maximum > 1000000000 || range <= 0 || count < 1 || count > 100) {
    throw const FormatException('区间须在正负十亿以内，最小值不大于最大值，个数须为 1–100');
  }
  if (!allowDuplicates && count > range) {
    throw const FormatException('不重复时，生成个数不能超过区间长度');
  }
  final rng = random ?? math.Random.secure();
  if (allowDuplicates) return List<int>.generate(count, (_) => minimum + rng.nextInt(range));
  final swaps = <int, int>{};
  final result = <int>[];
  for (var i = 0; i < count; i++) {
    final remaining = range - i;
    final picked = rng.nextInt(remaining);
    result.add(minimum + (swaps[picked] ?? picked));
    swaps[picked] = swaps[remaining - 1] ?? remaining - 1;
  }
  return result;
}

/// 抛硬币，true 为正面。
bool tossCoin({math.Random? random}) => (random ?? math.Random.secure()).nextBool();

/// 掷一至六颗指定面数骰子。
List<int> rollDice({int count = 1, int sides = 6, math.Random? random}) {
  if (count < 1 || count > 6 || !const [4, 6, 8, 10, 12, 20].contains(sides)) {
    throw const FormatException('骰子须为 1–6 颗，面数须为 4/6/8/10/12/20');
  }
  final rng = random ?? math.Random.secure();
  return List<int>.generate(count, (_) => rng.nextInt(sides) + 1);
}

/// 屏幕标称逻辑像素转厘米或英寸；校准系数作用于每单位的像素数。
double rulerDistance(double pixels, {bool inches = false, double calibration = 1}) {
  if (!pixels.isFinite || !calibration.isFinite || calibration < 0.8 || calibration > 1.2) {
    throw const FormatException('校准系数须为 0.80–1.20');
  }
  return pixels.abs() / (96 * calibration) * (inches ? 1 : 2.54);
}

/// 不可变记分状态，保留可撤销的计分历史。
class ScoreBoard {
  /// 创建二至四队的零分记分牌。
  factory ScoreBoard(int teams) {
    if (teams < 2 || teams > 4) throw const FormatException('队伍须为 2–4 队');
    return ScoreBoard._(List<int>.filled(teams, 0), const []);
  }

  ScoreBoard._(List<int> scores, List<List<int>> history)
    : scores = List<int>.unmodifiable(scores),
      _history = history;

  /// 每队当前分数。
  final List<int> scores;
  final List<List<int>> _history;

  /// 是否有可撤销的操作。
  bool get canUndo => _history.isNotEmpty;

  List<List<int>> get _nextHistory => [
    ..._history.skip(_history.length == 100 ? 1 : 0),
    scores,
  ];

  /// 增减一队分数；限制可用步长和分数范围。
  ScoreBoard add(int team, int delta) {
    if (team < 0 || team >= scores.length || !const [1, 2, 3, -1].contains(delta)) {
      throw const FormatException('无效队伍或分值');
    }
    final next = [...scores];
    next[team] = (next[team] + delta).clamp(-999999, 999999).toInt();
    return ScoreBoard._(next, _nextHistory);
  }

  /// 全部归零，这一步也可撤销。
  ScoreBoard reset() => ScoreBoard._(List<int>.filled(scores.length, 0), _nextHistory);

  /// 撤销最近一步；没有历史时保持原状态。
  ScoreBoard undo() => _history.isEmpty ? this : ScoreBoard._(_history.last, _history.sublist(0, _history.length - 1));
}

/// 单行差异类型。
enum DiffKind {
  /// 新增行。
  added,
  /// 删除行。
  removed,
  /// 未变化行。
  unchanged,
}

/// 一条带语义标记的行级差异。
class DiffLine {
  /// 创建行差异。
  const DiffLine(this.kind, this.text);

  /// 差异类型。
  final DiffKind kind;

  /// 不含换行符的行内容。
  final String text;

  /// 文本报告前缀，不仅通过颜色区分。
  String get marker => switch (kind) {
    DiffKind.added => '+',
    DiffKind.removed => '-',
    DiffKind.unchanged => '=',
  };
}

/// 行级 LCS 对比结果。
class TextDiffResult {
  /// 创建差异结果。
  TextDiffResult(List<DiffLine> lines) : lines = List<DiffLine>.unmodifiable(lines);

  /// 原顺序合并的差异行。
  final List<DiffLine> lines;

  /// 新增行数。
  int get added => lines.where((line) => line.kind == DiffKind.added).length;

  /// 删除行数。
  int get removed => lines.where((line) => line.kind == DiffKind.removed).length;

  /// 未变行数。
  int get unchanged => lines.where((line) => line.kind == DiffKind.unchanged).length;

  /// 可复制的完整报告。
  String get report => '新增 $added / 删除 $removed / 未变 $unchanged\n${lines.map((line) => '${line.marker} ${line.text}').join('\n')}';
}

/// 行级 LCS；每侧最多 600 行、总计二十万字符，控制主线程内存和计算量。
TextDiffResult compareTextLines(String original, String updated) {
  List<String> split(String value) => value.isEmpty ? [] : value.replaceAll('\r\n', '\n').split('\n');
  final a = split(original);
  final b = split(updated);
  if (a.length > 600 || b.length > 600 || original.length + updated.length > 200000) {
    throw const FormatException('每侧最多 600 行，总长度最多 200000 字符');
  }
  final table = List<List<int>>.generate(a.length + 1, (_) => List<int>.filled(b.length + 1, 0));
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      table[i][j] = a[i] == b[j] ? table[i + 1][j + 1] + 1 : math.max(table[i + 1][j], table[i][j + 1]).toInt();
    }
  }
  final lines = <DiffLine>[];
  var i = 0;
  var j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] == b[j]) {
      lines.add(DiffLine(DiffKind.unchanged, a[i++]));
      j++;
    } else if (i < a.length && (j == b.length || table[i + 1][j] >= table[i][j + 1])) {
      lines.add(DiffLine(DiffKind.removed, a[i++]));
    } else {
      lines.add(DiffLine(DiffKind.added, b[j++]));
    }
  }
  return TextDiffResult(lines);
}

/// 自动空格排版结果。
class PanguResult {
  /// 创建排版结果。
  const PanguResult(this.text, this.adjustments);

  /// 保留原有空白与换行的排版后文本。
  final String text;

  /// 插入的空格数。
  final int adjustments;
}

/// 汉字与半角字母、数字的直接交界处插入一个空格。
PanguResult addPanguSpacing(String input) {
  bool han(int rune) => (rune >= 0x3400 && rune <= 0x9fff) || (rune >= 0x20000 && rune <= 0x323af);
  bool ascii(int rune) => (rune >= 65 && rune <= 90) || (rune >= 97 && rune <= 122) || (rune >= 48 && rune <= 57);
  final output = StringBuffer();
  int? previous;
  var count = 0;
  for (final rune in input.runes) {
    if (previous != null && ((han(previous) && ascii(rune)) || (ascii(previous) && han(rune)))) {
      output.write(' ');
      count++;
    }
    output.writeCharCode(rune);
    previous = rune;
  }
  return PanguResult(output.toString(), count);
}

/// 国际摩斯电码表，覆盖拉丁字母、数字与常用标点。
const Map<String, String> morseAlphabet = <String, String>{
  'A': '.-', 'B': '-...', 'C': '-.-.', 'D': '-..', 'E': '.', 'F': '..-.',
  'G': '--.', 'H': '....', 'I': '..', 'J': '.---', 'K': '-.-', 'L': '.-..',
  'M': '--', 'N': '-.', 'O': '---', 'P': '.--.', 'Q': '--.-', 'R': '.-.',
  'S': '...', 'T': '-', 'U': '..-', 'V': '...-', 'W': '.--', 'X': '-..-',
  'Y': '-.--', 'Z': '--..',
  '0': '-----', '1': '.----', '2': '..---', '3': '...--', '4': '....-',
  '5': '.....', '6': '-....', '7': '--...', '8': '---..', '9': '----.',
  '.': '.-.-.-', ',': '--..--', '?': '..--..', "'": '.----.', '!': '-.-.--',
  '/': '-..-.', '(': '-.--.', ')': '-.--.-', '&': '.-...', ':': '---...',
  ';': '-.-.-.', '=': '-...-', '+': '.-.-.', '-': '-....-', '_': '..--.-',
  '"': '.-..-.', '\$': '...-..-', '@': '.--.-.',
};

/// 文本编码为空格分字母、斜线分词的摩斯电码；未知字符整体报错。
String encodeMorse(String input) {
  if (input.trim().isEmpty) throw const FormatException('请输入文本');
  return input.trim().split(RegExp(r'\s+')).map((word) {
    return word.runes.map((rune) {
      final character = String.fromCharCode(rune);
      final code = morseAlphabet[character.toUpperCase()];
      if (code == null) throw FormatException('不支持的字符：$character；仅支持英文字母、数字和常用半角标点');
      return code;
    }).join(' ');
  }).join(' / ');
}

/// 摩斯电码解码；未知码组或空词明确报错。
String decodeMorse(String input) {
  if (input.trim().isEmpty) throw const FormatException('请输入摩斯电码');
  final reverse = <String, String>{for (final entry in morseAlphabet.entries) entry.value: entry.key};
  return input.trim().split('/').map((word) {
    if (word.trim().isEmpty) throw const FormatException('分词斜线之间不能是空词');
    return word.trim().split(RegExp(r'\s+')).map((code) {
      final character = reverse[code];
      if (character == null) throw FormatException('无法识别的码组：$code');
      return character;
    }).join();
  }).join(' ');
}
