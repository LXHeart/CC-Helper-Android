// ============================================================================
// agent/tools/habit_tools.dart —— 习惯工具族（批 9 新域 · 需求稿 §7.4 工具表）
// ----------------------------------------------------------------------------
// 依据：需求稿 §7（U4 每日目标 / 只许当天打卡不补记 / 连续天数 + 历史日历）
//       + 工程设计 §2.4（命令层唯一写入口）§2.5（streak 派生现算）
//       + HABIT-AC-01~08（落库 / 幂等 / 拒绝补记 / 中性呈现 / 确认删除 /
//         损坏态 / 连续数一致 / 历史只读）
//
// 【口径要点】
//   · **写路径只经 [HabitsCommands]**（S1 冻结签名）；
//   · **打卡只打今天**：`date` 参数给了非今天的日期 → 拒绝并说明只能打今天
//     （HABIT-AC-03），不落库；不带 date → 按提交时设备本地日（命令层临界区
//     现取，跨日提交自然重核 HABIT-AC-11）；
//   · **中性呈现**：不出现「失败 / 断签 / 落后」等词（OV-4 / HABIT-AC-04）；
//   · 连续天数 = 派生值现算（`habitStreak`，§15.2 候选算法），不由模型自算
//     （HABIT-AC-07：agent 只复述工具返回值）。
// ============================================================================

import '../../core_logic/habit/habit.dart';
import '../../storage/envelope.dart' show Habit, CheckIn;
import '../../storage/storage_service.dart' show HabitsStore;
import '../card_helpers.dart';
import '../data_repositories.dart';
import '../json_utils.dart' show asDouble, asString;
import '../tool_executor.dart' show originArgsOf;
import '../tool_registry.dart';
import '../commands/command_outcome.dart';
import '../commands/habit_commands.dart';

/// 习惯工具族（9 项：7 项习惯 + P1-4 喝水 / 运动记量 2 项）。
class HabitTools {
  /// 构造工具族（无状态）。
  const HabitTools();

  /// 全部习惯工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    HabitAddTool(),
    HabitCheckInTool(),
    HabitUncheckTool(),
    HabitQueryTool(),
    HabitStatsTool(),
    HabitUpdateTool(),
    HabitDeleteTool(),
    HabitWaterLogTool(),
    HabitExerciseLogTool(),
  ];
}

