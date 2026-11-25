// ============================================================================
// agent/tools/todo_tools.dart —— 待办工具族（agent-tools §5）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §5（todo.query / add / update / complete /
//       undo / clear_completed）+ §9（TOOL-AC-10/11/12/13/23）
//       + docs/requirements/todo/prd.md（F-01/F-02/F-03/F-05/F-07）
//
// 【口径要点】
//   · **一期不做单条删除**（工具层不设删除）→ 用户要删单条时**如实说明能力边界**
//     并给「完成 / 清除已完成」替代（agent-tools §5、TOOL-AC-23）；
//   · 重复**五选一**（不重复 / 每天 / 每周 / 每月 / 每年），重复非「不重复」时
//     **必须有到期日**（缺则追问一次）；
//   · 完成重复任务 → **只生成下一条**并播报（TOOL-AC-11）；
//   · 撤销 → **整体回滚**该次完成（含已生成的下一条）（TOOL-AC-12）；
//   · 清除已完成 → **强确认**，范围=**全部完成记录**（含 7 天窗口外）（TOOL-AC-13）。
// ============================================================================

import '../card_helpers.dart';
import '../data_repositories.dart';
import '../date_utils.dart';
import '../domain_models.dart';
import '../json_utils.dart';
import '../tool_registry.dart';

/// 重复规则的可选值（五选一）。
const List<String> kTodoRepeats = <String>['none', 'daily', 'weekly', 'monthly', 'yearly'];

/// 重复规则的中文标签。
String todoRepeatLabel(String repeat) {
  switch (repeat) {
    case 'daily':
      return '每天';
    case 'weekly':
      return '每周';
    case 'monthly':
      return '每月';
    case 'yearly':
      return '每年';
    default:
      return '不重复';
  }
}

/// 待办工具族。
class TodoTools {
  /// 构造工具族（无状态）。
  const TodoTools();

  /// 全部待办工具。
  List<ToolSpec> specs() => const <ToolSpec>[
        TodoAddTool(),
        TodoQueryTool(),
        TodoUpdateTool(),
        TodoCompleteTool(),
        TodoUndoTool(),
        TodoClearCompletedTool(),
      ];
}

/// 待办工具基类（共用目标定位）。
abstract class _TodoTool extends ToolSpec {
  /// 构造工具。
  const _TodoTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
  }) : super(module: CardModule.todo);

  /// 定位目标待办：0 → 失败；1 → 返回；多个 → 多候选卡。
  Future<(TodoRecord?, ToolResult?)> resolveTarget(
    TodoRepository repo,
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
    final keyword = asString(args['keyword']) ?? asString(args['title']);
    if (keyword == null || keyword.isEmpty) {
      return (null, _needTarget());
    }
    final all = await repo.list();
    final hits = all.where((task) => task.title.contains(keyword)).toList();
    if (hits.isEmpty) return (null, _notFound(keyword));
    if (hits.length == 1) return (hits.first, null);
    final rows = hits
        .map((task) => CardRow(
              title: task.title,
              tag: task.dueDate ?? '没定日期',
              value: task.completedAt != null ? '已完成' : '未完成',
              payload: <String, Object>{'id': task.id},
            ))
        .toList();
    return (
      null,
      ToolResult(
        status: ToolStatus.candidates,
        card: candidatesCard(
          module: CardModule.todo,
          summary: '找到 ${hits.length} 条相关的待办',
          question: '是哪一条？',
          candidates: rows,
          hint: '选一条再确定，也可以直接说清楚是哪件事。',
        ),
        followUp: CandidatesFollowUp(question: '是哪一条？', candidates: rows),
      ),
    );
  }

  /// 没找到。
  ToolResult _notFound(String what) => ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '没找到要找的那条待办',
          reason: '没找到「$what」相关的待办，说清楚标题再试一次。',
        ),
      );

  /// 缺目标。
  ToolResult _needTarget() => ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.todo,
          summary: '要处理哪一条待办？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'target',
          question: '要处理哪一条待办？把标题说出来就行。',
        ),
      );
}

