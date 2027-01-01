part of 'chat_controller.dart';

const _healthProtocol = '''
只返回一个 JSON 对象。每轮只提议一项，不执行，不返回记录编号。日期用今天、昨天、前天或 YYYY-MM-DD，由本机计算。未说明的字段省略。
单独补答或改口用 {"kind":"patch","changes":{}}，只给变化字段。新的独立操作用 propose。
歧义用 kind=clarify，保留 action、fields，另给 missing 指出一个缺失字段。
否定、咨询、假设或引用用 {"kind":"none"}。多项、无法表达的限制或不支持的操作用 {"kind":"unsupported"}。不给健康建议。''';

const _habitInstruction = '''
只理解习惯。创建用 {"kind":"propose","action":"habit.add","fields":{"name":"阅读","frequency":"daily"}}。
frequency 必填，明确每天 daily、未说频率 unspecified、每周 weekly，其他频率 other。不能把每周几次变成每天。单说改为每天用 patch 修改 frequency。
habit.query 可给 keyword。habit.check_in 给 name。喝水用 habit.water_log，ml 整数或 cups 杯数二选一。运动记录用 habit.exercise_log，minutes 总分钟和可选 count 次数。打卡和记量可给 date，只支持今天，不能省略其他日期。只说「改为200毫升」用 {"kind":"patch","changes":{"ml":200}}。已有数据修改、撤销、删除不支持。
$_healthProtocol''';

const _weightInstruction = '''
只理解体重。新增用 {"kind":"propose","action":"weight.add","fields":{"value":120,"unit":"jin","date":"今天"}}。value 是原数值，unit 公斤 kg、斤 jin、磅 lb，没说单位则省略，note 备注。
查询 weight.query 可给 date 或 period=lastMonth（上月），rank 可为 highest 最高、lowest 最低、latest 最新。不自行排序。
仅支持删除上月最高体重，用 weight.delete，必须明确给 period=lastMonth 和 rank=highest。其他删除、修改已存体重与设置不支持。
$_healthProtocol''';

const _sleepInstruction = '''
只理解睡眠。记录用 {"kind":"propose","action":"sleep.add","fields":{"bedtime":"23:30","wakeTime":"07:00","date":"今天"}}。时间为24小时 HH:mm，date 是起床日，昨晚睡今早起填今天，可给 note。禁止推测时刻或计算时长。
查询用 sleep.query。上周最晚哪天睡给 mode=latestBedtime、period=lastWeek。单日按起床日给 date，最近一条给 mode=latest。追问那天睡了多久用 mode=duration，明确说第几条才附带 index（从1起）。不支持修改、删除或健康判断。
$_healthProtocol''';

const _healthKeys = {
  'habit.add': {'name', 'frequency'},
  'habit.query': {'keyword'},
  'habit.check_in': {'name', 'date'},
  'habit.water_log': {'ml', 'cups', 'date'},
  'habit.exercise_log': {'minutes', 'count', 'date'},
  'weight.add': {'value', 'unit', 'date', 'note'},
  'weight.query': {'date', 'period', 'rank'},
  'weight.delete': {'period', 'rank'},
  'sleep.add': {'bedtime', 'wakeTime', 'date', 'note'},
  'sleep.query': {'date', 'period', 'mode', 'index'},
};
const _healthQuestions = {
  'name': '是哪一个习惯？',
  'keyword': '要查找哪个习惯？',
  'frequency': '目前只支持每日习惯。要改成每天吗？',
  'date': '请核对日期，不能记录未来的日期。',
  'ml': '喝了多少毫升或几杯水？',
  'cups': '喝了多少毫升或几杯水？',
  'minutes': '这次运动一共多少分钟？',
  'count': '运动了几次？',
  'value': '体重数值是多少？',
  'unit': '体重单位是公斤、斤还是磅？',
  'bedtime': '几点入睡？',
  'wakeTime': '几点起床？',
};

class _HealthDraft implements ActionDraft {
  const _HealthDraft(
    this.action,
    this.fields,
    this.anchor,
    this.missing, {
    this.target,
    this.defaultUnit,
  });

  @override
  final String action;
  @override
  final Map<String, Object> fields;
  @override
  final DateTime anchor;
  @override
  final String? missing;
  final _Choice? target;
  final String? defaultUnit;

  bool get needsAnswer =>
      missing != null || action == 'habit.add' && fields['name'] == null;
  String get savedMessage => switch (action) {
    'habit.water_log' => '上次饮水已保存，按天累计，不能单独替换。请到习惯详情核对，未再次增加。',
    'habit.exercise_log' => '上次运动已保存，按天累计，不能单独替换。请到习惯详情核对，未再次增加。',
    _ => '上次记录已保存，请到详情修改，没有重复新增。',
  };