/// 习惯工具基类（命令层取用 + 目标定位 + 原因码渲染 + 读侧）。
abstract class _HabitTool extends ToolSpec {
  /// 构造工具。
  const _HabitTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
  }) : super(module: CardModule.habits);

  /// 取习惯命令层（未接 → 如实失败）。
  HabitsCommands commandsOf(ToolContext ctx) {
    final services = ctx.requireServices();
    final commands = services.habitsCommands;
    if (commands == null) {
      throw const ToolReadException('习惯存储还没接上，这条操作暂时用不了。');
    }
    return commands;
  }

  /// 稳定原因码 → 可读文案（两入口同因 AUX-AC-31）。
  String reasonText(String code) {
    switch (code) {
      case CommandOutcome.reasonNotFound:
        return '没找到这个习惯，可能已经被删了。';
      case CommandOutcome.reasonReadFailed:
        return '习惯数据读不出来，这次没有改动任何数据。';
      case CommandOutcome.reasonSaveFailed:
        return '习惯数据没能写进去，可以再试一次。';
      case errHabitNameEmpty:
        return '习惯名称不能是空的。';
      case errHabitNameMultiline:
        return '习惯名称要一行写完，不能带换行。';
      case errHabitNameTooLong:
        return '习惯名称最多 30 个字，这条没有写入。';
      default:
        return '这条没能记上（$code）。';
    }
  }

  /// 命令失败 → 失败卡（OV-2）。
  ToolResult failOf(String code) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.habits,
      summary: '这条没办成',
      reason: reasonText(code),
    ),
  );

  /// 读侧（损坏 / 读失败 → 异常；不伪装空库，HABIT-AC-06）。
  Future<(List<Habit>, List<CheckIn>)> readAll(HabitsCommands commands) async {
    final state = await commands.store.loadState();
    if (HabitsStore.isReadError(state.state)) {
      throw const ToolReadException('习惯数据读不出来（存储可能损坏）。');
    }
    return (state.habits, state.checkins);
  }

  /// 按名称 / id 定位习惯（0 → 失败；1 → 命中；多 → 候选卡，不猜）。
  ///
  /// ⚠️ **候选 payload 新形态（B05-1 / C03-1 配套）**：候选行带
  ///   · `originToolId` —— 发起工具自身 id（取 `this.id`：共享方法按调用
  ///     实例自动区分，check_in / uncheck / update / delete 等各调用点无需
  ///     逐个传参、不会漂移）；
  ///   · `originArgs` —— 原参数去目标定位字段后复用 [originArgsOf]
  ///     （**共享口径只剥 `id`**，REVIEW-CORRECT P2：`name` / `title` 等可能
  ///     同时是 update 的**新值**，一律剥掉会让重放假成功）。
  ///   ⚠️ **habit 侧额外剥 `date`**（本文件局部行为，非共享口径）：`date`
  ///     在习惯域只用于「只许今天」闸（[guardTodayOnly]），不承载用户要写的
  ///     新值。保留它会在**跨午夜确认**时把旧日期带进重放 → 与新一天的
  ///     `ctx.todayIso()` 不等而被拒（用户在候选卡上选的意图无法完成）。
  ///   聊天侧 `candidateReplayOf`（chat_controller）按
  ///   `originToolId + {…originArgs, id: 选中项}` 重放；选中后由 `id` 定位
  ///   （本方法首段 `id` 分支不读 name）→ 剥除定位字段不影响重放。
  ///   旧形态（缺 originToolId）一律不代执行。
  Future<(Habit?, ToolResult?)> resolveTarget(
    HabitsCommands commands,
    Map<String, Object> args,
  ) async {
    final originToolId = this.id;
    // ⚠️ 剥 `date`：习惯域的选择器只有 name/id，date 仅作「只许今天」闸的
    //   输入；重放时按当时的今天现判（不带旧日期），避免跨午夜误拒。
    final originArgs = originArgsOf(args)..remove('date');
    final (habits, _) = await readAll(commands);
    final id = asString(args['id']);
    if (id != null && id.isNotEmpty) {
      for (final habit in habits) {
        if (habit.id == id) return (habit, null);
      }
      return (null, _notFound(id));
    }
    final name = asString(args['name']) ?? asString(args['keyword']);
    if (name == null || name.trim().isEmpty) {
      return (null, _needName());
    }
    final key = name.trim();
    final hits = habits.where((h) => h.name.contains(key)).toList();
    if (hits.isEmpty) return (null, _notFound(key));
    if (hits.length == 1) return (hits.first, null);
    final rows = <CardRow>[
      for (final habit in hits)
        CardRow(
          title: habit.name,
          tag: '创建于 ${habit.createdAtLocalDay}',
          payload: <String, Object>{
            'id': habit.id,
            'originToolId': originToolId,
            'originArgs': originArgs,
          },
        ),
    ];
    return (
      null,
      ToolResult(
        status: ToolStatus.candidates,
        card: candidatesCard(
          module: CardModule.habits,
          summary: '找到 ${hits.length} 个相关的习惯',
          question: '是哪一个？',
          candidates: rows,
          hint: '选一个再确定，也可以把名字说完整。',
        ),
        followUp: CandidatesFollowUp(question: '是哪一个？', candidates: rows),
      ),
    );
  }

  ToolResult _notFound(String what) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.habits,
      summary: '没找到要找的习惯',
      reason: '没有找到「$what」相关的习惯。',
    ),
  );

  ToolResult _needName() => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.habits,
      summary: '要说的是哪个习惯？',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: const MissingFieldFollowUp(
      field: 'name',
      question: '要说的是哪个习惯？把名字说出来就行。',
    ),
  );

  /// 打卡 / 撤销共用的「只许今天」闸（HABIT-AC-03：给了非今天 → 拒绝不落库）。
  ToolResult? guardTodayOnly(Map<String, Object> args, ToolContext ctx) {
    final dateArg = asString(args['date']);
    if (dateArg == null || dateArg.isEmpty) return null;
    if (dateArg == ctx.todayIso()) return null;
    return ToolResult(
      status: ToolStatus.failed,
      card: failureCard(
        module: CardModule.habits,
        summary: '只能打今天的卡',
        reason: '习惯打卡只能记今天，过去和未来的卡都补不了（$dateArg 不是今天）。',
      ),
    );
  }

  /// 连续天数可读（中性；今天未打卡不算中断，§15.2 候选口径）。
  String streakLabel(int streak) => streak > 0 ? '连续 $streak 天' : '还没开始连续';
}

