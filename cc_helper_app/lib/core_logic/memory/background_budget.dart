/// 后台预算只管理自主回顾，金额均为人民币。试算不需要模型或用户资料。
const String kBackgroundBudgetPref = 'cc_helper.background_budget.v1';

/// 只允许用户明确选择的上限单位。
enum BackgroundBudgetUnit {
  /// 人民币金额。
  currency,

  /// 输入与输出合计用量。
  tokens,

  /// 纯本机推理仅受每日次数限制。
  calls,
}

/// 用整数计算每百万 Token 的价格，避免小额请求多次累加时丢失精度。
/// 费率、上限最多六位小数，实际费用保留到万亿分之一元。
BigInt microYuan(double value) => BigInt.from((value * 1000000).round());

/// 严格限制可无损保存的十进制数，拒绝非有限值和超出精度的数值。
bool validBudgetAmount(double? value) =>
    value != null &&
    value.isFinite &&
    value >= 0 &&
    value <= 1000000000 &&
    (value * 1000000).round() / 1000000 == value;

/// 单次输入或输出的合法用量，避免移动端整型溢出。
bool validTokenCount(int count) => count >= 0 && count <= 0x7fffffff;

/// 分别按输入、输出费率核算，不将缺价当作免费。
BigInt? backgroundCharge(
  int input,
  int output,
  double? inputPrice,
  double? outputPrice,
) {
  if (!validBudgetAmount(inputPrice) ||
      !validBudgetAmount(outputPrice) ||
      (inputPrice == 0 && outputPrice == 0)) {
    return null;
  }
  return BigInt.from(input) * microYuan(inputPrice!) +
      BigInt.from(output) * microYuan(outputPrice!);
}

/// 一份本机试算。剩余天数只计算完整自然日，不按 24 小时倒推。
class BackgroundBudgetEstimate {
  const BackgroundBudgetEstimate._(
    this.daysInMonth,
    this.remainingDays,
    this.dailyThoughtLimit,
    this.tokensPerThought,
    this.chargePerThought,
  );

  /// 当月自然日数。
  final int daysInMonth;

  /// 剩余完整天数。
  final int remainingDays;

  /// 每日最多回顾次数。
  final int dailyThoughtLimit;

  /// 每次回顾预计输入与输出总量。
  final int tokensPerThought;

  /// 每次估算费用，单位为万亿分之一元。
  final BigInt? chargePerThought;

  /// 整月最大回顾次数。
  int get monthlyThoughts => daysInMonth * dailyThoughtLimit;

  /// 整月估算用量。
  int get monthlyTokens => monthlyThoughts * tokensPerThought;

  /// 剩余完整日估算用量。
  int get remainingTokens =>
      remainingDays * dailyThoughtLimit * tokensPerThought;

  /// 是否适合给出金额建议。
  bool get hasReliablePrice =>
      chargePerThought != null && chargePerThought! > BigInt.zero;

  /// 给定次数的估算金额，单位为元。
  double? costFor(int count) => hasReliablePrice
      ? (chargePerThought! * BigInt.from(count)).toDouble() / 1e12
      : null;

  /// 整月估算金额。
  double? get monthlyCost => costFor(monthlyThoughts);

  /// 剩余完整日估算金额。
  double? get remainingCost => costFor(remainingDays * dailyThoughtLimit);
}

/// 没有历史用量时采用可编辑的输入、输出假设。没有默认费率或默认金额。
BackgroundBudgetEstimate estimateBackgroundBudget({
  required DateTime month,

  /// 每日最多回顾次数。
  int dailyThoughtLimit = BackgroundBudgetConfig.kDefaultDailyThoughtLimit,

  /// 单次输入假设。
  int inputTokensPerThought =
      BackgroundBudgetConfig.kDefaultInputTokensPerThought,

  /// 单次输出假设。
  int outputTokensPerThought =
      BackgroundBudgetConfig.kDefaultOutputTokensPerThought,

  /// 每百万输入 Token 的人民币单价。
  double? inputPricePerMillion,

  /// 每百万输出 Token 的人民币单价。
  double? outputPricePerMillion,
}) {
  if (dailyThoughtLimit < 1 ||
      dailyThoughtLimit > BackgroundBudgetConfig.kDefaultDailyThoughtLimit ||
      !validTokenCount(inputTokensPerThought) ||
      !validTokenCount(outputTokensPerThought) ||
      inputTokensPerThought + outputTokensPerThought == 0) {
    throw ArgumentError('请检查每日次数和预计用量');
  }
  final days = DateTime.utc(month.year, month.month + 1, 0).day;
  final midnight =
      month.hour == 0 &&
      month.minute == 0 &&
      month.second == 0 &&
      month.millisecond == 0 &&
      month.microsecond == 0;
  return BackgroundBudgetEstimate._(
    days,
    days - month.day + (midnight ? 1 : 0),
    dailyThoughtLimit,
    inputTokensPerThought + outputTokensPerThought,
    backgroundCharge(
      inputTokensPerThought,
      outputTokensPerThought,
      inputPricePerMillion,
      outputPricePerMillion,
    ),
  );
}

