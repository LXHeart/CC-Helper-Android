import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'settings_widgets.dart';
import 'widget_gallery_channel.dart';

/// 画廊条目（11 类小组件；与 `widget_*.xml` / `widget_title_*` 一一对应）。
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

  /// 显示名（**复用 `widget_title_*` 名称，逐字一致**）。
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

  /// 设计宽度（四格 `minWidth` 均为 250dp）。
  double get designWidth => switch (cellWidth) {
    1 => 72,
    2 => 144,
    _ => 250,
  };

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
    description: '查看今天的习惯，点击打卡或撤销。',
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
    description: '点一下打卡，图标变红。再点一下撤销。',
    iconKey: 'flame',
    providerClass: kWidgetProviderClasses[7],
    designHeight: 72,
    cellWidth: 1,
    cellHeight: 1,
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
    description: '新建记账、待办、笔记，打开工具或开始语音对话。',
    iconKey: 'widgets',
    providerClass: kWidgetProviderClasses[10],
    designHeight: 72,
    cellWidth: 4,
    cellHeight: 1,
  ),
];

/// 桌面小组件画廊页（2 列11 类预览；选中后底部「添加到桌面」）。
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
  WidgetStyle _style = WidgetStyle.paper;

  /// 启动器是否支持一键钉选（**null = 还没读到**；OV-3 不假装）。
  bool? _pinSupported;

  /// 钉选请求在途（防重复发起）。
  bool _busy = false;

  /// 选中条目已添加到桌面的个数（0 = 未添加 / 没读到；如实）。
  int _addedCount = 0;
  bool _countReady = false;

  /// 本次请求前桌面已有的数量。
  int? _pinBaseline;
  bool _pinConfirmed = false;

  bool get _pinInitiated => _pinBaseline != null;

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
      _pinBaseline = null;
      _pinConfirmed = false;
      // 上一条目的个数不能带到新条目上（读数回来前如实按「未添加」显示）。
      _addedCount = 0;
      _countReady = false;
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
    setState(() {
      _addedCount = count;
      _countReady = true;
      final baseline = _pinBaseline;
      if (baseline != null && count > baseline) {
        _pinBaseline = null;
        _pinConfirmed = true;
      }
    });
  }

  /// 发起系统钉选请求（**只发起**；确认在启动器）。
  ///
  /// · true → 重读个数：用户已在桌面确认则直接进「已添加态」；否则给
  ///   「已发起」说明（不谎报已添加）；
  /// · false → 如实转手动引导（原型 manual 镜头），不报「已发起」。
  Future<void> _pinSelected() async {
    final index = _selected;
    if (index == null || _busy || !_countReady || _pinSupported != true) return;
    final item = kWidgetGalleryItems[index];
    final channel = ref.read(widgetGalleryChannelProvider);
    final baseline = _addedCount;
    setState(() {
      _busy = true;
      _pinBaseline = null;
      _pinConfirmed = false;
    });
    try {
      final initiated = await channel.pinWidget(
        item.providerClass,
        style: _style,
      );
      if (!mounted || _selected != index) return;
      if (!initiated) {
        setState(() {
          _pinSupported = false;
        });
        return;
      }
      setState(() => _pinBaseline = baseline);
      // 请求发起不等于添加成功；系统确认后回前台还会重新读取。
      await _refreshSelectedCount();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openHome() async {
    final opened = await ref.read(widgetGalleryChannelProvider).openHome();
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('请按手机的主页键或使用回桌面手势查看。')));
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
            _styleSelector(tokens),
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
                      '预览示意，格数与实际大小由桌面决定。点桌面卡片的 ⋮ 可单独换样式。',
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

  Widget _styleSelector(AppTokenSet tokens) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          for (final style in WidgetStyle.values)
            Expanded(
              child: Semantics(
                selected: _style == style,
                child: TextButton(
                  key: Key('widget-style-${style.name}'),
                  onPressed: _busy
                      ? null
                      : () => setState(() => _style = style),
                  style: TextButton.styleFrom(
                    backgroundColor: _style == style
                        ? tokens.color('green')
                        : null,
                    foregroundColor: tokens.color(
                      _style == style ? 'on-green' : 'sub',
                    ),
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  child: FittedBox(child: Text(style.label)),
                ),
              ),
            ),
        ],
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
        // 选中态由预览的圆角描边和勾表示，避免在卡片和名称后铺矩形水波纹。
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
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
        child: LineIcon('check', size: 14, color: tokens.color('on-green')),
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
              child: _CardPreview(item: item, style: _style),
            ),
          ),
        ),
      ),
    );
  }

  /// 底栏（已选信息 / 已添加态 + 主按钮；原型 `.wbar`）。
  Widget _bottomBar(AppTokenSet tokens, WidgetGalleryItem item) {
    final added = _addedCount > 0 && !_pinInitiated;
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
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextButton(
                          key: const Key('widget-gallery-add-another'),
                          onPressed: _busy ? null : _pinSelected,
                          child: Text('再添加一张 · ${_style.label}'),
                        ),
                        Text(
                          _pinConfirmed
                              ? '已添加到桌面。如果当前页没有，请左右滑动查看。'
                              : '已添加到桌面，可在桌面长按调整大小',
                          style: TextStyle(
                            fontSize: AppFontScale.bodySmall.size,
                            height: AppFontScale.bodySmall.lineHeight,
                            color: tokens.color('sub'),
                            fontFamilyFallback: AppFontScale.sansStack,
                          ),
                        ),
                      ],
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
                onPressed: _pinConfirmed
                    ? _openHome
                    : () => Navigator.of(context).maybePop(),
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
                child: Text(_pinConfirmed ? '查看桌面' : '完成'),
              )
            else
              FilledButton(
                key: const Key('widget-gallery-pin-button'),
                onPressed: _busy || !_countReady || _pinSupported != true
                    ? null
                    : _pinSelected,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.color('green'),
                  foregroundColor: tokens.color('on-green'),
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

/// 画廊只显示示例数据，桌面配置页用本张卡片的实际数据预览。
class _CardPreview extends StatelessWidget {
  const _CardPreview({required this.item, required this.style});

  final WidgetGalleryItem item;
  final WidgetStyle style;

  static const _examples = {
    'todo': [('交水电费', '逾期 1 天'), ('取快递', '今天 15:00'), ('寄出礼物', '今天')],
    'items': [
      ('鲜牛奶', '今天到期'),
      ('鸡蛋', '还剩 3 天'),
      ('生菜', '还剩 5 天'),
      ('冷萃咖啡', '还剩 7 天'),
    ],
    'notes': [
      ('周末去湖边露营', '09:12'),
      ('买猫粮要选无谷的', '昨天'),
      ('给家里添一盏灯', '12/20'),
      ('年末读书清单', '12/18'),
    ],
    'habits': [('阅读 20 分钟', '今天未打卡'), ('喝八杯水', '今天已打卡'), ('饭后散步', '今天未打卡')],
    'schedule': [
      ('项目例会', '09:30 · 日程'),
      ('取快递', '15:00 · 待办'),
      ('牛奶到期', '今天 · 物品'),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final paper = PineTokens.of(Theme.of(context).brightness);
    final dusk = style == WidgetStyle.dusk;
    final mosaic = style == WidgetStyle.mosaic;
    final key = item.key;
    final ink = dusk ? WidgetPreviewColors.duskText : paper.color('text');
    final sub = dusk ? WidgetPreviewColors.duskSub : paper.color('sub');
    final accent = dusk
        ? WidgetPreviewColors.duskAccent
        : mosaic
        ? WidgetPreviewColors.mosaicAccent(dark)
        : paper.color('green');
    final tiles = WidgetPreviewColors.tiles(dark);
    final base = switch (style) {
      WidgetStyle.paper => paper.color('card'),
      WidgetStyle.dusk => WidgetPreviewColors.duskSurface(dark),
      WidgetStyle.mosaic => switch (key) {
        'single_habit' => tiles[1],
        'ledger' || 'spend' => tiles[0],
        'weight' => tiles[3],
        _ => WidgetPreviewColors.mosaicSurface(dark),
      },
    };
    Widget label(
      String text, {
      double size = 14,
      Color? color,
      bool bold = false,
    }) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: size,
        height: 1.25,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        color: color ?? ink,
      ),
    );
    Widget detail(String text) => label(text, size: 11, color: sub);
    Widget tile(Widget child, Color? color) => Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(13),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      alignment: Alignment.centerLeft,
      child: child,
    );
    Widget icon(String name) => LineIcon(name, size: 17, color: accent);
    final children = <Widget>[];
    if (key == 'quick_actions') {
      const entries = [
        ('wallet', '记账'),
        ('todo', '待办'),
        ('note', '笔记'),
        ('widgets', '工具'),
        ('voice', '语音'),
      ];
      children.add(
        Expanded(
          child: Row(
            spacing: 5,
            children: [
              for (final (i, action) in entries.indexed)
                Expanded(
                  child: tile(
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          icon(action.$1),
                          const SizedBox(height: 5),
                          label(action.$2, size: 12),
                        ],
                      ),
                    ),
                    mosaic ? tiles[i % tiles.length] : null,
                  ),
                ),
            ],
          ),
        ),
      );
    } else {
      children.add(
        Row(
          children: [
            icon(item.iconKey),
            const SizedBox(width: 6),
            Expanded(
              child: label(
                key == 'single_habit'
                    ? '阅读'
                    : key == 'spend'
                    ? '今日支出'
                    : item.name,
                bold: true,
              ),
            ),
            icon('more'),
          ],
        ),
      );
      if (key == 'single_habit') {
        children.clear();
        children.add(
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LineIcon(
                    'flame',
                    size: 26,
                    color: AppTokens.of(Theme.of(context).brightness)
                        .color('danger'),
                  ),
                  const SizedBox(height: 4),
                  label('阅读', size: 12, bold: true),
                ],
              ),
            ),
          ),
        );
      } else if (key == 'spend' || key == 'weight' || key == 'ledger') {
        children.addAll([
          const Spacer(),
          label(
            switch (key) {
              'spend' => '¥36.00',
              'ledger' => '1,286.50',
              _ => '68.4 kg',
            },
            size: 26,
            bold: true,
          ),
          const SizedBox(height: 9),
          detail(switch (key) {
            'spend' => '本月 ¥1,286.50',
            'ledger' => '12 月',
            _ => '较上次 −0.2 kg',
          }),
          const Spacer(),
        ]);
      } else {
        final rows = _examples[key == 'overview' ? 'schedule' : key]!;
        final grid = mosaic && (key == 'items' || key == 'notes');
        final colors = switch (key) {
          'items' => [4, 0, 1, 3],
          'notes' => [0, 2, 3, 1],
          'todo' => [4, 3, 2],
          'habits' => [3, 1, 0],
          _ => [2, 3, 4],
        };
        Widget entry(int index) {
          final (title, subtitle) = rows[index];
          final highlighted =
              index == 0 &&
              (key == 'notes' || dusk && (key == 'todo' || key == 'items'));
          return tile(
            Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label(title, bold: true),
                      const SizedBox(height: 3),
                      detail(subtitle),
                    ],
                  ),
                ),
                if (key == 'habits')
                  label(index == 1 ? '撤销' : '打卡', size: 12, color: accent),
                if (key == 'todo') icon(index == 1 ? 'check' : 'todo'),
              ],
            ),
            mosaic
                ? tiles[colors[index]]
                : highlighted
                ? (dusk ? WidgetPreviewColors.duskBlock : paper.color('block'))
                : null,
          );
        }

        for (var i = 0; i < rows.length; i += grid ? 2 : 1) {
          children.add(const SizedBox(height: 5));
          children.add(
            Expanded(
              child: grid
                  ? Row(
                      spacing: 6,
                      children: [
                        Expanded(child: entry(i)),
                        Expanded(child: entry(i + 1)),
                      ],
                    )
                  : entry(i),
            ),
          );
        }
        if (key == 'overview') {
          children.add(const SizedBox(height: 8));
          children.add(
            SizedBox(
              height: 78,
              child: Row(
                spacing: 6,
                children: [
                  Expanded(
                    child: tile(
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label('阅读 · 4 天', bold: true),
                          const SizedBox(height: 8),
                          label('打卡', color: accent),
                        ],
                      ),
                      mosaic ? tiles[1] : null,
                    ),
                  ),
                  Expanded(
                    child: tile(
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          detail('今日支出'),
                          label('¥36.00', size: 20, bold: true),
                          detail('本月 ¥1,286.50'),
                        ],
                      ),
                      mosaic
                          ? tiles[0]
                          : dusk
                          ? WidgetPreviewColors.duskBlock
                          : paper.color('block'),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
      }
    }
    return Container(
      key: Key('preview-${item.key}-${style.name}'),
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(
          style == WidgetStyle.paper ? 15 : 24,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (dusk && item.cellWidth > 2 && item.cellHeight > 1)
            const Positioned(
              right: 0,
              top: 0,
              child: CustomPaint(size: Size(115, 48), painter: _LakePainter()),
            ),
          Padding(
            padding: EdgeInsets.all(key == 'quick_actions' ? 7 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

class _LakePainter extends CustomPainter {
  const _LakePainter();
  @override
  void paint(Canvas canvas, Size size) {
    const sun = Offset(65, 22);
    canvas.drawCircle(
      sun,
      46,
      Paint()
        ..shader = const RadialGradient(colors: WidgetPreviewColors.sunset)
            .createShader(Rect.fromCircle(center: sun, radius: 46)),
    );
    canvas.drawCircle(sun, 7, Paint()..color = WidgetPreviewColors.sun);
    canvas.drawPath(
      Path()
        ..moveTo(0, 32)
        ..lineTo(29, 22)
        ..lineTo(69, 39)
        ..lineTo(115, 18)
        ..lineTo(115, 48)
        ..quadraticBezierTo(49, 48, 0, 32),
      Paint()..color = WidgetPreviewColors.farPeak,
    );
    canvas.drawPath(
      Path()
        ..moveTo(31, 39)
        ..lineTo(73, 41)
        ..lineTo(115, 24)
        ..lineTo(115, 48)
        ..quadraticBezierTo(60, 48, 31, 39),
      Paint()..color = WidgetPreviewColors.nearPeak,
    );
  }

  @override
  bool shouldRepaint(_LakePainter oldDelegate) => false;
}