/// 打卡 / 撤销结果与今天状态的共同字段行。
List<CardField> habitStatusFields(
  Habit habit,
  List<CheckIn> checkins,
  String today,
) {
  final checked = habitHasCheckedOn(habit.toMap(), _mapsOf(checkins), today);
  final streak = habitStreak(habit.toMap(), _mapsOf(checkins), today);
  return <CardField>[
    field('今天', checked ? '已打卡' : '还没打卡'),
    field('连续', streak > 0 ? '$streak 天' : '—', numeric: true),
  ];
}

List<Map<String, dynamic>> _mapsOf(List<CheckIn> checkins) =>
    <Map<String, dynamic>>[
      for (final c in checkins)
        <String, dynamic>{
          'habitId': c.habitId,
          'dateKey': c.dateKey,
          'updatedAt': c.updatedAt,
        },
    ];

/// `habit.add` —— 新建习惯（HABIT-AC-01：直接落库 + 结果卡）。
class HabitAddTool extends _HabitTool {
  /// 构造工具。
  const HabitAddTool()
    : super(
        id: 'habit.add',
        description:
            '新建一个习惯（每日目标）。名字必填（1~30 字，单行）。直接落库，'
            '不用确认。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{
        'type': 'string',
        'description': '习惯名（1~30 字，单行）。',
      },
    },
    'required': <String>['name'],
  };

  @override
  List<String> get askableFields => <String>['name'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final name = (asString(args['name']) ?? '').trim();
    if (name.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.habits,
          summary: '想坚持什么习惯？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'name',
          question: '想坚持的习惯叫什么？',
        ),
      );
    }
    final outcome = await commands.create(name: name);
    if (!outcome.ok) return failOf(outcome.reason);
    final habit = _habitOf(outcome);
    final (checkins) = await _readCheckins(commands);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.habits,
        summary: '已加一个习惯 · ${habit.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', habit.name),
          field('目标', '每天'),
          field('创建日', habit.createdAtLocalDay),
        ],
        actions: <CardAction>[viewAction('habits', habit.id)],
        recordId: habit.id,
      ),
      data: <String, Object>{
        'module': 'habits',
        'id': habit.id,
        'checkedToday': habitHasCheckedOn(
          habit.toMap(),
          _mapsOf(checkins),
          ctx.todayIso(),
        ),
      },
    );
  }

  Future<List<CheckIn>> _readCheckins(HabitsCommands commands) async {
    final (_, checkins) = await readAll(commands);
    return checkins;
  }
}

