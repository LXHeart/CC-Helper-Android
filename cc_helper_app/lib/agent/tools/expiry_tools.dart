// ============================================================================
// agent/tools/expiry_tools.dart —— 保质期工具族（agent-tools §3）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §3（expiry.query / add / update / delete /
//       ack / restore / handle / stats / category.*）+ §9（TOOL-AC-01/07/08/09）
//       + docs/requirements/expiry/prd.md（F-01/F-02/F-03/F-04/F-06、§6.4 校验、
//         §7.1 派生字段）
//
// 【口径要点】
//   · 名称 1–30 字；三组日期（生产+保质期 / 开封+开封后期限 / 直填到期日）
//     **至少一组**，缺组**追问一次**（TOOL-AC-07）；
//   · 录入时**已过期允许保存**并如实提示；
//   · 分类删除**对齐 AD-037 UI 编排**（AD-039② 修订旧口径「有物品拒绝删除」）：
//     默认分类拒绝；非默认分类先置空物品（物品保留、归「未分类」）再删类，
//     结果卡披露保留数；
//   · `expiry.ack` 写 ackAt（物品**仍留在台账与统计**，文案不得说成「删除」，
//     TOOL-AC-09）；`expiry.restore` 清 ackAt；
//   · `expiry.handle` 写 handledAt（退出统计卡 / 提醒），**走确认门**且问句写清后果；
//   · 删除走**确认门**（TOOL-AC-08）。
// ============================================================================

import '../../core_logic/core/core.dart' show coreCategoryIsDefault;
import '../../core_logic/expiry/expiry_guard.dart';
import '../card_helpers.dart';
import '../data_repositories.dart';
import '../domain_models.dart';
import '../expiry_rules.dart';
import '../json_utils.dart';
import '../tool_registry.dart';
import 'date_arg.dart';
// ⚠️ **批 6 / client-notify-b6**：取消预排钩子（**顶层函数** → 工具层零结构改动）。
import '../../notify/notify_hooks.dart';
import '../commands/expiry_commands.dart';

/// 保质期工具族。
class ExpiryTools {
  /// 构造工具族（无状态）。
  const ExpiryTools();

  /// 全部保质期工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    ExpiryAddTool(),
    ExpiryQueryTool(),
    ExpiryUpdateTool(),
    ExpiryDeleteTool(),
    ExpiryAckTool(),
    ExpiryRestoreTool(),
    ExpiryHandleTool(),
    ExpiryStatsTool(),
    ExpiryCategoryAddTool(),
    ExpiryCategoryRenameTool(),
    ExpiryCategoryDeleteTool(),
  ];
}

/// 复用包含年份上界检查的统一状态规则。
ExpiryStatus guardedStatusOf(
  ExpiryRecord record,
  DateTime today,
  int thresholdDays,
) => statusOf(record, today, thresholdDays);

