// CC-0248 非空分类先指定迁入目标，再确认删除，失败时保留原归属。
import 'package:cc_helper_app/agent/commands/command_outcome.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/expiry_tools.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

/// 固定「今天」，避免用例依赖真实时钟。
const String _kToday = '2026-11-28';

ToolContext _context(ToolServices services, {String? confirmationId}) {
  return ToolContext(
    services: services,
    today: _kToday,
    confirmationId: confirmationId,
  );
}

Future<ToolResult> _confirm(ToolServices services, String name) async {
  const tool = ExpiryCategoryDeleteTool();
  final args = <String, Object>{'name': name, 'moveTo': '食品'};
  final pending = await tool.execute(args, _context(services));
  expect(pending.status, ToolStatus.confirmPending);
  return tool.execute(
    {...args, 'id': pending.data!['id']!},
    _context(
      services,
      confirmationId: (pending.followUp! as ConfirmFollowUp).confirmationId,
    ),
  );
}

/// 在内存仓储里建分类 + 物品（默认三分类之外新增目标分类；返回服务包）。
Future<ToolServices> _seed({
  required String categoryName,
  required int itemCount,
  bool markLastHandled = false,
  bool markFirstAcked = false,
}) async {
  final services = buildDefaultToolServices();
  final category = await services.expiry.addCategory(categoryName);
  for (var i = 0; i < itemCount; i++) {
    final isLast = i == itemCount - 1;
    await services.expiry.add(
      ExpiryRecord(
        id: '',
        name: '物品$i',
        categoryId: category.id,
        categoryName: category.name,
        directExpiryDate: '2030-01-01',
        ackAt: markFirstAcked && i == 0 ? '2026-11-20' : null,
        handledAt: markLastHandled && isLast ? '2026-11-21' : null,
      ),
    );
  }
  return services;
}

/// 中途失败仓储：第 `failOn` 次 update 抛 ToolWriteException（其余照常）。
/// 适配器在写入已生效后才抛错：验证快照必须在写入前登记。
class _MutateThenThrowRepo extends InMemoryExpiryRepository {
  _MutateThenThrowRepo({required super.items, required super.categories});
  bool _thrown = false;

  @override
  Future<ExpiryRecord> update(ExpiryRecord record) async {
    final updated = await super.update(record);
    if (!_thrown && record.categoryId == 'c_food') {
      _thrown = true;
      throw const ToolWriteException('写入后抛错（测试注入）');
    }
    return updated;
  }
}

/// removeCategory 已经删掉分类却返回 false，模拟删除侧部分失败。
class _RemoveAfterMutationFailureRepo extends InMemoryExpiryRepository {
  _RemoveAfterMutationFailureRepo({required super.items, required super.categories});

  @override
  Future<bool> removeCategory(String id) async {
    await super.removeCategory(id);
    return false;
  }

  @override
  Future<ExpiryRecord> update(ExpiryRecord record) async {
    if (record.categoryId != 'c_food') {
      throw const ToolWriteException('回滚失败（测试注入）');
    }
    return super.update(record);
  }
}

/// 原子命令成功但故意不带 clearedCount，确认工具不以扫描预估数冒充实际数。
class _AtomicWithoutCountRepo extends InMemoryExpiryRepository
    implements AtomicExpiryRepository {
  _AtomicWithoutCountRepo({required super.items, required super.categories});

  @override
  Future<CommandOutcome> deleteCategoryAtomic(
    String categoryId, {
    String? moveToCategoryId,
    String? expectedScope,
  }) async => CommandOutcome.okOf(<String, Object>{});
}

class _FailOnNthUpdateRepo extends InMemoryExpiryRepository {
  /// 构造（继承种子物品 / 分类）。
  _FailOnNthUpdateRepo({required this.failOn, super.items, super.categories});

  /// 第几次 update 失败（1 起）。
  final int failOn;

  int _calls = 0;
  int _moveWrites = 0;
  int _rollbackWrites = 0;
  String? _failedRecordId;

  /// 分别观察迁移轮次与补偿回滚，避免把两类写入混为一谈。
  int get moveWrites => _moveWrites;
  int get rollbackWrites => _rollbackWrites;

  @override
  Future<ExpiryRecord> update(ExpiryRecord record) async {
    _calls += 1;
    if (record.categoryId == 'c_food') {
      _moveWrites += 1;
    } else if (record.id != _failedRecordId) {
      _rollbackWrites += 1;
    }
    if (_calls == failOn) {
      _failedRecordId = record.id;
      throw const ToolWriteException('模拟第 2 件迁移失败（测试注入）');
    }
    if (record.categoryId != 'c_food' && record.id == _failedRecordId) {
      // 失败注入发生在写入前，该记录没有成功迁移，不应被计入回滚写入。
      return super.update(record);
    }
    return super.update(record);
  }
}

