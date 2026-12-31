import '../agent/briefing.dart';
import '../agent/cards.dart';
import '../agent/data_repositories.dart';
import '../agent/date_utils.dart';
import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../agent/schedule_rules.dart';
import '../agent/sleep_summary.dart';
import '../agent/tools/notes_tools.dart' show notesFirstLineOf;
import '../agent/tools/weight_tools.dart'
    show kWeightUnitFactors, weightUnitLabel;
import '../core_logic/sleep/sleep.dart' show sleepFormatDuration;
import '../island/island_hints.dart';
import '../island/island_preferences.dart';
import '../notify/reminder_preview.dart';
import '../settings/briefing_preferences.dart';
import '../storage/envelope.dart' show ScheduleEvent;
import '../storage/storage_service.dart'
    show
        HabitsStore,
        NotesStore,
        ScheduleStore,
        NotesReadResult,
        HabitsReadResult;

/// 旧版快照只有字段。简报设置回执是 result，继续走确认和撤销流程。
bool isDailyBriefing(CardPayload card) =>
    card.module == CardModule.briefing &&
    card.kind == CardKind.query &&
    card.status == ToolStatus.ok &&
    (card.rows.isNotEmpty || card.fields.isNotEmpty) &&
    card.rows.every((row) => briefingLabels.containsKey(row.tag));

const Map<String, String> _legacyModules = {
  BriefingCopy.todoTitle: 'todo',
  BriefingCopy.sleepTitle: 'sleep',
  BriefingCopy.ledgerTitle: 'ledger',
  BriefingCopy.expiryTitle: 'items',
  BriefingCopy.weightTitle: 'weight',
  '体重': 'weight',
  BriefingCopy.exerciseTitle: 'habits',
};

/// 往期单日简报只用当时的字段。当天已补齐早报的卡片优先显示新色块，
/// 原始统计仍留在历史中，周回顾、联动提醒等附加信息只显示一次。
CardPayload briefingForDisplay(CardPayload card) {
  if (card.fields.isEmpty) return card;
  final extras = card.fields
      .where((f) => !_legacyModules.containsKey(f.label))
      .toList();
  if (card.rows.isNotEmpty) return card.copyWith(fields: extras);
  final rows = <CardRow>[];
  for (final module in _legacyModules.entries) {
    for (final field in card.fields.where((f) => f.label == module.key)) {
      final parts = field.value.split(' · ');
      rows.add(
        CardRow(
          tag: module.value,
          title: module.value == 'weight' ? '体重' : field.label,
          value: parts.first,
          desc: parts.skip(1).join(' · '),
        ),
      );
    }
  }
  return card.copyWith(
    summary: '简报',
    statusLabel: card.summary.split(' · ').last,
    rows: rows,
    fields: extras,
  );
}

/// 一批简报共用同一时刻和按需加载的原始记录。行内容可直接写入历史快照。
class DailyBriefings {
  /// 在读取第一个模块前冻结本地时间。
  DailyBriefings(this.services, this.now, this.reminderInputs);

  /// 本地仓储。
  final ToolServices services;

  /// 生成时刻。
  final DateTime now;

  /// 提醒计划所用的时区和免打扰设置。
  final Future<ReminderPreviewInputs> Function() reminderInputs;

  late final String _today = formatIsoDate(now);
  late final String _tomorrow = formatIsoDate(addDays(now, 1));
  late final Future<List<TodoRecord>> _todos = services.todo.list();
  late final Future<List<LedgerRecord>> _ledger = services.ledger.list();
  late final Future<List<ScheduleEvent>> _events = _readEvents();
  late final Future<List<ExpiryRecord>> _items = services.expiry.list(
    status: expiryStatusLabel(ExpiryStatus.expiring),
    limit: null,
  );
  late final Future<List<SleepEntry>>? _sleep = services.sleep?.list(
    dateKey: _today,
  );
  late final Future<List<WeightEntry>> _weights = services.weight.list();
  late final Future<WeightProfile> _profile = services.weight.profile();
  late final Future<NotesReadResult>? _notes = services.notesCommands?.store
      .loadState();
  late final Future<HabitsReadResult>? _habits = services.habitsCommands?.store
      .loadState();
  late final Future<List<IslandHint>> _reminders = _readReminders();

  Future<List<ScheduleEvent>> _readEvents() async {
    final state = await services.scheduleCommands?.store.loadState();
    if (state == null || ScheduleStore.isReadError(state.state)) {
      throw const ToolReadException('日程读取失败');
    }
    return state.events;
  }

