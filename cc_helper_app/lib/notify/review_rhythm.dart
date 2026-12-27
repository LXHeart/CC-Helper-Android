/// Local feedback about when to avoid starting an unsolicited conversation.
class ReviewRhythm {
  /// 判断本轮是否有明确反馈。
  static bool recognizes(String input) => _reading(input) != null;

  /// 本人明确说忙完，提前解除临时限制。
  static bool endsBusy(String input) => _reading(input) == 'done';

  static String? _reading(String input) {
    final text = input.trim().replaceAll(RegExp(r'[。！!，,、\s]+'), '');
    if (const {'重置学到的习惯', '重置学到的作息', '清除学到的作息'}.contains(text)) {
      return 'reset';
    }
    if (RegExp(
      r'^(?:我)?(?:今晚|今天晚上|最近几天|这几天)(?:我)?(?:要|还要|得|又要|都要|一直在|还得|又得|临时要|需要)?(?:加班|赶材料|赶进度|赶稿|赶项目|赶工)(?:了)?$',
    ).hasMatch(text)) {
      return 'busy';
    }
    if (RegExp(r'^(?:我)?(?:刚|已经|终于|现在|刚刚)?(?:忙完|加完班|赶完材料|赶完稿)(?:了|啦)?$')
            .hasMatch(text) ||
        const {'加班取消了', '出差结束了', '旅行结束了'}.contains(text)) {
      return 'done';
    }
    if (RegExp(
      r'^(?:以后|从今天起|今后)(?:的)?(?:工作日|周末)晚上(?:我)?(?:要|想|打算)早点(?:睡|休息|睡觉)$',
    ).hasMatch(text)) {
      return text.contains('周末') ? 'weekendFromNow' : 'workFromNow';
    }
    if (RegExp(r'^(?:从)?下周一(?:开始|起)工作日晚上(?:我)?想早点(?:睡|休息)$').hasMatch(text)) {
      return 'next';
    }
    if (RegExp(r'^(?:入职)?(?:推迟|延后)一周(?:这周(?:还是)?照旧)?$').hasMatch(text)) {
      return 'postpone';
    }
    if (const {'那几天出差而已', '那几天只是出差', '只是那几天出差而已'}.contains(text)) {
      return 'pastTrip';
    }
    if (RegExp(
      r'^(?:我)?(?:只是|只在)(?:这几天|最近|这次)?(?:出差|旅行)(?:期间|时|的时候)?(?:才|所以)?(?:想)?(?:早点)?(?:早睡|睡|休息)(?:平时照旧)?$',
    ).hasMatch(text)) {
      return 'temporaryCorrection';
    }
    if (RegExp(
      r'^(?:我)?(?:这几天|最近|这次)?(?:出差|旅行)(?:期间|时|的时候)?(?:我)?(?:想|要|得)(?:早点(?:睡|休息)|早睡)$',
    ).hasMatch(text)) {
      return 'temporary';
    }
    if (RegExp(
      r'^(?:我)?(?:平时|以后)?(?:工作日晚上|周末晚上|晚上)(?:我)?(?:不需要|不用|不想再)早点(?:睡|休息)(?:了)?$',
    ).hasMatch(text)) {
      return text.contains('工作日')
          ? 'clearWork'
          : text.contains('周末')
          ? 'clearWeekend'
          : 'clear';
    }
    if (RegExp(r'^(?:我)?(?:工作日晚上|周末晚上|晚上)(?:我)?想早点(?:睡|休息)$').hasMatch(text)) {
      return text.contains('工作日')
          ? 'work'
          : text.contains('周末')
          ? 'weekend'
          : 'observation';
    }
    return null;
  }

  static DateTime _day(DateTime now, [int offset = 0]) =>
      DateTime(now.year, now.month, now.day + offset);
  static String _date(DateTime value) =>
      value.toIso8601String().substring(0, 10);
  static bool _workDay(DateTime value) => value.weekday <= DateTime.friday;

  /// These fields contain derived dates only. Explicit limits are separate.
  static const learnedFields = [
    'restDays',
    'weekendRestDays',
    'recentBusyDays',
    'temporaryRestDay',
  ];

