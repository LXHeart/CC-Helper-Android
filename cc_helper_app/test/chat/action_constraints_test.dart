import 'package:cc_helper_app/chat/action_constraints.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 31);
  String? check(String words, String tool, Map<String, Object> args) =>
      ActionConstraints.check(words, tool, args, now);
  test('范围、否定、金额、时间和对象逐项校验', () {
    const budget = {'month': '2027-01', 'amount': 800};
    expect(check('设置下个月的总预算800元', 'ledger.budget.set', budget), isNull);
    for (final words in [
      '设置本月总预算800元',
      '将下个月餐饮预算设成800元',
      '请不要设置下月预算800',
      '设置下月预算801元',
      '设置2026年13月预算800元',
    ]) {
      expect(
        check(words, 'ledger.budget.set', budget),
        isNotNull,
        reason: words,
      );
    }
    expect(check('给我设每周运动三次的习惯', 'habit.add', {'name': '运动'}), isNotNull);
    expect(check('下午四点取件', 'todo.add', {'dueTime': '17:00'}), isNotNull);
    expect(check('记录（abc-1）改一下', 'todo.update', {'id': 'abc'}), isNotNull);
    expect(check('记录（abc-1）改一下', 'todo.update', {'id': 'abc-1'}), isNull);
    expect(check('不要添加午餐20元', 'ledger.add', {'amount': 20}), isNotNull);
  });
}
