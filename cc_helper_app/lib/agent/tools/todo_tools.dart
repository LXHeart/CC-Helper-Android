// ============================================================================
// agent/tools/todo_tools.dart —— 待办工具族（agent-tools §5 + 批 9 v2 参数）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §5（todo.query / add / update / complete /
//       undo / clear_completed）+ §9（TOOL-AC-10/11/12/13/23/26）
//       + docs/requirements/todo/prd.md（F-01/F-02/F-03/F-05/F-07）
//       + 批 9 工程设计 §2.2（v2 时刻 / 提醒字段）§2.4（命令层同源落库）
//
// 【口径要点】
//   · **一期不做单条删除**（工具层不设删除）→ 用户要删单条时**如实说明能力边界**
//     并给「完成 / 清除已完成」替代（agent-tools §5、TOOL-AC-23）；
//   · 重复**五选一**（不重复 / 每天 / 每周 / 每月 / 每年），重复非「不重复」时
//     **必须有到期日**（缺则追问一次）；
//   · **批 9 v2（AD-018）**：`dueTime` 截止时刻（给了时刻就必须有到期日）；
//     `reminder` 提醒配置（default / offset+档位 / atDeadline / custom+日期时刻 /
//     off）与单条声音覆盖 —— 落库只经 S1 命令层（校验一份、两入口同因）；
//   · **D00b**：日期参数先经客户端相对词解析（今天/明天/后天/周几 → 设备今天
//     换算）；认不出（如「下下周」）→ 追问一次，**未答不落库**（TOOL-AC-26 /
//     CHAT-AC-38；OV-5 不猜）；
//   · 完成重复任务 → **只生成下一条**并播报（TOOL-AC-11）；
//   · 撤销 → **整体回滚**该次完成（含已生成的下一条）（TOOL-AC-12）；
//   · 清除已完成 → **强确认**，范围=**全部完成记录**（含 7 天窗口外）（TOOL-AC-13）。
// ============================================================================

import '../card_helpers.dart';
import '../commands/todo_commands.dart'
    show errUndoWindowExpired, kTodoNewTaskDefaultReminder;
import '../data_repositories.dart';
import '../date_utils.dart';
import '../domain_models.dart';
import '../json_utils.dart';
import '../tool_executor.dart' show originArgsOf;
import '../tool_registry.dart';
import '../../core_logic/todo/todo.dart'
    show todoReminderModes, todoReminderOffsets, todoReminderSounds;
import 'date_arg.dart';

/// 重复规则的可选值（五选一）。
const List<String> kTodoRepeats = <String>[
  'none',
  'daily',
  'weekly',
  'monthly',
  'yearly',
];

/// 提醒模式的中文标签（卡片渲染；与命令层闭集一一对应）。
///
/// ⚠️ **B04-1 文案如实**：`null` = 未配置（迁移存量）→ planner 判 none
///   **永不排程**（AD-029② 零追发）→ 标签必须写「不提醒」，不再写
///   「跟随全局设置」（那是 `mode:'default'` 的语义，新建路径已由命令层
///   落默认配置，见 [kTodoNewTaskDefaultReminder]）。
String todoReminderLabel(Map<String, dynamic>? reminder) {
  if (reminder == null) return '不提醒';
  switch (reminder['mode'] as String? ?? '') {
    case 'default':
      return '默认（跟随全局设置）';
    case 'offset':
      final offset = reminder['offset'] as String? ?? '';
      return '提前 ${switch (offset) {
        '10m' => '10 分钟',
        '1h' => '1 小时',
        '1d' => '1 天',
        '7d' => '7 天',
        _ => offset,
      }}';
    case 'atDeadline':
      return '截止时';
    case 'custom':
      final at = reminder['customAt'];
      if (at is Map) {
        return '自定义 ${at['dateKey']} ${at['time']}';
      }
      return '自定义';
    case 'off':
      return '已关闭';
    default:
      // 集外形状不该出现（命令层闭集收敛）；如实标注，不再冒称「跟随全局」。
      return '提醒配置未识别';
  }
}

