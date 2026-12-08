// ============================================================================
// agent/tools/ledger_tools.dart —— 记账工具族（agent-tools §4）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §4（ledger.query / add / update / delete /
//       stats / clear）+ §9（TOOL-AC-02/03/04/05/06/22/25）
//       + docs/requirements/ledger/prd.md（B1.1~B3.4 / B5.1~B5.6 / F-05）
//
// 【口径要点】
//   · 金额全程**整数分**（B1.2），0.01–9,999,999.99、最多两位小数（B1.3/B1.4）；
//   · 业务日期按 `date` 归属，默认设备本地今天（B3.1）；
//   · **未来日期拒绝并说明「不能记未来的账」**，不改写成今天（B3.3/B3.4）；
//   · 分类**固定 16 类**，映射不到 → 落对应「其他支出/其他收入」并**显式说明**
//     （B2.4/B2.7）；「随便」→ 落「其他支出」且卡片显式说明（TOOL-AC-04）；
//   · 记录类**直接落库 + 结果卡片**（AD-007，agent-tools §2.2）；
//   · 删除 / 清空**始终走确认门**（§2.2 末句 + OV-6）。
// ============================================================================

import '../../core_logic/ledger/ledger.dart' show ledgerErr, ledgerParseAmount;
import '../card_helpers.dart';
import '../tool_executor.dart' show originArgsOf;
import '../data_repositories.dart';
import '../date_utils.dart';
import '../domain_models.dart';
import '../json_utils.dart';
import '../ledger_summary.dart';
import '../tool_registry.dart';
import 'date_arg.dart';

/// 金额下限（分）。
const int kMinAmountCents = 1;

/// 金额上限（分；9,999,999.99 元）。
const int kMaxAmountCents = 999999999;

/// 金额格式（`¥` + 两位小数；≥1000 元加千位逗号 —— F05-B12「完整金额可读」，
/// TOOL-AC-28 要求 ¥1,200.00 形态；千位只影响展示，不参与任何汇总）。
String formatMoney(int cents) {
  final fixed = (cents / 100).toStringAsFixed(2);
  final dot = fixed.indexOf('.');
  final intPart = dot < 0 ? fixed : fixed.substring(0, dot);
  final fracPart = dot < 0 ? '' : fixed.substring(dot);
  final sign = intPart.startsWith('-') ? '-' : '';
  final digits = sign.isEmpty ? intPart : intPart.substring(1);
  final buffer = StringBuffer(sign);
  for (var i = 0; i < digits.length; i++) {
    buffer.write(digits[i]);
    final remaining = digits.length - i - 1;
    if (remaining > 0 && remaining % 3 == 0) buffer.write(',');
  }
  return '¥${buffer.toString()}$fracPart';
}

/// 收支方向的中文标签。
String directionLabel(LedgerDirection direction) =>
    direction == LedgerDirection.out ? '支出' : '收入';

/// 「文本/数值 → 整数分」的共用解析结果（add / update 同源）。
class LedgerAmountParse {
  /// 构造成功结果。
  const LedgerAmountParse.ok(this.fen) : error = null;

  /// 构造失败结果（[error] = 用户可读失败文案）。
  const LedgerAmountParse.fail(this.error) : fen = 0;

  /// 整数分（失败时为 0，不参与落库）。
  final int fen;

  /// 失败文案（null = 解析成功）。
  final String? error;

  /// 是否解析成功。
  bool get isOk => error == null;
}

/// 金额共用解析（ledger.add / ledger.update **同一处**判定，B02-3 / C02-4）。
///
/// 复用 core_logic 的 [ledgerParseAmount]（**全程整数运算，不经过浮点乘法**，
/// 与小程序同源）：
///   · `1.15` / `19.99` / `0.29` 这类合法两位小数**不再被浮点误判拒绝**
///     （与数据中心表单的 1e-9 容差口径同效：两入口同一金额一拒一收）；
///   · 超两位小数（如 `0.123`）→ 拒绝（update 侧旧实现静默取整为 0.12，一并修掉）；
///   · 越界（≤ 0 或 > 9,999,999.99）→ 拒绝。
LedgerAmountParse parseLedgerAmountFen(Object? value) {
  if (value is num) {
    if (!value.isFinite || value <= 0 || value > 9999999.99) {
      return const LedgerAmountParse.fail('金额要在 0.01 到 9,999,999.99 之间。');
    }
  }
  final parsed = ledgerParseAmount(value);
  if (parsed['ok'] == true) {
    return LedgerAmountParse.ok(parsed['fen']! as int);
  }
  return LedgerAmountParse.fail(
    parsed['err'] == ledgerErr['amountFormat']
        ? '金额最多两位小数（只接受数字和一个小数点）。'
        : '金额要在 0.01 到 9,999,999.99 之间。',
  );
}

