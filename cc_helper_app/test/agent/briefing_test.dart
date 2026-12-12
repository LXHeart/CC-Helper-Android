// ============================================================================
// test/agent/briefing_test.dart —— 今日简报（F9.3 口径逐项 + 频控）
// ----------------------------------------------------------------------------
// 依据：docs/requirements/project/prd.md **F9.3**（四概览字段与聚合口径 · 权威）
//       + docs/requirements/project/prd.md F9.4（空态与历史区分）
//       + docs/requirements/project/prd.md F9.5（读取失败不伪装为 0）
//       + docs/android/requirements/proactive.md §2（每自然日一次 / 本地聚合 / 不依赖 LLM）
//
// 【覆盖】
//   · 物品：0 条 / 已过期+即将到期+管理中（F9.3「管理中」= 未处理的**全部**物品）；
//   · 记账：**整数分累加**后再格式化（两位小数）；笔数含收入与支出；
//   · 待办：今日到期 / 已逾期（不含已完成）；
//   · 体重：0 条 / 仅 1 条（隐藏「较上次」）/ 有历史无今日（明确「今天还没记」）/
//     两条以上（整数克相减 → 1 位小数 + 符号）；
//   · 某块读失败 → **如实标「读取失败」**，其余块照常（**不伪装为 0**）；
//   · 频控：同日不重发 / 换日可再发。
// ============================================================================

import 'package:cc_helper_app/agent/briefing.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/memory/weekly_summary.dart';
import 'package:flutter_test/flutter_test.dart';

/// 频控存储（**内存**；记录已发过的本地日）。
class _MemoryFrequency implements BriefingFrequency {
  final Set<String> sent = <String>{};

  @override
  Future<bool> alreadySent(String dateKey) async => sent.contains(dateKey);

  @override
  Future<void> markSent(String dateKey) async {
    sent.add(dateKey);
  }
}

/// 读盘失败的仓储（**抛 ToolReadException** → 工具层的失败口径）。
class _FailingLedgerRepository implements LedgerRepository {
  @override
  Future<List<LedgerRecord>> list({
    String? monthKey,
    String? dateKey,
    LedgerDirection? direction,
    String? keyword,
  }) async {
    throw const ToolReadException('账目读不出来');
  }

  @override
  Future<LedgerRecord?> find(String id) async => null;

  @override
  Future<LedgerRecord> add(LedgerRecord record) async => record;

  @override
  Future<LedgerRecord> update(LedgerRecord record) async => record;

  @override
  Future<bool> remove(String id) async => false;

  @override
  Future<void> clear() async {}
}

/// 读盘失败的保质期仓储。
class _FailingExpiryRepository implements ExpiryRepository {
  @override
  Future<List<ExpiryRecord>> list({
    String? status,
    String? categoryId,
    String? keyword,
    int? withinDays,
    bool includeHandled = false,
    int? limit = 50,
  }) async {
    throw const ToolReadException('物品读不出来');
  }

  @override
  Future<ExpiryCounts> stats({String? categoryId}) async {
    throw const ToolReadException('物品读不出来');
  }

  @override
  Future<ExpiryRecord?> find(String id) async => null;

  @override
  Future<List<ExpiryRecord>> findByKeyword(
    String keyword, {
    int limit = 20,
  }) async => <ExpiryRecord>[];

  @override
  Future<ExpiryRecord> add(ExpiryRecord record) async => record;

  @override
  Future<ExpiryRecord> update(ExpiryRecord record) async => record;

  @override
  Future<bool> remove(String id) async => false;

  @override
  Future<List<ExpiryCategory>> categories() async => <ExpiryCategory>[];

  @override
  Future<ExpiryCategory> addCategory(String name) async =>
      const ExpiryCategory(id: 'c_x', name: 'x');

  @override
  Future<ExpiryCategory> renameCategory(String id, String name) async =>
      const ExpiryCategory(id: 'c_x', name: 'x');

  @override
  Future<bool> removeCategory(String id) async => false;
}

