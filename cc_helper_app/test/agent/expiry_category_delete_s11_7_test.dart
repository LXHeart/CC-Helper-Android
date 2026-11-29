// ============================================================================
// test/agent/expiry_category_delete_s11_7_test.dart —— expiry.category.delete
// 对齐 AD-037 UI 编排（S11-7 · AD-039②）
// ----------------------------------------------------------------------------
// 依据：docs/android/history/decisions.md AD-039②（修订旧口径「有物品拒绝
//       删除并报数量」）；编排参照 lib/data_center/module_list_page.dart
//       `_delete`（默认先挡 → 置空物品（物品保留）→ 删分类）。
//
// 【覆盖】
//   ⓪ 确认门（AD-007 / D-B8-04 / 正确性审 F-01）：无确认单 → confirmPending
//     + 数据零改动 + 披露文案如实（数量/空类两态）；带确认单重入 → 执行；
//   ① 默认分类 → 前置拒绝「默认分类不可删除」（挡在确认门与置空之前，物品不动；
//     判据用结构化 def 字段，不再匹配中文 reason 串）；
//   ② 空分类 → 确认后直接删（无披露行）；
//   ③ 非空分类 → 确认后先置空（含已处理 / 先别提醒，物品保留归「未分类」）再删，
//     结果卡披露「N 件物品已保留，归类改为未分类」；
//   ④ 中途置空失败 → 如实抛错（不假报成功），分类仍在、未置空物品原样
//     （逐条 update 非事务的中间态登记，与 UI 侧注释同口径）。
//
// 【判据同源说明】默认分类判据 = 仓储 removeCategory 用的同一 L1 函数
//   `coreCanDeleteCategory`（读 L1 全局库）；单测里用 `setDB(...)` 挂一份
//   形状一致的库来驱动判据（生产由 StorageService.load 挂真库）。
// ============================================================================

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
class _FailOnNthUpdateRepo extends InMemoryExpiryRepository {
  /// 构造（继承种子物品 / 分类）。
  _FailOnNthUpdateRepo({required this.failOn, super.items, super.categories});

  /// 第几次 update 失败（1 起）。
  final int failOn;

  int _calls = 0;

  /// update 实际被调次数（测试有效性审 F-06：把写放大钉成回归项——
  /// 若置空循环被重复编排（安全审 F-02 残留形态），calls 会翻倍暴露）。
  int get updateCalls => _calls;

  @override
  Future<ExpiryRecord> update(ExpiryRecord record) async {
    _calls += 1;
    if (_calls == failOn) {
      throw const ToolWriteException('模拟第 2 件置空失败（测试注入）');
    }
    return super.update(record);
  }
}

