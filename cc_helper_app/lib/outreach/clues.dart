part of 'conversation.dart';

extension _Clues on LocalConversation {
  Future<LocalAnswer?> _clue(String text, String line, String sourceId) async {
    final t = now();
    final trip = RegExp(
      r'^(?:我)?(明天|后天|周[一二三四五六日]|[1-9][0-9]?天后)(?:要去|去|要)露营帐篷还?在(老[周王张李陈赵刘吴林杨])(?:家|那儿|那里)$',
    ).firstMatch(line);
    final delay = RegExp(r'^露营改到([1-9][0-9]?)天后了?$').firstMatch(line);
    final shopping = RegExp(r'^(?:周末|今天|明天)?(?:我)?(?:想|要)?去家具城(?:逛逛)?$')
        .hasMatch(line);
    final trying = line == '我要去店里试坐有什么要留意的';
    final pickup = RegExp(
      r'^(?:提醒我|帮我记(?:一下|个待办)?|记个待办|记一下)(明晚|明天|今天|今晚|周[一二三四五六日])去(老[周王张李陈赵刘吴林杨])家拿(相机|相机包|背包|三脚架)$',
    ).firstMatch(line);
    final chair = RegExp(r'^(?:我)?最近想换(?:一)?把椅子$').hasMatch(line);
    final bought =
        _last?.text.contains('椅子') == true &&
        const {'已经买了', '买好了', '先不换了', '不换了'}.contains(line);
    final forget =
        bought ||
        RegExp(r'^(?:帐篷已经拿了|已取回帐篷|取消露营|不去露营了|现在忘记帐篷|椅子已经买了|不换椅子了)$')
            .hasMatch(line);
    if (trip == null &&
        pickup == null &&
        !chair &&
        !forget &&
        line != '查看临时记忆' &&
        !shopping &&
        !trying &&
        delay == null) {
      return null;
    }
    if (forget) {
      await state.edit(
        (b) => b.remove(bought || line.contains('椅子') ? 'chair' : 'trip'),
      );
      return const LocalAnswer('已清除这条临时线索，已有待办不变。');
    }
    DateTime when(String date) => plusDays(
      t,
      date.endsWith('天后')
          ? int.parse(date.split('天').first)
          : switch (date) {
              '今天' || '今晚' => 0,
              '明晚' || '明天' => 1,
              '后天' => 2,
              _ => ('一二三四五六日'.indexOf(date[1]) + 1 - t.weekday + 7) % 7,
            },
    );
    Map<String, dynamic>? task;
    if (pickup != null) {
      final title = '去${pickup[2]}家拿${pickup[3]}';
      final day = dayOf(when(pickup[1]!));
      final existing = (await db.todoStore.loadState()).tasks.where(
        (e) => e['title'] == title && e['dueISO'] == day && e['done'] != true,
      );
      if (existing.length > 1) {
        return const LocalAnswer('当天有多条同名待办，请先指定要处理哪一条。');
      }
      final result = await TodoCommands(db.todoStore)
          .add(title: title, source: 'chat', dueISO: day, reuseMatching: true);
      if (!result.ok) return const LocalAnswer('待办未能保存。');
      task = (result.data as Map)['task'] as Map<String, dynamic>;
    }
    final saved = LocalAnswer(
      task == null ? '这次不保存临时线索。' : '待办已记好 · ${task['title']}',
    );
    final b = await state.read();
    if (b['clues'] != true || !OutreachState.suggestions(b, t)) {
      return task != null ? saved : null;
    }
    if (delay != null) {
      await state.edit((box) {
        final c = box['trip'] as Map?;
        if (c == null) return;
        final start = plusDays(t, int.parse(delay[1]!)).millisecondsSinceEpoch;
        final limit =
            (c['created'] as int) + const Duration(days: 30).inMilliseconds;
        c['until'] = start < limit ? start : limit;
        c.remove('used');
        final placeSource = (c['placeSource'] ?? c['source']) as String;
        final archives = c['sourceArchives'] as Map?;
        c['placeSource'] = placeSource;
        c['sourceArchives'] = {
          placeSource: archives == null ? c['archive'] : archives[placeSource],
          sourceId: null,
        };
        c.remove('archive');
        c['source'] = sourceId;
      });
      return _showClue('trip');
    }
    if (trip != null || chair) {
      final key = chair ? 'chair' : 'trip';
      final end = chair ? t.add(const Duration(days: 7)) : when(trip![1]!);
      final limit = t.add(const Duration(days: 30));
      await state.edit((box) {
        if (box['clues'] != true || !OutreachState.suggestions(box, t)) return;
        final old = box[key] as Map?;
        if (old != null &&
            old['place'] == trip?[2] &&
            (chair || old['until'] == end.millisecondsSinceEpoch))
          return;
        box[key] = {
          'source': sourceId,
          'sourceArchives': {sourceId: null},
          'created': t.millisecondsSinceEpoch,
          'until': (end.isAfter(limit) ? limit : end).millisecondsSinceEpoch,
          'zone': t.timeZoneOffset.inMinutes,
          if (!chair) 'place': trip![2],
        };
      });
      return _showClue(key);
    }
    if (line == '查看临时记忆') {
      return _showClue(b['trip'] != null ? 'trip' : 'chair');
    }
    if (task == null) {
      final c = b['chair'] as Map?;
      if (trying && c != null) {
        return const LocalAnswer('试椅子时让双脚踩实地面，看看腰背有没有支撑，再坐一会儿感受大腿前侧会不会受压。');
      }
      if (c == null ||
          c['used'] == true ||
          t.millisecondsSinceEpoch - (c['created'] as int) >
              const Duration(days: 2).inMilliseconds) {
        return null;
      }
      await state.edit((box) {
        (box['chair'] as Map?)?['used'] = true;
      });
      return const LocalAnswer('去家具城时，如果还想换椅子，可以顺便试坐一下。');
    }
    final clue = b['trip'] as Map?;
    if (clue == null ||
        clue['place'] != pickup![2] ||
        clue['used'] == true ||
        when(pickup[1]!).millisecondsSinceEpoch >= (clue['until'] as int)) {
      return saved;
    }
    await state.edit((box) {
      if ((box['trip'] as Map?)?['source'] == clue['source']) {
        (box['trip'] as Map)['used'] = true;
      }
    });
    return _pickup(task, clue['source'] as String);
  }

