// ============================================================================
// test/widgets/line_icons_test.dart —— 方向 C 共享线性图标表契约
// ----------------------------------------------------------------------------
// 钉住：① 表内 57 个 key（含 PA-0A-gap 自绘星形 star / starOutline，原型
//          ICONS 表无星形）、每表项可解析；
//       ② 未知 key 回退 info（与原型 `ICONS[name] || ICONS.info` 同口径）；
//       ③ 24 栅格等比缩放与 1.8 描边（含实际绘制宽度随 size 线性缩放）；
//       ④ currentColor 语义（IconTheme → text）。
// ============================================================================

import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('路径表', () {
    test('57 个 key，全部非空且可解析成 Path（未知指令会抛）', () {
      expect(lineIconPaths, isNotEmpty);
      // PA-0A-gap D2 预授权新增 star / starOutline 两态星形键（55 → 57），
      // 几何为本批自绘 24 栅格五角星，两键同形（见 line_icons.dart 键表注释）。
      expect(
        lineIconPaths.length,
        57,
        reason: '既有 55 键 + 本批 star / starOutline',
      );
      for (final key in lineIconPaths.keys) {
        final ds = lineIconPaths[key]!;
        expect(ds, isNotEmpty, reason: '$key 至少一笔');
        for (final d in ds) {
          expect(
            () => LineIconPainter.pathsFor(key),
            returnsNormally,
            reason: '$key 的 d 串必须可解析：$d',
          );
        }
      }
    });

    test('已知图标几何：back 落在 24 栅格内且为左向箭头', () {
      final back = LineIconPainter.pathsFor('back').single;
      final bounds = back.getBounds();
      expect(bounds.left, closeTo(8, 0.01));
      expect(bounds.top, closeTo(5, 0.01));
      expect(bounds.right, closeTo(15, 0.01));
      expect(bounds.bottom, closeTo(19, 0.01));
    });

    test('未知 key 回退 info（与原型同口径）', () {
      expect(
        identical(
          LineIconPainter.pathsFor('不存在的图标'),
          LineIconPainter.pathsFor('info'),
        ),
        isTrue,
      );
    });
  });

  group('LineIcon 渲染', () {
    Widget host(Widget child) => MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: Scaffold(body: Center(child: child)),
    );

    testWidgets('渲染为 CustomPaint，painter 记录 key 与 1.8 描边', (tester) async {
      await tester.pumpWidget(host(const LineIcon('back', size: 22)));
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(LineIcon),
          matching: find.byType(CustomPaint),
        ),
      );
      final painter = paint.painter! as LineIconPainter;
      expect(painter.name, 'back');
      expect(painter.strokeWidth, 1.8);
      expect(paint.size, const Size(22, 22), reason: '24 栅格等比缩放到 size');
    });

    test('实际绘制描边随 size 线性缩放（1.8×size/24，不二次平方）', () {
      // 复审阻塞项回归：描边宽曾被先乘 scale、又被 canvas.scale 放大一次
      // （实得 1.8·(size/24)²：22px ≈1.51 而非 1.65，48px 7.2 而非 3.6）。
      // 渲染真值 = drawPath 的 Paint 描边宽 × 当前变换 scale，二者分别断言：
      // Paint 恒为名义 1.8，变换恒为 size/24，乘积即原型 viewBox 口径。
      // （Paint.strokeWidth 内部按 float32 存储，1.8 需带容差比较。）
      for (final size in <double>[22, 48]) {
        expect(
          (Canvas canvas) => const LineIconPainter(
            name: 'back',
            color: Color(0xFF16181C),
          ).paint(canvas, Size.square(size)),
          paints
            ..scale(x: size / 24, y: size / 24)
            ..something((Symbol method, List<dynamic> args) {
              if (method != #drawPath) return false;
              final paint = args[1] as Paint;
              if ((paint.strokeWidth - 1.8).abs() > 1e-3) {
                throw '$size px 图标描边宽应为名义 1.8（由 canvas.scale 线性'
                    '放大，实得 ${1.8 * size / 24}），实为 ${paint.strokeWidth}';
              }
              return true;
            }),
        );
      }
    });

    testWidgets('颜色缺省取 IconTheme（currentColor 语义）；显式色覆盖', (tester) async {
      await tester.pumpWidget(
        host(
          IconTheme.merge(
            data: const IconThemeData(color: Color(0xFF123456)),
            child: const LineIcon('check'),
          ),
        ),
      );
      expect(
        (tester
                    .widget<CustomPaint>(
                      find.descendant(
                        of: find.byType(LineIcon),
                        matching: find.byType(CustomPaint),
                      ),
                    )
                    .painter!
                as LineIconPainter)
            .color,
        const Color(0xFF123456),
        reason: '缺省走 IconTheme（Flutter 的 currentColor 等价物）',
      );

      await tester.pumpWidget(
        host(const LineIcon('check', color: Color(0xFFABCDEF))),
      );
      expect(
        (tester
                    .widget<CustomPaint>(
                      find.descendant(
                        of: find.byType(LineIcon),
                        matching: find.byType(CustomPaint),
                      ),
                    )
                    .painter!
                as LineIconPainter)
            .color,
        const Color(0xFFABCDEF),
      );
    });

    test('换 key 或颜色触发重绘', () {
      const a = LineIconPainter(name: 'back', color: Color(0xFF16181C));
      expect(
        a.shouldRepaint(
          const LineIconPainter(name: 'send', color: Color(0xFF16181C)),
        ),
        isTrue,
      );
      expect(
        a.shouldRepaint(
          const LineIconPainter(name: 'back', color: Color(0xFF2E3138)),
        ),
        isTrue,
      );
      expect(
        a.shouldRepaint(
          const LineIconPainter(name: 'back', color: Color(0xFF16181C)),
        ),
        isFalse,
      );
    });
  });
}