/// 保质期工具基类（共用目标定位）。
abstract class _ExpiryTool extends ToolSpec {
  /// 构造工具。
  const _ExpiryTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
  }) : super(module: CardModule.expiry);

  /// 定位目标物品：0 → 失败；1 → 返回；多个 → 多候选卡（TOOL-AC-01）。
  Future<(ExpiryRecord?, ToolResult?)> resolveTarget(
    ExpiryRepository repo,
    Map<String, Object> args,
  ) async {
    // ⚠️ 局部名用 `targetId`，避免遮蔽 ToolSpec 的 `id`（候选卡 payload
    //   里 `originToolId` 必须是发起工具自己的 id）。
    final targetId = asString(args['id']);
    if (targetId != null && targetId.isNotEmpty) {
      final record = await repo.find(targetId);
      if (record == null) return (null, _notFound(targetId));
      return (record, null);
    }
    final keyword = asString(args['keyword']) ?? asString(args['name']);
    if (keyword == null || keyword.isEmpty) {
      return (null, _needTarget());
    }
    final hits = await repo.findByKeyword(keyword);
    if (hits.isEmpty) return (null, _notFound(keyword));
    if (hits.length == 1) return (hits.first, null);
    final rows = hits
        .map(
          (item) => CardRow(
            title: item.name,
            tag: item.categoryName,
            value: _daysLabel(item),
            // ⚠️ **批 10 · B05-1 配套（S10-5 候选卡「确定」按原工具重放）**：
            //   payload 携带发起工具 id 与原始参数（去掉目标定位字段
            //   id / keyword）。控制器按 `originToolId + {…originArgs,
            //   id: 选中项}` 重放，删除类自然落入既有确认门 —— 不再一律
            //   派发 `$module.delete`。注：expiry.update 的 `name` 是数据
            //   字段（新名称）不是目标定位字段，保留以便重放改名。
            payload: <String, Object>{
              'id': item.id,
              'originToolId': id,
              'originArgs': _originArgsOf(args),
            },
          ),
        )
        .toList();
    return (
      null,
      ToolResult(
        status: ToolStatus.candidates,
        card: candidatesCard(
          module: CardModule.expiry,
          summary: '找到 ${hits.length} 件叫「$keyword」的物品',
          question: '要处理哪一件？',
          candidates: rows,
          hint: '选一件再确定，也可以直接说清楚是哪件。',
        ),
        followUp: CandidatesFollowUp(question: '要处理哪一件？', candidates: rows),
      ),
    );
  }

  /// 剩余天数的展示文案。
  String _daysLabel(ExpiryRecord item) {
    final date = effectiveExpiryDate(item);
    if (date == null) return '日期无效';
    final days = remainingExpiryDays(date, DateTime.now());
    return remainingDaysLabel(days);
  }

  /// 候选卡重放用的原始参数（去掉目标定位字段 `id` / `keyword`）。
  Map<String, Object> _originArgsOf(Map<String, Object> args) {
    final out = <String, Object>{};
    for (final entry in args.entries) {
      if (entry.key == 'id' || entry.key == 'keyword') continue;
      out[entry.key] = entry.value;
    }
    return out;
  }

  /// 没找到。
  ToolResult _notFound(String what) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.expiry,
      summary: '没找到要找的那件物品',
      reason: '没找到「$what」相关的东西，说清楚名字再试一次。',
    ),
  );

  /// 缺目标。
  ToolResult _needTarget() => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.expiry,
      summary: '要处理哪一件？',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: const MissingFieldFollowUp(
      field: 'target',
      question: '要处理哪一件东西？把名字说出来就行。',
    ),
  );

  /// 编辑路径的日期解析（null = 未提供 / 认不出；配合 [_updateDateAsk] 追问）。
  String? _updateDateArg(Object? value, ToolContext ctx) {
    final text = asString(value);
    if (text == null || text.isEmpty) return null;
    final resolution = resolveDateArg(text, ctx.todayIso());
    if (resolution is DateArgResolved) return resolution.iso;
    return null;
  }

  /// 参数是否给了非空内容（区分「没给」与「给了但认不出」）。
  bool _isNonEmptyArg(Object? value) {
    final text = asString(value);
    return text != null && text.trim().isNotEmpty;
  }

  /// 编辑路径的日期追问卡（词表外 / 非法日期 → 追问一次，不改库）。
  ToolResult _updateDateAsk(String field, Object? raw) {
    return ToolResult(
      status: ToolStatus.needsInput,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '还差一点信息',
        statusLabel: statusLabelFor(ToolStatus.needsInput),
        status: ToolStatus.needsInput,
      ),
      followUp: MissingFieldFollowUp(
        field: field,
        question:
            '「${asString(raw) ?? ''}」我没法确定是哪天。说个具体日期好吗'
            '（YYYY-MM-DD，或者说今天 / 明天 / 周几）？没答之前这条先不改。',
      ),
    );
  }

  /// §6.4 未来日期追问（批 10 · B01-3）：生产 / 开封日期 > 今天 → 追问
  /// 确认而不落库（PRD §6.4「生产日期不能晚于今天」口径；直填到期日除外
  /// —— 到期日本来就在未来）。
  ToolResult _futureDateAsk(
    String field,
    String iso,
    String label,
    String todayIso,
  ) {
    return ToolResult(
      status: ToolStatus.needsInput,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '日期好像不对',
        statusLabel: statusLabelFor(ToolStatus.needsInput),
        status: ToolStatus.needsInput,
      ),
      followUp: MissingFieldFollowUp(
        field: field,
        question:
            '$label $iso 还没到呢（今天是 $todayIso）。'
            '是不是年份说错了？给一个不晚于今天的日期，这条先不记。',
      ),
    );
  }
}

