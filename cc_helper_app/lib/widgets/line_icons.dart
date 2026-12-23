// ============================================================================
// widgets/line_icons.dart —— 方向 C 共享线性图标表（24 栅格 / 1.8 描边）
// ----------------------------------------------------------------------------
// 依据：docs/android/design/android-design-tokens.md §1 C2 / §9.3
//       + 提案 preview-c/index.html 的 ICONS 表（key 与原型逐字一致，只读）
//
// 【C2 口径】图标统一 24 栅格、1.8 描边、纯色 `currentColor` 线性；身份色只留
//   48px 入口位与 24px 徽章两处（AD-046）。本表是 lib/ 内**唯一**线性图标
//   定义；页面里的 Material Icons 直接引用属页面波次替换。
//
// 【数据来源与形态】
//   · 表内每个 key = 原型 ICONS 表同名 key；路径数据逐字取自原型的
//     `<path d>`。原型的 `<circle>` / `<rect rx>` / `<ellipse>` 元素在收录时
//     已等价转换为 `d` 串（圆 = 两段 1/2 圆弧；圆角矩形 = 直边 + 四段弧），
//     不引入任何新形状语义、不改数值。
//   · 未知 key 回退 `info`（与原型 `ICONS[name] || ICONS.info` 同口径）。
//
// 【渲染】
//   [LineIcon] 把 24 栅格等比缩放到 [LineIcon.size]，描边宽 1.8（随缩放），
//   圆头圆角；颜色缺省取 `IconTheme`（Flutter 的 currentColor 等价物），
//   再兜底 `text` 令牌——页面传色即得"纯黑线性"或任意令牌色。
//   裸色纪律：本文件不含任何色值字面量（scan_bare_colors 覆盖）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';