/// `habit.check_in` —— 今日打卡（幂等；HABIT-AC-02/03）。
class HabitCheckInTool extends _HabitTool {
  /// 构造工具。
  const HabitCheckInTool()
    : super(
        id: 'habit.check_in',
        description:
            '给一个习惯打今天的卡。只能打今天，过去和未来都不能补记；'
            '同一天重复打卡会如实告诉你已经打过。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{'type': 'string', 'description': '习惯名。'},
      'id': <String, Object>{'type': 'string', 'description': '目标习惯 id。'},
      'date': <String, Object>{
        'type': 'string',
        'description': '打卡日；只能传今天（YYYY-MM-DD）。过去 / 未来会被拒绝。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['name'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final guard = guardTodayOnly(args, ctx);
    if (guard != null) return guard;
    final commands = commandsOf(ctx);
    final (habit, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (habit == null) return failOf(CommandOutcome.reasonNotFound);
    final outcome = await commands.checkIn(habit.id);
    if (!outcome.ok) return failOf(outcome.reason);
    final already = outcome.data! as Map<String, dynamic>;
    final alreadyChecked = already['alreadyChecked'] == true;
    final checkins = await _readCheckins(commands);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.habits,
        summary: alreadyChecked
            ? '「${habit.name}」今天已经打过卡了'
            : '已打卡 · ${habit.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: !alreadyChecked,
        fields: <CardField>[
          field('名称', habit.name),
          ...habitStatusFields(habit, checkins, ctx.todayIso()),
        ],
        recordId: habit.id,
        actions: <CardAction>[
          CardAction(
            id: 'undo',
            label: '撤销',
            payload: <String, Object>{'module': 'habits', 'id': habit.id},
          ),
        ],
      ),
      data: <String, Object>{
        'module': 'habits',
        'id': habit.id,
        'alreadyChecked': alreadyChecked,
      },
    );
  }

  Future<List<CheckIn>> _readCheckins(HabitsCommands commands) async {
    final (_, checkins) = await readAll(commands);
    return checkins;
  }
}

/// `habit.uncheck` —— 撤销今天的打卡（幂等；§15.2 候选口径）。
class HabitUncheckTool extends _HabitTool {
  /// 构造工具。
  const HabitUncheckTool()
    : super(
        id: 'habit.uncheck',
        description: '撤销一个习惯今天的打卡。只能撤今天的；今天还没打卡会如实说明。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{'type': 'string', 'description': '习惯名。'},
      'id': <String, Object>{'type': 'string', 'description': '目标习惯 id。'},
      'date': <String, Object>{
        'type': 'string',
        'description': '撤销日；只能传今天（YYYY-MM-DD）。过去 / 未来会被拒绝。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['name'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final guard = guardTodayOnly(args, ctx);
    if (guard != null) return guard;
    final commands = commandsOf(ctx);
    final (habit, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (habit == null) return failOf(CommandOutcome.reasonNotFound);
    final outcome = await commands.uncheckToday(habit.id);
    if (!outcome.ok) return failOf(outcome.reason);
    final wasChecked =
        (outcome.data! as Map<String, dynamic>)['wasChecked'] == true;
    final (_, checkins) = await readAll(commands);
    return ToolResult(
      status: wasChecked ? ToolStatus.ok : ToolStatus.cancelled,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.habits,
        summary: wasChecked
            ? '已撤销今天的打卡 · ${habit.name}'
            : '「${habit.name}」今天还没打过卡',
        statusLabel: statusLabelFor(
          wasChecked ? ToolStatus.ok : ToolStatus.cancelled,
        ),
        status: wasChecked ? ToolStatus.ok : ToolStatus.cancelled,
        edited: wasChecked,
        fields: <CardField>[
          field('名称', habit.name),
          ...habitStatusFields(habit, checkins, ctx.todayIso()),
        ],
        recordId: habit.id,
      ),
      data: <String, Object>{
        'module': 'habits',
        'id': habit.id,
        'wasChecked': wasChecked,
      },
    );
  }
}

/// `habit.query` —— 习惯列表（今日状态 + 连续；中性呈现）。
class HabitQueryTool extends _HabitTool {
  /// 构造工具。
  const HabitQueryTool()
    : super(
        id: 'habit.query',
        description: '查看本机的习惯列表：每个习惯今天的打卡状态与当前连续天数。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'keyword': <String, Object>{'type': 'string', 'description': '按名称关键词过滤。'},
    },
  };

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (habits, checkins) = await readAll(commands);
    final keyword = asString(args['keyword'])?.trim();
    final shown = (keyword == null || keyword.isEmpty)
        ? habits
        : habits.where((h) => h.name.contains(keyword)).toList();
    if (shown.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.habits,
          summary: '还没有习惯',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
        data: <String, Object>{'module': 'habits', 'count': 0},
      );
    }
    final maps = _mapsOf(checkins);
    final today = ctx.todayIso();
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.habits,
        summary: '共 ${shown.length} 个习惯',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        rows: <CardRow>[
          for (final habit in shown)
            CardRow(
              title: habit.name,
              value: habitHasCheckedOn(habit.toMap(), maps, today)
                  ? '今天已打卡'
                  : '今天还没打卡',
              tag: () {
                final streak = habitStreak(habit.toMap(), maps, today);
                return streak > 0 ? '连续 $streak 天' : null;
              }(),
              payload: <String, Object>{'id': habit.id},
            ),
        ],
      ),
      data: <String, Object>{'module': 'habits', 'count': shown.length},
    );
  }
}

