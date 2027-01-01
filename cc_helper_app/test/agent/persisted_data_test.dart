// ============================================================================
// test/agent/persisted_data_test.dart —— 真实仓储适配层的工程测试
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §3~§8（各模块能力 / 写入口径）
//       + docs/android/architecture/development-plan.md §3 C-1（信封契约）
//
// 【覆盖】
//   · 账目：新增 / 查询 / 修改 / 删除 / 清空 —— **真的落到主信封**（读盘核对）；
//   · 物品 + 分类：新增 / 三态统计 / 分类增删改（默认分类不可删）；
//   · 待办：新增 / 完成（重复生成下一条）/ 撤销（连带回滚下一条）/ 清空已完成；
//   · 体重：新增 / 查询 / 最新一条 / 设置读写；
//   · **写盘失败 → 如实失败且内存态回滚**（不谎报成功、不少数据）；
//   · 会话历史：本机持久化 + 分页 + **进导出备份（P0-5：第 16 键）/ 清空全部时删除**。
//
// 【纪律】
//   · 用 `test/support/fake_raw_store.dart` 的内存 RawStore（可注入写失败）；
//   · **不依赖真实文件**（真机路径由批 7 的集成测试覆盖）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart'
    show todoNormalizePostponeCount;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 主信封键（与 `StorageKeys.main` 同值）。
const String kMainKey = 'shelf-life-manager-v1';

/// 读回盘上待办信封里的任务（断言辅助；绕过仓储的读侧映射，看的是落库值）。
List<Map<String, dynamic>> _todoTasksOnDisk(FakeRawStore store) {
  final raw = store.disk[StorageKeys.todo]! as String;
  final envelope = jsonDecode(raw) as Map<String, dynamic>;
  final tasks = envelope['tasks']! as List<dynamic>;
  return <Map<String, dynamic>>[
    for (final task in tasks) task as Map<String, dynamic>,
  ];
}

/// 盘上直接写若干条任务的顺延计数（PA-2A 测试辅助）。
///
/// ⚠️ `TodoRecord` 没有顺延计数字段 → 「已顺延 N 天」的前置状态只能这样
///   构造（手法同上面「预估时长」用例的盘上改值）；[counts] = 任务 id → 计数。
void _seedPostponeCounts(FakeRawStore store, Map<String, int> counts) {
  final raw = store.disk[StorageKeys.todo]! as String;
  final envelope = jsonDecode(raw) as Map<String, dynamic>;
  final tasks = envelope['tasks']! as List<dynamic>;
  for (final rawTask in tasks) {
    final task = rawTask as Map<String, dynamic>;
    final count = counts[task['id']];
    if (count != null) task['postponeCount'] = count;
  }
  store.seed(StorageKeys.todo, jsonEncode(envelope));
}