/// 记账分类的**语义别名表**（口语 → 固定 16 类）。
///
/// 依据：requirements/agent-tools.md §4「**先语义映射 16 类**（午餐→餐饮）」；
/// 映射不到 → 落对应「其他支出/其他收入」并显式说明（B2.4/B2.7）。
///
/// ⚠️ 本表是**工具层**的最小映射（与小程序 i18n 词表同源口径）；
///    L1 的全量规则引擎就绪后由其提供完整词表，本表保留为兜底。
const List<({String pattern, String categoryId})> kLedgerCategoryAliases =
    <({String pattern, String categoryId})>[
      (pattern: r'早餐|早饭|早上吃', categoryId: 'food'),
      (pattern: r'午餐|午饭|中饭|中午吃', categoryId: 'food'),
      (pattern: r'晚餐|晚饭|晚上吃', categoryId: 'food'),
      (pattern: r'咖啡|奶茶|餐|饭|宵夜|夜宵', categoryId: 'food'),
      (pattern: r'地铁|打车|公交|高铁|火车|出租车|加油|停车', categoryId: 'transport'),
      (pattern: r'超市|日用|纸巾|洗发水', categoryId: 'daily'),
      (pattern: r'衣服|鞋子|数码|购物', categoryId: 'shopping'),
      (pattern: r'房租|水电|燃气|物业', categoryId: 'housing'),
      (pattern: r'医院|看病|挂号|买药', categoryId: 'medical'),
      (pattern: r'电影|游戏|唱歌|门票', categoryId: 'entertainment'),
      (pattern: r'话费|宽带|流量', categoryId: 'telecom'),
      (pattern: r'学费|买书|课程|培训', categoryId: 'study'),
      (pattern: r'红包|礼物|请客|随礼', categoryId: 'social'),
      (pattern: r'工资|薪水', categoryId: 'salary'),
      (pattern: r'奖金|年终奖', categoryId: 'bonus'),
      (pattern: r'兼职|外快', categoryId: 'parttime'),
      (pattern: r'理财|利息|基金', categoryId: 'invest'),
    ];

/// 记账工具族。
class LedgerTools {
  /// 构造工具族（无状态）。
  const LedgerTools();

  /// 全部记账工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    LedgerAddTool(),
    LedgerQueryTool(),
    LedgerUpdateTool(),
    LedgerDeleteTool(),
    LedgerStatsTool(),
    LedgerClearTool(),
  ];
}

/// 记账工具基类（共用「定位目标条目」的歧义处理）。
abstract class _LedgerTool extends ToolSpec {
  /// 构造工具。
  const _LedgerTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
  }) : super(module: CardModule.ledger);

  /// 定位目标条目：0 个 → 失败；1 个 → 返回；多个 → 多候选卡。
  ///
  /// 返回 `null` 表示**已产出多候选卡**（调用方应直接返回该卡）。
  /// ⚠️ 候选行 payload 携带**发起工具来源**（`originToolId` + 剥离目标字段后的
  ///   `originArgs`），候选卡「确定」按原工具重放（B05-1/C03-1），不再一律派发
  ///   `$module.delete`。
  Future<(LedgerRecord?, ToolResult?)> resolveTarget(
    LedgerRepository repo,
    Map<String, Object> args,
  ) async {
    final toolId = this.id;
    final id = asString(args['id']);
    if (id != null && id.isNotEmpty) {
      final record = await repo.find(id);
      if (record == null) {
        return (null, _notFound(id));
      }
      return (record, null);
    }
    final keyword = asString(args['keyword']) ?? asString(args['name']);
    if (keyword == null || keyword.isEmpty) {
      return (null, _needTarget());
    }
    final all = await repo.list();
    final hits = all
        .where(
          (record) =>
              record.categoryName.contains(keyword) ||
              record.note.contains(keyword),
        )
        .toList();
    if (hits.isEmpty) return (null, _notFound(keyword));
    if (hits.length == 1) return (hits.first, null);
    final rows = hits
        .map(
          (record) => CardRow(
            title:
                '${directionLabel(record.direction)} · ${record.categoryName}',
            tag: record.dateKey,
            value: formatMoney(record.amountCents),
            payload: <String, Object>{
              'id': record.id,
              'originToolId': toolId,
              'originArgs': originArgsOf(args),
            },
          ),
        )
        .toList();
    return (
      null,
      ToolResult(
        status: ToolStatus.candidates,
        card: candidatesCard(
          module: CardModule.ledger,
          summary: '找到 ${hits.length} 条相关的记账',
          question: '要改哪一条？',
          candidates: rows,
          hint: '选一条再确定，也可以直接说清楚是哪一笔。',
        ),
        followUp: CandidatesFollowUp(question: '要改哪一条？', candidates: rows),
      ),
    );
  }

  /// 没找到目标。
  ToolResult _notFound(String what) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.ledger,
      summary: '没找到要对的那笔记账',
      reason: '没找到「$what」相关的记账，可以说清楚日期或分类再试一次。',
    ),
  );

  /// 缺目标。
  ToolResult _needTarget() => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.ledger,
      summary: '要处理哪一笔？',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: const MissingFieldFollowUp(
      field: 'target',
      question: '要处理哪一笔记账？说个日期或分类就行。',
    ),
  );
}

