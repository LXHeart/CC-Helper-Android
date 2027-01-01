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

import '../../core_logic/weight/weight.dart'
    show weightDelta, weightMa7, weightNormalizeEntry, weightRoundingLabel;
import '../../core_logic/weight/weight_settings_rules.dart'
    show weightValidateHeightCm, weightValidateTargetKg;
import '../card_helpers.dart';
import '../tool_executor.dart' show originArgsOf;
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

/// 单位 → 克 的换算系数。
const Map<String, double> kWeightUnitFactors = <String, double>{
  'kg': 1000,
  'jin': 500,
  'lb': 453.59237,
};

/// 数值 + 单位 → 归一化整数克（**复用 core_logic 权威换算**，B02-4）。
///
/// 走 L1 的 [weightNormalizeEntry]（与金样本同源）：
///   · 斤 / 磅按 B1.3 换算**取到克**（148 磅 → 67132 g，不再是旧实现的
///     「一律四舍五入到 0.1kg」→ 67100 g）；
///   · 「四舍五入到 0.1kg」**只在输入超过 1 位小数时**发生（B1.5），
///     且以 `rounded` 标记回传给披露行；
///   · 落库克数超 10.0–500.0 kg 区间 → `ok:false`（RANGE）。
/// 返回 null = 单位不在 kg/jin/lb 内（调用方此前已校验单位，防御性分支）。
Map<String, dynamic>? normalizeWeightGrams(double value, String unit) {
  if (!kWeightUnitFactors.containsKey(unit)) return null;
  return weightNormalizeEntry(value, unit);
}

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
  /// ⚠️ 候选行 payload 携带**发起工具来源**（`originToolId` + 剥离目标字段后的
  ///   `originArgs`），候选卡「确定」按原工具重放（B05-1/C03-1）。
  Future<(WeightEntry?, ToolResult?)> resolveTarget(
    WeightRepository repo,
    Map<String, Object> args,
  ) async {
    final toolId = this.id;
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
          .map(
            (entry) => CardRow(
              title: '${(entry.grams / 1000).toStringAsFixed(1)} 公斤',
              tag: entry.dateKey,
              value: entry.note.isEmpty ? '无备注' : entry.note,
              payload: <String, Object>{
                'id': entry.id,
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
        description:
            '记一次体重。数值必填（公斤 / 斤 / 磅）；没说单位就按设置里的'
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
      'date': <String, Object>{
        'type': 'string',
        'description': '日期 YYYY-MM-DD，默认今天。',
      },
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
    final rawValue = asDouble(
      args['value'] ?? args['rawValue'] ?? args['valueKg'],
    );
    final rawIsKgOnly =
        args['value'] == null &&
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
        !rawIsKgOnly &&
        (unitArg == null || !kWeightUnitFactors.containsKey(unitArg));

    // ⚠️ B02-4：换算与取整**复用 core_logic 权威实现**（weightNormalizeInput）：
    //   斤/磅取到克；「四舍五入到 0.1kg」只在输入超 1 位小数时发生并披露。
    final normalized = normalizeWeightGrams(rawValue, unit);
    final grams = normalized?['grams'] as int?;
    final rounded = normalized?['rounded'] == true;
    if (normalized == null ||
        normalized['ok'] != true ||
        grams == null ||
        grams < kMinWeightGrams ||
        grams > kMaxWeightGrams) {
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
      disclosures.add(
        CardDisclosure(
          text:
              '听到 ${_trimNumber(rawValue)} ${weightUnitLabel(unit)}'
              ' → 记为 ${kg.toStringAsFixed(1)} 公斤',
          tone: 'hint',
        ),
      );
    }
    if (usedSettingUnit) {
      disclosures.add(
        CardDisclosure(
          text: '这次按设置的显示单位「${weightUnitLabel(profile.unit)}」理解。',
          tone: 'hint',
        ),
      );
    }
    if (rounded) {
      disclosures.add(
        CardDisclosure(text: weightRoundingLabel(entry.grams), tone: 'hint'),
      );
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
    final grams = _gramsOf(args) ?? 0;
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

  /// 参数 → 克（与 execute 同走 core_logic 权威归一化，B02-4）。
  int? _gramsOf(Map<String, Object> args) {
    final value = asDouble(args['value']);
    if (value == null) return null;
    final unit = asString(args['unit']) ?? 'kg';
    final normalized = normalizeWeightGrams(value, unit);
    if (normalized == null || normalized['ok'] != true) return null;
    return normalized['grams'] as int?;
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
      'date': <String, Object>{
        'type': 'string',
        'description': '某一天 YYYY-MM-DD。',
      },
      'fromDate': <String, Object>{
        'type': 'string',
        'description': '区间起 YYYY-MM-DD。',
      },
      'toDate': <String, Object>{
        'type': 'string',
        'description': '区间止 YYYY-MM-DD。',
      },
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
            .map(
              (entry) => CardRow(
                title: '${(entry.grams / 1000).toStringAsFixed(1)} 公斤',
                tag: entry.dateKey,
                value: entry.note.isEmpty ? '无备注' : entry.note,
                // ⚠️ 查询卡（CardKind.query）不参与候选重放（无 candidates_confirm
                //   动作、点行只置选中态）→ 只带 id，无需 originToolId/originArgs。
                payload: <String, Object>{'id': entry.id},
              ),
            )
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
        description:
            '修改一条体重记录（数值 / 日期 / 备注）。'
            '编辑时沿用这条记录自己的单位。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标记录 id。'},
      'date': <String, Object>{
        'type': 'string',
        'description': '目标日期 YYYY-MM-DD。',
      },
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
    var rounded = false;
    final value = asDouble(args['value']);
    if (value != null) {
      // ⚠️ B02-4：与 weight.add 同走 core_logic 权威归一化（斤/磅取到克，
      //   仅输入超 1 位小数才四舍五入到 0.1kg）。
      final normalized = normalizeWeightGrams(value, unit);
      final grams = normalized?['grams'] as int?;
      if (normalized == null ||
          normalized['ok'] != true ||
          grams == null ||
          grams < kMinWeightGrams ||
          grams > kMaxWeightGrams) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '这条没改上',
            reason: '体重要在 10.0 到 500.0 公斤之间。',
          ),
        );
      }
      rounded = normalized['rounded'] == true;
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
        disclosures: [
          if (rounded)
            CardDisclosure(
              text: weightRoundingLabel(saved.grams),
              tone: 'hint',
            ),
        ],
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
        description: '删除一条体重记录。必须先经用户确认。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标记录 id。'},
      'date': <String, Object>{
        'type': 'string',
        'description': '目标日期 YYYY-MM-DD。',
      },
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
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    final kg = record.grams / 1000;
    if (!confirmed) {
      final confirmationId = 'weight.delete:${record.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要删掉 ${record.dateKey} 的 ${kg.toStringAsFixed(1)} 公斤这条记录吗？',
        scope: '删除后这条记录不再出现在统计和趋势里，其他记录不受影响。',
        irreversible: '底部提示消失后不可撤销。',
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
    final expected = ctx.expectedPeak;
    final repo = services.weight;
    if (expected != null && repo is! CheckedWeightRepository) {
      throw const ToolWriteException('无法核对体重版本，请重新选择。');
    }
    final removed = expected == null
        ? await repo.remove(record.id)
        : await (repo as CheckedWeightRepository).removePeak(
            record.id,
            expected,
          );
    if (!removed) throw const ToolWriteException('记录已不存在，请重新查询。');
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
        description:
            '体重趋势统计：较上次的变化、最近 7 条平均（按全部记录算，'
            '不是 7 天）、区间总变化、记录次数。设了身高才会给 BMI（中性区间说明）。',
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
    final days = window == 'all' ? null : (int.tryParse(window) ?? 30);
    final fromDate =
        asString(args['fromDate']) ??
        (days == null ? null : formatIsoDate(addDays(today, -days + 1)));

    // ⚠️ C05-2（PRD §6.8 B5.4）：**当前体重 / 较上次 / MA7 使用全部记录**
    //   （MA7 = 最近 7 条记录，不是 7 天）；窗口只圈「区间总变化 / 记录次数」。
    //   旧实现先按窗口过滤再 take(7) → 窗口内不足 7 条时与 L1 权威值不一致。
    final allRecords = await services.weight.list();
    final windowRecords = fromDate == null
        ? allRecords
        : allRecords
              .where((entry) => entry.dateKey.compareTo(fromDate) >= 0)
              .toList();
    if (allRecords.isEmpty) {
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
    // 仓储 `list()` 已是「最新在前」权威序（日期倒序 → 同日创建倒序）。
    // 喂给 L1 时给每行镜像一个 createdAt 序号还原时间正序，排序一律交给
    // weightCanonicalOrder / weightDelta / weightMa7（不在工具层重写排序）。
    final rows = <Map<String, dynamic>>[
      for (var i = 0; i < allRecords.length; i++)
        <String, dynamic>{
          'id': allRecords[i].id,
          'date': allRecords[i].dateKey,
          'weightG': allRecords[i].grams,
          'createdAt': allRecords.length - i,
        },
    ];
    final latest = allRecords.first;
    final delta = weightDelta(rows)?['grams'] as int?;
    final ma7Grams = weightMa7(rows);
    final ma7Count = allRecords.length < 7 ? allRecords.length : 7;
    final oldest = windowRecords.isEmpty ? null : windowRecords.last;
    final totalChange = oldest == null
        ? null
        : (latest.grams - oldest.grams) / 1000;

    final fields = <CardField>[
      numberField('最新', '${(latest.grams / 1000).toStringAsFixed(1)} 公斤'),
      field('日期', latest.dateKey),
      if (delta != null)
        numberField(
          '较上次',
          '${delta >= 0 ? '+' : ''}${(delta / 1000).toStringAsFixed(1)} 公斤',
        ),
      if (ma7Grams != null)
        numberField(
          'MA7（最近 $ma7Count 条）',
          '${(ma7Grams / 1000).toStringAsFixed(1)} 公斤',
        ),
      if (totalChange != null)
        numberField(
          '区间总变化',
          '${totalChange >= 0 ? '+' : ''}${totalChange.toStringAsFixed(1)} 公斤',
        ),
      numberField('记录次数', '${windowRecords.length}'),
    ];

    final profile = await services.weight.profile();
    final disclosures = <CardDisclosure>[];
    if (profile.heightCm == null) {
      disclosures.add(
        const CardDisclosure(text: '还没设身高，算不了 BMI；到设置里填上身高就能看到。', tone: 'hint'),
      );
    } else {
      final bmi =
          (latest.grams / 1000) /
          ((profile.heightCm! / 100) * (profile.heightCm! / 100));
      disclosures.add(
        CardDisclosure(
          text: 'BMI ${bmi.toStringAsFixed(1)}（${bmiBand(bmi)}，只作数值区间说明）。',
          tone: 'hint',
        ),
      );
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
        'count': windowRecords.length,
        'grams': latest.grams,
        if (ma7Grams != null) 'ma7': ma7Grams / 1000,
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
        description:
            '查或改体重模块的设置（身高 / 目标体重 / 目标日期 / 显示单位）。'
            '改之前会先报当前值。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'heightCm': <String, Object>{
        'type': 'number',
        'description': '身高（厘米，50–250 整数）。',
      },
      'targetWeightKg': <String, Object>{
        'type': 'number',
        'description': '目标体重（公斤，10.0–500.0）。',
      },
      'targetDate': <String, Object>{
        'type': 'string',
        'description': '目标日期 YYYY-MM-DD。',
      },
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
    final heightArg = args['heightCm'];
    if (heightArg != null) {
      // ⚠️ B07-2：身高 / 目标体重闭集校验走 core_logic 共享函数
      //   （weight_settings_rules.dart），设置页输入框（S10-6 接线）复用同一
      //   判据与文案 → 两入口同源同错。
      final heightCheck = weightValidateHeightCm(heightArg);
      if (heightCheck['ok'] != true) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '设置没改上',
            reason: heightCheck['error']! as String,
          ),
        );
      }
      updated = updated.copyWith(
        heightCm: (heightCheck['heightCm']! as int).toDouble(),
      );
    }
    final targetArg = args['targetWeightKg'];
    if (targetArg != null) {
      final targetCheck = weightValidateTargetKg(targetArg);
      if (targetCheck['ok'] != true) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.weight,
            summary: '设置没改上',
            reason: targetCheck['error']! as String,
          ),
        );
      }
      // 存储口径保持 0.1kg 粒度（闭集校验已先拒绝越界值，边界不再滑过）。
      final grams =
          ((targetCheck['grams']! as int) / kWeightPrecisionGrams).round() *
          kWeightPrecisionGrams;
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

    final changed =
        heightArg != null ||
        targetArg != null ||
        (targetDateArg != null && targetDateArg.isNotEmpty) ||
        unitArg != null;
    final saved = changed
        ? await services.weight.saveProfile(updated)
        : profile;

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
          field(
            '身高',
            saved.heightCm == null ? '未设置' : '${saved.heightCm!.round()} 厘米',
          ),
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
