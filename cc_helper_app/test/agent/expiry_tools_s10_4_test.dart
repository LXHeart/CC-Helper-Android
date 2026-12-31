// ============================================================================
// test/agent/expiry_tools_s10_4_test.dart —— 批 10 S10-4 工具侧回归
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-4
//
// 【覆盖】
//   · **B01-1**：expiry.update 改期 → 清 ackAt / handledAt（提醒重走）；
//     只改名称 → 状态保留；
//   · **B01-2**：openLifeUnit 收敛 m/d（schema enum + 存量 'y' 按月解释）；
//   · **B01-3**：add/update §6.4 校验（生产 / 开封日期晚于今天 → 追问不
//     落库）；update 不落「半组」（TOOL-AC-07 追问缺失项）；
//   · **B01-3**：到期日年份 >9999 → invalid（`expiry_rules.statusOf` 与
//     工具层 `guardedStatusOf` 同源，两条路径都必须判 invalid）；
//   · **B05-1 配套（S10-5）**：候选行 payload 带 `originToolId` /
//     `originArgs`，按原工具重放命中正确目标（删除类自然落确认门）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/expiry_rules.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/expiry_tools.dart';
import 'package:flutter_test/flutter_test.dart';

/// 固定「今天」，避免用例依赖真实时钟。
const String kToday = '2026-11-28';

ToolContext _context(ToolServices services) {
  return ToolContext(services: services, today: kToday);
}

/// 追问结果断言助手（needsInput 必有 followUp，前提由调用点断言保证）。
MissingFieldFollowUp _askOf(ToolResult result) {
  return result.followUp! as MissingFieldFollowUp;
}

/// 生产组物品（到期日 = prod + N 天）。
ExpiryRecord _prodRecord({
  String ackAt = '',
  String handledAt = '',
  String prod = '2026-01-01',
  int shelf = 30,
}) {
  return ExpiryRecord(
    id: 'E1',
    name: '牛奶',
    categoryId: 'c_food',
    categoryName: '食品',
    productionDate: prod,
    shelfLifeValue: shelf,
    shelfLifeUnit: 'd',
    ackAt: ackAt.isEmpty ? null : ackAt,
    handledAt: handledAt.isEmpty ? null : handledAt,
  );
}

/// 造两条同名物品（触发多候选卡）。
Future<ToolServices> _seedTwoMilk() async {
  final services = buildDefaultToolServices();
  await services.expiry.add(
    const ExpiryRecord(
      id: '',
      name: '牛奶',
      categoryId: 'c_food',
      categoryName: '食品',
      directExpiryDate: '2026-12-30',
    ),
  );
  await services.expiry.add(
    const ExpiryRecord(
      id: '',
      name: '牛奶',
      categoryId: 'c_food',
      categoryName: '食品',
      directExpiryDate: '2027-01-15',
    ),
  );
  return services;
}