/// `ledger.add` —— 记一笔（TOOL-AC-02/03/04/05/06）。
class LedgerAddTool extends _LedgerTool {
  /// 构造工具。
  const LedgerAddTool()
    : super(
        id: 'ledger.add',
        description:
            '记一笔账。金额必填；分类缺省时先追问一次，用户说「随便」就落'
            '「其他支出/其他收入」并在卡片说明。未来日期会被拒绝。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'amount': <String, Object>{
        'type': 'number',
        'description': '金额（元）。0.01–9999999.99，最多两位小数。',
      },
      'direction': <String, Object>{
        'type': 'string',
        'enum': <String>['out', 'income'],
        'description': '收支方向：out 支出 / income 收入；能推断就别填。',
      },
      'category': <String, Object>{
        'type': 'string',
        'description': '分类（固定 16 类之一，如 餐饮/交通/工资）。映射不到就别填。',
      },
      'date': <String, Object>{
        'type': 'string',
        'description': '业务日期 YYYY-MM-DD，默认今天；不能是未来日期。',
      },
      'note': <String, Object>{'type': 'string', 'description': '备注（≤50 字）。'},
      'categoryFallback': <String, Object>{
        'type': 'boolean',
        'description': '用户说「随便 / 都可以」时置 true（落兜底类并在卡片说明）。',
      },
    },
    'required': <String>['amount'],
  };

  @override
  List<String> get askableFields => <String>['amount', 'category', 'direction'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final repo = services.ledger;
    final today = ctx.todayIso();

    // ① 金额（必填；缺 → 追问一次，TOOL-AC-03；解析走 add/update 共用的
    //    整数分解析（B02-3/C02-4）：两位小数合法、超两位小数与越界拒绝）。
    final amountArg = args['amount'];
    if (amountArg == null) {
      return _askAmount();
    }
    final amount = parseLedgerAmountFen(amountArg);
    if (!amount.isOk) {
      return _fail(amount.error!);
    }
    final cents = amount.fen;
    if (cents < kMinAmountCents || cents > kMaxAmountCents) {
      return _fail('金额要在 0.01 到 9,999,999.99 之间。');
    }

    // ② 日期（默认今天；**相对词客户端换算** D00b；未来日期拒绝并说明，
    //    B3.3/B3.4、TOOL-AC-05；认不出 → 追问一次不落库，TOOL-AC-26）。
    var dateKey = today;
    final resolution = resolveDateArg(args['date'], today);
    switch (resolution) {
      case DateArgAbsent():
        break;
      case DateArgResolved(:final iso):
        if (iso.compareTo(today) > 0) {
          return _fail('不能记未来的账，这条没有记上。');
        }
        dateKey = iso;
      case DateArgUnknown(:final raw):
        return ToolResult(
          status: ToolStatus.needsInput,
          card: CardPayload(
            kind: CardKind.result,
            module: CardModule.ledger,
            summary: '还差一点信息',
            statusLabel: statusLabelFor(ToolStatus.needsInput),
            status: ToolStatus.needsInput,
          ),
          followUp: MissingFieldFollowUp(
            field: 'date',
            question:
                '「$raw」是哪一天我没法确定。说个具体日期好吗（YYYY-MM-DD，'
                '或者说今天 / 昨天 / 前天 / 周几）？没答之前这笔先不记。',
          ),
        );
    }

    // ③ 分类（缺 → 追问一次；「随便」→ 兜底类并说明，TOOL-AC-04）。
    final categoryArg = asString(args['category']);
    final fallbackAsked = asBool(args['categoryFallback']) ?? false;
    final directionArg = asString(args['direction']);
    final direction = switch (directionArg) {
      'out' => LedgerDirection.out,
      'income' => LedgerDirection.income,
      _ => null,
    };

    LedgerCategoryDef? category;
    if (categoryArg != null && categoryArg.isNotEmpty) {
      category = _resolveCategory(categoryArg, direction);
    }
    if (category == null && direction != null) {
      category = _resolveCategory(categoryArg ?? '', direction);
    }
    if (category == null) {
      if (fallbackAsked) {
        category = direction == LedgerDirection.income
            ? ledgerCategoryById('otherIncome')!
            : ledgerCategoryById('otherExpense')!;
      } else {
        return _askCategory();
      }
    }

    // ④ 落库。
    final record = await repo.add(
      LedgerRecord(
        id: '',
        amountCents: cents,
        direction: category.direction,
        categoryId: category.id,
        categoryName: category.name,
        dateKey: dateKey,
        note: (asString(args['note']) ?? '').trim(),
        source: ctx.source,
      ),
    );

    final disclosures = <CardDisclosure>[];
    if (fallbackAsked ||
        category.id == 'otherExpense' ||
        category.id == 'otherIncome') {
      if (fallbackAsked) {
        disclosures.add(
          const CardDisclosure(text: '分类按你说的记为「其他」这一类了。', tone: 'hint'),
        );
      }
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary:
            '已记一笔${directionLabel(record.direction)} · ${formatMoney(record.amountCents)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('收支', directionLabel(record.direction)),
          field('分类', record.categoryName),
          numberField('金额', formatMoney(record.amountCents)),
          field('日期', record.dateKey),
          if (record.note.isNotEmpty) field('备注', record.note),
        ],
        actions: <CardAction>[
          viewAction('ledger', record.id),
          editAction('ledger', record.id),
          deleteAction('ledger', record.id),
        ],
        disclosures: disclosures,
      ),
      data: <String, Object>{
        'module': 'ledger',
        'id': record.id,
        'amountCents': record.amountCents,
        'category': record.categoryName,
        'date': record.dateKey,
      },
    );
  }

  @override
  String businessKey(Map<String, Object> args) {
    final category = resolveCategoryOf(args);
    return fingerprint(<String, Object?>{
      'date': asString(args['date']) ?? '',
      'direction': directionOf(args, category),
      'cents': centsOf(args) ?? 0,
      'category': category?.id ?? '',
      'note': (asString(args['note']) ?? '').trim(),
    });
  }

  /// 「同一笔生意」判据（B02-1 / C01-2 · **AD-017 修订**）：
  /// 金额（整数分）+ 业务日期 + **解析后分类 id + 收支方向**一致，且**备注不冲突**
  /// 才算同一笔 → 消解「重试 / 规则与 LLM 路径对同一笔账措辞不同」的双写；
  /// 同一句里的同额两笔（分类不同、方向不同、或备注不同）判据**不命中** → 逐笔落库。
  /// （旧 TOOL-AC-06「多笔只取第一笔」口径已被 AD-017 推翻，勿回引。）
  ///
  /// ⚠️ **备注用弱比较**（批 10 审查修正 · REVIEW-CORRECT P2）：规则路径
  ///   （`chat_rule_engine`）产出的 args **没有** `note`，LLM 路径通常有。严格相等
  ///   会让「LLM 失败 → 规则落库 → 重试 LLM 成功」两条路径的判据都不命中 →
  ///   **重复落库**（本批修复前的去重能力回归）。→ 一方为空不比较；两侧都有才要求相等。
  @override
  bool isSameBusiness(Map<String, Object> a, Map<String, Object> b) {
    final aCents = centsOf(a);
    final bCents = centsOf(b);
    if (aCents == null || bCents == null || aCents != bCents) return false;
    final aDate = asString(a['date']) ?? '';
    final bDate = asString(b['date']) ?? '';
    if (aDate.isNotEmpty && bDate.isNotEmpty && aDate != bDate) return false;
    final aCategory = resolveCategoryOf(a);
    final bCategory = resolveCategoryOf(b);
    if ((aCategory?.id ?? '') != (bCategory?.id ?? '')) return false;
    if (directionOf(a, aCategory) != directionOf(b, bCategory)) return false;
    final aNote = (asString(a['note']) ?? '').trim();
    final bNote = (asString(b['note']) ?? '').trim();
    if (aNote.isNotEmpty && bNote.isNotEmpty && aNote != bNote) return false;
    return true;
  }

  /// 参数金额 → 整数分（走共用解析；解析失败 → null，判据不命中）。
  int? centsOf(Map<String, Object> args) {
    final value = args['amount'];
    if (value == null) return null;
    final parsed = parseLedgerAmountFen(value);
    return parsed.isOk ? parsed.fen : null;
  }

  /// 参数 → 分类（与 execute 同一解析；解析不出 → null）。
  LedgerCategoryDef? resolveCategoryOf(Map<String, Object> args) {
    final categoryArg = asString(args['category']);
    final direction = directionArgOf(args);
    if (categoryArg != null && categoryArg.isNotEmpty) {
      final hit = _resolveCategory(categoryArg, direction);
      if (hit != null) return hit;
    }
    if (direction != null) {
      return _resolveCategory(categoryArg ?? '', direction);
    }
    return null;
  }

  /// 参数里的收支方向（`out` / `income`；缺省或认不出 → null）。
  LedgerDirection? directionArgOf(Map<String, Object> args) =>
      switch (asString(args['direction'])) {
        'out' => LedgerDirection.out,
        'income' => LedgerDirection.income,
        _ => null,
      };

  /// **解析后**的收支方向（分类方向优先；无分类 → 方向参数；再缺省 → out）。
  String directionOf(Map<String, Object> args, LedgerCategoryDef? category) {
    if (category != null) return category.direction.name;
    return directionArgOf(args)?.name ?? LedgerDirection.out.name;
  }

  /// 按名称 / id 解析分类（集外 → null，由调用方兜底）。
  LedgerCategoryDef? _resolveCategory(String raw, LedgerDirection? direction) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    for (final item in kLedgerCategories) {
      if (item.id == text) return item;
      if (item.name == text) return item;
    }
    for (final item in kLedgerCategories) {
      if (direction != null && item.direction != direction) continue;
      if (text.contains(item.name) || item.name.contains(text)) return item;
    }
    // 语义别名（午餐 → 餐饮 / 打车 → 交通 …）。
    for (final alias in kLedgerCategoryAliases) {
      if (!RegExp(alias.pattern).hasMatch(text)) continue;
      final item = ledgerCategoryById(alias.categoryId);
      if (item == null) continue;
      if (direction != null && item.direction != direction) continue;
      return item;
    }
    return null;
  }

  /// 追问金额。
  ToolResult _askAmount() => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.ledger,
      summary: '还差一个金额',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: const MissingFieldFollowUp(field: 'amount', question: '这笔多少钱？'),
  );

  /// 追问分类（一次一项；不答 → 兜底类）。
  ToolResult _askCategory() => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.ledger,
      summary: '还差一个分类',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: const MissingFieldFollowUp(
      field: 'category',
      question: '这笔算哪一类？',
      fallbackHint: '不说的话我就按「其他支出」记，卡片里会写明。',
    ),
  );

  /// 失败。
  ToolResult _fail(String reason) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.ledger,
      summary: '这笔没记上',
      reason: reason,
    ),
  );
}

