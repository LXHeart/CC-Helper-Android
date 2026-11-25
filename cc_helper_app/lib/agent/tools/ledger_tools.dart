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

import '../card_helpers.dart';
import '../data_repositories.dart';
import '../date_utils.dart';
import '../domain_models.dart';
import '../json_utils.dart';
import '../tool_registry.dart';

/// 金额下限（分）。
const int kMinAmountCents = 1;

/// 金额上限（分；9,999,999.99 元）。
const int kMaxAmountCents = 999999999;

/// 金额格式（`¥` + 两位小数）。
String formatMoney(int cents) => '¥${(cents / 100).toStringAsFixed(2)}';

/// 收支方向的中文标签。
String directionLabel(LedgerDirection direction) =>
    direction == LedgerDirection.out ? '支出' : '收入';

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
  Future<(LedgerRecord?, ToolResult?)> resolveTarget(
    LedgerRepository repo,
    Map<String, Object> args,
  ) async {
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
        .where((record) =>
            record.categoryName.contains(keyword) ||
            record.note.contains(keyword))
        .toList();
    if (hits.isEmpty) return (null, _notFound(keyword));
    if (hits.length == 1) return (hits.first, null);
    final rows = hits
        .map((record) => CardRow(
              title: '${directionLabel(record.direction)} · ${record.categoryName}',
              tag: record.dateKey,
              value: formatMoney(record.amountCents),
              payload: <String, Object>{'id': record.id},
            ))
        .toList();
    return (
      null,
      ToolResult(
        status: ToolStatus.candidates,
        card: candidatesCard(
          module: CardModule.ledger,
          summary: '找到 ${hits.length} 条相关的账目',
          question: '要改哪一条？',
          candidates: rows,
          hint: '选一条再确定，也可以直接说清楚是哪一笔。',
        ),
        followUp: CandidatesFollowUp(
          question: '要改哪一条？',
          candidates: rows,
        ),
      ),
    );
  }

  /// 没找到目标。
  ToolResult _notFound(String what) => ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.ledger,
          summary: '没找到要对的那笔账目',
          reason: '没找到「$what」相关的账目，可以说清楚日期或分类再试一次。',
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
          question: '要处理哪一笔账目？说个日期或分类就行。',
        ),
      );
}

