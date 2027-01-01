part of 'chat_controller.dart';

const _taskInstruction = '''
只理解一条定时任务，返回单个 JSON 对象，不执行、不确认、不给记录编号。
新增用 {"kind":"propose","action":"scheduled_task.add","fields":{"title":"交周报","repeat":"weekly","weekday":1,"time":"09:00","actionKind":"remind"}}。
repeat 只用 none（一次，onceDate 为今天、明天或 YYYY-MM-DD）、daily、weekly（weekday 整数，周一1到周日7）、monthly（dayOfMonth）、yearly（month 和 dayOfMonth）。time 必须是 HH:mm，不猜上下半天。
actionKind 只用 remind、create_todo 或 create_schedule。建待办和日程须给 actionTitle。提醒正文或日程备注用 actionBody。待办到期 actionDueDate 用今天、明天、后天或大后天，按执行日算。日程可给 actionLocation，只能从触发时刻开始持续30分钟。
查询用 scheduled_task.query，可给 keyword，试运行加 dryRun:true。暂停、恢复、马上执行一次分别用 scheduled_task.pause、scheduled_task.resume、scheduled_task.run，fields 只给完整任务名 title，指刚才那条时给空对象。试运行禁止用 run。
补答或改口只给变化，如 {"kind":"patch","changes":{"time":"10:00"}}。歧义用 kind=clarify，保留 action 和 fields，另给 missing 为待补字段名。否定、假设、咨询用 {"kind":"none"}。金额或条件触发、保证准时、删除、多个动作及无法完整表达的要求用 {"kind":"unsupported"}。''';

const _taskQuestions = {
  'title': '请说出定时任务的完整名称。',
  'repeat': '只执行一次，还是每天、每周、每月或每年执行？',
  'time': '请补充执行时刻，例如上午九点。',
  'weekday': '每周几执行？',
  'month': '每年的几月执行？',
  'dayOfMonth': '几号执行？',
  'onceDate': '只执行一次的任务在哪天执行？',
  'actionKind': '到点发提醒、建待办还是建日程？',
  'actionTitle': '到点要创建的事项叫什么？',
  'actionBody': '请补充提醒正文或日程备注。',
  'actionDueDate': '待办在执行当天还是之后几天到期？',
  'actionLocation': '请补充日程地点。',
  'keyword': '要查哪个定时任务？',
  'dryRun': '只预览下一次执行吗？',
};
const _repeatFields = <String, Set<String>>{
  'none': {'onceDate'},
  'daily': {},
  'weekly': {'weekday'},
  'monthly': {'dayOfMonth'},
  'yearly': {'month', 'dayOfMonth'},
};

_Choice _taskChoice(ScheduledTaskRecord task) =>
    _Choice(task.id, task.title, task.toMap(), task: task);
String _taskLabel(ScheduledTaskRecord t) =>
    '${t.title} · ${scheduledTaskTriggerLabel(t.trigger)} · ${scheduledTaskActionLabel(t)} · ${t.isPaused ? "已暂停" : "生效中"}';

class _TaskDraft implements ActionDraft {
  const _TaskDraft(
    this.action,
    this.fields,
    this.anchor,
    this.missing, [
    this.target,
  ]);
  @override
  final String action;
  @override
  final Map<String, Object> fields;
  @override
  final DateTime anchor;
  @override
  final String? missing;
  final _Choice? target;
  _TaskDraft bind(_Choice choice) =>
      _TaskDraft(action, fields, anchor, missing, choice);