/// `ledger.query` —— 查询账目。
class LedgerQueryTool extends _LedgerTool {
  /// 构造工具。
  const LedgerQueryTool()
    : super(
        id: 'ledger.query',
        description:
            '查账目。可按月份、某一天、收支方向、关键词过滤；'
            '「今天花了多少」= 当日支出合计；'
            '「最近/上次一笔消费多少钱」传 latest=true、direction=out，'
            '未指定时间时不要猜月份或日期。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'month': <String, Object>{'type': 'string', 'description': '月份 YYYY-MM。'},
      'date': <String, Object>{
        'type': 'string',
        'description': '某一天 YYYY-MM-DD。',
      },
      'direction': <String, Object>{
        'type': 'string',
        'enum': <String>['out', 'income'],
        'description': '收支方向过滤。',
      },
      'keyword': <String, Object>{
        'type': 'string',
        'description': '分类 / 备注关键词。',
      },
      'latest': <String, Object>{
        'type': 'boolean',
        'description': '只取筛选后的最新一笔：业务日期倒序，同日按录入时间倒序。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final month = asString(args['month']);
    final date = asString(args['date']);
    final direction = switch (asString(args['direction'])) {
      'out' => LedgerDirection.out,
      'income' => LedgerDirection.income,
      _ => null,
    };
    final keyword = asString(args['keyword']);
    final latest = args['latest'] == true;
    final records = await services.ledger.list(
      monthKey: month,
      dateKey: date,
      direction: direction,
      keyword: keyword,
    );
    if (records.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.ledger,
          summary: latest
              ? '没有符合条件的${direction == null ? '记账' : directionLabel(direction)}记录'
              : '这段时间没有记账',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
        data: <String, Object>{
          'module': 'ledger',
          'count': 0,
          'records': <Map<String, Object>>[],
        },
      );
    }
    if (latest) {
      // 仓储已按业务日期倒序、同日创建时间倒序排列；筛选发生在取首条之前。
      final record = records.first;
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.ledger,
          summary:
              '最近一笔${directionLabel(record.direction)} · ${formatMoney(record.amountCents)}',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          fields: <CardField>[
            numberField('金额', formatMoney(record.amountCents)),
            field('日期', record.dateKey),
            field('分类', record.categoryName),
            if (record.note.isNotEmpty) field('备注', record.note),
          ],
          // 「最近一笔」只有一条记录、本卡又没有行/动作 → 用它当卡尾快操作的
          // 记录身份（用户拍板「所有卡片都加」；卡尾「删除这笔」）。
          recordId: record.id,
        ),
        data: <String, Object>{
          'module': 'ledger',
          'count': 1,
          'records': <Map<String, Object>>[_recordData(record)],
        },
      );
    }
    final summary = summarizeLedger(records);
    final outTotal = summary.outCents;
    final incomeTotal = summary.incomeCents;
    final scope = date ?? month ?? '全部';
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.ledger,
        summary: '找到 ${records.length} 笔记账（$scope）',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('支出合计', formatMoney(outTotal)),
          numberField('收入合计', formatMoney(incomeTotal)),
          numberField('结余', formatMoney(incomeTotal - outTotal)),
        ],
        rows: records
            .map(
              (record) => CardRow(
                title:
                    '${directionLabel(record.direction)} · ${record.categoryName}',
                tag: record.dateKey,
                value: formatMoney(record.amountCents),
                // ⚠️ 查询卡（CardKind.query）不参与候选重放（无 candidates_confirm
                //   动作、点行只置选中态）→ 只带 id，无需 originToolId/originArgs。
                payload: <String, Object>{'id': record.id},
              ),
            )
            .toList(),
        pageHint: records.length >= 50 ? '还有更多，可以说「继续」看下一页。' : null,
      ),
      data: <String, Object>{
        'module': 'ledger',
        'count': records.length,
        'outCents': outTotal,
        'incomeCents': incomeTotal,
        // 回填必须带可定位的单笔金额和日期，不能只让模型看到合计再猜。
        // 常规查询最多回填 50 条，避免把大账本整批带入续轮上下文。
        'records': records.take(50).map(_recordData).toList(),
        'hasMore': records.length > 50,
      },
    );
  }

  Map<String, Object> _recordData(LedgerRecord record) => <String, Object>{
    'id': record.id,
    'date': record.dateKey,
    'amountCents': record.amountCents,
    'direction': record.direction == LedgerDirection.out ? 'out' : 'income',
    'category': record.categoryName,
    if (record.note.isNotEmpty) 'note': record.note,
  };
}