/// `habit.stats` —— 单个习惯统计（连续天数现算；HABIT-AC-07）。
class HabitStatsTool extends _HabitTool {
  /// 构造工具。
  const HabitStatsTool()
    : super(
        id: 'habit.stats',
        description:
            '看一个习惯的统计：当前连续天数、累计打卡天数、创建日。'
            '连续数由本机现算，直接复述结果就好，不要自己推算。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{'type': 'string', 'description': '习惯名。'},
      'id': <String, Object>{'type': 'string', 'description': '目标习惯 id。'},
    },
  };

  @override
  List<String> get askableFields => <String>['name'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (habit, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (habit == null) return failOf(CommandOutcome.reasonNotFound);
    final (habits, checkins) = await readAll(commands);
    final maps = _mapsOf(checkins);
    final today = ctx.todayIso();
    final habitMap = habit.toMap();
    final streak = habitStreak(habitMap, maps, today);
    final total = checkins.where((c) => c.habitId == habit.id).length;
    // ⚠️ 月视图数据（历史日历）落数据中心页（S3）；工具只回当月已打卡日做概览。
    final monthDays = habitCheckedDaysInMonth(
      habitMap,
      maps,
      today.substring(0, 7),
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.habits,
        summary: '${habit.name} · ${streakLabel(streak)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', habit.name),
          field('连续', '$streak 天', numeric: true),
          field('累计打卡', '$total 次', numeric: true),
          field('创建日', habit.createdAtLocalDay),
          field('本月已打卡', '${monthDays.length} 天', numeric: true),
        ],
        disclosures: <CardDisclosure>[
          // 中性披露：不给评价、不用负面词（OV-4 / HABIT-AC-04）。
          const CardDisclosure(text: '连续天数按自然日现算；今天还没打卡不算中断。', tone: 'hint'),
        ],
        recordId: habit.id,
      ),
      data: <String, Object>{
        'module': 'habits',
        'id': habit.id,
        'streak': streak,
        'totalCheckins': total,
        'habitCount': habits.length,
      },
    );
  }
}