/// 线性图标路径表：key（与原型 ICONS 表一致）→ `d` 串列表（一图标可多笔）。
///
/// 路径数据与原型逐字一致（形状元素已等价转为 `d`，见文件头）；**只增不改**，
/// 改动须回原型对齐并在真源 §9.3 登记。
final Map<String, List<String>> lineIconPaths = <String, List<String>>{
  'back': <String>['M15 5l-7 7 7 7'],
  'help': <String>[
    'M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0',
    'M9 9a3 3 0 1 1 4.6 2.5Q12 12.5 12 14M12 17v.1',
  ],
  'chev': <String>['M9 6l6 6-6 6'],
  'chevDown': <String>['M6 9l6 6 6-6'],
  'plus': <String>['M12 5v14M5 12h14'],
  'check': <String>['M5 12.5l4.5 4.5L19 7.5'],
  'close': <String>['M6 6l12 12M18 6L6 18'],
  'search': <String>[
    'M4.5 11a6.5 6.5 0 1 0 13 0a6.5 6.5 0 1 0 -13 0',
    'M20 20l-4.2-4.2',
  ],
  'camera': <String>[
    'M4 8.5h3l1.6-2.2h6.8L17 8.5h3v10.5H4z',
    'M8.8 13.5a3.2 3.2 0 1 0 6.4 0a3.2 3.2 0 1 0 -6.4 0',
  ],
  'mic': <String>[
    'M12 3.5a3 3 0 0 1 3 3v4a3 3 0 0 1 -6 0v-4a3 3 0 0 1 3 -3z',
    'M6 11.5a6 6 0 0 0 12 0M12 17.5V21',
  ],
  'voice': <String>[
    'M3.5 12a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0 -17 0',
    'M9 10v4M12 8v8M15 10v4',
  ],
  'file': <String>['M7 3.5h7l4 4V20.5H7z', 'M14 3.5v4h4'],
  'image': <String>[
    'M7 5h10a3 3 0 0 1 3 3v8a3 3 0 0 1 -3 3H7a3 3 0 0 1 -3 -3V8a3 3 0 0 1 3 -3z',
    'M7.4 10a1.6 1.6 0 1 0 3.2 0a1.6 1.6 0 1 0 -3.2 0',
    'M5 17l4.5-4 3 2.5 2.5-2 4 3.5',
  ],
  'spark': <String>[
    'M12 3.5l1.8 4.7 4.7 1.8-4.7 1.8L12 16.5l-1.8-4.7-4.7-1.8 4.7-1.8z',
    'M18.5 15.5l.7 1.8 1.8.7-1.8.7-.7 1.8-.7-1.8-1.8-.7 1.8-.7z',
  ],
  'refresh': <String>['M20 12a8 8 0 1 1 -2.6 -5.9', 'M20 5v4.5h-4.5'],
  'arrowDown': <String>['M12 5v14M6 13l6 6 6-6'],
  'box': <String>['M4 8.5l8-4 8 4v7l-8 4-8-4z', 'M4 8.5l8 4 8-4M12 12.5v7'],
  'yen': <String>[
    'M3.5 12a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0 -17 0',
    'M9 8l3 3.5L15 8M9.5 12.5h5M9.5 15h5M12 11.5V17',
  ],
  'todo': <String>[
    'M8.5 4.5h7a4 4 0 0 1 4 4v7a4 4 0 0 1 -4 4h-7a4 4 0 0 1 -4 -4v-7a4 4 0 0 1 4 -4z',
    'M8.5 12.2l2.6 2.6 4.6-5.4',
  ],
  'scale': <String>[
    'M8 4.5h8a4 4 0 0 1 4 4v7a4 4 0 0 1 -4 4H8a4 4 0 0 1 -4 -4v-7a4 4 0 0 1 4 -4z',
    'M8 9.5a4.5 4.5 0 0 1 8 0M12 9.5l1.5-2.5',
  ],
  'note': <String>['M6 3.5h9l4 4V20.5H6z', 'M9 11h7M9 14.5h7M9 18h4'],
  'flame': <String>[
    'M12 3.5c3 3.2 5 5.8 5 9a5 5 0 0 1 -10 0c0-1.6.6-2.9 1.5-4 .4 1.4 1 2.2 1.9 2.6C10 8.5 10.6 5.6 12 3.5z',
  ],
  'calendar': <String>[
    'M8 5.5h8a3.5 3.5 0 0 1 3.5 3.5v7a3.5 3.5 0 0 1 -3.5 3.5H8a3.5 3.5 0 0 1 -3.5 -3.5V9A3.5 3.5 0 0 1 8 5.5z',
    'M4.5 10h15M9 3.5v4M15 3.5v4',
  ],
  'clock': <String>[
    'M3.5 12a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0 -17 0',
    'M12 7.5V12l3 2',
  ],
  'bell': <String>[
    'M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 2h-14z',
    'M10 20.5a2.2 2.2 0 0 0 4 0',
  ],
  'moon': <String>['M19 14.5A7.5 7.5 0 1 1 9.5 5a6 6 0 0 0 9.5 9.5z'],
  'globe': <String>[
    'M3.5 12a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0 -17 0',
    'M3.5 12h17',
    'M12 3.5c2.4 2.4 3.6 5.2 3.6 8.5s-1.2 6.1-3.6 8.5c-2.4-2.4-3.6-5.2-3.6-8.5s1.2-6.1 3.6-8.5z',
  ],
  'db': <String>[
    'M5 6.5a7 3 0 1 0 14 0a7 3 0 1 0 -14 0',
    'M5 6.5v11c0 1.7 3.1 3 7 3s7-1.3 7-3v-11',
    'M5 12c0 1.7 3.1 3 7 3s7-1.3 7-3',
  ],
  'shield': <String>[
    'M12 3.5l7 2.5v6c0 4-2.9 7-7 8.5-4.1-1.5-7-4.5-7-8.5V6z',
    'M9 12l2 2 4-4',
  ],
  'info': <String>[
    'M3.5 12a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0 -17 0',
    'M12 11v5.5M12 7.8v.4',
  ],
  'edit': <String>[
    'M5 19l1-4.5L16.5 4a2 2 0 0 1 2.8 2.8L8.8 17.3z',
    'M14.5 6l3.5 3.5',
  ],
  'trash': <String>['M5.5 7h13M9.5 7V4.5h5V7M7 7l.8 12.5h8.4L17 7'],
  'chart': <String>['M5 19.5V11M12 19.5V5.5M19 19.5v-6'],
  'user': <String>[
    'M8.2 8.5a3.8 3.8 0 1 0 7.6 0a3.8 3.8 0 1 0 -7.6 0',
    'M5 20c.8-3.4 3.4-5.2 7-5.2s6.2 1.8 7 5.2',
  ],
  'wallet': <String>[
    'M7.5 6.5h9a3.5 3.5 0 0 1 3.5 3.5v5a3.5 3.5 0 0 1 -3.5 3.5h-9A3.5 3.5 0 0 1 4 15v-5a3.5 3.5 0 0 1 3.5 -3.5z',
    'M4 10.5h16M15.5 14.5h2',
  ],
  'cart': <String>[
    'M4 5h2.2l2.3 9.5h8.6l1.9-7H7',
    'M8.2 18.5a1.3 1.3 0 1 0 2.6 0a1.3 1.3 0 1 0 -2.6 0',
    'M14.7 18.5a1.3 1.3 0 1 0 2.6 0a1.3 1.3 0 1 0 -2.6 0',
  ],
  'laptop': <String>[
    'M7 5.5h10a2 2 0 0 1 2 2v5.5a2 2 0 0 1 -2 2H7a2 2 0 0 1 -2 -2v-5.5a2 2 0 0 1 2 -2z',
    'M3 18.5h18',
  ],
  'speaker': <String>[
    'M5 10v4h3l4 3.5v-11L8 10z',
    'M15.5 9.5a3.5 3.5 0 0 1 0 5M18 7a7 7 0 0 1 0 10',
  ],
  'lock': <String>[
    'M8.5 10.5h7a3 3 0 0 1 3 3v3a3 3 0 0 1 -3 3h-7a3 3 0 0 1 -3 -3v-3a3 3 0 0 1 3 -3z',
    'M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5',
  ],
  'flag': <String>['M6 20.5V4.5M6 5.5h11l-2 3.5 2 3.5H6'],
  'eye': <String>[
    'M3.5 12S6.5 6.5 12 6.5 20.5 12 20.5 12 17.5 17.5 12 17.5 3.5 12 3.5 12z',
    'M9.2 12a2.8 2.8 0 1 0 5.6 0a2.8 2.8 0 1 0 -5.6 0',
  ],
  'down': <String>['M12 4.5v10M7.5 10.5L12 15l4.5-4.5M5 19.5h14'],
  'share': <String>['M12 15V5M8 8.5L12 5l4 3.5M5 13v5.5h14V13'],
  'filter': <String>['M4 6.5h16M7 12h10M10 17.5h4'],
  'reorder': <String>['M5 7h14M5 12h14M5 17h14'],
  'more': <String>[
    'M4.6 12a1.4 1.4 0 1 0 2.8 0a1.4 1.4 0 1 0 -2.8 0',
    'M10.6 12a1.4 1.4 0 1 0 2.8 0a1.4 1.4 0 1 0 -2.8 0',
    'M16.6 12a1.4 1.4 0 1 0 2.8 0a1.4 1.4 0 1 0 -2.8 0',
  ],
  'sun': <String>[
    'M8 12a4 4 0 1 0 8 0a4 4 0 1 0 -8 0',
    'M12 3v2.5M12 18.5V21M3 12h2.5M18.5 12H21M5.6 5.6l1.8 1.8M16.6 16.6l1.8 1.8M5.6 18.4l1.8-1.8M16.6 7.4l1.8-1.8',
  ],
  'home': <String>['M4.5 11L12 4.5l7.5 6.5V20h-5v-5.5h-5V20h-5z'],
  'widgets': <String>[
    'M6 4h3a2 2 0 0 1 2 2v3a2 2 0 0 1 -2 2H6a2 2 0 0 1 -2 -2V6a2 2 0 0 1 2 -2z',
    'M15 4h3a2 2 0 0 1 2 2v3a2 2 0 0 1 -2 2h-3a2 2 0 0 1 -2 -2V6a2 2 0 0 1 2 -2z',
    'M6 13h3a2 2 0 0 1 2 2v3a2 2 0 0 1 -2 2H6a2 2 0 0 1 -2 -2v-3a2 2 0 0 1 2 -2z',
    'M15 13h3a2 2 0 0 1 2 2v3a2 2 0 0 1 -2 2h-3a2 2 0 0 1 -2 -2v-3a2 2 0 0 1 2 -2z',
  ],
  'chat': <String>['M5 6.5h14v9.5h-7l-4.5 3.5V16H5z'],
  'alert': <String>['M12 4.5l8.5 15h-17z', 'M12 10v4M12 16.6v.4'],
  'send': <String>['M12 19V6M6.5 11.5L12 6l5.5 5.5'],
  'tag': <String>[
    'M4.5 12.5V5h7.5l8 8-7.5 7.5z',
    'M7.2 8.5a1.3 1.3 0 1 0 2.6 0a1.3 1.3 0 1 0 -2.6 0',
  ],
  'history': <String>[
    'M4.5 12a7.5 7.5 0 1 0 2.4 -5.5',
    'M4.5 5.5v4h4M12 8v4.5l3 1.8',
  ],
  'brain': <String>[
    'M9.5 4.5a3 3 0 0 0 -3 3 3 3 0 0 0 -1.5 5.5A3 3 0 0 0 9.5 19.5V4.5z',
    'M14.5 4.5a3 3 0 0 1 3 3 3 3 0 0 1 1.5 5.5 3 3 0 0 1 -4.5 6.5V4.5z',
  ],
  'gear': <String>[
    'M15.2 12a3.2 3.2 0 1 0 -6.4 0a3.2 3.2 0 1 0 6.4 0',
    'M12 2.8v2.6M12 18.6v2.6M21.2 12h-2.6M5.4 12H2.8M18.5 5.5l-1.8 1.8M7.3 16.7l-1.8 1.8M18.5 18.5l-1.8-1.8M7.3 7.3L5.5 5.5',
  ],
  // 收藏星标两态（PA-0A-gap D2 预授权新增；原型 ICONS 表无星形，几何为本批
  // 自绘 24 栅格五角星：中心 (12,12)，外接 r9 / 内接 r3.4，十点闭合）。
  // 两键同形：「点亮 / 空心」由页面色差承担（C3：blue 只给已选中态）；
  // 键分立供页面与测试按两态逐字引用，防 pathsFor 未知名静默回退 info。
  // 真源 §9.3 登记由批次流程补记（本文件只加键，55 → 57）。
  'star': <String>[
    'M12 3L14 9.2 20.6 9.2 15.2 13.1 17.3 19.3 12 15.4 6.7 19.3 8.8 13.1 3.4 9.2 10 9.2z',
  ],
  'starOutline': <String>[
    'M12 3L14 9.2 20.6 9.2 15.2 13.1 17.3 19.3 12 15.4 6.7 19.3 8.8 13.1 3.4 9.2 10 9.2z',
  ],
};