/// `ledger.update` —— 修改账目（TOOL-AC-10 的修改入口）。
class LedgerUpdateTool extends _LedgerTool {
  /// 构造工具。
  const LedgerUpdateTool()
    : super(
        id: 'ledger.update',
        description:
            '修改一笔已记账目的字段（金额 / 分类 / 日期 / 备注）。'
            '更新同一条记录，不新增。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标账目 id。'},
      'keyword': <String, Object>{
        'type': 'string',
        'description': '目标关键词（找不到唯一目标时用）。',
      },
      'amount': <String, Object>{'type': 'number', 'description': '新金额（元）。'},
      'category': <String, Object>{'type': 'string', 'description': '新分类。'},
      'date': <String, Object>{
        'type': 'string',
        'description': '新日期 YYYY-MM-DD。',
      },
      'note': <String, Object>{'type': 'string', 'description': '新备注。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id', 'amount'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final (record, cardResult) = await resolveTarget(services.ledger, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '没找到要对的那笔记账',
          reason: '没找到要修改的记账。',
        ),
      );
    }

    var updated = record.copyWith(edited: true);
    final disclosures = <CardDisclosure>[];
    final amountArg = args['amount'];
    if (amountArg != null) {
      // ⚠️ 与 ledger.add 同一处解析（B02-3/C02-4）：超两位小数（如 0.123）
      //   如实拒绝，不再静默取整成 0.12；两位小数不被浮点误判。
      final amount = parseLedgerAmountFen(amountArg);
      if (!amount.isOk) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.ledger,
            summary: '这笔没改上',
            reason: amount.error!,
          ),
        );
      }
      updated = updated.copyWith(amountCents: amount.fen);
    }
    final categoryArg = asString(args['category']);
    if (categoryArg != null && categoryArg.isNotEmpty) {
      for (final item in kLedgerCategories) {
        if (item.id == categoryArg || item.name == categoryArg) {
          updated = updated.copyWith(
            categoryId: item.id,
            categoryName: item.name,
            direction: item.direction,
          );
          break;
        }
      }
    }
    // ⚠️ D00b：相对词客户端换算；认不出 → 追问一次，不改库（TOOL-AC-26）。
    final dateResolution = resolveDateArg(args['date'], ctx.todayIso());
    switch (dateResolution) {
      case DateArgAbsent():
        break;
      case DateArgResolved(:final iso):
        if (iso.compareTo(ctx.todayIso()) > 0) {
          return ToolResult(
            status: ToolStatus.failed,
            card: failureCard(
              module: CardModule.ledger,
              summary: '这笔没改上',
              reason: '不能把记账记到未来的日期。',
            ),
          );
        }
        updated = updated.copyWith(dateKey: iso);
      case DateArgUnknown(:final raw):
        return ToolResult(
          status: ToolStatus.needsInput,
          card: CardPayload(
            kind: CardKind.result,
            module: CardModule.ledger,
            summary: '还差一点信息',
            statusLabel: statusLabelFor(ToolStatus.needsInput),
            status: ToolStatus.needsInput,
          ),
          followUp: MissingFieldFollowUp(
            field: 'date',
            question:
                '「$raw」是哪一天我没法确定。说个具体日期好吗（YYYY-MM-DD，'
                '或者说今天 / 昨天 / 前天 / 周几）？没答之前这笔先不改。',
          ),
        );
    }
    final noteArg = asString(args['note']);
    if (noteArg != null) {
      updated = updated.copyWith(note: noteArg.trim());
    }

    final saved = await services.ledger.update(updated);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary:
            '已修改 · ${directionLabel(saved.direction)} · ${formatMoney(saved.amountCents)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[
          field('收支', directionLabel(saved.direction)),
          field('分类', saved.categoryName),
          numberField('金额', formatMoney(saved.amountCents)),
          field('日期', saved.dateKey),
          if (saved.note.isNotEmpty) field('备注', saved.note),
        ],
        actions: <CardAction>[
          viewAction('ledger', saved.id),
          editAction('ledger', saved.id),
          deleteAction('ledger', saved.id),
        ],
        disclosures: disclosures,
      ),
      data: <String, Object>{'module': 'ledger', 'id': saved.id},
    );
  }
}

