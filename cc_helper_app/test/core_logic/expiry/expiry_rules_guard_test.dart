// ============================================================================
// test/core_logic/expiry/expiry_rules_guard_test.dart —— 批 10 收尾 · 派生层同源判据
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch10/FINDINGS-DIGEST.md S10-4
//       + core_logic/expiry/expiry_guard.dart（S10-4 新建的权威判据）
//       + docs/requirements/expiry/prd.md §7.1（openUnit 收敛 m/d；存量 'y' 按月）
//       + docs/android/requirements/agent-tools.md §3（到期日年份 >9999 → invalid）
//
// 【钉住的行为】
//   G1 存量 `openUnit:'y'` 的生效日按**加月**（不再加年）——`effectiveExpiryDate`
//      与 `expirySource` 两处同口径；
//   G2 开封组 `'d'` 仍按天、`'m'` 仍按月、null 默认按月（不误伤）；
//   G3 `statusOf` 补**年份上界**：派生到期日年份 >9999 → invalid；
//   G4 直填 `9999-12-31`（年份不超界）→ 不判 invalid（不误伤）；
//   G5 仓库层 list/stats 与本层同源（`statusOf` 直接消费 → 统计不再自行判）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/expiry_rules.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_raw_store.dart';

/// 单一开封组的物品。
ExpiryRecord _openRecord({
  required String openDate,
  required int openLifeValue,
  String? openLifeUnit,
}) {
  return ExpiryRecord(
    id: 'it_1',
    name: '面膜',
    categoryId: 'c_food',
    categoryName: '食品',
    openDate: openDate,
    openLifeValue: openLifeValue,
    openLifeUnit: openLifeUnit,
  );
}