void main() {
  tearDown(() {
    // ⚠️ `core.getDB()` 是模块级状态 → 用例间重置（persisted_data_test 同纪律）。
    setDB(null);
  });

  group('expiry.category.delete · CC-0248', () {
    test('CC-0248 没选目标、选自己、选不存在的分类均追问，旧确认卡也不能直接删', () async {
      final services = await _seed(categoryName: '零食', itemCount: 2);
      const tool = ExpiryCategoryDeleteTool();
      for (final destination in [null, '零食', '不存在']) {
        final result = await tool.execute({
          'name': '零食',
          'moveTo': ?destination,
        }, _context(services));
        expect(result.status, ToolStatus.needsInput);
        expect((result.followUp as MissingFieldFollowUp).field, 'moveTo');
        expect(result.card.summary, contains('2 件'));
      }
      final old = await tool.execute({
        'name': '零食',
      }, _context(services, confirmationId: 'expiry.category.delete:C1'));
      expect(old.status, ToolStatus.failed);
      expect(
        (await services.expiry.list()).every((r) => r.categoryName == '零食'),
        isTrue,
      );
    });

    test('CC-0248 同名替换迁入分类或变更物品后，原确认卡失效', () async {
      final services = await _seed(categoryName: '零食', itemCount: 2);
      final repo = services.expiry;
      final before = await repo.addCategory('点心');
      const tool = ExpiryCategoryDeleteTool();
      final args = <String, Object>{'name': '零食', 'moveTo': '点心'};
      for (final replace in [true, false]) {
        final pending = await tool.execute(args, _context(services));
        if (replace) {
          expect(await repo.removeCategory(before.id), isTrue);
          await repo.addCategory('点心');
        } else {
          await repo.remove((await repo.list()).first.id);
        }
        final result = await tool.execute(
          args,
          _context(
            services,
            confirmationId:
                (pending.followUp as ConfirmFollowUp).confirmationId,
          ),
        );
        expect(result.status, ToolStatus.failed);
        expect(result.card.summary, '确认已失效');
        expect(
          (await repo.list()).every((r) => r.categoryName == '零食'),
          isTrue,
        );
      }
    });

    test('⓪ 无确认单 → confirmPending（数据零改动，披露文案如实含数量）', () async {
      final services = await _seed(categoryName: '零食', itemCount: 2);

      final result = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '零食', 'moveTo': '食品'},
        _context(services),
      );

      // 门先挡：状态与确认单。
      expect(result.status, ToolStatus.confirmPending);
      expect(result.followUp, isA<ConfirmFollowUp>());
      final followUp = result.followUp! as ConfirmFollowUp;
      expect(followUp.confirmationId, isNotEmpty);
      expect(followUp.question, '要删除分类「零食」吗？');
      expect(followUp.scope, '分类下的 2 件物品会迁到「食品」，物品本身不删除。');
      // 数据零改动：分类在、物品原样（未迁移）。
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.name == '零食',
        ),
        isTrue,
      );
      final items = await services.expiry.list(includeHandled: true);
      expect(items, hasLength(2));
      for (final item in items) {
        expect(item.categoryId, isNotEmpty, reason: '确认门前不迁移');
      }
    });

    test('⓪b 空分类的确认文案如实说明「没有物品」', () async {
      final services = await _seed(categoryName: '文具', itemCount: 0);

      final result = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '文具'},
        _context(services),
      );

      expect(result.status, ToolStatus.confirmPending);
      expect((result.followUp! as ConfirmFollowUp).scope, '分类下没有物品，将直接删除分类。');
    });

    test('⓪c 带确认单重入 → 执行删除（确认单即凭证，无需其他参数）', () async {
      final services = await _seed(categoryName: '零食', itemCount: 1);
      final pending = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '零食', 'moveTo': '食品'},
        _context(services),
      );
      expect(pending.status, ToolStatus.confirmPending);

      final result = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '零食', 'moveTo': '食品'},
        _context(
          services,
          confirmationId: (pending.followUp! as ConfirmFollowUp).confirmationId,
        ),
      );

      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, '已删除分类 · 零食');
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.name == '零食',
        ),
        isFalse,
      );
    });

    test('① 默认分类 → 前置拒绝「默认分类不可删除」，物品不被迁移', () async {
      // 挂一份形状与生产一致的 L1 库：c_food 是默认分类（def: true）。
      // ⚠️ 内存仓储的种子分类恰好就是 c_food/食品（id 对齐 → 判据可命中）。
      setDB(<String, dynamic>{
        'categories': <dynamic>[
          <String, dynamic>{
            'id': 'c_food',
            'name': '食品',
            'def': true,
            'order': 1,
          },
          <String, dynamic>{'id': 'C1', 'name': '玩具', 'def': false, 'order': 2},
        ],
        'items': <dynamic>[
          <String, dynamic>{'id': 'E_food', 'cat': 'c_food'},
        ],
      });
      final services = buildDefaultToolServices();
      await services.expiry.add(
        const ExpiryRecord(
          id: 'E1',
          name: '牛奶',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: '2030-01-01',
        ),
      );

      final result = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '食品'},
        _context(services),
      );

      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, '默认分类不可删除');
      // 与 UI 同源口径：分类还在、物品没有被迁移（失败的操作不改数据）。
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.id == 'c_food',
        ),
        isTrue,
      );
      final after = await services.expiry.find('E1');
      expect(after!.categoryId, 'c_food', reason: '挡板在迁移之前 → 物品原样');
    });

    test('①b 非默认分类在同判据下不误挡（判据只拦 def）', () async {
      setDB(<String, dynamic>{
        'categories': <dynamic>[
          <String, dynamic>{
            'id': 'c_food',
            'name': '食品',
            'def': true,
            'order': 1,
          },
          <String, dynamic>{'id': 'C1', 'name': '玩具', 'def': false, 'order': 2},
        ],
        'items': <dynamic>[],
      });
      // 内存仓储建一个与 L1 库同 id 的非默认分类（C1/玩具）。
      final services = ToolServices(
        ledger: InMemoryLedgerRepository(),
        expiry: InMemoryExpiryRepository(
          categories: <ExpiryCategory>[
            const ExpiryCategory(id: 'C1', name: '玩具'),
          ],
        ),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );

      final result = await _confirm(services, '玩具');

      expect(result.status, ToolStatus.ok, reason: 'def:false → 非默认，不误挡');
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.id == 'C1',
        ),
        isFalse,
      );
    });

    test('② 空分类 → 确认后直接删，无披露行', () async {
      final services = await _seed(categoryName: '文具', itemCount: 0);

      final result = await _confirm(services, '文具');

      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, '已删除分类 · 文具');
      expect(result.card.disclosures, isEmpty, reason: '空分类无迁移披露');
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.name == '文具',
        ),
        isFalse,
      );
    });

    test('③ 非空分类 → 确认后迁移（含已处理 / 先别提醒，物品保留）后删 + 披露数量', () async {
      final services = await _seed(
        categoryName: '零食',
        itemCount: 3,
        markFirstAcked: true,
        markLastHandled: true,
      );
      final before = await services.expiry.list(includeHandled: true);
      expect(before, hasLength(3));

      final result = await _confirm(services, '零食');

      expect(result.status, ToolStatus.ok);
      // 披露行：数量如实（3 件）。
      expect(
        result.card.disclosures.any((d) => d.text == '3 件物品已迁到「食品」'),
        isTrue,
      );
      // 分类已删。
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.name == '零食',
        ),
        isFalse,
      );
      // 物品全部保留、迁到「食品」（含已处理 / 先别提醒——不丢不藏）。
      final after = await services.expiry.list(includeHandled: true);
      expect(after, hasLength(3));
      for (final item in after) {
        expect(item.categoryId, 'c_food');
        expect(item.categoryName, '食品');
      }
      // 「已处理 / 先别提醒」状态不被迁移动作误清。
      final handled = after.firstWhere((ExpiryRecord r) => r.name == '物品2');
      expect(handled.handledAt, isNotNull);
      final acked = after.firstWhere((ExpiryRecord r) => r.name == '物品0');
      expect(acked.ackAt, isNotNull);
    });

    test('④ 中途迁移失败 → 如实抛错（不假报成功），分类仍在、物品归原样', () async {
      final seeded = await _seed(categoryName: '图书', itemCount: 3);
      final target = (await seeded.expiry.categories()).firstWhere(
        (ExpiryCategory c) => c.name == '图书',
      );
      final failingRepo = _FailOnNthUpdateRepo(
        failOn: 2,
        items: await seeded.expiry.list(includeHandled: true),
        categories: await seeded.expiry.categories(),
      );
      final services = ToolServices(
        ledger: seeded.ledger,
        expiry: failingRepo,
        todo: seeded.todo,
        weight: seeded.weight,
        kit: seeded.kit,
      );

      // 工具返回失败卡：AD-041③ 单一提交边界 → 失败即如实失败，**不得**再出现
      // 「已将 N 件物品改为未分类，但后续写入失败」这类部分成功文案。
      final result = await _confirm(services, '图书');
      expect(result.status, ToolStatus.failed);
      final reason = result.card.failureReason!;
      expect(reason.contains('已将'), isFalse, reason: '不得披露部分成功');
      expect(reason.contains('改为未分类'), isFalse, reason: '不得披露部分成功');
      expect(reason.contains('后续写入失败'), isFalse, reason: '不得披露部分成功');
      expect(reason, '分类删除失败，已回滚本次改动。');

      // 补偿分支已恢复快照：分类还在（没删）、物品**全部**回到原分类。
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.name == '图书',
        ),
        isTrue,
      );
      final items = await services.expiry.list(includeHandled: true);
      expect(items, hasLength(3));
      expect(
        items.where((ExpiryRecord r) => r.categoryId.isEmpty),
        isEmpty,
        reason: '补偿分支回滚后不留部分迁移',
      );
      expect(
        items.where((ExpiryRecord r) => r.categoryId == target.id),
        hasLength(3),
        reason: '三件物品都回到原分类',
      );
      // F-06：失败即停——迁移尝试恰好 2 次（第 1 件成功、第 2 件抛错），
      // 且补偿回滚恰好写回 1 次；回滚不计入迁移轮次。
      expect(failingRepo.moveWrites, 2, reason: '失败即停，无第二轮迁移');
      expect(failingRepo.rollbackWrites, 1, reason: '仅回滚已成功迁移的第 1 件');
    });

    test('④b 兼容分支：写入生效后抛错仍恢复物品；删除侧部分失败如实报告未完整回滚', () async {
      final seeded = await _seed(categoryName: '照片', itemCount: 2);
      final repo = _MutateThenThrowRepo(
        items: await seeded.expiry.list(includeHandled: true),
        categories: await seeded.expiry.categories(),
      );
      final services = ToolServices(
        ledger: seeded.ledger,
        expiry: repo,
        todo: seeded.todo,
        weight: seeded.weight,
        kit: seeded.kit,
      );
      final result = await _confirm(services, '照片');
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, '分类删除失败，已回滚本次改动。');
      expect((await repo.categories()).any((c) => c.name == '照片'), isTrue);
      expect((await repo.list(includeHandled: true)).every((r) => r.categoryId.isNotEmpty), isTrue);

      final seededRemove = await _seed(categoryName: '归档', itemCount: 1);
      final removeRepo = _RemoveAfterMutationFailureRepo(
        items: await seededRemove.expiry.list(includeHandled: true),
        categories: await seededRemove.expiry.categories(),
      );
      final removeServices = ToolServices(
        ledger: seededRemove.ledger,
        expiry: removeRepo,
        todo: seededRemove.todo,
        weight: seededRemove.weight,
        kit: seededRemove.kit,
      );
      final removeResult = await _confirm(removeServices, '归档');
      expect(removeResult.status, ToolStatus.failed);
      expect(removeResult.card.failureReason, '分类删除失败，回滚未完整完成，请检查数据。');
      // removeCategory 已发生不可逆的部分变更；文案必须如实反映限制，不能宣称已回滚。
      expect((await removeRepo.categories()).any((c) => c.name == '归档'), isFalse);
      expect((await removeRepo.list(includeHandled: true)).single.categoryId, 'c_food');
    });

    test('④c 缺少 clearedCount 时不披露确认前预估件数', () async {
      final seeded = await _seed(categoryName: '无数量', itemCount: 3);
      final repo = _AtomicWithoutCountRepo(
        items: await seeded.expiry.list(includeHandled: true),
        categories: await seeded.expiry.categories(),
      );
      final services = ToolServices(
        ledger: seeded.ledger,
        expiry: repo,
        todo: seeded.todo,
        weight: seeded.weight,
        kit: seeded.kit,
      );
      final result = await _confirm(services, '无数量');
      expect(result.status, ToolStatus.ok);
      expect(result.card.disclosures, isEmpty);
      final rendered = result.card.disclosures.map((d) => d.text).join(' ');
      expect(rendered.contains('3'), isFalse);
      expect(rendered.contains('实际'), isFalse);
    });

    test('②b 工具 description 已对齐新编排（确认门 + 迁入分类，不再写「拒绝删除并报数量」）', () {
      final description = const ExpiryCategoryDeleteTool().description;
      expect(description.contains('确认'), isTrue, reason: 'AD-007：描述明示必经确认');
      expect(description.contains('默认分类不可删除'), isTrue);
      expect(description.contains('迁入分类'), isTrue);
      expect(description.contains('拒绝删除并报数量'), isFalse);
    });

    test('②c schema 不暴露 confirmed 参数（D-B8-04：模型无可自填确认位）', () {
      final props =
          const ExpiryCategoryDeleteTool().jsonSchema['properties']!
              as Map<String, Object?>;
      expect(props.containsKey('confirmed'), isFalse);
      expect(props.containsKey('name'), isTrue);
    });
  });
}
