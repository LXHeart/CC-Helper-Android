// ============================================================================
// agent/tools/weight_tools.dart —— 体重工具族（agent-tools §6）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §6（weight.query / add / update / delete /
//       stats / settings）+ §9（TOOL-AC-14~18）
//       + docs/requirements/weight/prd.md（B1.1~B3.5 / B5.1~B5.8）与
//         F-07（身高 50–250 cm 整数闭区间；显示单位默认 kg）
//
// 【口径要点】
//   · 存**整数克**；合法区间 10.0–500.0 kg 含端点；精度 0.1 kg，
//     超一位小数**四舍五入并提示**；
//   · **没说单位** → 按设置里的显示单位解释，卡片**写明采用单位**；
//   · **说了斤 / 磅** → 卡片同时披露「听到 135 斤 → 记为 67.5 公斤」（TOOL-AC-14）；
//   · 同日多条**直接新增**不询问覆盖；「今天体重」取当日最新一条（TOOL-AC-16）；
//   · **未来日期拒绝**（「不能记录未来的体重」）；
//   · 编辑表单单位取**该记录自身的存储单位**（B1.7）；保留 source、置 edited；
//   · 统计**只呈现中性数据**；BMI 仅在设了身高后给数值与**中性分级**
//     （无「超重/肥胖/危险」类评价标签，B5.7 / TOOL-AC-18）。
// ============================================================================

import '../card_helpers.dart';
import '../data_repositories.dart';
import '../date_utils.dart';
import '../domain_models.dart';
import '../json_utils.dart';
import '../kit_service.dart' show bmiBand;
import '../tool_registry.dart';

/// 体重合法区间（克；10.0–500.0 kg 含端点）。
const int kMinWeightGrams = 10000;

/// 体重合法区间（克；10.0–500.0 kg 含端点）。
const int kMaxWeightGrams = 500000;

/// 体重精度（克；0.1 kg）。
const int kWeightPrecisionGrams = 100;

/// 身高合法区间（厘米；整数闭区间 50–250）。
const int kMinHeightCm = 50;

/// 身高合法区间（厘米；整数闭区间 50–250）。
const int kMaxHeightCm = 250;

/// 单位 → 克 的换算系数。
const Map<String, double> kWeightUnitFactors = <String, double>{
  'kg': 1000,
  'jin': 500,
  'lb': 453.59237,
};

/// 单位的中文标签。
String weightUnitLabel(String unit) {
  switch (unit) {
    case 'jin':
      return '斤';
    case 'lb':
      return '磅';
    default:
      return '公斤';
  }
}

/// 数值文本（整数不带小数点）。
String _trimNumber(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toString();
}

/// 体重工具族。
class WeightTools {
  /// 构造工具族（无状态）。
  const WeightTools();

  /// 全部体重工具。
  List<ToolSpec> specs() => const <ToolSpec>[
        WeightAddTool(),
        WeightQueryTool(),
        WeightUpdateTool(),
        WeightDeleteTool(),
        WeightStatsTool(),
        WeightSettingsTool(),
      ];
}

/// 体重工具基类（共用目标定位）。
abstract class _WeightTool extends ToolSpec {
  /// 构造工具。
  const _WeightTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
  }) : super(module: CardModule.weight);

  /// 定位目标记录：0 → 失败；1 → 返回；多个 → 多候选卡。
  Future<(WeightEntry?, ToolResult?)> resolveTarget(
    WeightRepository repo,
    Map<String, Object> args,
  ) async {
    final id = asString(args['id']);
    if (id != null && id.isNotEmpty) {
      final record = await repo.find(id);
      if (record == null) return (null, _notFound(id));
      return (record, null);
    }
    final dateKey = asString(args['date']);
    if (dateKey != null && dateKey.isNotEmpty) {
      final sameDay = await repo.list(dateKey: dateKey);
      if (sameDay.isEmpty) return (null, _notFound(dateKey));
      if (sameDay.length == 1) return (sameDay.first, null);
      final rows = sameDay
          .map((entry) => CardRow(
                title: '${(entry.grams / 1000).toStringAsFixed(1)} 公斤',
                tag: entry.dateKey,
                value: entry.note.isEmpty ? '无备注' : entry.note,
                payload: <String, Object>{'id': entry.id},
              ))
          .toList();
      return (
        null,
        ToolResult(
          status: ToolStatus.candidates,
          card: candidatesCard(
            module: CardModule.weight,
            summary: '这一天有 ${sameDay.length} 条记录',
            question: '要处理哪一条？',
            candidates: rows,
            hint: '选一条再确定。',
          ),
          followUp: CandidatesFollowUp(question: '要处理哪一条？', candidates: rows),
        ),
      );
    }
    return (null, _needTarget());
  }

  /// 没找到。
  ToolResult _notFound(String what) => ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.weight,
          summary: '没找到要找的那条体重记录',
          reason: '没找到「$what」相关的记录，说个日期再试一次。',
        ),
      );

  /// 缺目标。
  ToolResult _needTarget() => ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.weight,
          summary: '要处理哪一条体重记录？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'target',
          question: '要处理哪一条体重记录？说一下日期就行。',
        ),
      );
}