/// `habit.update` —— 改名（id / 创建日不变）。
class HabitUpdateTool extends _HabitTool {
  /// 构造工具。
  const HabitUpdateTool()
    : super(
        id: 'habit.update',
        description: '给一个习惯改名。打卡记录保持不变。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{'type': 'string', 'description': '目标习惯名。'},
      'id': <String, Object>{'type': 'string', 'description': '目标习惯 id。'},
      'newName': <String, Object>{
        'type': 'string',
        'description': '新名字（1~30 字，单行）。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['name', 'newName'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (habit, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (habit == null) return failOf(CommandOutcome.reasonNotFound);
    final newName = (asString(args['newName']) ?? '').trim();
    if (newName.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.habits,
          summary: '新名字叫什么？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: MissingFieldFollowUp(
          field: 'newName',
          question: '「${habit.name}」要改成什么名字？',
        ),
      );
    }
    final outcome = await commands.rename(habit.id, name: newName);
    if (!outcome.ok) return failOf(outcome.reason);
    final updated = _habitOf(outcome);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.habits,
        summary: '已改名 · ${habit.name} → ${updated.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[
          field('原名', habit.name),
          field('新名', updated.name),
          field('创建日', updated.createdAtLocalDay),
        ],
        actions: <CardAction>[viewAction('habits', updated.id)],
        recordId: updated.id,
      ),
      data: <String, Object>{'module': 'habits', 'id': updated.id},
    );
  }
}

/// `habit.delete` —— 删除习惯（**确认门**；范围 = 习惯 + 全部打卡，HABIT-AC-05）。
class HabitDeleteTool extends _HabitTool {
  /// 构造工具。
  const HabitDeleteTool()
    : super(
        id: 'habit.delete',
        description:
            '删除一个习惯，连同它的全部打卡记录一起删。不可撤销，'
            '必须先经用户确认。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'name': <String, Object>{'type': 'string', 'description': '目标习惯名。'},
      'id': <String, Object>{'type': 'string', 'description': '目标习惯 id。'},
    },
  };

  @override
  List<String> get askableFields => <String>['name'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (habit, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (habit == null) return failOf(CommandOutcome.reasonNotFound);
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'habit.delete:${habit.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要删掉「${habit.name}」这个习惯吗？',
        scope: '范围 = 这个习惯和它的全部打卡记录，一起删除；其他习惯不受影响。',
        irreversible: '此操作不可撤销。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.habits, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{'module': 'habits', 'id': habit.id},
      );
    }
    final outcome = await commands.delete(habit.id);
    if (!outcome.ok) return failOf(outcome.reason);
    final removed = outcome.data! as Map<String, dynamic>;
    final removedCheckins = removed['removedCheckins'] is num
        ? (removed['removedCheckins']! as num).toInt()
        : 0;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.habits,
        summary: '已删除习惯 · ${habit.name}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('名称', habit.name),
          field('连带打卡', '$removedCheckins 条', numeric: true),
        ],
      ),
      data: <String, Object>{'module': 'habits', 'id': habit.id},
    );
  }
}

// ⚠️ 命令层 outcome.data 形状：`{'habit': Habit.toMap()}`（裸 Map）。
Habit _habitOf(CommandOutcome outcome) {
  final map = outcome.data! as Map<String, dynamic>;
  final habitMap = map['habit']! as Map<String, dynamic>;
  return Habit(
    id: habitMap['id']! as String,
    name: habitMap['name']! as String,
    createdAtLocalDay: habitMap['createdAtLocalDay']! as String,
    kind: habitMap['kind'] is String ? habitMap['kind']! as String : null,
  );
}

/// 1 杯水的毫升数（P1-4 口径：**1 杯 = 250 毫升**；存储整数毫升）。
const int kWaterMlPerCup = 250;

/// 单次记水上限（毫升；5000 ml = 20 杯）。
const int kWaterSingleMaxMl = 5000;

/// 当天累计喝水上限（毫升；超限拒绝，不落库）。
const int kWaterDayMaxMl = 10000;

/// 单次运动时长上限（分钟）。
const int kExerciseSingleMaxMinutes = 600;

/// 当天累计运动时长上限（分钟；超限拒绝，不落库）。
const int kExerciseDayMaxMinutes = 1440;