/// `ledger.delete` —— 删除账目（**确认门**，TOOL-AC-22 同族）。
class LedgerDeleteTool extends _LedgerTool {
  /// 构造工具。
  const LedgerDeleteTool()
    : super(
        id: 'ledger.delete',
        description: '删除一笔账目。不可撤销，必须先经用户确认。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标账目 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
      // ⚠️ **D-B8-04**：**不再**暴露 `confirmed` —— 那是模型可自填的参数，
      //   模型自行传 true 就能绕过确认卡（设备实证：直删 milk2 / yogurt）。
      //   「用户已同意」的凭证是**确认单**（`ctx.confirmationId`，系统登记）。
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final (record, cardResult) = await resolveTarget(services.ledger, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '没找到要删的那笔记账',
          reason: '没找到要删的记账。',
        ),
      );
    }
    // ⚠️ **D-B8-04**：确认凭证 = **确认单**（`ctx.confirmationId`，系统登记），
    //   **不是**模型可自填的 `args['confirmed']`（模型传 true 就能绕过确认卡直删）。
    //   `args['confirmed']` 即便传入也**一律忽略**（防御纵深）。
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'ledger.delete:${record.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question:
            '要删掉「${directionLabel(record.direction)} ${record.categoryName} '
            '${formatMoney(record.amountCents)}」这笔吗？',
        scope: '删除后这笔记账不再出现在统计里，其他记账不受影响。',
        irreversible: '此操作不可撤销。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.ledger, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{'module': 'ledger', 'id': record.id},
      );
    }
    await services.ledger.remove(record.id);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '已删除一笔记账 · ${formatMoney(record.amountCents)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('收支', directionLabel(record.direction)),
          field('分类', record.categoryName),
          numberField('金额', formatMoney(record.amountCents)),
          field('日期', record.dateKey),
        ],
      ),
      data: <String, Object>{'module': 'ledger', 'id': record.id},
    );
  }
}

