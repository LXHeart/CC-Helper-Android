import 'package:cc_helper_app/agent/latest_ledger_query.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('只识别完整的单一查询，并区分支出、收入和全部账目', () {
    for (final sentence in <String>[
      '帮我看一下最近一笔消费花了多少钱。',
      '请帮我看看我的最后一笔支出是多少？',
      '查一下上一次消费花了多少钱',
      '最近一笔消费明细',
    ]) {
      expect(LatestLedgerQuery.parse(sentence)?.args, <String, Object>{
        'latest': true,
        'direction': 'out',
      }, reason: sentence);
    }
    expect(LatestLedgerQuery.parse('最新一笔收入多少钱')?.args, <String, Object>{
      'latest': true,
      'direction': 'income',
    });
    expect(LatestLedgerQuery.parse('最近一笔账目')?.args, <String, Object>{
      'latest': true,
    });
  });

  test('有日期、分类、范围、比较、否定、写入或附件资料时不收敛', () {
    for (final sentence in <String>[
      '今天最近一笔消费多少钱',
      '最近一笔餐饮消费多少钱',
      '最近一笔消费里餐饮花了多少',
      '最近一笔消费的前一笔',
      '11月最近一笔消费多少钱',
      '最近一笔消费，日期是2026-11-29',
      '最近两笔消费多少钱',
      '比较最近一笔消费和收入',
      '最近一笔消费多少钱，然后查今天合计',
      '不要查最近一笔消费',
      '删除最近一笔消费',
      '最近一笔消费改成20元',
      '最近一笔消费多少钱，并记一笔午餐20',
      '帮张三查最近一笔消费',
      '最近一笔消费多少钱\n[附件资料开始 #xxx：其他要求]',
    ]) {
      expect(LatestLedgerQuery.parse(sentence), isNull, reason: sentence);
    }
  });
}
