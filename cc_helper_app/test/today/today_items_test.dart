import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/today/today_items.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'today uses source IDs and dates, excluding completed, future and undated',
    () {
      final records = <TodoRecord>[
        const TodoRecord(id: 'later', title: '取件', dueDate: '2026-12-06'),
        const TodoRecord(
          id: 'today',
          title: '取件',
          dueDate: '2026-12-05',
          dueTime: '18:00',
        ),
        const TodoRecord(id: 'old', title: '取件', dueDate: '2026-12-04'),
        const TodoRecord(
          id: 'done',
          title: '已完成',
          dueDate: '2026-12-05',
          completedAt: 1,
        ),
        const TodoRecord(id: 'inbox', title: '未安排'),
        const TodoRecord(id: 'invalid', title: '坏日期', dueDate: '2026-02-31'),
      ];
      final today = todayTodos(records, '2026-12-05');
      expect(today.map((item) => item.id), <String>['old', 'today']);
      expect(today.last.reason, contains('2026-12-05 18:00'));
      expect(today.first.reason, contains('已逾期'));
      expect(todayTodos(records, '2026-12-06').map((item) => item.id), <String>[
        'old',
        'today',
        'later',
      ]);
    },
  );

  test(
    'expiry reuses earliest date and configured threshold, excludes handled',
    () {
      final rows = <ExpiryRecord>[
        const ExpiryRecord(
          id: 'earliest',
          name: '牛奶',
          categoryId: '',
          categoryName: '',
          productionDate: '2026-12-01',
          shelfLifeValue: 7,
          shelfLifeUnit: 'd',
          directExpiryDate: '2026-12-10',
          openDate: '2026-12-02',
          openLifeValue: 2,
          openLifeUnit: 'd',
        ),
        const ExpiryRecord(
          id: 'threshold',
          name: '牛奶',
          categoryId: '',
          categoryName: '',
          directExpiryDate: '2026-12-12',
        ),
        const ExpiryRecord(
          id: 'handled',
          name: '处理过',
          categoryId: '',
          categoryName: '',
          directExpiryDate: '2026-12-04',
          handledAt: '2026-12-04',
        ),
        const ExpiryRecord(
          id: 'invalid',
          name: '日期未定',
          categoryId: '',
          categoryName: '',
        ),
      ];
      final today = todayExpiry(rows, '2026-12-05', 7);
      expect(today.map((item) => item.id), <String>['earliest', 'threshold']);
      expect(today.first.reason, contains('2026-12-04（开封日期推算）'));
      expect(
        todayExpiry(rows, '2026-12-05', 3).map((item) => item.id),
        <String>['earliest'],
      );
    },
  );

  test(
    'habit check-ins only hide the matching record on the matching local day',
    () {
      const habits = <Habit>[
        Habit(id: 'one', name: '阅读', createdAtLocalDay: '2026-12-01'),
        Habit(id: 'two', name: '阅读', createdAtLocalDay: '2026-12-01'),
        Habit(id: 'future', name: '稍后开始', createdAtLocalDay: '2026-12-07'),
      ];
      const checks = <CheckIn>[
        CheckIn(habitId: 'one', dateKey: '2026-12-05', updatedAt: 1),
        CheckIn(habitId: 'two', dateKey: '2026-12-04', updatedAt: 2),
      ];
      expect(
        todayHabits(habits, checks, '2026-12-05').map((item) => item.id),
        <String>['two'],
      );
      expect(todayHabits(habits, checks, '2026-12-06').length, 2);
      expect(
        todayHabits(habits, checks, '2026-12-05').map((item) => item.id),
        <String>['two'],
        reason: '桌面小组件原投影仍只包含今日未打卡习惯',
      );
      final schedule = scheduleTodayHabits(
        habits,
        checks,
        '2026-12-05',
      );
      expect(schedule.map((item) => item.id), <String>['two', 'one']);
      expect(schedule.map((item) => item.checked), <bool>[false, true]);
      expect(schedule.last.reason, contains('今天已打卡'));
      expect(
        scheduleTodayHabits(habits, checks, '2026-12-06').length,
        2,
        reason: '日程页展示当天已创建的所有习惯，未来创建的仍隐藏',
      );
    },
  );
}