/// `expiry.add` —— 新增物品（TOOL-AC-07）。
class ExpiryAddTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryAddTool()
    : super(
        id: 'expiry.add',
        description:
            '新增一件物品。名称必填；生产日期+保质期 / 开封日期+开封后期限 / '
            '直填到期日，三组里至少给一组，缺了就先问一次。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{'type': 'string', 'description': '物品名（1–30 字）。'},
      'category': <String, Object>{'type': 'string', 'description': '分类名。'},
      'productionDate': <String, Object>{
        'type': 'string',
        'description': '生产日期 YYYY-MM-DD。',
      },
      'shelfLifeValue': <String, Object>{
        'type': 'integer',
        'description': '保质期数值。',
      },
      'shelfLifeUnit': <String, Object>{
        'type': 'string',
        'enum': <String>['y', 'm', 'd'],
        'description': '保质期单位：y 年 / m 个月 / d 天。',
      },
      'openDate': <String, Object>{
        'type': 'string',
        'description': '开封日期 YYYY-MM-DD。',
      },
      'openLifeValue': <String, Object>{
        'type': 'integer',
        'description': '开封后期限数值。',
      },
      // ⚠️ **批 10 · B01-2**：openLifeUnit 收敛为 m/d（PRD §7.1「m 月 / d 天」；
      //   旧 enum 允许 y，展示层按加年、提醒引擎按加月 → 同一件物品两条到期日）。
      'openLifeUnit': <String, Object>{
        'type': 'string',
        'enum': <String>['m', 'd'],
        'description': '开封后期限单位：m 个月 / d 天（不支持年）。',
      },
      'directExpiryDate': <String, Object>{
        'type': 'string',
        'description': '直填到期日 YYYY-MM-DD。',
      },
    },
    'required': <String>['name'],
  };

  @override
  List<String> get askableFields => <String>[
    'name',
    'productionDate',
    'directExpiryDate',
  ];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final name = (asString(args['name']) ?? '').trim();
    if (name.isEmpty) {
      return _ask('name', '这件东西叫什么？');
    }
    if (name.length > 30) {
      return _fail('物品名最多 30 个字，这条没加上。');
    }

    final today = ctx.todayIso();

    // 三组日期：至少一组（半组 = 有日期无期限 → 拒绝）；相对词客户端换算（D00b）。
    final productionDate = _dateArg(args['productionDate'], today);
    final shelfValue = asInt(args['shelfLifeValue']);
    final shelfUnit = asString(args['shelfLifeUnit']) ?? 'm';
    final openDate = _dateArg(args['openDate'], today);
    final openValue = asInt(args['openLifeValue']);
    // ⚠️ **批 10 · B01-2**：单位收敛 m/d；词表外 / 存量 'y' 一律按月解释
    //   （normalizeOpenLifeUnit；schema enum 已收敛，这里是纵深防御）。
    final openUnit = normalizeOpenLifeUnit(
      asString(args['openLifeUnit']) ?? 'd',
    );
    final directDate = _dateArg(args['directExpiryDate'], today);

    if (productionDate != null && shelfValue == null) {
      return _ask('shelfLifeValue', '生产日期有了，保质期是多久？（比如 6 个月）');
    }
    if (shelfValue != null && productionDate == null) {
      return _ask('productionDate', '保质期有了，生产日期是哪天？');
    }
    if (openDate != null && openValue == null) {
      return _ask('openLifeValue', '开封日期有了，开封后还能放多久？');
    }
    if (openValue != null && openDate == null) {
      return _ask('openDate', '开封后期限有了，开封日期是哪天？');
    }
    if (productionDate == null && openDate == null && directDate == null) {
      return _ask(
        'expiryDate',
        '这件东西的期限怎么说？给生产日期加保质期、开封日期加开封后期限，'
            '或者直接说到期日都行。',
      );
    }
    // ⚠️ **批 10 · B01-3**（§6.4）：生产 / 开封日期晚于今天 → 追问不落库
    //   （用户说错年份照存会埋下永不提醒的错档；直填到期日不在此限）。
    if (productionDate != null && isDateAfterToday(productionDate, today)) {
      return _futureDateAsk('productionDate', productionDate, '生产日期', today);
    }
    if (openDate != null && isDateAfterToday(openDate, today)) {
      return _futureDateAsk('openDate', openDate, '开封日期', today);
    }
    if (shelfValue != null && (shelfValue < 1 || shelfValue > 9999)) {
      return _fail('保质期要是 1 到 9999 之间的整数。');
    }
    if (openValue != null && (openValue < 1 || openValue > 9999)) {
      return _fail('开封后期限要是 1 到 9999 之间的整数。');
    }

    // 分类：没给就落「其他」。
    final categories = await services.expiry.categories();
    final categoryArg = (asString(args['category']) ?? '').trim();
    var category = <ExpiryCategory>[];
    for (final item in categories) {
      if (item.name == categoryArg) category = <ExpiryCategory>[item];
    }
    final categoryId = category.isEmpty ? 'c_other' : category.first.id;
    final categoryName = category.isEmpty ? '其他' : category.first.name;

    final record = await services.expiry.add(
      ExpiryRecord(
        id: '',
        name: name,
        categoryId: categoryId,
        categoryName: categoryName,
        productionDate: productionDate,
        shelfLifeValue: shelfValue,
        shelfLifeUnit: shelfValue == null ? null : shelfUnit,
        openDate: openDate,
        openLifeValue: openValue,
        openLifeUnit: openValue == null ? null : openUnit,
        directExpiryDate: directDate,
        createdAt: today,
      ),
    );

    final disclosures = <CardDisclosure>[];
    final expiryDate = effectiveExpiryDate(record);
    if (expiryDate != null && expiryDate.compareTo(today) < 0) {
      disclosures.add(
        CardDisclosure(
          text: '这件的到期日是 $expiryDate，已经过了，还是照你说的记上了。',
          tone: 'hint',
        ),
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已记一件物品 · ${record.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', record.name),
          field('分类', record.categoryName),
          field('到期日', expiryDate ?? '未填期限'),
          field(
            '状态',
            expiryStatusLabel(
              expiryDateStatus(
                expiryDate,
                ctx.clock(),
                services.expiryThresholdDays,
              ),
            ),
          ),
        ],
        actions: <CardAction>[
          viewAction('expiry', record.id),
          editAction('expiry', record.id),
          deleteAction('expiry', record.id),
        ],
        disclosures: disclosures,
      ),
      data: <String, Object>{
        'module': 'expiry',
        'id': record.id,
        'name': record.name,
        'expiryDate': expiryDate ?? '',
      },
    );
  }

  /// 日期参数（**相对词客户端换算** D00b；非法 / 词表外 → null，
  ///   由调用方按缺组追问 —— 追问即歧义阶梯，不落库）。
  String? _dateArg(Object? value, String todayIso) {
    final text = asString(value);
    if (text == null || text.isEmpty) return null;
    final resolution = resolveDateArg(text, todayIso);
    if (resolution is DateArgResolved) return resolution.iso;
    return null;
  }

  /// 追问。
  ToolResult _ask(String field, String question) => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.expiry,
      summary: '还差一点信息',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: MissingFieldFollowUp(field: field, question: question),
  );

  /// 失败。
  ToolResult _fail(String reason) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.expiry,
      summary: '这件没加上',
      reason: reason,
    ),
  );
}

/// 查询和统计都只允许未指定分类的请求查看全库。
Future<(String?, ToolResult?)> _categoryFilter(
  ExpiryRepository repo,
  Object? raw,
) async {
  final name = asString(raw)?.trim() ?? '';
  if (name.isEmpty) return (null, null);
  for (final category in await repo.categories()) {
    if (category.name == name) return (category.id, null);
  }
  if (name == '未分类') return ('', null);
  return (
    null,
    ToolResult(
      status: ToolStatus.failed,
      card: failureCard(
        module: CardModule.expiry,
        summary: '找不到分类「$name」',
        reason: '请核对物品分类名称后再试。',
      ),
    ),
  );
}