/// `ledger.stats` —— 统计（TOOL-AC-25；**数值一律确定性算法**）。
class LedgerStatsTool extends _LedgerTool {
  /// 构造工具。
  const LedgerStatsTool()
    : super(
        id: 'ledger.stats',
        description:
            '账目统计：月收入 / 月支出 / 结余、分类占比、近六个月趋势。'
            '数值按确定性算法给出，不要自己心算。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'month': <String, Object>{
        'type': 'string',
        'description': '月份 YYYY-MM，默认本月。',
      },
      'scope': <String, Object>{
        'type': 'string',
        'enum': <String>['current', 'last'],
        'description': 'current 本月 / last 上个月。',
      },
      'direction': <String, Object>{
        'type': 'string',
        'enum': <String>['out', 'income'],
        'description': '只看支出或只看收入。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final today = ctx.todayIso();
    final now = ctx.clock();
    final scope = asString(args['scope']);
    final monthArg = asString(args['month']);
    final month =
        monthArg ??
        (scope == 'last'
            ? formatIsoDate(DateTime(now.year, now.month - 1, 1))
                  .substring(0, 7)
            : today.substring(0, 7));

    // ⚠️ D00d ②：`direction` 接入（schema 已声明但旧 execute 从未读取）。
    //   F05-B3：默认支出；月摘要仍给完整收支 / 结余 / 笔数。
    final directionArg = asString(args['direction']) ?? 'out';
    final direction = directionArg == 'income'
        ? LedgerDirection.income
        : LedgerDirection.out;

    final records = await services.ledger.list(monthKey: month);
    var outTotal = 0;
    var incomeTotal = 0;
    final byCategory = <String, int>{};
    for (final record in records) {
      if (record.direction == LedgerDirection.out) {
        outTotal += record.amountCents;
        if (direction == LedgerDirection.out) {
          byCategory[record.categoryName] =
              (byCategory[record.categoryName] ?? 0) + record.amountCents;
        }
      } else {
        incomeTotal += record.amountCents;
        if (direction == LedgerDirection.income) {
          byCategory[record.categoryName] =
              (byCategory[record.categoryName] ?? 0) + record.amountCents;
        }
      }
    }
    final directionTotal = direction == LedgerDirection.out
        ? outTotal
        : incomeTotal;

    // ⚠️ D00d ③：分类百分比按 ledger F05-B7 尾差分配（1单位=0.1个百分点，
    //   1000−Σ舍入单位 加到**金额最大**类；同额 → 固定分类顺序较前者吸收）。
    final categoryRows = ledgerCategoryRows(
      byCategory: byCategory,
      total: directionTotal,
    );

    // ⚠️ D00d ①：趋势锚定**所选月**（旧实现锚定当前月 → 偷换所选月，违反
    //   F05-B6「不随本地当前月偷换」）；按 direction 计数；零月不画非零值。
    final trendPoints = <TrendPoint>[];
    final anchor = parseIsoDate('$month-01');
    if (anchor == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '这笔统计没算出来',
          reason: '月份要写成 YYYY-MM 这样的真实月份。',
        ),
      );
    }
    for (var i = 5; i >= 0; i--) {
      final point = DateTime(anchor.year, anchor.month - i, 1);
      final key = formatIsoDate(point).substring(0, 7);
      final monthly = await services.ledger.list(monthKey: key);
      var monthSum = 0;
      for (final record in monthly) {
        if (record.direction == direction) monthSum += record.amountCents;
      }
      trendPoints.add(TrendPoint(month: key, amountFen: monthSum));
    }
    final typeLabel = directionLabel(direction);
    final trendStart = trendPoints.first.month;
    final trendEnd = trendPoints.last.month;

    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.ledger,
        summary: '$month 记账合计',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('支出', formatMoney(outTotal)),
          numberField('收入', formatMoney(incomeTotal)),
          numberField('结余', formatMoney(incomeTotal - outTotal)),
          numberField('笔数', '${records.length}'),
        ],
        rows: categoryRows,
        // ⚠️ 需求稿 §4.4：原「近六个月支出：…」长披露行被折线图 + 可展开逐月
        //   金额取代；这里只保留**短标题**（起止年月 + 收支类型，F05-B6/B12）。
        disclosures: <CardDisclosure>[
          CardDisclosure(
            text: '$typeLabel趋势 $trendStart 至 $trendEnd（共 6 个自然月，末位为所选月）',
            tone: 'hint',
          ),
        ],
        trend: trendPoints,
      ),
      data: <String, Object>{
        'module': 'ledger',
        'month': month,
        'direction': directionArg,
        'outCents': outTotal,
        'incomeCents': incomeTotal,
        'count': records.length,
        // stat.trend[]（F05 字段表）：month + amountFen，升序 6 位。
        'trend': <Map<String, Object>>[
          for (final point in trendPoints)
            <String, Object>{
              'month': point.month,
              'amountFen': point.amountFen,
            },
        ],
      },
    );
  }
}

