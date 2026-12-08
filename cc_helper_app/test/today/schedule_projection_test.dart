import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'seven calendar days exclude today and include day seven across year end',
    () {
      final records = <TodoRecord>[
        const TodoRecord(id: 'old', title: '逾期', dueDate: '2026-12-27'),
        const TodoRecord(id: 'today', title: '今天', dueDate: '2026-12-28'),
        const TodoRecord(
          id: 'one',
          title: '明天',
          dueDate: '2026-12-29',
          repeat: 'daily',
        ),
        const TodoRecord(id: 'seven', title: '第七天', dueDate: '2027-01-04'),
        const TodoRecord(id: 'eight', title: '第八天', dueDate: '2027-01-05'),
        const TodoRecord(
          id: 'done',
          title: '已完成',
          dueDate: '2026-12-29',
          completedAt: 1,
        ),
        const TodoRecord(id: 'undated', title: '无日期'),
        const TodoRecord(id: 'bad', title: '坏日期', dueDate: '2027-02-30'),
      ];
      expect(
        scheduleTodos(
          records,
          '2026-12-28',
          ScheduleRange.next7Days,
        ).map((e) => e.id),
        ['one', 'seven'],
      );
      expect(
        scheduleTodos(
          records,
          '2026-12-28',
          ScheduleRange.undated,
        ).map((e) => e.id),
        ['undated'],
      );
      expect(
        scheduleTodos(
          records,
          '2026-12-28',
          ScheduleRange.today,
        ).map((e) => e.id),
        ['old', 'today'],
      );
      // A daily task does not turn into seven invented occurrences.
      expect(records.where((r) => r.id == 'one').length, 1);
    },
  );

  test('leap day is included and day eight is excluded', () {
    const records = <TodoRecord>[
      TodoRecord(id: 'leap', title: '闰日', dueDate: '2028-02-29'),
      TodoRecord(id: 'seven', title: '第七天', dueDate: '2028-03-06'),
      TodoRecord(id: 'eight', title: '范围外', dueDate: '2028-03-07'),
    ];
    expect(
      scheduleTodos(
        records,
        '2028-02-28',
        ScheduleRange.next7Days,
      ).map((e) => e.id),
      ['leap', 'seven'],
    );
  });

  test('future expiry uses effective earliest day, not alert threshold or direct date alone', () {
    final records = <ExpiryRecord>[
      expiry('old', '2026-12-06'),
      expiry('today', '2026-12-07'),
      expiry('near', '2026-12-08'),
      expiry('seven', '2026-12-14'),
      expiry('eight', '2026-12-15'),
      expiry('handled', '2026-12-09', handled: true),
      const ExpiryRecord(
        id: 'opened',
        name: '已开封',
        categoryId: '',
        categoryName: '',
        directExpiryDate: '2026-12-30',
        openDate: '2026-12-07',
        openLifeValue: 2,
        openLifeUnit: 'd',
      ),
    ];
    for (final threshold in [3, 7, 15, 30]) {
      final result = scheduleExpiry(
        records,
        '2026-12-07',
        threshold,
        ScheduleRange.next7Days,
      );
      expect(result.map((e) => e.id), ['near', 'opened', 'seven']);
      expect(result[1].date, '2026-12-09');
      expect(result[1].reason, contains('开封日期推算'));
    }
    expect(
      scheduleExpiry(records, '2026-12-07', 30, ScheduleRange.undated),
      isEmpty,
    );
  });

  test('date grouping preserves source identity, orders actual deadlines and never mixes future habits', () {
    const rows = <TodayItem>[
      TodayItem(
        module: DataCenterModule.expiry,
        id: 'same',
        title: '物品',
        reason: '',
        date: '2026-12-08',
      ),
      TodayItem(
        module: DataCenterModule.todo,
        id: 'same',
        title: '待办',
        reason: '',
        date: '2026-12-08',
        time: '18:00',
      ),
      TodayItem(
        module: DataCenterModule.todo,
        id: 'early',
        title: '早上',
        reason: '',
        date: '2026-12-08',
        time: '09:00',
      ),
      TodayItem(
        module: DataCenterModule.todo,
        id: 'later',
        title: '之后',
        reason: '',
        date: '2026-12-09',
      ),
      TodayItem(
        module: DataCenterModule.todo,
        id: 'undated',
        title: '未安排',
        reason: '',
      ),
      TodayItem(
        module: DataCenterModule.habits,
        id: 'habit',
        title: '习惯',
        reason: '',
        date: '2026-12-07',
      ),
    ];
    final groups = groupScheduleByDate(rows);
    expect(groups.map((g) => g.date), ['2026-12-08', '2026-12-09', null]);
    expect(groups.first.items.map((e) => e.id), ['early', 'same', 'same']);
    expect(
      groups
          .expand((g) => g.items)
          .map((e) => '${e.module.name}/${e.id}')
          .toSet(),
      rows
          .where((e) => e.module != DataCenterModule.habits)
          .map((e) => '${e.module.name}/${e.id}')
          .toSet(),
    );
    expect(
      rows.first.module,
      DataCenterModule.expiry,
    ); // caller list not reordered
  });
}

ExpiryRecord expiry(String id, String date, {bool handled = false}) =>
    ExpiryRecord(
      id: id,
      name: id,
      categoryId: '',
      categoryName: '',
      directExpiryDate: date,
      handledAt: handled ? '2026-12-07' : null,
    );
