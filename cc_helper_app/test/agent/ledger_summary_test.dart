import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/ledger_summary.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerRecord entry(int cents, {bool income = false}) => LedgerRecord(
  id: 'sample',
  amountCents: cents,
  direction: income ? LedgerDirection.income : LedgerDirection.out,
  categoryId: 'sample',
  categoryName: '样本',
  dateKey: '2026-12-07',
);

void main() {
  test('空集合有零笔零合计，供成功读取后的空态使用', () {
    final summary = summarizeLedger(const <LedgerRecord>[]);
    expect(summary.count, 0);
    expect(summary.outCents, 0);
    expect(summary.incomeCents, 0);
    expect(summary.balanceCents, 0);
  });

  test('整数分保留小额精度，收支与负结余可独立核对', () {
    final summary = summarizeLedger([
      entry(1),
      entry(29),
      entry(100),
      entry(99, income: true),
    ]);
    expect(summary.count, 4);
    expect(summary.outCents, 130);
    expect(summary.incomeCents, 99);
    expect(summary.balanceCents, -31);
  });

  test('全部记录参与，超过列表页数和单笔最大金额仍保持完整合计', () {
    final records = List.generate(63, (_) => entry(999999999));
    final summary = summarizeLedger(records);
    expect(summary.count, 63);
    expect(summary.outCents, 62999999937);
    expect(summary.incomeCents, 0);
    expect(summary.balanceCents, -62999999937);
    expect(records, hasLength(63));
  });
}
