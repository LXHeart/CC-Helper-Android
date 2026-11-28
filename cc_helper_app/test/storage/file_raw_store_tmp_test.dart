// ============================================================================
// test/storage/file_raw_store_tmp_test.dart —— 批 10 S10-3 · C06-3
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-3
//       + INPUT-review-report.md C06-3（密钥与 journal 的 .tmp 不进备份排除、
//         残留不清理）。
//
// 【钉住的行为】（真实文件 IO，手法同 test/core_logic/storage_layer_test.dart）
//   T1 写失败（rename 被目标路径占用挡下）→ **不留 .tmp 残留**（catch 里清理）；
//   T2 写成功 → 不留 .tmp（既有原子替换行为，回归护栏）；
//   T3 remove → **顺带清掉同名 .tmp 残留**（主文件在 / 已不在两形态）；
//   T4 只有 .tmp 残留（主文件从未写成）→ remove 照常报 absent 且 tmp 消失；
//   T5 .tmp 不参与键枚举 / 缺席证明（listKeys / read 的 absent 判定不受污染）。
//
// 【备份排除】`<key>.json.tmp` 进 `backup_rules.xml` / `data_extraction_rules.xml`
//   的具体改动由主理人协调（android/ 下 xml 本包不改）——见 S10-3 回传清单。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/raw_store.dart' show RawReadState;
import 'package:flutter_test/flutter_test.dart';

/// 目录里现存文件名清单。
List<String> _names(Directory dir) => dir
    .listSync()
    .map((FileSystemEntity e) => e.path.split(Platform.pathSeparator).last)
    .toList();

void main() {
  test('T1 写失败（目标路径被同名目录占用）→ 不留 .tmp 残留', () async {
    final dir = await Directory.systemTemp.createTemp('cc_helper_tmp_fail');
    try {
      final store = FileRawStore(dir);
      // ⚠️ 在目标路径放一个**目录** → temp 写成功、rename 被挡（EISDIR）→ 写失败。
      Directory('${dir.path}/k1.json').createSync();
      final hadTempDuringFailure = File('${dir.path}/k1.json.tmp');

      final ok = await store.write('k1', '{"a":1}');

      expect(ok, isFalse, reason: '前置：写确实失败（rename 被挡）');
      expect(
        hadTempDuringFailure.existsSync(),
        isFalse,
        reason: '**catch 里清理了残留 tmp**（明文写入窗口不留盘）',
      );
      expect(_names(dir).where((n) => n.endsWith('.tmp')), isEmpty);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('T2 写成功 → 不留 .tmp（原子替换回归护栏）', () async {
    final dir = await Directory.systemTemp.createTemp('cc_helper_tmp_ok');
    try {
      final store = FileRawStore(dir);
      expect(await store.write('k1', 'first'), isTrue);
      expect(await store.write('k1', 'second'), isTrue);
      expect(
        _names(dir).where((n) => n.endsWith('.tmp')),
        isEmpty,
        reason: 'temp 必须已被 rename 消费',
      );
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('T3 remove 顺带清同名 .tmp 残留（主文件在 / 已不在两形态）', () async {
    final dir = await Directory.systemTemp.createTemp('cc_helper_tmp_remove');
    try {
      final store = FileRawStore(dir);
      // 形态一：主文件 + 残留 tmp（写中断的经典残留）。
      await store.write('aikey', 'sk-user-key');
      File('${dir.path}/aikey.json.tmp').writeAsStringSync('sk-half-written');
      expect(await store.remove('aikey'), isTrue);
      expect(
        File('${dir.path}/aikey.json.tmp').existsSync(),
        isFalse,
        reason: '**同名 tmp 随键一起消失**（密钥槽清空路径依赖此口）',
      );

      // 形态二：主文件不在、只有残留 tmp（首次写就中断）→ remove 照常 absent。
      File('${dir.path}/clear_undo.json.tmp').writeAsStringSync('snapshot');
      expect(
        await store.remove('clear_undo'),
        isTrue,
        reason: '主文件不在 = absent（键枚举不认 tmp）',
      );
      expect(
        File('${dir.path}/clear_undo.json.tmp').existsSync(),
        isFalse,
        reason: 'journal 的 tmp 残留也被清掉',
      );
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('T4 只有 .tmp 残留 → 键缺席证明不受污染（listKeys / read absent）', () async {
    final dir = await Directory.systemTemp.createTemp('cc_helper_tmp_absent');
    try {
      final store = FileRawStore(dir);
      File('${dir.path}/k1.json.tmp').writeAsStringSync('residue');

      expect(store.listKeys(), isEmpty, reason: '键枚举只认 .json（tmp 不算键）');
      final read = await store.read('k1');
      expect(read.state, RawReadState.absent, reason: '「只有枚举证明缺席」不受 tmp 干扰');
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