  Future<List<IslandHint>> _readReminders() async {
    final commands = services.scheduledTaskCommands;
    final tasks = await commands?.list();
    if (tasks == null || !tasks.ok) throw const ToolReadException('提醒读取失败');
    final todos = await _todos;
    final events = await _events;
    final needsPlans =
        todos.any((t) => t.completedAt == null && t.reminder != null) ||
        events.any((e) => e.reminder != null);
    return upcomingHints(
      preferences: IslandPreferences(
        hints: const {
          IslandHintKind.todo: (enabled: false, minutes: 60),
          IslandHintKind.reminder: (enabled: true, minutes: 1440),
        },
      ),
      now: now,
      todos: todos,
      events: events,
      inputs: needsPlans ? await reminderInputs() : null,
      tasks: tasks.tasks,
      nextRun: (task) => commands!.nextRunOf(task).nextRunAt,
    );
  }

  /// 生成用户选中的色块，单个模块出错时其余模块照常展示。
  Future<CardPayload> build(
    BriefingConfig config, {
    List<CardField> extras = const [],
  }) async {
    final rows = await Future.wait(
      config.visible.map((key) async {
        final title = key == 'ledger'
            ? '${config.rangeLabel}记账'
            : briefingLabels[key]!;
        try {
          final (value, detail) = await _stats(key, config);
          return CardRow(tag: key, title: title, value: value, desc: detail);
        } on Object catch (error) {
          final denied =
              error is ToolReadException && error.reason.contains('权限');
          return CardRow(
            tag: key,
            title: title,
            value: denied ? '权限不足' : '读取失败',
            desc: '暂时无法读取$title',
          );
        }
      }),
    );
    return CardPayload(
      kind: CardKind.query,
      module: CardModule.briefing,
      summary: config.period.label,
      statusLabel: '${config.time} · ${now.month} 月 ${now.day} 日',
      rows: rows,
      fields: extras,
    );
  }

  Future<(String, String)> _stats(String key, BriefingConfig config) async {
    final morning = config.period == BriefingPeriod.morning;
    return switch (key) {
      'ledger' => _ledgerStats(config),
      'todo' => _todoStats(morning),
      'schedule' => _scheduleStats(morning),
      'items' => _itemsStats(),
      'sleep' => _sleepStats(),
      'habits' => _habitsStats(morning),
      'weight' => _weightStats(),
      'notes' => _notesStats(morning),
      'reminders' => _remindersStats(morning),
      _ => throw ArgumentError.value(key),
    };
  }

  Future<(String, String)> _ledgerStats(BriefingConfig config) async {
    final morning = config.period == BriefingPeriod.morning;
    final start = switch (config.range) {
      '本月' => DateTime(now.year, now.month),
      '本周' => addDays(now, 1 - now.weekday),
      _ => now,
    };
    final from = formatIsoDate(start);
    final until = morning ? _today : _tomorrow;
    var expense = 0, income = 0, count = 0;
    if (from != until) {
      for (final record in await _ledger) {
        if (record.dateKey.compareTo(from) < 0 ||
            record.dateKey.compareTo(until) >= 0) {
          continue;
        }
        if (record.direction == LedgerDirection.out) {
          expense += record.amountCents;
          count++;
        } else {
          income += record.amountCents;
        }
      }
    }
    final detail = income == 0
        ? '支出 · $count 笔'
        : '支出 $count 笔 · 收入 ¥${BriefingCopy.yuan(income)}';
    return (
      '¥${BriefingCopy.yuan(expense)}',
      count == 0 && income == 0 ? '暂无收支记录' : detail,
    );
  }

  Future<(String, String)> _todoStats(bool morning) async {
    final todos = await _todos;
    final pending =
        todos
            .where((t) => t.completedAt == null && t.dueDate == _today)
            .toList()
          ..sort(
            (a, b) => (a.dueTime ?? '24:00').compareTo(b.dueTime ?? '24:00'),
          );
    if (!morning) {
      final done = todos
          .where((t) => t.completedAt != null && _day(t.completedAt!) == _today)
          .length;
      return ('$done 项完成', '还有 ${pending.length} 项待办');
    }
    if (pending.isEmpty) return ('暂无待办', '今天');
    final next =
        pending
            .where(
              (t) => t.dueTime != null && t.dueTime!.compareTo(_time(now)) >= 0,
            )
            .firstOrNull ??
        pending.first;
    return (next.dueTime ?? '未定时间', '${pending.length} 项待办 · ${next.title}');
  }