  static _HealthDraft decode(
    Map<String, dynamic> result,
    DateTime submitted,
    ActionScope scope,
    _HealthDraft? old,
  ) {
    final change = DraftChange.read(result, old, _healthQuestions);
    final allowed = _healthKeys[change.action];
    if (allowed == null ||
        !scope.actions.contains(change.action) ||
        change.missing != null && !allowed.contains(change.missing)) {
      throw const FormatException();
    }
    for (final MapEntry(:key, :value) in change.values.entries) {
      final valid = switch (key) {
        'ml' || 'minutes' || 'count' || 'index' => value is int,
        'cups' || 'value' => value is num && value.isFinite,
        _ => value is String,
      };
      if (!valid || !allowed.contains(key)) throw const FormatException();
    }
    final fields = <String, Object>{if (change.patch) ...old!.fields};
    final water =
        change.values.containsKey('cups') || change.values.containsKey('ml');
    if (water) {
      fields
        ..remove('ml')
        ..remove('cups');
    }
    if (change.values['mode'] == 'duration') fields.clear();
    // 频率已明确不支持时，必须等用户选择每天，不能借省略频率消除歧义。
    if (change.patch &&
        change.values['frequency'] == 'unspecified' &&
        fields['frequency'] != 'unspecified') {
      throw const FormatException();
    }
    fields.addAll(change.values);
    final target =
        change.action == 'sleep.query' && fields['mode'] == 'duration' ||
            change.action == 'habit.check_in' &&
                !change.values.containsKey('name')
        ? old?.target
        : null;
    return _HealthDraft(
      change.action,
      Map.unmodifiable(fields),
      change.patch ? old!.anchor : submitted,
      water && const {'ml', 'cups'}.contains(change.missing)
          ? null
          : change.missing,
      target: target,
      defaultUnit: change.patch ? old?.defaultUnit : null,
    );
  }

  _HealthDraft bind({_Choice? choice, String? unit}) => _HealthDraft(
    action,
    fields,
    anchor,
    missing,
    target: choice,
    defaultUnit: unit,
  );

  @override
  DraftPlan check(DateTime now) {
    if (missing != null) return ask(_healthQuestions[missing]!);
    final date = draftDate(fields['date'] ?? '今天', anchor);
    final today = todayIso(now);
    if (date == null || date.compareTo(today) > 0) {
      return ask(_healthQuestions['date']!);
    }
    if (action.startsWith('habit.') && date != today) {
      return ask('打卡、饮水和运动只能记录今天。');
    }
    final args = <String, Object>{...fields}..remove('date');
    switch (action) {
      case 'habit.add':
        final name = fields['name'] as String?;
        if (name == null) return ask(_healthQuestions['name']!);
        final failure = validateHabitName(name);
        if (failure != null) {
          return ask(const habit_tools.HabitAddTool().reasonText(failure));
        }
        if (!const {
          'daily',
          'unspecified',
        }.contains(args.remove('frequency'))) {
          return ask(_healthQuestions['frequency']!);
        }
      case 'habit.check_in':
        if (target?.habit == null) return ask(_healthQuestions['name']!);
        args
          ..remove('name')
          ..['id'] = target!.id
          ..['date'] = date;
      case 'habit.water_log':
        final cups = fields['cups'] as num?;
        final ml = fields['ml'] as int?;
        if ((cups == null) == (ml == null)) return ask('请只给一个饮水量，按杯或毫升记录。');
        if (cups != null && (cups < 1 || cups > 20) ||
            ml != null && (ml < 10 || ml > habit_tools.kWaterSingleMaxMl)) {
          return ask('一次可记 10 到 5000 毫升，或 1 到 20 杯。');
        }
      case 'habit.exercise_log':
        final minutes = fields['minutes'] as int?;
        final count = fields['count'] as int? ?? 1;
        if (minutes == null) return ask(_healthQuestions['minutes']!);
        if (minutes < 1 ||
            minutes > habit_tools.kExerciseSingleMaxMinutes ||
            count < 1 ||
            count > habit_tools.kExerciseSingleMaxCount) {
          return ask('一次可记 1 到 600 分钟、1 到 10 次运动。');
        }
        args['count'] = count;
      case 'weight.add':
        final value = fields['value'] as num?;
        if (value == null) return ask(_healthQuestions['value']!);
        final unit = fields['unit'] as String? ?? defaultUnit;
        if (unit == null) return ask(_healthQuestions['unit']!);
        final normalized = normalizeWeightGrams(value.toDouble(), unit);
        if (normalized == null) return ask(_healthQuestions['unit']!);
        if (normalized['ok'] != true) {
          return ask('体重需在 10 到 500 公斤之间，请核对数值和单位。');
        }
        if (weightValidateNote(fields['note'])['ok'] != true) {
          return ask('备注最多 50 个字。');
        }
        args
          ..['date'] = date
          ..['unit'] = unit;
      case 'sleep.add':
        final bed = sleep_rules.sleepParseTime(fields['bedtime']);
        final wake = sleep_rules.sleepParseTime(fields['wakeTime']);
        if (bed == null) return ask(_healthQuestions['bedtime']!);
        if (wake == null) return ask(_healthQuestions['wakeTime']!);
        if (sleep_rules.sleepValidateDuration(
              sleep_rules.sleepDurationMinutes(bed, wake),
            )['ok'] !=
            true) {
          return ask('睡眠时长应为 30 分钟到 16 小时，请核对入睡和起床时刻。');
        }
        if (sleep_rules.sleepValidateNote(fields['note'])['ok'] != true) {
          return ask('备注最多 50 个字。');
        }
        args['date'] = date;
      default:
        throw const FormatException();
    }
    return (question: null, args: args, remindAt: null);
  }

