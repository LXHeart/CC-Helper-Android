// ============================================================================
// agent/tools/sleep_tools.dart —— 睡眠工具族（P1-4 健康三件套 · 睡眠域）
// ----------------------------------------------------------------------------
// 依据：审阅报告 P1-4（睡眠：手动记录起止 + 时长统计；复用体重趋势图模式；
// 只呈现事实与趋势，不给健康结论）
//
//
// · 一条记录 = 一晚睡眠：`date` = **起床日期**，`bedtime` / `wakeTime` 为
// `HH:mm`（24 小时制）；时长 = 跨午夜换算（起床 ≤ 入睡 → 起床 +24h）；
// · 合法时长 **30 分钟 ~ 16 小时**（含端点；超出 → 拒绝，不静默收敛）；
// · 日期校验同体重：真实日历日、**禁止未来**；备注 ≤ 50 字；
// · 同日多条**直接新增**不询问覆盖；「昨晚睡眠」取起床日期 = 今天的最新一条；
// · 统计**只呈现中性数据**（条数 / 总时长 / 平均时长 / 区间变化），
// **不给健康结论**（无「睡得好不好」「该早睡」类文案）；
// · 校验走 core_logic/sleep 纯函数（与表单 / 仓储同源）。
// ============================================================================

import '../../core_logic/sleep/sleep.dart' as sleep_fn;
import '../card_helpers.dart';
import '../tool_executor.dart' show originArgsOf;
import '../data_repositories.dart';
import '../date_utils.dart';
import '../domain_models.dart';
import '../json_utils.dart';
import '../sleep_summary.dart';
import '../tool_registry.dart';

/// 睡眠工具族。
class SleepTools {
  /// 构造工具族（无状态）。
  const SleepTools();

  /// 全部睡眠工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    SleepAddTool(),
    SleepQueryTool(),
    SleepUpdateTool(),
    SleepDeleteTool(),
    SleepStatsTool(),
  ];
}

/// 睡眠工具基类（共用目标定位 + 仓储取用）。
abstract class _SleepTool extends ToolSpec {
  /// 构造工具。
  const _SleepTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
  }) : super(module: CardModule.sleep);

  /// 取睡眠仓储（未接 → 如实失败，不伪装空库）。
  SleepRepository sleepOf(ToolContext ctx) {
    final sleep = ctx.requireServices().sleep;
    if (sleep == null) {
      throw const ToolReadException('睡眠存储还没接上，这条操作暂时用不了。');
    }
    return sleep;
  }

  /// 定位目标记录：0 → 失败；1 → 返回；多个 → 多候选卡。
  Future<(SleepEntry?, ToolResult?)> resolveTarget(
    SleepRepository repo,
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
              title:
                  '${sleep_fn.sleepFormatDuration(entry.minutes)}'
                  '（${entry.bedtime}–${entry.wakeTime}）',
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
            module: CardModule.sleep,
            summary: '这一天有 ${sameDay.length} 条睡眠记录',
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
      module: CardModule.sleep,
      summary: '没找到要找的那条睡眠记录',
      reason: '没找到「$what」相关的记录，说个日期再试一次。',
    ),
  );

  /// 缺目标。
  ToolResult _needTarget() => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.sleep,
      summary: '要处理哪一条睡眠记录？',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: const MissingFieldFollowUp(
      field: 'target',
      question: '要处理哪一条睡眠记录？说一下日期就行。',
    ),
  );

  /// 时刻 / 时长 / 日期 / 备注校验失败 → 失败卡（原因码 → 可读文案）。
  ToolResult invalidOf(String code) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.sleep,
      summary: '这条没记上',
      reason: _sleepReason(code),
    ),
  );

  /// 睡眠错误码 → 可读原因（与仓储层 [_sleepError] 同文案）。
  String _sleepReason(String code) {
    switch (code) {
      case 'E_SLEEP_TIME':
        return '时刻写法不对，要 HH:mm 这样的 24 小时制时刻。';
      case 'E_SLEEP_DURATION':
        return '睡眠时长要在 30 分钟到 16 小时之间。';
      case 'E_SLEEP_DATE':
        return '日期写法不对，要 YYYY-MM-DD 这样的真实日期。';
      case 'E_SLEEP_FUTURE':
        return '不能记录未来的睡眠，这条没有记上。';
      case 'E_SLEEP_NOTE':
        return '备注太长了，最多 50 个字。';
      default:
        return '这条睡眠记录没通过校验。';
    }
  }
}

