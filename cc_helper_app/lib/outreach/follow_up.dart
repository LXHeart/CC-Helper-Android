part of 'conversation.dart';

extension _Agreements on LocalConversation {
  Future<LocalAnswer?> _agreement(String line) async {
    if (RegExp(r'^(?:帮我|看看|写|拟).*(?:面试|跟进).*(?:消息|草稿|邮件)$').hasMatch(line)) {
      return _letter;
    }
    if (RegExp(r'^(?:面试)?(?:已经有结果了?|有消息了|不用再问了?|不用问了|已经有结果了?不用问了)$')
        .hasMatch(line)) {
      final tasks = (await db.scheduledTaskStore.loadState()).tasks
          .where(
            (s) =>
                s.id.startsWith('follow-') && s.isActive && s.lastRunAt == null,
          )
          .toList();
      if (tasks.isEmpty) return const LocalAnswer('没有待跟进的面试约定。');
      return LocalAnswer('要结束哪一次跟进？', {
        for (final task in tasks)
          '结束 ${task.title} ${task.trigger.onceDate} ${task.trigger.time}':
              () => _end(task, 'cancelled'),
      });
    }
    if (RegExp(r'^(?:我)?(?:想知道面试结果|刚面试完了?|在等面试结果)$').hasMatch(line)) {
      return const LocalAnswer('希望面试有好消息。你需要我到时问你一次吗？');
    }
    if (line.endsWith('如果还没消息提醒我问问') && _last?.text.contains('面试') == true) {
      line += '面试结果';
    }
    if (!line.contains('问我') && !line.contains('提醒我') && !line.contains('跟进')) {
      return null;
    }
    if (!line.contains('面试') &&
        !RegExp(r'^(今天|明天|周[一二三四五六日])问我$').hasMatch(line)) {
      return null;
    }
    final match = RegExp(
      r'^(?:请|帮我)?(今天|明天|后天|下?周[一二三四五六日])(?:早上|上午|下午|晚上)?(\d{1,2}|[一二三四五六七八九十两]|十一|十二)(?:[:：点])(半|\d\d)?(?:分)?(?:如果还没消息)?(?:提醒我问问|问我|跟进)([a-zA-Z0-9一-龥]{0,10}?)面试(?:结果|进展|有消息了吗|有没有消息|的结果)?$',
    ).firstMatch(line);
    if (match == null) {
      return const LocalAnswer('请告诉我具体日期、时刻和要跟进的面试，例如周五下午三点问我面试结果。');
    }
    final t = now(), date = match[1]!;
    final offset = switch (date) {
      '今天' => 0,
      '明天' => 1,
      '后天' => 2,
      _ =>
        ('一二三四五六日'.indexOf(date[date.length - 1]) + 1 - t.weekday) +
            (date.startsWith('下') ? 7 : 0),
    };
    var hour =
        int.tryParse(match[2]!) ??
        switch (match[2]) {
          '两' => 2,
          '十一' => 11,
          '十二' => 12,
          _ => '一二三四五六七八九十'.indexOf(match[2]!) + 1,
        };
    if ((line.contains('下午') || line.contains('晚上')) && hour < 12) hour += 12;
    final minute = match[3] == '半' ? 30 : int.tryParse(match[3] ?? '') ?? 0;
    if (hour > 23 ||
        minute > 59 ||
        offset < 0 ||
        line.contains('上午') && hour >= 12 ||
        line.contains('早上') && hour >= 12) {
      return const LocalAnswer('请重新指定一个有效的未来时刻。');
    }
    final at = DateTime(t.year, t.month, t.day + offset, hour, minute);
    if (at.hour != hour || at.minute != minute) {
      return const LocalAnswer('这个当地时刻无效，请重新指定。');
    }
    return _offer(at, '${match[4]}面试');
  }