  static _TaskDraft decode(
    Map<String, dynamic> result,
    DateTime now,
    _Draft? prior,
  ) {
    final prev = prior?.draft as _TaskDraft?;
    final c = DraftChange.read(result, prev, _taskQuestions);
    if (!ActionScope.task.actions.contains(c.action)) {
      throw const FormatException();
    }
    final f = <String, Object>{if (c.patch) ...prev!.fields};
    if (f.containsKey('repeat') &&
        c.values.containsKey('repeat') &&
        c.values['repeat'] != f['repeat']) {
      f.removeWhere(
        (key, _) => _repeatFields.values.any((keys) => keys.contains(key)),
      );
    }
    if (f.containsKey('actionKind') &&
        c.values.containsKey('actionKind') &&
        c.values['actionKind'] != f['actionKind']) {
      f.removeWhere((key, _) => key.startsWith('action'));
    }
    f.addAll(c.values);
    final keys = switch (c.action) {
      'scheduled_task.add' => {
        'title',
        'repeat',
        'time',
        'actionKind',
        'actionTitle',
        if (!f.containsKey('repeat'))
          ..._repeatFields.values.expand((v) => v)
        else
          ...?_repeatFields[f['repeat']],
        if (f['actionKind'] == null || f['actionKind'] == 'create_todo')
          'actionDueDate',
        if (f['actionKind'] == null || f['actionKind'] == 'create_schedule')
          'actionLocation',
        if (f['actionKind'] != 'create_todo') 'actionBody',
      },
      'scheduled_task.query' => {'keyword', 'dryRun'},
      _ => {'title'},
    };
    if (c.missing != null && !keys.contains(c.missing)) {
      throw const FormatException();
    }
    for (final MapEntry(:key, :value) in f.entries) {
      if (!keys.contains(key) ||
          switch (key) {
            'month' || 'dayOfMonth' || 'weekday' => value is! int,
            'dryRun' => value is! bool,
            _ => value is! String,
          }) {
        throw const FormatException();
      }
    }
    final inherit =
        prior?.saved == true &&
        !f.containsKey('title') &&
        !c.action.endsWith('.add') &&
        !c.action.endsWith('.query');
    return _TaskDraft(
      c.action,
      Map.unmodifiable(f),
      c.patch ? prev!.anchor : now,
      c.missing,
      inherit || c.patch && !c.values.containsKey('title')
          ? prev?.target
          : null,
    );
  }

  @override
  DraftPlan check(DateTime now) {
    if (missing != null) return ask(_taskQuestions[missing]!);
    final args = Map.of(fields);
    if (action == 'scheduled_task.add') {
      for (final key in ['title', 'repeat', 'time', 'actionKind']) {
        if (!args.containsKey(key)) return ask(_taskQuestions[key]!);
      }
      final repeat = args['repeat'];
      if (!scheduledTaskRepeats.contains(repeat) ||
          !scheduledTaskActionKinds.contains(args['actionKind'])) {
        return ask('仅支持按时间发提醒、建待办或建日程。');
      }
      if (scheduledTaskNormalizeTime(args['time']) == null) {
        return ask(_taskQuestions['time']!);
      }
      if (repeat == 'none') {
        final date = draftDate(args['onceDate'] ?? '今天', anchor);
        if (date == null) return ask(_taskQuestions['onceDate']!);
        args['onceDate'] = date;
      } else {
        for (final key in _repeatFields[repeat]!) {
          if (!args.containsKey(key)) return ask(_taskQuestions[key]!);
        }
      }
      if (args['actionKind'] != 'remind' && !args.containsKey('actionTitle')) {
        return ask(_taskQuestions['actionTitle']!);
      }
      if (args.containsKey('actionDueDate') &&
          !const {'今天', '明天', '后天', '大后天'}.contains(args['actionDueDate'])) {
        return ask(_taskQuestions['actionDueDate']!);
      }
      if (repeat == 'none' &&
          args['actionDueDate'] != null &&
          args['onceDate'] != todayIso(anchor)) {
        return ask('未来单次任务的待办暂不支持指定相对到期日，请在定时任务中心核对。');
      }
    } else if (action != 'scheduled_task.query') {
      if (target == null) return ask(_taskQuestions['title']!);
      args
        ..clear()
        ..['id'] = target!.id;
    }
    return (args: args, question: null, remindAt: null);
  }
}

extension _TaskActions on ChatController {
  void _taskPreview(
    ChatEntry entry,
    _TaskDraft draft,
    Map<String, Object> args,
    String verb,
    int generation,
  ) {
    final target = draft.target!;
    final original = _Focus(_Kind.task, term: target.id, items: [target]);
    final pool = _submittedPools[entry.id]!;
    bool active() =>
        !_turnCancelled(entry.id, generation: generation) &&
        pool.sameTargets(_deviceRef.read(modelPoolProvider), [
          pool.actionCapability,
        ]);
    final timing = modelCalls.timing(entry.id);
    timing?.mark(TurnStage.card);
    final answer = LocalAnswer('待确认 · $verb定时任务\n${_taskLabel(target.task!)}', {
      '确认执行': () async {
        timing?.mark(TurnStage.confirm);
        final user = _deviceHistory
            .lastWhere((e) => e.role == ChatRole.user)
            .id;
        final now = _deviceRef.read(briefingClockProvider)();
        if (!active() ||
            todayIso(now) != todayIso(draft.anchor) ||
            now.timeZoneOffset != draft.anchor.timeZoneOffset ||
            !await _unchanged(original) ||
            !active()) {
          return const LocalAnswer('任务、日期或授权已变化，请重新核对。');
        }
        final status = await _deviceExecute(
          entry,
          draft.action,
          args,
          active,
          expectedRecord: target,
        );
        final catchUp =
            status == ToolStatus.confirmPending &&
            draft.action == 'scheduled_task.resume';
        if (!active() || status != ToolStatus.ok && !catchUp) {
          return const LocalAnswer('请核对结果卡，未自动重试。');
        }
        timing?.mark(TurnStage.saved);
        final pending = catchUp ? _latestPending()?.confirmationId : null;
        try {
          final current = (await _choices(original)).single;
          if (!active()) {
            if (pending != null) _cancelConfirmation(pending);
            return const LocalAnswer('请核对执行结果。');
          }
          final focus = original.select([current], saved: true);
          if (pending != null) _businessGuards[pending] = focus;
          _draft = _Draft(
            _deviceHistory.last.id,
            user,
            draft: draft.bind(current),
            saved: true,
            focus: focus,
            pendingId: pending,
          );
        } on Object {
          if (pending != null) _cancelConfirmation(pending);
          return const LocalAnswer('已执行，未能重新读取任务。请在定时任务中心核对。');
        }
        return LocalAnswer(catchUp ? '已恢复，补跑需要另外确认。' : '操作完成，请核对结果卡。');
      },
      '取消': () async => const LocalAnswer('已取消，未执行。'),
    });
    _displayLocal(answer, proposal: true);
    _draft = _Draft(
      _deviceHistory.last.id,
      entry.id,
      draft: draft,
      rows: [(draft.action, args, verb)],
    );
  }

