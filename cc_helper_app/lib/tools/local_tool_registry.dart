import 'package:material_ui/material_ui.dart';

import 'extra/extra_tool_descriptors.dart';
import 'kit_dev_tools_page.dart';
import 'kit_finance_tools_page.dart';
import 'kit_life_tools_page.dart';
import 'local_tools_page.dart';

/// 本地工具目录分类。
enum LocalToolCategory {
  /// 单位与基础计算。
  calc('计算换算'),

  /// 金融方案测算。
  finance('金融计算'),

  /// 日常生活辅助。
  life('日常效率'),

  /// 开发与文本处理。
  dev('开发文本');

  /// 构造分类。
  const LocalToolCategory(this.label);

  /// 分类显示名称。
  final String label;

  /// 是否开发 / 文本类（P1-7：工具箱收敛时归入默认折叠的“开发文本”组）。
  bool get isDev => this == LocalToolCategory.dev;

  /// 是否日常类（换算、记账类、生活类；P1-7 默认展开的“日常”组）。
  bool get isDaily => !isDev;
}

/// 本地工具目录条目。
class LocalToolItem {
  /// 构造目录条目。
  const LocalToolItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.keywords,
    required this.category,
    required this.icon,
    required this.builder,
  });

  /// 稳定工具标识。
  final String id;

  /// 工具标题。
  final String title;

  /// 工具简述。
  final String subtitle;

  /// 补充搜索词。
  final List<String> keywords;

  /// 工具分类。
  final LocalToolCategory category;

  /// 目录图标 key。
  final String icon;

  /// 工具页构造器。
  final WidgetBuilder builder;

  /// 标题、简介与关键词组成的搜索文本。
  String get searchText => '$title $subtitle ${keywords.join(' ')}';
}

