// ============================================================================
// core_logic/memory/preference_candidate_rules.dart —— 候选偏好检测（纯规则层）
// ----------------------------------------------------------------------------
// 依据：docs/development/personal-agent-2026-12-10/workorders/PA-1B.md
//       §3.1「候选句式规则表 / 归一化 / 指纹 / 每轮至多 1 条判定入口」、
//       §4 步骤 6；设计 docs/android/requirements/personal-agent-2026-12-10.md
//       1.3.6「候选偏好的检测口径与去重规则」、裁决 5（归一化与指纹由本文件
//       导出，store 的去重与 7 天冷却共用同一实现）。
//
// 【职责】
//   从一轮用户文本里**至多**识别 1 条候选偏好草稿
//   `(category, title, content, sourceDetail)`。本层只做检测：
//   不落库、不读设置、不判冷却、不生成可信度 / 过期时间——那些由调用方
//   （对话控制器）按工单裁决交给 `PreferenceController.propose`。
//   候选仍要用户确认才生效（设计 1.3.6「不自动写库」）。
//
// 【句式表】（设计 1.3.6 的四类显式句式）
//   ① 以后别… / 今后不要…           → 默认作息
//   ② 我不吃… / 我不能喝… / 我忌口…  → 饮食忌口
//   ③ 记住，我… / 记下我…            → 显式记忆请求，默认其他
//   ④ 下次提醒我…                    → 提醒类作息
//   命中后按关键词粗分五档（地点 > 消费 > 饮食 > 作息），都没命中才用规则
//   默认档。分类是**粗分**、不求语义完美：候选未确认前不进上下文，确认 / 拒绝
//   都由用户点（设计 1.3.6），误分档不会静默写库。
//
// 【每轮至多 1 条】
//   一段文本多处命中时，只保留**文本中最先出现**的句式所在分句；其余丢弃、
//   不提示（设计「多条候选只留第一条」）。没有命中返回 `null`。
//   换行是**硬边界**：输入框支持多行（`maxLines: null`），每行各自归一化后
//   独立检测，命中只取行内分句——不会把另一行的内容拼进候选（评审 C2）。
//   行内分句边界 = 句末标点与逗号；顿号不切（避免切掉并列宾语）。
//
// 【纯 Dart 纪律】
//   零 import、零 Flutter 依赖、零存储、零网络。分类用本文件镜像枚举，
//   不 import memory 层（core_logic 不反向依赖数据层）；存储值必须与
//   `PreferenceCategory.storageValue` 逐值一致，由单测钉住。
// ============================================================================

/// 草稿 `title` 上限（与 `UserPreference.decode` / `PreferenceStore.propose`
/// 的 40 字校验同值）。
const int preferenceCandidateMaxTitleLength = 40;

/// 草稿 `content` 上限（与 `UserPreference.decode` / `PreferenceStore.propose`
/// 的 500 字校验同值）。
const int preferenceCandidateMaxContentLength = 500;

/// 规则路提议的固定来源说明（PA-1B 裁决 3：「可读的一句话」）。
const String preferenceCandidateRuleSourceDetail = '对话中检测到纠错句式';

/// 候选偏好的分类（五档），与 `PreferenceCategory.storageValue` 对齐。
///
/// 这是纯层的镜像枚举：`core_logic/` 不能 import `memory/` 的数据模型。
/// 存储值保持稳定、不随枚举顺序变；单测逐值核对两边一致。
enum PreferenceCandidateCategory {
  /// 作息（起床 / 睡觉 / 提醒类习惯）。
  schedule,

  /// 饮食忌口（不吃 / 不喝 / 忌口 / 过敏）。
  diet,

  /// 消费习惯（买 / 花钱 / 预算 / 记账）。
  spending,

  /// 常用地点（常去 / 超市 / 健身房 / 附近）。
  places,

  /// 其他结构化偏好（句式命中但关键词分不出档）。
  other;

  /// 存储值（与 `PreferenceCategory.storageValue` 一致）。
  String get storageValue => switch (this) {
    PreferenceCandidateCategory.schedule => 'schedule',
    PreferenceCandidateCategory.diet => 'diet',
    PreferenceCandidateCategory.spending => 'spending',
    PreferenceCandidateCategory.places => 'places',
    PreferenceCandidateCategory.other => 'other',
  };
}

