// ============================================================================
// test/tool/design_tokens_source_test.dart —— Android 令牌真源解析器契约
// ============================================================================

import '../../tool/design_tokens_source.dart';

import 'package:flutter_test/flutter_test.dart';

const String _validDoc = '''
## 2. 颜色令牌 · 基础色（2）

| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- | --- |
| `bg` | `#FBFCFE` | `#12141A` | 页面底 | 页面 | B§3.1 |
| `surface` | `#ECF1FA` | `#1C2029` | 容器面 | 卡片 | B§3.1 |

## 3. 颜色令牌 · 身份色（1）

| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- | --- |
| `accent-1` | `#3F8265` | `#3E9A6A` | 身份色 | 图标 | B§3.1 |

## 4. 非颜色令牌（1）

| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- | --- |
| `r-xs` | `8px` | `8px` | 圆角 | 小件 | B§3.2 |
''';

void main() {
  group('parseDesignTokensDoc', () {
    test('按标题解析三表并派生基础表 / 全量浅深值', () {
      final doc = parseDesignTokensDoc(_validDoc);
      expect(doc.baseColors.keys, <String>['bg', 'surface']);
      expect(doc.identityColors.keys, <String>['accent-1']);
      expect(doc.nonColors.keys, <String>['r-xs']);
      expect(doc.base.keys, <String>['bg', 'surface', 'r-xs']);
      expect(doc.all.length, 4);
      expect(doc.light['bg'], '#FBFCFE');
      expect(doc.dark['surface'], '#1C2029');
      expect(doc.baseColors['bg']!.line, greaterThan(0));
    });

    test('缺少任何契约小节即拒绝', () {
      expect(
        () => parseDesignTokensDoc(
          _validDoc.replaceFirst('## 3. 颜色令牌 · 身份色（1）', '## 3. removed'),
        ),
        throwsFormatException,
      );
    });

    test('重复令牌（同表 / 跨表）均拒绝', () {
      final sameTable = _validDoc.replaceFirst(
        '| `surface` | `#ECF1FA` | `#1C2029` | 容器面 | 卡片 | B§3.1 |',
        '| `bg` | `#ECF1FA` | `#1C2029` | 容器面 | 卡片 | B§3.1 |',
      );
      expect(() => parseDesignTokensDoc(sameTable), throwsFormatException);

      final crossTable = _validDoc.replaceFirst(
        '| `accent-1` | `#3F8265` | `#3E9A6A` | 身份色 | 图标 | B§3.1 |',
        '| `bg` | `#3F8265` | `#3E9A6A` | 身份色 | 图标 | B§3.1 |',
      );
      expect(() => parseDesignTokensDoc(crossTable), throwsFormatException);
    });

    test('表格出现非令牌数据行时拒绝', () {
      final malformed = _validDoc.replaceFirst(
        '| `bg` | `#FBFCFE` | `#12141A` | 页面底 | 页面 | B§3.1 |',
        '| bg | `#FBFCFE` | `#12141A` | 页面底 | 页面 | B§3.1 |',
      );
      expect(() => parseDesignTokensDoc(malformed), throwsFormatException);
    });
  });
}