/// `expiry.query` —— 查询物品。
class ExpiryQueryTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryQueryTool()
    : super(
        id: 'expiry.query',
        description:
            '查物品。可按状态（已过期 / 即将到期 / 时间充足）、分类、'
            '名称关键词、到期窗口过滤。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'status': <String, Object>{
        'type': 'string',
        'enum': <String>['已过期', '即将到期', '时间充足'],
        'description': '状态过滤。',
      },
      'category': <String, Object>{'type': 'string', 'description': '分类名。'},
      'keyword': <String, Object>{'type': 'string', 'description': '名称关键词。'},
      'offset': <String, Object>{
        'type': 'integer',
        'minimum': 0,
        'description': '首查填 0。续查时沿用原筛选条件，填上次返回的 nextOffset。',
      },
      'withinDays': <String, Object>{
        'type': 'integer',
        'description': '到期窗口（天）。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final (categoryId, failure) = await _categoryFilter(
      services.expiry,
      args['category'],
    );
    if (failure != null) return failure;
    const pageSize = 50;
    final offset = args.containsKey('offset') ? asInt(args['offset']) : 0;
    if (offset == null || offset < 0 || offset > 0x7fffffff) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.expiry,
          summary: '无法读取这一页',
          reason: '请使用上次查询返回的偏移量。',
        ),
      );
    }
    final matches = await services.expiry.list(
      limit: offset + pageSize + 1,
      status: asString(args['status']),
      categoryId: categoryId,
      keyword: asString(args['keyword']),
      withinDays: asInt(args['withinDays']),
    );
    final items = matches.skip(offset).take(pageSize).toList();
    final hasMore = matches.length > offset + pageSize;
    if (items.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.expiry,
          summary: '没有符合条件的物品',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
      );
    }
    final today = ctx.clock();
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.expiry,
        summary: '找到 ${items.length} 件物品',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        rows: items
            .map(
              (item) => CardRow(
                title: item.name,
                tag: item.categoryName,
                value: remainingDaysLabel(remainingDaysOf(item, today)),
                payload: <String, Object>{'id': item.id},
              ),
            )
            .toList(),
        pageHint: hasMore ? '还有更多，可以说「继续」看下一页。' : null,
      ),
      followUp: hasMore
          ? ExpiryPageFollowUp({
              for (final key in ['status', 'category', 'keyword', 'withinDays'])
                if (args.containsKey(key)) key: args[key]!,
              'offset': offset + pageSize,
            })
          : null,
      data: <String, Object>{
        'module': 'expiry',
        'count': items.length,
        if (hasMore) 'nextOffset': offset + pageSize,
      },
    );
  }
}