void main() {
  late FakeRawStore store;
  late StorageService service;
  late StorageSession session;
  late ToolServices services;

  setUp(() async {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置（与金样本 runner 同纪律）。
    setDB(null);
    store = FakeRawStore();
    final queue = SerialWriteQueue();
    service = StorageService(
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    );
    session = StorageSession(service);
    await session.load();
    services = buildPersistedToolServices(session: session);
  });

  group('账目仓储', () {
    test('新增 → 真的落进主信封（读盘核对）', () async {
      final created = await services.ledger.add(
        const LedgerRecord(
          id: '',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-11-22',
          note: '午餐',
        ),
      );

      expect(created.amountCents, 3500);
      expect(created.id, isNotEmpty);

      final disk =
          jsonDecode(store.disk[kMainKey]! as String) as Map<String, dynamic>;
      final entries = disk['ledgerEntries']! as List<dynamic>;
      expect(entries.length, 1);
      final raw = Map<String, dynamic>.from(entries.first as Map);
      expect(raw['amountFen'], 3500);
      expect(raw['type'], 'expense');
      expect(raw['date'], '2026-11-22');
      expect(raw['note'], '午餐');

      final listed = await services.ledger.list();
      expect(listed.length, 1);
      expect(listed.first.categoryName, '餐饮');
      expect(listed.first.note, '午餐');
    });

    test('修改 / 删除 / 清空', () async {
      final created = await services.ledger.add(
        const LedgerRecord(
          id: '',
          amountCents: 1000,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-11-22',
        ),
      );
      final updated = await services.ledger.update(
        created.copyWith(amountCents: 2000),
      );
      expect(updated.amountCents, 2000);
      expect(updated.edited, isTrue, reason: '编辑要置 edited');
      expect((await services.ledger.find(created.id))!.amountCents, 2000);

      expect(await services.ledger.remove(created.id), isTrue);
      expect(await services.ledger.list(), isEmpty);

      await services.ledger.add(
        const LedgerRecord(
          id: '',
          amountCents: 100,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-11-22',
        ),
      );
      await services.ledger.clear();
      expect(await services.ledger.list(), isEmpty);
    });

    test('**写盘失败 → 如实失败，且内存态回滚**（不谎报成功）', () async {
      store.failWriteKeys.add(kMainKey);
      var failed = false;
      try {
        await services.ledger.add(
          const LedgerRecord(
            id: '',
            amountCents: 8800,
            direction: LedgerDirection.out,
            categoryId: 'food',
            categoryName: '餐饮',
            dateKey: '2026-11-22',
          ),
        );
      } on ToolWriteException {
        failed = true;
      }
      expect(failed, isTrue, reason: '写盘失败必须抛 ToolWriteException（工具层出失败卡片）');
      final listed = await services.ledger.list();
      expect(listed, isEmpty, reason: '失败后内存态必须回滚（快照式），不能留半条');
    });
  });

  group('保质期仓储', () {
    test('按预览版本写入，第二次用旧版本修改不能覆盖已保存的内容', () async {
      final repo = services.expiry as CheckedExpiryRepository;
      final first = await services.expiry.add(
        const ExpiryRecord(
          id: '',
          name: '牛奶',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: '2027-01-02',
        ),
      );
      final saved = await repo.updateIfCurrent(
        first.copyWith(directExpiryDate: '2027-01-03'),
        first,
      );
      final disk = store.disk[kMainKey];
      await expectLater(
        repo.updateIfCurrent(first.copyWith(name: '冲突'), first),
        throwsA(isA<ToolWriteException>()),
      );
      expect(disk, isNotNull);
      expect(store.disk[kMainKey], disk);
      expect(
        (await services.expiry.find(first.id))!.sameVersion(saved),
        isTrue,
      );
    });

    test('新增物品 → 分类自动登记（不留孤儿）', () async {
      final created = await services.expiry.add(
        const ExpiryRecord(
          id: '',
          name: '牛奶',
          categoryId: 'c_food',
          categoryName: '食品',
          productionDate: '2026-11-01',
          shelfLifeValue: 30,
          shelfLifeUnit: 'd',
        ),
      );
      expect(created.name, '牛奶');

      final categories = await services.expiry.categories();
      expect(categories.any((ExpiryCategory c) => c.id == 'c_food'), isTrue);

      final items = await services.expiry.list();
      expect(items.length, 1);
      expect(items.first.productionDate, '2026-11-01');
      expect(items.first.shelfLifeValue, 30);
    });

    test('三态统计（已处理的不计入）', () async {
      await services.expiry.add(
        const ExpiryRecord(
          id: '',
          name: '过期件',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: '2026-11-01',
        ),
      );
      final counts = await services.expiry.stats();
      expect(
        counts.expired + counts.expiring + counts.managed + counts.invalid,
        1,
      );
    });

    test('静默（ack）/ 恢复 / 终局归档（handle）三态往返', () async {
      final created = await services.expiry.add(
        const ExpiryRecord(
          id: '',
          name: '牛奶',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: '2026-12-01',
        ),
      );

      // 静默：仍在台账里（TOOL-AC-09「不是删除」）。
      final acked = await services.expiry.update(
        created.copyWith(ackAt: '2026-11-22'),
      );
      expect(acked.ackAt, '2026-11-22');
      expect((await services.expiry.list()).length, 1);

      // 恢复：清掉静默位。
      final restored = await services.expiry.update(
        acked.copyWith(clearAckAt: true),
      );
      expect(restored.ackAt, isNull);

      // 终局归档：默认列表里不再出现，但**记录仍在**。
      final handled = await services.expiry.update(
        restored.copyWith(handledAt: '2026-11-23'),
      );
      expect(handled.handledAt, '2026-11-23');
      expect(await services.expiry.list(), isEmpty);
      final all = await services.expiry.list(includeHandled: true);
      expect(all.length, 1);
    });

    test('分类：重名拒绝 / 默认分类不可删 / 无物品才可删', () async {
      final created = await services.expiry.addCategory('日用');
      expect(created.name, '日用');
      var dup = false;
      try {
        await services.expiry.addCategory('日用');
      } on ToolWriteException {
        dup = true;
      }
      expect(dup, isTrue, reason: '重名分类必须拒绝');

      var defDenied = false;
      try {
        await services.expiry.removeCategory('c_food');
      } on ToolWriteException {
        defDenied = true;
      }
      expect(defDenied, isTrue, reason: '默认分类不可删（L1 口径）');

      expect(await services.expiry.removeCategory(created.id), isTrue);
    });
  });

  group('待办仓储', () {
    test('新增 → 完成（重复生成下一条）→ 撤销（连带回滚下一条）', () async {
      // ⚠️ **受控时钟**：重复下一条的到期日按「提交时今天」顺推（L1 确定性
      //   规则）——本用例断言冻结在 2026-11-26，真实日历翻天后暴露（S3 修复）。
      coreNow = () => DateTime(2026, 11, 26, 9);
      final created = await services.todo.add(
        const TodoRecord(
          id: '',
          title: '交周报',
          dueDate: '2026-11-25',
          repeat: 'daily',
        ),
      );
      expect(created.title, '交周报');

      final next = await services.todo.complete(created.id);
      expect(next, isNotNull, reason: '重复任务完成时生成下一条');
      expect(next!.dueDate, '2026-11-26');

      expect(await services.todo.undo(created.id), isTrue);
      final open = await services.todo.list(scope: 'open');
      expect(open.length, 1, reason: '撤销后只剩原来那一条（下一条被连带回滚）');
      expect(open.first.completedAt, isNull);
    });

    test('清除已完成', () async {
      final created = await services.todo.add(
        const TodoRecord(id: '', title: '倒垃圾'),
      );
      await services.todo.complete(created.id);
      expect((await services.todo.list(scope: 'done')).length, 1);
      expect(await services.todo.clearCompleted(), 1);
      expect(await services.todo.list(), isEmpty);
    });

    test('待办信封**独立键**（不混进主信封）', () async {
      await services.todo.add(const TodoRecord(id: '', title: '买牛奶'));
      expect(store.disk.containsKey(StorageKeys.todo), isTrue);
      // ⚠️ 主信封可能**根本没写过**（本次只动待办）→ 有才核对。
      final raw = store.disk[kMainKey];
      if (raw != null) {
        final disk = jsonDecode(raw as String) as Map<String, dynamic>;
        expect(disk.containsKey('todo'), isFalse);
      }
    });

    // ------------------------------------------------------------------------
    // PA-1A · 工单漏项（经主会话授权补入）：`estimatedMinutes` 的仓储转发与
    // 读侧映射。依据：设计第三章 §3.2（null = 未填、5–480 步进 5、写侧整次
    // 拒绝、读侧脏值收敛 null 不判损坏、不丢条目）。
    // ------------------------------------------------------------------------
    test('预估时长：add 转发、读侧映射、脏值收敛 null 且条目不丢', () async {
      final created = await services.todo.add(
        const TodoRecord(
          id: '',
          title: '写材料',
          dueDate: '2026-12-07',
          dueTime: '11:30',
          estimatedMinutes: 60,
        ),
      );
      expect(created.estimatedMinutes, 60, reason: 'add 的返回值即读侧映射');
      final listed = (await services.todo.list()).single;
      expect(listed.estimatedMinutes, 60);
      expect((await services.todo.find(created.id))!.estimatedMinutes, 60);

      // 盘上历史脏值（33 = 非 5 步进）→ 读侧收敛 null，条目仍在（不判损坏）。
      final raw = store.disk[StorageKeys.todo]! as String;
      final envelope = jsonDecode(raw) as Map<String, dynamic>;
      final tasks = envelope['tasks']! as List<dynamic>;
      (tasks.single as Map<String, dynamic>)['estimatedMinutes'] = 33;
      store.seed(StorageKeys.todo, jsonEncode(envelope));
      final afterDirty = (await services.todo.list()).single;
      expect(afterDirty.id, created.id);
      expect(afterDirty.title, '写材料');
      expect(afterDirty.estimatedMinutes, isNull);
    });

    test('预估时长：update 转发变更，显式清空读回 null', () async {
      final created = await services.todo.add(
        const TodoRecord(id: '', title: '写材料', estimatedMinutes: 60),
      );
      final changed = await services.todo.update(
        created.copyWith(estimatedMinutes: 120),
      );
      expect(changed.estimatedMinutes, 120);
      expect((await services.todo.list()).single.estimatedMinutes, 120);

      final cleared = await services.todo.update(
        changed.copyWith(clearEstimatedMinutes: true),
      );
      expect(cleared.estimatedMinutes, isNull, reason: '显式清空 = 未填');
      final reread = (await services.todo.list()).single;
      expect(reread.estimatedMinutes, isNull);
      expect(reread.title, '写材料', reason: '清空时长不动其它字段');
    });

    test('预估时长：边界 5 / 480 经命令层校验后原样落库', () async {
      final low = await services.todo.add(
        const TodoRecord(id: '', title: '五分钟', estimatedMinutes: 5),
      );
      final high = await services.todo.add(
        const TodoRecord(id: '', title: '八小时', estimatedMinutes: 480),
      );
      expect(low.estimatedMinutes, 5);
      expect(high.estimatedMinutes, 480);
      expect(
        (await services.todo.list()).map((record) => record.estimatedMinutes),
        unorderedEquals(<int?>[5, 480]),
      );
    });

    test('预估时长：add 非法值整次拒绝（不截断、不钳制、无写入）', () async {
      await expectLater(
        services.todo.add(
          const TodoRecord(id: '', title: '写材料', estimatedMinutes: 33),
        ),
        throwsA(
          isA<ToolWriteException>().having(
            (error) => error.reason,
            'reason',
            contains('estimated_minutes_invalid'),
          ),
        ),
      );
      expect(await services.todo.list(), isEmpty, reason: '拒绝 = 一条都不写');
    });

    // ------------------------------------------------------------------------
    // PA-2A · 工单漏项（经主会话授权补入，提问 dwfq-924e39dd-2；**不是用户的
    // 授权**）：完成清零顺延计数。依据：设计第二章 §3.4 / §9 A8（「任务完成时
    // 清零」不分入口）。完成待办有三条各自直接调 L1 `todoCompleteTask` 的
    // 落库路径（命令层 / 本仓储 / 通知旁路），三条同源——本组钉本仓储这条
    // （聊天工具 `todo.complete` 走它，不经 `TodoCommands.complete`）。
    // ------------------------------------------------------------------------
    test('顺延计数：仓储层完成 → 被完成的一条清零，同库另一条不动', () async {
      coreNow = () => DateTime(2026, 11, 26, 9);
      final postponed = await services.todo.add(
        const TodoRecord(id: '', title: '交周报', dueDate: '2026-12-01'),
      );
      final untouched = await services.todo.add(
        const TodoRecord(id: '', title: '买菜', dueDate: '2026-12-02'),
      );
      _seedPostponeCounts(store, <String, int>{
        postponed.id: 3,
        untouched.id: 5,
      });
      final seeded = _todoTasksOnDisk(store);
      expect(
        seeded.firstWhere((t) => t['id'] == postponed.id)['postponeCount'],
        3,
        reason: '前置：已顺延 3 天',
      );

      final generated = await services.todo.complete(postponed.id);
      expect(generated, isNull, reason: '非重复任务不生成下一条');
      final after = _todoTasksOnDisk(store);
      expect(after, hasLength(2));
      final done = after.firstWhere((t) => t['id'] == postponed.id);
      expect(done['done'], isTrue);
      expect(done['postponeCount'], 0, reason: '任务完成时清零（与命令层同口径）');
      final other = after.firstWhere((t) => t['id'] == untouched.id);
      expect(other['done'], isFalse);
      expect(other['postponeCount'], 5, reason: '同库另一条的计数没被碰');
    });

    test('顺延计数：重复任务完成 → 本期清零，生成的下一期从 0 起', () async {
      coreNow = () => DateTime(2026, 11, 26, 9);
      final weekly = await services.todo.add(
        const TodoRecord(
          id: '',
          title: '周复盘',
          dueDate: '2026-12-01',
          repeat: 'weekly',
        ),
      );
      _seedPostponeCounts(store, <String, int>{weekly.id: 3});
      final next = await services.todo.complete(weekly.id);
      expect(next, isNotNull, reason: '重复任务完成时生成下一条');
      final after = _todoTasksOnDisk(store);
      final origin = after.firstWhere((t) => t['id'] == weekly.id);
      expect(origin['done'], isTrue);
      expect(origin['postponeCount'], 0, reason: '被完成的本期清零');
      final child = after.firstWhere((t) => t['id'] == next!.id);
      expect(
        todoNormalizePostponeCount(child['postponeCount']),
        0,
        reason: '下一期 = 新一期，计数从 0 起',
      );
    });
  });

  group('体重仓储', () {
    test('上月最高体重删除在实际提交时复核并列和原文', () async {
      final repo = services.weight;
      final checked = repo as CheckedWeightRepository;
      final a = await repo.add(
        const WeightEntry(id: '', grams: 65000, dateKey: '2026-11-01'),
      );
      Future<WeightPeak> peak() async => WeightPeak.select(
        await repo.list(),
        '2026-11',
      ).singleWhere((p) => p.entry.id == a.id);
      final first = await peak();
      final b = await repo.add(
        const WeightEntry(id: '', grams: 65000, dateKey: '2026-11-02'),
      );
      await expectLater(
        checked.removePeak(a.id, first),
        throwsA(isA<ToolWriteException>()),
      );
      final tied = await peak();
      await repo.update(a.copyWith(note: '修改后'));
      final disk = store.disk[kMainKey];
      await expectLater(
        checked.removePeak(a.id, tied),
        throwsA(isA<ToolWriteException>()),
      );
      expect(store.disk[kMainKey], disk);
      expect(await checked.removePeak(a.id, await peak()), isTrue);
      expect((await repo.list()).single.id, b.id);
    });

    test('新增 / 查询 / 最新一条', () async {
      final created = await services.weight.add(
        const WeightEntry(
          id: '',
          grams: 70000,
          dateKey: '2026-11-22',
          unit: 'kg',
        ),
      );
      expect(created.grams, 70000);

      final listed = await services.weight.list();
      expect(listed.length, 1);
      final latest = await services.weight.latest();
      expect(latest!.dateKey, '2026-11-22');
    });

    test('设置读写（身高 / 目标体重）', () async {
      await services.weight.saveProfile(
        const WeightProfile(unit: 'kg', heightCm: 175, targetWeightKg: 65),
      );
      final profile = await services.weight.profile();
      expect(profile.heightCm, 175);
      expect(profile.targetWeightKg, 65);
    });
  });

  group('会话历史持久化', () {
    test('追加 → 分页读取（升序 + 有无更早）', () async {
      final history = PersistedChatHistorySource(rawStore: store);
      for (var i = 1; i <= 5; i++) {
        await history.append(
          ChatHistoryEntry(
            id: 'm$i',
            role: i.isEven ? 'agent' : 'user',
            text: '第 $i 条',
            createdAt: DateTime(2026, 11, 22, 9, i),
          ),
        );
      }

      final latest = await history.loadOlder(limit: 2);
      expect(
        latest.entries.map((ChatHistoryEntry e) => e.id).toList(),
        <String>['m4', 'm5'],
      );
      expect(latest.hasMore, isTrue);

      final older = await history.loadOlder(beforeId: 'm4', limit: 2);
      expect(older.entries.map((ChatHistoryEntry e) => e.id).toList(), <String>[
        'm2',
        'm3',
      ]);
      expect(older.hasMore, isTrue);

      final oldest = await history.loadOlder(beforeId: 'm2', limit: 2);
      expect(
        oldest.entries.map((ChatHistoryEntry e) => e.id).toList(),
        <String>['m1'],
      );
      expect(oldest.hasMore, isFalse);
    });

    test('**进导出备份**（P0-5：导出 20 键里有对话，内容原样）', () async {
      final history = PersistedChatHistorySource(rawStore: store);
      await history.append(
        ChatHistoryEntry(
          id: 'm1',
          role: 'user',
          text: '记一笔午餐 35',
          createdAt: DateTime(2026, 11, 22, 9),
        ),
      );
      final backup = await service.exportBackup();
      expect(backup.ok, isTrue, reason: backup.reason);
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;
      expect(payload.containsKey('chat'), isTrue);
      expect(
        backup.json!.contains(StorageKeys.chat),
        isFalse,
        reason: '备份键名是 `chat`（不是存储键名本身）',
      );
      final entries =
          (payload['chat'] as Map<String, dynamic>)['entries'] as List<dynamic>;
      expect(entries, hasLength(1));
      expect((entries.single as Map<String, dynamic>)['text'], '记一笔午餐 35');
    });

    test('**清空全部时删除**（清空全部包含对话历史）', () async {
      final history = PersistedChatHistorySource(rawStore: store);
      await history.append(
        ChatHistoryEntry(
          id: 'm1',
          role: 'user',
          text: '记一笔午餐 35',
          createdAt: DateTime(2026, 11, 22, 9),
        ),
      );
      final cleared = await service.clearAll();
      expect(cleared.ok, isTrue);
      expect(store.disk.containsKey(StorageKeys.chat), isFalse);
    });

    test('内容损坏 → **如实报错**（不伪装成空会话）', () async {
      store.seed(StorageKeys.chat, '{ 这不是 JSON');
      final history = PersistedChatHistorySource(rawStore: store);
      var failed = false;
      try {
        await history.loadOlder();
      } on ToolReadException {
        failed = true;
      }
      expect(failed, isTrue);
    });
  });
}