/// 一条候选偏好草稿：检测产出、未落库、待用户确认。
class PreferenceCandidateDraft {
  /// 构造一条草稿；各字段都已是归一化后的文本。
  const PreferenceCandidateDraft({
    required this.category,
    required this.title,
    required this.content,
    required this.sourceDetail,
  });

  /// 粗分档后的分类。
  final PreferenceCandidateCategory category;

  /// 短标题（≤ [preferenceCandidateMaxTitleLength]，取内容前缀）。
  final String title;

  /// 偏好内容（≤ [preferenceCandidateMaxContentLength]，保留用户原话）。
  final String content;

  /// 来源说明（规则路固定 [preferenceCandidateRuleSourceDetail]）。
  final String sourceDetail;

  /// 去重 / 冷却共用的指纹：归一化 `(category.storageValue, content)`。
  String get fingerprint =>
      preferenceCandidateFingerprint(category.storageValue, content);

  @override
  bool operator ==(Object other) =>
      other is PreferenceCandidateDraft &&
      other.category == category &&
      other.title == title &&
      other.content == content &&
      other.sourceDetail == sourceDetail;

  @override
  int get hashCode => Object.hash(category, title, content, sourceDetail);
}

/// 归一化口径（设计 1.3.6）：去首尾空白、折叠连续空白。
///
/// 检测、store 去重、7 天冷却三处共用这一实现（裁决 5），不得另写一份。
String normalizePreferenceCandidateContent(String raw) =>
    raw.trim().replaceAll(RegExp(r'\s+'), ' ');

/// 去重 / 冷却共用的指纹：归一化后的 `(category.storageValue, content)`。
///
/// 用 `\u0000` 分隔两段，避免 `('a', 'b c')` 与 `('a b', 'c')` 这类拼接碰撞；
/// 分类存储值固定为短 ASCII 词，内容来自用户文本，都不含 NUL。
String preferenceCandidateFingerprint(
  String categoryStorageValue,
  String content,
) => '$categoryStorageValue\u0000${normalizePreferenceCandidateContent(content)}';

/// 从一轮用户文本里识别**至多 1 条**候选偏好草稿；没有命中返回 `null`。
///
/// 先按换行拆行（换行是硬边界：用户在多行输入里换行即视为另一件事），每行
/// 各自按 [normalizePreferenceCandidateContent] 归一化后检测；命中取**文本中
/// 最先出现**的行内句式（其余丢弃、不提示）。这样多行输入不会把未命中的
/// 另一行拼进候选内容与标题（评审 C2）。
/// 行内内容超过 [preferenceCandidateMaxContentLength] 时本轮不再取这一行
/// （不截断、不改写用户原话——截断后的偏好内容没有意义，留给用户手动记录）。
PreferenceCandidateDraft? detectPreferenceCandidate(String userText) {
  // 兼容 CRLF / CR：都按换行切开，行内不再含换行符。
  for (final line in userText.split(RegExp(r'\r\n|\n|\r'))) {
    final draft = _detectInLine(line);
    if (draft != null) return draft;
  }
  return null;
}

/// 单行检测：归一化 → 找最先命中的句式 → 取该句式所在分句。
PreferenceCandidateDraft? _detectInLine(String rawLine) {
  final text = normalizePreferenceCandidateContent(rawLine);
  if (text.isEmpty) return null;

  RegExpMatch? bestMatch;
  _CandidateRule? bestRule;
  for (final rule in _rules) {
    final match = rule.pattern.firstMatch(text);
    if (match == null) continue;
    // 先出现先得；同一位置按句式表顺序（`<` 保留先遍历到的规则）。
    if (bestMatch == null || match.start < bestMatch.start) {
      bestMatch = match;
      bestRule = rule;
    }
  }
  if (bestMatch == null || bestRule == null) return null;

  final content = _clauseAround(text, bestMatch.start, bestMatch.end);
  if (content.isEmpty ||
      content.length > preferenceCandidateMaxContentLength) {
    return null;
  }
  return PreferenceCandidateDraft(
    category: _categoryOf(content, bestRule.fallbackCategory),
    title: _titleOf(content),
    content: content,
    sourceDetail: preferenceCandidateRuleSourceDetail,
  );
}

/// 一条句式规则：触发正则 + 没命中关键词时的默认分类。
class _CandidateRule {
  const _CandidateRule(this.pattern, this.fallbackCategory);

  final RegExp pattern;
  final PreferenceCandidateCategory fallbackCategory;
}

