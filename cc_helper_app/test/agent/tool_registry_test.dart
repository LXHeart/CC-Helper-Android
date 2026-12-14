// ============================================================================
// test/agent/tool_registry_test.dart —— 工具注册表（C-6 单一注册源）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §3~§7（工具全表）+ §1（首期范围）
//       + docs/android/architecture/development-plan.md §3 C-6
//       + 批 9 需求稿 §6.4 / §7.4（notes 5 项 / habit 7 项；工程设计 §2.6）
//
// 【覆盖】
//   · 全量注册 77 项（expiry 11 / ledger 6 / ledger-budget 8 / todo 7 /
//     weight 6 / kit 8 / notes 6 / habit 9 / alarm 1 / schedule 5 /
//     sleep 5 / scheduled_task 5 = **77**；= PA-0D 后 71 + PA-0D-gap Q4 的 1 项
//     + PA-2B 步骤 7 的定时任务 5 项）；
//   · **kit.lunar / kit.kinship 在册**（批 8 补齐：TOOL-AC-20）；
//   · **批 9 只增不改**：既有 37 个 id 一个不多一个不少，新增恰为 12 个
//     notes.*/habit.*（§2.6「37 项 → +12 = 49 项」）；
//   · 每项工具有可用的 description + jsonSchema（参数校验的输入面）；
//   · 写类工具的 businessKey 口径（同一条业务 → 同一个键）；
//   · **outboundPolicy**（批 9 AD-024 占位）：notes.query = countOnly，
//     其余全部默认 full（S7 OutboundGuard 的注册面输入）。
// ============================================================================

import 'package:cc_helper_app/agent/json_utils.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter_test/flutter_test.dart';

/// 批 8 结束时已注册的 37 个 id（**只增不改**：批 9 扩域后必须逐个仍在册）。
const List<String> _idsBeforeBatch9 = <String>[
  // expiry（11）
  'expiry.query', 'expiry.add', 'expiry.update', 'expiry.delete',
  'expiry.ack', 'expiry.restore', 'expiry.handle', 'expiry.stats',
  'expiry.category.add', 'expiry.category.rename', 'expiry.category.delete',
  // ledger（6）
  'ledger.query', 'ledger.add', 'ledger.update', 'ledger.delete',
  'ledger.stats', 'ledger.clear',
  // todo（6）
  'todo.query', 'todo.add', 'todo.update', 'todo.complete',
  'todo.undo', 'todo.clear_completed',
  // weight（6）
  'weight.query', 'weight.add', 'weight.update', 'weight.delete',
  'weight.stats', 'weight.settings',
  // kit（8）
  'kit.convert', 'kit.datediff', 'kit.bmi', 'kit.random_pick',
  'kit.finance', 'kit.text', 'kit.lunar', 'kit.kinship',
];

/// 批 9 新增的 12 个 id（需求稿 §6.4 / §7.4 工具表）。
const List<String> _idsAddedInBatch9 = <String>[
  // notes（5）
  'notes.add', 'notes.append', 'notes.query', 'notes.update', 'notes.delete',
  // habit（7）
  'habit.add', 'habit.check_in', 'habit.uncheck', 'habit.query',
  'habit.stats', 'habit.update', 'habit.delete',
];

/// 批 10 新增的 id（C02-1 / AD-032：取消完成=只回退本条 + 撤销硬窗口（AD-034 放宽 15 秒）；
/// 聊天「撤销完成」入口按同契约接线）。
const List<String> _idsAddedInBatch10 = <String>['todo.uncomplete'];

/// 批 11 新增的 id（AD-036：系统闹钟拉起 —— 拉起系统时钟新建闹钟界面预填，
/// 用户在系统 UI 确认保存；不落库，模块归属记在 todo 域）。
const List<String> _idsAddedInBatch11 = <String>['alarm.set'];

/// P1-1 新增的 5 个 id（补日程域：add / query / update / delete / to_todo）。
const List<String> _idsAddedInP1_1 = <String>[
  'schedule.add',
  'schedule.query',
  'schedule.update',
  'schedule.delete',
  'schedule.to_todo',
];

/// P1-4 新增的 7 个 id（健康三件套：睡眠新域 5 项 + 习惯带量打卡 2 项）。
const List<String> _idsAddedInP1_4 = <String>[
  // sleep（5）
  'sleep.add', 'sleep.query', 'sleep.update', 'sleep.delete', 'sleep.stats',
  // habit（2）
  'habit.water_log', 'habit.exercise_log',
];

/// P1-6 新增的 id（笔记升级：附件摘要追加）。
const List<String> _idsAddedInP1_6 = <String>['notes.attachSummary'];

/// P1-3 新增的 id（记账闭环：月度预算 2 项 + 订阅/固定支出 5 项；
/// 中性事实功能，仍排除消费评价与消费建议——主设计文档第六章 §2.0 已裁决选 A）。
const List<String> _idsAddedInP13 = <String>[
  'ledger.budget.set',
  'ledger.budget.query',
  'ledger.subscription.add',
  'ledger.subscription.query',
  'ledger.subscription.confirm',
  'ledger.subscription.dismiss',
  'ledger.subscription.delete',
];

