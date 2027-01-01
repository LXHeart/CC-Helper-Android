// ============================================================================
// test/agent/schedule_tools_test.dart —— 日程工具族（P1-1 新域）
// ----------------------------------------------------------------------------
//
// · schedule.add 直接落库 + 结果卡（相对日期「明天」→ 2026-11-27；
// 未显式指定提醒 → 默认开始时刻准点 `atDeadline`）；
// · PA-1A：`startTime` / `endTime` 走统一解析器——中文时刻直解（「下午三点」
// → 15:00）、数字形回归不变；认不出的中文时刻在 add 先记成全天并标
// 「时刻未定」（设计 :438-:439）、在 update 追问一次且不静默改既有时刻；
// 中文午夜零点（「晚上十二点」）按次日 00:00、日期 +1 并在卡片明示（B5 / D2）；
// 日期词表外但时刻已解析 → 日期追问卡回显时刻、不丢（设计 :432）；
// PA-1A · C1 / T2：`estimatedMinutes` 经 schedule.add / schedule.update
// 工具参数落库（越界 / 非步进整次拒绝）；
// PA-1A · M3：开始时刻认不出降级为全天时不落结束时刻；纯数字形非法仍失败卡
// （M2）；M1：重复日程「有 endTime、无 endDate」合法（忽略 endDate）；
// M5：取消重复后给出专用失败提示（不复用「结束早于开始」）；
// M6 / M7：开始时刻没定住（认不出 / 没给）时结束时刻不解析、不追问、不落库；
// M8：add / update 两侧数字形非法（25:00）都断言失败卡文案；
// · 校验失败如实失败卡（空标题 / 结束早于开始 / 非法时刻；不落库）；
// · schedule.query 按发生展开（today / upcoming / all；重复场次按场次出）；
// · schedule.update 按关键词定位 + 无改动 → 失败；
// · schedule.delete 确认门（未确认不删；确认后按绑定 id 删）+ 多候选不猜；
// · schedule.to_todo 互链（持久化路径：建待办、截止日=下一场、只建一次；
// 内存包无 TodoCommands → 如实失败）。
//
// 内存路径用 `buildDefaultToolServices`（与 notes_tools_test 同型）；
// to_todo 走 `buildPersistedToolServices` + FakeRawStore（真实仓）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  late ToolServices services;
  late ToolExecutor executor;

  setUp(() {
    services = buildDefaultToolServices();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ExecutionLedger(),
    );
  });

  ToolContext ctx({String? confirmationId}) => ToolContext(
    services: services,
    today: '2026-11-26',
    now: DateTime(2026, 11, 26, 9),
    messageId: 'm1',
    confirmationId: confirmationId,
  );

  Future<ToolResult> run(
    String toolId,
    Map<String, Object> args, {
    String? confirmationId,
  }) => executor.execute(
    ToolInvocation(
      toolId: toolId,
      args: args,
      ctx: ctx(confirmationId: confirmationId),
      scope: ExecutionScope.message('m1'),
    ),
  );

  Future<int> eventCount() async {
    final state = await services.scheduleCommands!.store.loadState();
    return state.events.length;
  }

  group('schedule.add', () {
    test('「明天下午三点开会」落为日程：相对日期换算 + 默认开始时刻提醒', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '明天',
        'startTime': '15:00',
        'location': '三楼会议室',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已记一场日程 · 开会'));
      expect(result.data!['module'], 'schedule');
      final id = result.data!['id']! as String;
      expect(id, isNotEmpty);
      final state = await services.scheduleCommands!.store.loadState();
      expect(state.events, hasLength(1));
      final event = state.events.first;
      expect(event.id, id);
      expect(event.startDate, '2026-11-27');
      expect(event.startTime, '15:00');
      expect(event.location, '三楼会议室');
      // 未显式指定提醒 → 默认开始时刻准点 + 静默 + 通知栏。
      expect(event.reminder, <String, dynamic>{
        'mode': 'atDeadline',
        'sound': 'silent',
        'channel': 'notification',
      });
    });

    test('空标题 → 追问一次；超长标题 / 结束早于开始 / 非法时刻 → 失败卡且不落库', () async {
      final emptyTitle = await run('schedule.add', <String, Object>{
        'title': ' ',
        'startDate': '2026-11-27',
      });
      expect(emptyTitle.status, ToolStatus.needsInput);
      expect(emptyTitle.card.summary, contains('还差一点信息'));

      final tooLongTitle = await run('schedule.add', <String, Object>{
        'title': '开' * 51,
        'startDate': '2026-11-27',
      });
      expect(tooLongTitle.status, ToolStatus.failed);
      expect(tooLongTitle.card.summary, contains('没记上'));

      final endBeforeStart = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'endDate': '2026-11-26',
      });
      expect(endBeforeStart.status, ToolStatus.failed);

      final badTime = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '25:00',
      });
      expect(badTime.status, ToolStatus.failed);
      expect(
        badTime.card.failureReason,
        '时刻要写成 HH:mm（24 小时制），比如 09:30 或 15:00。',
        reason: 'M8：数字形非法 → 既有失败卡原因（errScheduleTimeInvalid）',
      );

      expect(await eventCount(), 0);
    });

    test('认不出的日期 → 追问一次，不落库', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '下下个蓝月亮',
      });
      expect(result.status, ToolStatus.needsInput);
      expect(await eventCount(), 0);
    });

    test('中文时刻直解：「明天下午三点」→ 15:00，不再追问上下午', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '明天',
        'startTime': '下午三点',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.followUp, isNull, reason: '中文时刻直解 → 不再追问上下午（验收 §6 第 1 条）');
      final state = await services.scheduleCommands!.store.loadState();
      expect(state.events, hasLength(1));
      final event = state.events.single;
      expect(event.startDate, '2026-11-27');
      expect(event.startTime, '15:00');
      expect(event.reminder, <String, dynamic>{
        'mode': 'atDeadline',
        'sound': 'silent',
        'channel': 'notification',
      });
      final fields = <String, String>{
        for (final item in result.card.fields) item.label: item.value,
      };
      expect(fields['时间'], '2026-11-27 15:00');
    });

    test('数字形回归不变：19:30 仍按 normalizeTimeArg 归一化落库', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '夜跑',
        'startDate': '今天',
        'startTime': '19:30',
      });
      expect(result.status, ToolStatus.ok);
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startDate, '2026-11-26');
      expect(event.startTime, '19:30');
    });

    test('中文时刻认不出（越界 / 裸时刻）→ 先记成全天 + 卡片标「时刻未定」', () async {
      final outOfRange = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '明天',
        'startTime': '下午六点',
      });
      expect(
        outOfRange.status,
        ToolStatus.ok,
        reason: '时刻认不出不猜：先记成全天、不静默丢日期（设计 :438-:439）',
      );
      final bare = await run('schedule.add', <String, Object>{
        'title': '复盘',
        'startDate': '明天',
        'startTime': '三点',
      });
      expect(bare.status, ToolStatus.ok);

      final state = await services.scheduleCommands!.store.loadState();
      expect(state.events, hasLength(2));
      for (final event in state.events) {
        expect(event.startDate, '2026-11-27');
        expect(event.startTime, isNull, reason: 'startTime 落空 = 全天事件');
      }
      for (final result in <ToolResult>[outOfRange, bare]) {
        final fields = <String, String>{
          for (final item in result.card.fields) item.label: item.value,
        };
        expect(fields['时间'], '2026-11-27 全天');
        expect(fields['时刻'], '时刻未定', reason: '卡片标「时刻未定」');
        expect(
          result.card.disclosures.map((item) => item.text).join(),
          contains('时刻未定'),
        );
      }
    });

    test('「十二点」跨天：今天 + 晚上十二点 → 次日 00:00，卡片明示（B5 / D2）', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '守岁',
        'startDate': '今天',
        'startTime': '晚上十二点',
      });
      expect(result.status, ToolStatus.ok);
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startDate, '2026-11-27', reason: '落库日期 +1 天');
      expect(event.startTime, '00:00');
      expect(
        result.card.disclosures.map((item) => item.text).join(),
        contains('已记为明天 00:00'),
        reason: 'B5：日期被 +1 天时必须向用户明示',
      );
    });

    test('日期词表外 + 中文时刻已解析 → 日期追问卡回显 15:00、不丢', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '下下周',
        'startTime': '下午三点',
      });
      expect(result.status, ToolStatus.needsInput);
      final ask = result.followUp! as MissingFieldFollowUp;
      expect(ask.field, 'startDate');
      expect(ask.question, contains('15:00'), reason: '已解析时刻回显、不丢（设计 :432）');
      final fields = <String, String>{
        for (final item in result.card.fields) item.label: item.value,
      };
      expect(fields['时刻'], '15:00');
      expect(await eventCount(), 0);
    });

    test('只给中文时刻没给日期 → 追问开始日期、回显时刻', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '开会',
        'startTime': '下午三点',
      });
      expect(result.status, ToolStatus.needsInput);
      final ask = result.followUp! as MissingFieldFollowUp;
      expect(ask.field, 'startDate');
      expect(ask.question, contains('15:00'));
      expect(await eventCount(), 0);
    });

    test('结束时刻同解析器：中文直解；认不出 → 追问一次、不落库', () async {
      final ok = await run('schedule.add', <String, Object>{
        'title': '评审',
        'startDate': '2026-11-27',
        'startTime': '15:00',
        'endDate': '2026-11-27',
        'endTime': '下午五点',
      });
      expect(ok.status, ToolStatus.ok);
      final okEvent =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(okEvent.endTime, '17:00');

      final ask = await run('schedule.add', <String, Object>{
        'title': '评审二',
        'startDate': '2026-11-27',
        'startTime': '15:00',
        'endDate': '2026-11-27',
        'endTime': '下午六点',
      });
      expect(ask.status, ToolStatus.needsInput);
      expect((ask.followUp! as MissingFieldFollowUp).field, 'endTime');
      final fields = <String, String>{
        for (final item in ask.card.fields) item.label: item.value,
      };
      expect(fields['时刻'], '时刻未定');
      expect(await eventCount(), 1, reason: '时刻认不出 → 这次不落库');
    });

    test('开始时刻认不出降级为全天时结束时刻不落库，卡片如实说明（M3）', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '评审',
        'startDate': '2026-11-27',
        'startTime': '下午六点',
        'endDate': '2026-11-27',
        'endTime': '下午三点',
      });
      expect(result.status, ToolStatus.ok);
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startDate, '2026-11-27');
      expect(event.startTime, isNull, reason: '开始时刻认不出 → 全天');
      expect(
        event.endTime,
        isNull,
        reason: 'M3：开始时刻未定时不落结束时刻（否则 endTime 成为不可见数据）',
      );
      expect(event.endDate, '2026-11-27', reason: 'endDate 保留（日期跨度）');
      final fields = <String, String>{
        for (final item in result.card.fields) item.label: item.value,
      };
      expect(fields['时间'], '2026-11-27 全天');
      expect(fields['时刻'], '时刻未定');
      final disclosures = result.card.disclosures
          .map((item) => item.text)
          .join();
      expect(disclosures, contains('时刻未定'));
      expect(disclosures, contains('结束时刻这次没记'));
    });

    test('开始时刻降级为全天时不再解析/追问结束时刻（M6）', () async {
      // 只给 endTime、不给 endDate：旧实现会追问「结束日期是哪天？」，
      // 而该结束时刻随后又会被丢掉（承诺一个马上被丢的时刻）。
      final withEndTime = await run('schedule.add', <String, Object>{
        'title': '评审',
        'startDate': '2026-11-27',
        'startTime': '下午六点',
        'endTime': '20:00',
      });
      expect(withEndTime.status, ToolStatus.ok);
      expect(withEndTime.followUp, isNull, reason: 'M6：开始时刻未定 → 不追问结束时刻');
      final disclosures = withEndTime.card.disclosures
          .map((item) => item.text)
          .join();
      expect(disclosures, contains('结束时刻这次没记'));
      expect(disclosures, contains('20:00'), reason: '披露被放下的结束时刻原文');

      // 数字形非法的结束时刻同样不该拖垮整条 add（它本来就不会落库）。
      final invalidEndTime = await run('schedule.add', <String, Object>{
        'title': '复盘',
        'startDate': '2026-11-27',
        'startTime': '下午六点',
        'endTime': '25:00',
      });
      expect(
        invalidEndTime.status,
        ToolStatus.ok,
        reason: 'M6：开始时刻未定时，非法结束时刻不参与解析、不失败',
      );

      final state = await services.scheduleCommands!.store.loadState();
      expect(state.events, hasLength(2));
      for (final event in state.events) {
        expect(event.startDate, '2026-11-27');
        expect(event.startTime, isNull);
        expect(event.endTime, isNull, reason: 'M6：结束时刻不落库');
      }
    });

    test('只给结束时刻（开始时刻为空）→ 不落 endTime、卡片披露（M7）', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '全天活动',
        'startDate': '2026-11-27',
        'endDate': '2026-11-27',
        'endTime': '18:00',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.followUp, isNull, reason: 'M7：不追问一个不会落库的结束时刻');
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startTime, isNull, reason: '开始时刻没给 = 全天');
      expect(event.endTime, isNull, reason: 'M7：开始时刻为空时不落结束时刻（否则是不可见数据）');
      expect(event.endDate, '2026-11-27', reason: '结束日期单独解析保留');
      final disclosures = result.card.disclosures
          .map((item) => item.text)
          .join();
      expect(disclosures, contains('结束时刻这次没记'));
      expect(disclosures, contains('18:00'));
    });
  });

  // ── PA-1A · C1 / T2：estimatedMinutes 的工具层入口（schema → execute →
  //    ScheduleCommands 校验 / 落库）。
  group('PA-1A · C1 / T2 estimatedMinutes 工具层入口', () {
    test('schedule.add estimatedMinutes=60 → 落库、卡片呈现', () async {
      final result = await run('schedule.add', <String, Object>{
        'title': '评审',
        'startDate': '2026-11-27',
        'startTime': '15:00',
        'estimatedMinutes': 60,
      });
      expect(result.status, ToolStatus.ok);
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.estimatedMinutes, 60);
      final fields = <String, String>{
        for (final item in result.card.fields) item.label: item.value,
      };
      expect(fields['预估'], '60 分钟');
    });

    test('schedule.update 改 estimatedMinutes → 落库；不传时保持原值', () async {
      await run('schedule.add', <String, Object>{
        'title': '评审',
        'startDate': '2026-11-27',
        'startTime': '15:00',
        'estimatedMinutes': 60,
      });
      final renamed = await run('schedule.update', <String, Object>{
        'keyword': '评审',
        'title': '评审会',
      });
      expect(renamed.status, ToolStatus.ok);
      var event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.title, '评审会');
      expect(event.estimatedMinutes, 60, reason: '未提及 → 保持原值');

      final changed = await run('schedule.update', <String, Object>{
        'keyword': '评审会',
        'estimatedMinutes': 90,
      });
      expect(changed.status, ToolStatus.ok);
      event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.estimatedMinutes, 90);
      expect(event.startTime, '15:00', reason: '只改时长 → 时刻不动');
    });

    test(
      'schedule.update clearEstimatedMinutes=true → 清空时长、卡片不再显示预估（T11）',
      () async {
        await run('schedule.add', <String, Object>{
          'title': '评审',
          'startDate': '2026-11-27',
          'startTime': '15:00',
          'estimatedMinutes': 60,
        });
        final cleared = await run('schedule.update', <String, Object>{
          'keyword': '评审',
          'clearEstimatedMinutes': true,
        });
        expect(cleared.status, ToolStatus.ok);
        final event =
            (await services.scheduleCommands!.store.loadState()).events.single;
        expect(event.estimatedMinutes, isNull);
        expect(event.startTime, '15:00', reason: '只清时长 → 开始时刻不动');
        expect(
          cleared.card.fields.any((f) => f.label == '预估'),
          isFalse,
          reason: '清空后卡片不再显示预估字段',
        );
      },
    );

    test('非法值（33 非步进 / 485 越界）→ 整次失败、不落库', () async {
      for (final bad in <int>[33, 485]) {
        final result = await run('schedule.add', <String, Object>{
          'title': '评审',
          'startDate': '2026-11-27',
          'startTime': '15:00',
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
      expect(await eventCount(), 0, reason: '两次都整次拒绝');

      // update 同口径：非法值整次拒绝、已填时长不被改动。
      await run('schedule.add', <String, Object>{
        'title': '评审',
        'startDate': '2026-11-27',
        'startTime': '15:00',
        'estimatedMinutes': 60,
      });
      final updateBad = await run('schedule.update', <String, Object>{
        'keyword': '评审',
        'estimatedMinutes': 33,
      });
      expect(updateBad.status, ToolStatus.failed);
      expect(updateBad.card.failureReason, contains('5–480'));
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.estimatedMinutes, 60);
    });
  });

  group('schedule.query', () {
    test('today / upcoming / all：重复场次按场次展开', () async {
      await run('schedule.add', <String, Object>{
        'title': '晨跑',
        'startDate': '2026-11-26',
        'startTime': '07:00',
        'repeat': 'daily',
      });
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '15:00',
      });
      final today = await run('schedule.query', <String, Object>{
        'scope': 'today',
      });
      expect(today.data!['count'], 1);
      final upcoming = await run('schedule.query', <String, Object>{
        'scope': 'upcoming',
      });
      // 晨跑 2026-11-26..12-03 共 8 场 + 开会 1 场。
      expect(upcoming.data!['count'], 9);
      final all = await run('schedule.query', <String, Object>{'scope': 'all'});
      expect(all.data!['count'], 2);
      final keyword = await run('schedule.query', <String, Object>{
        'scope': 'all',
        'keyword': '开会',
      });
      expect(keyword.data!['count'], 1);
    });

    test('空态如实说没有，不伪装失败', () async {
      final result = await run('schedule.query', <String, Object>{
        'scope': 'today',
      });
      expect(result.status, ToolStatus.ok);
      expect(result.data!['count'], 0);
      expect(result.card.summary, contains('没有符合条件的日程'));
    });
  });

  group('schedule.update', () {
    test('确认的版本经执行器传到写入点，不能覆盖较新的修改', () async {
      final commands = services.scheduleCommands!;
      await commands.add(
        title: '周会',
        startDate: '2026-11-27',
        startTime: '11:00',
      );
      final selected = (await commands.store.loadState()).events.single;
      await commands.update(selected.id, note: '后来修改');
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'schedule.update',
          args: {'id': selected.id, 'startTime': '12:00'},
          ctx: ctx().copyWith(expectedSchedule: selected),
          scope: ExecutionScope.message('m1'),
        ),
      );
      expect(result.status, ToolStatus.failed);
      final latest = (await commands.store.loadState()).events.single;
      expect(latest.startTime, '11:00');
      expect(latest.note, '后来修改');
    });

    test('按关键词定位改标题与地点；未提及的开始/结束时刻原样保留', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '15:00',
        'endDate': '2026-11-27',
        'endTime': '16:00',
      });
      final updated = await run('schedule.update', <String, Object>{
        'keyword': '开会',
        'title': '项目会',
        'location': '线上',
      });
      expect(updated.status, ToolStatus.ok);
      expect(updated.card.summary, contains('已修改日程 · 项目会'));
      final state = await services.scheduleCommands!.store.loadState();
      expect(state.events.first.title, '项目会');
      expect(state.events.first.location, '线上');
      // ⚠️ T3：这次重构把开始/结束两侧的 containsKey 分支合并了；只改
      //   title / location 时时刻必须逐字段保持原样（静默丢时刻 = 回退）。
      expect(state.events.first.startDate, '2026-11-27');
      expect(state.events.first.startTime, '15:00');
      expect(state.events.first.endDate, '2026-11-27');
      expect(state.events.first.endTime, '16:00');

      final noChange = await run('schedule.update', <String, Object>{
        'keyword': '项目会',
      });
      expect(noChange.status, ToolStatus.failed);
    });

    test('只改 startDate → 开始/结束时刻原样保留（T3）', () async {
      await run('schedule.add', <String, Object>{
        'title': '评审',
        'startDate': '2026-11-28',
        'startTime': '15:00',
        'endDate': '2026-11-28',
        'endTime': '16:00',
      });
      final result = await run('schedule.update', <String, Object>{
        'keyword': '评审',
        'startDate': '2026-11-27',
      });
      expect(result.status, ToolStatus.ok);
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startDate, '2026-11-27');
      expect(event.startTime, '15:00', reason: '只改日期 → 时刻不动');
      expect(event.endDate, '2026-11-28');
      expect(event.endTime, '16:00', reason: '只改日期 → 结束时刻不动');
    });

    test('中文时刻直解、数字形回归：只改时刻不动日期', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '15:00',
      });
      final chinese = await run('schedule.update', <String, Object>{
        'keyword': '开会',
        'startTime': '下午四点',
      });
      expect(chinese.status, ToolStatus.ok);
      var event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startTime, '16:00');
      expect(event.startDate, '2026-11-27', reason: '没给日期 → 日期不动');

      final numeric = await run('schedule.update', <String, Object>{
        'keyword': '开会',
        'startTime': '17:30',
      });
      expect(numeric.status, ToolStatus.ok);
      event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startTime, '17:30', reason: '数字形回归不变');
    });

    test('时刻认不出 → 追问一次（标「时刻未定」），不静默改既有时刻', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-26',
        'startTime': '15:00',
      });
      final result = await run('schedule.update', <String, Object>{
        'keyword': '开会',
        'startTime': '下午六点',
      });
      expect(result.status, ToolStatus.needsInput);
      final ask = result.followUp! as MissingFieldFollowUp;
      expect(ask.field, 'startTime');
      final fields = <String, String>{
        for (final item in result.card.fields) item.label: item.value,
      };
      expect(fields['时刻'], '时刻未定');
      expect(fields['日期'], '2026-11-26', reason: '回显既有开始日');
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startTime, '15:00', reason: '不猜、不静默改时间');
      expect(event.startDate, '2026-11-26');
    });

    test('「晚上十二点」→ 既有开始日 +1、00:00 并明示；空串 = 改成全天', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-26',
        'startTime': '15:00',
      });
      final crossed = await run('schedule.update', <String, Object>{
        'keyword': '开会',
        'startTime': '晚上十二点',
      });
      expect(crossed.status, ToolStatus.ok);
      var event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startDate, '2026-11-27');
      expect(event.startTime, '00:00');
      expect(
        crossed.card.disclosures.map((item) => item.text).join(),
        contains('已记为明天 00:00'),
      );

      final cleared = await run('schedule.update', <String, Object>{
        'keyword': '开会',
        'startTime': '',
      });
      expect(cleared.status, ToolStatus.ok);
      event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startTime, isNull, reason: '空串 = 改成全天（既有口径）');
    });

    test('结束时刻中文直解：只给结束时刻时挂在既有结束日上', () async {
      await run('schedule.add', <String, Object>{
        'title': '评审',
        'startDate': '2026-11-27',
        'startTime': '15:00',
        'endDate': '2026-11-27',
        'endTime': '16:00',
      });
      final result = await run('schedule.update', <String, Object>{
        'keyword': '评审',
        'endTime': '下午五点半',
      });
      expect(result.status, ToolStatus.ok);
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.endDate, '2026-11-27');
      expect(event.endTime, '17:30');
    });

    test('取消重复（repeat → none）→ 专用失败提示，不改库（M5）', () async {
      // 重复日程「有 endTime、无 endDate」是 M1 合法形状；只取消重复会变成
      // 单场且形状非法 → 必须给专用提示，不复用「结束早于开始」。
      final created = await services.scheduleCommands!.add(
        title: '周会',
        startDate: '2026-11-27',
        startTime: '10:00',
        endTime: '11:00',
        repeat: 'weekly',
      );
      expect(created.ok, isTrue);

      final result = await run('schedule.update', <String, Object>{
        'keyword': '周会',
        'repeat': 'none',
      });
      expect(result.status, ToolStatus.failed);
      expect(
        result.card.failureReason,
        '取消重复后这场就是单场日程，有结束时刻就要配结束日期：'
        '先补一个结束日期，或把结束时刻清掉再取消重复。',
      );
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.repeat, 'weekly', reason: '失败不落库');
      expect(event.endTime, '11:00');
      expect(event.endDate, isNull);
    });

    test('数字形非法的开始时刻（25:00）→ 失败卡（errScheduleTimeInvalid）、不改库（M8）', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-26',
        'startTime': '15:00',
      });
      final bad = await run('schedule.update', <String, Object>{
        'keyword': '开会',
        'startTime': '25:00',
      });
      expect(bad.status, ToolStatus.failed);
      expect(
        bad.card.failureReason,
        '时刻要写成 HH:mm（24 小时制），比如 09:30 或 15:00。',
        reason: 'M8：update 侧数字形非法 → 既有失败卡原因（errScheduleTimeInvalid）',
      );
      final event =
          (await services.scheduleCommands!.store.loadState()).events.single;
      expect(event.startDate, '2026-11-26', reason: '失败不写库');
      expect(event.startTime, '15:00', reason: '不静默改既有时刻');
    });
  });

  group('schedule.delete', () {
    test('确认门前无变更', () async {
      await run('schedule.add', <String, Object>{
        'title': '要删的日程',
        'startDate': '2026-11-27',
      });
      final result = await run('schedule.delete', <String, Object>{
        'keyword': '要删',
      });
      expect(result.status, ToolStatus.confirmPending);
      expect(result.card.confirm, isNotNull);
      expect(result.card.confirm!.irreversible, contains('不可撤销'));
      final query = await run('schedule.query', <String, Object>{
        'scope': 'all',
        'keyword': '要删',
      });
      expect(query.data!['count'], 1);
    });

    test('确认后按绑定 id 删除', () async {
      final added = await run('schedule.add', <String, Object>{
        'title': '删除目标',
        'startDate': '2026-11-27',
      });
      final id = added.data!['id']! as String;
      final pending = await run('schedule.delete', <String, Object>{
        'keyword': '删除目标',
      });
      expect(pending.status, ToolStatus.confirmPending);
      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;
      final registered = executor.confirmations.byId(confirmationId)!;
      expect(registered.toolId, 'schedule.delete');
      expect(registered.targetId, id);

      final result = await run('schedule.delete', <String, Object>{
        ...registered.args,
        'id': registered.targetId!,
      }, confirmationId: confirmationId);
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('已删除'));
      expect(executor.confirmations.byId(confirmationId), isNull);
      final query = await run('schedule.query', <String, Object>{
        'scope': 'all',
        'keyword': '删除目标',
      });
      expect(query.data!['count'], 0);
    });

    test('关键词多命中 → 候选卡，不猜', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会 A',
        'startDate': '2026-11-27',
      });
      await run('schedule.add', <String, Object>{
        'title': '开会 B',
        'startDate': '2026-11-28',
      });
      final result = await run('schedule.delete', <String, Object>{
        'keyword': '开会',
      });
      expect(result.status, ToolStatus.candidates);
      expect(result.card.summary, contains('2 场'));
      expect(await eventCount(), 2);
    });
  });

  group('schedule.to_todo', () {
    test('内存包无 TodoCommands → 如实失败，不假报成功', () async {
      await run('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '15:00',
      });
      final result = await run('schedule.to_todo', <String, Object>{
        'keyword': '开会',
      });
      expect(result.status, ToolStatus.failed);
    });

    test('持久化路径：建待办、截止日=下一场、只建一次', () async {
      setDB(null);
      final store = FakeRawStore();
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      );
      final session = StorageSession(service);
      await session.load();
      final persisted = buildPersistedToolServices(session: session);
      final persistedExecutor = ToolExecutor(
        registry: buildDefaultToolRegistry(),
        ledger: ExecutionLedger(),
      );
      Future<ToolResult> runPersisted(
        String toolId,
        Map<String, Object> args,
      ) => persistedExecutor.execute(
        ToolInvocation(
          toolId: toolId,
          args: args,
          ctx: ToolContext(
            services: persisted,
            today: '2026-11-26',
            now: DateTime(2026, 11, 26, 9),
            messageId: 'm1',
          ),
          scope: ExecutionScope.message('m1'),
        ),
      );

      final added = await runPersisted('schedule.add', <String, Object>{
        'title': '开会',
        'startDate': '2026-11-27',
        'startTime': '15:00',
      });
      expect(added.status, ToolStatus.ok);
      final eventId = added.data!['id']! as String;

      final first = await runPersisted('schedule.to_todo', <String, Object>{
        'id': eventId,
      });
      expect(first.status, ToolStatus.ok);
      expect(first.card.summary, contains('已转成待办 · 开会'));
      final todoId = first.data!['todoId']! as String;
      expect(todoId, isNotEmpty);

      final todoState = await service.todoStore.loadState();
      final task = todoState.tasks.firstWhere((t) => t['id'] == todoId);
      expect(task['title'], '开会');
      // ⚠️ 待办存储形态的截止日键是 `dueISO`（不是 `dueDate`）。
      expect(task['dueISO'], '2026-11-27');
      expect(task['dueTime'], '15:00');
      expect(task['note'], contains('来自日程'));

      // 同一场第二次转 → 返回同一待办，不重复建。
      final second = await runPersisted('schedule.to_todo', <String, Object>{
        'id': eventId,
      });
      expect(second.status, ToolStatus.ok);
      expect(second.data!['todoId'], todoId);
      final todoState2 = await service.todoStore.loadState();
      expect(todoState2.tasks.where((t) => t['title'] == '开会'), hasLength(1));
    });
  });
}
