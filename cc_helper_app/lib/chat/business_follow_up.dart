part of 'chat_controller.dart';

enum _Kind {
  expense,
  schedule,
  notes,
  expiry,
  weight,
  sleep,
  water,
  task,
  subscription,
  clarify,
}

class _Choice {
  _Choice(
    this.id,
    this.label,
    Object value, {
    this.event,
    this.minutes,
    this.mixed = false,
  }) : version = jsonEncode(value);
  final String id, label, version;
  final ScheduleEvent? event;
  final int? minutes;
  final bool mixed;
}

// 只活在相邻的本机消息中。候选顺序固定，重新读取时只按身份比较。
class _Focus {
  const _Focus(
    this.kind, {
    this.term = '',
    this.action = '',
    this.items = const [],
    this.saved = false,
  });
  final _Kind kind;
  final String term, action;
  final List<_Choice> items;
  final bool saved;
  _Focus select(List<_Choice> rows, {String? intent, bool saved = false}) =>
      _Focus(
        kind,
        term: term,
        action: intent ?? action,
        items: rows,
        saved: saved,
      );
}

const _week = '一二三四五六日';
final _move = RegExp(r'^(?:挪|移|改)(?:到|至|成|为)周([一二三四五六日])$');
final _appendNote = RegExp(r'^(?:再)?(?:补一句|追加一句|追加)[：: ]*(.+)$');
final _ordinal = RegExp(r'^第([一二三四五六七八九十]|10|[1-9])(?:个|条|盒|场|笔)[，, ]*');
const _compare = '比较';

