import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter_test/flutter_test.dart';

void _sameGeometry(ui.Path actual, ui.Path expected) {
  final actualMetrics = actual.computeMetrics().toList();
  final expectedMetrics = expected.computeMetrics().toList();
  expect(actualMetrics, hasLength(expectedMetrics.length));
  for (var i = 0; i < expectedMetrics.length; i++) {
    final a = actualMetrics[i];
    final e = expectedMetrics[i];
    expect(a.isClosed, e.isClosed, reason: 'subpath $i 闭合语义');
    expect(a.length, closeTo(e.length, 0.001));
    for (var step = 0; step < 20; step++) {
      final fraction = step / 20;
      final ap = a.getTangentForOffset(a.length * fraction)!.position;
      final ep = e.getTangentForOffset(e.length * fraction)!.position;
      expect(
        (ap - ep).distance,
        lessThan(0.001),
        reason: 'subpath $i @$fraction',
      );
    }
  }
}

Future<Uint8List> _pixels(ui.Path path) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(4);
  canvas.drawPath(
    path,
    ui.Paint()
      ..color = const ui.Color(0xFFFFFFFF)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(96, 96);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return Uint8List.fromList(data!.buffer.asUint8List());
  } finally {
    image.dispose();
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Z/z 真正闭合轮廓，并把相对坐标起点恢复到当前子路径起点', () {
    final expected = ui.Path()
      ..moveTo(4, 4)
      ..lineTo(20, 4)
      ..lineTo(20, 20)
      ..close()
      ..moveTo(6, 7)
      ..lineTo(8, 9);
    _sameGeometry(parseSvgPathData('M4 4L20 4 20 20z m2 3l2 2'), expected);
    _sameGeometry(parseSvgPathData('M4 4L20 4 20 20Z m2 3l2 2'), expected);
    for (final entry in lineIconPaths.entries) {
      for (final d in entry.value.where((d) => d.endsWith('z'))) {
        expect(
          parseSvgPathData(d).computeMetrics().last.isClosed,
          isTrue,
          reason: '${entry.key} 的闭合轮廓不能只画到倒数第二条边',
        );
      }
    }
  });

  test('绝对 S 与相对 s 正确反射上一三次控制点，隐式重复沿用 S', () {
    final expected = ui.Path()
      ..moveTo(2, 12)
      ..cubicTo(4, 3, 8, 3, 10, 12)
      ..cubicTo(12, 21, 16, 21, 18, 12)
      ..cubicTo(20, 3, 22, 3, 23, 12);
    _sameGeometry(
      parseSvgPathData('M2 12C4 3 8 3 10 12S16 21 18 12 22 3 23 12'),
      expected,
    );
    _sameGeometry(
      parseSvgPathData('M2 12c2-9 6-9 8 0s6 9 8 0 4-9 5 0'),
      expected,
    );
  });

  test('Q/q 与 C/c 切换后 S/s 或 T/t 不复用另一曲线之前的控制点', () {
    final cubicAfterQuad = ui.Path()
      ..moveTo(2, 12)
      ..cubicTo(3, 4, 5, 4, 6, 12)
      ..quadraticBezierTo(8, 20, 10, 12)
      ..cubicTo(10, 12, 15, 4, 18, 12);
    _sameGeometry(
      parseSvgPathData('M2 12C3 4 5 4 6 12Q8 20 10 12S15 4 18 12'),
      cubicAfterQuad,
    );
    _sameGeometry(
      parseSvgPathData('M2 12c1-8 3-8 4 0q2 8 4 0s5-8 8 0'),
      cubicAfterQuad,
    );
    final quadAfterCubic = ui.Path()
      ..moveTo(2, 12)
      ..quadraticBezierTo(4, 2, 6, 12)
      ..cubicTo(8, 20, 10, 20, 12, 12)
      ..quadraticBezierTo(12, 12, 20, 12);
    _sameGeometry(
      parseSvgPathData('M2 12Q4 2 6 12C8 20 10 20 12 12T20 12'),
      quadAfterCubic,
    );
    _sameGeometry(
      parseSvgPathData('M2 12q2-10 4 0c2 8 4 8 6 0t8 0'),
      quadAfterCubic,
    );
  });

  test('直线后反射控制点的 x/y 同时清空，缺参数和 close 后裸数值拒绝', () {
    final expected = ui.Path()
      ..moveTo(2, 12)
      ..cubicTo(3, 4, 5, 4, 6, 12)
      ..lineTo(10, 12)
      ..cubicTo(10, 12, 15, 4, 18, 12);
    _sameGeometry(
      parseSvgPathData('M2 12C3 4 5 4 6 12L10 12S15 4 18 12'),
      expected,
    );
    for (final invalid in ['M0 0L', 'M0 0z1 2', 'M0 0Q2']) {
      expect(() => parseSvgPathData(invalid), throwsFormatException);
    }
  });

  test('相机闭合边与眼睛连续 S 的实际像素等于独立 Canvas 几何', () async {
    final camera = ui.Path()
      ..moveTo(4, 8.5)
      ..lineTo(7, 8.5)
      ..lineTo(8.6, 6.3)
      ..lineTo(15.4, 6.3)
      ..lineTo(17, 8.5)
      ..lineTo(20, 8.5)
      ..lineTo(20, 19)
      ..lineTo(4, 19)
      ..close();
    final eye = ui.Path()
      ..moveTo(3.5, 12)
      ..cubicTo(3.5, 12, 6.5, 6.5, 12, 6.5)
      ..cubicTo(17.5, 6.5, 20.5, 12, 20.5, 12)
      ..cubicTo(20.5, 12, 17.5, 17.5, 12, 17.5)
      ..cubicTo(6.5, 17.5, 3.5, 12, 3.5, 12)
      ..close();
    for (final (name, expected) in [('camera', camera), ('eye', eye)]) {
      final actualPixels = await _pixels(LineIconPainter.pathsFor(name).first);
      final expectedPixels = await _pixels(expected);
      expect(actualPixels, orderedEquals(expectedPixels), reason: '$name 像素真值');
      expect(actualPixels.any((value) => value != 0), isTrue);
    }
  });
}