/// `expiry.update` —— 修改物品字段。
class ExpiryUpdateTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryUpdateTool()
    : super(
        id: 'expiry.update',
        description:
            '修改一件物品的字段（名称 / 分类 / 期限）。'
            '更新同一条记录，不新增物品；改完日期状态会重算。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标物品 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
      'name': <String, Object>{'type': 'string', 'description': '新名称。'},
      'category': <String, Object>{'type': 'string', 'description': '新分类名。'},
      'productionDate': <String, Object>{
        'type': 'string',
        'description': '新生产日期。',
      },
      'shelfLifeValue': <String, Object>{
        'type': 'integer',
        'description': '新保质期数值。',
      },
      'shelfLifeUnit': <String, Object>{
        'type': 'string',
        'enum': <String>['y', 'm', 'd'],
        'description': '新保质期单位。',
      },
      'directExpiryDate': <String, Object>{
        'type': 'string',
        'description': '新直填到期日。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final (record, cardResult) = await resolveTarget(services.expiry, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.expiry,
          summary: '没找到要改的那件物品',
          reason: '没找到要改的物品。',
        ),
      );
    }
    var updated = record;
    // ⚠️ **批 10 · B01-1**：改期前先记原到期日 —— 有效到期日变化 = 档位与
    //   状态都要重走（PRD §7.4「同时清空 alerted、ackAt 与 handledAt」）。
    final dateBefore = effectiveExpiryDate(record);
    final name = asString(args['name']);
    if (name != null && name.trim().isNotEmpty) {
      if (name.trim().length > 30) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.expiry,
            summary: '这件没改上',
            reason: '物品名最多 30 个字。',
          ),
        );
      }
      updated = updated.copyWith(name: name.trim());
    }
    final categoryArg = asString(args['category']);
    if (categoryArg != null && categoryArg.isNotEmpty) {
      for (final item in await services.expiry.categories()) {
        if (item.name == categoryArg) {
          updated = updated.copyWith(
            categoryId: item.id,
            categoryName: item.name,
          );
        }
      }
    }
    // ⚠️ D00b：相对词客户端换算；给了日期但认不出 → 追问一次，不改库（TOOL-AC-26）。
    final productionDate = _updateDateArg(args['productionDate'], ctx);
    if (productionDate == null && _isNonEmptyArg(args['productionDate'])) {
      return _updateDateAsk('productionDate', args['productionDate']);
    }
    // ⚠️ **批 10 · B01-3**（§6.4）：生产日期晚于今天 → 追问不落库。
    if (productionDate != null &&
        isDateAfterToday(productionDate, ctx.todayIso())) {
      return _futureDateAsk(
        'productionDate',
        productionDate,
        '生产日期',
        ctx.todayIso(),
      );
    }
    final shelfLifeArg = asInt(args['shelfLifeValue']);
    if (args.containsKey('shelfLifeValue') &&
        (shelfLifeArg == null || shelfLifeArg < 1 || shelfLifeArg > 9999)) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.expiry,
          summary: '这件没改上',
          reason: '保质期要是 1 到 9999 之间的整数。',
        ),
      );
    }
    final unit = asString(args['shelfLifeUnit']);
    if (args.containsKey('shelfLifeUnit') &&
        !const {'y', 'm', 'd'}.contains(unit)) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.expiry,
          summary: '这件没改上',
          reason: '请指定保质期单位为年、月或天。',
        ),
      );
    }
    updated = updated.copyWith(
      productionDate: productionDate,
      shelfLifeValue: shelfLifeArg,
      shelfLifeUnit: unit,
    );
    final directDate = _updateDateArg(args['directExpiryDate'], ctx);
    if (directDate == null && _isNonEmptyArg(args['directExpiryDate'])) {
      return _updateDateAsk('directExpiryDate', args['directExpiryDate']);
    }
    if (directDate != null) {
      updated = updated.copyWith(directExpiryDate: directDate);
    }
    // ⚠️ **批 10 · B01-3**（TOOL-AC-07）：update 不得落「半组」——原物品
    //   没有保质期（直填 / 开封组录入）而本次只给生产日期 → 合并结果
    //   「有日期无期限」，该组会被到期计算静默忽略 → 追问缺失项，不改库。
    if (updated.productionDate != null && updated.shelfLifeValue == null) {
      return _updateHalfGroupAsk('shelfLifeValue', updated.name);
    }
    if (updated.productionDate == null &&
        (updated.shelfLifeValue != null || unit != null)) {
      return _updateHalfGroupAsk('productionDate', updated.name);
    }
    // ⚠️ **批 10 · B01-1**：有效到期日变化 → 清空 ackAt / handledAt（PRD
    //   §7.4：到期日变了，档位与状态都要重新走）。仓储层同事务撤 `alerted`
    //   位的最小改动方案已报主理人（persisted_data.dart 本波只读参考）；
    //   先在工具侧把随 record 走的 ack / handled 两清掉，改期物品不再被
    //   旧「先别提醒 / 已处理」吞提醒。
    final dateAfter = effectiveExpiryDate(updated);
    var resetAlertState = false;
    if (dateBefore != null && dateAfter != null && dateBefore != dateAfter) {
      updated = updated.copyWith(clearAckAt: true, clearHandledAt: true);
      resetAlertState = true;
    }
    final saved = await services.expiry.update(updated);
    // ⚠️ **批 6 / client-notify-b6**：物品变更 → **取消该物品的准点预排**
    //   （改了日期还弹旧提醒 = 过期内容；见 notify/notify_hooks.dart）。
    await cancelScheduledFor(saved.id);
    final expiryDate = effectiveExpiryDate(saved);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已修改 · ${saved.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[
          field('名称', saved.name),
          field('分类', saved.categoryName),
          field('到期日', expiryDate ?? '未填期限'),
          field(
            '状态',
            expiryStatusLabel(
              expiryDateStatus(
                expiryDate,
                ctx.clock(),
                services.expiryThresholdDays,
              ),
            ),
          ),
        ],
        actions: <CardAction>[
          viewAction('expiry', saved.id),
          editAction('expiry', saved.id),
          deleteAction('expiry', saved.id),
        ],
        disclosures: resetAlertState
            ? const <CardDisclosure>[
                CardDisclosure(
                  text: '到期日改了，之前的「先别提醒 / 已处理」状态一并清空，提醒会重新走。',
                  tone: 'hint',
                ),
              ]
            : const <CardDisclosure>[],
      ),
      data: <String, Object>{'module': 'expiry', 'id': saved.id},
    );
  }

  /// 编辑落「半组」的追问卡（TOOL-AC-07：补齐缺失项才落库）。
  ToolResult _updateHalfGroupAsk(String field, String name) {
    final question = field == 'shelfLifeValue'
        ? '「$name」原来没有保质期，只改生产日期会缺一半。保质期是多久？（比如 6 个月）'
        : '「$name」的保质期要配着生产日期才作数。生产日期是哪天？';
    return ToolResult(
      status: ToolStatus.needsInput,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '还差一点信息',
        statusLabel: statusLabelFor(ToolStatus.needsInput),
        status: ToolStatus.needsInput,
      ),
      followUp: MissingFieldFollowUp(field: field, question: question),
    );
  }
}

/// `expiry.delete` —— 删除物品（**确认门**，TOOL-AC-08）。
class ExpiryDeleteTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryDeleteTool()
    : super(
        id: 'expiry.delete',
        description: '删除一件物品。必须先经用户确认。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标物品 id。'},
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
    final (record, cardResult) = await resolveTarget(services.expiry, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.expiry,
          summary: '没找到要删的那件物品',
          reason: '没找到要删的物品。',
        ),
      );
    }
    // ⚠️ **D-B8-04**：确认凭证 = **确认单**（`ctx.confirmationId`，系统登记），
    //   **不是**模型可自填的 `args['confirmed']`（模型传 true 就能绕过确认卡直删）。
    //   `args['confirmed']` 即便传入也**一律忽略**（防御纵深）。
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'expiry.delete:${record.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要删除「${record.name}」这件物品吗？',
        scope: '删除后不再出现在任何统计和提醒里，其他物品不受影响。',
        irreversible: '底部提示消失后不可撤销。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.expiry, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{'module': 'expiry', 'id': record.id},
      );
    }
    await services.expiry.remove(record.id);
    // ⚠️ **批 6 / client-notify-b6**：删除 → **取消该物品的准点预排**。
    await cancelScheduledFor(record.id);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已删除一件物品 · ${record.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', record.name),
          field('分类', record.categoryName),
        ],
      ),
      data: <String, Object>{'module': 'expiry', 'id': record.id},
    );
  }
}

