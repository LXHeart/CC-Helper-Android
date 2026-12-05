/// 无日期、分类或其他任务的单笔查账意图。
///
/// 只匹配完整句子；有范围、否定、比较或写入要求时仍由普通工具链处理，
/// 不能因句中包含「最近一笔」就丢弃用户的其他条件。
class LatestLedgerQuery {
  /// 构造单笔查询；null 表示同时查收入和支出。
  const LatestLedgerQuery({this.direction});

  /// 工具使用的收支方向。
  final String? direction;

  /// 确定性查询参数，不使用模型自行猜出的月份或日期。
  Map<String, Object> get args => <String, Object>{
    'latest': true,
    'direction': ?direction,
  };

  /// 从用户原话识别无额外条件的单笔查询；附件资料不得传入此入口。
  static LatestLedgerQuery? parse(String text) {
    final match = _sentence.firstMatch(text.trim());
    if (match == null) return null;
    return LatestLedgerQuery(
      direction: switch (match.namedGroup('kind')) {
        '收入' || '进账' => 'income',
        '消费' || '支出' || '花费' => 'out',
        _ => null,
      },
    );
  }

  static final RegExp _sentence = RegExp(
    r'^(?:(?:请|麻烦)(?:你)?\s*)?'
    r'(?:(?:帮|替|给)我\s*)?'
    r'(?:(?:查一下|查一查|查下|查查|查看|查询|查|看一下|看一看|看看|看下|看|告诉我)\s*)?'
    r'(?:我(?:的)?\s*)?'
    r'(?:最近|最新|最后|上)(?:的)?(?:一笔|一次)(?:的)?'
    r'(?<kind>消费|支出|花费|收入|进账|记账|账目)(?:记录)?'
    r'(?:[，,]\s*)?'
    r'(?:(?:是|一共|总共)?(?:花了|花费了|用了|消费了|支出了|收入了|收了|花|收)?'
    r'(?:多少(?:钱|元)?|几块钱|多钱)|明细|详情)?'
    r'(?:呢|吗|嘛|吧)?[？?。！!\s]*$',
  );
}