/// 提前档的中文标签。
String todoReminderOffsetLabel(String offset) => switch (offset) {
  '10m' => '10 分钟',
  '1h' => '1 小时',
  '1d' => '1 天',
  '7d' => '7 天',
  _ => offset,
};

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
    TodoUncompleteTool(),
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
  ///
  /// ⚠️ **候选 payload 新形态（B05-1 / C03-1 配套）**：候选行带
  ///   · `originToolId` —— 发起工具自身 id（取 `this.id`：共享方法按调用
  ///     实例自动区分，todo.update / complete / undo / uncomplete 各调用点
  ///     无需逐个传参、不会漂移）；
  ///   · `originArgs` —— 原参数**只剥 `id`**（复用 [originArgsOf]；与
  ///     ledger / weight / notes / expiry 四模块同一份口径，
  ///     `kCandidateTargetArgKeys` 唯一来源）。⚠️ `keyword` / `title` 等**保留**：
  ///     它们可能同时是 update 的**新值**（REVIEW-CORRECT P2：一并剥掉会让
  ///     `todo.update` 假成功、`notes.update` 必失败）。
  ///   聊天侧 `candidateReplayOf`（chat_controller）按
  ///   `originToolId + {…originArgs, id: 选中项}` 重放；选中后由 `id` 定位
  ///   （本方法首段 `id` 分支不读 keyword）→ 保留选择器不会误选。
  ///   旧形态（缺 originToolId）一律不代执行。
  Future<(TodoRecord?, ToolResult?)> resolveTarget(
    TodoRepository repo,
    Map<String, Object> args,
  ) async {
    final originToolId = this.id;
    final originArgs = originArgsOf(args);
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
        .map(
          (task) => CardRow(
            title: task.title,
            tag: task.dueDate ?? '没定日期',
            value: task.completedAt != null ? '已完成' : '未完成',
            payload: <String, Object>{
              'id': task.id,
              'originToolId': originToolId,
              'originArgs': originArgs,
            },
          ),
        )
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

/// `todo.add` —— 加待办（TOOL-AC-10 + 批 9 时刻 / 提醒参数）。
class TodoAddTool extends _TodoTool {
  /// 构造工具。
  const TodoAddTool()
    : super(
        id: 'todo.add',
        description:
            '加一条待办。标题必填；到期日可选（相对词如今天/明天/后天/周几'
            '可以直接给，客户端按设备今天换算）；截止时刻可选（HH:mm，给了时刻就'
            '必须同时有到期日）；重复可选（每天/每周/每月/每年/不重复，选了重复就'
            '必须有到期日）；提醒可选（默认 / 提前档 / 截止时 / 自定义日期时刻 / 关'
            '闭，另有静默或有声覆盖）。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'title': <String, Object>{'type': 'string', 'description': '标题（1–50 字）。'},
      'note': <String, Object>{'type': 'string', 'description': '备注（≤200 字）。'},
      'dueDate': <String, Object>{
        'type': 'string',
        'description': '到期日 YYYY-MM-DD；相对词（今天/明天/后天/周几）也可以，客户端换算。',
      },
      'dueTime': <String, Object>{
        'type': 'string',
        'description': '截止时刻 HH:mm（24 小时制，如 09:30 / 19:00）。给了时刻就必须同时给到期日。',
      },
      'repeat': <String, Object>{
        'type': 'string',
        'enum': <String>['none', 'daily', 'weekly', 'monthly', 'yearly'],
        'description': '重复规则，默认 none（不重复）。',
      },
      'reminderMode': <String, Object>{
        'type': 'string',
        'enum': <String>['default', 'offset', 'atDeadline', 'custom', 'off'],
        'description':
            '提醒模式：default 跟随全局默认 / offset 提前档 / atDeadline 截止时 / '
            'custom 自定义日期时刻 / off 关闭。',
      },
      'reminderOffset': <String, Object>{
        'type': 'string',
        'enum': <String>['10m', '1h', '1d', '7d'],
        'description': '提前档（reminderMode=offset 时必填）：10分钟 / 1小时 / 1天 / 7天。',
      },
      'reminderDate': <String, Object>{
        'type': 'string',
        'description': '自定义提醒日期 YYYY-MM-DD（reminderMode=custom 时必填）。',
      },
      'reminderTime': <String, Object>{
        'type': 'string',
        'description': '自定义提醒时刻 HH:mm（reminderMode=custom 时必填）。',
      },
      'reminderSound': <String, Object>{
        'type': 'string',
        'enum': <String>['inherit', 'silent', 'sound'],
        'description': '单条声音覆盖：inherit 沿全局 / silent 静默 / sound 有声。默认 inherit。',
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
    // ⚠️ D00b：日期先走客户端解析（相对词 → 设备今天换算；认不出 → 追问不落库）。
    final dueArg = resolveDueDateArg(args, ctx);
    if (dueArg is ArgCard) return dueArg.result;
    final dueDate = (dueArg as ArgValue).text;
    // ⚠️ 截止时刻需要日期（U6）：给了时刻没给到期日 → 追问一次，不猜日期。
    final dueTime = normalizeTimeArg(args['dueTime']);
    if (args['dueTime'] != null &&
        (asString(args['dueTime']) ?? '').trim().isNotEmpty &&
        dueTime == null) {
      return _fail('时刻要写成 HH:mm（24 小时制），比如 09:30 或 19:00。');
    }
    if (dueTime != null && dueDate == null) {
      return _ask('dueDate', '这条定的是「$dueTime」，到期日是哪天？提醒时刻要有到期日才排得上。');
    }
    final repeatArg = asString(args['repeat']) ?? 'none';
    if (!kTodoRepeats.contains(repeatArg)) {
      return _fail('重复只能是不重复 / 每天 / 每周 / 每月 / 每年。');
    }
    if (repeatArg != 'none' && dueDate == null) {
      return _ask('dueDate', '这条${todoRepeatLabel(repeatArg)}重复，从哪天开始？');
    }
    final reminderArg = buildReminderArg(args);
    if (reminderArg is ArgCard) return reminderArg.result;
    // ⚠️ B04-1（AD-018）：未显式指定提醒 → 按新任务默认配置落库
    //   （`mode:'default'`；过渡期内存仓储同样带上，卡片与落库一致）。
    final reminder =
        (reminderArg as ArgValue).reminder ?? kTodoNewTaskDefaultReminder;
    final outcome = await services.todo.add(
      TodoRecord(
        id: '',
        title: title,
        note: note,
        dueDate: dueDate,
        repeat: repeatArg == 'none' ? null : repeatArg,
        source: ctx.source,
        createdAt: ctx.clock().millisecondsSinceEpoch,
        dueTime: dueTime,
        reminder: reminder,
      ),
    );
    return _addedCard(record: outcome, repeatArg: repeatArg);
  }

  ToolResult _addedCard({
    required TodoRecord record,
    required String repeatArg,
  }) {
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
          field('到期', todoDueDisplay(record.dueDate, record.dueTime)),
          field('重复', todoRepeatLabel(record.repeat ?? repeatArg)),
          field('提醒', todoReminderLabel(record.reminder)),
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

/// 参数解析出口：要么带值，要么带一张**已产出**的工具卡（短路，不落库）。
sealed class TodoArgResolution {
  /// 构造。
  const TodoArgResolution();
}

/// 解析成功。
class ArgValue extends TodoArgResolution {
  /// 构造（日期场景：null = 参数本来就没有）。
  const ArgValue({this.text, this.reminder});

  /// 解析出的 `YYYY-MM-DD`（null = 未提供）。
  final String? text;

  /// 组装好的提醒配置（null = 未提供 → 按未配置保存）。
  final Map<String, dynamic>? reminder;
}

/// 追问 / 失败卡（调用方直接 return 这张卡）。
class ArgCard extends TodoArgResolution {
  /// 构造。
  const ArgCard(this.result);

  /// 已产出的卡。
  final ToolResult result;
}

/// 到期日显示（批 9 TOOL-AC-10 修订：时刻附显）。
String todoDueDisplay(String? dueDate, String? dueTime) {
  final date = dueDate ?? '没定日期';
  return dueTime == null ? date : '$date $dueTime';
}

/// 解析到期日参数（D00b：相对词客户端换算；认不出 → 追问一次，不落库）。
TodoArgResolution resolveDueDateArg(Map<String, Object> args, ToolContext ctx) {
  final raw = args['dueDate'];
  final resolution = resolveDateArg(raw, ctx.todayIso());
  switch (resolution) {
    case DateArgAbsent():
      return const ArgValue();
    case DateArgResolved(:final iso):
      return ArgValue(text: iso);
    case DateArgUnknown(:final raw):
      // ⚠️ 歧义阶梯：追问一次具体日期；未答不落库（CHAT-AC-38 / OV-5）。
      return ArgCard(
        ToolResult(
          status: ToolStatus.needsInput,
          card: CardPayload(
            kind: CardKind.result,
            module: CardModule.todo,
            summary: '还差一点信息',
            statusLabel: statusLabelFor(ToolStatus.needsInput),
            status: ToolStatus.needsInput,
          ),
          followUp: MissingFieldFollowUp(
            field: 'dueDate',
            question:
                '「$raw」我没法确定是哪天。说个具体日期好吗（YYYY-MM-DD，'
                '或者说今天 / 明天 / 后天 / 周几）？没答之前这条先不记。',
          ),
        ),
      );
  }
}

/// 组装提醒配置参数（批 9 v2；命令层闭集校验的前置形状检查）。
TodoArgResolution buildReminderArg(Map<String, Object> args) {
  ToolResult fail(String reason) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.todo,
      summary: '这条没能记上',
      reason: reason,
    ),
  );

  final mode = asString(args['reminderMode']);
  if (mode == null || mode.isEmpty) return const ArgValue();
  if (!todoReminderModes.contains(mode)) {
    return ArgCard(fail('提醒模式只能是 默认 / 提前档 / 截止时 / 自定义 / 关闭。'));
  }
  final reminder = <String, dynamic>{'mode': mode};
  final sound = asString(args['reminderSound']);
  if (sound != null && sound.isNotEmpty) {
    if (!todoReminderSounds.contains(sound)) {
      return ArgCard(fail('提醒声音只能是 跟随全局 / 静默 / 有声。'));
    }
    reminder['sound'] = sound;
  }
  if (mode == 'offset') {
    final offset = asString(args['reminderOffset']) ?? '';
    if (!todoReminderOffsets.contains(offset)) {
      return ArgCard(fail('提前档要选一个：10 分钟 / 1 小时 / 1 天 / 7 天。'));
    }
    reminder['offset'] = offset;
  }
  if (mode == 'custom') {
    final dateArg = asString(args['reminderDate']);
    var date = dateArg ?? '';
    if (date.isNotEmpty) {
      final parsed = parseIsoDate(date);
      if (parsed == null) {
        return ArgCard(fail('自定义提醒日期要写成真实日期（YYYY-MM-DD）。'));
      }
      date = formatIsoDate(parsed);
    }
    final time = normalizeTimeArg(args['reminderTime']);
    if (date.isEmpty || time == null) {
      return ArgCard(fail('自定义提醒要有日期和时刻（YYYY-MM-DD + HH:mm）。'));
    }
    reminder['customAt'] = <String, dynamic>{'dateKey': date, 'time': time};
  }
  return ArgValue(reminder: reminder);
}

/// `todo.query` —— 查询待办。
class TodoQueryTool extends _TodoTool {
  /// 构造工具。
  const TodoQueryTool()
    : super(
        id: 'todo.query',
        description:
            '查待办。可按今天到期 / 已逾期 / 未完成 / 已完成筛选，'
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
            .map(
              (record) => CardRow(
                title: record.title,
                tag: record.dueDate ?? '没定日期',
                value: record.completedAt != null ? '已完成' : '未完成',
                payload: <String, Object>{'id': record.id},
              ),
            )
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

/// `todo.update` —— 修改未完成待办（批 9：含时刻 / 提醒参数）。
class TodoUpdateTool extends _TodoTool {
  /// 构造工具。
  const TodoUpdateTool()
    : super(
        id: 'todo.update',
        description:
            '修改一条未完成的待办（标题 / 备注 / 到期日 / 截止时刻 / 重复 / '
            '提醒设置）。到期日支持相对词（今天/明天/后天/周几）。已完成的待办不可'
            '编辑，只能取消完成。改了到期日或时刻会按新截止重算提醒资格。',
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
      'dueDate': <String, Object>{
        'type': 'string',
        'description': '新到期日 YYYY-MM-DD（相对词也可以，客户端换算）。',
      },
      'dueTime': <String, Object>{
        'type': 'string',
        'description': '新截止时刻 HH:mm。给了时刻就必须同时有到期日。',
      },
      'repeat': <String, Object>{
        'type': 'string',
        'enum': <String>['none', 'daily', 'weekly', 'monthly', 'yearly'],
        'description': '新重复规则。',
      },
      'reminderMode': <String, Object>{
        'type': 'string',
        'enum': <String>['default', 'offset', 'atDeadline', 'custom', 'off'],
        'description': '提醒模式（只改提醒不动截止时，提醒次数不增加）。',
      },
      'reminderOffset': <String, Object>{
        'type': 'string',
        'enum': <String>['10m', '1h', '1d', '7d'],
        'description': '提前档（reminderMode=offset 时必填）。',
      },
      'reminderDate': <String, Object>{
        'type': 'string',
        'description': '自定义提醒日期 YYYY-MM-DD（reminderMode=custom 时必填）。',
      },
      'reminderTime': <String, Object>{
        'type': 'string',
        'description': '自定义提醒时刻 HH:mm（reminderMode=custom 时必填）。',
      },
      'reminderSound': <String, Object>{
        'type': 'string',
        'enum': <String>['inherit', 'silent', 'sound'],
        'description': '单条声音覆盖。',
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
    // ⚠️ D00b：相对词客户端换算；认不出 → 追问一次，不改库。
    final dueArg = resolveDueDateArg(args, ctx);
    if (dueArg is ArgCard) return dueArg.result;
    final resolvedDue = (dueArg as ArgValue).text;
    if (resolvedDue != null && resolvedDue.isNotEmpty) {
      updated = updated.copyWith(dueDate: resolvedDue);
    }
    final dueTime = normalizeTimeArg(args['dueTime']);
    if (args['dueTime'] != null &&
        (asString(args['dueTime']) ?? '').trim().isNotEmpty &&
        dueTime == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '这条没改上',
          reason: '时刻要写成 HH:mm（24 小时制），比如 09:30 或 19:00。',
        ),
      );
    }
    if (dueTime != null && updated.dueDate == null) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.todo,
          summary: '还差一点信息',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: MissingFieldFollowUp(
          field: 'dueDate',
          question: '这条定的是「$dueTime」，到期日是哪天？提醒时刻要有到期日才排得上。',
        ),
      );
    }
    if (dueTime != null) {
      updated = updated.copyWith(dueTime: dueTime);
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
      updated = updated.copyWith(
        repeat: repeatArg == 'none' ? null : repeatArg,
      );
      if (repeatArg != 'none' && updated.dueDate == null) {
        return ToolResult(
          status: ToolStatus.needsInput,
          card: CardPayload(
            kind: CardKind.result,
            module: CardModule.todo,
            summary: '还差一点信息',
            statusLabel: statusLabelFor(ToolStatus.needsInput),
            status: ToolStatus.needsInput,
          ),
          followUp: MissingFieldFollowUp(
            field: 'dueDate',
            question: '这条${todoRepeatLabel(repeatArg)}重复，从哪天开始？',
          ),
        );
      }
    }
    final reminderArg = buildReminderArg(args);
    if (reminderArg is ArgCard) return reminderArg.result;
    final reminder = (reminderArg as ArgValue).reminder;
    if (reminder != null) {
      updated = updated.copyWith(reminder: reminder);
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
          field('到期', todoDueDisplay(saved.dueDate, saved.dueTime)),
          field('重复', todoRepeatLabel(saved.repeat ?? 'none')),
          field('提醒', todoReminderLabel(saved.reminder)),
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
          recordId: record.id,
        ),
        data: <String, Object>{'module': 'todo', 'id': record.id},
      );
    }
    final next = await services.todo.complete(record.id);
    final disclosures = <CardDisclosure>[];
    if (next != null) {
      disclosures.add(
        CardDisclosure(
          text:
              '已生成下一条：${next.title}（${todoRepeatLabel(record.repeat ?? 'none')}'
              '·${next.dueDate ?? '未定日期'}）',
          tone: 'hint',
        ),
      );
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

/// `todo.undo` —— 撤销完成（**AD-032 修订**：与 `todo.uncomplete` 同语义）。
///
/// ⚠️ **批 10 审查修正（REVIEW-CORRECT P2）**：旧实现走 `TodoRepository.undo`
///   → `todoUndoComplete`，会**删掉已生成的下一期**且**全链无撤销窗口校验**；
///   Chat/DC 两入口虽已改线，但本工具仍在 LLM 工具面，模型可直接调用绕过
///   AD-032。现改为与 `todo.uncomplete` 同一命令（窗口校验 + 只回退本条）。
///   保留该 tool id 仅为兼容既有调用与注册面，行为不再是「整体回滚」。
class TodoUndoTool extends _TodoTool {
  /// 构造工具。
  const TodoUndoTool()
    : super(
        id: 'todo.undo',
        description: '撤销一次「完成」，只回退这一条（不动已生成的下一期；完成 15 秒内可撤，AD-034）。',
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
    // ⚠️ AD-032：走 uncomplete（窗口校验 + 只回退本条），不再整体回滚删下一期。
    final commands = services.todoCommands;
    if (commands == null) {
      // 过渡期内存数据层未接命令层 → 如实降级失败（不冒称已撤销）。
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '这条没能撤销完成',
          reason: '当前会话的数据层不支持撤销完成，请在数据中心操作。',
        ),
      );
    }
    final outcome = await commands.uncomplete(record.id);
    if (!outcome.ok) {
      final reason = outcome.reason;
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: reason == errUndoWindowExpired ? '已超过撤销窗口' : '这条没能撤销完成',
          reason: switch (reason) {
            errUndoWindowExpired => '已超时，可在数据中心编辑这条待办。',
            'todo_not_done' => '这条本来就没完成，不用撤销。',
            _ => '这条没能撤销完成（${reason.isEmpty ? '未知原因' : reason}）。',
          },
        ),
      );
    }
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
          CardDisclosure(text: '只回退了这一条，已生成的下一期保留。', tone: 'hint'),
        ],
      ),
      data: <String, Object>{'module': 'todo', 'id': record.id},
    );
  }
}