_Focus? _businessIntent(String words, _Draft? draft) {
  final prior = draft?.focus;
  final t = words
      .trim()
      .replaceFirst(RegExp(r'[。？?！!]+$'), '')
      .replaceFirst(RegExp(r'^(?:请)?帮我'), '');
  final expense = RegExp(
    r'^(?:本月|这个?月)(餐饮|交通|日用|购物|医疗|娱乐|学习|居家|通信|人情|其他支出)(?:支出|花了|花费)?(?:多少钱|多少|是多少)?$',
  ).firstMatch(t);
  if (expense != null) return _Focus(_Kind.expense, term: expense[1]!);
  if (prior?.kind == _Kind.expense) {
    if (RegExp(r'^(?:跟|和|比|对比)上个?月(?:比|相比|多多少|少多少)?呢?$').hasMatch(t)) {
      return prior!.select([], intent: _compare);
    }
    final only = RegExp(r'^只看(交通|餐饮|日用|购物|医疗|娱乐|学习|居家|通信|人情|其他支出)$')
        .firstMatch(t);
    if (only != null) {
      return _Focus(_Kind.expense, term: only[1]!, action: prior!.action);
    }
    if (t.contains('预算') || RegExp(r'^再[多少]').hasMatch(t)) {
      return const _Focus(
        _Kind.clarify,
        term: '只支持周期总预算。请明确是上月总支出、原总预算还是指定金额，尚未修改。',
      );
    }
  }
  final meeting = RegExp(
    r'^(?:查一下|查看|查|看看|把)?下周(?:日程里的|的)?(组会|周会|例会)([挪移改][到至成为]周[一二三四五六日])?$',
  ).firstMatch(t);
  if (meeting != null) {
    return _Focus(_Kind.schedule, term: meeting[1]!, action: meeting[2] ?? '');
  }
  final note = RegExp(r'^(?:查找笔记|找笔记|搜索笔记|搜笔记)[：: ]*(.{1,40})$').firstMatch(t);
  final object = RegExp(r'^找(充电器|钥匙|耳机|钱包|眼镜|证件)$').firstMatch(t);
  if (note != null || object != null) {
    return _Focus(_Kind.notes, term: note?[1] ?? object![1]!);
  }
  final item = RegExp(
    r'^(?:看看|查一下|查)?(?:快要?到期|快要?过期|即将到期|临期)的([一-龥a-zA-Z0-9]{1,20})$',
  ).firstMatch(t);
  if (item != null) return _Focus(_Kind.expiry, term: item[1]!);
  final sub = RegExp(r'^(暂停|恢复)([一-龥a-zA-Z0-9]{1,30})订阅$').firstMatch(t);
  if (sub != null) {
    return _Focus(_Kind.subscription, term: sub[2]!, action: sub[1]!);
  }
  if (RegExp(
    r'^(?:删掉?|删除)上个?月(?:体重(?:记录)?里?)?最高的?那条(?:体重记录)?$|^把上个?月体重(?:记录)?里?最高的?那条删掉$',
  ).hasMatch(t)) {
    if (!t.contains('体重') && draft != null && prior?.kind != _Kind.weight) {
      return const _Focus(_Kind.clarify, term: '要删除的是体重还是其他记录？请明确对象，没有修改。');
    }
    return const _Focus(_Kind.weight, action: '删除');
  }
  if (RegExp(r'^上周(?:最晚哪天睡|哪天睡得?最晚|最晚入睡的是哪天)$').hasMatch(t)) {
    return const _Focus(_Kind.sleep);
  }
  final water = RegExp(r'^(?:今天)?喝(?:了)?水 *([0-9]{1,5}) *(?:毫升|ml)$')
      .firstMatch(t);
  if (water != null) return _Focus(_Kind.water, term: water[1]!);
  if (prior?.kind == _Kind.water) {
    final correction = RegExp(
      r'^(?:算了[，, ]*)?改[成为到] *([0-9]{1,5}) *(?:毫升|ml)?$',
    ).firstMatch(t);
    if (correction != null) {
      return _Focus(_Kind.water, term: correction[1]!, saved: prior!.saved);
    }
  }
  final task = RegExp(
    r'^每周([一二三四五六日天])((?:上午|下午|早上|晚上)?(?:[0-9]{1,2}:[0-9]{2}|[一二两三四五六七八九十0-9]{1,2}点半?))?提醒我?([^，。；,！？?]*)$',
  ).firstMatch(t);
  if (task != null) {
    if (task[2] == null || task[3]!.trim().isEmpty) {
      return const _Focus(_Kind.clarify, term: '请补充每周提醒的时刻和事项，例如每周一上午九点提醒我开会。');
    }
    return _Focus(_Kind.task, term: task[3]!, action: '${task[1]}${task[2]}');
  }
  if (RegExp(r'(超过|达到|满) *[0-9一二三四五六七八九十百千]+元?.*(提醒|触发)').hasMatch(t)) {
    return const _Focus(_Kind.clarify, term: '定时任务支持按时间执行，暂不支持按金额触发。');
  }
  final index = _ordinal.firstMatch(t);
  final rest = t.replaceFirst(_ordinal, '');
  if (prior != null && prior.items.isNotEmpty) {
    var rows = prior.items;
    if (index != null) {
      final n = int.tryParse(index[1]!) ?? '一二三四五六七八九十'.indexOf(index[1]!) + 1;
      if (n > rows.length) {
        return const _Focus(_Kind.clarify, term: '序号超出当前列表，请重新查询。');
      }
      rows = [rows[n - 1]];
    }
    final allowed = switch (prior.kind) {
      _Kind.notes => _appendNote.hasMatch(rest),
      _Kind.schedule =>
        _move.hasMatch(rest) || RegExp(r'^再?转(?:为|成)?待办$').hasMatch(rest),
      _Kind.expiry => _move.hasMatch(rest),
      _Kind.sleep => RegExp(r'^那天睡了多久$').hasMatch(rest),
      _Kind.task || _Kind.subscription => rest == '暂停' || rest == '恢复',
      _ => false,
    };
    if (prior.kind == _Kind.schedule &&
        _move.hasMatch(prior.action) &&
        rest.contains('转') &&
        allowed) {
      return const _Focus(_Kind.clarify, term: '移动尚未确认，原日程未改动。请重新核对日期后再转待办。');
    }
    if (allowed || index != null && rest.isEmpty) {
      return prior.select(rows, intent: rest.isEmpty ? prior.action : rest);
    }
  }
  if (index != null && (_appendNote.hasMatch(rest) || _move.hasMatch(rest)) ||
      t == '再转待办' ||
      t == '那天睡了多久') {
    return const _Focus(_Kind.clarify, term: '请先重新查询并选定一条记录。');
  }
  return null;
}

