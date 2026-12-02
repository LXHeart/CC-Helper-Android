// ============================================================================
// test/tool/check_tokens_test.dart —— 令牌逐名逐值守卫的纯比较契约
// ============================================================================

import '../../tool/check_tokens.dart';
import '../../tool/design_tokens_source.dart';

import 'package:flutter_test/flutter_test.dart';

const String _smallDoc = '''
## 2. 基础色
| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 |
| --- | --- | --- | --- | --- | --- |
| `bg` | `#FBFCFE` | `#12141A` | 背景 | 页面 | B |
| `surface` | `#ECF1FA` | `#1C2029` | 容器 | 卡片 | B |
## 3. 身份色
| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 |
| --- | --- | --- | --- | --- | --- |
| `accent-1` | `#3F8265` | `#3E9A6A` | 身份 | 图标 | B |
## 4. 非颜色
| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 |
| --- | --- | --- | --- | --- | --- |
| `r-xs` | `8px` | `8px` | 圆角 | 小件 | B |
''';

DesignTokenRow _row(String name, String light, String dark) =>
    DesignTokenRow(name: name, light: light, dark: dark, line: 1);

DesignTokensDoc _doc() => DesignTokensDoc(
  baseColors: <String, DesignTokenRow>{
    'bg': _row('bg', '#FBFCFE', '#12141A'),
    'surface': _row('surface', '#ECF1FA', '#1C2029'),
  },
  identityColors: <String, DesignTokenRow>{
    'accent-1': _row('accent-1', '#3F8265', '#3E9A6A'),
  },
  nonColors: <String, DesignTokenRow>{'r-xs': _row('r-xs', '8px', '8px')},
);

DartTokenTables _tables({
  Map<String, String>? baseLight,
  Map<String, String>? baseDark,
  Map<String, String>? identityLight,
  Map<String, String>? identityDark,
}) => DartTokenTables(
  baseLight:
      baseLight ??
      <String, String>{'bg': '#FBFCFE', 'surface': '#ECF1FA', 'r-xs': '8px'},
  baseDark:
      baseDark ??
      <String, String>{'bg': '#12141A', 'surface': '#1C2029', 'r-xs': '8px'},
  identityLight: identityLight ?? <String, String>{'accent-1': '#3F8265'},
  identityDark: identityDark ?? <String, String>{'accent-1': '#3E9A6A'},
);

void main() {
  group('checkTokenDoc', () {
    test('真源与工程完全一致时通过逐名逐值核对', () {
      final result = checkTokenDoc(
        _doc(),
        _tables(),
        expectedBaseColors: 2,
        expectedIdentityColors: 1,
        expectedNonColors: 1,
        expectedTotal: 4,
      );
      expect(result.ok, isTrue);
      expect(result.docCount, 4);
      expect(result.dartCount, 4);
    });

    test('缺名、多名、值不符、基础表数量均产生差异', () {
      final broken = _tables(
        baseLight: <String, String>{
          'bg': '#FBFCFE',
          'surface': '#000000',
          'extra': '1px',
        },
        baseDark: <String, String>{'bg': '#12141A'},
        identityLight: <String, String>{},
      );
      final result = checkTokenDoc(
        _doc(),
        broken,
        expectedBaseColors: 2,
        expectedIdentityColors: 1,
        expectedNonColors: 1,
        expectedTotal: 4,
      );
      expect(result.ok, isFalse);
      expect(
        result.differences.map((d) => d.kind),
        contains('missing-in-tokens'),
      );
      expect(
        result.differences.map((d) => d.kind),
        contains('extra-in-tokens'),
      );
      expect(result.differences.map((d) => d.kind), contains('value-mismatch'));
      expect(result.differences.map((d) => d.kind), contains('count-mismatch'));
    });

    test('真源解析器与 Dart map 解析器拒绝表内重复名 / 重复键', () {
      final duplicateDoc = _smallDoc.replaceFirst(
        '| `surface` | `#ECF1FA` | `#1C2029` | 容器 | 卡片 | B |',
        '| `bg` | `#ECF1FA` | `#1C2029` | 容器 | 卡片 | B |',
      );
      expect(() => parseDesignTokensDoc(duplicateDoc), throwsFormatException);
      expect(
        () => parseMapLiteral(
          "const AppTokenValues appTokenLightValues = {'bg': 'x', 'bg': 'y',};",
          'appTokenLightValues',
        ),
        throwsFormatException,
      );
    });
  });
}