/// `todo.uncomplete` —— 取消完成（**AD-032 / C02-1**：只回退本条 + 15 秒硬窗口（AD-034 修订 AD-032））。
///
/// ⚠️ 与 `todo.undo`（整体回滚，含已生成的下一条）分工：本工具**不动已生成
///   的下一期、不增提醒额度**；聊天「撤销完成」入口按同契约接线
///   （工具 id `todo.uncomplete`，payload `{id}`，超窗失败文案见下）。
/// ⚠️ 15 秒窗口在命令层强制（AD-034）（`TodoCommands.uncomplete`）；本工具只如实转述。
class TodoUncompleteTool extends _TodoTool {
  /// 构造工具。
  const TodoUncompleteTool()
    : super(
        id: 'todo.uncomplete',
        description:
            '取消完成一条待办：只把这一条改回未完成，不动自动生成的下一条。'
            '完成后的 15 秒内才能取消；超时了就直接说要改哪里。',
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
    final commands = services.todoCommands;
    if (commands == null) {
      // 过渡期内存数据层未接命令层 → 如实降级失败（不冒称已取消）。
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '这条没能取消完成',
          reason: '当前会话的数据层不支持取消完成，请在数据中心操作。',
        ),
      );
    }
    final (record, cardResult) = await resolveTarget(services.todo, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: '没找到要取消完成的那条待办',
          reason: '没找到要取消完成的待办。',
        ),
      );
    }
    if (record.completedAt == null) {
      return ToolResult(
        status: ToolStatus.cancelled,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.todo,
          summary: '「${record.title}」本来就没完成，不用取消',
          statusLabel: statusLabelFor(ToolStatus.cancelled),
          status: ToolStatus.cancelled,
        ),
        data: <String, Object>{'module': 'todo', 'id': record.id},
      );
    }
    final outcome = await commands.uncomplete(record.id);
    if (!outcome.ok) {
      final reason = outcome.reason;
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.todo,
          summary: reason == errUndoWindowExpired ? '已超过撤销窗口' : '这条没能取消完成',
          reason: switch (reason) {
            // ⚠️ 超窗失败文案（AD-032 / B08-3；S10-5 聊天侧置灰提示同口径）。
            errUndoWindowExpired => '已超时，可在数据中心编辑这条待办。',
            'todo_not_done' => '这条本来就没完成，不用取消。',
            // ⚠️ `CommandOutcome.reason` 是**非空 String**（仅成功态为空串，
            //   本分支已排除成功）→ 不用 `??`（多余）；原意图「异常时给兜底
            //   文案」改为判空串，语义不变。
            _ => '这条没能取消完成（${reason.isEmpty ? '未知原因' : reason}）。',
          },
        ),
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.todo,
        summary: '已取消完成 · ${record.title}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[field('标题', record.title)],
        recordId: record.id,
        disclosures: const <CardDisclosure>[
          CardDisclosure(text: '只回退了这一条；自动生成的下一期不受影响。', tone: 'hint'),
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
        description:
            '清除全部已完成的待办。范围是本机所有完成记录（含 7 天窗口外），'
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
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    final done = await services.todo.list(scope: 'done');
    if (!confirmed) {
      const confirmationId = 'todo.clear_completed';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要清除全部已完成的待办吗？',
        scope:
            '范围是本机所有完成记录（含 7 天窗口外仍在本机的），共 ${done.length} 条；'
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