/// `weight.add` —— 记一次（TOOL-AC-14/15/16）。
class WeightAddTool extends _WeightTool {
  /// 构造工具。
  const WeightAddTool()
      : super(
          id: 'weight.add',
          description: '记一次体重。数值必填（公斤 / 斤 / 磅）；没说单位就按设置里的'
              '显示单位记，并在卡片写明。日期默认今天，不接受未来日期。',
          jsonSchema: _schema,
          isWrite: true,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'value': <String, Object>{'type': 'number', 'description': '体重数值。'},
      'unit': <String, Object>{
        'type': 'string',
        'enum': <String>['kg', 'jin', 'lb'],
        'description': '单位：kg 公斤 / jin 斤 / lb 磅；没说就别填。',
      },
      'date': <String, Object>{'type': 'string', 'description': '日期 YYYY-MM-DD，默认今天。'},
      'note': <String, Object>{'type': 'string', 'description': '备注。'},
    },
    'required': <String>['value'],
  };

  @override
  List<String> get askableFields => <String>['value'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final profile = await services.weight.profile();

    // 参数别名：`value`（模型口径）/ `rawValue`（规则兜底口径，带原单位）/
    // `valueKg`（规则兜底已换算成公斤）。
    final rawValue = asDouble(args['value'] ?? args['rawValue'] ?? args['valueKg']);
    final rawIsKgOnly = args['value'] == null &&
        args['rawValue'] == null &&
        args['valueKg'] != null;
    if (rawValue == null) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.weight,
          summary: '还差一个体重数值',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'value',
          question: '这次记多少？',
        ),
      );
    }

    // 单位：说了就用说的；没说 → 按设置显示单位。
    final unitArg = asString(args['unit']);
    final unit = rawIsKgOnly
        ? 'kg'
        : unitArg != null && kWeightUnitFactors.containsKey(unitArg)
            ? unitArg
            : profile.unit;
    final usedSettingUnit =
        !rawIsKgOnly && (unitArg == null || !kWeightUnitFactors.containsKey(unitArg));

    final factor = kWeightUnitFactors[unit]!;
    final gramsExact = rawValue * factor;
    final grams = (gramsExact / kWeightPrecisionGrams).round() * kWeightPrecisionGrams;
    final rounded = grams != gramsExact.round();
    if (grams < kMinWeightGrams || grams > kMaxWeightGrams) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.weight,
          summary: '这条没记上',
          reason: '体重要在 10.0 到 500.0 公斤之间。',
        ),
      );
    }

    final dateArg = asString(args['date']);
    var dateKey = ctx.todayIso();
    if (dateArg != null && dateArg.isNotEmpty) {
      final parsed = parseIsoDate(dateArg);
      if (parsed == null) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '这条没记上',
            reason: '日期写法不对，要 YYYY-MM-DD 这样的真实日期。',
          ),
        );
      }
      if (formatIsoDate(parsed).compareTo(ctx.todayIso()) > 0) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '这条没记上',
            reason: '不能记录未来的体重，这条没有记上。',
          ),
        );
      }
      dateKey = formatIsoDate(parsed);
    }

    final entry = await services.weight.add(
      WeightEntry(
        id: '',
        grams: grams,
        dateKey: dateKey,
        note: (asString(args['note']) ?? '').trim(),
        unit: unit,
        source: ctx.source,
      ),
    );

    final kg = entry.grams / 1000;
    final disclosures = <CardDisclosure>[];
    if (unit != 'kg') {
      disclosures.add(CardDisclosure(
        text: '听到 ${_trimNumber(rawValue)} ${weightUnitLabel(unit)}'
            ' → 记为 ${kg.toStringAsFixed(1)} 公斤',
        tone: 'hint',
      ));
    }
    if (usedSettingUnit) {
      disclosures.add(CardDisclosure(
        text: '这次按设置的显示单位「${weightUnitLabel(profile.unit)}」理解。',
        tone: 'hint',
      ));
    }
    if (rounded) {
      disclosures.add(CardDisclosure(
        text: '按 0.1 公斤的精度四舍五入成了 ${kg.toStringAsFixed(1)} 公斤。',
        tone: 'hint',
      ));
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.weight,
        summary: '已记一次体重 · ${kg.toStringAsFixed(1)} 公斤',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('体重', '${kg.toStringAsFixed(1)} 公斤'),
          field('单位', weightUnitLabel(unit)),
          field('日期', entry.dateKey),
          if (entry.note.isNotEmpty) field('备注', entry.note),
        ],
        actions: <CardAction>[
          viewAction('weight', entry.id),
          editAction('weight', entry.id),
          deleteAction('weight', entry.id),
        ],
        disclosures: disclosures,
      ),
      data: <String, Object>{
        'module': 'weight',
        'id': entry.id,
        'grams': entry.grams,
        'date': entry.dateKey,
      },
    );
  }

  @override
  String businessKey(Map<String, Object> args) {
    final factor = kWeightUnitFactors[asString(args['unit']) ?? 'kg']!;
    final grams = (((asDouble(args['value']) ?? 0) * factor) / kWeightPrecisionGrams)
        .round() *
        kWeightPrecisionGrams;
    return fingerprint(<String, Object?>{
      'date': asString(args['date']) ?? '',
      'grams': grams,
    });
  }

  @override
  bool isSameBusiness(Map<String, Object> a, Map<String, Object> b) {
    final aKey = businessKey(a);
    final bKey = businessKey(b);
    if (aKey == bKey) return true;
    final aDate = asString(a['date']) ?? '';
    final bDate = asString(b['date']) ?? '';
    if (aDate.isNotEmpty && bDate.isNotEmpty && aDate != bDate) return false;
    final aGrams = _gramsOf(a);
    final bGrams = _gramsOf(b);
    return aGrams != null && aGrams == bGrams;
  }

  /// 参数 → 克。
  int? _gramsOf(Map<String, Object> args) {
    final factor = kWeightUnitFactors[asString(args['unit']) ?? 'kg']!;
    final value = asDouble(args['value']);
    if (value == null) return null;
    return ((value * factor) / kWeightPrecisionGrams).round() * kWeightPrecisionGrams;
  }
}