/// 单次运动次数上限（次）。
const int kExerciseSingleMaxCount = 10;

/// 当天累计运动次数上限（次）。
const int kExerciseDayMaxCount = 99;

/// 毫升 → 杯数展示（1 位小数；**只展示，不另存**）。
String waterCupsLabel(int ml) =>
    '${(ml / kWaterMlPerCup).toStringAsFixed(1)} 杯';

/// `habit.water_log` —— 记一次喝水（P1-4；**复用习惯域**：内置「喝水」习惯
/// 的打卡 + 连续天数机制，不新造域；量存在打卡的 `amount` = 当天累计毫升）。
class HabitWaterLogTool extends _HabitTool {
  /// 构造工具。
  const HabitWaterLogTool()
    : super(
        id: 'habit.water_log',
        description:
            '记一次喝水（只记今天）。按杯记（1 杯 = 250 毫升）或按毫升记；'
            '同一天多次记会累加到今天。只呈现数量，不给健康结论。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'cups': <String, Object>{
        'type': 'number',
        'description': '杯数（1 杯 = 250 毫升；1~20 杯）。与 ml 二选一。',
      },
      'ml': <String, Object>{
        'type': 'number',
        'description': '毫升（10~5000 毫升）。与 cups 二选一。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['cups', 'ml'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final cups = asDouble(args['cups']);
    final mlArg = asDouble(args['ml']);
    int? ml;
    if (cups != null) {
      if (cups < 1 || cups > 20) return _rangeFail();
      ml = (cups * kWaterMlPerCup).round();
    } else if (mlArg != null) {
      if (mlArg < 10 || mlArg > kWaterSingleMaxMl) return _rangeFail();
      ml = mlArg.round();
    } else {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.habits,
          summary: '这次喝了多少水？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'cups',
          question: '这次喝了多少？说几杯或者多少毫升都行。',
        ),
      );
    }
    final commands = commandsOf(ctx);
    final (habit, readFailure) = await commands.ensureHealthHabit(
      kind: 'water',
      name: '喝水',
    );
    if (habit == null) {
      return failOf(readFailure ?? CommandOutcome.reasonReadFailed);
    }
    final (_, checkins) = await readAll(commands);
    final today = ctx.todayIso();
    final todayBefore = _todayCheckIn(habit.id, checkins, today);
    final beforeMl = todayBefore?.amount ?? 0;
    if (beforeMl + ml > kWaterDayMaxMl) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.habits,
          summary: '这条没记上',
          reason: '今天累计喝水最多记 10000 毫升，这次加上就超了。',
        ),
      );
    }
    final outcome = await commands.checkInWithAmount(habit.id, amount: ml);
    if (!outcome.ok) return failOf(outcome.reason);
    final totalMl = (outcome.data! as Map<String, dynamic>)['totalAmount'] as int;
    final (_, checkinsAfter) = await readAll(commands);
    final streak = habitStreak(
      habit.toMap(),
      _mapsOf(checkinsAfter),
      today,
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.habits,
        summary: '已记喝水 · $ml 毫升',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('这次', '$ml 毫升（${waterCupsLabel(ml)}）'),
          field('今天累计', '$totalMl 毫升（${waterCupsLabel(totalMl)}）'),
          field('连续', streak > 0 ? '$streak 天' : '—', numeric: true),
        ],
        recordId: habit.id,
      ),
      data: <String, Object>{
        'module': 'habits',
        'id': habit.id,
        'ml': ml,
        'totalMl': totalMl,
        'streak': streak,
      },
    );
  }

  ToolResult _rangeFail() => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.habits,
      summary: '这条没记上',
      reason: '一次记 1~20 杯（250~5000 毫升），超出这个范围记不了。',
    ),
  );

  CheckIn? _todayCheckIn(String habitId, List<CheckIn> checkins, String today) {
    for (final c in checkins) {
      if (c.habitId == habitId && c.dateKey == today) return c;
    }
    return null;
  }
}