/// 句式表（顺序只在同一匹配位置时作优先级）。
final List<_CandidateRule> _rules = <_CandidateRule>[
  // ① 以后别… / 以后不要… / 今后不再…（「以后不」后接非偏好词形的不再命中）。
  _CandidateRule(
    RegExp(r'(?:以后|今后)(?:别再|不要再|不再|不要|别|不(?!同|断|少|久|错))'),
    PreferenceCandidateCategory.schedule,
  ),
  // ② 我不吃… / 我不能喝… / 我忌口…。
  _CandidateRule(
    RegExp(r'我(?:不能吃|不能喝|不吃|不喝|不碰|忌口)'),
    PreferenceCandidateCategory.diet,
  ),
  // ③ 记住，我… / 记下我…（「我的 / 我们」不当作偏好主语）。
  _CandidateRule(
    RegExp(r'(?:帮我记住|记住|记一下|记下)[，,、:：]?\s*我(?!的|们)'),
    PreferenceCandidateCategory.other,
  ),
  // ④ 下次提醒我… / 下次记得提醒我…。
  _CandidateRule(
    RegExp(r'下次(?:记得)?提醒我'),
    PreferenceCandidateCategory.schedule,
  ),
];

/// 关键词粗分档：顺序即优先级（地点最具体先判，祈使句里常见的时间词最泛，最后判）。
///
/// 只用于「句式已命中后」校正分类，不参与是否命中的判断。
const List<(PreferenceCandidateCategory, List<String>)> _keywordRules =
    <(PreferenceCandidateCategory, List<String>)>[
      (
        PreferenceCandidateCategory.places,
        <String>[
          '常去',
          '经常去',
          '地点',
          '超市',
          '健身房',
          '市场',
          '医院',
          '公园',
          '商场',
          '公司',
          '学校',
          '附近',
        ],
      ),
      (
        PreferenceCandidateCategory.spending,
        <String>[
          '花钱',
          '消费',
          '预算',
          '记账',
          '价格',
          '打折',
          '便宜',
          '牌子',
          '品牌',
          '网购',
          '买',
        ],
      ),
      (
        PreferenceCandidateCategory.diet,
        <String>[
          '不吃',
          '不喝',
          '忌口',
          '过敏',
          '辣',
          '甜',
          '咸',
          '香菜',
          '花生',
          '海鲜',
          '咖啡',
          '牛奶',
          '素食',
        ],
      ),
      (
        PreferenceCandidateCategory.schedule,
        <String>[
          '作息',
          '起床',
          '睡觉',
          '叫醒',
          '失眠',
          '提醒',
          '每天',
          '每周',
          '早上',
          '上午',
          '中午',
          '下午',
          '晚上',
          '半夜',
        ],
      ),
    ];

/// 分句边界：句末标点 + 逗号；顿号不切。
///
/// 换行不在此列：入口已按行切开（[detectPreferenceCandidate]），扫分句时
/// 文本里不会再有换行符（保留 `\n` 只会是永不命中的死边界，评审 C2）。
const String _clauseBoundaries = '。！？!?；;，,';

/// 关键词粗分档；都没命中时用句式规则的默认分类。
PreferenceCandidateCategory _categoryOf(
  String content,
  PreferenceCandidateCategory fallback,
) {
  for (final (category, keywords) in _keywordRules) {
    for (final keyword in keywords) {
      if (content.contains(keyword)) return category;
    }
  }
  return fallback;
}

/// 取命中位置所在分句（不含边界标点，去首尾空白）。
String _clauseAround(String text, int matchStart, int matchEnd) {
  var start = matchStart;
  while (start > 0 && !_clauseBoundaries.contains(text[start - 1])) {
    start--;
  }
  var end = matchEnd;
  while (end < text.length && !_clauseBoundaries.contains(text[end])) {
    end++;
  }
  return text.substring(start, end).trim();
}

/// 标题取内容前缀（不改写）；超长时截到 39 个 UTF-16 单元 + `…`，总长 40。
String _titleOf(String content) {
  if (content.length <= preferenceCandidateMaxTitleLength) return content;
  var cut = preferenceCandidateMaxTitleLength - 1;
  // 不把代理对切成半个字符（标题上限按 UTF-16 单元计，与 store 校验一致）。
  if (cut > 0) {
    final unit = content.codeUnitAt(cut - 1);
    if (unit >= 0xD800 && unit <= 0xDBFF) cut -= 1;
  }
  return '${content.substring(0, cut)}…';
}
