// ============================================================================
// test/core_logic/kinship_data_test.dart —— 亲戚关系族的**词表一致性**守卫
// ----------------------------------------------------------------------------
// 依据：cc_helper_app/tool/l1_golden/source/i18n/kinship-data.js 的词表纪律（照搬）
//   · 词条 id 与 L1 的 `KIN_ROLE_CHAINS` **一一对应** —— 少一条 → 那一项
//     渲染成空白；多一条 → L1 根本不会返回它（死数据）；
//   · 原子 → 中文 的键必须与 L1 的 `KIN_ATOMS` 一致；
//   · 别名表的值必须是合法原子；
//   · **L1 层零中文**：中文只在 data 文件。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/core_logic/kit/kinship.dart';
import 'package:cc_helper_app/core_logic/kit/kinship_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// 定位包根（向上找含 `lib/core_logic/kit/kinship.dart` 的目录）。
Directory _findPackageRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    if (File('${dir.path}/lib/core_logic/kit/kinship.dart').existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('未能定位包根（找不到 lib/core_logic/kit/kinship.dart）');
}

void main() {
  group('亲戚关系词表一致性', () {
    test('词条 id 与 L1 的 kinRoleChains **一一对应**（不多不少）', () {
      expect(
        kinTerms.keys.toSet().difference(kinRoleChains.keys.toSet()),
        isEmpty,
        reason: '中文词表多出 L1 不会返回的 id（死数据）',
      );
      expect(
        kinRoleChains.keys.toSet().difference(kinTerms.keys.toSet()),
        isEmpty,
        reason: 'L1 会返回但中文词表没有 → 渲染成空白',
      );
    });

    test('每条词条都有非空中文称谓', () {
      for (final entry in kinTerms.entries) {
        expect(entry.value.trim(), isNotEmpty, reason: '${entry.key} 没有中文称谓');
      }
    });

    test('原子中文名的键与 L1 的 kinAtoms 一致', () {
      expect(
        kinAtomNames.keys.toSet().difference(kinAtoms.keys.toSet()),
        isEmpty,
        reason: '原子中文名多出 L1 没有的原子',
      );
      expect(
        kinAtoms.keys.toSet().difference(kinAtomNames.keys.toSet()),
        isEmpty,
        reason: 'L1 有原子但没有中文名 → 关系链渲染成空白',
      );
    });

    test('中文步进词别名表：值都是合法原子，且覆盖全部 12 个原子', () {
      final targets = kinChainAliases.values.toSet();
      expect(
        targets.difference(kinAtoms.keys.toSet()),
        isEmpty,
        reason: '别名指向了不存在的原子',
      );
      expect(targets.length, kinAtoms.length, reason: '别名表应覆盖全部 12 个原子');
      // ⚠️ **一个词只对应一个原子**（Map 天然保证）；**同一个原子可以有多个词**
      //   （「丈夫」/「老公」都指 `h`）→ 别名条数可以多于原子数。
      expect(
        kinChainAliases.keys.map((String w) => w.trim()).toSet().length,
        kinChainAliases.length,
        reason: '别名表不该有重复词（trim 后冲突）',
      );
    });

    test('错误码中文覆盖 L1 的四个错误码', () {
      expect(kinErrText.keys.toSet(), <String>{
        kinErrChain,
        kinErrAtom,
        kinErrDepth,
        kinErrUnsupported,
      });
    });

    test('**L1 层零中文字面量**：中文只在 kinship_data.dart', () {
      final source = File(
        '${_findPackageRoot().path}/lib/core_logic/kit/kinship.dart',
      ).readAsStringSync();
      // ⚠️ 纪律针对的是**中文字面量**（字符串里的中文），**不是注释**
      //   （注释可以写中文说明口径）→ 先剥掉注释再扫。
      final withoutComments = source
          .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
          .replaceAll(RegExp(r'//.*$', multiLine: true), '');
      final chinese = RegExp(r'[一-鿿]');
      final hits = chinese.allMatches(withoutComments).toList();
      expect(
        hits.length,
        0,
        reason: 'kinship.dart 里出现了 ${hits.length} 处中文字面量 → 词表只放 data 文件',
      );
    });
  });
}
