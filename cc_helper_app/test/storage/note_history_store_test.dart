// ============================================================================
// test/storage/note_history_store_test.dart —— F2 笔记修改历史（存储层与命令层）
// ----------------------------------------------------------------------------
// 依据：开发手册 §10（F2 · 笔记、标签和修改记录）+ 验收表 F2 行。
//
// 【覆盖】
//   · 连续写 A→B→C：现值 C，历史 B、A（新到旧）；新建不产生快照；
//   · 上限 10 → 1：只留 B；再改 D：只留 C；两篇互不影响（不按全库合计裁）；
//   · 同毫秒多条保持「后改在前」（固定时钟）；
//   · 内容相同 / 校验失败 / 重复重试 / 取消 都不产生多余快照；
//   · 追加正文、批量改标签、删标签、附件摘要 都记历史；
//   · 删除笔记连带清历史；清理笔记模块后旧快照已清；
//   · 旧信封缺 history 读为空；坏条目逐条丢弃、孤儿快照丢弃，不判整库损坏；
//   · 导出带 history（体积随长历史增长）、恢复往返、恢复失败回滚。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

StorageService _service(FakeRawStore store) {
  final queue = SerialWriteQueue();
  return StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
}

NoteHistoryEntry _entry(
  String noteId,
  String body, {
  int savedAt = 100,
  String? title,
  List<String> tags = const <String>[],
}) => NoteHistoryEntry(
  noteId: noteId,
  savedAt: savedAt,
  body: body,
  title: title,
  tags: tags,
);

String _idOf(CommandOutcome outcome) =>
    ((outcome.data! as Map<String, dynamic>)['note']
            as Map<String, dynamic>)['id']
        as String;