Future<int> _changeAllReminders(ExpiryRepository repo, String? ackAt) async {
  final List<String> changed;
  if (repo is BulkExpiryReminderRepository) {
    changed = await repo.setReminderPauseForAll(ackAt);
  } else {
    changed = <String>[];
    for (final item in await repo.list(limit: null)) {
      final paused = item.ackAt != null;
      if (paused == (ackAt != null)) continue;
      final saved = await repo.update(
        item.copyWith(ackAt: ackAt, clearAckAt: ackAt == null),
      );
      changed.add(saved.id);
    }
  }
  if (ackAt != null) {
    for (final id in changed) {
      await cancelScheduledFor(id);
    }
  }
  return changed.length;
}

/// `expiry.ack` —— 先别提醒（TOOL-AC-09：**不是删除**）。
class ExpiryAckTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryAckTool()
    : super(
        id: 'expiry.ack',
        description: '先别提醒某件物品（物品仍留在台账和统计里）。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标物品 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
      'all': <String, Object>{
        'type': 'boolean',
        'description': '用户说「全部」时置 true。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final all = asBool(args['all']) ?? false;
    if (all) {
      final count = await _changeAllReminders(services.expiry, ctx.todayIso());
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.expiry,
          summary: '已对全部在管物品停止提醒',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          fields: <CardField>[numberField('处理件数', '$count')],
          disclosures: const <CardDisclosure>[
            CardDisclosure(text: '物品还在台账和统计里，只是先不提醒。', tone: 'hint'),
          ],
        ),
        data: <String, Object>{'module': 'expiry', 'count': count},
      );
    }
    final (record, cardResult) = await resolveTarget(services.expiry, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.expiry,
          summary: '没找到要静默的那件物品',
          reason: '没找到要处理的物品。',
        ),
      );
    }
    final saved = await services.expiry.update(
      record.copyWith(ackAt: ctx.todayIso()),
    );
    // ⚠️ **批 6 / client-notify-b6**：先别提醒 → **取消该物品的准点预排**。
    await cancelScheduledFor(saved.id);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已先别提醒 · ${saved.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', saved.name),
          field('分类', saved.categoryName),
        ],
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: '物品还在台账和统计里，只是先不提醒。', tone: 'hint'),
        ],
        actions: <CardAction>[viewAction('expiry', saved.id)],
      ),
      data: <String, Object>{'module': 'expiry', 'id': saved.id},
    );
  }
}

/// `expiry.restore` —— 恢复提醒。
class ExpiryRestoreTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryRestoreTool()
    : super(
        id: 'expiry.restore',
        description: '恢复某件物品的到期提醒。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标物品 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
      'all': <String, Object>{
        'type': 'boolean',
        'description': '用户说「全部」时置 true。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final all = asBool(args['all']) ?? false;
    if (all) {
      final count = await _changeAllReminders(services.expiry, null);
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.expiry,
          summary: '已恢复全部在管物品的提醒',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          fields: <CardField>[numberField('恢复件数', '$count')],
        ),
        data: <String, Object>{'module': 'expiry', 'count': count},
      );
    }
    final (record, cardResult) = await resolveTarget(services.expiry, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.expiry,
          summary: '没找到要恢复提醒的那件物品',
          reason: '没找到要处理的物品。',
        ),
      );
    }
    final saved = await services.expiry.update(
      record.copyWith(clearAckAt: true),
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已恢复提醒 · ${saved.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[field('名称', saved.name)],
        actions: <CardAction>[viewAction('expiry', saved.id)],
      ),
      data: <String, Object>{'module': 'expiry', 'id': saved.id},
    );
  }
}

/// `expiry.handle` —— 标记已处理（终局归档；**走确认门**）。
class ExpiryHandleTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryHandleTool()
    : super(
        id: 'expiry.handle',
        description:
            '把一件物品标记为已处理（终局归档，之后不再进统计和提醒）。'
            '会先问用户确认。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标物品 id。'},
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
    final (record, cardResult) = await resolveTarget(services.expiry, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.expiry,
          summary: '没找到要处理的那件物品',
          reason: '没找到要处理的物品。',
        ),
      );
    }
    // ⚠️ **D-B8-04**：确认凭证 = **确认单**（`ctx.confirmationId`，系统登记），
    //   **不是**模型可自填的 `args['confirmed']`（模型传 true 就能绕过确认卡直删）。
    //   `args['confirmed']` 即便传入也**一律忽略**（防御纵深）。
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'expiry.handle:${record.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要把「${record.name}」标记为已处理吗？',
        scope: '标记后它会退出统计卡和提醒（物品本身仍留在台账里）。',
        irreversible: '标记后不再出现在统计和提醒里。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.expiry, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{'module': 'expiry', 'id': record.id},
      );
    }
    final saved = await services.expiry.update(
      record.copyWith(handledAt: ctx.todayIso()),
    );
    // ⚠️ **批 6 / client-notify-b6**：终局归档 → **取消该物品的准点预排**。
    await cancelScheduledFor(saved.id);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已标记处理 · ${saved.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', saved.name),
          field('分类', saved.categoryName),
        ],
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: '它已经退出统计卡和提醒，物品本身还留在台账里。', tone: 'hint'),
        ],
      ),
      data: <String, Object>{'module': 'expiry', 'id': saved.id},
    );
  }
}