  int get waterMl =>
      fields['ml'] as int? ??
      ((fields['cups']! as num) * habit_tools.kWaterMlPerCup).round();

  String preview(DraftPlan plan) {
    final a = plan.args;
    final note = a['note'] == null ? '' : ' · ${a["note"]}';
    switch (action) {
      case 'habit.add':
        return '新增每日习惯 · ${a["name"]}';
      case 'habit.check_in':
        return '今天打卡 · ${target!.label}';
      case 'habit.water_log':
        return '今天饮水增加 $waterMl 毫升${a["cups"] == null ? "" : "（${a["cups"]} 杯）"} · 按天累计';
      case 'habit.exercise_log':
        return '今天运动增加 ${a["minutes"]} 分钟 · ${a["count"]} 次 · 按天累计';
      case 'weight.add':
        final unit = a['unit']! as String;
        final result = normalizeWeightGrams(
          (a['value']! as num).toDouble(),
          unit,
        )!;
        return '${a["date"]} · 体重 ${a["value"]} ${weightUnitLabel(unit)}'
            '${fields["unit"] == null ? "（按设置）" : ""} · 保存为 ${result["grams"]} 克'
            '${result["rounded"] == true ? "（已取整）" : ""}$note';
      case 'sleep.add':
        final bed = sleep_rules.sleepParseTime(a['bedtime'])!;
        final wake = sleep_rules.sleepParseTime(a['wakeTime'])!;
        final start = addDays(
          parseIsoDate(a['date'] as String?)!,
          bed > wake ? -1 : 0,
        );
        final duration = sleep_rules.sleepFormatDuration(
          sleep_rules.sleepDurationMinutes(bed, wake),
        );
        return '${todayIso(start)} ${a["bedtime"]} 入睡 → ${a["date"]} ${a["wakeTime"]} 起床 · $duration$note';
      default:
        throw const FormatException();
    }
  }
}

String _weightLabel(WeightEntry w) =>
    '${w.dateKey} · ${w.grams / 1000} 千克'
    '${w.note.isEmpty ? "" : " · ${w.note}"}';

_Choice _sleepChoice(SleepEntry v) {
  final wake = parseIsoDate(v.dateKey)!;
  final bed =
      v.deviceTiming?.startWall ??
      addDays(wake, v.bedtime.compareTo(v.wakeTime) > 0 ? -1 : 0);
  final minutes = sleep_rules.sleepParseTime(v.bedtime)!;
  final night = addDays(bed, minutes < 720 ? -1 : 0);
  return _Choice(
    v.id,
    '${todayIso(night)} 夜 · ${todayIso(bed)} ${v.bedtime} 入睡，${v.dateKey} ${v.wakeTime} 起床',
    [
      v.dateKey,
      v.bedtime,
      v.wakeTime,
      v.minutes,
      v.note,
      v.createdAt,
      v.edited,
      v.source.name,
      v.deviceTiming?.toMap(),
    ],
    minutes: v.minutes,
    night: night,
  );
}