  /// 重置归纳结果，保留明确设置。
  static void clearLearned(Map<String, dynamic> box) {
    for (final field in learnedFields) {
      box.remove(field);
    }
  }

  static Set<String> _recent(
    Map<String, dynamic> box,
    String key,
    DateTime now,
    int days,
  ) {
    final first = _date(_day(now, 1 - days)), last = _date(now);
    final value = box[key];
    return {
      if (value is List)
        for (final day in value.whereType<String>())
          if (day.compareTo(first) >= 0 && day.compareTo(last) <= 0) day,
    };
  }

  /// 仅保存日期和适用范围，不保存用户原话。
  static void record(
    Map<String, dynamic> box,
    String input,
    DateTime now, {
    required bool learn,
  }) {
    final kind = _reading(input);
    final today = _date(now);
    switch (kind) {
      case 'reset':
        clearLearned(box);
      case 'busy':
        box['restBusy'] = today;
        if (learn) {
          box['recentBusyDays'] = {
            ..._recent(box, 'recentBusyDays', now, 3),
            today,
          }.toList();
        }
      case 'done':
        box.remove('restBusy');
        box.remove('recentBusyDays');
        box.remove('temporaryRestDay');
      case 'weekendFromNow':
        box['weekendRestFrom'] = today;
      case 'workFromNow':
        box['workRestFrom'] = today;
      case 'next':
        box['workRestFrom'] = _date(_day(now, 8 - now.weekday));
      case 'postpone':
        final date = DateTime.tryParse(box['workRestFrom'] as String? ?? '');
        if (date != null && !date.isBefore(_day(now))) {
          box['workRestFrom'] = _date(_day(date, 7));
        }
      case 'clearWork':
        box.remove('workRestFrom');
        box.remove('restDays');
      case 'clearWeekend':
        box.remove('weekendRestFrom');
        box.remove('weekendRestDays');
      case 'clear':
        box.remove('weekendRestFrom');
        box.remove('workRestFrom');
        box.remove('restDays');
        box.remove('weekendRestDays');
        box.remove('temporaryRestDay');
      case 'temporaryCorrection' || 'pastTrip':
        // Retract recently collected observations the user just attributed to travel.
        for (final key in ['restDays', 'weekendRestDays']) {
          box[key] = _recent(
            box,
            key,
            now,
            90,
          ).difference(_recent(box, key, now, 14)).toList();
        }
        if (learn && kind != 'pastTrip') box['temporaryRestDay'] = today;
      case 'temporary':
        if (learn) box['temporaryRestDay'] = today;
      case 'work' || 'weekend' || 'observation':
        final work = _workDay(now);
        if (!learn ||
            kind == 'work' && !work ||
            kind == 'weekend' && work ||
            box['temporaryRestDay'] == today) {
          return;
        }
        final key = work ? 'restDays' : 'weekendRestDays';
        box[key] = {..._recent(box, key, now, 90), today}.toList();
    }
  }

  /// Existing configured quiet windows still apply. Feedback never widens them.
  static int? eveningEnd(
    Map<String, dynamic> box,
    DateTime now, {
    required bool learn,
  }) {
    final today = _date(now);
    if (box['restBusy'] == today) return 0;
    final work = _workDay(now);
    final start = box[work ? 'workRestFrom' : 'weekendRestFrom'] as String?;
    if (start != null && today.compareTo(start) >= 0) return 20 * 60;
    if (!learn) return null;
    if (box['temporaryRestDay'] == today ||
        _recent(box, 'recentBusyDays', now, 3).length >= 2) {
      return 20 * 60;
    }
    final key = work ? 'restDays' : 'weekendRestDays';
    final recent = _recent(box, key, now, 14);
    if (recent.length >= 3) return 20 * 60;
    final stable = _recent(box, key, now, 90);
    if (recent.isNotEmpty && stable.length >= 6) {
      final sorted = stable.toList()..sort();
      if (sorted.first.compareTo(
            _date(_day(DateTime.parse(sorted.last), -30)),
          ) <=
          0) {
        return 20 * 60;
      }
    }
    return null;
  }
}
