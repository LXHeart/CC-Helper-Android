import 'dart:convert';

import 'package:cc_helper_app/agent/agent_loop.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/ledger_tools.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

LedgerRecord record(String id, String date, int cents, {bool income = false}) =>
    LedgerRecord(
      id: id,
      dateKey: date,
      amountCents: cents,
      direction: income ? LedgerDirection.income : LedgerDirection.out,
      categoryId: income ? 'salary' : 'food',
      categoryName: income ? '工资' : '餐饮',
      note: income ? '工资' : '午餐',
    );

ToolContext context(LedgerRepository ledger) => ToolContext(
  services: ToolServices(
    ledger: ledger,
    expiry: InMemoryExpiryRepository(),
    todo: InMemoryTodoRepository(),
    weight: InMemoryWeightRepository(),
    kit: const TransitionalKitService(),
  ),
  today: '2026-12-05',
);

void main() {
  test('最近消费先筛支出，再取最新一笔；卡片和模型回填都给单笔明细', () async {
    final repo = InMemoryLedgerRepository(
      seed: <LedgerRecord>[
        record('old', '2026-11-28', 3500),
        record('latest-expense', '2026-11-29', 1250),
        record('newer-income', '2026-12-05', 900000, income: true),
      ],
    );
    final result = await const LedgerQueryTool().execute(<String, Object>{
      'latest': true,
      'direction': 'out',
    }, context(repo));
    expect(result.card.summary, '最近一笔支出 · ¥12.50');
    expect(result.card.fields.map((f) => f.label), isNot(contains('支出合计')));
    expect(
      result.card.fields.firstWhere((f) => f.label == '日期').value,
      '2026-11-29',
    );
    expect(
      result.card.quickRecordId,
      'latest-expense',
      reason: '「最近一笔」卡也要能挂卡尾快操作（用户拍板所有卡片都加）',
    );
    expect(result.card.recordId, 'latest-expense', reason: '卡自带记录身份');
    expect(result.card.supportsRecordActions, isTrue);
    final encoded = jsonDecode(AgentLoop.encodeToolResult(result)) as Map;
    final data = encoded['data'] as Map;
    final selected = (data['records'] as List).single as Map;
    expect(selected, <String, Object>{
      'id': 'latest-expense',
      'date': '2026-11-29',
      'amountCents': 1250,
      'direction': 'out',
      'category': '餐饮',
      'note': '午餐',
    });
    expect(data['count'], 1);
    expect(await repo.list(), hasLength(3), reason: '只读查询不改变账本');
  });

  test('latest 与月份、日期、方向、关键词共同筛选，不跨出指定范围', () async {
    final repo = InMemoryLedgerRepository(
      seed: <LedgerRecord>[
        record('nov', '2026-11-29', 1500),
        record('dec', '2026-12-05', 9900),
      ],
    );
    final result = await const LedgerQueryTool().execute(<String, Object>{
      'latest': true,
      'month': '2026-11',
      'date': '2026-11-29',
      'direction': 'out',
      'keyword': '午餐',
    }, context(repo));
    expect(result.card.summary, '最近一笔支出 · ¥15.00');
    expect(result.data!['count'], 1);
  });

  test('没有匹配的最近支出时只给空态，不拿收入或零元冒充', () async {
    final repo = InMemoryLedgerRepository(
      seed: <LedgerRecord>[record('income', '2026-12-05', 10000, income: true)],
    );
    final result = await const LedgerQueryTool().execute(<String, Object>{
      'latest': true,
      'direction': 'out',
    }, context(repo));
    expect(result.card.summary, '没有符合条件的支出记录');
    expect(result.card.fields, isEmpty);
    expect(result.data!['count'], 0);
    expect(result.data!['records'], isEmpty);
  });

  test('普通查询保留原合计，并向模型回填与卡片一致的账目明细', () async {
    final repo = InMemoryLedgerRepository(
      seed: <LedgerRecord>[
        record('a', '2026-11-29', 1250),
        record('b', '2026-11-28', 3500),
      ],
    );
    final result = await const LedgerQueryTool().execute(<String, Object>{
      'month': '2026-11',
    }, context(repo));
    expect(result.card.rows, hasLength(2));
    expect(result.data!['outCents'], 4750);
    final data =
        (jsonDecode(AgentLoop.encodeToolResult(result)) as Map)['data'] as Map;
    expect(
      (data['records'] as List).map((e) => (e as Map)['amountCents']),
      <int>[1250, 3500],
    );
  });

  test('真实仓储按业务日期、同日创建时间取最新，读取不写盘', () async {
    setDB(null);
    addTearDown(() => setDB(null));
    final store = FakeRawStore();
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      ),
    );
    await session.load();
    final entries = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'a-earlier',
        'date': '2026-11-29',
        'createdAt': 100,
        'amountFen': 3000,
        'type': 'expense',
        'categoryId': 'food',
        'note': '早饭',
      },
      <String, dynamic>{
        'id': 'z-later',
        'date': '2026-11-29',
        'createdAt': 200,
        'amountFen': 1500,
        'type': 'expense',
        'categoryId': 'food',
        'note': '午饭',
      },
      <String, dynamic>{
        'id': 'backfill',
        'date': '2026-11-28',
        'createdAt': 999,
        'amountFen': 8800,
        'type': 'expense',
        'categoryId': 'food',
        'note': '补记',
      },
    ];
    getDB()!['ledgerEntries'] = entries;
    final before = jsonEncode(getDB());
    final writes = List<String>.of(store.writeLog);
    final result = await const LedgerQueryTool().execute(<String, Object>{
      'latest': true,
      'direction': 'out',
    }, context(PersistedLedgerRepository(session: session)));
    expect(result.card.summary, '最近一笔支出 · ¥15.00');
    expect(((result.data!['records'] as List).single as Map)['id'], 'z-later');
    expect(jsonEncode(getDB()), before);
    expect(store.writeLog, writes);
  });

  test('普通大范围查询回填明细最多50笔并明确标记剩余，合计仍覆盖全部', () async {
    final repo = InMemoryLedgerRepository(
      seed: <LedgerRecord>[
        for (var i = 0; i < 51; i++) record('$i', '2026-11-29', 100),
      ],
    );
    final result = await const LedgerQueryTool().execute(
      <String, Object>{},
      context(repo),
    );
    expect(result.data!['records'], hasLength(50));
    expect(result.data!['count'], 51);
    expect(result.data!['outCents'], 5100);
    expect(result.data!['hasMore'], true);
  });
}