// 按入睡地的钟面时间归属夜晚，凌晨属于前夜。时长使用原记录的实际分钟数。
List<_Choice> _latestBedtimes(List<SleepEntry> entries, DateTime monday) {
  final start = addDays(monday, -7);
  final hits = <_Choice>[];
  var highest = -1;
  for (final v in entries) {
    final choice = _sleepChoice(v);
    final night = choice.night!;
    if (night.isBefore(start) || !night.isBefore(monday)) continue;
    final rank = (sleep_rules.sleepParseTime(v.bedtime)! + 720) % 1440;
    if (rank < highest) continue;
    if (rank > highest) hits.clear();
    highest = rank;
    hits.add(choice);
  }
  return hits;
}

extension _HealthActions on ChatController {
  Future<List<_Choice>> _habitChoices(_HealthDraft draft) async {
    final (habits, checkins) = await const habit_tools.HabitQueryTool().readAll(
      _deviceRef.read(toolServicesProvider).habitsCommands!,
    );
    final day = todayIso(draft.anchor);
    final today = {
      for (final c in checkins)
        if (c.dateKey == day) c.habitId: c,
    };
    final name =
        (draft.fields['name'] ?? draft.fields['keyword'] ?? '') as String;
    return [
      for (final h in habits)
        if (h.name.contains(name))
          _Choice(
            h.id,
            '${h.name} · ${h.createdAtLocalDay} 创建 · ${today[h.id] == null ? "今天未打卡" : "今天已打卡"}',
            [h.toMap(), today[h.id]?.toMap()],
            habit: h,
          ),
    ];
  }

  Future<bool> _healthCurrent(_HealthDraft draft) async {
    if (draft.action != 'habit.check_in') return true;
    final target = draft.target!;
    return (await _habitChoices(draft))
        .any((v) => v.id == target.id && v.version == target.version);
  }