/// PA-0D-gap Q4 新增的 id（聊天侧暂停 / 恢复订阅；方案 A：1 个
/// `ledger.subscription.setActive`，`active` 布尔覆盖停 / 启两向，
/// 与命令层 `setSubscriptionActive` 一一对应）。
const List<String> _idsAddedInP13Gap = <String>[
  'ledger.subscription.setActive',
];

/// PA-2B 步骤 7 新增的 5 个 id（P1-C 定时任务中心；试运行并入
/// `query.dryRun`，删除没有 agent 工具——只在界面走确认门）。
const List<String> _idsAddedInPA2B = <String>[
  'scheduled_task.add',
  'scheduled_task.query',
  'scheduled_task.pause',
  'scheduled_task.resume',
  'scheduled_task.run',
];

void main() {
  group('工具注册表', () {
    test('全量注册 77 项工具（批 9 +notes 5 / +habit 7；批 10 +todo.uncomplete；批 11 +alarm.set；P1-1 +schedule 5；P1-4 +sleep 5 / +habit 2；P1-6 +notes.attachSummary；P1-3 +ledger.budget 2 / +ledger.subscription 5；PA-0D-gap Q4 +ledger.subscription.setActive 1；PA-2B +scheduled_task 5）', () {
      final registry = buildDefaultToolRegistry();
      expect(
        registry.tools.length,
        77,
        reason:
            'PA-0D 后 71 项 + PA-0D-gap Q4 方案 A 的 1 项'
            '（ledger.subscription.setActive）+ PA-2B 步骤 7 的定时任务 5 项'
            '（scheduled_task.add / query / pause / resume / run）；'
            '口径四边：本钉子 / tool_registry_impl.dart 头注释 / 源码 / census.mjs',
      );
    });

    test(
      'PA-1B：内部候选 schema 不进注册表（byId 为 null），规格总数保持开工 census 实测 + PA-2B 的 5 项',
      () {
        final registry = buildDefaultToolRegistry();
        expect(
          registry.byId('preference.candidate'),
          isNull,
          reason:
              '请求级内部 schema（PA-1B 裁决 2）不是注册表工具：不进 specs()、'
              '不进工具台账、不漏进执行器的失败卡分支',
        );
        expect(
          registeredToolIds(),
          isNot(contains('preference.candidate')),
          reason: '注册表 id 面不含内部候选工具',
        );
        expect(
          registry.tools.length,
          77,
          reason:
              'PA-1B 开工 census 实测 72 + PA-2B 步骤 7 的定时任务 5 项；'
              '内部 schema 不计入注册表',
        );
      },
    );

    test('七个模块的工具族齐备', () {
      final ids = registeredToolIds().toSet();
      const expected = <String>[..._idsBeforeBatch9, ..._idsAddedInBatch9];
      for (final id in expected) {
        expect(ids.contains(id), isTrue, reason: '应注册 $id');
      }
    });

    test('批 8 补齐：kinship / lunar **在册**（TOOL-AC-20 随之纳入验收）', () {
      final ids = registeredToolIds();
      expect(ids.contains('kit.kinship'), isTrue);
      expect(ids.contains('kit.lunar'), isTrue);
    });

    test('批 9/10/11/P1-1/P1-4/P1-6/P1-3/PA-0D-gap/PA-2B 扩域**只增不改**：既有 37 个 id 一个不少，新增恰为批 9 的 12 个 '
        'notes/habit + 批 10 的 todo.uncomplete + 批 11 的 alarm.set + P1-1 的 schedule 5 项 + P1-4 的 7 个 '
        'sleep/habit + P1-6 的 notes.attachSummary + P1-3 的 7 个 ledger.budget / ledger.subscription '
        '+ PA-0D-gap 的 ledger.subscription.setActive + PA-2B 的 5 个 scheduled_task', () {
      final ids = registeredToolIds().toSet();
      final missing = _idsBeforeBatch9
          .where((String id) => !ids.contains(id))
          .toList();
      expect(missing, isEmpty, reason: '既有工具被误删：$missing');
      expect(
        ids.difference(_idsBeforeBatch9.toSet()),
        {
          ..._idsAddedInBatch9,
          ..._idsAddedInBatch10,
          ..._idsAddedInBatch11,
          ..._idsAddedInP1_1,
          ..._idsAddedInP1_4,
          ..._idsAddedInP1_6,
          ..._idsAddedInP13,
          ..._idsAddedInP13Gap,
          ..._idsAddedInPA2B,
        }.toSet(),
        reason:
            '批 9 只新增 notes.* / habit.* 共 12 个 id；批 10 只新增 '
            'todo.uncomplete；批 11 只新增 alarm.set；P1-1 只新增 schedule.* 5 项；'
            'P1-4 只新增 sleep.* 5 个 + habit.water_log / habit.exercise_log；'
            'P1-6 只新增 notes.attachSummary；P1-3 只新增 '
            'ledger.budget.* 2 个 + ledger.subscription.* 5 个；'
            'PA-0D-gap 只新增 ledger.subscription.setActive；'
            'PA-2B 只新增 scheduled_task.add / query / pause / resume / run',
      );
    });

    test('工具 id 唯一', () {
      final ids = registeredToolIds();
      expect(ids.toSet().length, ids.length);
    });

    test('每项工具都有说明与可用的参数 schema', () {
      for (final spec in buildDefaultToolRegistry().tools) {
        expect(spec.description.trim(), isNotEmpty, reason: '${spec.id} 缺说明');
        expect(
          spec.jsonSchema['type'],
          'object',
          reason: '${spec.id} schema 必须是 object',
        );
        final properties = spec.jsonSchema['properties'];
        expect(
          properties,
          isA<Map<Object?, Object?>>(),
          reason: '${spec.id} 缺 properties',
        );
      }
    });

    test('账目业务身份键：同一天同方向同金额 = 同一笔（TOOL-AC-21 口径）', () {
      final registry = buildDefaultToolRegistry();
      final spec = registry.byId('ledger.add')!;
      final a = spec.businessKey(<String, Object>{
        'amount': 35.0,
        'category': '餐饮',
        'direction': 'out',
        'date': '2026-11-22',
      });
      final b = spec.businessKey(<String, Object>{
        'amount': 35,
        'category': 'food',
        'direction': 'out',
        'date': '2026-11-22',
      });
      expect(a, b, reason: '分类写法不同但指向同一笔账 → 业务身份键必须相同');
      final c = spec.businessKey(<String, Object>{
        'amount': 36.0,
        'category': '餐饮',
        'direction': 'out',
        'date': '2026-11-22',
      });
      expect(a, isNot(c), reason: '金额不同 = 不同的一笔');
    });

    test('参数 schema 校验：缺必填 / 类型错 / 枚举外都判失败', () {
      final schema = <String, Object>{
        'type': 'object',
        'properties': <String, Object>{
          'amount': <String, Object>{'type': 'number'},
          'direction': <String, Object>{
            'type': 'string',
            'enum': <String>['out', 'income'],
          },
        },
        'required': <String>['amount'],
      };
      expect(
        validateAgainstSchema(schema, <String, Object>{}).isValid,
        isFalse,
      );
      expect(
        validateAgainstSchema(schema, <String, Object>{
          'amount': 'abc',
        }).isValid,
        isFalse,
      );
      expect(
        validateAgainstSchema(schema, <String, Object>{
          'amount': 1,
          'direction': 'x',
        }).isValid,
        isFalse,
      );
      expect(
        validateAgainstSchema(schema, <String, Object>{
          'amount': 1,
          'direction': 'out',
        }).isValid,
        isTrue,
      );
    });

    test('可追问字段不算参数校验失败（歧义阶梯第 2 级）', () {
      final schema = <String, Object>{
        'type': 'object',
        'properties': <String, Object>{
          'amount': <String, Object>{'type': 'number'},
        },
        'required': <String>['amount'],
      };
      final result = validateAgainstSchema(
        schema,
        <String, Object>{},
        askable: <String>{'amount'},
      );
      expect(result.isValid, isTrue, reason: '缺的是「可追问一次」的字段 → 交给工具追问');
    });

    test('outboundPolicy（AD-024 占位）：notes.query = countOnly，其余默认 full', () {
      final registry = buildDefaultToolRegistry();
      expect(
        registry.byId('notes.query')!.outboundPolicy,
        kOutboundPolicyCountOnly,
        reason: '本机检索的回填最小集（只回命中数量，不含标题 / 正文）',
      );
      for (final spec in registry.tools) {
        if (spec.id == 'notes.query') continue;
        expect(
          spec.outboundPolicy,
          kOutboundPolicyFull,
          reason: '${spec.id} 应保持默认全量回填',
        );
      }
    });

    test('批 9 v2：todo.add / todo.update schema 带时刻与提醒参数（AD-018）', () {
      final registry = buildDefaultToolRegistry();
      for (final id in <String>['todo.add', 'todo.update']) {
        final props =
            registry.byId(id)!.jsonSchema['properties']!
                as Map<Object?, Object?>;
        expect(props.containsKey('dueTime'), isTrue, reason: '$id 应有截止时刻参数');
        expect(
          props.containsKey('reminderMode'),
          isTrue,
          reason: '$id 应有提醒模式参数',
        );
        expect(
          props.containsKey('reminderOffset'),
          isTrue,
          reason: '$id 应有提前档参数',
        );
        expect(
          props.containsKey('reminderSound'),
          isTrue,
          reason: '$id 应有单条声音参数',
        );
      }
    });
  });
}