void main() {
  group('G1 存量 openUnit y → 按「加月」解释（引擎口径）', () {
    test('effectiveExpiryDate：2026-11-01 + 6「年」→ 2027-05-01（加 6 月）', () {
      final record = _openRecord(
        openDate: '2026-11-01',
        openLifeValue: 6,
        openLifeUnit: 'y',
      );

      expect(
        effectiveExpiryDate(record),
        '2027-05-01',
        reason: '存量 y 按月解释（B01-2 同源判据）——旧口径会得到 2032-11-01',
      );
      expect(expirySource(record), 'open', reason: '来源判定用同一处加法');
    });

    test('y 与 m 同值同起点 → 同一生效日（y 已收敛为月）', () {
      final asYear = _openRecord(
        openDate: '2026-01-31',
        openLifeValue: 1,
        openLifeUnit: 'y',
      );
      final asMonth = _openRecord(
        openDate: '2026-01-31',
        openLifeValue: 1,
        openLifeUnit: 'm',
      );

      expect(effectiveExpiryDate(asYear), effectiveExpiryDate(asMonth));
      expect(
        effectiveExpiryDate(asYear),
        '2026-02-28',
        reason: '1-31 加 1 月 → 2 月无 31 日，截到当月最后一天（月末对齐）',
      );
    });

    test('剩余天数按加月口径（今天 2026-11-28 → 2027-05-01 = 154 天）', () {
      final record = _openRecord(
        openDate: '2026-11-01',
        openLifeValue: 6,
        openLifeUnit: 'y',
      );

      expect(
        remainingDaysOf(record, DateTime(2026, 11, 28)),
        154,
        reason: '若按加年会得到 2000+ 天（旧缺陷）',
      );
    });
  });

  group('G2 其余单位不误伤', () {
    test('d 按天 / m 按月 / null 默认按月', () {
      expect(
        effectiveExpiryDate(
          _openRecord(
            openDate: '2026-11-01',
            openLifeValue: 30,
            openLifeUnit: 'd',
          ),
        ),
        '2026-12-01',
      );
      expect(
        effectiveExpiryDate(
          _openRecord(
            openDate: '2026-11-01',
            openLifeValue: 3,
            openLifeUnit: 'm',
          ),
        ),
        '2027-02-01',
      );
      expect(
        effectiveExpiryDate(
          _openRecord(openDate: '2026-11-01', openLifeValue: 3),
        ),
        '2027-02-01',
        reason: '未知名 / 缺省 → 按月（normalizeOpenLifeUnit）',
      );
    });

    test('三组取最早者（开封加月后仍是开封组更早）', () {
      const record = ExpiryRecord(
        id: 'it_2',
        name: '药',
        categoryId: 'c_other',
        categoryName: '其他',
        productionDate: '2026-01-01',
        shelfLifeValue: 6,
        shelfLifeUnit: 'm',
        openDate: '2026-03-01',
        openLifeValue: 1,
        openLifeUnit: 'y',
        directExpiryDate: '2026-06-01',
      );

      expect(
        effectiveExpiryDate(record),
        '2026-04-01',
        reason: '开封 2026-03-01 + 1 月 = 04-01 最早（按年会是 2027-03-01）',
      );
      expect(expirySource(record), 'open');
    });
  });

  group('G3 年份上界判据（statusOf 同源）', () {
    test('生产组 9999「年」→ 派生 12025 年 → invalid', () {
      const record = ExpiryRecord(
        id: 'it_3',
        name: '长保单品',
        categoryId: 'c_other',
        categoryName: '其他',
        productionDate: '2026-01-01',
        shelfLifeValue: 9999,
        shelfLifeUnit: 'y',
      );

      expect(effectiveExpiryDate(record), '12025-01-01');
      expect(
        statusOf(record, DateTime(2026, 11, 28), 7),
        ExpiryStatus.invalid,
        reason: 'agent-tools §3：到期日年份 >9999 → 日期无效',
      );
      expect(
        expiryStatusLabel(statusOf(record, DateTime(2026, 11, 28), 7)),
        '日期无效',
      );
    });

    test('五位数年份不得被 substring(0,4) 截成四位漏判', () {
      const record = ExpiryRecord(
        id: 'it_4',
        name: '超界件',
        categoryId: 'c_other',
        categoryName: '其他',
        directExpiryDate: '99999-01-01',
      );

      // ⚠️ 直填日期的合法性由录入侧把关；派生层只看年份上界（不猜真伪）。
      expect(
        statusOf(record, DateTime(2026, 11, 28), 7),
        ExpiryStatus.invalid,
        reason: '按 - 取整段年份 → 99999 > 9999（截 4 位会误判成 9999 合法）',
      );
    });

    test('三组皆空 → invalid（既有行为不回归）', () {
      const record = ExpiryRecord(
        id: 'it_5',
        name: '惰性件',
        categoryId: 'c_other',
        categoryName: '其他',
      );

      expect(statusOf(record, DateTime(2026, 11, 28), 7), ExpiryStatus.invalid);
    });

    test('已过期 / 即将到期 / 时间充足三态判据不变', () {
      const base = ExpiryRecord(
        id: 'it_6',
        name: '牛奶',
        categoryId: 'c_food',
        categoryName: '食品',
      );
      final today = DateTime(2026, 11, 28);

      expect(
        statusOf(base.copyWith(directExpiryDate: '2026-11-27'), today, 7),
        ExpiryStatus.expired,
      );
      expect(
        statusOf(base.copyWith(directExpiryDate: '2026-12-01'), today, 7),
        ExpiryStatus.expiring,
      );
      expect(
        statusOf(base.copyWith(directExpiryDate: '2027-06-01'), today, 7),
        ExpiryStatus.normal,
      );
    });
  });

  group('G4 9999-12-31 直填（年份不超界）不判 invalid', () {
    test('年份恰为上界 9999 → 仍按剩余天数判状态', () {
      const record = ExpiryRecord(
        id: 'it_7',
        name: '药',
        categoryId: 'c_other',
        categoryName: '其他',
        directExpiryDate: '9999-12-31',
      );

      expect(effectiveExpiryDate(record), '9999-12-31');
      expect(
        statusOf(record, DateTime(2026, 11, 28), 7),
        ExpiryStatus.normal,
        reason: '9999 不 > 9999 → 有效',
      );
    });
  });

  group('G5 仓储读出的记录与派生层同源（list / stats 共用本层判据）', () {
    test('存量 openUnit y 的条目：仓储侧剩余天数 = 加月口径（154 天）', () async {
      // ⚠️ 若仓储 / 派生层各有一套加法，这里会读到 2000+ 天（按年）→ 断言失败。
      setDB(null);
      coreNow = () => DateTime(2026, 11, 28, 9);
      addTearDown(() {
        coreNow = DateTime.now;
        setDB(null);
      });
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(<String, dynamic>{
          'schemaVersion': 5,
          'threshold': 7,
          'items': <dynamic>[
            <String, dynamic>{
              'id': 'it_1',
              'name': '面膜',
              'cat': 'c_food',
              'prod': '',
              'shelfVal': '',
              'shelfUnit': 'm',
              'openDate': '2026-11-01',
              'openVal': 6,
              'openUnit': 'y',
              'directExpiry': '',
              'note': '',
              'demo': false,
              'createdAt': 0,
            },
          ],
        }),
      );
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      );
      final session = StorageSession(service);
      await session.load();
      final repo = PersistedExpiryRepository(session: session);

      final listed = await repo.list();
      expect(listed, hasLength(1));
      expect(
        effectiveExpiryDate(listed.first),
        '2027-05-01',
        reason: 'y 按月：2026-11-01 + 6 月',
      );
      expect(remainingDaysOf(listed.first, DateTime(2026, 11, 28)), 154);

      final counts = await repo.stats();
      expect(counts.managed, 1, reason: '154 天 → 时间充足（ExpiryCounts.managed）');
      expect(counts.invalid, 0);
      expect(counts.expired + counts.expiring, 0);
    });

    test('派生年份 >9999 的条目：仓储 stats 计入 invalid（与工具层同口径）', () async {
      setDB(null);
      coreNow = () => DateTime(2026, 11, 28, 9);
      addTearDown(() {
        coreNow = DateTime.now;
        setDB(null);
      });
      final store = FakeRawStore();
      store.seed(
        StorageKeys.main,
        jsonEncode(<String, dynamic>{
          'schemaVersion': 5,
          'threshold': 7,
          'items': <dynamic>[
            <String, dynamic>{
              'id': 'it_2',
              'name': '长保单品',
              'cat': 'c_food',
              'prod': '2026-01-01',
              'shelfVal': 9999,
              'shelfUnit': 'y',
              'openDate': '',
              'openVal': '',
              'openUnit': 'm',
              'directExpiry': '',
              'note': '',
              'demo': false,
              'createdAt': 0,
            },
          ],
        }),
      );
      final queue = SerialWriteQueue();
      final service = StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      );
      final session = StorageSession(service);
      await session.load();
      final repo = PersistedExpiryRepository(session: session);

      final counts = await repo.stats();
      expect(
        counts.invalid,
        1,
        reason: '到期日 12025-01-01 年份超界 → invalid（不伪装成时间充足）',
      );
      expect(counts.managed, 0);
    });
  });
}