extension _BusinessChat on ChatController {
  Future<List<_Choice>> _choices(_Focus f) async {
    final db = _deviceRef.read(toolServicesProvider);
    final now = DateTime.now();
    final monday = addDays(now, 1 - now.weekday);
    final start = todayIso(addDays(monday, 7)),
        end = todayIso(addDays(monday, 13));
    switch (f.kind) {
      case _Kind.schedule:
        final events = await const ScheduleQueryTool().readAll(
          db.scheduleCommands!,
        );
        return [
          for (final v in events)
            if (v.title.contains(f.term))
              for (final day in scheduleOccurrencesInRange(
                v,
                start,
                end,
              ).take(1))
                _Choice(
                  v.id,
                  '${v.title} · $day ${v.startTime ?? "全天"}${v.repeat != null && v.repeat != "none" ? " · 重复日程" : ""}',
                  v.toMap(),
                  event: v,
                ),
        ];
      case _Kind.notes:
        final notes = await const NotesQueryTool().readAll(db.notesCommands!);
        return [
          for (final n in notes)
            if (n.matchesQuery(f.term))
              _Choice(n.id, n.displayTitle, [n.updatedAt, n.displayTitle]),
        ];
      case _Kind.subscription:
        final state = await db.ledgerBudgetCommands!.store.loadState();
        if (LedgerBudgetStore.isReadError(state.state)) {
          throw const FormatException();
        }
        return [
          for (final s in state.subscriptions)
            if (s.name == f.term)
              _Choice(
                s.id,
                '${s.name} · ${(s.amountCents / 100).toStringAsFixed(2)} 元 · ${s.active ? "启用中" : "已暂停"}',
                s.toMap(),
              ),
        ];
      case _Kind.expiry:
        final items = await db.expiry.list(
          keyword: f.term,
          status: '即将到期',
          limit: null,
        );
        return [
          for (final v in items)
            _Choice(v.id, '${v.name} · ${effectiveExpiryDate(v)}', [
              v.name,
              v.categoryId,
              v.categoryName,
              v.productionDate,
              v.shelfLifeValue,
              v.shelfLifeUnit,
              v.openDate,
              v.openLifeValue,
              v.openLifeUnit,
              v.directExpiryDate,
              v.createdAt,
              v.images,
              v.ackAt,
              v.handledAt,
            ], mixed: v.productionDate != null || v.openDate != null),
        ];
      case _Kind.task:
        final result = await db.scheduledTaskCommands!.list();
        if (!result.ok) throw const FormatException();
        return [
          for (final v in result.tasks)
            if (v.id == f.term) _Choice(v.id, v.title, v.toMap()),
        ];
      case _Kind.weight:
        final month = todayIso(DateTime(now.year, now.month - 1))
            .substring(0, 7);
        final rows = (await db.weight.list()).where(
          (w) => w.dateKey.startsWith('$month-'),
        );
        final high = rows.fold<int>(0, (m, w) => math.max(m, w.grams));
        final tied =
            rows.where((v) => v.grams == high).map((v) => v.id).toList()
              ..sort();
        return [
          for (final w in rows)
            if (w.grams == high)
              _Choice(w.id, '${w.dateKey} · ${w.grams / 1000} 千克', [
                tied,
                w.dateKey,
                w.grams,
                w.note,
                w.createdAt,
                w.edited,
                w.source.name,
                w.unit,
              ]),
        ];
      case _Kind.sleep:
        final hits = <_Choice>[];
        var max = -1;
        for (final v in await db.sleep!.list()) {
          final wake = parseIsoDate(v.dateKey)!;
          final bed = addDays(
            wake,
            v.bedtime.compareTo(v.wakeTime) > 0 ? -1 : 0,
          );
          final hm = v.bedtime.split(':');
          final mins = int.parse(hm.first) * 60 + int.parse(hm.last);
          final night = addDays(bed, mins < 720 ? -1 : 0);
          final rank = (mins + 720) % 1440;
          if (night.isBefore(addDays(monday, -7)) ||
              !night.isBefore(monday) ||
              rank < max) {
            continue;
          }
          if (rank > max) hits.clear();
          max = rank;
          hits.add(
            _Choice(
              v.id,
              '${todayIso(night)} 夜 · ${todayIso(bed)} ${v.bedtime} 入睡',
              [v.dateKey, v.bedtime, v.wakeTime, v.minutes],
              minutes: v.minutes,
            ),
          );
        }
        return hits;
      default:
        return [];
    }
  }