/// `sleep.add` —— 记一晚睡眠。
class SleepAddTool extends _SleepTool {
  /// 构造工具。
  const SleepAddTool()
    : super(
        id: 'sleep.add',
        description:
            '记一晚睡眠。入睡时刻和起床时刻必填（HH:mm，24 小时制）；'
            '日期是起床那天，默认今天，不接受未来日期。只记时长，不给健康结论。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'bedtime': <String, Object>{
        'type': 'string',
        'description': '入睡时刻 HH:mm（如 23:30）。',
      },
      'wakeTime': <String, Object>{
        'type': 'string',
        'description': '起床时刻 HH:mm（如 07:00）。',
      },
      'date': <String, Object>{
        'type': 'string',
        'description': '起床日期 YYYY-MM-DD，默认今天。',
      },
      'note': <String, Object>{'type': 'string', 'description': '备注。'},
    },
    'required': <String>['bedtime', 'wakeTime'],
  };

  @override
  List<String> get askableFields => <String>['bedtime', 'wakeTime'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final repo = sleepOf(ctx);
    final bedtime = asString(args['bedtime']);
    final wakeTime = asString(args['wakeTime']);
    if (bedtime == null ||
        bedtime.isEmpty ||
        wakeTime == null ||
        wakeTime.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.sleep,
          summary: '还差入睡和起床的时刻',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'bedtime',
          question: '几点睡、几点起？比如 23:30 睡、07:00 起。',
        ),
      );
    }
    final made = sleep_fn.sleepMakeRecord(<String, dynamic>{
      'bedtime': bedtime,
      'wakeTime': wakeTime,
      'date': _dateKeyOf(args, ctx),
      'today': ctx.todayIso(),
      'note': asString(args['note']),
      'source': switch (ctx.source) {
        RecordSource.voice => 'voice',
        RecordSource.chat => 'chat',
        RecordSource.device => 'health_connect',
        RecordSource.manual => 'manual',
      },
      'createdAt': ctx.clock().millisecondsSinceEpoch,
    });
    if (made['ok'] != true) return invalidOf(made['code'] as String);
    final record = made['record'] as Map<String, dynamic>;
    final entry = await repo.add(
      SleepEntry(
        id: '',
        dateKey: record['date'] as String,
        bedtime: record['bedtime'] as String,
        wakeTime: record['wakeTime'] as String,
        minutes: record['minutes'] as int,
        note: record['note'] as String,
        source: ctx.source,
        createdAt: record['createdAt'] as int,
      ),
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.sleep,
        summary: '已记一晚睡眠 · ${sleep_fn.sleepFormatDuration(entry.minutes)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('时长', sleep_fn.sleepFormatDuration(entry.minutes)),
          field('时间', '${entry.bedtime}–${entry.wakeTime}'),
          field('日期', entry.dateKey),
          if (entry.note.isNotEmpty) field('备注', entry.note),
        ],
        actions: <CardAction>[
          viewAction('sleep', entry.id),
          editAction('sleep', entry.id),
          deleteAction('sleep', entry.id),
        ],
      ),
      data: <String, Object>{
        'module': 'sleep',
        'id': entry.id,
        'minutes': entry.minutes,
        'date': entry.dateKey,
      },
    );
  }

  /// 日期参数 → 起床日期（默认今天；非法 / 未来 → 由纯函数校验拒绝）。
  String _dateKeyOf(Map<String, Object> args, ToolContext ctx) {
    final dateArg = asString(args['date']);
    if (dateArg == null || dateArg.isEmpty) return ctx.todayIso();
    final parsed = parseIsoDate(dateArg);
    if (parsed == null) return dateArg;
    return formatIsoDate(parsed);
  }

  @override
  String businessKey(Map<String, Object> args) {
    return fingerprint(<String, Object?>{
      'date': asString(args['date']) ?? '',
      'bedtime': asString(args['bedtime']) ?? '',
      'wakeTime': asString(args['wakeTime']) ?? '',
    });
  }

  @override
  bool isSameBusiness(Map<String, Object> a, Map<String, Object> b) =>
      businessKey(a) == businessKey(b);
}