  Future<(String, String)> _scheduleStats(bool morning) async {
    final day = morning ? _today : _tomorrow;
    final events =
        (await _events)
            .where((e) => scheduleOccurrencesInRange(e, day, day).isNotEmpty)
            .toList()
          ..sort((a, b) => (a.startTime ?? '').compareTo(b.startTime ?? ''));
    final next = events
        .where(
          (e) =>
              !morning || (e.startTime ?? '23:59').compareTo(_time(now)) >= 0,
        )
        .firstOrNull;
    if (next == null) {
      return ('${events.length} 项日程', morning ? '今天暂无后续日程' : '明天暂无日程');
    }
    return (
      '${events.length} 项日程',
      '${morning ? '' : '明天 '}${next.startTime ?? '全天'} ${next.title}',
    );
  }

  Future<(String, String)> _itemsStats() async {
    final items = await _items;
    if (items.isEmpty) return ('暂无临期物品', '');
    final days = remainingDaysOf(items.first, now);
    final when = days == 0
        ? '今天'
        : days == 1
        ? '明天'
        : '$days 天后';
    return ('${items.length} 件临期', '${items.first.name}$when到期');
  }

  Future<(String, String)> _sleepStats() async {
    final raw = await _sleep;
    if (raw == null) throw const ToolReadException('睡眠读取失败');
    final entries = sleepSummaryEntries(raw);
    return (
      entries.isEmpty ? '暂无记录' : sleepFormatDuration(entries.first.minutes),
      '昨晚睡眠',
    );
  }

  Future<(String, String)> _habitsStats(bool morning) async {
    final state = await _habits;
    if (state == null || HabitsStore.isReadError(state.state)) {
      throw const ToolReadException('习惯读取失败');
    }
    final all = state.habits
        .where((h) => h.createdAtLocalDay.compareTo(_today) <= 0)
        .toList();
    final checked = state.checkins
        .where((c) => c.dateKey == _today)
        .map((c) => c.habitId)
        .toSet();
    final todo = all.where((h) => !checked.contains(h.id)).toList();
    if (all.isEmpty) return ('暂无习惯', '今天');
    if (morning) {
      return (
        '${todo.length} 项习惯',
        todo.isEmpty ? '今天已全部打卡' : '${todo.first.name}待打卡',
      );
    }
    return ('${all.length - todo.length} / ${all.length} 项', '今日已打卡');
  }

  Future<(String, String)> _weightStats() async {
    final latest = (await _weights).firstOrNull;
    if (latest == null) return ('暂无记录', '最近一次体重');
    final profile = await _profile;
    final value = latest.grams / (kWeightUnitFactors[profile.unit] ?? 1000);
    return (
      '${value.toStringAsFixed(1)} ${weightUnitLabel(profile.unit)}',
      '最近一次记录',
    );
  }

  Future<(String, String)> _notesStats(bool morning) async {
    final state = await _notes;
    if (state == null || NotesStore.isReadError(state.state)) {
      throw const ToolReadException('笔记读取失败');
    }
    final notes =
        state.notes
            .where((n) => morning || _day(n.updatedAt) == _today)
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (notes.isEmpty) return ('暂无笔记', morning ? '最近' : '今天没有更新');
    return (
      morning ? '最近笔记' : '更新 ${notes.length} 条',
      notes.first.title ??
          String.fromCharCodes(
            notesFirstLineOf(notes.first.body).runes.take(40),
          ),
    );
  }

  Future<(String, String)> _remindersStats(bool morning) async {
    final upcoming = (await _reminders)
        .where((r) => !morning || _day(r.at) == _today)
        .toList();
    if (upcoming.isEmpty) return ('暂无提醒', morning ? '今天' : '未来 24 小时');
    final first = upcoming.first;
    final prefix = morning
        ? ''
        : _day(first.at) == _today
        ? '今晚 '
        : '明天 ';
    return (
      '${upcoming.length} 条提醒',
      '$prefix${_time(DateTime.fromMillisecondsSinceEpoch(first.at))} ${first.title}',
    );
  }

  static String _day(int ms) =>
      formatIsoDate(DateTime.fromMillisecondsSinceEpoch(ms));
  static String _time(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}
