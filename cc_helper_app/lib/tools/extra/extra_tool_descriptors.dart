import 'package:flutter/widgets.dart' show BuildContext, Widget, WidgetBuilder;

import 'extra_tools_pages.dart';

/// 可挂载到本地工具总目录的稳定工具描述。
class ExtraToolEntry {
  /// 创建一个本地工具目录项。
  const ExtraToolEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.keywords,
    required this.categoryKey,
    required this.icon,
    required this.builder,
  });

  /// 工具稳定标识。
  final String id;

  /// 用户可见名称。
  final String title;

  /// 工具用途描述。
  final String subtitle;

  /// 供目录搜索使用的关键词。
  final String keywords;

  /// 工具分类：calc、finance、life 或 dev。
  final String categoryKey;

  /// LineIcon 图标 key。
  final String icon;

  /// 工具页面构建器。
  final WidgetBuilder builder;
}

/// 构建完整的十四项离线工具清单。
List<ExtraToolEntry> buildExtraToolEntries() => <ExtraToolEntry>[
  const ExtraToolEntry(
    id: 'extra_sci_calc', title: '科学计算器', subtitle: '表达式求值、常用函数与计算历史', keywords: '科学 计算器 三角 函数',
    categoryKey: 'calc', icon: 'chart', builder: _scientific,
  ),
  const ExtraToolEntry(
    id: 'extra_tax', title: '个税计算器', subtitle: '估算综合所得全年个税与月均实发', keywords: '个人所得税 税前 工资 年终奖',
    categoryKey: 'finance', icon: 'yen', builder: _tax,
  ),
  const ExtraToolEntry(
    id: 'extra_time_calc', title: '时间计算器', subtitle: '时长加减与跨天时刻推算', keywords: '时间 时长 时刻 跨天',
    categoryKey: 'calc', icon: 'clock', builder: _time,
  ),
  const ExtraToolEntry(
    id: 'extra_cn_num', title: '数字转中文大写', subtitle: '人民币金额大写与普通中文数字', keywords: '人民币 大写 金额 数字 中文',
    categoryKey: 'calc', icon: 'wallet', builder: _chineseNumber,
  ),
  const ExtraToolEntry(
    id: 'extra_password', title: '随机密码生成', subtitle: '安全随机密码、字符集与强度提示', keywords: '密码 随机 安全 强度',
    categoryKey: 'life', icon: 'lock', builder: _password,
  ),
  const ExtraToolEntry(
    id: 'extra_pomodoro', title: '番茄时钟', subtitle: '专注、短休、长休与自定义倒计时', keywords: '番茄钟 专注 倒计时 计时',
    categoryKey: 'life', icon: 'clock', builder: _pomodoro,
  ),
  const ExtraToolEntry(
    id: 'extra_coin_dice', title: '抛硬币 & 掷骰子', subtitle: '正反面统计与多面骰子历史', keywords: '硬币 骰子 随机 点数',
    categoryKey: 'life', icon: 'spark', builder: _coinDice,
  ),
  const ExtraToolEntry(
    id: 'extra_rand_num', title: '随机数生成', subtitle: '区间整数抽取，支持不重复', keywords: '随机数 整数 抽样 不重复',
    categoryKey: 'life', icon: 'filter', builder: _randomNumbers,
  ),
  const ExtraToolEntry(
    id: 'extra_barrage', title: '手持弹幕', subtitle: '横向大字滚动展示文案', keywords: '弹幕 全屏 横屏 滚动',
    categoryKey: 'life', icon: 'speaker', builder: _barrage,
  ),
  const ExtraToolEntry(
    id: 'extra_scoreboard', title: '记分牌', subtitle: '多队加减分、撤销与归零', keywords: '记分 比分 队伍 撤销',
    categoryKey: 'life', icon: 'flag', builder: _scoreboard,
  ),
  const ExtraToolEntry(
    id: 'extra_ruler', title: '屏幕尺子', subtitle: '厘米与英寸刻度、校准和双游标测距', keywords: '尺子 长度 测距 校准 厘米 英寸',
    categoryKey: 'life', icon: 'scale', builder: _ruler,
  ),
  const ExtraToolEntry(
    id: 'extra_text_diff', title: '文本差异对比', subtitle: '逐行 LCS 差异、统计与报告复制', keywords: '文本 对比 差异 LCS 开发',
    categoryKey: 'dev', icon: 'edit', builder: _textDiff,
  ),
  const ExtraToolEntry(
    id: 'extra_pangu', title: '盘古之白', subtitle: '在汉字与半角英文数字之间插入空格', keywords: '排版 空格 盘古 中文 英文',
    categoryKey: 'dev', icon: 'note', builder: _pangu,
  ),
  const ExtraToolEntry(
    id: 'extra_morse', title: '摩斯电码', subtitle: '英文、数字、常用标点双向转换', keywords: '摩斯 电码 编码 解码',
    categoryKey: 'dev', icon: 'chat', builder: _morse,
  ),
];

Widget _scientific(BuildContext context) => const ExtraScientificCalculatorPage();
Widget _tax(BuildContext context) => const ExtraTaxPage();
Widget _time(BuildContext context) => const ExtraTimeCalculatorPage();
Widget _chineseNumber(BuildContext context) => const ExtraChineseNumberPage();
Widget _password(BuildContext context) => const ExtraPasswordPage();
Widget _pomodoro(BuildContext context) => const ExtraPomodoroPage();
Widget _coinDice(BuildContext context) => const ExtraCoinDicePage();
Widget _randomNumbers(BuildContext context) => const ExtraRandomNumberPage();
Widget _barrage(BuildContext context) => const ExtraBarragePage();
Widget _scoreboard(BuildContext context) => const ExtraScoreboardPage();
Widget _ruler(BuildContext context) => const ExtraRulerPage();
Widget _textDiff(BuildContext context) => const ExtraTextDiffPage();
Widget _pangu(BuildContext context) => const ExtraPanguPage();
Widget _morse(BuildContext context) => const ExtraMorsePage();
