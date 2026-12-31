// ============================================================================
// test/notify/expiry_check_test.dart —— 物品到期巡检（设置项：提前 N 天）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2B.md
//     §3 步骤 9（:111-116）与 §4 步骤 9 测试行（:138-139）；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第四章 §5 :617 / §9-C5 :678（提前 N 天、默认 3 天；每天首次打开 APP
//     检查一次；有到期物品就提醒、没有就不提醒；同一物品同一天不重复提醒）。
//
// 【覆盖】
//   A  resolveExpiryCheckAheadDays：字符串闭集（'3' → 3；null / 'abc' /
//      闭集外 / num → 默认 3）；SettingsState 默认值 3 与 copyWith；
//   B  expiryCheckDue：频控日为昨天 → 该检查、为今天 → 不检查（注入时钟，
//      含跨午夜）；
//   C  expiryCheckCandidates：设置 3 天时剩余 0/1/3 天入选，剩余 4 天 /
//      已过期 / 无效日期不入选，按到期日升序；已归档 / 先别提醒不入选；
//   D  expiryCheckMessage / expiryCheckPayloadOf：标题含件数与提前天数、
//      正文最多前 3 件名称与剩余天数、超过 3 件不逐件点名；载荷形态；
//   E  runExpiryCheckOnce：频控、无物品照写频控日、有物品恰发一条、
//      免打扰 / 通知总开关关闭不发不写、读失败不发不写下一次重试、
//      通知被拒不补发且频控日照写。
//
// ⚠️ 本步不运行测试（流程统一串行执行）。时钟全部注入（2026-12-14 本地
//   日），不碰真实时钟；「发送 / 写频控日 / 读物品」全是注入的闭包，
//   本模块不读存储、不发通知。
// ============================================================================

import 'package:cc_helper_app/agent/domain_models.dart' show ExpiryRecord;
import 'package:cc_helper_app/notify/expiry_check.dart';
import 'package:cc_helper_app/notify/reminder_scheduler.dart' show AlertPayload;
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:flutter_test/flutter_test.dart';

// ---------------------------------------------------------------------------
// 夹具
// ---------------------------------------------------------------------------

/// 固定「今天」= 2026-12-14（本地日；不进真实时钟）。
final DateTime _today = DateTime(2026, 12, 14, 9, 0);

/// 造一件物品（默认直填最近日期的到期日；[noExpiry] = 三组日期全空）。
ExpiryRecord _item(
  String id,
  String name, {
  int days = 0,
  bool noExpiry = false,
  String? directExpiryDate,
  String? productionDate,
  int? shelfLifeValue,
  String? shelfLifeUnit,
  String? ackAt,
  String? handledAt,
}) {
  final expiry = noExpiry
      ? null
      : directExpiryDate ??
            (productionDate == null
                ? '2026-12-${(14 + days).toString().padLeft(2, '0')}'
                : null);
  return ExpiryRecord(
    id: id,
    name: name,
    categoryId: 'c_food',
    categoryName: '食品',
    directExpiryDate: expiry,
    productionDate: productionDate,
    shelfLifeValue: shelfLifeValue,
    shelfLifeUnit: shelfLifeUnit,
    ackAt: ackAt,
    handledAt: handledAt,
  );
}

/// 一次巡检的全部注入面（记录调用次数与内容）。
class _Fixture {
  _Fixture({
    List<ExpiryRecord>? records,
    this.sendResult = true,
    this.readError,
    this.markError,
  }) : records = records ?? <ExpiryRecord>[];

  final List<ExpiryRecord> records;
  bool sendResult;
  Object? readError;
  Object? markError;

  int readCount = 0;
  final List<AlertPayload> sent = <AlertPayload>[];
  final List<String> marked = <String>[];

