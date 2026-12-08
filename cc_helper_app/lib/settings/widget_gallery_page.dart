// ============================================================================
// settings/widget_gallery_page.dart —— 桌面小组件画廊页（方向 C · 提案 §5.3）
// ----------------------------------------------------------------------------
// 依据：docs/design/redesign-2026-12-06/proposal-c.md §5.3（设置入口、画廊页、
//       选中后添加到桌面、手动路径）+ 原型 shots-widgets.js（widget-gallery /
//       widget-gallery-pick / widget-gallery-done / widget-gallery-manual）。
//
// 【口径】
//   · 「所有的小部件」严格 = AndroidManifest 注册的 provider（原六类 + 五种新卡片）
//     （`kWidgetGalleryItems`）；名称复用 `widget_title_*` 六串；
//   · 预览产出 = **Flutter 重绘 mock**（RemoteViews 无法在 Flutter 内渲染），
//     按 `widget_*.xml` 的 minWidth/minHeight 等比缩（缺省 0.66，窄屏再收）；
//     卡区注明「预览示意，实际以桌面渲染为准」；mock 数据为虚构示意
//     （提案 §4），不读任何真实业务数据；
//   · 一键添加 = `AppWidgetManager.requestPinAppWidget`：**只发起系统钉选
//     请求**，添加与否由用户在启动器确认，**不能静默添加**（AD-021 口径
//     下桌面写入面不变）；启动器不支持 → 四步手动引导（原型 manual 镜头）；
//   · 「已添加态」= `addedWidgetCount > 0`（如实读个数，读不到当 0）。
//
// 【纪律】
//   · **零裸色值**：颜色一律取自 `tokens/app_tokens.dart`；
//   · mock 内字号 / 间距按原型像素（缩放 mock，非 AppFontScale 语义字阶），
//     页面文案（提示 / 底栏 / 步骤）仍走字阶令牌；
//   · 状态不只靠颜色：已添加态有文字说明，不只给徽章。
// ============================================================================

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'settings_widgets.dart';
import 'widget_gallery_channel.dart';

/// 画廊条目（六类小组件；与 `widget_*.xml` / `widget_title_*` 一一对应）。
class WidgetGalleryItem {
  /// 构造条目。
  const WidgetGalleryItem({
    required this.key,
    required this.name,
    required this.description,
    required this.iconKey,
    required this.providerClass,
    required this.designHeight,
    required this.cellWidth,
    required this.cellHeight,
  });

  /// 稳定 id（测试定位用）。
  final String key;

  /// 显示名（**复用 `widget_title_*` 六串，逐字一致**）。
  final String name;

  /// 用途及动作边界（与 Android `widget_description_*` 保持一致）。
  final String description;

  /// 预览头部的线性图标 key（[LineIcon]）。
  final String iconKey;

  /// provider 全限定名（钉选 / 计数通道参数；白名单见通道文件）。
  final String providerClass;

  /// 设计高度（`minHeight` dp；`widget_*.xml`：四类 248、支出 / 体重 144）。
  final double designHeight;

  /// 目标格宽（`targetCellWidth`；底栏「X×Y 格」用）。
  final int cellWidth;

  /// 目标格高（`targetCellHeight`）。
  final int cellHeight;

  /// 设计宽度（六类 `minWidth` 均为 250dp）。
  double get designWidth => cellWidth == 2 ? 144 : 250;

  /// 底栏格数说明（如「4×4 格」；与 `widget_*.xml` 实值一致）。
  String get cellLabel => '$cellWidth×$cellHeight 格';
}