  Future<bool> _unchanged(_Focus f) async {
    if (f.items.isEmpty) return true;
    final old = f.items.single;
    final current = await _choices(f);
    return current.any((v) => v.id == old.id && v.version == old.version);
  }

  Future<void> _rememberTask(String id, _Focus guard, int generation) async {
    final focus = _Focus(_Kind.task, term: id);
    try {
      final items = await _choices(focus);
      if (!_isCurrentLifecycle(generation) ||
          _draft?.focus != guard ||
          items.length != 1) {
        return;
      }
      _draft = _Draft(
        _draft!.replyId,
        _draft!.userId,
        focus: focus.select(items, saved: true),
      );
    } on Object {
      // 确认已成功，读回失败仅放弃接续。
    }
  }

  Future<void> _runBusiness(
    ChatEntry entry,
    _Focus f,
    bool Function() active,
    int generation,
  ) async {
    void reply(String text, [_Focus? next]) {
      if (!active()) return;
      _appendAgentReply(text, private: true);
      if (next != null) {
        _draft = _Draft(_deviceHistory.last.id, entry.id, focus: next);
      }
    }

    const changed = '记录已发生变化或已删除，请重新查询。';
    if (f.kind == _Kind.clarify) return reply(f.term);
    final now = DateTime.now();
    if (f.kind == _Kind.expense) {
      final month = todayIso(now).substring(0, 7);
      final last = todayIso(DateTime(now.year, now.month - 1)).substring(0, 7);
      final rows = await _deviceRef
          .read(toolServicesProvider)
          .ledger
          .list(direction: LedgerDirection.out);
      int total(String key) => rows
          .where(
            (v) =>
                v.direction == LedgerDirection.out &&
                v.categoryName == f.term &&
                v.dateKey.startsWith('$key-'),
          )
          .fold<int>(0, (n, v) => n + v.amountCents);
      String money(int n) => (n / 100).toStringAsFixed(2);
      final a = total(month), b = total(last);
      final delta = a == b
          ? '与上月持平'
          : '比上月${a > b ? "多" : "少"} ${money((a - b).abs())} 元';
      reply(
        '$month ${f.term}支出 ${money(a)} 元${f.action == _compare ? "，$last 支出 ${money(b)} 元，$delta" : ""}。',
        f,
      );
      return;
    }
    Future<void> restricted(String tool, Map<String, Object> args) async {
      final status = await _deviceExecute(entry, tool, args, active);
      if (!active() || status != ToolStatus.confirmPending) return;
      final pending = _latestPending();
      if (pending == null || pending.messageId != entry.id) return;
      final key = pending.confirmationId;
      _businessGuards[key] = f;
      _draft = _Draft(
        _deviceHistory.last.id,
        entry.id,
        focus: f,
        pendingId: key,
      );
    }

    void preview(String summary, String tool, Map<String, Object> args) {
      final day = todayIso();
      final original = f;
      modelCalls.timing(entry.id)?.mark(TurnStage.card);
      _displayLocal(
        LocalAnswer('待确认 · $summary', {
          '确认执行': () async {
            // 口头确认会推进对话位置，计时和写入仍归原预览。
            final latestUser = _deviceHistory
                .lastWhere((e) => e.role == ChatRole.user)
                .id;
            final timing = modelCalls.timing(entry.id);
            timing?.mark(TurnStage.confirm);
            bool valid() =>
                !_turnCancelled(entry.id, generation: generation) &&
                todayIso() == day;
            if (!valid() || !await _unchanged(original) || !valid()) {
              return const LocalAnswer(changed);
            }
            final result = await _deviceExecute(entry, tool, args, valid);
            if (result == ToolStatus.ok) {
              timing?.mark(TurnStage.saved);
            } else if (result != ToolStatus.confirmPending && timing != null) {
              timing.failures++;
            }
            if (result == ToolStatus.confirmPending &&
                tool == 'scheduled_task.resume') {
              return const LocalAnswer('已恢复，补跑需要另外确认。');
            }
            if (result != ToolStatus.ok || !valid()) {
              return const LocalAnswer('请核对结果卡，未自动重试。');
            }
            final key = _deviceHistory.last.id;
            final items = await _choices(original);
            final refreshed = items.where((v) => v.id == args['id']).toList();
            if (valid() &&
                (original.kind == _Kind.water || refreshed.length == 1)) {
              _draft = _Draft(
                key,
                latestUser,
                focus: original.select(refreshed, intent: '', saved: true),
              );
            }
            return const LocalAnswer('已保存，请查看结果卡。');
          },
          '取消': () async => const LocalAnswer('已取消，没有写入。'),
        }),
        proposal: true,
      );
      _draft = _Draft(
        _deviceHistory.last.id,
        entry.id,
        focus: f,
        rows: [(tool, args, summary)],
      );
    }

    if (f.kind == _Kind.water) {
      if (f.saved) return reply('上次饮水已保存。饮水按天累计，不能单独替换这一次，未再次增加。请到习惯中核对。', f);
      preview('今天喝水 ${f.term} 毫升', 'habit.water_log', {
        'ml': int.parse(f.term),
      });
      return;
    }
    if (f.kind == _Kind.task && f.items.isEmpty) {
      return restricted('scheduled_task.add', {
        'title': f.term,
        'repeat': 'weekly',
        'weekday': _week.indexOf(f.action[0].replaceAll('天', '日')) + 1,
        'time': f.action.substring(1),
        'actionKind': 'remind',
      });
    }
    if (f.items.isEmpty) f = f.select(await _choices(f));
    if (!active()) return;
    if (f.items.isEmpty) return reply('没有找到符合条件的记录，没有修改。');
    if (f.items.length > 1) {
      final rows = f.items.take(10).toList();
      return reply(
        '请按序号选择${rows.length < f.items.length ? "（仅列前十条）" : ""}。\n${rows.indexed.map((e) => "${e.$1 + 1}. ${e.$2.label}").join("\n")}',
        f.select(rows),
      );
    }
    final v = f.items.single;
    if (!await _unchanged(f)) return reply(changed);
    if (!active()) return;
    if (f.action.isEmpty) return reply('已找到 · ${v.label}', f);
    final args = <String, Object>{'id': v.id};
    switch (f.kind) {
      case _Kind.schedule:
        final event = v.event!;
        if (event.repeat != null && event.repeat != 'none') {
          return reply('重复日程请在详情中核对修改范围，没有改动。');
        }
        final day = _move.firstMatch(f.action);
        if (day == null) {
          preview('${v.label} 转为待办', 'schedule.to_todo', args);
        } else {
          final date = addDays(now, 8 - now.weekday + _week.indexOf(day[1]!));
          final end = event.endDate;
          args['startDate'] = todayIso(date);
          if (end != null) {
            args['endDate'] = todayIso(
              addDays(
                date,
                daysBetween(parseIsoDate(event.startDate)!, parseIsoDate(end)!),
              ),
            );
          }
          preview(
            '${v.label} → ${args["startDate"]}，保留原时刻和时长',
            'schedule.update',
            args,
          );
        }
      case _Kind.notes:
        final text = _appendNote.firstMatch(f.action)![1]!;
        preview('给「${v.label}」追加「$text」', 'notes.append', {
          ...args,
          'text': text,
        });
      case _Kind.expiry:
        if (v.mixed) return reply('物品还设置了生产或开封期限，请在详情核对最早到期日，没有修改。');
        final weekday = _week.indexOf(f.action[f.action.length - 1]) + 1;
        final date = todayIso(addDays(now, (weekday - now.weekday) % 7));
        preview('${v.label} → 到期日 $date', 'expiry.update', {
          ...args,
          'directExpiryDate': date,
        });
      case _Kind.subscription:
        preview('${f.action}订阅 · ${v.label}', 'ledger.subscription.setActive', {
          ...args,
          'active': f.action == '恢复',
        });
      case _Kind.weight:
        return restricted('weight.delete', args);
      case _Kind.sleep:
        reply('${v.label}，睡了 ${v.minutes! ~/ 60} 小时 ${v.minutes! % 60} 分钟。', f);
      case _Kind.task:
        if (f.action == '恢复') {
          preview('恢复定时任务 · ${v.label}', 'scheduled_task.resume', args);
          return;
        }
        preview('暂停定时任务 · ${v.label}', 'scheduled_task.pause', args);
      default:
        break;
    }
  }
}