/// `todo.add` —— 加待办（TOOL-AC-10）。
class TodoAddTool extends _TodoTool {
  /// 构造工具。
  const TodoAddTool()
      : super(
          id: 'todo.add',
          description: '加一条待办。标题必填；到期日可选；重复可选（每天/每周/每月/每年/'
              '不重复）。选了重复就必须有到期日。',
          jsonSchema: _schema,
          isWrite: true,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'title': <String, Object>{'type': 'string', 'description': '标题（1–50 字）。'},
      'note': <String, Object>{'type': 'string', 'description': '备注（≤200 字）。'},
      'dueDate': <String, Object>{'type': 'string', 'description': '到期日 YYYY-MM-DD。'},
      'repeat': <String, Object>{
        'type': 'string',
        'enum': <String>['none', 'daily', 'weekly', 'monthly', 'yearly'],
        'description': '重复规则，默认 none（不重复）。',
      },
    },
    'required': <String>['title'],
  };

  @override
  List<String> get askableFields => <String>['title', 'dueDate'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final title = (asString(args['title']) ?? '').trim();
    if (title.isEmpty) {
      return _ask('title', '这条待办要写什么？');
    }
    if (title.length > 50) {
      return _fail('标题最多 50 个字，这条没加上。');
    }
    final note = (asString(args['note']) ?? '').trim();
    if (note.length > 200) {
      return _fail('备注最多 200 个字，这条没加上。');
    }
    final dueArg = asString(args['dueDate']);
    String? dueDate;
    if (dueArg != null && dueArg.isNotEmpty) {
      final parsed = parseIsoDate(dueArg);
      if (parsed == null) {
        return _fail('到期日写法不对，要 YYYY-MM-DD 这样的真实日期。');
      }
      dueDate = formatIsoDate(parsed);
    }
    final repeatArg = asString(args['repeat']) ?? 'none';
    if (!kTodoRepeats.contains(repeatArg)) {
      return _fail('重复只能是不重复 / 每天 / 每周 / 每月 / 每年。');
    }
    if (repeatArg != 'none' && dueDate == null) {
      return _ask('dueDate', '这条${todoRepeatLabel(repeatArg)}重复，从哪天开始？');
    }
    final record = await services.todo.add(
      TodoRecord(
        id: '',
        title: title,
        note: note,
        dueDate: dueDate,
        repeat: repeatArg == 'none' ? null : repeatArg,
        source: ctx.source,
        createdAt: ctx.clock().millisecondsSinceEpoch,
      ),
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.todo,
        summary: '已加一条待办 · ${record.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('标题', record.title),
          field('到期', record.dueDate ?? '没定日期'),
          field('重复', todoRepeatLabel(repeatArg)),
          if (record.note.isNotEmpty) field('备注', record.note),
        ],
        actions: <CardAction>[
          viewAction('todo', record.id),
          editAction('todo', record.id),
        ],
      ),
      data: <String, Object>{'module': 'todo', 'id': record.id},
    );
  }

  /// 追问。
  ToolResult _ask(String field, String question) => ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.todo,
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
          module: CardModule.todo,
          summary: '这条待办没加上',
          reason: reason,
        ),
      );
}