/// `weight.query` —— 查询记录。
class WeightQueryTool extends _WeightTool {
  /// 构造工具。
  const WeightQueryTool()
      : super(
          id: 'weight.query',
          description: '查体重记录。最新一条 / 某一天 / 一段时间都可以。',
          jsonSchema: _schema,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'date': <String, Object>{'type': 'string', 'description': '某一天 YYYY-MM-DD。'},
      'fromDate': <String, Object>{'type': 'string', 'description': '区间起 YYYY-MM-DD。'},
      'toDate': <String, Object>{'type': 'string', 'description': '区间止 YYYY-MM-DD。'},
      'latest': <String, Object>{
        'type': 'boolean',
        'description': '只要最新一条（不传日期时默认查最新）。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final date = asString(args['date']);
    final fromDate = asString(args['fromDate']);
    final toDate = asString(args['toDate']);
    final records = await services.weight.list(
      dateKey: date,
      fromDate: fromDate,
      toDate: toDate,
    );
    if (records.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.weight,
          summary: '这段时间没有体重记录',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
      );
    }
    final latest = records.first;
    final kg = latest.grams / 1000;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.weight,
        summary: '找到 ${records.length} 条体重记录',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('最新', '${kg.toStringAsFixed(1)} 公斤'),
          field('日期', latest.dateKey),
        ],
        rows: records
            .map((entry) => CardRow(
                  title: '${(entry.grams / 1000).toStringAsFixed(1)} 公斤',
                  tag: entry.dateKey,
                  value: entry.note.isEmpty ? '无备注' : entry.note,
                  payload: <String, Object>{'id': entry.id},
                ))
            .toList(),
      ),
      data: <String, Object>{
        'module': 'weight',
        'count': records.length,
        'grams': latest.grams,
        'date': latest.dateKey,
      },
    );
  }
}