/// `ledger.add` —— 记一笔（TOOL-AC-02/03/04/05/06）。
class LedgerAddTool extends _LedgerTool {
  /// 构造工具。
  const LedgerAddTool()
      : super(
          id: 'ledger.add',
          description: '记一笔账。金额必填；分类缺省时先追问一次，用户说「随便」就落'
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
      'note': <String, Object>{
        'type': 'string',
        'description': '备注（≤50 字）。',
      },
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

    // ① 金额（必填；缺 → 追问一次，TOOL-AC-03）。
    final amountValue = asDouble(args['amount']);
    if (amountValue == null) {
      return _askAmount();
    }
    if (amountValue <= 0 || amountValue > 9999999.99) {
      return _fail('金额要在 0.01 到 9,999,999.99 之间。');
    }
    final cents = (amountValue * 100).round();
    if (cents < kMinAmountCents || cents > kMaxAmountCents) {
      return _fail('金额要在 0.01 到 9,999,999.99 之间。');
    }
    final hasFraction = (amountValue * 100).round() != (amountValue * 100).floorToDouble();
    if (hasFraction) {
      return _fail('金额最多两位小数。');
    }

    // ② 日期（默认今天；未来日期拒绝并说明，B3.3/B3.4、TOOL-AC-05）。
    final dateArg = asString(args['date']);
    var dateKey = today;
    if (dateArg != null && dateArg.isNotEmpty) {
      final parsed = parseIsoDate(dateArg);
      if (parsed == null) {
        return _fail('日期写法不对，要 YYYY-MM-DD 这样的真实日期。');
      }
      if (formatIsoDate(parsed).compareTo(today) > 0) {
        return _fail('不能记未来的账，这条没有记上。');
      }
      dateKey = formatIsoDate(parsed);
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
    if (fallbackAsked || category.id == 'otherExpense' || category.id == 'otherIncome') {
      if (fallbackAsked) {
        disclosures.add(const CardDisclosure(
          text: '分类按你说的记为「其他」这一类了。',
          tone: 'hint',
        ));
      }
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.ledger,
        summary: '已记一笔${directionLabel(record.direction)} · ${formatMoney(record.amountCents)}',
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
    final cents = ((asDouble(args['amount']) ?? 0) * 100).round();
    final category = _resolveCategory(
      asString(args['category']) ?? '',
      asString(args['direction']) == 'income'
          ? LedgerDirection.income
          : LedgerDirection.out,
    );
    return fingerprint(<String, Object?>{
      'date': asString(args['date']) ?? '',
      'direction': category?.direction.name ?? 'out',
      'cents': cents,
      'category': category?.id ?? '',
    });
  }

  @override
  bool isSameBusiness(Map<String, Object> a, Map<String, Object> b) {
    final aCents = ((asDouble(a['amount']) ?? 0) * 100).round();
    final bCents = ((asDouble(b['amount']) ?? 0) * 100).round();
    if (aCents != bCents) return false;
    final aDate = asString(a['date']) ?? '';
    final bDate = asString(b['date']) ?? '';
    if (aDate.isNotEmpty && bDate.isNotEmpty && aDate != bDate) return false;
    return true;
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
        followUp: const MissingFieldFollowUp(
          field: 'amount',
          question: '这笔多少钱？',
        ),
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
          description: '查账目。可按月份、某一天、收支方向、关键词过滤；'
              '「今天花了多少」= 当日支出合计。',
          jsonSchema: _schema,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'month': <String, Object>{'type': 'string', 'description': '月份 YYYY-MM。'},
      'date': <String, Object>{'type': 'string', 'description': '某一天 YYYY-MM-DD。'},
      'direction': <String, Object>{
        'type': 'string',
        'enum': <String>['out', 'income'],
        'description': '收支方向过滤。',
      },
      'keyword': <String, Object>{'type': 'string', 'description': '分类 / 备注关键词。'},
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
          summary: '这段时间没有账目',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
      );
    }
    var outTotal = 0;
    var incomeTotal = 0;
    for (final record in records) {
      if (record.direction == LedgerDirection.out) {
        outTotal += record.amountCents;
      } else {
        incomeTotal += record.amountCents;
      }
    }
    final scope = date ?? month ?? '全部';
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.ledger,
        summary: '找到 ${records.length} 笔账目（$scope）',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('支出合计', formatMoney(outTotal)),
          numberField('收入合计', formatMoney(incomeTotal)),
          numberField('结余', formatMoney(incomeTotal - outTotal)),
        ],
        rows: records
            .map((record) => CardRow(
                  title: '${directionLabel(record.direction)} · ${record.categoryName}',
                  tag: record.dateKey,
                  value: formatMoney(record.amountCents),
                  payload: <String, Object>{'id': record.id},
                ))
            .toList(),
        pageHint: records.length >= 50 ? '还有更多，可以说「继续」看下一页。' : null,
      ),
      data: <String, Object>{
        'module': 'ledger',
        'count': records.length,
        'outCents': outTotal,
        'incomeCents': incomeTotal,
      },
    );
  }
}