/// `todo.query` —— 查询待办。
class TodoQueryTool extends _TodoTool {
  /// 构造工具。
  const TodoQueryTool()
      : super(
          id: 'todo.query',
          description: '查待办。可按今天到期 / 已逾期 / 未完成 / 已完成筛选，'
              '或按关键词搜索。',
          jsonSchema: _schema,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'scope': <String, Object>{
        'type': 'string',
        'enum': <String>['today', 'overdue', 'open', 'done'],
        'description': '筛选范围。',
      },
      'keyword': <String, Object>{'type': 'string', 'description': '标题关键词。'},
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final scope = asString(args['scope']);
    final keyword = asString(args['keyword']);
    final records = await services.todo.list(scope: scope, keyword: keyword);
    if (records.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.todo,
          summary: '没有符合条件的待办',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
      );
    }
    var todayCount = 0;
    var overdueCount = 0;
    final today = ctx.todayIso();
    for (final record in records) {
      if (record.completedAt != null) continue;
      if (record.dueDate == today) todayCount += 1;
      final due = record.dueDate;
      if (due != null && due.compareTo(today) < 0) {
        overdueCount += 1;
      }
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.todo,
        summary: '找到 ${records.length} 条待办',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('今天到期', '$todayCount 条'),
          numberField('已逾期', '$overdueCount 条'),
        ],
        rows: records
            .map((record) => CardRow(
                  title: record.title,
                  tag: record.dueDate ?? '没定日期',
                  value: record.completedAt != null ? '已完成' : '未完成',
                  payload: <String, Object>{'id': record.id},
                ))
            .toList(),
      ),
      data: <String, Object>{
        'module': 'todo',
        'count': records.length,
        'todayCount': todayCount,
        'overdueCount': overdueCount,
      },
    );
  }
}

/// `todo.update` —— 修改未完成待办。
class TodoUpdateTool extends _TodoTool {
  /// 构造工具。
  const TodoUpdateTool()
      : super(
          id: 'todo.update',
          description: '修改一条未完成的待办（标题 / 备注 / 到期日 / 重复）。'
              '已完成的待办不可编辑，只能取消完成。',
          jsonSchema: _schema,
          isWrite: true,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标待办 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
      'title': <String, Object>{'type': 'string', 'description': '新标题。'},
      'note': <String, Object>{'type': 'string', 'description': '新备注。'},
      'dueDate': <String, Object>{'type': 'string', 'description': '新到期日 YYYY-MM-DD。'},
      'repeat': <String, Object>{
        'type': 'string',
        'enum': <String>['none', 'daily', 'weekly', 'monthly', 'yearly'],
        'description': '新重复规则。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id', 'title'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final (record, cardResult) = await resolveTarget(services.todo, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '没找到要改的那条待办',
          reason: '没找到要改的待办。',
        ),
      );
    }
    if (record.completedAt != null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '已完成的待办不能改',
          reason: '这条已经完成了，不能直接编辑；可以先取消完成再修改。',
        ),
      );
    }
    var updated = record;
    final title = asString(args['title']);
    if (title != null && title.trim().isNotEmpty) {
      if (title.trim().length > 50) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.todo,
            summary: '这条没改上',
            reason: '标题最多 50 个字。',
          ),
        );
      }
      updated = updated.copyWith(title: title.trim());
    }
    final note = asString(args['note']);
    if (note != null) {
      if (note.trim().length > 200) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.todo,
            summary: '这条没改上',
            reason: '备注最多 200 个字。',
          ),
        );
      }
      updated = updated.copyWith(note: note.trim());
    }
    final dueArg = asString(args['dueDate']);
    if (dueArg != null && dueArg.isNotEmpty) {
      final parsed = parseIsoDate(dueArg);
      if (parsed == null) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.todo,
            summary: '这条没改上',
            reason: '到期日写法不对，要 YYYY-MM-DD 这样的真实日期。',
          ),
        );
      }
      updated = updated.copyWith(dueDate: formatIsoDate(parsed));
    }
    final repeatArg = asString(args['repeat']);
    if (repeatArg != null) {
      if (!kTodoRepeats.contains(repeatArg)) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: CardModule.todo,
            summary: '这条没改上',
            reason: '重复只能是不重复 / 每天 / 每周 / 每月 / 每年。',
          ),
        );
      }
      updated = updated.copyWith(repeat: repeatArg == 'none' ? null : repeatArg);
    }
    final saved = await services.todo.update(updated);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.todo,
        summary: '已修改 · ${saved.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[
          field('标题', saved.title),
          field('到期', saved.dueDate ?? '没定日期'),
          field('重复', todoRepeatLabel(saved.repeat ?? 'none')),
          if (saved.note.isNotEmpty) field('备注', saved.note),
        ],
        actions: <CardAction>[
          viewAction('todo', saved.id),
          editAction('todo', saved.id),
        ],
      ),
      data: <String, Object>{'module': 'todo', 'id': saved.id},
    );
  }
}

