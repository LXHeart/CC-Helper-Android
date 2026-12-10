// ============================================================================
// test/agent/briefing_health_test.dart —— 简报健康块（P1-4）
// ----------------------------------------------------------------------------
//
// · 简报共六块（P1-4：睡眠 + 运动追加在末尾，原有四块顺序不动）；
// · 睡眠块：空态「还没有睡眠记录」；昨晚有记录 → 时长 + 起止时刻；
// 两条以上 →「较上次」变化；只有旧记录 → 明确「昨晚还没有记录」；
// · 运动块：无运动习惯 / 今天未打卡 →「今天还没运动」；今天已打卡 →
// 累计次数 / 分钟 + 连续天数；
// · 睡眠读失败 → 该块如实「读取失败」，其余块照常（不伪装为 0）。
// ============================================================================

import 'package:cc_helper_app/agent/briefing.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow;
import 'package:flutter_test/flutter_test.dart';

/// 频控存储（内存；记录已发过的本地日）。
class _MemoryFrequency implements BriefingFrequency {
  final Set<String> sent = <String>{};

  @override
  Future<bool> alreadySent(String dateKey) async => sent.contains(dateKey);

  @override
  Future<void> markSent(String dateKey) async {
    sent.add(dateKey);
  }
}

/// 读盘失败的睡眠仓储（抛 ToolReadException → 简报块如实「读取失败」）。
class _FailingSleepRepository implements SleepRepository {
  @override
  Future<List<SleepEntry>> list({
    String? dateKey,
    String? fromDate,
    String? toDate,
  }) async {
    throw const ToolReadException('睡眠读不出来');
  }

  @override
  Future<SleepEntry?> find(String id) async => null;

  @override
  Future<SleepEntry> add(SleepEntry entry) async => entry;

  @override
  Future<SleepEntry> update(SleepEntry entry) async => entry;

  @override
  Future<bool> remove(String id) async => true;

  @override
  Future<SleepEntry?> latest({String? dateKey}) async => null;
}

void main() {
  const today = '2026-12-09';
  const yesterday = '2026-12-08';

  ToolServices servicesWith({SleepRepository? sleep}) {
    final defaults = buildDefaultToolServices();
    return ToolServices(
      ledger: defaults.ledger,
      expiry: defaults.expiry,
      todo: defaults.todo,
      weight: defaults.weight,
      kit: defaults.kit,
      sleep: sleep ?? InMemorySleepRepository(),
      habitsCommands: defaults.habitsCommands,
    );
  }

  Future<Briefing> build(ToolServices services) => LocalBriefingBuilder(
    services: services,
    frequency: _MemoryFrequency(),
    clock: () => DateTime(2026, 12, 9, 9),
  ).build();

  BriefingItem block(Briefing briefing, String title) =>
      briefing.items.firstWhere((item) => item.title == title);

  SleepEntry entry({
    required String id,
    required String dateKey,
    required int minutes,
    int createdAt = 1,
  }) => SleepEntry(
    id: id,
    dateKey: dateKey,
    bedtime: '23:30',
    wakeTime: minutes == 450 ? '07:00' : '07:30',
    minutes: minutes,
    note: '',
    edited: false,
    createdAt: createdAt,
  );

  setUp(() {
    coreNow = () => DateTime(2026, 12, 9, 9);
  });

  group('简报六块', () {
    test('空库 → 六块，睡眠 / 运动为空态（不伪装数据）', () async {
      final briefing = await build(servicesWith());
      expect(briefing.items.length, 6);
      expect(briefing.items.map((item) => item.title).toList(), <String>[
        '物品',
        '今日记账',
        '待办',
        '瘦了么',
        '睡眠',
        '运动',
      ]);
      expect(block(briefing, '睡眠').detail, '还没有睡眠记录');
      expect(block(briefing, '运动').detail, '今天还没运动');
      expect(block(briefing, '睡眠').route, 'sleep');
      expect(block(briefing, '运动').route, 'habits');
    });

    test('昨晚有记录 → 时长 + 起止时刻', () async {
      final services = servicesWith();
      await services.sleep!.add(entry(id: 's1', dateKey: today, minutes: 450));
      final briefing = await build(services);
      expect(block(briefing, '睡眠').detail, '昨晚睡眠 7小时30分钟（23:30–07:00）');
    });

    test('两条 → 较上次变化（450 vs 510 = −1小时）', () async {
      final services = servicesWith();
      await services.sleep!.add(entry(id: 's1', dateKey: today, minutes: 450));
      await services.sleep!.add(
        entry(id: 's2', dateKey: yesterday, minutes: 510),
      );
      final briefing = await build(services);
      expect(
        block(briefing, '睡眠').detail,
        '昨晚睡眠 7小时30分钟（23:30–07:00） · 较上次 −1小时',
      );
    });

    test('只有旧记录 → 明确「昨晚还没有记录」', () async {
      final services = servicesWith();
      await services.sleep!.add(
        entry(id: 's2', dateKey: yesterday, minutes: 510),
      );
      final briefing = await build(services);
      expect(block(briefing, '睡眠').detail, contains('昨晚还没有记录'));
    });

    test('今天运动已打卡 → 累计次数 / 分钟 + 连续天数', () async {
      final services = buildDefaultToolServices();
      final commands = services.habitsCommands!;
      final created = await commands.create(name: '运动', kind: 'exercise');
      expect(created.ok, isTrue);
      final state = await commands.store.loadState();
      final habit = state.habits.singleWhere((h) => h.kind == 'exercise');
      await commands.checkInWithAmount(habit.id, amount: 30, count: 1);
      final briefing = await LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
        clock: () => DateTime(2026, 12, 9, 9),
      ).build();
      expect(block(briefing, '运动').detail, '今天运动 1 次 · 30 分钟 · 连续 1 天');
    });

    test('睡眠读失败 → 该块「读取失败」，其余块照常', () async {
      final briefing = await build(
        servicesWith(sleep: _FailingSleepRepository()),
      );
      expect(block(briefing, '睡眠').detail, contains('读取失败'));
      expect(block(briefing, '运动').detail, '今天还没运动');
    });
  });
}
