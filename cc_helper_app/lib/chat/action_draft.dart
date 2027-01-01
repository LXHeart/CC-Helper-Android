import '../agent/date_utils.dart';
import '../agent/tools/date_arg.dart';
import '../agent/data_repositories.dart';
import '../agent/tools/ledger_tools.dart'
    show formatMoney, parseLedgerAmountFen;

/// 校验失败时只给出追问，不保留可执行参数。
typedef DraftPlan = ({
  String? question,
  Map<String, Object> args,
  DateTime? remindAt,
});

/// 构造不可执行的追问结果。
DraftPlan ask(String text) => (question: text, args: const {}, remindAt: null);

/// 将相对日期按提交日换算成实际日期。
String? draftDate(Object? raw, DateTime anchor) {
  final date = resolveDateArg(raw, todayIso(anchor));
  return date is DateArgResolved ? date.iso : null;
}

/// 只存在于当前会话。确认前按同一基准复核。
abstract interface class ActionDraft {
  /// 业务动作编号。
  String get action;

  /// 已提取的草稿字段。
  Map<String, Object> get fields;

  /// 本次操作的时间基准。
  DateTime get anchor;

  /// 尚未消除的歧义。
  String? get missing;

  /// 按当前设备时钟复核。
  DraftPlan check(DateTime now);
}

/// 提议和改口共用严格的外层格式。各业务自行限制字段名与类型。
class DraftChange {
  const DraftChange._(this.action, this.values, this.patch, this.missing);

  /// 改口时继承的动作或本次新提议。
  final String action;

  /// 只包含本轮提议的变化。
  final Map<String, Object> values;

  /// 是否为对现有草稿的修改。
  final bool patch;

  /// 尚未回答的字段。
  final String? missing;

  /// 拒绝无目标改口及多余键。笔记和工具箱仅在指定字段接受多行文本或字符串列表。
  static DraftChange read(
    Map<String, dynamic> result,
    ActionDraft? previous,
    Map<String, String> questions, {
    bool notes = false,
    bool kit = false,
  }) {
    final kind = result['kind'];
    final patch = kind == 'patch';
    final clarify = kind == 'clarify';
    final action = patch ? previous?.action : result['action'];
    final data = result[patch ? 'changes' : 'fields'];
    final missing = clarify
        ? result['missing']
        : patch
        ? previous?.missing
        : null;
    if ((!patch && !clarify && kind != 'propose') ||
        action is! String ||
        result.length !=
            (patch
                ? 2
                : clarify
                ? 4
                : 3) ||
        data is! Map<String, dynamic> ||
        (patch && data.isEmpty) ||
        (clarify && !questions.containsKey(missing))) {
      throw const FormatException();
    }
    final values = <String, Object>{};
    for (final MapEntry(:key, :value) in data.entries) {
      if (kit &&
          const {'chain', 'options'}.contains(key) &&
          value is List &&
          value.isNotEmpty &&
          value.length <= (key == 'chain' ? 4 : 20) &&
          value.every(
            (s) =>
                s is String &&
                s.trim().isNotEmpty &&
                !RegExp(r'[\x00-\x1f]').hasMatch(s),
          )) {
        values[key] = List<String>.unmodifiable(value.cast<String>());
      } else if (kit &&
          const {'value', 'original', 'updated'}.contains(key) &&
          value is String &&
          !RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]').hasMatch(value)) {
        values[key] = value;
      } else if (value is String &&
          value.trim().isNotEmpty &&
          !(notes && (key == 'body' || key == 'text')
                  ? RegExp(r'[\x00-\x09\x0b-\x1f]')
                  : RegExp(r'[\x00-\x1f]'))
              .hasMatch(value)) {
        values[key] = notes && key == 'text' ? value : value.trim();
      } else if (notes &&
          key == 'tags' &&
          value is List &&
          value.every(
            (v) => v is String && !RegExp(r'[\x00-\x1f]').hasMatch(v),
          )) {
        values[key] = List<String>.unmodifiable(
          value.cast<String>().map((t) => t.trim()),
        );
      } else if (value is num || value is bool) {
        values[key] = value as Object;
      } else {
        throw const FormatException();
      }
    }
    return DraftChange._(
      action,
      Map.unmodifiable(values),
      patch,
      patch && values.containsKey(missing) ? null : missing as String?,
    );
  }
}