void main() {
  tearDown(() {
    // ⚠️ `core.getDB()` 是模块级状态 → 用例间重置（persisted_data_test 同纪律）。
    setDB(null);
  });

  group('expiry.category.delete · AD-037 UI 编排对齐（AD-039②）', () {
    test('⓪ 无确认单 → confirmPending（数据零改动，披露文案如实含数量）', () async {
      final services = await _seed(categoryName: '零食', itemCount: 2);

      final result = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '零食'},
        _context(services),
      );

      // 门先挡：状态与确认单。
      expect(result.status, ToolStatus.confirmPending);
      expect(result.followUp, isA<ConfirmFollowUp>());
      final followUp = result.followUp! as ConfirmFollowUp;
      expect(followUp.confirmationId, isNotEmpty);
      expect(followUp.question, '要删除分类「零食」吗？');
      expect(followUp.scope, '分类下 2 件物品会保留，归类改为「未分类」。');
      // 数据零改动：分类在、物品原样（未置空）。
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.name == '零食',
        ),
        isTrue,
      );
      final items = await services.expiry.list(includeHandled: true);
      expect(items, hasLength(2));
      for (final item in items) {
        expect(item.categoryId, isNotEmpty, reason: '确认门前不置空');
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
        <String, Object>{'name': '零食'},
        _context(services),
      );
      expect(pending.status, ToolStatus.confirmPending);

      final result = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '零食'},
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

    test('① 默认分类 → 前置拒绝「默认分类不可删除」，物品不被置空', () async {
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
      // 与 UI 同源口径：分类还在、物品没有被置空（失败的操作不改数据）。
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.id == 'c_food',
        ),
        isTrue,
      );
      final after = await services.expiry.find('E1');
      expect(after!.categoryId, 'c_food', reason: '挡板在置空之前 → 物品原样');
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

      final result = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '玩具'},
        _context(services, confirmationId: 'test:C1'),
      );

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

      final result = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '文具'},
        _context(services, confirmationId: 'test:empty'),
      );

      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, '已删除分类 · 文具');
      expect(result.card.disclosures, isEmpty, reason: '空分类无置空披露');
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.name == '文具',
        ),
        isFalse,
      );
    });

    test('③ 非空分类 → 确认后置空（含已处理 / 先别提醒，物品保留）后删 + 披露数量', () async {
      final services = await _seed(
        categoryName: '零食',
        itemCount: 3,
        markFirstAcked: true,
        markLastHandled: true,
      );
      final before = await services.expiry.list(includeHandled: true);
      expect(before, hasLength(3));

      final result = await const ExpiryCategoryDeleteTool().execute(
        <String, Object>{'name': '零食'},
        _context(services, confirmationId: 'test:nonempty'),
      );

      expect(result.status, ToolStatus.ok);
      // 披露行：数量如实（3 件）。
      expect(
        result.card.disclosures.any((d) => d.text == '3 件物品已保留，归类改为未分类'),
        isTrue,
      );
      // 分类已删。
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.name == '零食',
        ),
        isFalse,
      );
      // 物品全部保留、归「未分类」（含已处理 / 先别提醒——不丢不藏）。
      final after = await services.expiry.list(includeHandled: true);
      expect(after, hasLength(3));
      for (final item in after) {
        expect(item.categoryId, '', reason: 'cat 置空 = 未分类（UI 同口径）');
        expect(item.categoryName, '未分类');
      }
      // 「已处理 / 先别提醒」状态不被置空动作误清。
      final handled = after.firstWhere((ExpiryRecord r) => r.name == '物品2');
      expect(handled.handledAt, isNotNull);
      final acked = after.firstWhere((ExpiryRecord r) => r.name == '物品0');
      expect(acked.ackAt, isNotNull);
    });

    test('④ 中途置空失败 → 如实抛错（不假报成功），分类仍在、剩余物品原样', () async {
      final seeded = await _seed(categoryName: '图书', itemCount: 3);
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

      // 工具不吞错 → 异常原样抛给执行器（执行器转失败卡，如实报「没写进去」）。
      await expectLater(
        const ExpiryCategoryDeleteTool().execute(<String, Object>{
          'name': '图书',
        }, _context(services, confirmationId: 'test:fail')),
        throwsA(
          isA<ToolWriteException>().having(
            (ToolWriteException e) => e.reason,
            'reason',
            '模拟第 2 件置空失败（测试注入）',
          ),
        ),
      );

      // 中间态如实登记：分类还在（没删）；第 1 件已置空、第 2/3 件未动。
      expect(
        (await services.expiry.categories()).any(
          (ExpiryCategory c) => c.name == '图书',
        ),
        isTrue,
      );
      final items = await services.expiry.list(includeHandled: true);
      expect(items, hasLength(3));
      final cleared = items.where((ExpiryRecord r) => r.categoryId.isEmpty);
      expect(cleared, hasLength(1), reason: '只有置空成功的那件被改');
      expect(
        items.where((ExpiryRecord r) => r.categoryName == '图书'),
        hasLength(2),
        reason: '其余两件原样保留',
      );
      // F-06：失败即停——第 1 件成功、第 2 件抛错后不再继续（calls==2）。
      // 若循环被重复编排（F-02 形态）会变成 3+，写放大在此现形。
      expect(failingRepo.updateCalls, 2, reason: '失败即停，无第二轮置空');
    });

    test('②b 工具 description 已对齐新编排（确认门 + 未分类，不再写「拒绝删除并报数量」）', () {
      final description = const ExpiryCategoryDeleteTool().description;
      expect(description.contains('确认'), isTrue, reason: 'AD-007：描述明示必经确认');
      expect(description.contains('默认分类不可删除'), isTrue);
      expect(description.contains('未分类'), isTrue);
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