/// 内置的二十项离线工具目录。
final List<LocalToolItem> localToolItems = <LocalToolItem>[
  LocalToolItem(
    id: 'convert',
    title: '单位换算',
    subtitle: '长度、重量、面积、体积、温度、存储、时间',
    keywords: const <String>['摄氏', '华氏', '单位', '换算'],
    category: LocalToolCategory.calc,
    icon: 'filter',
    builder: (_) => const LocalToolFormPage(kind: 'convert', title: '单位换算'),
  ),
  LocalToolItem(
    id: 'date',
    title: '日期间隔',
    subtitle: '计算两个日期相隔多少天',
    keywords: const <String>['自然日', '日期差'],
    category: LocalToolCategory.calc,
    icon: 'calendar',
    builder: (_) => const LocalToolFormPage(kind: 'date', title: '日期间隔'),
  ),
  LocalToolItem(
    id: 'bmi',
    title: 'BMI 与基础代谢',
    subtitle: '计算 BMI，并可选估算基础代谢和每日消耗',
    keywords: const <String>['身高', '体重', 'BMR', 'TDEE'],
    category: LocalToolCategory.calc,
    icon: 'scale',
    builder: (_) => const LocalToolFormPage(kind: 'bmi', title: 'BMI 与基础代谢'),
  ),
  LocalToolItem(
    id: 'random',
    title: '随机选择',
    subtitle: '列出候选项，随机抽取一个',
    keywords: const <String>['抽签', '随机数', '选择困难'],
    category: LocalToolCategory.calc,
    icon: 'spark',
    builder: (_) => const LocalToolFormPage(kind: 'random', title: '随机选择'),
  ),
  LocalToolItem(
    id: 'mortgage',
    title: '房贷计算器',
    subtitle: '比较等额本息与等额本金的还款计划',
    keywords: const <String>['月供', '利息', '贷款', '还款'],
    category: LocalToolCategory.finance,
    icon: 'wallet',
    builder: (_) => const KitFinanceToolPage(kind: 'mortgage'),
  ),
  LocalToolItem(
    id: 'invest',
    title: '复利 / 定投计算器',
    subtitle: '估算投资终值，或反推每月定投金额',
    keywords: const <String>['复利', '定投', '收益', '目标金额'],
    category: LocalToolCategory.finance,
    icon: 'chart',
    builder: (_) => const KitFinanceToolPage(kind: 'invest'),
  ),
  LocalToolItem(
    id: 'lunar',
    title: '农历与节气',
    subtitle: '查看农历、干支、生肖、节气与星期',
    keywords: const <String>['阴历', '干支', '生肖', '公历'],
    category: LocalToolCategory.life,
    icon: 'moon',
    builder: (_) => const KitLifeToolPage(kind: 'lunar'),
  ),
  LocalToolItem(
    id: 'kinship',
    title: '亲戚称呼计算器',
    subtitle: '按关系链查询称呼与逆向称呼',
    keywords: const <String>['亲属', '称谓', '关系'],
    category: LocalToolCategory.life,
    icon: 'user',
    builder: (_) => const KitLifeToolPage(kind: 'kinship'),
  ),
  LocalToolItem(
    id: 'jsonfmt',
    title: 'JSON 格式化',
    subtitle: '格式化、压缩并校验 JSON 文本',
    keywords: const <String>['JSON', '压缩', '校验', '开发'],
    category: LocalToolCategory.dev,
    icon: 'file',
    builder: (_) => const KitDevToolPage(kind: 'jsonfmt'),
  ),
  LocalToolItem(
    id: 'base64',
    title: 'Base64 编解码',
    subtitle: 'UTF-8 文本与 Base64 互转',
    keywords: const <String>['编码', '解码'],
    category: LocalToolCategory.dev,
    icon: 'lock',
    builder: (_) => const KitDevToolPage(kind: 'base64'),
  ),
  LocalToolItem(
    id: 'urlcode',
    title: 'URL 编解码',
    subtitle: '按 URI 组件规则编码或解码',
    keywords: const <String>['百分号编码', '链接'],
    category: LocalToolCategory.dev,
    icon: 'globe',
    builder: (_) => const KitDevToolPage(kind: 'urlcode'),
  ),
  LocalToolItem(
    id: 'timestamp',
    title: '时间戳转换',
    subtitle: '在 Unix 时间戳与本地日期时间间转换',
    keywords: const <String>['秒', '毫秒', '日期'],
    category: LocalToolCategory.dev,
    icon: 'clock',
    builder: (_) => const KitDevToolPage(kind: 'timestamp'),
  ),
  LocalToolItem(
    id: 'cron',
    title: 'Cron 表达式解析',
    subtitle: '解释五段表达式并查看近期触发时间',
    keywords: const <String>['定时任务', '计划任务'],
    category: LocalToolCategory.dev,
    icon: 'calendar',
    builder: (_) => const KitDevToolPage(kind: 'cron'),
  ),
  LocalToolItem(
    id: 'colorconv',
    title: '颜色格式转换',
    subtitle: '解析 HEX、RGB 与 HSL 并预览颜色',
    keywords: const <String>['颜色', '色值', 'RGB', 'HSL'],
    category: LocalToolCategory.dev,
    icon: 'filter',
    builder: (_) => const KitDevToolPage(kind: 'colorconv'),
  ),
  LocalToolItem(
    id: 'hash',
    title: '哈希摘要',
    subtitle: '计算 MD5、SHA1、SHA256 摘要',
    keywords: const <String>['校验和', '摘要', 'SHA-256'],
    category: LocalToolCategory.dev,
    icon: 'shield',
    builder: (_) => const KitDevToolPage(kind: 'hash'),
  ),
  LocalToolItem(
    id: 'uuid',
    title: 'UUID 生成器',
    subtitle: '生成一至十个随机 UUID v4',
    keywords: const <String>['唯一标识', '随机标识'],
    category: LocalToolCategory.dev,
    icon: 'tag',
    builder: (_) => const KitDevToolPage(kind: 'uuid'),
  ),
  LocalToolItem(
    id: 'radix',
    title: '进制转换',
    subtitle: '二、八、十、十六进制互转',
    keywords: const <String>['二进制', '八进制', '十进制', '十六进制'],
    category: LocalToolCategory.dev,
    icon: 'filter',
    builder: (_) => const KitDevToolPage(kind: 'radix'),
  ),
  LocalToolItem(
    id: 'fullwidth',
    title: '全角半角转换',
    subtitle: '转换全角与半角字符及空格',
    keywords: const <String>['字符宽度', '文本'],
    category: LocalToolCategory.dev,
    icon: 'edit',
    builder: (_) => const KitDevToolPage(kind: 'fullwidth'),
  ),
  LocalToolItem(
    id: 'dedupe',
    title: '文本去重与排序',
    subtitle: '按行去重、排序并清理空行',
    keywords: const <String>['升序', '降序', '去空行'],
    category: LocalToolCategory.dev,
    icon: 'reorder',
    builder: (_) => const KitDevToolPage(kind: 'dedupe'),
  ),
  LocalToolItem(
    id: 'charcount',
    title: '字数与字符统计',
    subtitle: '统计字符、中文、词数、行数与 UTF-8 字节',
    keywords: const <String>['字数', '字符数', '词数', '字节'],
    category: LocalToolCategory.dev,
    icon: 'note',
    builder: (_) => const KitDevToolPage(kind: 'charcount'),
  ),
];

