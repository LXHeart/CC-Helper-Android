// ============================================================================
// test/storage/file_raw_store_tmp_test.dart —— 批 10 S10-3 · C06-3
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-3
//       + INPUT-review-report.md C06-3（密钥与 journal 的 .tmp 不进备份排除、
//         残留不清理）。
//
// 【钉住的行为】（真实文件 IO，手法同 test/core_logic/storage_layer_test.dart）
//   T1 写失败（rename 被目标路径占用挡下）→ **清理本次唯一 .tmp**，保留其他写者文件；
//   T2 单次 / 并发写成功 → 不留 .tmp（既有原子替换行为，回归护栏）；
//   T3 remove → **顺带清掉 legacy 同名 .tmp**（主文件在 / 已不在两形态）；
//   T4 legacy / 唯一 .tmp 不参与键枚举或缺席证明；remove 只清 legacy，
//      不清理归属其他写者的唯一 .tmp。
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
  test('本机线索、通知和恢复快照只在排除备份的目录暂存，完成后不留临时正文', () async {
    final dir = await Directory.systemTemp.createTemp('cc_local_stage');
    try {
      final store = FileRawStore(dir);
      final stage = Directory('${dir.path}/cc_outreach_staging');
      for (final key in [
        'cc.outreach.v1',
        'cc.outreach.clues.v1',
        'cc.proactive.inbox.v1',
        'shelf-life-manager-v1_restore_snapshot',
      ]) {
        expect(await store.write(key, '{}'), isTrue);
        expect((await store.read(key)).value, '{}');
        expect(_names(stage), isEmpty);
      }
      for (final xml in ['backup_rules', 'data_extraction_rules']) {
        final rules = await File('android/app/src/main/res/xml/$xml.xml')
            .readAsString();
        expect(
          'path="app_flutter/cc_outreach_staging"'.allMatches(rules).length,
          xml == 'backup_rules' ? 1 : 2,
        );
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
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

  test('T1 写失败只清自己的唯一 tmp，保留其他写者和 legacy 文件', () async {
    final dir = await Directory.systemTemp.createTemp('cc_helper_tmp_owned');
    try {
      final store = FileRawStore(dir);
      Directory('${dir.path}/k1.json').createSync();
      final otherWriter = File('${dir.path}/k1.json.other-writer.tmp');
      final legacy = File('${dir.path}/k1.json.tmp');
      otherWriter.writeAsStringSync('other-writer-in-progress');
      legacy.writeAsStringSync('legacy-unknown-owner');

      expect(await store.write('k1', '{"a":1}'), isFalse);

      expect(otherWriter.readAsStringSync(), 'other-writer-in-progress');
      expect(legacy.readAsStringSync(), 'legacy-unknown-owner');
      expect(
        _names(dir).where((name) => name.endsWith('.tmp')),
        unorderedEquals(<String>['k1.json.other-writer.tmp', 'k1.json.tmp']),
        reason: '失败写入自己的唯一 tmp 必须消失，不能扫掉未知归属的文件',
      );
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
      expect((await store.read('k1')).value, 'second');
      expect(
        _names(dir).where((n) => n.endsWith('.tmp')),
        isEmpty,
        reason: 'temp 必须已被 rename 消费',
      );
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('T2 同一 isolate 多实例并发写成功后无唯一 tmp 残留', () async {
    final dir = await Directory.systemTemp.createTemp(
      'cc_helper_tmp_concurrent',
    );
    try {
      final values = List<String>.generate(12, (index) => 'value-$index');
      final writes = await Future.wait(
        values.map((value) => FileRawStore(dir).write('k1', value)),
      );

      expect(writes, everyElement(isTrue));
      expect(values, contains((await FileRawStore(dir).read('k1')).value));
      expect(_names(dir).where((name) => name.endsWith('.tmp')), isEmpty);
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
      final otherWriter = File('${dir.path}/aikey.json.other-writer.tmp');
      final otherKey = File('${dir.path}/unrelated.json.tmp');
      otherWriter.writeAsStringSync('other-writer-in-progress');
      otherKey.writeAsStringSync('other-key-residue');
      expect(await store.remove('aikey'), isTrue);
      expect(otherWriter.readAsStringSync(), 'other-writer-in-progress');
      expect(otherKey.readAsStringSync(), 'other-key-residue');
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
      final legacy = File('${dir.path}/k1.json.tmp');
      final otherWriter = File('${dir.path}/k1.json.other-writer.tmp');
      legacy.writeAsStringSync('residue');
      otherWriter.writeAsStringSync('other-writer-in-progress');

      expect(store.listKeys(), isEmpty, reason: '键枚举只认 .json（tmp 不算键）');
      final read = await store.read('k1');
      expect(read.state, RawReadState.absent, reason: '「只有枚举证明缺席」不受 tmp 干扰');
      expect(await store.remove('k1'), isTrue);
      expect(legacy.existsSync(), isFalse, reason: '首次写未完成的 legacy tmp 仍可清理');
      expect(otherWriter.readAsStringSync(), 'other-writer-in-progress');
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
