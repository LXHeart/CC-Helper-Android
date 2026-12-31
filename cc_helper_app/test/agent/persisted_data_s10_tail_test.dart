// ============================================================================
// test/agent/persisted_data_s10_tail_test.dart —— 批 10 收尾 · 仓储层三处补齐
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md
//       （S10-2 AD-031 / S10-4 B01-1）+ INPUT-review-report.md
//
// 【覆盖】
//   · **AD-031（仓库层旁路）**：`PersistedTodoRepository.complete` 生成重复任务
//     下一期 → **原样继承父代 reminder**（父代 null → 子代 null）；
//   · **B01-1（仓储撤位）**：`PersistedExpiryRepository.update` 改「有效到期日」
//     → `alerted` / `ackAt` / `handledAt` 三键就地消失；只改名称 → 三者保留；
//   · **B01-1 反例**：改成「日期无效」（无有效到期日）**不撤位**（与工具层同形）。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/expiry_rules.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/agent/tools/expiry_tools.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

/// 主信封（字段照搬 C-1；只填本文件用到的两项）。
Map<String, dynamic> _mainEnvelope({
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
}) {
  return <String, dynamic>{
    'schemaVersion': 5,
    'threshold': 7,
    'notify': true,
    'dnd': false,
    'analytics': true,
    'continuousMode': true,
    'categories': <dynamic>[
      <String, dynamic>{'id': 'c_food', 'name': '食品', 'def': true, 'order': 1},
    ],
    'items': items,
    'weights': <dynamic>[],
    'ledgerEntries': <dynamic>[],
    'weightSettings': <String, dynamic>{'unit': 'kg'},
    'deviceId': 'd-test0001',
    'lastCategory': null,
    'lastShelfByCat': <String, dynamic>{},
  };
}

/// 物品条目（含提醒位三键）。
Map<String, dynamic> _expiryItem({
  String id = 'it_1',
  String directExpiry = '2026-12-01',
  String? alerted = 'T7|7',
  bool ack = true,
  bool handled = true,
}) {
  final item = <String, dynamic>{
    'id': id,
    'name': '牛奶',
    'cat': 'c_food',
    'prod': '',
    'shelfVal': '',
    'shelfUnit': 'm',
    'openDate': '',
    'openVal': '',
    'openUnit': 'm',
    'directExpiry': directExpiry,
    'note': '',
    'demo': false,
    'createdAt': 0,
  };
  if (alerted != null) item['alerted'] = alerted;
  if (ack) item['ackAt'] = 1764000000000;
  if (handled) item['handledAt'] = 1764000000000;
  return item;
}

/// 待办信封（version 2）。
String _todoEnvelope(List<Map<String, dynamic>> tasks) {
  return jsonEncode(<String, dynamic>{
    'version': 2,
    'updatedAt': 1700000000000,
    'tasks': tasks,
  });
}

/// 一条 v2 待办。
Map<String, dynamic> _task(
  String id,
  String title, {
  String dueISO = '2026-11-25',
  String repeat = 'daily',
  Map<String, dynamic>? reminder,
}) {
  return <String, dynamic>{
    'id': id,
    'title': title,
    'dueISO': dueISO,
    'repeat': repeat,
    'note': '',
    'source': 'manual',
    'done': false,
    'doneAt': null,
    'createdAt': '2026-11-01T00:00:00.000Z',
    'dueTime': '09:00',
    'reminder': reminder,
    'deadlineRevision': 1,
    'ledger': null,
  };
}

/// 读盘上的物品条目（按 id）。
Map<String, dynamic> _diskItem(FakeRawStore store, String id) {
  final decoded = jsonDecode(
    store.disk[StorageKeys.main]! as String,
  ) as Map<String, dynamic>;
  for (final raw in decoded['items']! as List<dynamic>) {
    final item = Map<String, dynamic>.from(raw as Map);
    if ('${item['id']}' == id) return item;
  }
  throw StateError('盘上没有 $id');
}

/// 读盘上的待办（按 id）。
Map<String, dynamic> _diskTask(FakeRawStore store, String id) {
  final decoded = jsonDecode(
    store.disk[StorageKeys.todo]! as String,
  ) as Map<String, dynamic>;
  for (final raw in decoded['tasks']! as List<dynamic>) {
    final task = Map<String, dynamic>.from(raw as Map);
    if ('${task['id']}' == id) return task;
  }
  throw StateError('盘上没有 $id');
}

