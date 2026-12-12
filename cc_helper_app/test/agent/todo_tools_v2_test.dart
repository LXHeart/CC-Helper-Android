// ============================================================================
// test/agent/todo_tools_v2_test.dart —— todo.add / todo.update 的批 9 参数
// ----------------------------------------------------------------------------
// 【覆盖】
//   · D00b / TOOL-AC-26：相对日期客户端换算（明天 → D+1；昨天 → D-1；
//     后天 → D+2），落库不依赖模型心算；
//   · CHAT-AC-38：词表外说法（「下下周」）→ 追问一次，未答不落库；
//   · U6：截止时刻需日期（只有时刻没有日期 → 追问，不猜日期）；
//   · PA-1A（步骤 3）：`dueTime` 接入中文时刻直解（「下午三点」→ 15:00）、
//     数字形老路径兜底（19:30 / 7:0）、无时段词与越界组合一律追问一次、
//     时刻追问卡（回显日期 + 标「时刻未定」）、日期追问卡回显已解析时刻、
//     「晚上 / 凌晨 / 半夜十二点」→ 次日 00:00 且落库日期 +1（B5 / D2）；
//   · 提醒参数闭集：offset 档 / custom 日期时刻 / off / 非法 → 稳定失败；
//   · 卡片时刻附显（TOOL-AC-10 修订）+ 提醒配置行；
//   · 提醒参数经 S1 命令层落库（v2 字段随同一份校验写入）；
//   · PA-1A（步骤 5）：`TodoRecord.estimatedMinutes` 字段与 `copyWith` 的
//     赋值 / 显式清空；null = 未填（不伪装默认值）；
//   · PA-1A · C1 / T2：`estimatedMinutes` 经 todo.add / todo.update 工具参数
//     落库（越界 / 非步进整次拒绝）；C6 内存仓储补 id 保形；C4 重复完成
//     下一期继承时长。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ToolServices services;
  late ToolExecutor executor;
  late InMemoryTodoRepository repo;
  var scopeSeq = 0;

  setUp(() {
    repo = InMemoryTodoRepository();
    services = ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: InMemoryExpiryRepository(),
      todo: repo,
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    );
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
    scopeSeq = 0;
  });

  ToolContext ctx() => ToolContext(
    services: services,
    today: '2026-11-26',
    now: DateTime(2026, 11, 26, 10),
    messageId: 'm$scopeSeq',
  );

  Future<ToolResult> run(String toolId, Map<String, Object> args) {
    scopeSeq += 1;
    return executor.execute(
      ToolInvocation(
        toolId: toolId,
        args: args,
        ctx: ctx(),
        scope: ExecutionScope.message('m$scopeSeq'),
      ),
    );
  }

  group('D00b · 相对日期客户端换算（TOOL-AC-26）', () {
    test('①「明天」→ 到期 = D+1，卡片与落库一致', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '领外卖',
        'dueDate': '明天',
      });
      expect(result.status, ToolStatus.ok);
      final all = await repo.list();
      expect(
        all.single.dueDate,
        '2026-11-27',
        reason: '设备今天 2026-11-26 → 明天 D+1',
      );
      expect(
        result.card.fields.firstWhere((f) => f.label == '到期').value,
        '2026-11-27',
      );
    });

    test('③「后天」→ 到期 = D+2', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '取快递',
        'dueDate': '后天',
      });
      expect(result.status, ToolStatus.ok);
      expect((await repo.list()).single.dueDate, '2026-11-28');
    });

    test('「下下周」词表外 → 追问一次具体日期，未答不落库（CHAT-AC-38 / OV-5）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '交报告',
        'dueDate': '下下周',
      });
      expect(result.status, ToolStatus.needsInput, reason: '不猜：追问一次');
      expect(result.card.summary, isNot(contains('已加')));
      expect((await repo.list()), isEmpty, reason: '未答不落库');
    });

    test('显式 YYYY-MM-DD 原样放行（模型算好的日期也走同一校验口）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '体检',
        'dueDate': '2026-12-01',
      });
      expect(result.status, ToolStatus.ok);
      expect((await repo.list()).single.dueDate, '2026-12-01');
    });

    test('不存在的日期（2 月 30 日）→ 追问，不静默改（OV-5）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '体检',
        'dueDate': '2026-02-30',
      });
      expect(result.status, ToolStatus.needsInput);
      expect((await repo.list()), isEmpty);
    });

    test('ledger.add 的「昨天」→ 业务日期 = D-1（TOOL-AC-26 ②）', () async {
      final ledger = services.ledger;
      final result = await run('ledger.add', <String, Object>{
        'amount': 20.0,
        'category': '餐饮',
        'date': '昨天',
      });
      expect(result.status, ToolStatus.ok);
      final records = await ledger.list();
      expect(records.single.dateKey, '2026-11-25', reason: '昨天 = D-1');
    });
  });

  group('U6 · 截止时刻与提醒参数', () {
    test('dueTime + dueDate 一起落库；卡片时刻附显（TOOL-AC-10 修订）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '聚餐',
        'dueDate': '2026-11-28',
        'dueTime': '19:00',
      });
      expect(result.status, ToolStatus.ok);
      final saved = (await repo.list()).single;
      expect(saved.dueTime, '19:00');
      expect(
        result.card.fields.firstWhere((f) => f.label == '到期').value,
        '2026-11-28 19:00',
      );
    });

    test('H:mm 宽容补零（7:05 → 07:05）', () async {
      await run('todo.add', <String, Object>{
        'title': '服药',
        'dueDate': '2026-11-28',
        'dueTime': '7:05',
      });
      expect((await repo.list()).single.dueTime, '07:05');
    });

    test('只有时刻没有日期 → 追问一次（截止时刻需日期，不猜）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueTime': '19:00',
      });
      expect(result.status, ToolStatus.needsInput);
      expect((await repo.list()), isEmpty, reason: '未答不落库');
    });

    test('时刻认不出（裸中文时刻）→ 追问一次、不猜时刻', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '2026-11-28',
        'dueTime': '七点',
      });
      expect(result.status, ToolStatus.needsInput);
      expect(result.card.failureReason, isNull, reason: '追问不是失败');
      expect((result.followUp! as MissingFieldFollowUp).field, 'dueTime');
      expect((await repo.list()), isEmpty, reason: '未答不落库');
    });

    test('提醒 offset 档落库（reminderMode=offset + reminderOffset=10m）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '取快递',
        'dueDate': '2026-11-28',
        'dueTime': '19:00',
        'reminderMode': 'offset',
        'reminderOffset': '10m',
        'reminderSound': 'silent',
      });
      expect(result.status, ToolStatus.ok);
      final reminder = (await repo.list()).single.reminder!;
      expect(reminder['mode'], 'offset');
      expect(reminder['offset'], '10m');
      expect(reminder['sound'], 'silent');
      expect(
        result.card.fields.firstWhere((f) => f.label == '提醒').value,
        contains('10 分钟'),
      );
    });

    test('提醒 custom（实际日期 + 时刻）落库', () async {
      await run('todo.add', <String, Object>{
        'title': '聚餐',
        'dueDate': '2026-11-28',
        'reminderMode': 'custom',
        'reminderDate': '2026-11-28',
        'reminderTime': '18:30',
      });
      final reminder = (await repo.list()).single.reminder!;
      expect(reminder['mode'], 'custom');
      expect((reminder['customAt']! as Map)['dateKey'], '2026-11-28');
      expect((reminder['customAt']! as Map)['time'], '18:30');
    });

    test('提醒 off（显式关闭）与未指定区分：off 照存；未指定落 AD-018 默认配置（B04-1）', () async {
      await run('todo.add', <String, Object>{
        'title': '关闭提醒的一条',
        'dueDate': '2026-11-28',
        'reminderMode': 'off',
      });
      await run('todo.add', <String, Object>{
        'title': '没配提醒的一条',
        'dueDate': '2026-11-28',
      });
      final all = await repo.list();
      final off = all.firstWhere((t) => t.title == '关闭提醒的一条');
      final none = all.firstWhere((t) => t.title == '没配提醒的一条');
      expect(off.reminder!['mode'], 'off', reason: '显式关闭 = mode off');
      // ⚠️ B04-1（AD-018）：新建未指定提醒 → 落默认配置（不再是 null）；
      //   null 只属于迁移存量（零追发，AD-029②）。
      expect(none.reminder!['mode'], 'default', reason: '新建默认提醒配置（AD-018）');
    });

    test('offset 缺提前档 / 枚举外 → 稳定失败（不落库）', () async {
      final missing = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '2026-11-28',
        'reminderMode': 'offset',
      });
      expect(missing.status, ToolStatus.failed);
      expect(missing.card.failureReason, contains('提前档'));
      final badMode = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '2026-11-28',
        'reminderMode': 'whenever',
      });
      expect(badMode.status, ToolStatus.failed);
      expect((await repo.list()), isEmpty, reason: '两次都未落库');
    });

    test('todo.update 改提醒配置（不改截止 → 语义上 revision 不动的入口面）', () async {
      await run('todo.add', <String, Object>{
        'title': '聚餐',
        'dueDate': '2026-11-28',
        'dueTime': '19:00',
      });
      final target = (await repo.list()).single;
      final result = await run('todo.update', <String, Object>{
        'id': target.id,
        'reminderMode': 'atDeadline',
      });
      expect(result.status, ToolStatus.ok);
      final saved = await repo.find(target.id);
      expect(saved!.reminder!['mode'], 'atDeadline');
      expect(saved.dueTime, '19:00', reason: '未提及的字段保持原样');
    });

    test('todo.update 的到期日也走相对词换算', () async {
      await run('todo.add', <String, Object>{
        'title': '聚餐',
        'dueDate': '2026-11-28',
      });
      final target = (await repo.list()).single;
      final result = await run('todo.update', <String, Object>{
        'id': target.id,
        'dueDate': '明天',
      });
      expect(result.status, ToolStatus.ok);
      expect((await repo.find(target.id))!.dueDate, '2026-11-27');
    });
  });

  // ── PA-1A · 步骤 3：dueTime 接入中文时刻直解（数字形老路径兜底）、时刻追问卡、
  //    「晚上十二点」跨天 +1 与卡片明示（B5 / D2）。
  //    设备今天恒为 2026-11-26 → 明天 = 2026-11-27。
  group('PA-1A · 中文时刻直解（步骤 3）', () {
    test('「明天下午三点开会」一次解析成功：日期 D+1、时刻 15:00、不再追问（验收 #1）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '明天',
        'dueTime': '下午三点',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.followUp, isNull, reason: '中文时刻直解 → 不再追问上下午');
      final saved = (await repo.list()).single;
      expect(saved.dueDate, '2026-11-27');
      expect(saved.dueTime, '15:00');
      expect(
        result.card.fields.firstWhere((f) => f.label == '到期').value,
        '2026-11-27 15:00',
      );
      expect(result.card.disclosures, isEmpty, reason: '不跨天 → 无跨天明示');
    });

    test('数字形老路径（LLM 先转 HH:mm）兜底不变：19:30 / 7:0 补零', () async {
      await run('todo.add', <String, Object>{
        'title': '老路径一',
        'dueDate': '2026-11-28',
        'dueTime': '19:30',
      });
      await run('todo.add', <String, Object>{
        'title': '老路径二',
        'dueDate': '2026-11-28',
        'dueTime': '7:0',
      });
      final all = await repo.list();
      expect(all.firstWhere((t) => t.title == '老路径一').dueTime, '19:30');
      expect(all.firstWhere((t) => t.title == '老路径二').dueTime, '07:00');
    });

    test('「晚上十二点」→ 次日 00:00、落库日期 +1、卡片明示「已记为明天 00:00」（B5）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '跨零点',
        'dueDate': '今天',
        'dueTime': '晚上十二点',
      });
      expect(result.status, ToolStatus.ok);
      final saved = (await repo.list()).single;
      expect(saved.dueDate, '2026-11-27', reason: '落库日期 +1 天');
      expect(saved.dueTime, '00:00');
      expect(
        result.card.disclosures.map((d) => d.text).join(),
        contains('已记为明天 00:00'),
        reason: '卡片必须明示（B5）',
      );
    });

    test('「凌晨十二点」「半夜十二点」同口径跨天（D2：日期 +1、明示）', () async {
      for (final raw in <String>['凌晨十二点', '半夜十二点']) {
        final result = await run('todo.add', <String, Object>{
          'title': raw,
          'dueDate': '今天',
          'dueTime': raw,
        });
        expect(result.status, ToolStatus.ok, reason: raw);
        final saved = (await repo.list()).firstWhere((t) => t.title == raw);
        expect(saved.dueDate, '2026-11-27', reason: raw);
        expect(saved.dueTime, '00:00', reason: raw);
        expect(
          result.card.disclosures.map((d) => d.text).join(),
          contains('已记为明天 00:00'),
          reason: raw,
        );
      }
    });

    test('「12点」无时段词 → 时刻追问卡（新文案）：回显日期、标「时刻未定」、不落库', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '明天',
        'dueTime': '12点',
      });
      expect(result.status, ToolStatus.needsInput);
      final followUp = result.followUp;
      expect(followUp, isA<MissingFieldFollowUp>());
      final ask = followUp! as MissingFieldFollowUp;
      expect(ask.field, 'dueTime');
      expect(result.card.summary, '还差一个时刻', reason: '时刻卡是新写文案');
      expect(ask.question, contains('12点'), reason: '原说法要复述');
      expect(ask.question, contains('下午三点'), reason: '追问卡给可说的示例');
      expect(ask.fallbackHint, contains('时刻未定'), reason: '未答的降级要说清');
      expect(ask.fallbackHint, contains('先不记'), reason: 'T10：不承诺工具自动降级');
      expect(ask.question, contains('先不记'), reason: 'T10：追问文案与实现一致');
      expect(
        result.card.fields.firstWhere((f) => f.label == '时刻').value,
        '时刻未定',
        reason: '卡片标「时刻未定」（设计 :438-:439）',
      );
      expect(
        result.card.fields.firstWhere((f) => f.label == '到期').value,
        '2026-11-27',
        reason: '已解析日期回显（设计 :438-:439）',
      );
      expect(await repo.list(), isEmpty, reason: '追问时一条都不写');
    });

    test('「7点」同纪律（B2）：追问、不默认上午或下午、不落库时刻', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '跑步',
        'dueDate': '2026-11-28',
        'dueTime': '7点',
      });
      expect(result.status, ToolStatus.needsInput);
      expect((result.followUp! as MissingFieldFollowUp).field, 'dueTime');
      expect(await repo.list(), isEmpty);
    });

    test('时刻认不出（七点二十）→ 追问一次、不落库', () async {
      final ask = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '明天',
        'dueTime': '七点二十',
      });
      expect(ask.status, ToolStatus.needsInput);
      expect(ask.card.summary, '还差一个时刻');
      expect((ask.followUp! as MissingFieldFollowUp).field, 'dueTime');
      expect(await repo.list(), isEmpty, reason: '追问时一条都不写');
    });

    test('只给日期（模型重调 todo.add 的降级）→ 只记日期和标题，dueTime 留空', () async {
      // ⚠️ T8 / T10：这不是工具自动降级，也不是「追问回填链路」——工具层
      //   观测不到「未答」；这里模拟用户不补时刻后，模型以只带标题 + 日期的
      //   参数重调 todo.add（工单 §9.3 的降级口径）。
      final done = await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '明天',
      });
      expect(done.status, ToolStatus.ok);
      final saved = (await repo.list()).single;
      expect(saved.title, '开会');
      expect(saved.dueDate, '2026-11-27');
      expect(saved.dueTime, isNull, reason: '未答 → 时刻留空');
      expect(
        done.card.fields.any((f) => f.value == '时刻未定'),
        isFalse,
        reason: 'T10 本批口径：模型重调的结果卡不自动标「时刻未定」',
      );
    });

    test('越界组合「下午六点」「早上一点」「凌晨六点」→ 追问一次，不猜', () async {
      for (final raw in <String>['下午六点', '早上一点', '凌晨六点']) {
        final result = await run('todo.add', <String, Object>{
          'title': raw,
          'dueDate': '2026-11-28',
          'dueTime': raw,
        });
        expect(result.status, ToolStatus.needsInput, reason: raw);
        expect(result.card.failureReason, isNull, reason: raw);
        expect(await repo.list(), isEmpty, reason: raw);
      }
    });

    test('日期词表外 + 时刻已解析 → 日期追问卡回显时刻、不丢（设计 :432）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '评审',
        'dueDate': '下下周',
        'dueTime': '下午三点',
      });
      expect(result.status, ToolStatus.needsInput);
      final ask = result.followUp! as MissingFieldFollowUp;
      expect(ask.field, 'dueDate');
      expect(ask.question, contains('下下周'));
      expect(ask.question, contains('15:00'), reason: '已解析时刻不丢');
      expect(
        result.card.fields.firstWhere((f) => f.label == '时刻').value,
        '15:00',
      );
      expect(await repo.list(), isEmpty);
    });

    test('日期词表外 + 晚上十二点 → 日期追问卡回显 00:00 并提示日期 +1（T6）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '守岁',
        'dueDate': '下下周',
        'dueTime': '晚上十二点',
      });
      expect(result.status, ToolStatus.needsInput);
      final ask = result.followUp! as MissingFieldFollowUp;
      expect(ask.field, 'dueDate');
      expect(ask.question, contains('00:00'), reason: '已解析时刻不丢');
      expect(
        ask.question,
        contains('加一天'),
        reason: '午夜零点的 +1 天不能静默丢弃（B5 / D2）',
      );
      expect(await repo.list(), isEmpty);
    });

    test('只给「晚上十二点」没给日期 → 日期追问卡提示 +1 天且不落库（C10）', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '守岁',
        'dueTime': '晚上十二点',
      });
      expect(result.status, ToolStatus.needsInput);
      final ask = result.followUp! as MissingFieldFollowUp;
      expect(ask.field, 'dueDate');
      expect(ask.question, contains('00:00'), reason: '已解析时刻不丢');
      expect(
        ask.question,
        contains('加一天'),
        reason: '只给时刻这条路径也不能静默丢掉 B5 / D2 的 +1 天',
      );
      expect(await repo.list(), isEmpty);
    });

    test('todo.update：中文时刻直解（晚上七点半 → 19:30），既有到期日不动', () async {
      await run('todo.add', <String, Object>{
        'title': '聚餐',
        'dueDate': '2026-11-28',
      });
      final target = (await repo.list()).single;
      final result = await run('todo.update', <String, Object>{
        'id': target.id,
        'dueTime': '晚上七点半',
      });
      expect(result.status, ToolStatus.ok);
      final saved = await repo.find(target.id);
      expect(saved!.dueDate, '2026-11-28', reason: '日期没给 → 保持原样');
      expect(saved.dueTime, '19:30');
      expect(result.card.disclosures, isEmpty);
    });

    test('todo.update：「晚上十二点」→ 既有到期日 +1 天、00:00 并明示（B5）', () async {
      await run('todo.add', <String, Object>{
        'title': '跨零点',
        'dueDate': '2026-11-28',
      });
      final target = (await repo.list()).single;
      final result = await run('todo.update', <String, Object>{
        'id': target.id,
        'dueTime': '晚上十二点',
      });
      expect(result.status, ToolStatus.ok);
      final saved = await repo.find(target.id);
      expect(saved!.dueDate, '2026-11-29', reason: '既有到期日 +1 天');
      expect(saved.dueTime, '00:00');
      expect(
        result.card.disclosures.map((d) => d.text).join(),
        contains('已记为 2026-11-29 00:00'),
      );
    });

    test('todo.update：时刻认不出 → 追问一次、不改库（原值原样保留）', () async {
      await run('todo.add', <String, Object>{
        'title': '开会',
        'dueDate': '2026-11-28',
        'dueTime': '09:00',
      });
      final target = (await repo.list()).single;
      final result = await run('todo.update', <String, Object>{
        'id': target.id,
        'dueTime': '三点',
      });
      expect(result.status, ToolStatus.needsInput);
      final ask = result.followUp! as MissingFieldFollowUp;
      expect(ask.field, 'dueTime');
      expect(
        result.card.fields.firstWhere((f) => f.label == '到期').value,
        '2026-11-28',
        reason: '既有到期日回显',
      );
      final saved = await repo.find(target.id);
      expect(saved!.dueDate, '2026-11-28', reason: '追问未答 → 不改库');
      expect(saved.dueTime, '09:00', reason: '追问未答 → 时刻不动');
    });

    test('todo.update：记录没有到期日 + 只给时刻 → 追问日期（回显时刻），不改库', () async {
      await run('todo.add', <String, Object>{'title': '无日期的一条'});
      final target = (await repo.list()).single;
      final result = await run('todo.update', <String, Object>{
        'id': target.id,
        'dueTime': '下午三点',
      });
      expect(result.status, ToolStatus.needsInput);
      final ask = result.followUp! as MissingFieldFollowUp;
      expect(ask.field, 'dueDate');
      expect(ask.question, contains('15:00'), reason: '时刻回显、不丢');
      expect(
        result.card.fields.firstWhere((f) => f.label == '时刻').value,
        '15:00',
      );
      final saved = await repo.find(target.id);
      expect(saved!.dueDate, isNull, reason: '追问未答 → 不改库');
      expect(saved.dueTime, isNull);
    });
  });

  // ── PA-1A · 步骤 5：TodoRecord.estimatedMinutes（可选 int，null = 未填）。
  //    模型层只承载值；5–480 / 步进 5 的写侧校验在命令层（B6），
  //    不在此处。
  group('PA-1A · TodoRecord.estimatedMinutes（步骤 5）', () {
    const base = TodoRecord(
      id: 'T1',
      title: '评审',
      dueDate: '2026-11-27',
      dueTime: '15:00',
      reminder: <String, dynamic>{'mode': 'off'},
      estimatedMinutes: 60,
    );

    test('缺省构造 → null（不伪装默认值）', () {
      const record = TodoRecord(id: 'T2', title: '未填时长');
      expect(record.estimatedMinutes, isNull, reason: 'null = 未填，不是 0');
    });

    test('构造显式给值 → 原值保留', () {
      expect(base.estimatedMinutes, 60);
    });

    test('copyWith 改其他字段 → 预估时长保留', () {
      final updated = base.copyWith(title: '评审会', note: '带材料');
      expect(updated.title, '评审会');
      expect(updated.note, '带材料');
      expect(updated.estimatedMinutes, 60);
    });

    test('copyWith(estimatedMinutes:) → 新值生效', () {
      final updated = base.copyWith(estimatedMinutes: 90);
      expect(updated.estimatedMinutes, 90);
      expect(updated.dueDate, '2026-11-27');
      expect(updated.dueTime, '15:00');
    });

    test('copyWith(clearEstimatedMinutes: true) → 回到未填 null', () {
      final updated = base.copyWith(clearEstimatedMinutes: true);
      expect(updated.estimatedMinutes, isNull);
      expect(updated.dueTime, '15:00', reason: '清时长不影响截止时刻');
    });

    test('clear 与赋值同时给 → 清空优先', () {
      final updated = base.copyWith(
        estimatedMinutes: 90,
        clearEstimatedMinutes: true,
      );
      expect(
        updated.estimatedMinutes,
        isNull,
        reason: '同 clearDueTime / clearReminder 先例',
      );
    });

    test('既有 clearDueTime / clearReminder 行为不回归', () {
      final noTime = base.copyWith(clearDueTime: true);
      expect(noTime.dueTime, isNull);
      expect(noTime.reminder, isNotNull);
      expect(noTime.estimatedMinutes, 60);

      final noReminder = base.copyWith(clearReminder: true);
      expect(noReminder.reminder, isNull);
      expect(noReminder.dueTime, '15:00');
      expect(noReminder.estimatedMinutes, 60);
    });
  });

  // ── PA-1A · C1 / T2：estimatedMinutes 的工具层入口（schema → execute → 仓储）。
  //    in-memory 仓储同时覆盖 C6（补 id 重建保形）与 C4 的内存路径。
  group('PA-1A · C1 / T2 estimatedMinutes 工具层入口', () {
    test('todo.add estimatedMinutes=60 → 落库、卡片呈现', () async {
      final result = await run('todo.add', <String, Object>{
        'title': '写方案',
        'dueDate': '2026-11-28',
        'dueTime': '15:00',
        'estimatedMinutes': 60,
      });
      expect(result.status, ToolStatus.ok);
      final saved = (await repo.list()).single;
      expect(saved.estimatedMinutes, 60, reason: '工具参数透传到落库');
      expect(
        result.card.fields.firstWhere((f) => f.label == '预估').value,
        '60 分钟',
      );
    });

    test('todo.update 改 estimatedMinutes → 落库；不传时保持原值', () async {
      await run('todo.add', <String, Object>{
        'title': '写方案',
        'dueDate': '2026-11-28',
        'estimatedMinutes': 60,
      });
      final target = (await repo.list()).single;

      final renamed = await run('todo.update', <String, Object>{
        'id': target.id,
        'title': '写方案（改）',
      });
      expect(renamed.status, ToolStatus.ok);
      expect(
        (await repo.find(target.id))!.estimatedMinutes,
        60,
        reason: '未提及 estimatedMinutes → 保持原值',
      );

      final changed = await run('todo.update', <String, Object>{
        'id': target.id,
        'estimatedMinutes': 90,
      });
      expect(changed.status, ToolStatus.ok);
      expect((await repo.find(target.id))!.estimatedMinutes, 90);
      expect(
        changed.card.fields.firstWhere((f) => f.label == '预估').value,
        '90 分钟',
      );
    });

    test(
      'todo.update clearEstimatedMinutes=true → 清空时长、卡片不再显示预估（T11）',
      () async {
        await run('todo.add', <String, Object>{
          'title': '写方案',
          'dueDate': '2026-11-28',
          'estimatedMinutes': 60,
        });
        final target = (await repo.list()).single;
        final cleared = await run('todo.update', <String, Object>{
          'id': target.id,
          'clearEstimatedMinutes': true,
        });
        expect(cleared.status, ToolStatus.ok);
        expect((await repo.find(target.id))!.estimatedMinutes, isNull);
        expect(
          cleared.card.fields.any((f) => f.label == '预估'),
          isFalse,
          reason: '清空后卡片不再显示预估字段',
        );
      },
    );

    test('非法值（33 非步进 / 485 越界）→ 整次失败、不落库', () async {
      for (final bad in <int>[33, 485]) {
        final result = await run('todo.add', <String, Object>{
          'title': '写方案',
          'dueDate': '2026-11-28',
          'estimatedMinutes': bad,
        });
        expect(result.status, ToolStatus.failed, reason: '$bad');
        expect(
          result.card.failureReason,
          contains('5–480'),
          reason: '$bad 要复用范围文案',
        );
        expect(
          result.card.failureReason,
          contains('步进 5'),
          reason: '$bad 要复用范围文案',
        );
      }
      expect(await repo.list(), isEmpty, reason: '两次都整次拒绝');

      // update 同口径：非法值整次拒绝、已填时长不被改动。
      await run('todo.add', <String, Object>{
        'title': '写方案',
        'dueDate': '2026-11-28',
        'estimatedMinutes': 60,
      });
      final target = (await repo.list()).single;
      final updateBad = await run('todo.update', <String, Object>{
        'id': target.id,
        'estimatedMinutes': 33,
      });
      expect(updateBad.status, ToolStatus.failed);
      expect(updateBad.card.failureReason, contains('5–480'));
      expect((await repo.find(target.id))!.estimatedMinutes, 60);
    });

    test('InMemoryTodoRepository.add 补 id 时保留 estimatedMinutes（C6）', () async {
      final created = await repo.add(
        const TodoRecord(id: '', title: '写材料', estimatedMinutes: 60),
      );
      expect(created.id, isNotEmpty);
      expect(created.estimatedMinutes, 60);
      expect((await repo.find(created.id))!.estimatedMinutes, 60);
    });

    test('重复待办完成 → 下一期保留 estimatedMinutes（C4 内存路径）', () async {
      final added = await run('todo.add', <String, Object>{
        'title': '每日复盘',
        'dueDate': '2026-11-28',
        'dueTime': '19:00',
        'repeat': 'daily',
        'estimatedMinutes': 60,
      });
      expect(added.status, ToolStatus.ok);
      final parent = (await repo.list()).single;
      final completed = await run('todo.complete', <String, Object>{
        'id': parent.id,
      });
      expect(completed.status, ToolStatus.ok);
      final next = (await repo.list()).singleWhere(
        (task) => task.completedAt == null,
      );
      expect(next.dueDate, '2026-11-29');
      expect(next.estimatedMinutes, 60, reason: '下一期继承已填时长');
      expect(next.dueTime, '19:00', reason: '下一期继承 dueTime（AD-035）');
      expect(next.reminder, parent.reminder, reason: '下一期继承 reminder（AD-031）');
      // ⚠️ T12：内存 TodoRecord.source 是录入通道枚举（manual / voice /
      //   chat），没有持久化层 `source = 'repeat'` 这一档；内存替身沿用
      //   父代通道，不能为对齐字符串口径伪造一个不存在的枚举值。
      expect(next.source, parent.source);
    });
  });
}