/// 方向 C 线性图标（C2：24 栅格、1.8 描边、currentColor 语义）。
///
/// [name] 取 [lineIconPaths] 的 key（与原型逐字一致）；未知名回退 `info`。
/// [color] 缺省走 `IconTheme`（Flutter 的 currentColor 等价物），再兜底
/// `text` 令牌；页面要"纯黑线性"就传 `text` 令牌色。
class LineIcon extends StatelessWidget {
  /// 构造线性图标。
  const LineIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color,
    this.strokeWidth = 1.8,
  });

  /// 图标 key（原型 ICONS 表同名；未知名回退 `info`）。
  final String name;

  /// 边长（24 栅格等比缩放；描边宽随缩放）。
  final double size;

  /// 覆盖色（缺省 = IconTheme → `text` 令牌）。
  final Color? color;

  /// 描边宽（24 栅格单位；原型 1.8）。
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final effective =
        color ?? IconTheme.of(context).color ?? tokens.color('text');
    return CustomPaint(
      size: Size.square(size),
      painter: LineIconPainter(
        name: name,
        color: effective,
        strokeWidth: strokeWidth,
      ),
    );
  }
}

/// [LineIcon] 的画笔：解析一次、按画布缩放描线。
class LineIconPainter extends CustomPainter {
  /// 构画笔。
  const LineIconPainter({
    required this.name,
    required this.color,
    this.strokeWidth = 1.8,
  });