/// `ledger.update` —— 修改账目（TOOL-AC-10 的修改入口）。
class LedgerUpdateTool extends _LedgerTool {
  /// 构造工具。
  const LedgerUpdateTool()
      : super(
          id: 'ledger.update',
          description: '修改一笔已记账目的字段（金额 / 分类 / 日期 / 备注）。'
              '更新同一条记录，不新增。',
          jsonSchema: _schema,
          isWrite: true,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标账目 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词（找不到唯一目标时用）。'},
      'amount': <String, Object>{'type': 'number', 'description': '新金额（元）。'},
      'category': <String, Object>{'type': 'string', 'description': '新分类。'},
      'date': <String, Object>{'type': 'string', 'description': '新日期 YYYY-MM-DD。'},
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
          summary: '没找到要对的那笔账目',
          reason: '没找到要修改的账目。',
        ),
      );
    }

    var updated = record.copyWith(edited: true);
    final disclosures = <CardDisclosure>[];
    final amountValue = asDouble(args['amount']);
    if (amountValue != null) {
      if (amountValue <= 0 || amountValue > 9999999.99) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.ledger,
            summary: '这笔没改上',
            reason: '金额要在 0.01 到 9,999,999.99 之间。',
          ),
        );
      }
      updated = updated.copyWith(amountCents: (amountValue * 100).round());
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
    final dateArg = asString(args['date']);
    if (dateArg != null && dateArg.isNotEmpty) {
      final parsed = parseIsoDate(dateArg);
      if (parsed == null) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.ledger,
            summary: '这笔没改上',
            reason: '日期写法不对，要 YYYY-MM-DD 这样的真实日期。',
          ),
        );
      }
      if (formatIsoDate(parsed).compareTo(ctx.todayIso()) > 0) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.ledger,
            summary: '这笔没改上',
            reason: '不能把账目记到未来的日期。',
          ),
        );
      }
      updated = updated.copyWith(dateKey: formatIsoDate(parsed));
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
        summary: '已修改 · ${directionLabel(saved.direction)} · ${formatMoney(saved.amountCents)}',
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
          summary: '没找到要删的那笔账目',
          reason: '没找到要删的账目。',
        ),
      );
    }
    // ⚠️ **D-B8-04**：确认凭证 = **确认单**（`ctx.confirmationId`，系统登记），
    //   **不是**模型可自填的 `args['confirmed']`（模型传 true 就能绕过确认卡直删）。
    //   `args['confirmed']` 即便传入也**一律忽略**（防御纵深）。
    final confirmed = ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'ledger.delete:${record.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要删掉「${directionLabel(record.direction)} ${record.categoryName} '
            '${formatMoney(record.amountCents)}」这笔吗？',
        scope: '删除后这笔账目不再出现在统计里，其他账目不受影响。',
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
        summary: '已删除一笔账目 · ${formatMoney(record.amountCents)}',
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
          description: '账目统计：月收入 / 月支出 / 结余、分类占比、近六个月趋势。'
              '数值按确定性算法给出，不要自己心算。',
          jsonSchema: _schema,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'month': <String, Object>{'type': 'string', 'description': '月份 YYYY-MM，默认本月。'},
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
    final month = monthArg ??
        (scope == 'last'
            ? formatIsoDate(DateTime(now.year, now.month - 1, 1)).substring(0, 7)
            : today.substring(0, 7));

    final records = await services.ledger.list(monthKey: month);
    var outTotal = 0;
    var incomeTotal = 0;
    final byCategory = <String, int>{};
    for (final record in records) {
      if (record.direction == LedgerDirection.out) {
        outTotal += record.amountCents;
        byCategory[record.categoryName] =
            (byCategory[record.categoryName] ?? 0) + record.amountCents;
      } else {
        incomeTotal += record.amountCents;
      }
    }

    final categories = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final rows = <CardRow>[];
    for (final entry in categories.take(5)) {
      final percent = outTotal == 0 ? 0.0 : entry.value * 100 / outTotal;
      rows.add(CardRow(
        title: entry.key,
        value: '${formatMoney(entry.value)}（${percent.toStringAsFixed(1)}%）',
        payload: <String, Object>{'category': entry.key},
      ));
    }
    if (categories.length > 5) {
      var rest = 0;
      for (final entry in categories.skip(5)) {
        rest += entry.value;
      }
      final percent = outTotal == 0 ? 0.0 : rest * 100 / outTotal;
      rows.add(CardRow(
        title: '其他（合并）',
        value: '${formatMoney(rest)}（${percent.toStringAsFixed(1)}%）',
      ));
    }

    // 近六个月趋势（含所选月）。
    final trend = <CardField>[];
    for (var i = 5; i >= 0; i--) {
      final point = DateTime(now.year, now.month - i, 1);
      final key = formatIsoDate(point).substring(0, 7);
      final monthly = await services.ledger.list(monthKey: key);
      var monthOut = 0;
      for (final record in monthly) {
        if (record.direction == LedgerDirection.out) monthOut += record.amountCents;
      }
      trend.add(numberField(key, formatMoney(monthOut)));
    }

    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.ledger,
        summary: '$month 账目合计',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('支出', formatMoney(outTotal)),
          numberField('收入', formatMoney(incomeTotal)),
          numberField('结余', formatMoney(incomeTotal - outTotal)),
          numberField('笔数', '${records.length}'),
        ],
        rows: rows,
        disclosures: <CardDisclosure>[
          CardDisclosure(text: '近六个月支出：${trend.map((f) => '${f.label} ${f.value}').join('，')}',
              tone: 'hint'),
        ],
      ),
      data: <String, Object>{
        'module': 'ledger',
        'month': month,
        'outCents': outTotal,
        'incomeCents': incomeTotal,
        'count': records.length,
      },
    );
  }
}

/// `ledger.clear` —— 清空账目（**强确认**，TOOL-AC-22）。
class LedgerClearTool extends _LedgerTool {
  /// 构造工具。
  const LedgerClearTool()
      : super(
          id: 'ledger.clear',
          description: '清空全部账目。只清账目，不动物品 / 待办 / 体重 / 密钥。'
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
    final confirmed = ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      const confirmationId = 'ledger.clear';
      const info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要清空全部账目吗？',
        scope: '只清账目和它的临时数据；物品、待办、体重、密钥都不受影响。',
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
        summary: '已清空账目',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('清除笔数', '${existing.length}'),
        ],
      ),
      data: <String, Object>{'module': 'ledger', 'cleared': existing.length},
    );
  }
}