/// `weight.update` —— 修改记录。
class WeightUpdateTool extends _WeightTool {
  /// 构造工具。
  const WeightUpdateTool()
      : super(
          id: 'weight.update',
          description: '修改一条体重记录（数值 / 日期 / 备注）。'
              '编辑时沿用这条记录自己的单位。',
          jsonSchema: _schema,
          isWrite: true,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标记录 id。'},
      'date': <String, Object>{'type': 'string', 'description': '目标日期 YYYY-MM-DD。'},
      'value': <String, Object>{'type': 'number', 'description': '新数值。'},
      'unit': <String, Object>{
        'type': 'string',
        'enum': <String>['kg', 'jin', 'lb'],
        'description': '新数值单位；不传就沿用这条记录自己的单位。',
      },
      'note': <String, Object>{'type': 'string', 'description': '新备注。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final (record, cardResult) = await resolveTarget(services.weight, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.weight,
          summary: '没找到要改的那条体重记录',
          reason: '没找到要改的记录。',
        ),
      );
    }
    var updated = record.copyWith(edited: true);
    final unitArg = asString(args['unit']);
    final unit = unitArg != null && kWeightUnitFactors.containsKey(unitArg)
        ? unitArg
        : record.unit;
    final value = asDouble(args['value']);
    if (value != null) {
      final grams = ((value * kWeightUnitFactors[unit]!) / kWeightPrecisionGrams).round() *
          kWeightPrecisionGrams;
      if (grams < kMinWeightGrams || grams > kMaxWeightGrams) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '这条没改上',
            reason: '体重要在 10.0 到 500.0 公斤之间。',
          ),
        );
      }
      updated = updated.copyWith(grams: grams, unit: unit);
    }
    final dateArg = asString(args['date']);
    if (dateArg != null && dateArg.isNotEmpty) {
      final parsed = parseIsoDate(dateArg);
      if (parsed == null) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '这条没改上',
            reason: '日期写法不对，要 YYYY-MM-DD 这样的真实日期。',
          ),
        );
      }
      if (formatIsoDate(parsed).compareTo(ctx.todayIso()) > 0) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '这条没改上',
            reason: '不能把体重记录记到未来的日期。',
          ),
        );
      }
      updated = updated.copyWith(dateKey: formatIsoDate(parsed));
    }
    final noteArg = asString(args['note']);
    if (noteArg != null) updated = updated.copyWith(note: noteArg.trim());

    final saved = await services.weight.update(updated);
    final kg = saved.grams / 1000;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.weight,
        summary: '已修改 · ${kg.toStringAsFixed(1)} 公斤',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[
          numberField('体重', '${kg.toStringAsFixed(1)} 公斤'),
          field('单位', weightUnitLabel(saved.unit)),
          field('日期', saved.dateKey),
          if (saved.note.isNotEmpty) field('备注', saved.note),
        ],
        actions: <CardAction>[
          viewAction('weight', saved.id),
          editAction('weight', saved.id),
          deleteAction('weight', saved.id),
        ],
      ),
      data: <String, Object>{'module': 'weight', 'id': saved.id},
    );
  }
}