/// `expiry.stats` —— 三态统计。
class ExpiryStatsTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryStatsTool()
    : super(
        id: 'expiry.stats',
        description: '物品三态统计：已过期 / 即将到期 / 时间充足的件数。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'category': <String, Object>{'type': 'string', 'description': '按分类过滤。'},
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final (categoryId, failure) = await _categoryFilter(
      services.expiry,
      args['category'],
    );
    if (failure != null) return failure;
    final counts = await services.expiry.stats(categoryId: categoryId);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.expiry,
        summary: '物品三态统计',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('已过期', '${counts.expired} 件'),
          numberField('即将到期', '${counts.expiring} 件'),
          numberField('时间充足', '${counts.managed} 件'),
        ],
      ),
      data: <String, Object>{
        'module': 'expiry',
        'expired': counts.expired,
        'expiring': counts.expiring,
        'managed': counts.managed,
      },
    );
  }
}

/// `expiry.category.add` —— 新增分类。
class ExpiryCategoryAddTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryCategoryAddTool()
    : super(
        id: 'expiry.category.add',
        description: '新增一个物品分类（1–10 字，不重名）。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{'type': 'string', 'description': '分类名（1–10 字）。'},
    },
    'required': <String>['name'],
  };

  @override
  List<String> get askableFields => <String>['name'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final name = (asString(args['name']) ?? '').trim();
    if (name.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.expiry,
          summary: '还差一个分类名',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'name',
          question: '这个分类叫什么？',
        ),
      );
    }
    if (name.length > 10) {
      return _fail('分类名最多 10 个字。');
    }
    final created = await services.expiry.addCategory(name);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已新增分类 · ${created.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[field('分类', created.name)],
      ),
      data: <String, Object>{'module': 'expiry', 'categoryId': created.id},
    );
  }

  /// 失败。
  ToolResult _fail(String reason) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.expiry,
      summary: '这个分类没加上',
      reason: reason,
    ),
  );
}

/// `expiry.category.rename` —— 分类改名。
class ExpiryCategoryRenameTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryCategoryRenameTool()
    : super(
        id: 'expiry.category.rename',
        description: '给一个物品分类改名（1–10 字，不重名）。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{'type': 'string', 'description': '当前分类名。'},
      'newName': <String, Object>{
        'type': 'string',
        'description': '新分类名（1–10 字）。',
      },
    },
    'required': <String>['newName'],
  };

  @override
  List<String> get askableFields => <String>['name', 'newName'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final current = (asString(args['name']) ?? '').trim();
    final newName = (asString(args['newName']) ?? '').trim();
    if (newName.isEmpty || newName.length > 10) {
      return _fail('分类名要是 1 到 10 个字。');
    }
    var targetId = '';
    for (final item in await services.expiry.categories()) {
      if (item.name == current) targetId = item.id;
    }
    if (targetId.isEmpty) {
      return _fail('没找到叫「$current」的分类。');
    }
    final updated = await services.expiry.renameCategory(targetId, newName);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已把分类改名为 · ${updated.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[field('分类', updated.name)],
      ),
      data: <String, Object>{'module': 'expiry', 'categoryId': updated.id},
    );
  }

  /// 失败。
  ToolResult _fail(String reason) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.expiry,
      summary: '分类没改上',
      reason: reason,
    ),
  );
}