/// 分类名称来自本机固定分类表，不附带账本数据。
final ledgerInstruction =
    '''
只提取一笔账，不执行。只返回一个 JSON 对象，不加说明或其他字段。
新增 {"kind":"propose","action":"ledger.add","fields":{"amount":12.5,"category":"餐饮","direction":"out","date":"今天","note":"午饭，现金支付"}}。
amount 为元的数字，中文数转数字。支出 out，收入 income。category 只能用 ${kLedgerCategories.map((c) => c.name).join('、')}。日期用昨天、前天、今天或 YYYY-MM-DD。note 保留用途、商家和支付方式。未提到的字段省略。
改口或单独补答用 {"kind":"patch","changes":{"amount":20}}，只给变化字段。
歧义用 {"kind":"clarify","action":"ledger.add","fields":{},"missing":"amount"}，保留已知字段，missing 可用 amount、direction、category、date。
否定、假设、转述、咨询或无操作用 {"kind":"none"}。多笔、预算、修改已保存账目或无法完整表示用 {"kind":"unsupported"}。''';

/// 确认前保留精确金额和账目上下文。
class LedgerDraft implements ActionDraft {
  const LedgerDraft._(this.fields, this.anchor, this.missing);
  @override
  String get action => 'ledger.add';
  @override
  final Map<String, Object> fields;
  @override
  final DateTime anchor;
  @override
  final String? missing;

  static const _questions = {
    'amount': '这笔金额是多少元？',
    'category': '这笔账属于哪个分类？',
    'direction': '这笔是支出还是收入？',
    'date': '这笔账记在哪一天？',
  };

  /// 只接受单笔新增及其确认前改动。
  static LedgerDraft decode(
    Map<String, dynamic> result,
    DateTime submitted, {
    LedgerDraft? previous,
  }) {
    final change = DraftChange.read(result, previous, _questions);
    if (change.action != 'ledger.add') throw const FormatException();
    for (final MapEntry(:key, :value) in change.values.entries) {
      if (key == 'amount'
          ? value is! num
          : value is! String ||
                !const {
                  'date',
                  'direction',
                  'category',
                  'note',
                }.contains(key)) {
        throw const FormatException();
      }
    }
    return LedgerDraft._(
      Map.unmodifiable({
        if (change.patch) ...previous!.fields,
        ...change.values,
      }),
      change.patch ? previous!.anchor : submitted,
      change.missing,
    );
  }

  @override
  DraftPlan check(DateTime now) {
    if (missing != null) return ask(_questions[missing]!);
    if (fields['amount'] == null) return ask(_questions['amount']!);
    final amount = parseLedgerAmountFen(fields['amount']);
    if (!amount.isOk) return ask(amount.error!);
    final date = fields.containsKey('date')
        ? draftDate(fields['date'], anchor)
        : todayIso(anchor);
    if (date == null || date.compareTo(todayIso(now)) > 0) {
      return ask('请核对记账日期，不能记未来的账。');
    }
    final category = kLedgerCategories
        .where((c) => c.name == fields['category'])
        .firstOrNull;
    if (category == null) return ask(_questions['category']!);
    final direction = fields['direction'] ?? category.direction.name;
    if (direction != category.direction.name) {
      return ask('收支方向与分类不一致，请核对这笔账的方向和分类。');
    }
    if ((fields['note'] as String?)?.runes.length case final n? when n > 50) {
      return ask('请把备注缩短到 50 字以内。');
    }
    return (
      question: null,
      args: {...fields, 'direction': direction, 'date': date},
      remindAt: null,
    );
  }

  /// 按实际将写入的分值展示金额。
  String preview(DraftPlan plan) {
    final args = plan.args;
    return [
      args['date'],
      args['category'],
      args['direction'] == 'out' ? '支出' : '收入',
      formatMoney(parseLedgerAmountFen(args['amount']).fen),
      ?args['note'],
    ].join(' · ');
  }
}