/// `todo.complete` —— 完成待办（TOOL-AC-11）。
class TodoCompleteTool extends _TodoTool {
  /// 构造工具。
  const TodoCompleteTool()
      : super(
          id: 'todo.complete',
          description: '完成一条待办。重复任务完成后会自动生成下一条。',
          jsonSchema: _schema,
          isWrite: true,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标待办 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final (record, cardResult) = await resolveTarget(services.todo, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '没找到要完成的那条待办',
          reason: '没找到要完成的待办。',
        ),
      );
    }
    if (record.completedAt != null) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.todo,
          summary: '「${record.title}」已经是完成状态了',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
          fields: <CardField>[field('标题', record.title)],
        ),
        data: <String, Object>{'module': 'todo', 'id': record.id},
      );
    }
    final next = await services.todo.complete(record.id);
    final disclosures = <CardDisclosure>[];
    if (next != null) {
      disclosures.add(CardDisclosure(
        text: '已生成下一条：${next.title}（${todoRepeatLabel(record.repeat ?? 'none')}'
            '·${next.dueDate ?? '未定日期'}）',
        tone: 'hint',
      ));
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.todo,
        summary: '已完成 · ${record.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('标题', record.title),
          field('到期', record.dueDate ?? '没定日期'),
        ],
        actions: <CardAction>[undoAction('todo', record.id)],
        disclosures: disclosures,
      ),
      data: <String, Object>{
        'module': 'todo',
        'id': record.id,
        'nextId': next?.id ?? '',
      },
    );
  }
}

/// `todo.undo` —— 撤销完成（TOOL-AC-12：整体回滚，含已生成的下一条）。
class TodoUndoTool extends _TodoTool {
  /// 构造工具。
  const TodoUndoTool()
      : super(
          id: 'todo.undo',
          description: '撤销一次「完成」，连同自动生成的下一条一起回滚。',
          jsonSchema: _schema,
          isWrite: true,
        );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标待办 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final services = ctx.requireServices();
    final (record, cardResult) = await resolveTarget(services.todo, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '没找到要撤销的那条待办',
          reason: '没找到要撤销的待办。',
        ),
      );
    }
    if (record.completedAt == null) {
      return ToolResult(
        status: ToolStatus.cancelled,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.todo,
          summary: '「${record.title}」本来就没完成，不用撤销',
          statusLabel: statusLabelFor(ToolStatus.cancelled),
          status: ToolStatus.cancelled,
        ),
        data: <String, Object>{'module': 'todo', 'id': record.id},
      );
    }
    await services.todo.undo(record.id);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.todo,
        summary: '已撤销 · ${record.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[field('标题', record.title)],
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: '这次完成和自动生成的下一条都一起回滚了。', tone: 'hint'),
        ],
      ),
      data: <String, Object>{'module': 'todo', 'id': record.id},
    );
  }
}

/// `todo.clear_completed` —— 清除已完成（**强确认**，TOOL-AC-13）。
class TodoClearCompletedTool extends _TodoTool {
  /// 构造工具。
  const TodoClearCompletedTool()
      : super(
          id: 'todo.clear_completed',
          description: '清除全部已完成的待办。范围是本机所有完成记录（含 7 天窗口外），'
              '未完成的不受影响。不可撤销，必须先经用户确认。',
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
    final done = await services.todo.list(scope: 'done');
    if (!confirmed) {
      const confirmationId = 'todo.clear_completed';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要清除全部已完成的待办吗？',
        scope: '范围是本机所有完成记录（含 7 天窗口外仍在本机的），共 ${done.length} 条；'
            '未完成的待办不受影响。',
        irreversible: '此操作不可撤销。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.todo, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
      );
    }
    final cleared = await services.todo.clearCompleted();
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.todo,
        summary: '已清除已完成的待办',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[numberField('清除条数', '$cleared')],
      ),
      data: <String, Object>{'module': 'todo', 'cleared': cleared},
    );
  }
}
