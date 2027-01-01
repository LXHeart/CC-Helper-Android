import 'package:cc_helper_app/chat/action_draft.dart';
import 'package:cc_helper_app/chat/schedule_draft.dart';
import 'package:cc_helper_app/chat/action_routing.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2027, 1, 1, 8, 23);
  ScheduleDraft schedule(Map<String, Object> values) => ScheduleDraft.decode({
    'kind': 'propose',
    'action': 'schedule.add',
    'fields': {'title': '讨论', 'startDate': '明天', ...values},
  }, now);
  ScheduleDraft patch(ScheduleDraft old, Map<String, Object> changes) =>
      ScheduleDraft.decode(
        {'kind': 'patch', 'changes': changes},
        now.add(const Duration(minutes: 1)),
        previous: old,
      );
  LedgerDraft ledger(Map<String, Object> values) => LedgerDraft.decode({
    'kind': 'propose',
    'action': 'ledger.add',
    'fields': values,
  }, now);

  test('已有待办授权不扩大到新用途，分开保存和撤权', () {
    const pool = ModelPoolConfig(
      assignments: {AiCapability.intent: 'local::vl'},
    );
    final old = ModelPoolConfig.decode(pool.withAiReminders(true).encode());
    expect(old.aiReminders, isTrue);
    expect(actionTopic(old, '把周会挪到周四，提前十分钟提醒'), isNull);
    expect(actionTopic(old, '记一笔交通支出'), isNull);
    final updated = ModelPoolConfig.decode(
      old.withActions({ActionScope.schedule, ActionScope.ledger}).encode(),
    );
    expect(updated.aiReminders, isFalse);
    expect(actionTopic(updated, '快到期的牛奶'), isNull);
    expect(actionTopic(updated, '找充电器'), isNull);
    final records = ModelPoolConfig.decode(
      updated.withActions({ActionScope.notes, ActionScope.expiry}).encode(),
    );
    expect(actionTopic(records, '快到期的牛奶'), ActionScope.expiry);
    expect(actionTopic(records, '找充电器'), ActionScope.notes);
    for (final words in ['删除笔记', '笔记和物品', '订阅到期', '物品到期提醒', '日程转笔记']) {
      expect(actionTopic(records, words), isNull);
    }
    expect(actionTopic(updated, '把周会挪到周四，提前十分钟提醒'), ActionScope.schedule);
    expect(actionTopic(updated, '昨天打车花了二十八，微信付的'), ActionScope.ledger);
    for (final words in [
      '设置餐饮预算八百',
      '查一下上月支出',
      '删除昨天的日程',
      '每月订阅三十元',
      '今天天气怎么样',
    ]) {
      expect(actionTopic(updated, words, prior: ActionScope.ledger), isNull);
    }
    expect(
      updated
          .copyWith(assignments: {AiCapability.intent: 'local::other'})
          .hasAiActions,
      isFalse,
    );
    expect(
      updated.sameTargets(updated.withActions({ActionScope.schedule}), [
        AiCapability.intent,
      ]),
      isFalse,
    );
  });
  test('预算、订阅与单笔记账分别授权，混合请求不能借其他用途外发', () {
    const pool = ModelPoolConfig(
      assignments: {AiCapability.intent: 'local::vl'},
    );
    final both = pool.withActions({
      ActionScope.budget,
      ActionScope.subscription,
      ActionScope.ledger,
    });
    for (final entry in {
      '这月餐饮预算八百元': ActionScope.budget,
      '每月报纸订阅十八元': ActionScope.subscription,
      '暂停报纸订阅': ActionScope.subscription,
      '查询到期订阅': ActionScope.subscription,
      '记一笔午餐十八元': ActionScope.ledger,
    }.entries) {
      final one = ModelPoolConfig.decode(
        pool.withActions({entry.value}).encode(),
      );
      expect(actionTopic(one, entry.key), entry.value);
      expect(actionTopic(both, entry.key), entry.value);
      expect(
        actionTopic(
          pool.withActions({...ActionScope.values}..remove(entry.value)),
          entry.key,
        ),
        isNull,
      );
    }
    for (final text in [
      '查询预算和订阅',
      '设置总预算还要记一笔',
      '暂停订阅并删除笔记',
      '订阅和体重',
      '记个账再设预算',
      '定时任务查订阅',
      '删除订阅',
      '提醒我看预算',
    ]) {
      expect(actionTopic(both, text), isNull, reason: text);
    }
    for (final scope in [ActionScope.budget, ActionScope.subscription]) {
      expect(actionTopic(both, '改成18元', prior: scope), scope);
      expect(actionTopic(both, '这月花了18元', prior: scope), ActionScope.ledger);
      expect(actionTopic(both, '微信', prior: scope), isNull);
    }
  });

  test('定时任务和工具箱须单独授权，不能借待办、日程或预算用途中转', () {
    const pool = ModelPoolConfig(
      assignments: {AiCapability.intent: 'local::vl'},
    );
    final all = pool.withActions(ActionScope.values.toSet());
    for (final e in {
      '每周一九点提醒我开会': ActionScope.task,
      '每周一的周会提前十分钟提醒': ActionScope.schedule,
      '每周日自动创建待办': ActionScope.task,
      '定时任务每月创建日程': ActionScope.task,
      '试运行定时任务': ActionScope.task,
      '计算个税': ActionScope.kit,
      '算一下三万块钱的房贷': ActionScope.kit,
      '5*3+6': ActionScope.kit,
      '查明天的农历': ActionScope.kit,
    }.entries) {
      expect(actionTopic(all, e.key), e.value, reason: e.key);
      expect(
        actionTopic(
          pool.withActions({...ActionScope.values}..remove(e.value)),
          e.key,
        ),
        isNull,
      );
    }
    for (final words in [
      '计算预算',
      '2027/01/01',
      '010-00000000',
      '定时任务记一笔花费',
      '定时任务查笔记',
      '工具箱和日程',
      '定时任务算一下个税',
      '计算体重记录',
      '每周提醒我订阅',
    ]) {
      expect(actionTopic(all, words), isNull, reason: words);
    }
    expect(
      actionTopic(all, '2027-02-01', prior: ActionScope.budget),
      ActionScope.budget,
    );
    expect(actionTopic(all, '暂停', prior: ActionScope.task), ActionScope.task);
    expect(
      actionTopic(all, '恢复', prior: ActionScope.subscription),
      ActionScope.subscription,
    );
  });

  test('健康用途独立授权，跨用途或原有敏感操作不交给单一模型', () {
    const pool = ModelPoolConfig(
      assignments: {AiCapability.intent: 'local::vl'},
    );
    final old = pool.withActions({
      ActionScope.notes,
      ActionScope.expiry,
      ActionScope.reminder,
    });
    for (final entry in {
      '记录体重': ActionScope.weight,
      '记录睡眠': ActionScope.sleep,
      '喝水300毫升': ActionScope.habit,
    }.entries) {
      expect(actionTopic(old, entry.key), isNull);
      final enabled = ModelPoolConfig.decode(
        pool.withActions({entry.value}).encode(),
      );
      expect(actionTopic(enabled, entry.key), entry.value);
      expect(actionTopic(enabled, '体重和睡眠'), isNull);
      expect(actionTopic(enabled, '删除睡眠记录'), isNull);
      expect(actionTopic(enabled, '撤销打卡'), isNull);
    }
    expect(actionTopic(old, '查我的体重笔记'), isNull);
    expect(actionTopic(old, '提醒我喝水'), ActionScope.reminder);
  });

  test('日程不虚构结束时间，明确全天才不需要时刻', () {
    final single = schedule({'startTime': '10:00'});
    final plan = single.check(now);
    expect(plan.args, {
      'title': '讨论',
      'startDate': '2027-01-02',
      'startTime': '10:00',
      'reminderMode': 'atDeadline',
    });
    expect(plan.remindAt, DateTime(2027, 1, 2, 10));
    expect(single.preview(plan), contains('时长未定'));
    expect(schedule({}).check(now).args, isEmpty);
    final full = patch(schedule({}), {'allDay': true}).check(now);
    expect(full.args['reminderMode'], 'off');
    expect(full.args.containsKey('startTime'), isFalse);
    final moved = patch(schedule({'allDay': true, 'endDate': '后天'}), {
      'startDate': '周四',
    }).check(now);
    expect(moved.args['startDate'], '2027-01-07');
    expect(moved.args['endDate'], '2027-01-08');
  });
  test('日程改口跨天，时长跟随，固定提醒保留原日期', () {
    final initial = schedule({
      'startTime': '23:40',
      'endDate': '后天',
      'endTime': '00:10',
      'reminderMode': 'custom',
      'reminderTime': '23:20',
    });
    final revised = patch(initial, {'shiftStartMinutes': 30}).check(now);
    expect(revised.args['startDate'], '2027-01-03');
    expect(revised.args['startTime'], '00:10');
    expect(revised.args['endDate'], '2027-01-03');
    expect(revised.args['endTime'], '00:40');
    expect(revised.remindAt, DateTime(2027, 1, 2, 23, 20));
  });
  test('日程补充时段后才计算提醒，不能使用迟到的确认', () {
    final initial = ScheduleDraft.decode({
      'kind': 'clarify',
      'action': 'schedule.add',
      'fields': {
        'title': '讨论',
        'startDate': '今天',
        'startTime': '02:00',
        'reminderMode': 'offset',
        'reminderOffset': '15m',
      },
      'missing': 'period',
    }, now);
    expect(initial.check(now).question, contains('上午'));
    final resolved = patch(initial, {'period': 'pm'});
    expect(resolved.check(now).remindAt, DateTime(2027, 1, 1, 13, 45));
    expect(resolved.check(DateTime(2027, 1, 1, 13, 46)).args, isEmpty);
  });
  test('重复日程不把结束时刻变成系列终点，拒绝无法表达的组合', () {
    final weekly = schedule({
      'startTime': '14:00',
      'durationMinutes': 45,
      'repeat': 'weekly',
    }).check(now);
    expect(weekly.args['endTime'], '14:45');
    expect(weekly.args.containsKey('endDate'), isFalse);
    expect(weekly.args['repeat'], 'weekly');
    for (final values in <Map<String, Object>>[
      {'startTime': '25:60'},
      {'endTime': '11:00'},
      {'startTime': '10:00', 'endTime': '09:59'},
      {'startTime': '10:00', 'durationMinutes': 30, 'endTime': '11:00'},
      {'startTime': '10:00', 'estimatedMinutes': 22},
      {'startTime': '10:00', 'allDay': true},
      {'startTime': '23:50', 'durationMinutes': 30, 'repeat': 'weekly'},
      {
        'startTime': '10:00',
        'repeat': 'daily',
        'reminderMode': 'offset',
        'reminderOffset': '15m',
      },
      {
        'startTime': '10:00',
        'repeat': 'monthly',
        'reminderMode': 'custom',
        'reminderTime': '09:00',
      },
    ]) {
      expect(
        schedule(values).check(now).args,
        isEmpty,
        reason: values.toString(),
      );
    }
  });
  test('记账禁止舍入、方向冲突、未来日期和未知分类，拒绝额外字段', () {
    for (final values in <Map<String, Object>>[
      {'amount': 0},
      {'amount': -1},
      {'amount': 0.123},
      {'amount': 10000000},
      {'date': '明天'},
      {'category': '未知'},
      {'direction': 'income'},
      {'note': '长' * 51},
    ]) {
      expect(
        ledger({'amount': 28, 'category': '交通', ...values}).check(now).args,
        isEmpty,
        reason: values.toString(),
      );
    }
    expect(() => ledger({'amount': '28'}), throwsFormatException);
    expect(() => ledger({'amountFen': 2800}), throwsFormatException);
    expect(() => ledger({'confirmed': true}), throwsFormatException);
    final item = ledger({'amount': 0.01, 'category': '工资'});
    expect(item.preview(item.check(now)), contains('0.01'));
    expect(item.check(now).args['direction'], 'income');
  });
}