  Future<ExpiryCheckOutcome> run({
    DateTime? now,
    int aheadDays = 3,
    String? sentDateKey,
    bool notifyEnabled = true,
    bool dndActiveNow = false,
  }) {
    return runExpiryCheckOnce(
      now: now ?? _today,
      aheadDays: aheadDays,
      sentDateKey: sentDateKey,
      notifyEnabled: notifyEnabled,
      dndActiveNow: dndActiveNow,
      readItems: () async {
        readCount += 1;
        final error = readError;
        if (error != null) throw error;
        return records;
      },
      send: (AlertPayload payload) async {
        sent.add(payload);
        return sendResult;
      },
      markSent: (String dateKey) async {
        final error = markError;
        if (error != null) throw error;
        marked.add(dateKey);
      },
    );
  }
}

class _CountedExpiry extends ExpiryRecord {
  _CountedExpiry(int index)
      : super(id: '$index', name: '样本', categoryId: 'food', categoryName: '食品');

  int reads = 0;
  @override
  String get directExpiryDate {
    reads++;
    return '2026-12-${14 + int.parse(id) % 4}';
  }
}

void main() {
  test('CC-0058 一万件物品每个直接日期只读一次，按日期稳定排序', () {
    final records = List.generate(10000, _CountedExpiry.new);
    final result = expiryCheckCandidates(records: records, today: _today, aheadDays: 3);
    expect(result.map((item) => item.id), [
      for (var day = 0; day < 4; day++)
        for (var i = day; i < 10000; i += 4) '$i',
    ]);
    expect(records.every((record) => record.reads == 1), isTrue);
  });

  group('A · 提前天数解析（字符串闭集，默认 3）', () {
    test('闭集内字符串原样解析', () {
      expect(kDefaultExpiryCheckAheadDays, 3);
      expect(kExpiryCheckAheadOptions, <int>[1, 3, 7, 14, 30]);
      expect(resolveExpiryCheckAheadDays('1'), 1);
      expect(resolveExpiryCheckAheadDays('3'), 3, reason: "'3' → 3");
      expect(resolveExpiryCheckAheadDays('7'), 7);
      expect(resolveExpiryCheckAheadDays('14'), 14);
      expect(resolveExpiryCheckAheadDays('30'), 30);
    });

    test('null / 解析失败 / 闭集外 / num 一律回默认 3（不猜）', () {
      expect(resolveExpiryCheckAheadDays(null), 3);
      expect(resolveExpiryCheckAheadDays('abc'), 3);
      expect(resolveExpiryCheckAheadDays(''), 3);
      expect(resolveExpiryCheckAheadDays('5'), 3, reason: '5 不在闭集里');
      expect(resolveExpiryCheckAheadDays('9'), 3, reason: '9 不在闭集里');
      expect(
        resolveExpiryCheckAheadDays(7),
        3,
        reason: '字符串闭集口径：num 不认（不照抄 resolveExpiryThreshold）',
      );
    });

    test('SettingsState 默认 3，copyWith 可改', () {
      const state = SettingsState(loading: false);
      expect(state.expiryCheckAheadDays, 3);
      expect(state.copyWith(expiryCheckAheadDays: 14).expiryCheckAheadDays, 14);
      expect(
        state.copyWith(threshold: 30).expiryCheckAheadDays,
        3,
        reason: '与临期阈值是两套字段，互不影响',
      );
    });
  });

  group('B · 频控（本地自然日，含跨午夜）', () {
    test('频控日为昨天 → 该检查；为今天 → 不检查；null → 该检查', () {
      expect(expiryCheckDue(now: _today, sentDateKey: null), isTrue);
      expect(
        expiryCheckDue(now: _today, sentDateKey: '2026-12-13'),
        isTrue,
        reason: '昨天检查过 → 今天该检查',
      );
      expect(
        expiryCheckDue(now: _today, sentDateKey: '2026-12-14'),
        isFalse,
        reason: '今天检查过 → 当天不再检查',
      );
    });

    test('跨午夜：23:59 检查过，00:01 是新的一天 → 重新检查', () {
      final lateNight = DateTime(2026, 12, 14, 23, 59);
      final afterMidnight = DateTime(2026, 12, 15, 0, 1);
      expect(
        expiryCheckDue(now: lateNight, sentDateKey: '2026-12-14'),
        isFalse,
      );
      expect(
        expiryCheckDue(now: afterMidnight, sentDateKey: '2026-12-14'),
        isTrue,
      );
    });
  });

  group('C · 候选筛选（复用 statusOf；按到期日升序）', () {
    test('设置 3 天：剩余 0/1/3 天入选，4 天 / 已过期 / 无效不入选', () {
      final records = <ExpiryRecord>[
        _item('milk', '牛奶', days: 1),
        _item('bread', '面包', days: 3),
        _item('juice', '果汁', days: 4),
        _item('old', '过期酸奶', days: -1),
        _item('nodate', '无日期', noExpiry: true),
        _item('today', '今天到期的豆腐', days: 0),
        _item(
          'yogurt',
          '生产日期推算的酸奶',
          productionDate: '2026-12-01',
          shelfLifeValue: 15,
          shelfLifeUnit: 'd',
        ),
      ];

      final picked = expiryCheckCandidates(
        records: records,
        today: _today,
        aheadDays: 3,
      );
      expect(
        picked.map((ExpiryRecord record) => record.id).toList(),
        <String>['today', 'milk', 'yogurt', 'bread'],
        reason:
            '剩余 0/1/2/3 天入选，按有效到期日从早到晚；'
            '4 天 / 已过期 / 无效日期不入选',
      );
    });

    test('提前天数取设置值：改成 7 天时剩余 4 天也入选', () {
      final picked = expiryCheckCandidates(
        records: <ExpiryRecord>[
          _item('milk', '牛奶', days: 1),
          _item('juice', '果汁', days: 4),
        ],
        today: _today,
        aheadDays: 7,
      );
      expect(picked.map((ExpiryRecord record) => record.id).toList(), <String>[
        'milk',
        'juice',
      ]);
    });

    test('提前 7 天：刚好到阈值入选，超过一天排除', () {
      final picked = expiryCheckCandidates(
        records: <ExpiryRecord>[
          _item('exact', '刚好七天的牛奶', days: 7),
          _item('over', '还有八天的果汁', days: 8),
        ],
        today: _today,
        aheadDays: 7,
      );
      expect(picked.map((ExpiryRecord record) => record.id).toList(), <String>[
        'exact',
      ]);
    });

    test('已归档 / 先别提醒的物品不入选（不越过用户意图）', () {
      final picked = expiryCheckCandidates(
        records: <ExpiryRecord>[
          _item('milk', '牛奶', days: 1),
          _item('archive', '已处理的面包', days: 2, handledAt: '2026-12-10'),
          _item('silent', '先别提醒的酸奶', days: 2, ackAt: '2026-12-14'),
        ],
        today: _today,
        aheadDays: 3,
      );
      expect(picked.map((ExpiryRecord record) => record.id).toList(), <String>[
        'milk',
      ]);
    });
  });

  group('D · 汇总文案与通知载荷', () {
    test('标题含件数与提前天数，正文最多前 3 件名称与剩余天数', () {
      final message = expiryCheckMessage(
        items: <ExpiryRecord>[
          _item('milk', '牛奶', days: 1),
          _item('yogurt', '酸奶', days: 2),
          _item('bread', '面包', days: 3),
        ],
        today: _today,
        aheadDays: 3,
      );
      expect(message.title, '有 3 件物品将在 3 天内到期');
      expect(message.body, '牛奶：还剩 1 天\n酸奶：还剩 2 天\n面包：还剩 3 天');
    });

    test('超过 3 件：前 3 件点名，其余只给件数（不逐件点名）', () {
      final message = expiryCheckMessage(
        items: <ExpiryRecord>[
          _item('a', '牛奶', days: 1),
          _item('b', '酸奶', days: 2),
          _item('c', '面包', days: 2),
          _item('d', '果汁', days: 3),
        ],
        today: _today,
        aheadDays: 3,
      );
      expect(message.title, '有 4 件物品将在 3 天内到期');
      expect(message.body, contains('牛奶：还剩 1 天'));
      expect(message.body, contains('面包：还剩 2 天'));
      expect(message.body, isNot(contains('果汁')), reason: '最多前 3 件点名');
      expect(message.body, contains('……共 4 件'));
    });

    test('今天到期用既有「今天到期」文案；空列表不产生提醒文案', () {
      final message = expiryCheckMessage(
        items: <ExpiryRecord>[_item('tofu', '豆腐', days: 0)],
        today: _today,
        aheadDays: 3,
      );
      expect(message.body, '豆腐：今天到期');
      expect(
        expiryCheckMessage(
          items: const <ExpiryRecord>[],
          today: _today,
          aheadDays: 3,
        ).body,
        '',
      );
    });

    test('载荷走既有 AlertPayload 形态（合成 itemId + 固定档位）', () {
      const message = ExpiryCheckMessage(
        title: '有 2 件物品将在 3 天内到期',
        body: 'a\nb',
      );
      final payload = expiryCheckPayloadOf(
        message: message,
        dateKey: '2026-12-14',
      );
      expect(payload.itemId, kExpiryCheckAlertItemId);
      expect(payload.itemId, isNotEmpty);
      expect(payload.dateKey, '2026-12-14');
      expect(payload.title, message.title);
      expect(payload.body, message.body);
      expect(payload.bucket, kExpiryCheckPushBucket);
    });
  });

  group('E · 一次巡检（注入副作用）', () {
    test('频控日 = 今天 → 不读物品、不发、不写', () async {
      final fixture = _Fixture(records: <ExpiryRecord>[_item('milk', '牛奶')]);
      final outcome = await fixture.run(sentDateKey: '2026-12-14');
      expect(outcome.verdict, ExpiryCheckVerdict.notDue);
      expect(fixture.readCount, 0, reason: '今天已检查过 → 不读物品');
      expect(fixture.sent, isEmpty);
      expect(fixture.marked, isEmpty);
      expect(outcome.consumesToday, isFalse);
    });

    test('没有到期物品 → 不发提醒，但当天写频控日；同日第二次不再检查', () async {
      final fixture = _Fixture(
        records: <ExpiryRecord>[
          _item('juice', '果汁', days: 4),
          _item('old', '过期酸奶', days: -1),
        ],
      );
      final outcome = await fixture.run();
      expect(outcome.verdict, ExpiryCheckVerdict.noItems);
      expect(fixture.sent, isEmpty, reason: '没有到期物品 → 不提醒');
      expect(fixture.marked, <String>['2026-12-14'], reason: '频控日照写');
      expect(outcome.consumesToday, isTrue);

      final again = await fixture.run(sentDateKey: fixture.marked.single);
      expect(again.verdict, ExpiryCheckVerdict.notDue);
      expect(fixture.readCount, 1, reason: '同日第二次进入前台不再检查');
      expect(fixture.sent, isEmpty);
    });

    test('有到期物品 → 恰发一条汇总提醒且文案含件数，频控日照写', () async {
      final fixture = _Fixture(
        records: <ExpiryRecord>[
          _item('milk', '牛奶', days: 1),
          _item('bread', '面包', days: 3),
        ],
      );
      final outcome = await fixture.run();
      expect(outcome.verdict, ExpiryCheckVerdict.sent);
      expect(outcome.delivered, isTrue);
      expect(outcome.candidateCount, 2);
      expect(fixture.sent, hasLength(1), reason: '一条汇总，不是每件一条');
      final payload = fixture.sent.single;
      expect(payload.title, '有 2 件物品将在 3 天内到期');
      expect(payload.title, contains('2 件'), reason: '文案含件数');
      expect(payload.body, contains('牛奶：还剩 1 天'));
      expect(payload.dateKey, '2026-12-14');
      expect(fixture.marked, <String>['2026-12-14']);
    });

    test('免打扰窗口内 → 不发、不写频控日；窗口结束后下一次检查送达', () async {
      final fixture = _Fixture(
        records: <ExpiryRecord>[_item('milk', '牛奶', days: 1)],
      );
      final deferred = await fixture.run(dndActiveNow: true);
      expect(deferred.verdict, ExpiryCheckVerdict.deferredDnd);
      expect(fixture.sent, isEmpty);
      expect(fixture.marked, isEmpty, reason: '免打扰内不写频控日');
      expect(deferred.consumesToday, isFalse);

      final delivered = await fixture.run(dndActiveNow: false);
      expect(delivered.verdict, ExpiryCheckVerdict.sent);
      expect(fixture.sent, hasLength(1), reason: '条件解除后的下一次检查送达');
      expect(fixture.marked, <String>['2026-12-14']);
    });

    test('通知总开关关闭 → 不发、不写频控日；打开后下一次检查送达', () async {
      final fixture = _Fixture(
        records: <ExpiryRecord>[_item('milk', '牛奶', days: 1)],
      );
      final deferred = await fixture.run(notifyEnabled: false);
      expect(deferred.verdict, ExpiryCheckVerdict.deferredNotifyOff);
      expect(fixture.readCount, 0, reason: '开关关 → 连物品都不读');
      expect(fixture.sent, isEmpty);
      expect(fixture.marked, isEmpty);

      final delivered = await fixture.run(notifyEnabled: true);
      expect(delivered.verdict, ExpiryCheckVerdict.sent);
      expect(fixture.sent, hasLength(1));
    });

    test('物品读失败 → 不发、不写频控日；下一次进入前台重试成功', () async {
      final fixture = _Fixture(
        records: <ExpiryRecord>[_item('milk', '牛奶', days: 1)],
        readError: StateError('物品读取失败'),
      );
      final failed = await fixture.run();
      expect(failed.verdict, ExpiryCheckVerdict.deferredReadFailed);
      expect(fixture.sent, isEmpty);
      expect(fixture.marked, isEmpty, reason: '读失败不伪装成没有到期物品');
      expect(failed.consumesToday, isFalse);

      fixture.readError = null;
      final retried = await fixture.run();
      expect(retried.verdict, ExpiryCheckVerdict.sent);
      expect(fixture.readCount, 2, reason: '下一次进入前台重试');
      expect(fixture.sent, hasLength(1));
    });

    test('通知被拒 / 发送失败 → 不补发，频控日照写（当天不再重试刷屏）', () async {
      final fixture = _Fixture(
        records: <ExpiryRecord>[_item('milk', '牛奶', days: 1)],
        sendResult: false,
      );
      final failed = await fixture.run();
      expect(failed.verdict, ExpiryCheckVerdict.sendFailed);
      expect(failed.delivered, isFalse);
      expect(fixture.marked, <String>['2026-12-14'], reason: '频控日照写');
      expect(failed.consumesToday, isTrue);

      final again = await fixture.run(sentDateKey: fixture.marked.single);
      expect(again.verdict, ExpiryCheckVerdict.notDue);
      expect(fixture.sent, hasLength(1), reason: '不补发、不重试刷屏');
    });

    test('发送抛异常 → 按发送失败处理，不向上抛', () async {
      final fixture = _Fixture(
        records: <ExpiryRecord>[_item('milk', '牛奶', days: 1)],
      );
      final outcome = await runExpiryCheckOnce(
        now: _today,
        aheadDays: 3,
        sentDateKey: null,
        notifyEnabled: true,
        dndActiveNow: false,
        readItems: () async => fixture.records,
        send: (AlertPayload payload) async => throw StateError('平台异常'),
        markSent: (String dateKey) async {
          fixture.marked.add(dateKey);
        },
      );
      expect(outcome.verdict, ExpiryCheckVerdict.sendFailed);
      expect(fixture.marked, <String>['2026-12-14']);
    });

    test('频控日写失败不改变裁决（调用方用进程内兜底）', () async {
      final fixture = _Fixture(
        records: <ExpiryRecord>[_item('milk', '牛奶', days: 1)],
        markError: StateError('偏好写失败'),
      );
      final outcome = await fixture.run();
      expect(outcome.verdict, ExpiryCheckVerdict.sent);
      expect(fixture.marked, isEmpty, reason: '写失败如实没写');
    });
  });
}