/// `expiry.category.delete` —— 删除分类（**对齐 AD-037 UI 编排**，AD-039②）。
///
/// 编排与数据中心「分类管理」删除同源（module_list_page `_delete`）：
///   ① **默认分类前置拒绝**「默认分类不可删除」——判据与 UI 同源
///     （L1 分类记录的 `def` 标志，`coreCategoryIsDefault`）。挡板必须放在置空**之前**：
///     否则会在默认分类上先置空物品、再被仓储拒绝（失败的操作还改了数据）；
///   ② 非默认分类（过 ④ 确认门后）→ **先置空后删类**：该分类下**所有物品**（含已处理 /
///     先别提醒——同样保留置空）`cat` 置空（物品保留、归「未分类」；
///     逐条走既有 `update`，分类变更不动到期组 → 不触发提醒撤位），
///     再删分类；结果卡披露「N 件物品已保留，归类改为未分类」；
///   ③ 空分类直接删（确认卡文案如实说明「没有物品」）；
///   ④ 删除前必经确认门（AD-007 / D-B8-04：只认 `ctx.confirmationId` 确认单；
///     schema 不暴露 confirmed 参数——模型自填无效）；
///   ⑤ **非事务**（与 UI 侧注释同口径登记）：置空是逐条 `update`，中途失败
///     会留「部分已置空 + 分类还在」的中间态——数据仍一致（无悬空物品、
///     分类未删，重试自愈）；异常原样抛给执行器（不假报成功），
///     删类失败由仓储既有校验拒绝并透传原因。
class ExpiryCategoryDeleteTool extends _ExpiryTool {
  /// 构造工具。
  const ExpiryCategoryDeleteTool()
    : super(
        id: 'expiry.category.delete',
        description:
            '删除一个物品分类。必须先经用户确认（确认卡）；默认分类不可删除；'
            '非默认分类会先把分类下的物品改为未分类（物品保留），再删除分类。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{'type': 'string', 'description': '分类名。'},
    },
    'required': <String>['name'],
  };

  /// 置空扫描上限（仓储 `list` 按 `limit` 截断 → 取大值保证**全量**置空；
  /// 单类物品数远小于此值，读不全时删类会被仓储既有校验挡下）。
  static const int _scanLimit = 100000;

  @override
  List<String> get askableFields => <String>['name'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final name = (asString(args['name']) ?? '').trim();
    final categories = await services.expiry.categories();
    final confirmationId = ctx.confirmationId;
    final isConfirmed = confirmationId != null && confirmationId.isNotEmpty;
    late final ExpiryCategory target;
    final boundId = isConfirmed ? asString(args['id']) : null;
    if (boundId != null && boundId.isNotEmpty) {
      // Executor-confirmed calls carry the id injected from the pending card;
      // never resolve the mutable name selector again at execution time.
      final boundMatches = categories
          .where((item) => item.id == boundId)
          .toList();
      if (boundMatches.length != 1) return _confirmationExpired();
      target = boundMatches.single;
    } else {
      // ToolExecutor rejects a category-delete confirmation whose registered
      // PendingConfirmation has no target id. This unique-name path also keeps
      // direct low-level tool use deterministic; it cannot bypass the executor
      // confirmation gate used by the application.
      final matches = categories.where((item) => item.name == name).toList();
      if (matches.isEmpty) {
        return isConfirmed
            ? _confirmationExpired()
            : _fail('没找到叫「$name」的分类。');
      }
      if (matches.length > 1) {
        return _fail('存在多个同名分类，无法确定要删除哪一个。');
      }
      target = matches.single;
    }
    final targetId = target.id;
    // ① 默认分类前置挡板（判据 = L1 `coreCategoryIsDefault`，读分类记录的
    //    `def` 标志——与仓储 removeCategory 用的同一份数据同源；不再对
    //    reason 中文串做相等匹配，文案改动不再静默失效挡板。⚠️ 内存仓储
    //    （单测 harness）未挂 L1 库 → 判 false → 不误挡（内存实现本就
    //    没有默认分类概念；生产持久仓储必挂库）。
    if (coreCategoryIsDefault(targetId)) {
      return _fail('默认分类不可删除');
    }
    // ② 先数清该分类下物品（含已处理 / 先别提醒）——确认卡的披露文案要用。
    final inCategory = await services.expiry.list(
      categoryId: targetId,
      includeHandled: true,
      limit: _scanLimit,
    );
    // ②b 确认门（AD-007「删除/清空始终确认门」；D-B8-04：确认凭证 =
    //    **确认单** `ctx.confirmationId`（系统登记），不是模型可自填参数
    //    ——本工具 schema 只暴露 name，无 confirmed 可传（防御纵深）。
    //    UI 路径同有确认弹层，对话路径此门前无任何确认（正确性审 F-01：
    //    旧语义「非空拒删」是天然保险，AD-039② 改编排后破坏面放大）。
    if (!isConfirmed) {
      final count = inCategory.length;
      final issuedConfirmationId = 'expiry.category.delete:$targetId';
      final info = ConfirmInfo(
        confirmationId: issuedConfirmationId,
        question: '要删除分类「$name」吗？',
        scope: count == 0 ? '分类下没有物品，将直接删除分类。' : '分类下 $count 件物品会保留，归类改为「未分类」。',
        irreversible: '分类删除后需重新创建；物品本身保留、不受影响。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.expiry, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: issuedConfirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{
          'module': 'expiry',
          'id': targetId,
          'categoryId': targetId,
        },
      );
    }
    // ③ 统一走领域命令：分类与物品归属在一个操作边界内提交。
    //    持久化适配器实现 AtomicExpiryRepository 时由存储层提供真正事务
    //    （物品置空与删分类同一次提交）；兼容适配器失败会恢复已改记录，
    //    **失败一律只报失败**，绝不把部分成功报成成功。
    //    AD-041③：失败文案不再出现「已将 N 件改为未分类」这类部分成功表述。
    final outcome = await ExpiryCommands(services.expiry).deleteCategory(
      categoryId: targetId,
    );
    if (!outcome.ok) {
      return _fail(
        outcome.reason == 'category_delete_rolled_back'
            ? '分类删除失败，已回滚本次改动。'
            : outcome.reason == 'category_delete_rollback_incomplete'
                ? '分类删除失败，回滚未完整完成，请检查数据。'
                : outcome.reason == 'category_delete_failed'
                    ? '这个分类没能删掉。'
                : '分类删除失败，请稍后重试。',
      );
    }
    final clearedCount = outcome.data is Map
        ? (outcome.data! as Map)['clearedCount'] as int?
        : null;
    // ⚠️ 披露与数据一律用命令返回值（实际提交数），不用确认前的预估扫描数：
    //    两者不一致时以提交结果为准（AD-041③）。
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.expiry,
        summary: '已删除分类 · $name',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[field('分类', name)],
        // ② AD-039②：置空数如实披露（空分类无披露行）。
        //    ⚠️ AD-041③：披露的是**实际已提交**的置空条数（命令返回值），
        //    不是确认前的预估扫描数——两者不一致时以提交结果为准。
        disclosures: clearedCount == null || clearedCount <= 0
            ? const <CardDisclosure>[]
            : <CardDisclosure>[
                CardDisclosure(
                  text: '$clearedCount 件物品已保留，归类改为未分类',
                  tone: 'hint',
                ),
              ],
      ),
      data: <String, Object>{'module': 'expiry', 'categoryId': targetId},
    );
  }

  /// 目标 id 已失效，禁止回退到名称重新解析。
  ToolResult _confirmationExpired() => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.expiry,
      summary: '确认已失效',
      reason: '请从当前确认卡重新确认这项操作。',
    ),
  );

  /// 失败。
  ToolResult _fail(String reason) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.expiry,
      summary: '这个分类没删掉',
      reason: reason,
    ),
  );
}