  /// 图标 key。
  final String name;

  /// 线色。
  final Color color;

  /// 描边宽（24 栅格单位）。
  final double strokeWidth;

  static final Map<String, List<Path>> _cache = <String, List<Path>>{};

  /// 解析并缓存某图标的 [Path] 列表；未知 key 回退 `info`。
  static List<Path> pathsFor(String key) {
    // 与原型 `ICONS[name] || ICONS.info` 同口径：回退共享 info 的同一缓存
    // （同一 Path 列表对象），不再按未知名各自建一份。
    final resolved = lineIconPaths.containsKey(key) ? key : 'info';
    return _cache.putIfAbsent(resolved, () {
      final ds = lineIconPaths[resolved] ?? lineIconPaths['info']!;
      return <Path>[for (final d in ds) parseSvgPathData(d)];
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      // 保持 24 栅格名义值，宽度交给下方 canvas.scale 随变换线性放大：
      // 原型 viewBox 缩放即等效 1.8·(size/24)；若在此再乘 scale，会二次平方
      // 成 1.8·(size/24)²（22px 实得 ≈1.51 而非 1.65）。
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    canvas.save();
    canvas.scale(scale, scale);
    for (final path in pathsFor(name)) {
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LineIconPainter oldDelegate) =>
      oldDelegate.name != name ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// 解析 SVG path `d` 串 → [Path]。
///
/// 支持原型用到的完整指令集：`M m L l H h V v C c S s Q q T t A a Z z`，
/// 含同指令隐式重复（`M9 8l3 3.5L15 8M…`、`a3 3 0 0 0 -3 3 3 3 0 0 0 …`）、
/// 省略分隔符的数值（`2.6-5.9`）。弧线 `A/a` 走 [Path.arcToPoint]
/// （与 SVG 端点参数化同口径；本表数据 rotation 恒为 0）。
Path parseSvgPathData(String d) {
  final path = Path();
  final cursor = _PathCursor(d);
  double x = 0, y = 0; // 当前点
  double sx = 0, sy = 0; // 当前子路径起点（z 回落点）
  double? lastCubicX, lastCubicY; // 上一三次控制点 2（S 反射用）
  double? lastQuadX, lastQuadY; // 上一二次控制点（T 反射用）
  String? cmd;

  void resetControls() {
    lastCubicX = null;
    lastCubicY = null;
    lastQuadX = null;
    lastQuadY = null;
  }

  void consume() {
    while (cursor.hasMoreNumbers()) {
      switch (cmd) {
        case 'M':
          x = cursor.next();
          y = cursor.next();
          path.moveTo(x, y);
          sx = x;
          sy = y;
          resetControls();
          cmd = 'L'; // SVG：M 后隐式重复按 L 处理
          break;
        case 'm':
          x += cursor.next();
          y += cursor.next();
          path.moveTo(x, y);
          sx = x;
          sy = y;
          resetControls();
          cmd = 'l';
          break;
        case 'L':
          x = cursor.next();
          y = cursor.next();
          path.lineTo(x, y);
          resetControls();
          break;
        case 'l':
          x += cursor.next();
          y += cursor.next();
          path.lineTo(x, y);
          resetControls();
          break;
        case 'H':
          x = cursor.next();
          path.lineTo(x, y);
          resetControls();
          break;
        case 'h':
          x += cursor.next();
          path.lineTo(x, y);
          resetControls();
          break;
        case 'V':
          y = cursor.next();
          path.lineTo(x, y);
          resetControls();
          break;
        case 'v':
          y += cursor.next();
          path.lineTo(x, y);
          resetControls();
          break;
        case 'C':
          lastQuadX = null;
          lastQuadY = null;
          final c1x = cursor.next();
          final c1y = cursor.next();
          lastCubicX = cursor.next();
          lastCubicY = cursor.next();
          x = cursor.next();
          y = cursor.next();
          path.cubicTo(c1x, c1y, lastCubicX!, lastCubicY!, x, y);
          break;
        case 'c':
          lastQuadX = null;
          lastQuadY = null;
          final c1x = x + cursor.next();
          final c1y = y + cursor.next();
          lastCubicX = x + cursor.next();
          lastCubicY = y + cursor.next();
          x += cursor.next();
          y += cursor.next();
          path.cubicTo(c1x, c1y, lastCubicX!, lastCubicY!, x, y);
          break;
        case 'S':
          {
            // S 的反射控制点：上一指令不是 C/c/S/s 时（控制点已清空）＝ 当前点。
            lastQuadX = null;
            lastQuadY = null;
            final rx = 2 * x - (lastCubicX ?? x);
            final ry = 2 * y - (lastCubicY ?? y);
            lastCubicX = cursor.next();
            lastCubicY = cursor.next();
            x = cursor.next();
            y = cursor.next();
            path.cubicTo(rx, ry, lastCubicX!, lastCubicY!, x, y);
            break;
          }
        case 's':
          {
            lastQuadX = null;
            lastQuadY = null;
            final rx = 2 * x - (lastCubicX ?? x);
            final ry = 2 * y - (lastCubicY ?? y);
            lastCubicX = x + cursor.next();
            lastCubicY = y + cursor.next();
            x += cursor.next();
            y += cursor.next();
            path.cubicTo(rx, ry, lastCubicX!, lastCubicY!, x, y);
            break;
          }
        case 'Q':
          lastCubicX = null;
          lastCubicY = null;
          lastQuadX = cursor.next();
          lastQuadY = cursor.next();
          x = cursor.next();
          y = cursor.next();
          path.quadraticBezierTo(lastQuadX!, lastQuadY!, x, y);
          break;
        case 'q':
          lastCubicX = null;
          lastCubicY = null;
          lastQuadX = x + cursor.next();
          lastQuadY = y + cursor.next();
          x += cursor.next();
          y += cursor.next();
          path.quadraticBezierTo(lastQuadX!, lastQuadY!, x, y);
          break;
        case 'T':
          {
            lastCubicX = null;
            lastCubicY = null;
            final qx = 2 * x - (lastQuadX ?? x);
            final qy = 2 * y - (lastQuadY ?? y);
            lastQuadX = qx;
            lastQuadY = qy;
            x = cursor.next();
            y = cursor.next();
            path.quadraticBezierTo(qx, qy, x, y);
            break;
          }
        case 't':
          {
            lastCubicX = null;
            lastCubicY = null;
            final qx = 2 * x - (lastQuadX ?? x);
            final qy = 2 * y - (lastQuadY ?? y);
            lastQuadX = qx;
            lastQuadY = qy;
            x += cursor.next();
            y += cursor.next();
            path.quadraticBezierTo(qx, qy, x, y);
            break;
          }
        case 'A':
        case 'a':
          {
            final rx = cursor.next();
            final ry = cursor.next();
            final rotation = cursor.next();
            final largeArc = cursor.next();
            final sweep = cursor.next();
            final ex = cmd == 'a' ? x + cursor.next() : cursor.next();
            final ey = cmd == 'a' ? y + cursor.next() : cursor.next();
            if (rx == 0 || ry == 0) {
              path.lineTo(ex, ey);
            } else {
              path.arcToPoint(
                Offset(ex, ey),
                radius: Radius.elliptical(rx, ry),
                rotation: rotation,
                largeArc: largeArc != 0,
                clockwise: sweep != 0,
              );
            }
            x = ex;
            y = ey;
            resetControls();
            break;
          }
        default:
          throw FormatException('不支持的 SVG path 指令：$cmd（源串：$d）');
      }
    }
  }

  while (!cursor.atEnd()) {
    final next = cursor.peekCommand();
    if (cursor.atEnd()) break; // peekCommand 已消费尾部空白。
    if (next != null) {
      cursor.advance();
      cmd = next;
    }
    // Z/z 无参数，必须在数值循环之外处理；同时重置相对坐标和反射控制点。
    if (cmd == 'Z' || cmd == 'z') {
      path.close();
      x = sx;
      y = sy;
      resetControls();
      cmd = null; // close 后不能隐式重复，下一段必须给显式指令。
      continue;
    }
    // 没有显式指令时沿用上一指令（隐式重复）；首个 token 必须是指令。
    if (cmd == null) {
      throw FormatException('SVG path 必须以指令开头（源串：$d）');
    }
    if (!cursor.hasMoreNumbers()) {
      throw FormatException('SVG path 指令 $cmd 缺少参数（源串：$d）');
    }
    consume();
  }
  return path;
}

/// `d` 串扫描器：指令字符与数值分词。
class _PathCursor {
  /// 构造扫描器。
  _PathCursor(this._source) : _pos = 0;

  static final RegExp _number = RegExp(
    r'[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?',
  );
  static final RegExp _commandChar = RegExp(r'^[MmLlHhVvCcSsQqTtAaZz]$');

  final String _source;
  int _pos;

  /// 是否已到串尾。
  bool atEnd() => _pos >= _source.length;

  /// 跳过空白与逗号。
  void _skipSeparators() {
    while (_pos < _source.length) {
      final ch = _source[_pos];
      if (ch == ' ' || ch == ',' || ch == '\n' || ch == '\t' || ch == '\r') {
        _pos += 1;
      } else {
        break;
      }
    }
  }

  /// 读取下一个指令字符（不消费）；下一个 token 不是指令时返回 null。
  String? peekCommand() {
    _skipSeparators();
    if (_pos >= _source.length) return null;
    final ch = _source[_pos];
    return _commandChar.hasMatch(ch) ? ch : null;
  }

  /// 消费一个指令字符。
  void advance() => _pos += 1;

  /// 后方是否还有数值（不含指令字符）。
  bool hasMoreNumbers() {
    _skipSeparators();
    if (_pos >= _source.length) return false;
    return !_commandChar.hasMatch(_source[_pos]);
  }

  /// 读一个数值并消费。
  double next() {
    _skipSeparators();
    final match = _number.firstMatch(_source.substring(_pos));
    if (match == null || match.start != 0) {
      throw FormatException('SVG path 期望数值，实际：${_source.substring(_pos)}');
    }
    _pos += match.end;
    return double.parse(match.group(0)!);
  }
}