/// 将木函类别映射到本地工具分类。
LocalToolCategory? _extraCategory(String categoryKey) => switch (categoryKey) {
  'calc' => LocalToolCategory.calc,
  'finance' => LocalToolCategory.finance,
  'life' => LocalToolCategory.life,
  'dev' => LocalToolCategory.dev,
  _ => null,
};

/// 将木函注册描述转换为本地工具目录条目。
List<LocalToolItem> _extraLocalToolItems() {
  final entries = <LocalToolItem>[];
  for (final entry in buildExtraToolEntries()) {
    final category = _extraCategory(entry.categoryKey);
    if (category == null) continue;
    entries.add(
      LocalToolItem(
        id: entry.id,
        title: entry.title,
        subtitle: entry.subtitle,
        keywords: entry.keywords.split(' '),
        category: category,
        icon: entry.icon,
        builder: entry.builder,
      ),
    );
  }
  return entries;
}

/// 只构建一次的扩展本地工具清单。
///
/// 基础目录 [localToolItems] 保持公开且可变，注册时仍从当前值读取；这样
/// 调用方修改基础目录后，后续注册结果与原有行为一致。
final List<LocalToolItem> _registeredExtraLocalToolItems =
    List<LocalToolItem>.unmodifiable(_extraLocalToolItems());

/// 创建完整本地工具清单；可追加额外目录项。
///
/// 每次都返回可增长的新列表，保持原有调用方可修改返回值的 API 语义；
/// 扩展目录描述只构建一次，避免页面每次 build 重复创建扩展项。
List<LocalToolItem> registerLocalTools({List<LocalToolItem> extra = const []}) {
  final items = <LocalToolItem>[
    ...localToolItems,
    ..._registeredExtraLocalToolItems,
  ];
  if (extra.isNotEmpty) items.addAll(extra);
  return items;
}

/// 日常组：换算、记账类、生活类（P1-7：工具箱首屏默认展开）。
///
/// ⚠️ 只按 [LocalToolCategory.isDaily] 分组，不删工具、不改工具本身。
List<LocalToolItem> dailyTools(List<LocalToolItem> items) =>
    items.where((item) => item.category.isDaily).toList();

/// 开发文本组：开发 / 文本类（P1-7：默认折叠，可在设置中隐藏）。
///
/// ⚠️ 只按 [LocalToolCategory.isDev] 分组，不删工具、不改工具本身。
List<LocalToolItem> devTools(List<LocalToolItem> items) =>
    items.where((item) => item.category.isDev).toList();

/// 浏览态可见清单（无搜索、无分类筛选时的首屏）。
///
/// · `showDevTools` 为 false（设置里隐藏了开发文本组）→ 只留日常组；
/// · 搜索 / 点分类 chip 是**显式意图**，不走本函数，开发类工具仍可搜到、可用。
List<LocalToolItem> browseTools(
  List<LocalToolItem> items, {
  required bool showDevTools,
}) => showDevTools ? List<LocalToolItem>.of(items) : dailyTools(items);