void main() {
  group('B01-1 · expiry.update 改期清空提醒状态（PRD §7.4）', () {
    test('改了到期日 → ackAt / handledAt 清空，并给重走披露行', () async {
      final services = buildDefaultToolServices();
      await services.expiry.add(
        _prodRecord(ackAt: '2026-11-20', handledAt: '2026-11-21'),
      );

      final result = await const ExpiryUpdateTool().execute(<String, Object>{
        'id': 'E1',
        'productionDate': '2026-02-01',
      }, _context(services));

      expect(result.status, ToolStatus.ok);
      final saved = await services.expiry.find('E1');
      expect(saved!.productionDate, '2026-02-01');
      expect(saved.ackAt, isNull, reason: '改期后旧「先别提醒」不得吞提醒');
      expect(saved.handledAt, isNull, reason: '改期后旧「已处理」不得吞提醒');
      expect(
        result.card.disclosures.any((d) => d.text.contains('提醒会重新走')),
        isTrue,
        reason: '状态被重置要如实披露',
      );
    });

    test('只改名称（到期日不变）→ ackAt / handledAt 原样保留', () async {
      final services = buildDefaultToolServices();
      await services.expiry.add(
        _prodRecord(ackAt: '2026-11-20', handledAt: '2026-11-21'),
      );

      final result = await const ExpiryUpdateTool().execute(<String, Object>{
        'id': 'E1',
        'name': '纯牛奶',
      }, _context(services));

      expect(result.status, ToolStatus.ok);
      final saved = await services.expiry.find('E1');
      expect(saved!.name, '纯牛奶');
      expect(saved.ackAt, '2026-11-20', reason: '到期日没变不重置');
      expect(saved.handledAt, '2026-11-21');
    });
  });

  test('CC-0241 直接到期日不能掩盖填错的开封日', () async {
    final services = buildDefaultToolServices();
    const tool = ExpiryAddTool();
    final args = <String, Object>{
      'name': '牛奶', 'openDate': '2026-02-30', 'directExpiryDate': '2026-12-10',
    };
    final result = await tool.execute(args, _context(services));
    expect(result.status, ToolStatus.needsInput);
    expect((result.followUp as MissingFieldFollowUp).field, 'openDate');
    expect(await services.expiry.list(), isEmpty);
    final saved = await tool.execute({...args, 'openDate': '2026-11-21', 'openLifeValue': 3}, _context(services));
    expect(saved.status, ToolStatus.ok);
    final item = (await services.expiry.list()).single;
    expect(item.openDate, '2026-11-21');
    expect(item.openLifeValue, 3);
    expect(item.directExpiryDate, '2026-12-10');
  });

  group('B01-2 · 开封后期限单位收敛 m/d（PRD §7.1）', () {
    test('schema openLifeUnit enum 只含 m / d', () {
      final schema = const ExpiryAddTool().jsonSchema;
      final properties = schema['properties']! as Map<String, Object>;
      final openUnit = properties['openLifeUnit']! as Map<String, Object>;
      final enums = openUnit['enum']! as List<Object>;
      expect(enums, <String>['m', 'd'], reason: '不再提供「年」（B01-2）');
      // 保质期单位不受此收敛约束（展示与引擎两侧对「年」一致）。
      final shelfUnit = properties['shelfLifeUnit']! as Map<String, Object>;
      expect(shelfUnit['enum']! as List<Object>, <String>['y', 'm', 'd']);
    });

    test('add 传入 openLifeUnit y → 按存量容错口径存成 m（按月解释）', () async {
      final services = buildDefaultToolServices();

      final result = await const ExpiryAddTool().execute(<String, Object>{
        'name': '面膜',
        'openDate': '2026-11-01',
        'openLifeValue': 6,
        'openLifeUnit': 'y',
      }, _context(services));

      expect(result.status, ToolStatus.ok);
      final items = await services.expiry.list();
      expect(items, hasLength(1));
      expect(items.first.openLifeUnit, 'm', reason: '引擎口径按月，展示不得再按年');
      expect(items.first.openLifeValue, 6);
    });
  });

  group('B01-3 · §6.4 校验：未来日期追问不落库；update 不落半组', () {
    test('add 生产日期晚于今天 → 追问，不落库', () async {
      final services = buildDefaultToolServices();

      final result = await const ExpiryAddTool().execute(<String, Object>{
        'name': '酸奶',
        'productionDate': '2026-12-06',
        'shelfLifeValue': 7,
        'shelfLifeUnit': 'd',
      }, _context(services));

      expect(result.status, ToolStatus.needsInput);
      final followUp = _askOf(result);
      expect(followUp.field, 'productionDate');
      expect(followUp.question, contains('2026-12-06'));
      expect(await services.expiry.list(), isEmpty, reason: '追问不落库');
    });

    test('add 开封日期晚于今天 → 追问，不落库', () async {
      final services = buildDefaultToolServices();

      final result = await const ExpiryAddTool().execute(<String, Object>{
        'name': '酸奶',
        'openDate': '2027-01-01',
        'openLifeValue': 6,
        'openLifeUnit': 'm',
      }, _context(services));

      expect(result.status, ToolStatus.needsInput);
      final followUp = _askOf(result);
      expect(followUp.field, 'openDate');
      expect(await services.expiry.list(), isEmpty);
    });

    test('add 过去的生产 / 开封日期 → 正常落库（不误伤）', () async {
      final services = buildDefaultToolServices();

      final result = await const ExpiryAddTool().execute(<String, Object>{
        'name': '酸奶',
        'productionDate': '2026-01-01',
        'shelfLifeValue': 7,
        'shelfLifeUnit': 'd',
      }, _context(services));

      expect(result.status, ToolStatus.ok);
      expect(await services.expiry.list(), hasLength(1));
    });

    test('update 只给生产日期（原物品无保质期）→ 按 TOOL-AC-07 追问期限，不改库', () async {
      final services = buildDefaultToolServices();
      await services.expiry.add(
        const ExpiryRecord(
          id: '',
          name: '药',
          categoryId: 'c_other',
          categoryName: '其他',
          directExpiryDate: '2027-03-01',
        ),
      );

      final result = await const ExpiryUpdateTool().execute(<String, Object>{
        'id': '',
        'keyword': '药',
        'productionDate': '2026-01-01',
      }, _context(services));

      expect(result.status, ToolStatus.needsInput);
      final followUp = _askOf(result);
      expect(followUp.field, 'shelfLifeValue', reason: '半组要追问缺失项');
      final saved = await services.expiry.find(
        (await services.expiry.list()).first.id,
      );
      expect(saved!.directExpiryDate, '2027-03-01', reason: '追问前不改库');
      expect(saved.productionDate, isNull);
    });

    test('update 补齐生产日期 + 保质期 → 正常落库', () async {
      final services = buildDefaultToolServices();
      await services.expiry.add(
        const ExpiryRecord(
          id: '',
          name: '药',
          categoryId: 'c_other',
          categoryName: '其他',
          directExpiryDate: '2027-03-01',
        ),
      );

      final result = await const ExpiryUpdateTool().execute(<String, Object>{
        'keyword': '药',
        'productionDate': '2026-01-01',
        'shelfLifeValue': 30,
        'shelfLifeUnit': 'd',
      }, _context(services));

      expect(result.status, ToolStatus.ok);
      final saved = await services.expiry.find(
        (await services.expiry.list()).first.id,
      );
      expect(saved!.productionDate, '2026-01-01');
      expect(saved.shelfLifeValue, 30);
    });

    test('update 生产日期晚于今天 → 追问，不改库', () async {
      final services = buildDefaultToolServices();
      await services.expiry.add(_prodRecord());

      final result = await const ExpiryUpdateTool().execute(<String, Object>{
        'id': 'E1',
        'productionDate': '2027-06-01',
      }, _context(services));

      expect(result.status, ToolStatus.needsInput);
      final saved = await services.expiry.find('E1');
      expect(saved!.productionDate, '2026-01-01', reason: '追问不改库');
    });
  });

  group('B01-3 · 到期日年份 >9999 → invalid（判据同源）', () {
    test('9999 年保质期 → 派生年份超界：statusOf 与 guardedStatusOf 同为 invalid', () {
      // 生产日期 + 9999 年 → 派生到期日 5 位数年份（12025-01-01）。
      final longLife = _prodRecord(shelf: 9999).copyWith(shelfLifeUnit: 'y');
      final today = DateTime(2026, 11, 28);

      // ⚠️ 判据已下沉到 `expiry_rules.statusOf`（列表 / 统计 / 详情同源），
      //   工具层 `guardedStatusOf` 与之同值 —— 两条路径都给「日期无效」，
      //   不再出现「统计显示时间充足、提醒层落 invalid」的两套口径。
      expect(
        expiryStatusLabel(statusOf(longLife, today, 7)),
        '日期无效',
        reason: '派生层（列表 / 统计）同源判据',
      );
      expect(
        expiryStatusLabel(guardedStatusOf(longLife, today, 7)),
        '日期无效',
        reason: '工具层 / 详情同源判据（agent-tools §3）',
      );
    });

    test('9999-12-31 直填到期日（年份不超界）→ 不判 invalid', () {
      const record = ExpiryRecord(
        id: 'E2',
        name: '药',
        categoryId: 'c_other',
        categoryName: '其他',
        directExpiryDate: '9999-12-31',
      );
      expect(
        guardedStatusOf(record, DateTime(2026, 11, 28), 7),
        isNot(ExpiryStatus.invalid),
      );
    });
  });

  group('B05-1 配套（S10-5）· 候选卡 payload 携带发起工具与原始参数', () {
    test(
      'update 候选行 payload 带 originToolId / originArgs（去 id / keyword）',
      () async {
        final services = await _seedTwoMilk();

        final result = await const ExpiryUpdateTool().execute(<String, Object>{
          'keyword': '牛奶',
          'name': '鲜奶',
          'productionDate': '2026-01-01',
          'shelfLifeValue': 30,
          'shelfLifeUnit': 'd',
        }, _context(services));

        expect(result.status, ToolStatus.candidates);
        final rows = result.card.rows;
        expect(rows, hasLength(2));
        for (final row in rows) {
          expect(row.payload['originToolId'], 'expiry.update');
          final originArgs = row.payload['originArgs']! as Map<String, Object>;
          expect(
            originArgs.containsKey('keyword'),
            isFalse,
            reason: '目标定位字段不进 originArgs（避免重放再走歧义阶梯）',
          );
          expect(originArgs.containsKey('id'), isFalse);
          // ⚠️ expiry.update 的 name 是数据字段（新名称）→ 保留，重放改名。
          expect(originArgs['name'], '鲜奶');
          expect(originArgs['productionDate'], '2026-01-01');
        }
      },
    );

    test('按 originToolId + originArgs + 选中 id 重放 → 命中正确工具与目标', () async {
      final services = await _seedTwoMilk();
      final result = await const ExpiryUpdateTool().execute(<String, Object>{
        'keyword': '牛奶',
        'name': '鲜奶',
      }, _context(services));
      final rows = result.card.rows;
      final picked = rows[1].payload;

      // ⚠️ 模拟 S10-5 控制器重放：originToolId + {…originArgs, id}。
      final originArgs = Map<String, Object>.from(
        picked['originArgs']! as Map<String, Object>,
      );
      final pickedId = picked['id']! as String;
      final replayTool = const ExpiryTools().specs().firstWhere(
        (spec) => spec.id == picked['originToolId'],
      );
      final replay = await replayTool.execute(<String, Object>{
        ...originArgs,
        'id': pickedId,
      }, _context(services));

      expect(replay.status, ToolStatus.ok, reason: '重放命中 expiry.update');
      final items = await services.expiry.list();
      final renamed = items.where((item) => item.name == '鲜奶').toList();
      expect(renamed, hasLength(1), reason: '只改选中的那一件');
      expect(renamed.first.id, pickedId);
      expect(
        items.where((item) => item.name == '牛奶'),
        hasLength(1),
        reason: '另一件不受影响',
      );
    });

    test('delete 候选行 payload 带 originToolId（重放自然落入确认门）', () async {
      final services = await _seedTwoMilk();

      final result = await const ExpiryDeleteTool().execute(<String, Object>{
        'keyword': '牛奶',
      }, _context(services));

      // 多候选先出候选卡（还没到确认门）；payload 已带发起工具 id。
      expect(result.status, ToolStatus.candidates);
      for (final row in result.card.rows) {
        expect(row.payload['originToolId'], 'expiry.delete');
        final originArgs = row.payload['originArgs']! as Map<String, Object>;
        expect(originArgs.containsKey('keyword'), isFalse);
        expect(originArgs, isEmpty, reason: 'delete 无数据字段');
      }
    });
  });
}
