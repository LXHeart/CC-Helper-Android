import 'package:cc_helper_app/core_logic/scheduled_task/next_scheduled_run.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/notify/scheduled_task_timing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CC-0047 水位排除已消费的点，取最近一次，补发只到次日', () {
    const zone = FixedOffsetTaskZone(offsetMinutes: 0);
    const trigger = ScheduledTaskTrigger(
      repeat: scheduledTaskRepeatDaily,
      time: '09:00',
    );
    int at(int day) => DateTime.utc(2026, 12, day, 9).millisecondsSinceEpoch;
    ScheduledTaskDuePoint due(int day) => latestScheduledRunAt(
      trigger: trigger,
      watermarkMs: at(25),
      nowMs: at(day),
      zone: zone,
    );
    expect(due(25).isDue, isFalse);
    expect(due(28).pointMs, at(28));
    for (final day in [27, 28, 29, 30]) {
      expect(
        scheduledTaskWithinCatchUp(
          executionDateKey: due(28).dateKey!,
          scanDateKey: zone.localDateKey(at(day)),
        ),
        day == 28 || day == 29,
      );
    }
  });
}