/// 画廊注册条目（顺序与 AndroidManifest 注册 / Kotlin 白名单一致）。
///
/// `final` 而非 `const`：`providerClass` 按下标取自 [kWidgetProviderClasses]，
/// 而 Dart 常量表达式不支持 const 列表下标（真源单份、不复制串）。
final List<WidgetGalleryItem> kWidgetGalleryItems = <WidgetGalleryItem>[
  WidgetGalleryItem(
    key: 'todo',
    name: '待办',
    description: '查看未完成待办及今日、逾期数量；可完成，并在 15 秒内撤销。',
    iconKey: 'todo',
    providerClass: kWidgetProviderClasses[0],
    designHeight: 248,
    cellWidth: 4,
    cellHeight: 4,
  ),
  WidgetGalleryItem(
    key: 'items',
    name: '物品',
    description: '按到期日查看管理中物品；只读摘要，点按打开查看。',
    iconKey: 'box',
    providerClass: kWidgetProviderClasses[1],
    designHeight: 248,
    cellWidth: 4,
    cellHeight: 4,
  ),
  WidgetGalleryItem(
    key: 'notes',
    name: '笔记',
    description: '查看最近更新的笔记标题；只读摘要，点按打开查看。',
    iconKey: 'note',
    providerClass: kWidgetProviderClasses[2],
    designHeight: 248,
    cellWidth: 4,
    cellHeight: 4,
  ),
  WidgetGalleryItem(
    key: 'habits',
    name: '习惯',
    description: '查看今日打卡状态与连续天数；可打卡，当天可撤销。',
    iconKey: 'flame',
    providerClass: kWidgetProviderClasses[3],
    designHeight: 248,
    cellWidth: 4,
    cellHeight: 4,
  ),
  WidgetGalleryItem(
    key: 'ledger',
    name: '本月支出',
    description: '查看本月支出合计；只读摘要，点按打开记账。',
    iconKey: 'yen',
    providerClass: kWidgetProviderClasses[4],
    designHeight: 144,
    cellWidth: 4,
    cellHeight: 2,
  ),
  WidgetGalleryItem(
    key: 'weight',
    name: '体重',
    description: '查看最新体重与记录日期，有前次记录时显示变化；只读摘要，点按打开查看。',
    iconKey: 'scale',
    providerClass: kWidgetProviderClasses[5],
    designHeight: 144,
    cellWidth: 4,
    cellHeight: 2,
  ),
  WidgetGalleryItem(
    key: 'schedule',
    name: '日常安排',
    description: '选择今天、未来7天或未定日期，支持日期混排和模块分组；可完成待办和打卡。',
    iconKey: 'calendar',
    providerClass: kWidgetProviderClasses[6],
    designHeight: 216,
    cellWidth: 4,
    cellHeight: 3,
  ),
  WidgetGalleryItem(
    key: 'single_habit',
    name: '单习惯',
    description: '固定关注一个习惯；今日打卡及撤销，每张卡片独立选择。',
    iconKey: 'flame',
    providerClass: kWidgetProviderClasses[7],
    designHeight: 160,
    cellWidth: 2,
    cellHeight: 2,
  ),
  WidgetGalleryItem(
    key: 'spend',
    name: '支出',
    description: '查看今天和本月支出，点数字查看同一范围明细。',
    iconKey: 'yen',
    providerClass: kWidgetProviderClasses[8],
    designHeight: 160,
    cellWidth: 2,
    cellHeight: 2,
  ),
  WidgetGalleryItem(
    key: 'overview',
    name: '日常概览',
    description: '将日常安排、固定习惯和支出放在一张卡片；独立设置范围和分组。',
    iconKey: 'calendar',
    providerClass: kWidgetProviderClasses[9],
    designHeight: 344,
    cellWidth: 4,
    cellHeight: 4,
  ),
  WidgetGalleryItem(
    key: 'quick_actions',
    name: '快捷操作',
    description: '直接新建记账、待办、笔记，或打开本地工具。',
    iconKey: 'widgets',
    providerClass: kWidgetProviderClasses[10],
    designHeight: 72,
    cellWidth: 4,
    cellHeight: 1,
  ),
];

/// 桌面小组件画廊页（2 列六类预览；选中后底部「添加到桌面」）。
class WidgetGalleryPage extends ConsumerStatefulWidget {
  /// 构造画廊页。
  const WidgetGalleryPage({super.key});

  @override
  ConsumerState<WidgetGalleryPage> createState() => _WidgetGalleryPageState();
}

