// ============================================================================
// test/tool/scan_bare_colors_test.dart —— 裸色值扫描守卫的**正则口径**回归
// （批 10 · S10-6 · C12-2）
// ----------------------------------------------------------------------------
// 缺陷背景：3 位 / 4 位十六进制简写**纯数字**也被当色值 → `workmanager #738`
// （issue 号）在 `todo_alarm_bridge.dart` 注释里把守卫打成红态 → 守卫随后被
// 静默移出批 9 交付门表（守卫失去机器兜底，偏差只能等下次全量梳理发现）。
//
// 【本测试钉住的口径】
//   · 3 位 / 4 位简写**必须含 a–f 字母**才算色值 → `#738` / `#123` / `#0000`
//     不再命中；`#fff` / `#0a0` / `#F0F8` 照扫（真实颜色不漏）；
//   · 6 位 / 8 位**不变**（完整色值纯数字也合法，如 `#FFFFFF`）；
//   · `#FFFFFF`（大小写不敏感）仍走豁免（V22 深底纯白字）。
//
// ⚠️ 本测试直接 import tool 脚本的纯函数，避免复制一份正则导致两侧漂移。
// ============================================================================

import '../../tool/scan_bare_colors.dart';

import 'package:flutter_test/flutter_test.dart';

/// 模拟脚本对单行的一次扫描（白名单不含本行 → 直接判）。
List<String> scanLine(String line) =>
    scanBareColorsInSource('test.dart', line).map((v) => v.value).toList();

void main() {
  group('C12-2 · 3 位 / 4 位简写必须含 a–f 字母', () {
    test('issue 号样式的纯数字 3 位不再命中（#738 误报根因）', () {
      expect(scanLine('workmanager #738 同款教训'), isEmpty);
      expect(
        scanLine('workmanager issue 738 同款教训'),
        isEmpty,
        reason: 'S10-2 改写后的现行注释形态',
      );
      expect(scanLine('#123'), isEmpty);
      expect(scanLine('#000'), isEmpty);
      expect(scanLine('#0000'), isEmpty, reason: '4 位纯数字同理');
      expect(scanLine('见 PR #4567 与 #89'), isEmpty);
    });

    test('真实颜色简写照扫（含 a–f 字母）', () {
      expect(scanLine('#fff'), <String>['#fff']);
      expect(scanLine('#FFF'), <String>['#FFF']);
      expect(scanLine('#0a0'), <String>['#0a0']);
      expect(scanLine('#abc'), <String>['#abc']);
      expect(scanLine('#F0F8'), <String>['#F0F8'], reason: '4 位含字母');
      expect(scanLine('color: "#f0f")'), <String>['#f0f']);
    });

    test('6 位 / 8 位 hex 口径不变（完整色值纯数字也合法）', () {
      expect(scanLine('#123456'), <String>['#123456']);
      expect(scanLine('#12345678'), <String>['#12345678']);
      expect(scanLine('#deadbeef'), <String>['#deadbeef']);
    });

    test('完整色值的 Color 构造命中；纯白豁免；解析表达式不误报', () {
      final hits = scanBareColorsInSource(
        'sample.dart',
        'const Color(0xFF123456); Color(0x80112233); '
            'const Color(0xFFFFFFFF); Color(0xFF000000 | value); '
            'Color.fromRGBO(1, 2, 3, .5);',
      );
      expect(hits.map((v) => v.value), <String>['#123456', '#112233']);
      expect(hits.map((v) => v.kind), <String>['dart-color', 'dart-color']);
    });

    test('hex 与 Color 构造的列号及文件路径保留', () {
      final hits = scanBareColorsInSource(
        'foo.dart',
        '  #123456 Color(0xFFABCDEF)',
      );
      expect(hits.map((v) => v.column), <int>[3, 11]);
      expect(hits.map((v) => v.file), everyElement('foo.dart'));
    });

    test('#FFFFFF 仍豁免（大小写不敏感，V22）', () {
      expect(scanLine('#FFFFFF'), isEmpty);
      expect(scanLine('#ffffff'), isEmpty);
      expect(scanLine('#FfFfFf'), isEmpty);
      // 别把豁免扩到「所有 6 位」——#FFFFFE 不是纯白。
      expect(scanLine('#FFFFFE'), <String>['#FFFFFE']);
    });

    test('位数边界：5 位 / 7 位 / 2 位都不命中', () {
      expect(scanLine('#12345'), isEmpty);
      expect(scanLine('#1234567'), isEmpty);
      expect(scanLine('#12'), isEmpty);
    });

    test('4 位含字母的散文形态仍命中（如实记录，不隐瞒）', () {
      // ⚠️ `#738b` 是**合法 4 位色值**（含 b）→ 守卫照扫；issue 号通常不带
      //   这种后缀字母，真遇到就按 #738 同款处置（改写注释/加反引号）。
      expect(scanLine('a#738b'), <String>['#738b']);
    });
  });
}