  Future<void> _taskPlan(
    ChatEntry entry,
    _TaskDraft draft,
    bool Function() active,
    int generation,
    _Choice? selected,
  ) async {
    void askUser(String question, [List<_Choice>? choices]) {
      _appendAgentReply(question, private: true);
      _draft = _Draft(
        _deviceHistory.last.id,
        entry.id,
        draft: draft,
        candidates: choices,
      );
    }

    final tool = draft.action;
    final adding = tool == 'scheduled_task.add';
    final query = tool == 'scheduled_task.query';
    if (!adding && !query && draft.missing == null) {
      final target = selected ?? draft.target;
      final title = draft.fields['title'];
      if (target == null && title == null) {
        return askUser(_taskQuestions['title']!);
      }
      final commands = _deviceRef
          .read(toolServicesProvider)
          .scheduledTaskCommands!;
      final read = await commands.list();
      if (!active()) return;
      if (!read.ok) return askUser('定时任务读取失败，未执行。请稍后再试。');
      final hits = read.tasks
          .where(
            (t) =>
                !t.id.startsWith('follow-') &&
                t.isActionSupported &&
                !commands.isOnceTerminal(t) &&
                (target == null
                    ? t.title == title
                    : sameRaw(t.toMap(), target.task!.toMap())),
          )
          .take(11)
          .toList();
      if (hits.isEmpty) return askUser('找不到有效任务或任务已变化，请重新核对。');
      if (hits.length > 1) {
        final labels = hits.map(_taskLabel).toList();
        if (hits.length > 10 || labels.toSet().length != hits.length) {
          _appendAgentReply('同名任务太多或无法区分，请到定时任务中心核对。', private: true);
          return;
        }
        return askUser(
          '请按序号选择定时任务。\n${labels.indexed.map((e) => "${e.$1 + 1}. ${e.$2}").join("\n")}',
          hits.map(_taskChoice).toList(),
        );
      }
      draft = draft.bind(_taskChoice(hits.single));
    }
    final plan = draft.check(_deviceRef.read(briefingClockProvider)());
    if (plan.question case final question?) return askUser(question);
    final spec = _deviceRef.read(toolRegistryProvider).byId(tool);
    if (spec == null ||
        !validateAgainstSchema(spec.jsonSchema, plan.args).isValid) {
      throw const FormatException();
    }
    if (!adding && !query) {
      final verb = switch (tool) {
        'scheduled_task.pause' => '暂停',
        'scheduled_task.resume' => '恢复（有错过时另行确认补跑）',
        _ => '立即执行一次（会实际执行）',
      };
      _taskPreview(entry, draft, plan.args, verb, generation);
      return;
    }
    final status = await _deviceExecute(entry, tool, plan.args, active);
    if (!active()) return;
    final pending = _latestPending();
    if (adding &&
        status == ToolStatus.confirmPending &&
        pending?.messageId == entry.id) {
      final key = pending!.confirmationId;
      final guard = _Focus(_Kind.task, term: draft.fields['title'] as String);
      _businessGuards[key] = guard;
      _reminderGuards[key] = draft;
      _draft = _Draft(
        _deviceHistory.last.id,
        entry.id,
        draft: draft,
        focus: guard,
        pendingId: key,
      );
    } else if (query || status != ToolStatus.ok) {
      _draft = _Draft(_deviceHistory.last.id, entry.id, draft: draft);
    }
  }
}