class _WidgetGalleryPageState extends ConsumerState<WidgetGalleryPage>
    with WidgetsBindingObserver {
  /// 预览等比缩放（原型 `.wscale` scale(.66)；250dp 卡缩到 165dp 宽）。
  static const double _previewScale = 0.66;

  /// 选中条目下标（null = 未选；未选不显示底栏，同原型）。
  int? _selected;

  /// 启动器是否支持一键钉选（**null = 还没读到**；OV-3 不假装）。
  bool? _pinSupported;

  /// 钉选请求在途（防重复发起）。
  bool _busy = false;

  /// 选中条目已添加到桌面的个数（0 = 未添加 / 没读到；如实）。
  int _addedCount = 0;

  /// 已发起钉选请求、用户尚未（或未）在启动器确认。
  bool _pinInitiated = false;

  /// 选中、钉选后和回前台的读数共享代次，旧请求不能覆盖新状态。
  int _countRequest = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readPinSupport();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshSelectedCount());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 读启动器钉选支持（读不到通道会如实回 false → 手动引导）。
  Future<void> _readPinSupport() async {
    final supported = await ref
        .read(widgetGalleryChannelProvider)
        .isPinSupported();
    if (!mounted) return;
    setState(() => _pinSupported = supported);
  }

  /// 选中某类（读「已添加态」个数；如实 0）。
  Future<void> _select(int index) async {
    if (_busy) return;
    setState(() {
      _selected = index;
      _pinInitiated = false;
      // 上一条目的个数不能带到新条目上（读数回来前如实按「未添加」显示）。
      _addedCount = 0;
    });
    await _refreshSelectedCount();
  }

  Future<void> _refreshSelectedCount() async {
    final index = _selected;
    if (index == null) return;
    final request = ++_countRequest;
    final count = await ref
        .read(widgetGalleryChannelProvider)
        .addedWidgetCount(kWidgetGalleryItems[index].providerClass);
    // 同项 A→B→A、钉选后读取与 resume 交错时，也只认最新请求。
    if (!mounted || _selected != index || request != _countRequest) return;
    setState(() => _addedCount = count);
  }

  /// 发起系统钉选请求（**只发起**；确认在启动器）。
  ///
  /// · true → 重读个数：用户已在桌面确认则直接进「已添加态」；否则给
  ///   「已发起」说明（不谎报已添加）；
  /// · false → 如实转手动引导（原型 manual 镜头），不报「已发起」。
  Future<void> _pinSelected() async {
    final index = _selected;
    if (index == null || _busy) return;
    final item = kWidgetGalleryItems[index];
    final channel = ref.read(widgetGalleryChannelProvider);
    setState(() => _busy = true);
    try {
      final initiated = await channel.pinWidget(item.providerClass);
      if (!mounted || _selected != index) return;
      if (!initiated) {
        setState(() {
          _pinSupported = false;
          _pinInitiated = false;
        });
        return;
      }
      setState(() => _pinInitiated = true);
      // 请求发起不等于添加成功；系统确认后回前台还会重新读取。
      await _refreshSelectedCount();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final manual = _pinSupported == false;
    final hint = manual
        ? '当前桌面不支持一键添加，按下面四步手动添加。'
        : '共 ${kWidgetGalleryItems.length} 个小组件。点选一个，再点「添加到桌面」。';
    final selectedItem = _selected == null
        ? null
        : kWidgetGalleryItems[_selected!];
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: '桌面小组件'),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sp4,
                  AppSpacing.sp2,
                  AppSpacing.sp4,
                  AppSpacing.sp4,
                ),
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sp4,
                      AppSpacing.sp1,
                      AppSpacing.sp4,
                      AppSpacing.sp1,
                    ),
                    child: Text(
                      // 选中后在既有提示中补用途；不显示系统 description 的宿主
                      // 仍可在此读到范围和动作边界，手动添加模式也适用。
                      selectedItem == null
                          ? hint
                          : '${selectedItem.name}：${selectedItem.description}\n$hint',
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        height: AppFontScale.bodySmall.lineHeight,
                        color: tokens.color('sub'),
                        fontFamilyFallback: AppFontScale.sansStack,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sp4,
                      AppSpacing.sp1,
                      AppSpacing.sp4,
                      AppSpacing.sp3,
                    ),
                    child: Text(
                      '预览示意，格数与实际大小由桌面决定。',
                      style: TextStyle(
                        fontSize: AppFontScale.micro.size,
                        height: AppFontScale.micro.lineHeight,
                        color: tokens.color('sub'),
                        fontFamilyFallback: AppFontScale.sansStack,
                      ),
                    ),
                  ),
                  if (manual) _manualSteps(tokens),
                  _grid(tokens),
                ],
              ),
            ),
            if (_selected != null && !manual)
              _bottomBar(tokens, kWidgetGalleryItems[_selected!]),
          ],
        ),
      ),
    );
  }

  /// 手动添加四步（原型 widget-gallery-manual 的 `.grp` 卡）。
  Widget _manualSteps(AppTokenSet tokens) {
    const steps = <String>[
      '长按桌面空白处',
      '在菜单里选「小组件」',
      '找到 CC；小米桌面可从「全部应用」进入「安卓小部件」',
      '把要用的那个拖到桌面',
    ];
    return SettingsGroup(
      key: const Key('widget-gallery-manual'),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sp4,
            AppSpacing.sp3,
            AppSpacing.sp4,
            AppSpacing.sp3,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        width: 16,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.6,
                            color: tokens.color('sub'),
                            fontFamilyFallback: AppFontScale.sansStack,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sp2),
                      Expanded(
                        child: Text(
                          steps[i],
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.6,
                            color: tokens.color('text'),
                            fontFamilyFallback: AppFontScale.sansStack,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// 2 列预览网格（原型 `.wgal`：列距 12 / 行距 20；窄屏按列宽再收比例）。
  Widget _grid(AppTokenSet tokens) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        2,
        AppSpacing.sp4,
        AppSpacing.sp5,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          const gap = 12.0;
          // 每列宽 = 剩余宽减列距对半；比例不超 0.66（原型画法），320dp 再收。
          final columnWidth = (constraints.maxWidth - gap) / 2;
          // 选中环两边各 2dp 也属于列宽，不能在预览宽之外再次加宽。
          final scale =
              (columnWidth - 4) / kWidgetGalleryItems.first.designWidth;
          final effectiveScale = scale < _previewScale ? scale : _previewScale;
          return Wrap(
            spacing: gap,
            runSpacing: 20,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: <Widget>[
              for (var i = 0; i < kWidgetGalleryItems.length; i++)
                SizedBox(
                  width: columnWidth,
                  child: _gridItem(tokens, i, effectiveScale),
                ),
            ],
          );
        },
      ),
    );
  }

  /// 单个画廊条目（预览 + 卡下名称 + 选中徽章）。
  Widget _gridItem(AppTokenSet tokens, int index, double scale) {
    final item = kWidgetGalleryItems[index];
    final on = _selected == index;
    return Semantics(
      button: true,
      enabled: !_busy,
      selected: on,
      label: '${item.name}小组件',
      child: InkWell(
        key: Key('widget-gallery-item-${item.key}'),
        onTap: _busy ? null : () => _select(index),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                // 选中圈：2px blue 描边（原型 .witem.on .wprev）；未选用
                // bg 色占位环，选中不跳版式。
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(tokens.radius('r-sm')),
                    border: Border.all(
                      width: 2,
                      color: on ? tokens.color('blue') : tokens.color('bg'),
                    ),
                  ),
                  child: _preview(tokens, item, scale),
                ),
                if (on)
                  Positioned(
                    right: -7,
                    top: -7,
                    child: _selectionBadge(tokens),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sp2),
            Text(
              item.name,
              textAlign: TextAlign.center,
              // 原型 .wname：13px；选中 text + 600，未选 sub。
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                color: on ? tokens.color('text') : tokens.color('sub'),
                fontFamilyFallback: AppFontScale.sansStack,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 选中徽章（22px blue 圆 + bg 色分隔圈；放预览容器外侧，原型 `.wbadge`）。
  Widget _selectionBadge(AppTokenSet tokens) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: tokens.color('blue'),
        shape: BoxShape.circle,
        border: Border.all(color: tokens.color('bg'), width: 2),
      ),
      child: Center(
        child: LineIcon('check', size: 14, color: tokens.color('chart-text')),
      ),
    );
  }

  /// 预览容器：设计尺寸（250×designHeight）按 [scale] 等比缩 + 裁切。
  ///
  /// ⚠️ mock 内文字**不随全局字号放大**（TextScaler.noScaling）：缩略示意
  ///   版式一旦被系统字号撑开就失真；真实小组件文字由桌面渲染决定。
  Widget _preview(AppTokenSet tokens, WidgetGalleryItem item, double scale) {
    final boxWidth = item.designWidth * scale;
    final boxHeight = item.designHeight * scale;
    return SizedBox(
      width: boxWidth,
      height: boxHeight,
      child: ClipRRect(
        borderRadius: BorderRadius.all(tokens.radius('r-sm')),
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.noScaling),
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: item.designWidth,
            maxWidth: item.designWidth,
            minHeight: item.designHeight,
            maxHeight: item.designHeight,
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.topLeft,
              child: _mockCard(tokens, item),
            ),
          ),
        ),
      ),
    );
  }

  /// 重绘 mock 卡（**虚构示意数据**，按原型 shots-widgets.js 六卡画法）。
  ///
  /// ⚠️ 画在 250×designHeight 设计尺寸上，由 [_preview] 统一缩放；
  ///   switch 全枚举六类、无 default（新增类别漏画时由穷举性检查揪出）。
  Widget _mockCard(AppTokenSet tokens, WidgetGalleryItem item) {
    final children = <Widget>[];
    // 头部：16px 图标 + 14/600 标题（+ 可选计数）。
    children.add(
      Row(
        children: <Widget>[
          LineIcon(item.iconKey, size: 16, color: tokens.color('text')),
          const SizedBox(width: 6),
          Text(
            item.name,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: tokens.color('text'),
              fontFamilyFallback: AppFontScale.sansStack,
            ),
          ),
          const Spacer(),
          if (item.key == 'todo')
            _mockCount(tokens, '今天 2 · 逾期 1')
          else if (item.key == 'items')
            _mockCount(tokens, '今天到期 1'),
        ],
      ),
    );
    switch (item.key) {
      case 'todo':
        children.add(_mockRow(tokens, '取快递', '今天 15:00'));
        children.add(_mockRow(tokens, '交水电费', '已逾期 1 天', topLine: true));
        children.add(_mockFoot(tokens, '另有 3 条，打开查看'));
      case 'items':
        children.add(_mockRow(tokens, '牛奶', '还剩 1 天'));
        children.add(_mockFoot(tokens, '另有 2 条，打开查看'));
      case 'notes':
        children.add(_mockRow(tokens, '买猫粮要买无谷的', '更新于 12-05'));
        children.add(_mockFoot(tokens, '更新于 09:00'));
      case 'habits':
        children.add(_mockRow(tokens, '每天喝八杯水', '今天未打卡 · 连续 6 天'));
        children.add(
          _mockRow(tokens, '每天读书 20 分钟', '今天已打卡 · 连续 2 天', topLine: true),
        );
        children.add(_mockFoot(tokens, '更新于 09:00'));
      case 'ledger':
        children.add(_mockBig(tokens, '1,286.50'));
        children.add(_mockFoot(tokens, '12 月 · 更新于 09:00'));
      case 'schedule':
        children.add(_mockFoot(tokens, '今天 · 模块分组 · 3 项'));
        children.add(_mockRow(tokens, '取快递', '待办 · 16:00 · 完成'));
        children.add(_mockRow(tokens, '牛奶', '今天到期 · 查看'));
        children.add(_mockFoot(tokens, '查看全部安排'));
      case 'single_habit':
        children.add(_mockRow(tokens, '阅读', '今天未打卡'));
        children.add(_mockFoot(tokens, '连续 4 天 · 打卡'));
      case 'spend':
        children.add(_mockFoot(tokens, '今日支出'));
        children.add(_mockBig(tokens, '¥36.00'));
        children.add(_mockCount(tokens, '本月 ¥386.00'));
      case 'overview':
        children.add(_mockFoot(tokens, '今天 · 模块分组 · 3 项'));
        children.add(_mockRow(tokens, '取快递', '待办 · 16:00 · 完成'));
        children.add(_mockRow(tokens, '牛奶', '今天到期 · 查看'));
        children.add(_mockFoot(tokens, '阅读 · 今天未打卡'));
        children.add(_mockBig(tokens, '¥36.00'));
        children.add(_mockFoot(tokens, '今日支出 · 本月 ¥386.00'));
      case 'quick_actions':
        children.clear();
        children.add(
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final entry in [
                ('yen', '记账'),
                ('check', '待办'),
                ('note', '笔记'),
                ('filter', '工具'),
              ])
                Column(
                  children: [
                    LineIcon(entry.$1, size: 16, color: tokens.color('blue-d')),
                    const SizedBox(height: 4),
                    Text(
                      entry.$2,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.color('text'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
      case 'weight':
        children.add(_mockBig(tokens, '68.4'));
        children.add(_mockFoot(tokens, 'kg · 较上次 -0.2'));
    }
    return Container(
      width: item.designWidth,
      height: item.designHeight,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-xl')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }

  /// mock 头部计数（12/500 sub，原型 `.wcount`）。
  Widget _mockCount(AppTokenSet tokens, String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: tokens.color('sub'),
        fontFamilyFallback: AppFontScale.sansStack,
      ),
    );
  }

  /// mock 一行（15/500 标题 + 12 sub 说明；[topLine] = 行顶发丝线，
  /// 原型 `.wrow + .wrow` 的 border-top）。
  Widget _mockRow(
    AppTokenSet tokens,
    String title,
    String subtitle, {
    bool topLine = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: topLine ? tokens.color('line') : tokens.color('card'),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              height: 1.35,
              color: tokens.color('text'),
              fontFamilyFallback: AppFontScale.sansStack,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: tokens.color('sub'),
              fontFamilyFallback: AppFontScale.sansStack,
            ),
          ),
        ],
      ),
    );
  }

  /// mock 大数字（26/700，原型 `.wn`；与 [AppFontScale.num] 同值）。
  Widget _mockBig(AppTokenSet tokens, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            height: 1.2,
            color: tokens.color('text'),
            fontFamilyFallback: AppFontScale.sansStack,
          ),
        ),
      ),
    );
  }

  /// mock 尾注（12 sub，原型 `.ws`）。
  Widget _mockFoot(AppTokenSet tokens, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          height: 1.45,
          color: tokens.color('sub'),
          fontFamilyFallback: AppFontScale.sansStack,
        ),
      ),
    );
  }

  /// 底栏（已选信息 / 已添加态 + 主按钮；原型 `.wbar`）。
  Widget _bottomBar(AppTokenSet tokens, WidgetGalleryItem item) {
    final added = _addedCount > 0;
    return Container(
      key: const Key('widget-gallery-bar'),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        border: Border(top: BorderSide(color: tokens.color('line'))),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp4,
      ),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (added)
                    Text(
                      '已添加到桌面，可在桌面长按调整大小',
                      style: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        height: AppFontScale.bodySmall.lineHeight,
                        color: tokens.color('sub'),
                        fontFamilyFallback: AppFontScale.sansStack,
                      ),
                    )
                  else ...<Widget>[
                    Text.rich(
                      TextSpan(
                        text: '已选 ',
                        style: TextStyle(
                          fontSize: AppFontScale.bodySmall.size,
                          height: AppFontScale.bodySmall.lineHeight,
                          color: tokens.color('sub'),
                          fontFamilyFallback: AppFontScale.sansStack,
                        ),
                        children: <TextSpan>[
                          TextSpan(
                            text: item.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: tokens.color('text'),
                            ),
                          ),
                          TextSpan(text: ' · ${item.cellLabel}'),
                        ],
                      ),
                    ),
                    if (_pinInitiated)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sp1),
                        child: Text(
                          '已发起添加请求，请在桌面弹出的确认框里确认。',
                          style: TextStyle(
                            fontSize: AppFontScale.micro.size,
                            height: AppFontScale.micro.lineHeight,
                            color: tokens.color('sub'),
                            fontFamilyFallback: AppFontScale.sansStack,
                          ),
                        ),
                      ),
                    if (_pinSupported == null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sp1),
                        child: Text(
                          '正在确认桌面是否支持一键添加…',
                          style: TextStyle(
                            fontSize: AppFontScale.micro.size,
                            height: AppFontScale.micro.lineHeight,
                            color: tokens.color('sub'),
                            fontFamilyFallback: AppFontScale.sansStack,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sp3),
            if (added)
              FilledButton(
                key: const Key('widget-gallery-done-button'),
                onPressed: () => Navigator.of(context).maybePop(),
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.color('blue-bg'),
                  foregroundColor: tokens.color('blue-d'),
                  minimumSize: const Size(44, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                child: const Text('完成'),
              )
            else
              FilledButton(
                key: const Key('widget-gallery-pin-button'),
                onPressed: _busy ? null : _pinSelected,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.color('blue'),
                  foregroundColor: tokens.color('chart-text'),
                  minimumSize: const Size(44, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                child: const Text('添加到桌面'),
              ),
          ],
        ),
      ),
    );
  }
}