/// `weight.delete` —— 删除记录（**确认门**；无回收站、不可撤销）。
class WeightDeleteTool extends _WeightTool {
  /// 构造工具。
  const WeightDeleteTool()
      : super(
          id: 'weight.delete',
          description: '删除一条体重记录。没有回收站、不可撤销，必须先经用户确认。',
          jsonSchema: _schema,
          isWrite: true,
          needsConfirm: true,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标记录 id。'},
      'date': <String, Object>{'type': 'string', 'description': '目标日期 YYYY-MM-DD。'},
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
    final (record, cardResult) = await resolveTarget(services.weight, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.weight,
          summary: '没找到要删的那条体重记录',
          reason: '没找到要删的记录。',
        ),
      );
    }
    // ⚠️ **D-B8-04**：确认凭证 = **确认单**（`ctx.confirmationId`，系统登记），
    //   **不是**模型可自填的 `args['confirmed']`（模型传 true 就能绕过确认卡直删）。
    //   `args['confirmed']` 即便传入也**一律忽略**（防御纵深）。
    final confirmed = ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    final kg = record.grams / 1000;
    if (!confirmed) {
      final confirmationId = 'weight.delete:${record.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要删掉 ${record.dateKey} 的 ${kg.toStringAsFixed(1)} 公斤这条记录吗？',
        scope: '删除后这条记录不再出现在统计和趋势里，其他记录不受影响。',
        irreversible: '此操作不可撤销，没有回收站。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.weight, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{'module': 'weight', 'id': record.id},
      );
    }
    await services.weight.remove(record.id);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.weight,
        summary: '已删除一条体重记录 · ${kg.toStringAsFixed(1)} 公斤',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('体重', '${kg.toStringAsFixed(1)} 公斤'),
          field('日期', record.dateKey),
        ],
      ),
      data: <String, Object>{'module': 'weight', 'id': record.id},
    );
  }
}

/// `weight.stats` —— 趋势统计（**只呈现中性数据**）。
class WeightStatsTool extends _WeightTool {
  /// 构造工具。
  const WeightStatsTool()
      : super(
          id: 'weight.stats',
          description: '体重趋势统计：较上次的变化、最近 7 条平均、区间总变化、'
              '记录次数。设了身高才会给 BMI（中性区间说明）。',
          jsonSchema: _schema,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'window': <String, Object>{
        'type': 'string',
        'enum': <String>['30', '90', 'all'],
        'description': '统计窗口：30 天 / 90 天 / 全部。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final window = asString(args['window']) ?? '30';
    final today = ctx.clock();
    var fromDate = asString(args['fromDate']);
    if (fromDate == null) {
      if (window == 'all') {
        fromDate = '0000-01-01';
      } else {
        final days = int.tryParse(window) ?? 30;
        fromDate = formatIsoDate(addDays(today, -days + 1));
      }
    }
    final records = await services.weight.list(fromDate: fromDate);
    if (records.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.weight,
          summary: '这段时间没有体重记录',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
      );
    }
    final latest = records.first;
    final previous = records.length > 1 ? records[1] : null;
    final delta = previous == null ? null : latest.grams - previous.grams;
    final recent = records.take(7).toList();
    var sum = 0;
    for (final entry in recent) {
      sum += entry.grams;
    }
    final ma7 = sum / recent.length / 1000;
    final oldest = records.last;
    final totalChange = (latest.grams - oldest.grams) / 1000;

    final fields = <CardField>[
      numberField('最新', '${(latest.grams / 1000).toStringAsFixed(1)} 公斤'),
      field('日期', latest.dateKey),
      if (delta != null)
        numberField(
          '较上次',
          '${delta >= 0 ? '+' : ''}${(delta / 1000).toStringAsFixed(1)} 公斤',
        ),
      numberField('MA7（最近 ${recent.length} 条）', '${ma7.toStringAsFixed(1)} 公斤'),
      numberField('区间总变化', '${totalChange >= 0 ? '+' : ''}${totalChange.toStringAsFixed(1)} 公斤'),
      numberField('记录次数', '${records.length}'),
    ];

    final profile = await services.weight.profile();
    final disclosures = <CardDisclosure>[];
    if (profile.heightCm == null) {
      disclosures.add(const CardDisclosure(
        text: '还没设身高，算不了 BMI；到设置里填上身高就能看到。',
        tone: 'hint',
      ));
    } else {
      final bmi = (latest.grams / 1000) / ((profile.heightCm! / 100) * (profile.heightCm! / 100));
      disclosures.add(CardDisclosure(
        text: 'BMI ${bmi.toStringAsFixed(1)}（${bmiBand(bmi)}，只作数值区间说明）。',
        tone: 'hint',
      ));
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.weight,
        summary: '体重趋势（$window）',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: fields,
        disclosures: disclosures,
      ),
      data: <String, Object>{
        'module': 'weight',
        'window': window,
        'count': records.length,
        'grams': latest.grams,
        'ma7': ma7,
      },
    );
  }
}

