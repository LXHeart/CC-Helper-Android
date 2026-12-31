// ============================================================================
// test/data_center/category_migration_test.dart —— 删分类前**必须指定迁入分类**
// ----------------------------------------------------------------------------
// 依据：136 项表 `items-category-delete-confirm` 行（未选迁入目标先拦截；指定
//       另一类并确认后两条可查，原分类消失）
//       + 原型 `data-category-migrate`（迁入选择）
//
// 【覆盖】
//   · 原子删除带迁移：物品 `cat` 改为目标分类、原分类消失、clearedCount 如实；
//   · 迁入目标不存在 → not_found 且**零写入**；
//   · 迁入目标 = 被删分类 → invalid_input 且零写入；
//   · 默认分类 → ToolWriteException，且在任何写入之前。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/commands/expiry_commands.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/expiry_tools.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

Map<String, dynamic> _item(String id, String cat, {int? handledAt}) =>
    <String, dynamic>{
      'id': id,
      'name': '物品$id',
      'cat': cat,
      'prod': '',
      'shelfVal': '',
      'shelfUnit': 'm',
      'openDate': '',
      'openVal': '',
      'openUnit': 'm',
      'directExpiry': '2099-01-01',
      'note': '',
      'demo': false,
      'createdAt': 0,
      'handledAt': ?handledAt,
    };

Future<PersistedExpiryRepository> _repo([FakeRawStore? raw]) async {
  final store = raw ?? FakeRawStore();
  store.seed(
    StorageKeys.main,
    jsonEncode(<String, dynamic>{
      'schemaVersion': 5,
      'threshold': 7,
      'notify': true,
      'dnd': false,
      'analytics': true,
      'continuousMode': true,
      'categories': <dynamic>[
        <String, dynamic>{
          'id': 'c_food',
          'name': '食品',
          'def': true,
          'order': 1,
        },
        <String, dynamic>{'id': 'c_med', 'name': '药品', 'def': true, 'order': 2},
        <String, dynamic>{
          'id': 'c_snack',
          'name': '零食',
          'def': false,
          'order': 3,
        },
      ],
      'items': <dynamic>[
        _item('a', 'c_snack'),
        _item('b', 'c_snack', handledAt: 1),
        _item('c', 'c_food'),
      ],
      'weights': <dynamic>[],
      'ledgerEntries': <dynamic>[],
      'weightSettings': <String, dynamic>{'unit': 'kg'},
      'deviceId': 'd-test0001',
      'lastCategory': null,
      'lastShelfByCat': <String, dynamic>{},
    }),
  );
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return PersistedExpiryRepository(session: session);
}