/// 分类排行行（F05-B7 尾差分配 + 合并桶百分比 = 成员单位之和）。
///
/// 算法（F-05「百分比与合并的唯一算法」，TOOL-AC-31）：
///   1. 整数分累加每类金额与当前类型总额；总额 0 → 不算除法、全 0 占比；
///   2. 每类 `份额 × 1000` 四舍五入为整数单位（1 单位 = 0.1 个百分点）；
///   3. `1000 − Σ单位` 加到**金额最大**类；同额 → 固定分类顺序较前者吸收；
///   4. 排行按**原金额**排序展示，不按舍入后百分比重排；
///   5. 超 5 类合并桶：金额 = 成员整数分之和，百分比 = 成员单位之和（不再单独舍入）。
List<CardRow> ledgerCategoryRows({
  required Map<String, int> byCategory,
  required int total,
}) {
  if (byCategory.isEmpty) return const <CardRow>[];
  // 固定分类顺序（F-02 固定 16 类序；未知分类排最后）。
  int fixedOrder(String name) {
    for (var i = 0; i < kLedgerCategories.length; i++) {
      if (kLedgerCategories[i].name == name) return i;
    }
    return kLedgerCategories.length;
  }

  final entries = byCategory.entries.toList()
    ..sort((a, b) {
      final byAmount = b.value.compareTo(a.value);
      return byAmount != 0 ? byAmount : fixedOrder(a.key) - fixedOrder(b.key);
    });

  // 单位分配（总额 0 → 全 0 单位；不算除法）。
  // 单位 = 份额×1000（1 单位 = 0.1 个百分点）→ `amount×1000/total` 四舍五入。
  final units = <String, int>{
    for (final entry in entries)
      entry.key: total == 0 ? 0 : ((entry.value * 1000 / total).round()),
  };
  if (total > 0 && units.isNotEmpty) {
    var sum = 0;
    for (final value in units.values) {
      sum += value;
    }
    final diff = 1000 - sum;
    if (diff != 0) {
      // 吸收类 = 金额最大（entries 已按金额降序 → 首位）；同额已在排序时
      // 由固定分类顺序决胜。
      final absorb = entries.first.key;
      units[absorb] = units[absorb]! + diff;
    }
  }

  String pctOf(String key) {
    final value = units[key] ?? 0;
    return (value / 10).toStringAsFixed(1);
  }

  final rows = <CardRow>[];
  for (final entry in entries.take(5)) {
    rows.add(
      CardRow(
        title: entry.key,
        value: '${formatMoney(entry.value)}（${pctOf(entry.key)}%）',
        payload: <String, Object>{'category': entry.key},
      ),
    );
  }
  if (entries.length > 5) {
    var rest = 0;
    var restUnits = 0;
    for (final entry in entries.skip(5)) {
      rest += entry.value;
      restUnits += units[entry.key] ?? 0;
    }
    rows.add(
      CardRow(
        title: '其他（合并）',
        value: '${formatMoney(rest)}（${(restUnits / 10).toStringAsFixed(1)}%）',
      ),
    );
  }
  return rows;
}

/// 趋势金额的 k 缩写（F05-B12：k = 千元；达到 1000 元才用 k，最多 1 位小数）。
///
/// 完整金额恒由 `formatMoney` 另行给出（缩写不参与汇总、不替代完整可读金额）。
String formatTrendAmount(int fen) {
  if (fen < 100000) return formatMoney(fen);
  final yuan = fen / 100;
  final k = yuan / 1000;
  final text = k >= 100
      ? k.toStringAsFixed(0)
      : k.toStringAsFixed(1).replaceAll(RegExp(r'\.?0$'), '');
  return '$text k';
}

/// `ledger.clear` —— 清空账目（**强确认**，TOOL-AC-22）。
class LedgerClearTool extends _LedgerTool {
  /// 构造工具。
  const LedgerClearTool()
    : super(
        id: 'ledger.clear',
        description:
            '清空全部账目。只清账目，不动物品 / 待办 / 体重 / 密钥。'
            '不可撤销，必须先经用户确认。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      // ⚠️ **D-B8-04**：**不再**暴露 `confirmed` —— 那是模型可自填的参数，
      //   模型自行传 true 就能绕过确认卡（设备实证：直删 milk2 / yogurt）。
      //   「用户已同意」的凭证是**确认单**（`ctx.confirmationId`，系统登记）。
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    // ⚠️ **D-B8-04**：确认凭证 = **确认单**（`ctx.confirmationId`，系统登记），
    //   **不是**模型可自填的 `args['confirmed']`（模型传 true 就能绕过确认卡直删）。
    //   `args['confirmed']` 即便传入也**一律忽略**（防御纵深）。
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      const confirmationId = 'ledger.clear';
      const info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要清空全部记账吗？',
        scope: '只清记账和它的临时数据；物品、待办、体重、密钥都不受影响。',
        irreversible: '此操作不可撤销。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.ledger, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
      );
    }
    final existing = await services.ledger.list();
    await services.ledger.clear();
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '已清空记账',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[numberField('清除笔数', '${existing.length}')],
      ),
      data: <String, Object>{'module': 'ledger', 'cleared': existing.length},
    );
  }
}