/// `weight.settings` —— 查询 / 设置身高、目标体重与日期、显示单位。
class WeightSettingsTool extends _WeightTool {
  /// 构造工具。
  const WeightSettingsTool()
      : super(
          id: 'weight.settings',
          description: '查或改体重模块的设置（身高 / 目标体重 / 目标日期 / 显示单位）。'
              '改之前会先报当前值。',
          jsonSchema: _schema,
          isWrite: true,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'heightCm': <String, Object>{'type': 'number', 'description': '身高（厘米，50–250 整数）。'},
      'targetWeightKg': <String, Object>{'type': 'number', 'description': '目标体重（公斤）。'},
      'targetDate': <String, Object>{'type': 'string', 'description': '目标日期 YYYY-MM-DD。'},
      'unit': <String, Object>{
        'type': 'string',
        'enum': <String>['kg', 'jin', 'lb'],
        'description': '显示单位。',
      },
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final profile = await services.weight.profile();
    var updated = profile;
    final heightArg = asDouble(args['heightCm']);
    if (heightArg != null) {
      final rounded = heightArg.round();
      if (rounded < kMinHeightCm || rounded > kMaxHeightCm || heightArg != rounded) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '设置没改上',
            reason: '身高要是 50 到 250 之间的整数厘米。',
          ),
        );
      }
      updated = updated.copyWith(heightCm: rounded.toDouble());
    }
    final targetArg = asDouble(args['targetWeightKg']);
    if (targetArg != null) {
      final grams = ((targetArg * 1000) / kWeightPrecisionGrams).round() * kWeightPrecisionGrams;
      if (grams < kMinWeightGrams || grams > kMaxWeightGrams) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '设置没改上',
            reason: '目标体重要在 10.0 到 500.0 公斤之间。',
          ),
        );
      }
      updated = updated.copyWith(targetWeightKg: grams / 1000);
    }
    final targetDateArg = asString(args['targetDate']);
    if (targetDateArg != null && targetDateArg.isNotEmpty) {
      final parsed = parseIsoDate(targetDateArg);
      if (parsed == null) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '设置没改上',
            reason: '目标日期写法不对，要 YYYY-MM-DD 这样的真实日期。',
          ),
        );
      }
      updated = updated.copyWith(targetDate: formatIsoDate(parsed));
    }
    final unitArg = asString(args['unit']);
    if (unitArg != null && kWeightUnitFactors.containsKey(unitArg)) {
      updated = updated.copyWith(unit: unitArg);
    }

    final changed = heightArg != null ||
        targetArg != null ||
        (targetDateArg != null && targetDateArg.isNotEmpty) ||
        unitArg != null;
    final saved = changed ? await services.weight.saveProfile(updated) : profile;

    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.weight,
        summary: changed ? '已更新体重设置' : '体重设置',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: changed,
        fields: <CardField>[
          field('显示单位', weightUnitLabel(saved.unit)),
          field('身高', saved.heightCm == null ? '未设置' : '${saved.heightCm!.round()} 厘米'),
          field(
            '目标体重',
            saved.targetWeightKg == null
                ? '未设置'
                : '${saved.targetWeightKg!.toStringAsFixed(1)} 公斤',
          ),
          field('目标日期', saved.targetDate ?? '未设置'),
        ],
      ),
      data: <String, Object>{
        'module': 'weight',
        'unit': saved.unit,
        'heightCm': saved.heightCm ?? 0,
        'targetWeightKg': saved.targetWeightKg ?? 0,
      },
    );
  }
}