  LocalAnswer _offer(DateTime at, String subject) {
    if (!at.isAfter(now())) return const LocalAnswer('这个时间已过，请换一个时刻。');
    final day = dayOf(at), time = clockText(at.hour * 60 + at.minute);
    final question = '$subject有消息了吗？';
    final zone = now().timeZoneOffset;
    return LocalAnswer(
      '我看不到邮箱和招聘平台。按本地时间 $day $time 只问一次「$question」可在定时任务取消。',
      {
        '确认约好': () async {
          final t = now();
          if (!at.isAfter(t) || t.timeZoneOffset != zone) return _expired;
          final id = 'follow-${stamp([day, time, subject])}';
          final record = ScheduledTaskRecord.newTask(
            id: id,
            title: '跟进$subject',
            trigger: ScheduledTaskTrigger(
              repeat: scheduledTaskRepeatNone,
              onceDate: day,
              time: time,
            ),
            action: {'body': question, 'followUp': true},
            nowMs: t.millisecondsSinceEpoch,
          );
          final existing = (await db.scheduledTaskStore.loadState()).tasks
              .where((s) => s.id == id)
              .firstOrNull;
          if (existing != null) {
            if (!existing.isActive ||
                existing.trigger != record.trigger ||
                existing.lastRunAt != null) {
              return _expired;
            }
            return LocalAnswer('已约好 $day $time 跟进，不重复创建。', {
              '取消这次约定': () => _end(existing, 'cancelled'),
            });
          }
          final commands = ScheduledTaskCommands(
            db.scheduledTaskStore,
            nowMs: () => now().millisecondsSinceEpoch,
          );
          final ok = await commands.add(record);
          if (!ok.ok) return const LocalAnswer('约定未能保存，请检查时间和定时任务。');
          final saved = (await db.scheduledTaskStore.loadState()).tasks
              .where((s) => s.id == id)
              .firstOrNull;
          if (saved == null ||
              !saved.isActive ||
              saved.trigger != record.trigger ||
              saved.lastRunAt != null) {
            return _expired;
          }
          return LocalAnswer('约好了，$day $time 跟进一次。', {
            '取消这次约定': () => _end(saved, 'cancelled'),
          });
        },
        '取消': () async => _stop,
      },
    );
  }

  Future<LocalAnswer?> _due(String? id, int? point) async {
    final t = now();
    final candidates = (await db.scheduledTaskStore.loadState()).tasks.where(
      (s) =>
          s.id.startsWith('follow-') &&
          s.isActive &&
          s.trigger.onceDate == dayOf(t) &&
          s.trigger.repeat == scheduledTaskRepeatNone &&
          s.lastRunAt != null &&
          s.lastRunAt! <= t.millisecondsSinceEpoch &&
          s.lastResult == scheduledTaskResultSuccess &&
          s.action['shown'] != true &&
          (id == null || id == s.id && s.lastRunAt == point),
    );
    if (candidates.isEmpty) return null;
    final row = candidates.first;
    final shown = row.copyWith(action: {...row.action, 'shown': true});
    Future<bool>? shownOnce;
    Future<bool> mark() => shownOnce ??= _replace(row, shown);
    Future<LocalAnswer> end(String result) async {
      if (dayOf(now()) != row.trigger.onceDate || !await mark()) {
        return _expired;
      }
      return _end(shown, result);
    }

    return LocalAnswer(
      row.action['body'] as String? ?? '面试有消息了吗？',
      {
        '有结果了': () => end('result'),
        '还在等': () => end('waiting'),
        '不用再问': () => end('stop'),
      },
      () async {
        await mark();
      },
    );
  }

  Future<bool> _replace(
    ScheduledTaskRecord row,
    ScheduledTaskRecord next,
  ) async {
    final result = await db.scheduledTaskStore.mutate((tasks) {
      final i = tasks.indexWhere(
        (e) => e.id == row.id && stamp(e.toMap()) == stamp(row.toMap()),
      );
      if (i < 0) return null;
      return [...tasks]..[i] = next;
    });
    return result['ok'] == true;
  }

  LocalAnswer get _letter =>
      const LocalAnswer('草稿 · 未发送\n您好，感谢之前的面试机会。想请问目前招聘流程是否有新的进展？谢谢！');
  Future<LocalAnswer> _end(ScheduledTaskRecord row, String reason) async {
    if (!await _replace(
      row,
      row.copyWith(
        status: scheduledTaskStatusPaused,
        updatedAt: now().millisecondsSinceEpoch,
        action: {...row.action, 'response': reason, 'shown': true},
      ),
    )) {
      return _expired;
    }
    final t = now();
    if (reason != 'waiting' ||
        !OutreachState.suggestions(await state.read(withClues: false), t)) {
      return const LocalAnswer('这次跟进已结束。');
    }
    Future<LocalAnswer> next() async => _offer(
      DateTime(t.year, t.month, t.day + 8 - t.weekday, 15),
      row.title.replaceFirst('跟进', ''),
    );
    return LocalAnswer('好，这次先到这里，不会自动再问。', {
      '看看草稿': () async => LocalAnswer(_letter.text, {'下周再问': next}),
      '下周再问': next,
    });
  }
}