  Future<LocalAnswer> _showClue(String key) async {
    final c = (await state.read())[key] as Map?;
    if (c == null) return const LocalAnswer('没有有效的临时线索。');
    final until = DateTime.fromMillisecondsSinceEpoch(c['until'] as int);
    return LocalAnswer(
      '暂时记着 · ${key == "trip" ? "去露营，帐篷可能在${c['place']}家" : "最近想换椅子"}\n来自你这次的对话，到 ${until.toString().substring(0, 16)} 自动忘记。',
      {'现在忘记': () => _forget(key, c['source'] as String)},
    );
  }

  Future<LocalAnswer> _forget(String key, String source) async {
    await state.edit((box) {
      if ((box[key] as Map?)?['source'] == source) box.remove(key);
    });
    return const LocalAnswer('已忘记这条临时线索，原待办不变。');
  }

  Future<LocalAnswer> _pickup(
    TodoTask task,
    String source, {
    bool preview = false,
    bool why = false,
  }) async {
    final b = await state.read();
    final c = b['trip'] as Map?;
    if (c == null ||
        c['source'] != source ||
        !OutreachState.suggestions(b, now())) {
      return _expired;
    }
    final current = (await db.todoStore.loadState()).tasks
        .where((e) => e['id'] == task['id'])
        .firstOrNull;
    if (current == null ||
        current['done'] == true ||
        current['note'] != task['note'] ||
        current['title'] != task['title'] ||
        current['dueISO'] != task['dueISO']) {
      return _expired;
    }
    const addition = '如果帐篷还在，顺便拿回来。';
    if ((task['note'] as String).split('\n').contains(addition)) {
      return const LocalAnswer('备注已经包含这句话，不再重复追加。');
    }
    final note = [
      if ((task['note'] as String).isNotEmpty) task['note'],
      addition,
    ].join('\n');
    if (preview) {
      return LocalAnswer('确认后追加备注，原内容保留\n$note', {
        '确认追加': () async {
          if (note.runes.length > todoNoteMax) {
            return const LocalAnswer('备注长度不足，原内容已保留。');
          }
          final result = await db.todoStore.mutateWithDeliveries((
            rows,
            _,
          ) async {
            final box = await state.read();
            if ((box['trip'] as Map?)?['source'] != source ||
                !OutreachState.suggestions(box, now())) {
              return null;
            }
            final index = rows.indexWhere(
              (e) =>
                  e['id'] == task['id'] &&
                  e['done'] != true &&
                  stamp(e) == stamp(current),
            );
            if (index < 0) return null;
            final next = todoEditTask(rows[index], {'note': note});
            if (next['note'] != note) return null;
            return [...rows]..[index] = next;
          });
          if (result['ok'] != true) return _expired;
          try {
            await _forget('trip', source);
          } on Object {
            return const LocalAnswer('备注已追加，请在临时记忆里检查并清除线索。');
          }
          return const LocalAnswer('备注已追加，临时线索已清除。');
        },
        '不用': () async => _stop,
      });
    }
    return LocalAnswer(
      why
          ? '你提到露营要用的帐篷在${c['place']}家，现在还在不在需要确认。'
          : '待办已记好 · ${task['title']}。要是帐篷还在${c['place']}家，顺路拿就能少跑一趟。',
      {
        if (!why) '看依据': () => _pickup(task, source, why: true),
        '预览备注': () => _pickup(task, source, preview: true),
        '已经拿了': () => _forget('trip', source),
        '现在忘记': () => _forget('trip', source),
        '不用': () async => _stop,
      },
    );
  }
}