void main() {
  late FakeRawStore store;
  late StorageSession session;
  late ToolServices services;

  setUp(() async {
    setDB(null);
    coreNow = () => DateTime(2026, 11, 26, 9);
    store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(_mainEnvelope(items: <Map<String, dynamic>>[_expiryItem()])),
    );
    store.seed(
      StorageKeys.todo,
      _todoEnvelope(<Map<String, dynamic>>[
        _task(
          't1',
          '交周报',
          reminder: <String, dynamic>{
            'mode': 'offset',
            'offset': '1h',
            'sound': 'inherit',
          },
        ),
        _task('t2', '喝药', reminder: null),
      ]),
    );
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    );
    session = StorageSession(service);
    await session.load();
    services = buildPersistedToolServices(session: session);
  });

  tearDown(() {
    coreNow = DateTime.now;
  });

  ToolContext context() => ToolContext(services: services, now: coreNow());

  test('CC-0244 并发新增分类不撞号，重复名只接受一次', () async {
    final repo = services.expiry;
    final categories = await Future.wait([
      repo.addCategory('冷藏'),
      repo.addCategory('冷冻'),
    ]);
    expect(categories.map((c) => c.id).toSet(), hasLength(2));
    for (final c in categories) {
      final item = await repo.add(ExpiryRecord(
        id: '', name: '鱼', categoryId: c.id, categoryName: c.name,
        directExpiryDate: '2026-12-12',
      ));
      expect(_diskItem(store, item.id)['cat'], c.id);
      expect((await repo.find(item.id))!.categoryName, c.name);
    }
    final first = repo.addCategory('茶叶');
    final second = expectLater(repo.addCategory(' 茶叶 '), throwsA(isA<ToolWriteException>()));
    await first;
    await second;
    expect((await repo.categories()).where((c) => c.name == '茶叶'), hasLength(1));
  });

  test('CC-0245 排队后空分类新增物品，删除无写入并提示迁入', () async {
    final repo = services.expiry;
    final category = await repo.addCategory('冰箱');
    final release = Completer<void>();
    final blocked = session.service.queue.submit(() => release.future);
    final add = repo.add(ExpiryRecord(
      id: '', name: '鱼', categoryId: category.id, categoryName: category.name,
      directExpiryDate: '2026-12-12',
    ));
    final removal = expectLater(
      (repo as AtomicExpiryRepository).deleteCategoryAtomic(category.id),
      throwsA(isA<ToolWriteException>().having((e) => e.reason, 'reason', contains('迁入分类'))),
    );
    await Future<void>.delayed(Duration.zero);
    store.writeLog.clear();
    release.complete();
    await blocked;
    final item = await add;
    await removal;
    expect(store.writeLog.where((k) => k == StorageKeys.main), hasLength(1));
    expect(_diskItem(store, item.id)['cat'], category.id);
    expect((await repo.find(item.id))!.categoryName, category.name);
  });

  test('CC-0247 已删分类不复用编号，旧选择新增或更新均零写入', () async {
    final repo = services.expiry;
    final category = await repo.addCategory('冷藏');
    await repo.removeCategory(category.id);
    expect((await repo.addCategory('新分类')).id, isNot(category.id));
    final item = (await repo.find('it_1'))!.copyWith(categoryId: category.id);
    store.writeLog.clear();
    await expectLater(repo.add(item), throwsA(isA<ToolWriteException>()));
    await expectLater(repo.update(item), throwsA(isA<ToolWriteException>()));
    expect(store.writeLog, isEmpty);
    expect((await repo.categories()).map((c) => c.id), isNot(contains(category.id)));
  });

  test('CC-0246 删除排在前面时，物品编辑和聊天都不能回执成功', () async {
    final item = (await services.expiry.find('it_1'))!;
    final release = Completer<void>();
    final blocked = session.service.queue.submit(() => release.future);
    final removed = services.expiry.remove(item.id);
    final edited = expectLater(
      services.expiry.update(item.copyWith(name: '新名称', categoryId: 'ghost')),
      throwsA(
        isA<ToolWriteException>().having(
          (e) => e.reason,
          'reason',
          contains('物品已经不在'),
        ),
      ),
    );
    final chat =
        ToolExecutor(
          registry: buildDefaultToolRegistry(),
          ledger: ExecutionLedger(),
        ).execute(
          ToolInvocation(
            toolId: 'expiry.update',
            args: {'id': item.id, 'name': '聊天新名称'},
            ctx: context(),
            scope: ExecutionScope.message('edit'),
          ),
        );
    await Future<void>.delayed(Duration.zero);
    release.complete();
    await blocked;
    expect(await removed, isTrue);
    await edited;
    final result = await chat;
    expect(result.status, ToolStatus.failed);
    expect(result.card.failureReason, contains('物品已经不在'));
    expect(await services.expiry.find(item.id), isNull);
    expect(
      (await services.expiry.categories()).map((c) => c.id),
      isNot(contains('ghost')),
    );
    expect(
      jsonDecode(store.disk[StorageKeys.main]! as String)['items'],
      isEmpty,
    );
  });

  test('CC-0242 单独修改保质期数值或单位，重新计算到期日并重置提醒', () async {
    final item = _expiryItem(directExpiry: '')
      ..['prod'] = '2026-11-01'
      ..['shelfVal'] = 15
      ..['shelfUnit'] = 'd';
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope(items: [item])));
    await session.service.load();
    final result = await const ExpiryUpdateTool().execute({
      'id': 'it_1',
      'shelfLifeValue': 30,
    }, context());
    expect(result.status, ToolStatus.ok);
    final row = _diskItem(store, 'it_1');
    expect(row['shelfVal'], 30);
    expect(row.keys, isNot(contains('alerted')));
    expect(row.keys, isNot(contains('ackAt')));
    expect(row.keys, isNot(contains('handledAt')));
    final changed = (await services.expiry.find('it_1'))!;
    expect(effectiveExpiryDate(changed), '2026-12-01');
    expect(changed.shelfLifeUnit, 'd');
    final unit = await const ExpiryUpdateTool().execute({
      'id': 'it_1',
      'shelfLifeUnit': 'm',
    }, context());
    expect(unit.status, ToolStatus.ok);
    expect(
      effectiveExpiryDate((await services.expiry.find('it_1'))!),
      '2029-05-01',
    );
  });

  test('CC-0243 与 CC-0250 查询边界与全量操作分离，同日并列按 ID 续查', () async {
    const query = ExpiryQueryTool();
    final ids = [
      for (var i = 51; i > 0; i--) 'e${i.toString().padLeft(2, '0')}',
    ];
    for (final id in ids) {
      await services.expiry.add(
        ExpiryRecord(
          id: id,
          name: '食品$id',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: '2026-12-01',
        ),
      );
      if (id == 'e03' || id == 'e02') {
        final result = await query.execute({}, context());
        expect(result.card.rows, hasLength(id == 'e03' ? 49 : 50));
        expect(result.card.pageHint, isNull);
        expect(result.data!['nextOffset'], isNull);
      }
    }
    final first = await query.execute({}, context());
    expect(first.card.pageHint, isNotNull);
    expect(first.card.rows, hasLength(50));
    expect(first.data!['nextOffset'], 50);
    final second = await query.execute({
      'offset': first.data!['nextOffset']!,
    }, context());
    expect(second.card.rows.single.payload['id'], 'e51');
    expect(second.card.pageHint, isNull);
    expect(
      [...first.card.rows, ...second.card.rows].map((r) => r.payload['id']),
      ids.reversed,
    );
    store.writeLog.clear();
    final paused = await const ExpiryAckTool().execute({
      'all': true,
    }, context());
    expect(paused.data!['count'], 51);
    expect(store.writeLog.where((k) => k == StorageKeys.main), hasLength(1));
    for (final id in ids) {
      expect(_diskItem(store, id)['ackAt'], isNotNull);
    }
    final resumed = await const ExpiryRestoreTool().execute({
      'all': true,
    }, context());
    expect(resumed.data!['count'], 51);
    for (final id in ids) {
      expect(_diskItem(store, id)['ackAt'], isNull);
    }
    expect(
      _diskItem(store, 'it_1')['ackAt'],
      isNotNull,
      reason: '已处理的物品不在批量范围',
    );
    expect(
      (await const ExpiryRestoreTool().execute({
        'all': true,
      }, context())).data!['count'],
      0,
    );
  });

  test('CC-0249 分类查询与统计区分无筛选、已知空分类和未知分类', () async {
    for (final category in ['食品', '日用', '空分类']) {
      final items = await services.expiry.categories();
      final target =
          items.where((c) => c.name == category).firstOrNull ??
          await services.expiry.addCategory(category);
      if (category == '空分类') continue;
      await services.expiry.add(
        ExpiryRecord(
          id: 'i_${target.id}',
          name: category,
          categoryId: target.id,
          categoryName: category,
          directExpiryDate: '2027-01-01',
        ),
      );
    }
    const query = ExpiryQueryTool();
    const stats = ExpiryStatsTool();
    for (final tool in [query, stats]) {
      final unknown = await tool.execute({'category': '不存在'}, context());
      expect(unknown.status, ToolStatus.failed);
      expect(unknown.card.rows, isEmpty);
      expect(unknown.card.summary, contains('不存在'));
    }
    for (final (category, count) in [('空分类', 0), ('食品', 1), ('', 2)]) {
      final filter = <String, Object>{
        if (category.isNotEmpty) 'category': category,
      };
      final rows = await query.execute(filter, context());
      final counts = await stats.execute(filter, context());
      expect(rows.status, ToolStatus.ok);
      expect(rows.card.rows, hasLength(count));
      expect(counts.status, ToolStatus.ok);
      expect(counts.data!['managed'], count);
    }
  });

  group('AD-031 · 仓库层 complete 继承父代 reminder（旁路补齐）', () {
    test('父代带 offset 提醒 → 下一期原样继承同一配置', () async {
      final next = await services.todo.complete('t1');

      expect(next, isNotNull);
      final created = next!;
      final reminder = created.reminder;
      expect(reminder, isNotNull, reason: 'AD-031：典型重复任务必须继承父代提醒配置');
      expect(reminder!['mode'], 'offset');
      expect(reminder['offset'], '1h');
      expect(reminder['sound'], 'silent', reason: '旧 inherit 归一成静默');
      expect(reminder['channel'], 'notification');

      // ⚠️ 落盘核对（不只是返回值）：下一期在盘上同配置。
      final onDisk = _diskTask(store, created.id);
      final saved = onDisk['reminder']! as Map<String, dynamic>;
      expect(saved['mode'], 'offset');
      expect(saved['offset'], '1h');
    });

    test('父代 reminder 为 null → 下一期仍为 null（不另配默认）', () async {
      final next = await services.todo.complete('t2');

      expect(next, isNotNull);
      final created = next!;
      expect(created.reminder, isNull, reason: 'AD-029② 同源：迁移存量不提醒，不得按新任务默认另配');
      expect(_diskTask(store, created.id)['reminder'], isNull);
    });
  });

  group('B01-1 · 仓储 update 改期撤位（alerted / ackAt / handledAt）', () {
    test('改了有效到期日 → 三个提醒态键在盘上全部消失', () async {
      final current = await services.expiry.find('it_1');
      expect(current, isNotNull);
      // 前置：盘上三键都在。
      final before = _diskItem(store, 'it_1');
      expect(before.containsKey('alerted'), isTrue);
      expect(before.containsKey('ackAt'), isTrue);
      expect(before.containsKey('handledAt'), isTrue);

      await services.expiry.update(
        current!.copyWith(directExpiryDate: '2027-01-01'),
      );

      final after = _diskItem(store, 'it_1');
      expect(after['directExpiry'], '2027-01-01');
      expect(
        after.containsKey('alerted'),
        isFalse,
        reason: 'PRD §7.4：到期日变了，档位去重位要撤（提醒重走）',
      );
      expect(after.containsKey('ackAt'), isFalse, reason: '「先别提醒」不得吞新提醒');
      expect(after.containsKey('handledAt'), isFalse, reason: '「已处理」不得吞新提醒');
    });

    test('只改名称（有效到期日不变）→ 三个键原样保留', () async {
      final current = await services.expiry.find('it_1');
      await services.expiry.update(current!.copyWith(name: '纯牛奶'));

      final after = _diskItem(store, 'it_1');
      expect(after['name'], '纯牛奶');
      expect(after['alerted'], 'T7|7', reason: '到期日没变不撤位');
      expect(after.containsKey('ackAt'), isTrue);
      expect(after.containsKey('handledAt'), isTrue);
    });

    test('改成「日期无效」（无有效到期日）→ alerted 保留（与工具层判据同形）', () async {
      final current = await services.expiry.find('it_1');
      // ⚠️ copyWith 不能把字段置 null（`?? this.x`）→ 直接用完整记录造「无期限」。
      //   ⚠️ ackAt / handledAt 传 null：这两键由**既有的**「随记录走」逻辑清，
      //      与本项撤位判据无关 → 只看 `alerted` 才证明撤位没被误触发。
      await services.expiry.update(
        ExpiryRecord(
          id: current!.id,
          name: current.name,
          categoryId: current.categoryId,
          categoryName: current.categoryName,
        ),
      );

      final after = _diskItem(store, 'it_1');
      expect(after['directExpiry'], '');
      expect(after['alerted'], 'T7|7', reason: '新值无有效到期日 → 不撤位（避免清空组时误清去重位）');
      expect(after.containsKey('ackAt'), isFalse, reason: '随记录走的两键照常清');
      expect(after.containsKey('handledAt'), isFalse);
    });
  });
}