/// 今天的日期串（**agent 层时钟链**：`todayIso`）。
String _today() => todayIsoOf();

/// `todayIso` 的薄封装（避免测试里再 import 一处）。
String todayIsoOf() {
  final now = DateTime.now();
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  return '${now.year}-$month-$day';
}

/// 某天之后的日期串。
String _dateOf(DateTime day) {
  final month = day.month.toString().padLeft(2, '0');
  final date = day.day.toString().padLeft(2, '0');
  return '${day.year}-$month-$date';
}

void main() {
  group('今日简报 · F9.3 六概览口径', () {
    test('物品 0 条 → 三数都是 0（**不是**读取失败）', () async {
      final services = buildDefaultToolServices();
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();
      final item = briefing.items.first;
      expect(item.title, '物品');
      expect(item.detail, '已过期 0 件 · 即将到期 0 件 · 管理中 0 件');
      expect(item.state, BriefingBlockState.ok);
    });

    test('P1-2 + P1-4：有本周摘要时在体重块后插入「本周回顾」一块；无摘要时保持原六块', () async {
      final services = buildDefaultToolServices();
      final withSummary = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
        weeklySummary: const WeeklySummary(
          weekStart: '2026-12-07',
          lines: <String>['新增待办 5 项 · 完成 3 项', '习惯打卡 4 次'],
          generatedAt: 1,
        ),
      );
      final briefing = await withSummary.build();
      // P1-4：基础六块（物品 / 记账 / 待办 / 体重 / 睡眠 / 运动）+ 本周回顾 = 七块；
      // 「本周回顾」插在体重块后（下标 4），睡眠 / 运动仍在末尾。
      expect(briefing.items, hasLength(7));
      expect(briefing.items[4].title, '本周回顾');
      expect(briefing.items[4].detail, contains('新增待办 5 项'));
      expect(briefing.items[4].detail, contains('习惯打卡 4 次'));
      expect(briefing.items[4].route, 'memory');
      expect(briefing.items[5].title, '睡眠');
      expect(briefing.items[6].title, '运动');

      final withoutSummary = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      expect((await withoutSummary.build()).items, hasLength(6));
    });

    test('物品：已过期 / 即将到期 / 管理中（F9.3「管理中」= 未处理的全部物品）', () async {
      final today = DateTime.now();
      final services = buildDefaultToolServices();
      // 一件已过期（-2 天）、一件即将到期（2 天）、一件时间充足（30 天）、
      // 一件**日期无效**（三组日期皆空 → 正常业务状态，仍计入管理中）。
      await services.expiry.add(
        ExpiryRecord(
          id: 'E1',
          name: '过期牛奶',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: _dateOf(today.subtract(const Duration(days: 2))),
        ),
      );
      await services.expiry.add(
        ExpiryRecord(
          id: 'E2',
          name: '快过期酸奶',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: _dateOf(today.add(const Duration(days: 2))),
        ),
      );
      await services.expiry.add(
        ExpiryRecord(
          id: 'E3',
          name: '新米',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: _dateOf(today.add(const Duration(days: 30))),
        ),
      );
      await services.expiry.add(
        const ExpiryRecord(
          id: 'E4',
          name: '没填期限',
          categoryId: 'c_food',
          categoryName: '食品',
        ),
      );

      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();
      final item = briefing.items.first;
      // 已过期 1 / 即将到期 1 / 管理中 = 1+1+1+1 = 4（含日期无效 · F9.3）。
      expect(item.detail, '已过期 1 件 · 即将到期 1 件 · 管理中 4 件');
    });

    test('今日记账：**整数分累加** → 两位小数；笔数含收入与支出', () async {
      final services = buildDefaultToolServices();
      final today = _today();
      await services.ledger.add(
        LedgerRecord(
          id: 'L1',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: today,
        ),
      );
      await services.ledger.add(
        LedgerRecord(
          id: 'L2',
          amountCents: 1250,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: today,
        ),
      );
      await services.ledger.add(
        LedgerRecord(
          id: 'L3',
          amountCents: 10000,
          direction: LedgerDirection.income,
          categoryId: 'salary',
          categoryName: '工资',
          dateKey: today,
        ),
      );
      // 昨天的账**不计入今日**。
      await services.ledger.add(
        LedgerRecord(
          id: 'L4',
          amountCents: 999,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: _dateOf(DateTime.now().subtract(const Duration(days: 1))),
        ),
      );

      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();
      final item = briefing.items[1];
      expect(item.title, '今日记账');
      expect(item.detail, '支出 47.50 · 收入 100.00 · 3 笔');
    });

    test('待办：今日到期 / 已逾期（**不含已完成**）', () async {
      final services = buildDefaultToolServices();
      final today = DateTime.now();
      await services.todo.add(
        TodoRecord(id: 'T1', title: '今天到期', dueDate: _dateOf(today)),
      );
      await services.todo.add(
        TodoRecord(
          id: 'T2',
          title: '早就过期了',
          dueDate: _dateOf(today.subtract(const Duration(days: 3))),
        ),
      );
      await services.todo.add(
        TodoRecord(
          id: 'T3',
          title: '已完成的不算',
          dueDate: _dateOf(today),
          completedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      await services.todo.add(const TodoRecord(id: 'T4', title: '没定日期的不算'));

      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();
      final item = briefing.items[2];
      expect(item.title, '待办');
      expect(item.detail, '今日到期 1 项 · 已逾期 1 项');
    });

    test('体重 0 条 → 「还没有体重记录」（**不是 0 体重**）', () async {
      final services = buildDefaultToolServices();
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();
      final item = briefing.items[3];
      expect(item.title, '瘦了么');
      expect(item.detail, '还没有体重记录');
    });

    test('体重**仅 1 条** → 显示日期与体重，**不显示**较上次', () async {
      final services = buildDefaultToolServices();
      await services.weight.add(
        WeightEntry(
          id: 'W1',
          grams: 62500,
          dateKey: _dateOf(DateTime.now().subtract(const Duration(days: 2))),
        ),
      );

      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();
      final item = briefing.items[3];
      expect(item.detail, contains('上次记录 62.5公斤'));
      expect(item.detail, contains('今天还没记'));
      expect(item.detail, isNot(contains('较上次')), reason: '少于 2 条 → 隐藏该行');
    });

    test('体重**有历史无今日** → 「上次记录」+ 实际日期 + 明确今天还没记', () async {
      final services = buildDefaultToolServices();
      await services.weight.add(
        WeightEntry(
          id: 'W1',
          grams: 62500,
          dateKey: _dateOf(DateTime.now().subtract(const Duration(days: 5))),
        ),
      );
      await services.weight.add(
        WeightEntry(
          id: 'W2',
          grams: 62000,
          dateKey: _dateOf(DateTime.now().subtract(const Duration(days: 2))),
        ),
      );

      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();
      final item = briefing.items[3];
      expect(item.detail, contains('上次记录 62.0公斤'));
      expect(item.detail, contains('今天还没记'));
      expect(item.detail, contains('较上次 -0.5公斤'), reason: '整数克相减 → 1 位小数');
    });

    test('体重**今天有记录** → 「今日体重」；两条以上给「较上次」', () async {
      final services = buildDefaultToolServices();
      await services.weight.add(
        WeightEntry(
          id: 'W1',
          grams: 62000,
          dateKey: _dateOf(DateTime.now().subtract(const Duration(days: 1))),
        ),
      );
      await services.weight.add(
        WeightEntry(id: 'W2', grams: 62300, dateKey: _today()),
      );

      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();
      final item = briefing.items[3];
      expect(item.detail, contains('今日体重 62.3公斤'));
      expect(item.detail, contains('较上次 +0.3公斤'));
      expect(item.detail, isNot(contains('今天还没记')));
    });
  });

  group('今日简报 · 读取失败与频控', () {
    test('某块读失败 → 如实标「读取失败」，**其余块照常**（不伪装为 0）', () async {
      final services = ToolServices(
        ledger: _FailingLedgerRepository(),
        expiry: _FailingExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();

      expect(briefing.items[0].detail, '读取失败');
      expect(briefing.items[0].state, BriefingBlockState.failed);
      expect(briefing.items[1].detail, '读取失败');
      expect(briefing.items[1].state, BriefingBlockState.failed);
      // 其余块照常（**不因两块失败就整份失败**）。
      expect(briefing.items[2].state, BriefingBlockState.ok);
      expect(briefing.items[2].detail, '今日到期 0 项 · 已逾期 0 项');
      expect(briefing.items[3].state, BriefingBlockState.ok);
    });

    test('频控：同日不重发 / 换日可再发', () async {
      final frequency = _MemoryFrequency();
      final services = buildDefaultToolServices();
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: frequency,
      );

      expect(await builder.alreadySent('2026-11-23'), isFalse);
      await builder.markSent('2026-11-23');
      expect(await builder.alreadySent('2026-11-23'), isTrue, reason: '同日不重发');
      expect(await builder.alreadySent('2026-11-24'), isFalse, reason: '换日可再发');
    });

    test('简报**固定模板引导句**（中性陈述、不调 LLM）', () async {
      final services = buildDefaultToolServices();
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
      );
      final briefing = await builder.build();
      expect(briefing.guidance, BriefingCopy.guidance);
      expect(briefing.guidance, contains('整理'));
      expect(briefing.items.length, 6, reason: '六块（P1-4：+睡眠 +运动）');
    });
  });

  group('今日简报 · PA-0D-gap Q3 记账附加块（零侵入与两来源拼接）', () {
    test('传记账 provider 且无待确认账单 → 仍原六块（附加块机制零侵入）', () async {
      final services = buildDefaultToolServices();
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
        // 生产实现 ledgerBudgetBriefingExtras 无账单时返回空列表；这里
        // 直接钉住「空列表输入 → 块数与逐块内容与现状完全一致」。
        ledgerBudgetExtrasProvider: (String dateKey) async =>
            const <BriefingItem>[],
      );
      final briefing = await builder.build();
      expect(briefing.items.map((item) => item.title), <String>[
        '物品',
        '今日记账',
        '待办',
        '瘦了么',
        '睡眠',
        '运动',
      ]);
    });

    test('跨域 provider 抛错 + 记账 provider 空列表 → 仍只 1 块「联动提醒」失败', () async {
      final services = buildDefaultToolServices();
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
        extrasProvider: (_) async => throw StateError('读失败'),
        ledgerBudgetExtrasProvider: (String dateKey) async =>
            const <BriefingItem>[],
      );
      final briefing = await builder.build();
      expect(briefing.items, hasLength(7), reason: '六块 + 跨域失败一块（与既有口径一致）');
      expect(briefing.items.last.title, '联动提醒');
      expect(briefing.items.last.detail, BriefingCopy.readFailed);
      expect(briefing.items.last.state, BriefingBlockState.failed);
    });

    test('记账 provider 抛错 → 只标「待确认账单」失败一块；跨域块在前不受影响', () async {
      final services = buildDefaultToolServices();
      final builder = LocalBriefingBuilder(
        services: services,
        frequency: _MemoryFrequency(),
        extrasProvider: (String dateKey) async => <BriefingItem>[
          BriefingItem(
            title: '待办逾期提醒',
            detail: '已逾期 1 项：交水电费',
            route: 'todo',
          ),
        ],
        ledgerBudgetExtrasProvider: (_) async => throw StateError('读失败'),
      );
      final briefing = await builder.build();
      expect(briefing.items, hasLength(8), reason: '六块 + 跨域 1 块 + 记账失败 1 块');
      // 顺序拼接：跨域附加块在前，记账附加块在后。
      expect(briefing.items[6].title, '待办逾期提醒');
      expect(briefing.items.last.title, '待确认账单');
      expect(briefing.items.last.detail, BriefingCopy.readFailed);
      expect(briefing.items.last.state, BriefingBlockState.failed);
      expect(briefing.items.last.route, 'ledger');
    });
  });
}
