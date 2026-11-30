// ============================================================================
// test/core_logic/kinship_aliases_test.dart —— **称呼别名表**（`kinTermAliases`）守卫
// ----------------------------------------------------------------------------
// 依据：cc_helper_app/tool/l1_golden/source/i18n/kinship-data.js 的 `ALIASES`；
//       C04-1（批 10 S10-7）。
//
// 【三条纪律（缺一条就是坏数据）】
//   ① **别名不得与正式词条的中文撞名**：撞了 → 按称呼反查会命中两个 id →
//      结果打架。小程序 r47 的教训：原判据写成「拿别名键去查以**词条 id** 为
//      键的 TERMS」→ 恒真 → 谁也抓不到 → 表里真躺了 4 条重复。Dart 侧按
//      正确口径判（比 `kinTerms.values`）。
//   ② **别名指向的词条 id 必须在 `kinRoleChains` 里**：否则
//      `kinChainOfTerm` 展开不出链 → 死数据（用户说得出称呼却算不出）。
//   ③ **别名条数与小程序表一致（24 条）**：防「移植时漏抄 / 多抄」。
// ============================================================================

import 'package:cc_helper_app/core_logic/kit/kinship.dart';
import 'package:cc_helper_app/core_logic/kit/kinship_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('称呼别名表（kinTermAliases · C04-1）', () {
    test('① 别名不与正式词条中文撞名（比的是 kinTerms 的**值**）', () {
      final termTexts = kinTerms.values.toSet();
      final clashes = kinTermAliases.keys
          .where((String alias) => termTexts.contains(alias))
          .toList();
      expect(clashes, isEmpty, reason: '这些别名与正式词条撞名了（反查会命中两个 id）：$clashes');
    });

    test('② 别名指向的词条 id 都在 kinRoleChains 里（否则展开不出链）', () {
      final missing = <String>[];
      for (final entry in kinTermAliases.entries) {
        if (!kinRoleChains.containsKey(entry.value)) {
          missing.add('${entry.key} → ${entry.value}');
        }
      }
      expect(missing, isEmpty, reason: '别名指向不存在的词条 id：$missing');
    });

    test('②-b 每个别名都能经 kinChainOfTerm 展开出**非空且合法**的原子链', () {
      final bad = <String>[];
      for (final entry in kinTermAliases.entries) {
        final chain = kinChainOfTerm(entry.value);
        if (chain.isEmpty) {
          // 只有 K.SELF 的规范链是空串；别名不该指向自己。
          bad.add('${entry.key} → ${entry.value}（空链）');
          continue;
        }
        for (final atom in chain.split(',')) {
          if (!kinAtoms.containsKey(atom)) {
            bad.add('${entry.key} → ${entry.value}（非法原子 $atom）');
          }
        }
      }
      expect(bad, isEmpty, reason: '别名的展开链有问题：$bad');
    });

    test('③ 条数与小程序 ALIASES 一致（**25 条**）', () {
      // ⚠️ **口径修正**：批 10 发现单（C04-1）与 S10-7 简报都写「24 条」，
      //   但逐条数 `cc_helper_app/tool/l1_golden/source/i18n/kinship-data.js` 的 `ALIASES` 实际是
      //   **25 条键值对**（24 个 vs 25 个的差别来自「姥娘 / 姥姥」两个键同指
      //   `K.ANC_MM`，只数目标 id 或只数「不重复的叫法」都会少 1）。
      //   本条按**键的条数**钉（这才是移植量的真相）。
      expect(
        kinTermAliases.length,
        25,
        reason: '小程序 ALIASES 是 25 个键；移植时漏抄或多抄都要在这里暴露',
      );
    });

    test('③-b **逐条**与小程序表一致（键集 + 目标 id 全等）', () {
      // 源：cc_helper_app/tool/l1_golden/source/i18n/kinship-data.js 的 ALIASES（逐字抄录）。
      const expected = <String, String>{
        '父亲': 'K.FATHER',
        '母亲': 'K.MOTHER',
        '祖父': 'K.ANC_FF',
        '祖母': 'K.ANC_FM',
        '姥爷': 'K.ANC_MF',
        '姥娘': 'K.ANC_MM',
        '姥姥': 'K.ANC_MM',
        '伯伯': 'K.PAT_UNCLE_E',
        '伯': 'K.PAT_UNCLE_E',
        '姑妈': 'K.PAT_AUNT',
        '姑母': 'K.PAT_AUNT',
        '舅父': 'K.JIU_UNCLE',
        '舅': 'K.JIU_UNCLE',
        '姨母': 'K.YI_AUNT',
        '小姨': 'K.YI_AUNT',
        '姑丈': 'K.GU_AUNT_H',
        '姨丈': 'K.YI_AUNT_H',
        '丈夫': 'K.HUSBAND',
        '妻子': 'K.WIFE',
        '侄': 'K.NEPHEW',
        '甥': 'K.MAT_NEPHEW',
        '堂兄弟': 'K.C_PAT_M_E',
        '堂姐妹': 'K.C_PAT_F_E',
        '表兄弟': 'K.C_GU_M_E',
        '表姐妹': 'K.C_GU_F_E',
      };
      expect(kinTermAliases, equals(expected));
    });

    test('常用称呼金样本（姥爷 / 伯伯 / 姥姥）算得回原词条', () {
      // 别名 → 词条 id → 原子链 → kinResolve → 必须回到原词条（小程序 PAIRS
      //   的同款闭环：反查出来的链跑不回原词条 = 反查是坏的）。
      const samples = <String, String>{
        '姥爷': 'K.ANC_MF',
        '姥姥': 'K.ANC_MM',
        '姥娘': 'K.ANC_MM',
        '伯伯': 'K.PAT_UNCLE_E',
        '舅': 'K.JIU_UNCLE',
      };
      for (final entry in samples.entries) {
        final termId = kinTermAliases[entry.key];
        expect(termId, entry.value, reason: '别名的目标词条');
        final chain = kinChainOfTerm(termId!);
        final resolved = kinResolve(chain, mySex: kinSexUnknown);
        expect(
          resolved['ok'],
          isTrue,
          reason: '「${entry.key}」展开成「$chain」后必须算得回来',
        );
        expect(
          (resolved['termIds']! as List<Object?>).cast<String>(),
          contains(entry.value),
          reason: '「${entry.key}」反查闭环必须回到原词条 ${entry.value}',
        );
      }
    });
  });
}
