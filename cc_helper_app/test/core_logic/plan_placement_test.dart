import 'package:cc_helper_app/core_logic/ritual/plan_placement.dart';
import 'package:flutter_test/flutter_test.dart';

PlanCandidate _item(String id, int minutes) =>
    PlanCandidate(id: id, title: '事项 $id', minutes: minutes);

void main() {
  test('窗口 09:00–11:00、已有 09:30–10:00，45 分钟落 10:00–10:45', () {
    final result = ritualPlacePlan(
      windowStart: 9 * 60,
      windowEnd: 11 * 60,
      busy: const <PlanBusyBlock>[PlanBusyBlock(9 * 60 + 30, 10 * 60)],
      candidates: <PlanCandidate>[_item('a', 45)],
    );
    final row = result.placed.single;
    expect(row.start, 10 * 60);
    expect(row.end, 10 * 60 + 45);
    expect(result.busyMinutes, 30);
    expect(result.freeMinutes, 90);
    expect(result.unplaced, isEmpty);
  });

  test('按选择顺序接着排，窗口剩余不足记缺口', () {
    final result = ritualPlacePlan(
      windowStart: 9 * 60,
      windowEnd: 11 * 60,
      busy: const <PlanBusyBlock>[PlanBusyBlock(9 * 60 + 30, 10 * 60)],
      candidates: <PlanCandidate>[_item('a', 45), _item('b', 30)],
    );
    expect(result.placed.single.start, 10 * 60);
    expect(result.placed.single.end, 10 * 60 + 45);
    expect(result.unplaced.single.id, 'b');
    expect(result.unplaced.single.missingMinutes, 15);
  });

  test('结束恰等于占用起点合法（左闭右开）', () {
    final result = ritualPlacePlan(
      windowStart: 9 * 60,
      windowEnd: 12 * 60,
      busy: const <PlanBusyBlock>[PlanBusyBlock(10 * 60, 11 * 60)],
      candidates: <PlanCandidate>[_item('a', 60)],
    );
    expect(result.placed.single.start, 9 * 60);
    expect(result.placed.single.end, 10 * 60);
  });

  test('重叠与相接的占用合并，空闲按合并后求和', () {
    final result = ritualPlacePlan(
      windowStart: 9 * 60,
      windowEnd: 12 * 60,
      busy: const <PlanBusyBlock>[
        PlanBusyBlock(10 * 60, 10 * 60 + 30),
        PlanBusyBlock(9 * 60 + 30, 10 * 60 + 15),
      ],
      candidates: <PlanCandidate>[_item('a', 45), _item('b', 30)],
    );
    expect(result.busy.length, 1);
    expect(result.busyMinutes, 60);
    expect(result.freeMinutes, 120);
    expect(result.placed.map((row) => row.start).toList(), <int>[
      10 * 60 + 30,
      11 * 60 + 15,
    ]);
    expect(result.placed.last.end, 11 * 60 + 45);
  });

  test('占用裁到窗口内，全无空间时整件未安放', () {
    final result = ritualPlacePlan(
      windowStart: 9 * 60,
      windowEnd: 10 * 60,
      busy: const <PlanBusyBlock>[PlanBusyBlock(8 * 60, 10 * 60)],
      candidates: <PlanCandidate>[_item('a', 30)],
    );
    expect(result.busy.single.start, 9 * 60);
    expect(result.freeMinutes, 0);
    expect(result.unplaced.single.missingMinutes, 30);
  });

  test('非法窗口与零时长不猜', () {
    expect(
      () => ritualPlacePlan(
        windowStart: 11 * 60,
        windowEnd: 9 * 60,
        busy: const <PlanBusyBlock>[],
        candidates: const <PlanCandidate>[],
      ),
      throwsArgumentError,
    );
    final result = ritualPlacePlan(
      windowStart: 9 * 60,
      windowEnd: 10 * 60,
      busy: const <PlanBusyBlock>[],
      candidates: <PlanCandidate>[_item('a', 0)],
    );
    expect(result.placed, isEmpty);
    expect(result.unplaced.single.missingMinutes, 0);
  });

  test('分钟数文本按 24 制补零', () {
    expect(planMinutesText(0), '00:00');
    expect(planMinutesText(9 * 60 + 5), '09:05');
    expect(planMinutesText(1439), '23:59');
    expect(planMinutesText(2000), '23:59');
  });
}