/// `sleep.query` —— 查询记录。
class SleepQueryTool extends _SleepTool {
  /// 构造工具。
  const SleepQueryTool()
    : super(
        id: 'sleep.query',
        description: '查睡眠记录。最新一晚 / 某一天 / 一段时间都可以。',
        jsonSchema: _schema,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'date': <String, Object>{
        'type': 'string',
        'description': '某一天 YYYY-MM-DD（起床日期）。',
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
    final repo = sleepOf(ctx);
    final date = asString(args['date']);
    final fromDate = asString(args['fromDate']);
    final toDate = asString(args['toDate']);
    final records = await repo.list(
      dateKey: date,
      fromDate: fromDate,
      toDate: toDate,
    );
    if (records.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.sleep,
          summary: '这段时间没有睡眠记录',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
      );
    }
    final latest = records.first;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.sleep,
        summary: '找到 ${records.length} 条睡眠记录',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('最新', sleep_fn.sleepFormatDuration(latest.minutes)),
          field('时间', '${latest.bedtime}–${latest.wakeTime}'),
          field('日期', latest.dateKey),
        ],
        rows: records
            .map(
              (entry) => CardRow(
                title:
                    '${sleep_fn.sleepFormatDuration(entry.minutes)}'
                    '（${entry.bedtime}–${entry.wakeTime}）',
                tag: entry.dateKey,
                value: entry.note.isEmpty ? '无备注' : entry.note,
                payload: <String, Object>{'id': entry.id},
              ),
            )
            .toList(),
      ),
      data: <String, Object>{
        'module': 'sleep',
        'count': records.length,
        'minutes': latest.minutes,
        'date': latest.dateKey,
      },
    );
  }
}

/// `sleep.update` —— 修改记录。
class SleepUpdateTool extends _SleepTool {
  /// 构造工具。
  const SleepUpdateTool()
    : super(
        id: 'sleep.update',
        description: '修改一条睡眠记录（入睡 / 起床时刻 / 日期 / 备注）。',
        jsonSchema: _schema,
        isWrite: true,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标记录 id。'},
      'date': <String, Object>{
        'type': 'string',
        'description': '目标日期 YYYY-MM-DD（起床日期）。',
      },
      'bedtime': <String, Object>{
        'type': 'string',
        'description': '新入睡时刻 HH:mm。',
      },
      'wakeTime': <String, Object>{
        'type': 'string',
        'description': '新起床时刻 HH:mm。',
      },
      'note': <String, Object>{'type': 'string', 'description': '新备注。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final repo = sleepOf(ctx);
    final (record, cardResult) = await resolveTarget(repo, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.sleep,
          summary: '没找到要改的那条睡眠记录',
          reason: '没找到要改的记录。',
        ),
      );
    }
    final changes = <String, dynamic>{};
    final bedtime = asString(args['bedtime']);
    if (bedtime != null && bedtime.isNotEmpty) changes['bedtime'] = bedtime;
    final wakeTime = asString(args['wakeTime']);
    if (wakeTime != null && wakeTime.isNotEmpty) changes['wakeTime'] = wakeTime;
    final dateArg = asString(args['date']);
    if (dateArg != null && dateArg.isNotEmpty) {
      final parsed = parseIsoDate(dateArg);
      if (parsed == null) return invalidOf('E_SLEEP_DATE');
      changes['date'] = formatIsoDate(parsed);
    }
    final noteArg = asString(args['note']);
    if (noteArg != null) changes['note'] = noteArg.trim();
    final edited = sleep_fn.sleepEditRecord(<String, dynamic>{
      'id': record.id,
      'date': record.dateKey,
      'bedtime': record.bedtime,
      'wakeTime': record.wakeTime,
      'minutes': record.minutes,
      'note': record.note,
      'source': record.source == RecordSource.device ? 'health_connect' : record.source.name,
      if (record.deviceTiming != null) 'deviceTiming': record.deviceTiming!.toMap(),
      'edited': record.edited,
      'createdAt': record.createdAt,
    }, changes.isEmpty ? null : changes);
    if (edited['ok'] != true) return invalidOf(edited['code'] as String);
    final out = edited['record'] as Map<String, dynamic>;
    final dateCheck = sleep_fn.sleepValidateDate(out['date'], ctx.todayIso());
    if (dateCheck['ok'] != true) {
      return invalidOf(dateCheck['code'] as String);
    }
    final saved = await repo.update(
      record.copyWith(
        dateKey: out['date'] as String,
        bedtime: out['bedtime'] as String,
        wakeTime: out['wakeTime'] as String,
        minutes: out['minutes'] as int,
        note: out['note'] as String,
        edited: true,
      ),
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.sleep,
        summary: '已修改 · ${sleep_fn.sleepFormatDuration(saved.minutes)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[
          numberField('时长', sleep_fn.sleepFormatDuration(saved.minutes)),
          field('时间', '${saved.bedtime}–${saved.wakeTime}'),
          field('日期', saved.dateKey),
          if (saved.note.isNotEmpty) field('备注', saved.note),
        ],
        actions: <CardAction>[
          viewAction('sleep', saved.id),
          editAction('sleep', saved.id),
          deleteAction('sleep', saved.id),
        ],
      ),
      data: <String, Object>{'module': 'sleep', 'id': saved.id},
    );
  }
}

