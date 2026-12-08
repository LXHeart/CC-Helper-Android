import 'domain_models.dart';

/// 对已经筛选的完整记录集合求和；不负责筛选、分页或金额格式化。
/// 本地精确分类与对话关键词查询保留各自语义，只共用整数分汇总。
class LedgerSummary {
  /// 构造完整筛选结果的汇总。
  const LedgerSummary({
    required this.count,
    required this.outCents,
    required this.incomeCents,
  });

  /// 筛选后的记录笔数。
  final int count;

  /// 支出合计，单位分。
  final int outCents;

  /// 收入合计，单位分。
  final int incomeCents;

  /// 本次筛选内收入减支出，不代表账户余额。
  int get balanceCents => incomeCents - outCents;
}

/// 单次遍历求和，调用方负责先完成自己的筛选。
LedgerSummary summarizeLedger(Iterable<LedgerRecord> records) {
  var count = 0;
  var outCents = 0;
  var incomeCents = 0;
  for (final record in records) {
    count++;
    switch (record.direction) {
      case LedgerDirection.out:
        outCents += record.amountCents;
      case LedgerDirection.income:
        incomeCents += record.amountCents;
    }
  }
  return LedgerSummary(
    count: count,
    outCents: outCents,
    incomeCents: incomeCents,
  );
}