/// 后台开场需要独立授权，旧配置一律关闭。
enum ReviewMode {
  /// 不请求模型。
  off,

  /// 仅在进入应用时展示。
  inApp,

  /// 允许系统通知，仍须遵守权限与安静时段。
  notify,
}

/// 用户确认的预算和当时的估算依据。授权仅对同一个模型及服务端点有效。
class BackgroundBudgetConfig {
  /// 构造本机预算。只有显式确认才允许启用。
  const BackgroundBudgetConfig({
    this.enabled = false,
    this.modelAssignment,
    this.endpointId,
    this.unit = BackgroundBudgetUnit.tokens,
    this.monthlyLimit,
    this.monthlyTokenLimit,
    this.inputPricePerMillion,
    this.outputPricePerMillion,
    this.inputTokensPerThought = kDefaultInputTokensPerThought,
    this.outputTokensPerThought = kDefaultOutputTokensPerThought,
    this.dailyThoughtLimit = kDefaultDailyThoughtLimit,
    this.confirmedAt,
    this.reviewMode = ReviewMode.off,
    this.dailyOpeningLimit = 2,
    this.reviewInterests = false,
    this.checkCalendar = false,
    this.quietStart = 23 * 60,
    this.quietEnd = 8 * 60,
  });

  /// 存储损坏、版本未知或缺确认时间时，一律不允许发起请求。
  factory BackgroundBudgetConfig.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic> || raw['version'] != 1) return defaults;
    try {
      final config = BackgroundBudgetConfig(
        enabled: raw['enabled'] as bool,
        reviewMode: ReviewMode.values.byName(
          raw['reviewMode'] as String? ?? 'off',
        ),
        dailyOpeningLimit: raw['dailyOpeningLimit'] as int? ?? 2,
        reviewInterests: raw['reviewInterests'] == true,
        checkCalendar: raw['checkCalendar'] == true,
        quietStart: raw['quietStart'] as int? ?? 23 * 60,
        quietEnd: raw['quietEnd'] as int? ?? 8 * 60,
        modelAssignment: raw['modelAssignment'] as String?,
        endpointId: raw['endpointId'] as String?,
        unit: BackgroundBudgetUnit.values.byName(raw['unit'] as String),
        monthlyLimit: (raw['monthlyLimit'] as num?)?.toDouble(),
        monthlyTokenLimit: raw['monthlyTokenLimit'] as int?,
        inputPricePerMillion: (raw['inputPricePerMillion'] as num?)?.toDouble(),
        outputPricePerMillion: (raw['outputPricePerMillion'] as num?)
            ?.toDouble(),
        inputTokensPerThought: raw['inputTokensPerThought'] as int,
        outputTokensPerThought: raw['outputTokensPerThought'] as int,
        dailyThoughtLimit: raw['dailyThoughtLimit'] as int,
        confirmedAt: DateTime.tryParse(raw['confirmedAt'] as String? ?? ''),
      );
      if (!config.valid) return defaults;
      return config.enabled && config.confirmedAt != null
          ? config
          : config.disabled();
    } on Object {
      return defaults;
    }
  }

  /// 未配置时默认关闭。
  static const defaults = BackgroundBudgetConfig();

  /// 产品规定的每日最高次数。
  static const kDefaultDailyThoughtLimit = 6;

  /// 无历史时的可编辑输入假设。
  static const kDefaultInputTokensPerThought = 1024;

  /// 无历史时的可编辑输出假设。
  static const kDefaultOutputTokensPerThought = 256;

  /// 是否已开启预算。
  final bool enabled;

  /// 主动聊天渠道，独立于金额和用量确认。
  final ReviewMode reviewMode;

  /// 与后台模型调用次数分开核对，每天最多两次。
  final int dailyOpeningLimit;

  /// 仅分享用户授权的普通兴趣标签，不分享记忆原文。
  final bool reviewInterests;

  /// 允许本机检查是否正在开会，不外发日程。
  final bool checkCalendar;

  /// 主动聊天免打扰起点，按本地零点后的分钟数计算。
  final int quietStart;

  /// 主动聊天免打扰终点，不覆盖全局设置。
  final int quietEnd;

  /// 本次授权版本，阻止旧的排程和回执使用新权限。
  int? get reviewVersion => enabled && reviewMode != ReviewMode.off && valid
      ? confirmedAt?.microsecondsSinceEpoch
      : null;

  /// 文字模型及供应商标识。
  final String? modelAssignment;

  /// 协议和服务地址的本机标记。
  final String? endpointId;

  /// 确认的计费单位。
  final BackgroundBudgetUnit unit;

  /// 每月人民币上限。
  final double? monthlyLimit;

  /// 每月 Token 上限。
  final int? monthlyTokenLimit;

  /// 每百万输入 Token 的人民币单价。
  final double? inputPricePerMillion;

  /// 每百万输出 Token 的人民币单价。
  final double? outputPricePerMillion;

  /// 单次输入假设。
  final int inputTokensPerThought;

  /// 单次输出假设。
  final int outputTokensPerThought;

  /// 每日最多回顾次数。
  final int dailyThoughtLimit;

  /// 用户最后确认的时间。
  final DateTime? confirmedAt;

  /// 是否仍为原供应商、模型及地址。
  bool matchesModel(String? assignment, String? endpoint) =>
      modelAssignment != null &&
      modelAssignment == assignment &&
      endpointId != null &&
      endpointId == endpoint;

  /// 是否已完成当前模型的预算确认，不代表资料外发授权。
  bool usableFor(String? assignment, String? endpoint) =>
      enabled &&
      confirmedAt != null &&
      valid &&
      matchesModel(assignment, endpoint);

  /// 所选单位必须有有效上限。
  bool get hasLimit => switch (unit) {
    BackgroundBudgetUnit.calls =>
      (modelAssignment == 'local::vl' ||
              !enabled && modelAssignment == 'unassigned') &&
          monthlyLimit == null &&
          monthlyTokenLimit == null &&
          inputPricePerMillion == null &&
          outputPricePerMillion == null,
    BackgroundBudgetUnit.currency =>
      validBudgetAmount(monthlyLimit) &&
          monthlyLimit! > 0 &&
          monthlyTokenLimit == null &&
          backgroundCharge(1, 1, inputPricePerMillion, outputPricePerMillion) !=
              null,
    BackgroundBudgetUnit.tokens =>
      monthlyTokenLimit != null &&
          monthlyTokenLimit! > 0 &&
          monthlyTokenLimit! <= 9007199254740991 &&
          monthlyLimit == null,
  };

  /// 检查持久化字段及适用范围。
  bool get valid =>
      hasLimit &&
      dailyOpeningLimit >= 1 &&
      dailyOpeningLimit <= 2 &&
      quietStart >= 0 &&
      quietStart < 1440 &&
      quietEnd >= 0 &&
      quietEnd < 1440 &&
      quietStart != quietEnd &&
      (modelAssignment?.trim().isNotEmpty ?? false) &&
      (endpointId?.trim().isNotEmpty ?? false) &&
      (inputPricePerMillion == null ||
          validBudgetAmount(inputPricePerMillion)) &&
      (outputPricePerMillion == null ||
          validBudgetAmount(outputPricePerMillion)) &&
      dailyThoughtLimit >= 1 &&
      dailyThoughtLimit <= kDefaultDailyThoughtLimit &&
      validTokenCount(inputTokensPerThought) &&
      validTokenCount(outputTokensPerThought) &&
      inputTokensPerThought + outputTokensPerThought > 0;

  /// 关闭时保留原上限供核对，删除确认状态。
  BackgroundBudgetConfig disabled() => BackgroundBudgetConfig(
    dailyOpeningLimit: dailyOpeningLimit,
    quietStart: quietStart,
    quietEnd: quietEnd,
    modelAssignment: modelAssignment,
    endpointId: endpointId,
    unit: unit,
    monthlyLimit: monthlyLimit,
    monthlyTokenLimit: monthlyTokenLimit,
    inputPricePerMillion: inputPricePerMillion,
    outputPricePerMillion: outputPricePerMillion,
    inputTokensPerThought: inputTokensPerThought,
    outputTokensPerThought: outputTokensPerThought,
    dailyThoughtLimit: dailyThoughtLimit,
  );

  /// 只保存估算依据和预算选择。
  Map<String, Object?> toJson() => {
    'version': 1,
    'enabled': enabled,
    'reviewMode': reviewMode.name,
    'dailyOpeningLimit': dailyOpeningLimit,
    'reviewInterests': reviewInterests,
    'checkCalendar': checkCalendar,
    'quietStart': quietStart,
    'quietEnd': quietEnd,
    'unit': unit.name,
    if (modelAssignment != null) 'modelAssignment': modelAssignment,
    if (endpointId != null) 'endpointId': endpointId,
    if (monthlyLimit != null) 'monthlyLimit': monthlyLimit,
    if (monthlyTokenLimit != null) 'monthlyTokenLimit': monthlyTokenLimit,
    if (inputPricePerMillion != null)
      'inputPricePerMillion': inputPricePerMillion,
    if (outputPricePerMillion != null)
      'outputPricePerMillion': outputPricePerMillion,
    'inputTokensPerThought': inputTokensPerThought,
    'outputTokensPerThought': outputTokensPerThought,
    'dailyThoughtLimit': dailyThoughtLimit,
    if (confirmedAt != null)
      'confirmedAt': confirmedAt!.toUtc().toIso8601String(),
  };
}