void main() {
  setUp(() => setDB(null));

  test('CC-0248 非空分类未指定迁入目标时，直接调用命令也不允许清空归属', () async {
    final repo = await _repo();
    final result = await ExpiryCommands(repo)
        .deleteCategory(categoryId: 'c_snack');
    expect(result.ok, isFalse);
    expect(result.reason, CommandOutcome.reasonInvalidInput);
    expect((await repo.find('a'))!.categoryId, 'c_snack');
    expect((await repo.find('b'))!.categoryId, 'c_snack');
  });

  test('CC-0248 对话经确认卡迁移两件，与页面写入一致，重复确认只写一次', () async {
    final raw = FakeRawStore();
    final repo = await _repo(raw);
    final base = buildDefaultToolServices();
    final services = ToolServices(
      ledger: base.ledger,
      expiry: repo,
      todo: base.todo,
      weight: base.weight,
      kit: base.kit,
    );
    final executor = ToolExecutor(
      registry: InMemoryToolRegistry(const [ExpiryCategoryDeleteTool()]),
      ledger: ExecutionLedger(),
    );
    Future<ToolResult> run(Map<String, Object> args, [String? confirmation]) =>
        executor.execute(
          ToolInvocation(
            toolId: 'expiry.category.delete',
            args: args,
            ctx: ToolContext(services: services, confirmationId: confirmation),
            scope: ExecutionScope.message('delete-snack'),
          ),
        );
    final ask = await run({'name': '零食'});
    expect(ask.status, ToolStatus.needsInput);
    final card = await run({'name': '零食', 'moveTo': '食品'});
    final followUp = card.followUp! as ConfirmFollowUp;
    expect(followUp.scope, contains('2 件物品会迁到「食品」'));
    final pending = executor.confirmations.byId(followUp.confirmationId)!;
    final args = {...pending.args, 'id': pending.targetId!};
    raw.writeLog.clear();
    final result = await run(args, pending.confirmationId);
    expect(result.status, ToolStatus.ok, reason: result.card.failureReason);
    expect(result.data!['movedCount'], 2);
    expect(result.data!['moveToCategoryId'], 'c_food');
    expect((await run(args, pending.confirmationId)).status, ToolStatus.ok);
    expect(raw.writeLog.where((key) => key == StorageKeys.main), hasLength(1));
    final disk = jsonDecode(raw.disk[StorageKeys.main] as String) as Map;
    expect((disk['items'] as List).map((item) => item['cat']), [
      'c_food',
      'c_food',
      'c_food',
    ]);
    expect(
      (disk['categories'] as List).any((c) => c['id'] == 'c_snack'),
      isFalse,
    );
    expect((await repo.find('b'))!.handledAt, isNotNull);
  });

  test('带迁入目标删除：物品改归目标分类、原分类消失', () async {
    final repo = await _repo();
    final outcome = await ExpiryCommands(repo)
        .deleteCategory(categoryId: 'c_snack', moveToCategoryId: 'c_food');
    expect(outcome.ok, isTrue, reason: '删除成功');
    expect(
      (outcome.data! as Map<String, Object>)['clearedCount'],
      2,
      reason: '含已处理件共 2 件迁移',
    );

    expect(
      (await repo.categories()).any((c) => c.id == 'c_snack'),
      isFalse,
      reason: '原分类消失',
    );
    final moved = await repo.find('a');
    expect(moved!.categoryId, 'c_food');
    expect(moved.categoryName, '食品');
    final handled = await repo.find('b');
    expect(handled!.categoryId, 'c_food', reason: '已处理件同样迁移');
    expect(handled.handledAt, isNotNull, reason: '已处理位不被动');
    expect(
      (await repo.list(includeHandled: true)).length,
      3,
      reason: '物品一件都不删',
    );
  });

  test('迁入目标不存在 → not_found 且零写入', () async {
    final repo = await _repo();
    final outcome = await ExpiryCommands(repo)
        .deleteCategory(categoryId: 'c_snack', moveToCategoryId: 'c_missing');
    expect(outcome.ok, isFalse);
    expect(outcome.reason, CommandOutcome.reasonNotFound);
    expect((await repo.find('a'))!.categoryId, 'c_snack', reason: '一条物品都不改');
    expect(
      (await repo.categories()).any((c) => c.id == 'c_snack'),
      isTrue,
      reason: '分类也还在',
    );
  });

  test('CC-0059 提交失败保留原分类和两件物品，重试后一起迁入', () async {
    final raw = FakeRawStore();
    final repo = await _repo(raw);
    final original = raw.disk[StorageKeys.main];
    final handledAt = (await repo.find('b'))!.handledAt;
    expect(handledAt, isNotNull);
    Future<CommandOutcome> delete() =>
        ExpiryCommands(repo)
            .deleteCategory(categoryId: 'c_snack', moveToCategoryId: 'c_food');

    raw.failWriteKeys.add(StorageKeys.main);
    await expectLater(delete(), throwsA(isA<ToolWriteException>()));
    expect(raw.disk[StorageKeys.main], original);
    expect((await repo.categories()).any((c) => c.id == 'c_snack'), isTrue);
    for (final id in ['a', 'b']) {
      expect((await repo.find(id))!.categoryId, 'c_snack');
    }

    raw.failWriteKeys.clear();
    expect((await delete()).ok, isTrue);
    expect((await repo.categories()).any((c) => c.id == 'c_snack'), isFalse);
    for (final id in ['a', 'b']) {
      expect((await repo.find(id))!.categoryId, 'c_food');
    }
    expect((await repo.find('b'))!.handledAt, handledAt);
  });

  test('迁入目标 = 被删分类 → invalid_input 且零写入', () async {
    final repo = await _repo();
    final outcome = await ExpiryCommands(repo)
        .deleteCategory(categoryId: 'c_snack', moveToCategoryId: 'c_snack');
    expect(outcome.ok, isFalse);
    expect(outcome.reason, CommandOutcome.reasonInvalidInput);
    expect((await repo.find('a'))!.categoryId, 'c_snack');
  });

  test('默认分类先挡：抛 ToolWriteException，任何物品都未改动', () async {
    final repo = await _repo();
    await expectLater(
      ExpiryCommands(repo)
          .deleteCategory(categoryId: 'c_food', moveToCategoryId: 'c_med'),
      throwsA(isA<ToolWriteException>()),
    );
    expect(
      (await repo.find('c'))!.categoryId,
      'c_food',
      reason: '默认分类的删除挡在任何写入之前',
    );
  });
}