  Future<_HealthDraft?> _resolveHealth(
    ChatEntry entry,
    _HealthDraft draft,
    bool Function() active,
    int generation,
    _Choice? selected,
    List<_Choice>? choices,
  ) async {
    void reply(String text, {_HealthDraft? keep, List<_Choice>? rows}) {
      if (!active()) return;
      _appendAgentReply(text, private: true);
      if (keep != null) {
        _draft = _Draft(
          _deviceHistory.last.id,
          entry.id,
          draft: keep,
          candidates: rows,
        );
      }
    }

    void list(List<_Choice> rows) {
      final shown = rows.take(10).toList();
      final lines = [
        for (final (i, v) in shown.indexed) '${i + 1}. ${v.label}',
      ];
      reply(
        '请按序号选择${rows.length > 10 ? "（仅列前十条）" : ""}。\n${lines.join("\n")}',
        keep: draft,
        rows: shown,
      );
    }

    final db = _deviceRef.read(toolServicesProvider);
    final fields = draft.fields;
    final now = draft.anchor;
    final current = _deviceRef.read(briefingClockProvider)();
    if (todayIso(now) != todayIso(current) ||
        now.timeZoneOffset != current.timeZoneOffset) {
      reply('日期或时区已变化，请重新核对。');
      return null;
    }
    final date = fields['date'] == null ? null : draftDate(fields['date'], now);
    final action = draft.action;
    if (draft.missing != null) {
      reply(_healthQuestions[draft.missing]!, keep: draft);
      return null;
    }
    if (fields.containsKey('date') &&
        (date == null || date.compareTo(todayIso(now)) > 0)) {
      reply(_healthQuestions['date']!, keep: draft);
      return null;
    }
    if (action == 'weight.add') {
      if (fields.containsKey('unit') || draft.defaultUnit != null) return draft;
      return draft.bind(unit: (await db.weight.profile()).unit);
    }
    if (action == 'weight.delete') {
      if (fields['period'] != 'lastMonth' || fields['rank'] != 'highest') {
        reply('请明确要删除的是上月最高体重记录，其他记录请到详情核对。');
        return null;
      }
      // 特殊删除只交给已有的受限确认入口。查询、选中和提交都复核完整并列名单。
      const focus = _Focus(_Kind.weight, action: '删除');
      final hits = await _choices(focus);
      if (!active()) return null;
      if (hits.isEmpty) {
        reply('上月没有体重记录，没有删除。');
      } else if (selected == null && hits.length > 1) {
        list(hits);
      } else {
        await _runBusiness(
          entry,
          focus.select([selected ?? hits.single]),
          active,
          generation,
        );
      }
      return null;
    }

    if (action == 'habit.add' || action == 'sleep.add') return draft;
    if (action == 'habit.water_log' || action == 'habit.exercise_log') {
      if (draft.check(now).question != null) return draft;
      final water = action == 'habit.water_log';
      final (habits, checkins) = await const habit_tools.HabitQueryTool()
          .readAll(db.habitsCommands!);
      final kind = water ? 'water' : 'exercise';
      final habit = habits.where((h) => h.kind == kind).firstOrNull;
      final record = checkins
          .where((c) => c.habitId == habit?.id && c.dateKey == todayIso(now))
          .firstOrNull;
      final failure = habitAmountError(
        kind,
        (record?.amount ?? 0) +
            (water ? draft.waterMl : fields['minutes']! as int),
        (record?.count ?? 0) + (water ? 0 : fields['count'] as int? ?? 1),
      );
      if (failure != null) {
        reply(
          const habit_tools.HabitQueryTool().reasonText(failure),
          keep: draft,
        );
        return null;
      }
      return draft;
    }

    var target = selected ?? draft.target;
    final List<_Choice> hits;
    var duration = false;
    switch (action) {
      case 'habit.query':
      case 'habit.check_in':
        if (action == 'habit.check_in' &&
            fields['name'] == null &&
            target == null) {
          if (choices != null) {
            list(choices);
          } else {
            reply(_healthQuestions['name']!, keep: draft);
          }
          return null;
        }
        hits = await _habitChoices(draft);
      case 'weight.query':
        final rank = fields['rank'];
        final period = fields['period'];
        if (period != null && (period != 'lastMonth' || date != null) ||
            !const {null, 'highest', 'lowest', 'latest'}.contains(rank)) {
          throw const FormatException();
        }
        final rows = await db.weight.list(
          dateKey: date,
          fromDate: period == null
              ? null
              : todayIso(DateTime(now.year, now.month - 1)),
          toDate: period == null
              ? null
              : todayIso(DateTime(now.year, now.month, 0)),
        );
        Iterable<WeightEntry> matches = rows;
        if (rank == 'latest') {
          matches = rows.take(1);
        } else if (rank != null && rows.isNotEmpty) {
          final grams = rows
              .map((e) => e.grams)
              .reduce(rank == 'highest' ? math.max : math.min);
          matches = rows.where((e) => e.grams == grams);
        }
        hits = [
          for (final w in matches.take(11))
            _Choice(w.id, _weightLabel(w), [
              w.grams,
              w.dateKey,
              w.note,
              w.createdAt,
              w.unit,
              w.source.name,
              w.edited,
            ]),
        ];
      case 'sleep.query':
        final mode = fields['mode'];
        final repo = db.sleep!;
        duration = mode == 'duration';
        if (duration) {
          if (fields.keys.any((k) => k != 'mode' && k != 'index')) {
            throw const FormatException();
          }
          final index = fields['index'] as int?;
          if (index != null) {
            if (choices == null || index < 1 || index > choices.length) {
              reply('请先查询并选择列表中的睡眠记录。');
              return null;
            }
            target = choices[index - 1];
          }
          if (target == null) {
            if (choices != null) {
              list(choices);
            } else {
              reply('请先查找并选定一晚睡眠。');
            }
            return null;
          }
          final row = await repo.find(target.id);
          hits = [if (row != null) _sleepChoice(row)];
        } else if (mode == 'latestBedtime' &&
            fields['period'] == 'lastWeek' &&
            fields.length == 2) {
          hits = _latestBedtimes(
            await repo.list(),
            addDays(now, 1 - now.weekday),
          );
        } else if ((mode == null || mode == 'latest') &&
            !fields.containsKey('period') &&
            !fields.containsKey('index')) {
          final rows = await repo.list(dateKey: date);
          hits = rows
              .take(mode == 'latest' ? 1 : 11)
              .map(_sleepChoice)
              .toList();
        } else {
          throw const FormatException();
        }
      default:
        throw const FormatException();
    }
    if (!active()) return null;
    if (target != null &&
        !hits.any((v) => v.id == target!.id && v.version == target.version)) {
      reply('记录已变更，请重新查询。');
      return null;
    }
    if (hits.isEmpty) {
      reply('没有找到符合条件的记录。');
      return null;
    }
    if (target == null && hits.length > 1) {
      list(hits);
      return null;
    }
    final v = target ?? hits.single;
    final bound = draft.bind(choice: v);
    if (action == 'habit.check_in') return bound;
    final minutes = v.minutes;
    final showTime =
        minutes != null && (duration || fields['mode'] != 'latestBedtime');
    reply(
      '已找到 · ${v.label}${showTime ? "，睡了 ${minutes ~/ 60} 小时 ${minutes % 60} 分钟" : ""}',
      keep: bound,
    );
    return null;
  }
}