/// `sleep.delete` —— 删除记录（**确认门**；无回收站、不可撤销）。
class SleepDeleteTool extends _SleepTool {
  /// 构造工具。
  const SleepDeleteTool()
    : super(
        id: 'sleep.delete',
        description: '删除一条睡眠记录。必须先经用户确认。',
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
        'description': '目标日期 YYYY-MM-DD（起床日期）。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final repo = sleepOf(ctx);
    final (record, cardResult) = await resolveTarget(repo, args);
    if (cardResult != null) return cardResult;
    if (record == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.sleep,
          summary: '没找到要删的那条睡眠记录',
          reason: '没找到要删的记录。',
        ),
      );
    }
    final device = record.source == RecordSource.device;
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'sleep.delete:${record.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question:
            '要删掉 ${record.dateKey} 的睡眠记录'
            '（${sleep_fn.sleepFormatDuration(record.minutes)}）吗？',
        scope: device
            ? '仅在本机隐藏这条记录，之后同步会跳过它。Health Connect 和来源应用中的记录不变。'
            : '删除后这条记录不再出现在统计和趋势里，其他记录不受影响。',
        irreversible: '底部提示消失后不可撤销。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.sleep, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{'module': 'sleep', 'id': record.id},
      );
    }
    if (!await repo.remove(record.id)) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.sleep,
          summary: '未能删除这条睡眠记录',
          reason: '请刷新记录后重试。',
        ),
      );
    }
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.sleep,
        summary: device
            ? '已在本机隐藏这条睡眠记录，之后同步将跳过它。'
            : '已删除一条睡眠记录 · ${sleep_fn.sleepFormatDuration(record.minutes)}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          numberField('时长', sleep_fn.sleepFormatDuration(record.minutes)),
          field('日期', record.dateKey),
        ],
      ),
      data: <String, Object>{'module': 'sleep', 'id': record.id},
    );
  }
}

/// `sleep.stats` —— 趋势统计（**只呈现中性数据**）。
class SleepStatsTool extends _SleepTool {
  /// 构造工具。
  const SleepStatsTool()
    : super(
        id: 'sleep.stats',
        description:
            '睡眠趋势统计：最新一晚的时长、区间平均时长、区间变化、记录次数。'
            '只呈现事实，不给健康结论。',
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
    final repo = sleepOf(ctx);
    final window = asString(args['window']) ?? '30';
    final today = ctx.clock();
    final days = window == 'all' ? null : (int.tryParse(window) ?? 30);
    final allRecords = sleepSummaryEntries(await repo.list());
    if (allRecords.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.sleep,
          summary: '这段时间没有睡眠记录',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
      );
    }
    final rows = <Map<String, dynamic>>[
      for (var i = 0; i < allRecords.length; i++)
        <String, dynamic>{
          'id': allRecords[i].id,
          'date': allRecords[i].dateKey,
          'bedtime': allRecords[i].bedtime,
          'wakeTime': allRecords[i].wakeTime,
          'minutes': allRecords[i].minutes,
          'createdAt': allRecords.length - i,
        },
    ];
    final todayKey = formatIsoDate(today);
    final stats = sleep_fn.sleepRangeStats(rows, days, todayKey);
    final latest = allRecords.first;
    final fields = <CardField>[
      numberField('最新', sleep_fn.sleepFormatDuration(latest.minutes)),
      field('时间', '${latest.bedtime}–${latest.wakeTime}'),
      field('日期', latest.dateKey),
      if (stats != null)
        numberField(
          '平均时长',
          sleep_fn.sleepFormatDuration(stats['avgMinutes'] as int?),
        ),
      if (stats != null && stats['changeMinutes'] != null)
        numberField(
          '区间变化',
          sleep_fn.sleepFormatChange(stats['changeMinutes'] as int?),
        ),
      if (stats != null) numberField('记录次数', '${stats['count']}'),
    ];
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.sleep,
        summary: '睡眠趋势（$window）',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: fields,
      ),
      data: <String, Object>{
        'module': 'sleep',
        'window': window,
        'count': stats == null ? 0 : (stats['count'] as int),
        'minutes': latest.minutes,
        if (stats != null) 'avgMinutes': stats['avgMinutes'] as int,
      },
    );
  }
}