/// `habit.exercise_log` —— 记一次运动（P1-4；**复用习惯域**：内置「运动」
/// 习惯的打卡 + 连续天数机制，不新造域；量存在打卡的 `amount` = 当天累计分钟、
/// `count` = 当天累计次数）。
class HabitExerciseLogTool extends _HabitTool {
  /// 构造工具。
  const HabitExerciseLogTool()
    : super(
        id: 'habit.exercise_log',
        description:
            '记一次运动（只记今天）。时长按分钟记，次数默认 1 次；'
            '同一天多次记会累加到今天。只呈现数量，不给健康结论。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'minutes': <String, Object>{
        'type': 'number',
        'description': '运动时长（分钟，1~600）。',
      },
      'count': <String, Object>{
        'type': 'number',
        'description': '运动次数（默认 1 次，1~10 次）。',
      },
    },
    'required': <String>['minutes'],
  };

  @override
  List<String> get askableFields => <String>['minutes'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final minutesArg = asDouble(args['minutes']);
    final countArg = asDouble(args['count']);
    if (minutesArg == null) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.habits,
          summary: '这次运动了多久？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'minutes',
          question: '这次运动了多少分钟？',
        ),
      );
    }
    final minutes = minutesArg.round();
    final count = countArg == null ? 1 : countArg.round();
    if (minutes < 1 ||
        minutes > kExerciseSingleMaxMinutes ||
        count < 1 ||
        count > kExerciseSingleMaxCount) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.habits,
          summary: '这条没记上',
          reason: '一次运动记 1~600 分钟、1~10 次，超出这个范围记不了。',
        ),
      );
    }
    final commands = commandsOf(ctx);
    final (habit, readFailure) = await commands.ensureHealthHabit(
      kind: 'exercise',
      name: '运动',
    );
    if (habit == null) {
      return failOf(readFailure ?? CommandOutcome.reasonReadFailed);
    }
    final (_, checkins) = await readAll(commands);
    final today = ctx.todayIso();
    final todayBefore = _todayCheckIn(habit.id, checkins, today);
    final beforeMinutes = todayBefore?.amount ?? 0;
    final beforeCount = todayBefore?.count ?? 0;
    if (beforeMinutes + minutes > kExerciseDayMaxMinutes ||
        beforeCount + count > kExerciseDayMaxCount) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.habits,
          summary: '这条没记上',
          reason: '今天累计运动最多记 1440 分钟、99 次，这次加上就超了。',
        ),
      );
    }
    final outcome = await commands.checkInWithAmount(
      habit.id,
      amount: minutes,
      count: count,
    );
    if (!outcome.ok) return failOf(outcome.reason);
    final data = outcome.data! as Map<String, dynamic>;
    final totalMinutes = data['totalAmount'] as int;
    final totalCount = data['totalCount'] as int;
    final (_, checkinsAfter) = await readAll(commands);
    final streak = habitStreak(
      habit.toMap(),
      _mapsOf(checkinsAfter),
      today,
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.habits,
        summary: '已记运动 · $minutes 分钟',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('这次', '$minutes 分钟 · $count 次'),
          field('今天累计', '$totalMinutes 分钟 · $totalCount 次'),
          field('连续', streak > 0 ? '$streak 天' : '—', numeric: true),
        ],
        recordId: habit.id,
      ),
      data: <String, Object>{
        'module': 'habits',
        'id': habit.id,
        'minutes': minutes,
        'count': count,
        'totalMinutes': totalMinutes,
        'totalCount': totalCount,
        'streak': streak,
      },
    );
  }

  CheckIn? _todayCheckIn(String habitId, List<CheckIn> checkins, String today) {
    for (final c in checkins) {
      if (c.habitId == habitId && c.dateKey == today) return c;
    }
    return null;
  }
}