void main() {
  setUp(() {
    setDB(null);
  });
  tearDown(() {
    coreNow = DateTime.now;
  });

  group('F2 · 写侧记历史（A / B / C）', () {
    test('CC-0290 撤销遵循新上限，重复撤销不会覆盖已改正文', () async {
      final store = _service(FakeRawStore()).notesStore;
      final commands = NotesCommands(store);
      final id = _idOf(await commands.add(body: 'A'));
      await commands.update(id, body: 'B');
      await commands.update(id, body: 'C');
      final undo = NoteDeletionUndo(store, id);
      await undo.capture(() => commands.delete(id));
      expect((await store.loadState()).notes, isEmpty);
      Future<bool> restore() =>
          undo.restore(stillCurrent: () => true, historyLimit: 1);
      expect(await restore(), isTrue);
      final restored = await store.loadState();
      expect(restored.notes.single.body, 'C');
      expect(restored.history.single.body, 'B');
      await commands.update(id, body: 'D');
      expect(await restore(), isFalse);
      expect((await store.loadState()).notes.single.body, 'D');
    });

    test('连续写 A→B→C：现值 C，历史 B、A；新建不记历史', () async {
      var clock = DateTime(2026, 12, 21, 10);
      coreNow = () => clock = clock.add(const Duration(seconds: 1));
      final service = _service(FakeRawStore());
      final commands = NotesCommands(service.notesStore);

      final added = await commands.add(body: 'A');
      final id = _idOf(added);
      expect((await service.notesStore.loadState()).history, isEmpty);

      await commands.update(id, body: 'B');
      await commands.update(id, body: 'C');

      final state = await service.notesStore.loadState();
      expect(state.notes.single.body, 'C');
      expect(state.history.map((NoteHistoryEntry e) => e.body), <String>[
        'B',
        'A',
      ]);
      expect(state.history.every((NoteHistoryEntry e) => e.noteId == id), isTrue);
      // 新到旧：后改的那条在前。
      expect(
        state.history.first.savedAt > state.history.last.savedAt,
        isTrue,
      );
    });

    test('同毫秒连续改（固定时钟）：头插的新记录排在前面', () async {
      coreNow = () => DateTime(2026, 12, 21, 10);
      final service = _service(FakeRawStore());
      final commands = NotesCommands(service.notesStore);
      final added = await commands.add(body: 'A');
      final id = _idOf(added);
      await commands.update(id, body: 'B');
      await commands.update(id, body: 'C');

      final state = await service.notesStore.loadState();
      expect(state.history.map((NoteHistoryEntry e) => e.body), <String>[
        'B',
        'A',
      ]);
    });

    test('默认保留 10 条：连续改 11 次后最旧的一版退出', () async {
      var clock = DateTime(2026, 12, 21, 10);
      coreNow = () => clock = clock.add(const Duration(seconds: 1));
      final service = _service(FakeRawStore());
      final commands = NotesCommands(service.notesStore);
      final added = await commands.add(body: '第0版');
      final id = _idOf(added);
      // 改 11 次：第1版 … 第11版；历史保留改前的那 10 版（第1版 … 第10版），
      // 最早的第0版被淘汰。
      for (var i = 1; i <= 11; i++) {
        await commands.update(id, body: '第$i版');
      }
      final state = await service.notesStore.loadState();
      expect(state.notes.single.body, '第11版');
      expect(state.history, hasLength(10));
      expect(state.history.first.body, '第10版');
      expect(state.history.last.body, '第1版');
      expect(
        state.history.any((NoteHistoryEntry e) => e.body == '第0版'),
        isFalse,
        reason: '最旧的一版退出',
      );
    });

    test('上限改 1 只留最近的 B；再改 D 只留 C', () async {
      var clock = DateTime(2026, 12, 21, 10);
      coreNow = () => clock = clock.add(const Duration(seconds: 1));
      final service = _service(FakeRawStore());
      final commands = NotesCommands(service.notesStore);
      final added = await commands.add(body: 'A');
      final id = _idOf(added);
      await commands.update(id, body: 'B');
      await commands.update(id, body: 'C');

      // 设置下调：偏好发布之后按每篇新到旧截到 1 条。
      expect(await service.notesStore.pruneHistory(1), isTrue);
      var state = await service.notesStore.loadState();
      expect(state.history.map((NoteHistoryEntry e) => e.body), <String>['B']);

      // 写侧带设置值（= 1）继续记：只留 C。
      final limited = NotesCommands(service.notesStore, historyLimit: 1);
      await limited.update(id, body: 'D');
      state = await service.notesStore.loadState();
      expect(state.notes.single.body, 'D');
      expect(state.history.map((NoteHistoryEntry e) => e.body), <String>['C']);
    });

    test('两篇笔记各自截取（排除按全库合计裁剪）', () async {
      var clock = DateTime(2026, 12, 21, 10);
      coreNow = () => clock = clock.add(const Duration(seconds: 1));
      final service = _service(FakeRawStore());
      final commands = NotesCommands(service.notesStore, historyLimit: 1);
      final first = await commands.add(body: '甲1');
      final second = await commands.add(body: '乙1');
      final firstId =
          _idOf(first);
      final secondId =
          _idOf(second);

      await commands.update(firstId, body: '甲2');
      await commands.update(firstId, body: '甲3');
      await commands.update(secondId, body: '乙2');

      final state = await service.notesStore.loadState();
      expect(state.history, hasLength(2));
      expect(
        state.history
            .where((NoteHistoryEntry e) => e.noteId == firstId)
            .map((NoteHistoryEntry e) => e.body),
        <String>['甲2'],
      );
      expect(
        state.history
            .where((NoteHistoryEntry e) => e.noteId == secondId)
            .map((NoteHistoryEntry e) => e.body),
        <String>['乙1'],
      );
    });

    test('内容相同 / 校验失败 / 重复提交：都不产生多余快照', () async {
      var clock = DateTime(2026, 12, 21, 10);
      coreNow = () => clock = clock.add(const Duration(seconds: 1));
      final service = _service(FakeRawStore());
      final commands = NotesCommands(service.notesStore);
      final added = await commands.add(body: '同一段');
      final id = _idOf(added);

      // 内容没变的更新（只推进 updatedAt）→ 不记。
      final same = await commands.update(id, body: '同一段');
      expect(same.ok, isTrue);
      expect((await service.notesStore.loadState()).history, isEmpty);

      // 校验失败（正文全空白 / 超 5000 码点）→ 整次拒绝，原文与历史不动。
      final blank = await commands.update(id, body: '   ');
      expect(blank.ok, isFalse);
      final tooLong = await commands.update(id, body: 'a' * 5001);
      expect(tooLong.reason, errNoteBodyTooLong);
      expect((await service.notesStore.loadState()).history, isEmpty);

      // 真的改了 → 一条；重复提交同一新值（重试）→ 不再多记。
      await commands.update(id, body: '改过');
      await commands.update(id, body: '改过');
      final history = (await service.notesStore.loadState()).history;
      expect(history, hasLength(1));
      expect(history.single.body, '同一段');
    });

    test('追加正文 / 批量改标签 / 删标签 / 附件摘要 都记历史', () async {
      var clock = DateTime(2026, 12, 21, 10);
      coreNow = () => clock = clock.add(const Duration(seconds: 1));
      final service = _service(FakeRawStore());
      final commands = NotesCommands(service.notesStore);
      final added = await commands.add(
        title: '购物',
        body: '牛奶',
        tags: <String>['日常', '生鲜'],
      );
      final id = _idOf(added);

      await commands.append(id, text: '\n鸡蛋');
      await commands.renameTag('生鲜', '食材');
      await commands.removeTag('日常');
      await commands.appendAttachmentSummary(id, summary: '小票 42 元');

      final state = await service.notesStore.loadState();
      // 4 次真实变化 → 4 条历史（新到旧：摘要前 / 删标签前 / 改名前的标签 / 追加前）。
      expect(state.history, hasLength(4));
      // h0 = 追加摘要前；h1 = 删标签前；h2 = 改名前的标签；h3 = 追加前。
      expect(state.history[0].body, '牛奶\n鸡蛋');
      expect(state.history[0].tags, <String>['食材']);
      expect(state.history[0].attachmentSummary, isNull);
      expect(state.history[1].body, '牛奶\n鸡蛋');
      expect(state.history[1].tags, <String>['日常', '食材']);
      expect(state.history[2].body, '牛奶\n鸡蛋');
      expect(state.history[2].tags, <String>['日常', '生鲜']);
      expect(state.history[3].body, '牛奶');
      expect(state.history[3].tags, <String>['日常', '生鲜']);
      expect(state.history[3].title, '购物');
      expect(state.history[3].attachmentSummary, isNull);
      // 改名后的当前值：历史当时的标签是副本，不跟着现在变。
      final current = state.notes.single;
      expect(current.tags, <String>['食材']);
      expect(current.attachmentSummary, '小票 42 元');
    });

    test('删除笔记连带清它的历史；其它笔记的历史保留', () async {
      var clock = DateTime(2026, 12, 21, 10);
      coreNow = () => clock = clock.add(const Duration(seconds: 1));
      final service = _service(FakeRawStore());
      final commands = NotesCommands(service.notesStore);
      final first = await commands.add(body: '甲1');
      final second = await commands.add(body: '乙1');
      final firstId =
          _idOf(first);
      final secondId =
          _idOf(second);
      await commands.update(firstId, body: '甲2');
      await commands.update(secondId, body: '乙2');
      expect((await service.notesStore.loadState()).history, hasLength(2));

      await commands.delete(firstId);
      final state = await service.notesStore.loadState();
      expect(state.notes.map((Note n) => n.id), <String>[secondId]);
      expect(
        state.history.map((NoteHistoryEntry e) => e.noteId),
        <String>[secondId],
      );
      // 落盘信封里也没有旧快照（不是只在读侧过滤）。
      final raw = jsonDecode(
        (await service.rawStore.read(StorageKeys.notes)).value! as String,
      ) as Map<String, dynamic>;
      final rows = raw['history'] as List<dynamic>;
      expect(rows, hasLength(1));
      expect((rows.single as Map<String, dynamic>)['noteId'], secondId);
    });

    test('清理笔记模块（clear）后旧快照一并清除', () async {
      coreNow = () => DateTime(2026, 12, 21, 10);
      final service = _service(FakeRawStore());
      final commands = NotesCommands(service.notesStore);
      final added = await commands.add(body: 'A');
      final id = _idOf(added);
      await commands.update(id, body: 'B');
      expect((await service.notesStore.loadState()).history, hasLength(1));

      expect(await service.notesStore.clear(), isTrue);
      final state = await service.notesStore.loadState();
      expect(state.state, 'empty');
      expect(state.notes, isEmpty);
      expect(state.history, isEmpty);
      expect(
        jsonEncode(
          (await service.rawStore.read(StorageKeys.notes)).value,
        ).contains('A'),
        isFalse,
      );
    });
  });

  group('F2 · 裁剪与淘汰预告', () {
    test('trimNoteHistory 每篇按新到旧截取；越界 limit 收敛到 1–1000', () {
      final all = <NoteHistoryEntry>[
        _entry('n1', 'n1-新', savedAt: 300),
        _entry('n2', 'n2-新', savedAt: 290),
        _entry('n1', 'n1-旧', savedAt: 200),
        _entry('n2', 'n2-旧', savedAt: 190),
        _entry('n1', 'n1-更旧', savedAt: 100),
      ];
      expect(
        trimNoteHistory(all, 2).map((NoteHistoryEntry e) => e.body),
        <String>['n1-新', 'n2-新', 'n1-旧', 'n2-旧'],
      );
      expect(
        trimNoteHistory(all, 0).map((NoteHistoryEntry e) => e.body),
        <String>['n1-新', 'n2-新'],
        reason: '低于下限按 1 条（不把历史清成 0）',
      );
      expect(trimNoteHistory(all, 5000), all);
    });

    test('noteHistoryEvictionCount 预告下调会淘汰的条数', () {
      final all = <NoteHistoryEntry>[
        _entry('n1', 'a', savedAt: 300),
        _entry('n1', 'b', savedAt: 200),
        _entry('n2', 'c', savedAt: 150),
      ];
      expect(noteHistoryEvictionCount(all, 1), 1);
      expect(noteHistoryEvictionCount(all, 2), 0);
      expect(noteHistoryEvictionCount(all, 10), 0);
    });

    test('pruneHistory：无需裁剪时不写盘（调高不产生写入）', () async {
      var clock = DateTime(2026, 12, 21, 10);
      coreNow = () => clock = clock.add(const Duration(seconds: 1));
      final store = FakeRawStore();
      final service = _service(store);
      final commands = NotesCommands(service.notesStore);
      final added = await commands.add(body: 'A');
      final id = _idOf(added);
      await commands.update(id, body: 'B');
      store.writeLog.clear();

      expect(await service.notesStore.pruneHistory(10), isTrue);
      expect(store.writeLog, isEmpty);
      expect((await service.notesStore.loadState()).history, hasLength(1));
    });

    test('pruneHistory：笔记库读失败 → false（不伪装成功）', () async {
      final store = FakeRawStore();
      final service = _service(store);
      coreNow = () => DateTime(2026, 12, 21, 10);
      final commands = NotesCommands(service.notesStore);
      final added = await commands.add(body: 'A');
      final id = _idOf(added);
      await commands.update(id, body: 'B');
      store.failReadKeys.add(StorageKeys.notes);
      expect(await service.notesStore.pruneHistory(1), isFalse);
    });
  });

  group('F2 · 读侧归一化', () {
    test('旧信封没有 history 键 → 读为空历史、笔记照常 ok', () async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.notes,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[
            <String, dynamic>{
              'id': 'n1',
              'title': null,
              'body': '旧笔记',
              'createdAt': 1,
              'updatedAt': 2,
              'source': 'manual',
            },
          ],
          'updatedAt': 2,
        }),
      );
      final state = await _service(store).notesStore.loadState();
      expect(state.state, 'ok');
      expect(state.notes.single.body, '旧笔记');
      expect(state.history, isEmpty);
    });

    test('坏条目逐条丢弃、孤儿快照丢弃；不判整库损坏', () async {
      final store = FakeRawStore();
      store.seed(
        StorageKeys.notes,
        jsonEncode(<String, dynamic>{
          'version': 1,
          'notes': <dynamic>[
            <String, dynamic>{
              'id': 'n1',
              'title': null,
              'body': '现值',
              'createdAt': 1,
              'updatedAt': 2,
              'source': 'manual',
            },
          ],
          'history': <dynamic>[
            <String, dynamic>{
              'noteId': 'n1',
              'savedAt': 10,
              'title': null,
              'body': '好快照',
              'tags': <String>['甲'],
              'attachmentSummary': null,
            },
            <String, dynamic>{'noteId': 'n1', 'savedAt': 20, 'body': 3},
            'not-a-map',
            <String, dynamic>{
              'noteId': 'ghost',
              'savedAt': 30,
              'body': '已删笔记的快照',
            },
          ],
          'updatedAt': 2,
        }),
      );
      final state = await _service(store).notesStore.loadState();
      expect(state.state, 'ok');
      expect(state.history.map((NoteHistoryEntry e) => e.body), <String>[
        '好快照',
      ]);
    });

    test('展示标题按当时正文首行现算，不把派生标题写回显式标题', () async {
      final entry = _entry('n1', '第一行\n第二行');
      expect(entry.title, isNull);
      expect(entry.displayTitle, '第一行');
      expect(entry.toMap()['title'], isNull);
      expect(_entry('n1', 'x', title: '显式标题').displayTitle, '显式标题');
    });
  });

  group('F2 · 导出、恢复与回滚', () {
    test('导出带 history；长历史导出体积更大；恢复后往返一致', () async {
      final store = FakeRawStore();
      final service = _service(store);
      coreNow = () => DateTime(2026, 12, 21, 10);
      final commands = NotesCommands(service.notesStore, historyLimit: 100);
      final added = await commands.add(body: '第一版');
      final id = _idOf(added);
      final long = List<String>.filled(260, '长正文').join();
      await commands.update(id, body: long);
      await commands.update(id, body: '${long}2');
      await commands.update(id, body: '终版');

      final exported = await service.exportBackup();
      expect(exported.ok, isTrue, reason: exported.reason);
      final payload = decodeBackupJson(exported.json!)!;
      final notes = payload['notes'] as Map<String, dynamic>;
      final history = notes['history'] as List<dynamic>;
      expect(history, hasLength(3));
      expect((history.first as Map<String, dynamic>)['body'], '${long}2');
      // 两条 5200 字正文进了备份（历史是独立的原样副本，不裁剪正文）。
      expect(exported.json!.length, greaterThan(2 * long.length));

      final coldStore = FakeRawStore();
      final cold = _service(coldStore);
      // 只恢复 notes 这一把键（其他键缺省 → 保留本机原值）。
      final slim = <String, dynamic>{
        'schemaVersion': payload['schemaVersion'],
        'exportedAt': payload['exportedAt'],
        'notes': notes,
      };
      final restored = await cold.restoreBackup(slim, <String, RestoreHandler>{});
      expect(restored.ok, isTrue, reason: restored.failedKey);

      final state = await cold.notesStore.loadState();
      expect(state.notes.single.body, '终版');
      expect(state.history, hasLength(3));
      expect(state.history.first.body, '${long}2');
      expect(state.history.last.body, '第一版');
    });

    test('恢复中途失败 → 回滚；本机笔记与旧历史原样保留', () async {
      final store = FakeRawStore();
      final service = _service(store);
      coreNow = () => DateTime(2026, 12, 21, 10);
      final commands = NotesCommands(service.notesStore);
      final added = await commands.add(body: '本机第一版');
      final id = _idOf(added);
      await commands.update(id, body: '本机现值');
      final before = await service.notesStore.loadState();
      expect(before.history.single.body, '本机第一版');

      // 用导出包改掉 notes，再让主信封写失败 → 整次恢复回滚。
      final exported = await service.exportBackup();
      final payload = decodeBackupJson(exported.json!)!;
      final notes = payload['notes'] as Map<String, dynamic>;
      notes['notes'] = <dynamic>[
        <String, dynamic>{
          'id': 'other',
          'title': null,
          'body': '备份里的笔记',
          'createdAt': 1,
          'updatedAt': 2,
          'source': 'manual',
        },
      ];
      notes['history'] = <dynamic>[];
      store.failWriteKeys.add(StorageKeys.main);
      final failed = await service.restoreBackup(<String, dynamic>{
        'schemaVersion': payload['schemaVersion'],
        'exportedAt': payload['exportedAt'],
        'threshold': 15,
        'notes': notes,
      }, <String, RestoreHandler>{});
      expect(failed.rolledBack, isTrue, reason: failed.reason);

      final after = await service.notesStore.loadState();
      expect(after.notes.single.body, '本机现值');
      expect(after.history.single.body, '本机第一版');
    });
  });
}
