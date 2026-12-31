part of 'conversation.dart';

typedef _Small = ({String id, String title, String version});

extension _Assistance on LocalConversation {
  Future<LocalAnswer> _undo(List<Move> moves, List<ScheduleEvent> saved) async {
    final ok = await ScheduleCommands(db.scheduleStore)
        .undoMoves(db, moves, saved, now);
    return ok
        ? const LocalAnswer('已撤销这次调整。')
        : const LocalAnswer('原时段有占用或记录已变化，保留现在的安排。');
  }

  List<_Small> _extras(PlanView v) {
    final permissions = v.box['items'] as Map? ?? {};
    final result = <_Small>[];
    final seen = <String>{};
    for (final entry in v.tasks.entries) {
      final t = entry.value, grant = permissions[entry.key];
      if (grant is! Map ||
          grant['mention'] != true ||
          grant['created'] != t['createdAt']) {
        continue;
      }
      final title = t['title'] as String;
      final due = t['dueISO'] as String? ?? '';
      if (due.isNotEmpty && due.compareTo(dayOf(now())) < 0) continue;
      if (!RegExp(r'^(?:写|交|整理|提交)?周报$|^借(?:用)?[一-龥]{1,15}$').hasMatch(title)) {
        continue;
      }
      if (!seen.add(stamp([title, due, t['note'], t['dueTime']]))) continue;
      result.add((id: entry.key, title: title, version: stamp([t, grant])));
    }
    return result;
  }

  Future<LocalAnswer> _draft(_Small item) async {
    if (!_extras(await PlanView.read(db, now())).contains(item)) {
      return _expired;
    }
    return LocalAnswer(
      item.title.endsWith('周报')
          ? '周报提纲 · 未保存\n一、本周完成的工作与结果\n二、遇到的问题和需要的支持\n三、下周计划和交付时间'
          : '草稿 · 未发送\n你好，请问方便借一下${item.title.replaceFirst(RegExp(r"^借用?"), "")}吗？需要提前办什么手续？谢谢！',
    );
  }

  Future<LocalAnswer> _conflictPage(String id, int offset) async {
    final view = await PlanView.read(db, now());
    if (!view.allowed) return _expired;
    final conflict = view.conflict(id);
    if (conflict == null || offset >= conflict.members.length) return _expired;
    final events = conflict.members.skip(offset).take(10);
    return LocalAnswer(
      [
        conflict.day,
        for (final event in events)
          '${event.startTime}–${event.endTime} ${event.title}',
      ].join('\n'),
      {
        if (offset > 0) '上一页': () => _conflictPage(id, offset - 10),
        if (offset + 10 < conflict.members.length)
          '下一页': () => _conflictPage(id, offset + 10),
      },
    );
  }

  Future<LocalAnswer> _assist(
    String? id, {
    bool expanded = false,
    bool hide = false,
    Move? move,
    Map<_Small, String> drafts = const {},
    bool preview = false,
    bool refreshed = false,
  }) async {
    final v = await PlanView.read(
      db,
      now(),
      withMemory: move != null || preview,
    );
    if (!v.allowed) return _expired;
    final c = v.conflict(id);
    final choices = <String, LocalAction>{};
    final lines = <String>[];
    var offered = move;
    if (c != null) {
      final plan = c.plan;
      if (c.members.length > 2) {
        choices['查看安排'] = () => _conflictPage(c.id, 0);
      }
      if (plan == null) {
        final summary = c.members.length == 2
            ? '${c.first.title}和${c.second.title}'
            : '${c.members.length} 项安排';
        lines.add('${c.day} ${summary}重叠 ${c.overlap} 分钟。固定安排保持原样。');
        choices['看看空档'] = () async {
          final current = await PlanView.read(db, now());
          if (!current.allowed || current.conflict(id) == null) {
            return _expired;
          }
          final start = current.slots(c.day, 30).firstOrNull;
          if (start == null) return const LocalAnswer('今天没有能确认的半小时空档。');
          final time = clockText(start);
          return LocalAnswer('你这边 ${c.day} $time 起有半小时空档，还需对方确认。', {
            '帮我拟一句': () async =>
                LocalAnswer('草稿 · 未发送\n我这边时间有冲突，方便改到 $time 吗？'),
            '我来处理': () async => _stop,
          });
        };
      } else {
        final candidate = preview || move != null
            ? v.propose(plan, conflictId: id)
            : null;
        final changed =
            move != null &&
            (candidate?.version != move.version ||
                candidate?.start != move.start);
        offered = changed ? null : candidate;
        if (offered == null) {
          lines.add(
            changed || refreshed
                ? '原方案已失效，请重新查看。'
                : preview
                ? '暂时没有能确认的完整空档。'
                : '${plan.title}和另一项安排重叠了。要我帮你找个空档吗？',
          );
          choices[changed || refreshed ? '看看新方案' : '看看空档'] = () =>
              _assist(id, preview: true, hide: hide, drafts: drafts);
        } else {
          final m = offered;
          lines.add(
            '${plan.title} · ${plan.startTime} → ${clockText(m.start)}–${clockText(m.end)}\n只调整这个时段，提交截止不变。',
          );
          choices['确认调整'] = () async {
            late List<ScheduleEvent> saved;
            final ok = await ScheduleCommands(db.scheduleStore).confirmMoves(
              db,
              [m],
              {m.event.id},
              now,
              conflictId: id,
              onCommitted: (rows) => saved = rows,
            );
            if (!ok) {
              return _assist(id, refreshed: true, hide: hide, drafts: drafts);
            }
            return LocalAnswer(
              '已将${plan.title}调整至 ${clockText(m.start)}–${clockText(m.end)}。',
              {
                '撤销调整': () => _undo([m], saved),
                if (!hide && _extras(v).isNotEmpty)
                  '查看小事': () => _assist(null, expanded: true, drafts: drafts),
              },
            );
          };
        }
      }
      choices['先不用'] = () async {
        await notices.mark(c.id, dismissed: true);
        return _stop;
      };
    } else if (id != null) {
      lines.add('原来的冲突已变化，这次不调整。');
    }
    final extras = hide ? <_Small>[] : _extras(v);
    if (extras.isNotEmpty) {
      if (!expanded) {
        if (lines.isEmpty) {
          lines.add('有 ${extras.length} 件小事可以稍后处理，先看最紧要的安排。');
        }
        choices['另外 ${extras.length} 件小事 · 展开'] = () =>
            _assist(id, move: offered, expanded: true, drafts: drafts);
      } else {
        choices.clear();
        lines
          ..clear()
          ..add('可以单独处理这些事');
        for (final item in extras) {
          lines.add(item.title);
          final label = item.title.endsWith('周报')
              ? '列周报提纲'
              : '拟${item.title}的消息';
          choices['${drafts.containsKey(item) ? "重看" : ""}$label · ${extras.indexOf(item) + 1}'] =
              () async {
                final result = await _draft(item);
                if (identical(result, _expired)) {
                  return _assist(
                    id,
                    expanded: true,
                    move: offered,
                    drafts: drafts,
                  );
                }
                final saved = {...drafts, item: result.text};
                return LocalAnswer(
                  saved[item]!,
                  {
                    '查看小事': () => _assist(
                      id,
                      expanded: true,
                      move: offered,
                      drafts: saved,
                    ),
                    if (c != null)
                      '回到日程': () => _assist(id, move: offered, drafts: saved),
                  },
                  null,
                  () =>
                      _assist(id, expanded: true, move: offered, drafts: saved),
                );
              };
        }
        if (c != null) {
          choices['回到日程'] = () => _assist(id, move: offered, drafts: drafts);
        }
        choices['先不看这些了'] = () => _assist(id, move: offered, hide: true);
      }
    }
    if (lines.isEmpty) return _stop;
    return LocalAnswer(
      lines.join('\n'),
      choices,
      c != null && !expanded ? () => notices.mark(c.id) : null,
      () => _assist(
        id,
        expanded: expanded,
        hide: hide,
        move: offered,
        drafts: drafts,
        refreshed: refreshed,
      ),
    );
  }

  Future<LocalAnswer?> _milestone(
    String text,
    String line,
    String sourceId,
    DateTime saidAt,
  ) async {
    if (const {
      '以后记住这种事不用告诉我',
      '以后记住不用告诉我',
      '以后记住了不用告诉我',
      '以后记住了告诉我',
    }.contains(line)) {
      final quiet = line.contains('不用');
      await state.edit((b) => b['quietExperienceSave'] = quiet);
      return LocalAnswer(
        quiet ? '好，普通经历记下后就不特意说了。私密内容仍会先问你。' : '好，重要经历记下后我会告诉你。',
      );
    }
    if (const {'你记了什么', '你记住了什么', '查看我的经历', '你记了哪些经历'}.contains(line)) {
      final read = await db.personalMemoryStore.loadState();
      if (!read.readable) return const LocalAnswer('暂时无法核对我的记忆。');
      final experiences = read.items.where(
        (m) => m.sourceRef?.startsWith('experience:') == true,
      );
      final ordinary = experiences
          .where((m) => m.privacy == MemoryPrivacy.ordinary)
          .map((m) => m.title);
      return LocalAnswer(
        '本机保存了共${read.items.length} 条记忆。${ordinary.isEmpty ? '' : '重要经历包括${ordinary.join('、')}。'}全部内容和私密条目可在「我的记忆」中查看。',
        const {},
        null,
        () async => _expired,
      );
    }
    final celebrate = ExperienceFact.celebration.hasMatch(text.trim());
    final occurredOn = ExperienceFact.occurrence(text, saidAt);
    final fact = ExperienceFact.hasAbsoluteDay(text) && occurredOn == null
        ? null
        : ExperienceFact.fromChat(text);
    if (fact != null) _recentExperience = null;
    final privateMilestone = ExperienceFact.privateMilestone(text);
    if (fact == null && privateMilestone != null) {
      final box = await state.read(withClues: false);
      if (box['autoExperiences'] != true) return null;
      final (category: category, statement: statement) = privateMilestone;
      final ref = 'experience:private:${fnv1a64Hex(statement)}';
      if (OutreachState.experienceBlocked(box, ref)) return null;
      final store = db.personalMemoryStore;
      final current = await store.loadState();
      if (!current.readable || current.items.any((m) => m.sourceRef == ref)) {
        return null;
      }
      final names = current.items.map((m) => m.title).toSet();
      var title = category;
      for (var i = 2; names.contains(title); i++) {
        title = '$category $i';
      }
      return LocalAnswer(
        '要把这句作为$category只保存在本机吗？\n「$statement」',
        {
          '只在本机保存这句': () async {
            try {
              await store.save(
                title: title,
                content: statement,
                source: 'conversation',
                sourceRef: ref,
                privacy: MemoryPrivacy.private,
                confirmPrivate: true,
                experienceSource: sourceId,
                experienceGeneration: box['sourceGeneration'] as int? ?? 0,
                automaticExperience: true,
                occurredOn: occurredOn,
              );
              return const LocalAnswer('已将这句保存在本机，可在我的记忆中查看。');
            } on PersonalMemoryException {
              return const LocalAnswer('这次没有保存，请在我的记忆中核对。');
            }
          },
          '不保存': () async => const LocalAnswer('好，这次不保存。'),
        },
        null,
        () async => _expired,
      );
    }
    final recent = _recentExperience;
    if (recent?.startsWith('offer:') == true &&
        recent != 'offer:' &&
        ExperienceFact.comparesOffers(line)) {
      return const LocalAnswer('要比较哪一项？可以说「记住这份工作的底薪两万元」。我会再请你确认，只在本机保存这一项。');
    }
    final payUpdate = await _payUpdate(text, sourceId, recent);
    if (payUpdate != null) return payUpdate;
    final revise =
        recent?.startsWith('offer:') == true &&
        RegExp(r'^(?:刚才?|我)?(?:说错了)?(?:其实)?(?:我)?只(?:是)?过了终面(?:还没收到录用通知)?$')
            .hasMatch(line);
    final decline =
        recent?.startsWith('offer:') == true &&
        RegExp(
          r'^(?:最后)?(?:我)?(?:(?:还是)?(?:没去|放弃了)(?:(?:是)?(?:因为)?(?:还是)?不想(?:常年|长期|每周)?出差)?|因为(?:要)?(?:长期|频繁|每周)?出差(?:所以)?(?:没去|放弃了))$',
        ).hasMatch(line);
    final forget =
        recent != null && const {'把这段经历忘了', '忘掉这段经历', '忘了这件事'}.contains(line);
    final mute =
        recent != null &&
        const {
          '别主动提这段经历',
          '以后别主动提这段经历',
          '这件事以后别主动提',
          '以后别主动提',
          '别主动提',
        }.contains(line);
    if (fact == null && !revise && !decline && !forget && !mute) return null;
    final box = await state.read(withClues: false);
    final store = db.personalMemoryStore;
    final read = await store.loadState();
    if (!read.readable) return const LocalAnswer('暂时无法核对我的记忆。');
    final ref = fact?.key ?? recent!;
    final id = 'experience:$ref';
    final old = read.items.where((m) => m.sourceRef == id).firstOrNull;
    if (old?.occurredOn != null &&
        occurredOn != null &&
        old!.occurredOn != occurredOn) {
      // The same label can refer to another occasion. Do not merge or overwrite it.
      return null;
    }
    final fields =
        fact == null ||
            fact.key == 'offer:' ||
            OutreachState.experienceBlocked(box, id)
        ? const <String, String>{}
        : ExperienceFact.compensation(text.trim(), fact);
    LocalAnswer? privateChoice(PersonalMemory parent) {
      final fresh = Map.of(fields)
        ..removeWhere(
          (key, _) =>
              read.items.any((m) => m.sourceRef == '$id:private:$key') ||
              OutreachState.experienceBlocked(box, '$id:private:$key'),
        );
      return fresh.isEmpty ? null : _payCard(parent, fresh, sourceId, box);
    }

    if (mute && old != null) {
      try {
        await store.save(
          id: old.id,
          expectedRevision: old.revision,
          title: old.title,
          content: old.content,
          enabled: old.enabled,
          allowedUses: old.allowedUses
              .where((u) => u != MemoryUse.proactiveChat)
              .toList(),
        );
        return const LocalAnswer('好，这段经历仍可查看，以后不主动提。');
      } on PersonalMemoryException {
        return const LocalAnswer('未能修改用途，请在我的记忆中核对。');
      }
    }
    if (mute) return null;
    if (forget) {
      try {
        if (old != null) await store.forget(old);
      } on PersonalMemoryException {
        return const LocalAnswer('未能忘记这段经历，请在我的记忆中核对。');
      }
      _recentExperience = null;
      return const LocalAnswer('这段经历已从我的记忆中移除。原聊天保留。');
    }
    LocalAnswer? recall;
    if (fact != null && RegExp(r'^launch:.+:第[二2]版$').hasMatch(ref)) {
      final first = id.substring(0, id.lastIndexOf(':') + 1);
      final previous = read.items
          .where(
            (m) =>
                (m.sourceRef == '$first第一版' || m.sourceRef == '$first第1版') &&
                m.privacy == MemoryPrivacy.ordinary &&
                m.allows(
                  MemoryUse.conversation,
                  now().millisecondsSinceEpoch,
                ) &&
                m.content.startsWith(ref.split(':')[1]) &&
                m.content.contains('版上线了，') &&
                !ExperienceFact.restricted(m.content),
          )
          .singleOrNull;
      if (previous != null) {
        recall = LocalAnswer(
          '第二版也上线了！我记得${previous.content}。这次想怎么庆祝？',
          const {},
          null,
          () async => _expired,
        );
      }
    }
    if (box['autoExperiences'] != true && !revise) return recall;
    if ((revise || decline) && old == null) return null;
    if (old?.source == 'correction' && !revise ||
        old?.source == 'review' ||
        old?.retainedFromChat == true) {
      return recall;
    }
    if (old != null &&
        (old.privacy != MemoryPrivacy.ordinary ||
            memoryExpired(old.expiresAt, now().millisecondsSinceEpoch))) {
      return null;
    }
    if (old != null &&
        fact != null &&
        old.content != fact.content &&
        !fact.content.startsWith('${old.content}，')) {
      if (fact.hasStableIdentity &&
          fact.content == fact.eventOnly &&
          old.content.startsWith('${fact.eventOnly}，')) {
        try {
          await store.linkExperienceSource(
            old,
            sourceId,
            box['sourceGeneration'] as int? ?? 0,
          );
        } on PersonalMemoryException {
          return recall;
        }
        _recentExperience = ref;
      }
      return recall;
    }
    final content = revise
        ? '只通过了终面，尚未收到录用通知'
        : decline
        ? '${old!.content.split("；后来").first}；后来放弃了这次机会${line.contains("出差") ? "，当时不想长期出差" : ""}'
        : fact!.content;
    if (old != null && old.content == content) {
      if (fact?.hasStableIdentity == true && !revise && !decline) {
        try {
          await store.linkExperienceSource(
            old,
            sourceId,
            box['sourceGeneration'] as int? ?? 0,
          );
        } on PersonalMemoryException {
          return recall;
        }
      }
      _recentExperience = ref;
      return privateChoice(old) ?? recall;
    }
    if (old != null &&
        !revise &&
        !decline &&
        (ref == 'offer:' || old.content.contains('；后来'))) {
      return null;
    }
    try {
      final saved = await store.save(
        id: old?.id,
        expectedRevision: old?.revision,
        title: revise
            ? '${ref.substring('offer:'.length)}终面'
            : old?.title ?? fact!.title,
        content: content,
        source: revise ? 'correction' : 'conversation',
        experienceGeneration: box['sourceGeneration'] as int? ?? 0,
        sourceRef: id,
        experienceSource: sourceId,
        automaticExperience: !revise,
        allowedUses: const [],
        enabled: false,
        occurredOn: old == null ? occurredOn : null,
        clearOccurrenceDate: revise,
      );
      _recentExperience = ref;
      if (revise) return const LocalAnswer('已纠正这段经历。');
      if (celebrate && box['quietExperienceSave'] != true) {
        return LocalAnswer('${saved.title}，这一刻我记住了。');
      }
      return privateChoice(saved) ?? recall;
    } on PersonalMemoryException {
      if (revise) return const LocalAnswer('这次没能保存纠正，请在我的记忆中核对。');
    }
    return null;
  }

  // A correction requires the exact field and a fresh, explicit choice.
  // The card contains labels only. Values live only in its one-shot closures.
  LocalAnswer _payCard(
    PersonalMemory parent,
    Map<String, String> fields,
    String sourceId,
    Map<String, dynamic> box, {
    PersonalMemory? previous,
  }) {
    final correcting = previous != null;
    return LocalAnswer(
      correcting
          ? '要用这次说的数值更正这一项吗？更正后只在本机保存。'
          : '收到录用通知是件值得高兴的事。可以选一项待遇，只保存在本机。',
      {
        for (final entry in fields.entries)
          '${correcting ? '只更正' : '只保存'}${entry.key}': () async {
            try {
              await db.personalMemoryStore.save(
                id: previous?.id,
                expectedRevision: previous?.revision,
                title: previous?.title ?? '${parent.title} · ${entry.key}',
                content: '${entry.key}${entry.value}',
                source: 'conversation',
                sourceRef: '${parent.sourceRef}:private:${entry.key}',
                privacy: MemoryPrivacy.private,
                confirmPrivate: true,
                allowedUses: const [],
                experienceSource: sourceId,
                experienceGeneration: box['sourceGeneration'] as int? ?? 0,
                automaticExperience: true,
                requiredExperience: (id: parent.id, revision: parent.revision),
              );
              return LocalAnswer('已把${entry.key}保存到本机，可在我的记忆中查看。');
            } on PersonalMemoryException {
              return const LocalAnswer('这次没有保存，请在我的记忆中核对。');
            }
          },
        '不保存待遇': () async => const LocalAnswer('好，这次不保存待遇。'),
      },
      null,
      () async => _expired,
    );
  }

  Future<LocalAnswer?> _payUpdate(
    String text,
    String sourceId,
    String? recent,
  ) async {
    final match = RegExp(
      r'^(忘掉|忘记|删除|撤回|更正|纠正|改正|记住|保存)(?:我)?(?:之前保存的|这份工作的)?(?:([一-龥A-Za-z0-9]{1,16}公司)的)?(?:录用通知的)?'
      '(${ExperienceFact.payFields})(?:改为|改成|是|为|[：:])?([^。！!]*)[。！!]?\$',
    ).firstMatch(text.trim());
    if (match == null) return null;
    final ref = match[2] == null ? recent : 'offer:${match[2]}';
    const missing = LocalAnswer('暂时无法确定是哪一项，请在我的记忆中核对。');
    if (ref == null || !ref.startsWith('offer:') || ref == 'offer:') {
      return missing;
    }
    final name = match[3]!;
    final store = db.personalMemoryStore;
    final read = await store.loadState();
    final id = 'experience:$ref';
    final old = read.items
        .where(
          (m) =>
              m.sourceRef == '$id:private:$name' &&
              m.privacy == MemoryPrivacy.private,
        )
        .singleOrNull;
    final adding = const {'记住', '保存'}.contains(match[1]);
    if (!read.readable || !adding && old == null) return missing;
    if (adding && old != null) {
      return const LocalAnswer('已经有这项待遇了。如果需要修改，请说「更正」和新的数值。');
    }
    if (const {'忘掉', '忘记', '删除', '撤回'}.contains(match[1])) {
      if (match[4]!.isNotEmpty) return missing;
      try {
        await store.forget(old!);
        return LocalAnswer('已删除$name，其他记录保留。');
      } on PersonalMemoryException {
        return const LocalAnswer('暂时无法确认删除，请在我的记忆中核对。');
      }
    }
    final field = ExperienceFact.payField(name + match[4]!);
    final parent = read.items.where((m) => m.sourceRef == id).singleOrNull;
    final box = await state.read(withClues: false);
    if (field == null ||
        ExperienceFact.excluded.hasMatch(text) ||
        parent == null ||
        parent.source != 'conversation' ||
        parent.retainedFromChat ||
        parent.privacy != MemoryPrivacy.ordinary ||
        OutreachState.experienceBlocked(box, '$id:private:$name') ||
        box['autoExperiences'] != true ||
        memoryExpired(parent.expiresAt, now().millisecondsSinceEpoch)) {
      return missing;
    }
    _recentExperience = ref;
    return _payCard(parent, {name: field.value}, sourceId, box, previous: old);
  }

  Future<LocalAnswer?> _experience(String line, String sourceId) async {
    if (RegExp(
      r'^(?:我)?(?:只是最近加班现在忙完了|(?:最近|之前|上次)?(?:因为)?加班(?:影响了|导致|耽误了)(?:晚上|晚间)?(?:英语学习|学英语)(?:改期)?)$',
    ).hasMatch(line)) {
      if (line.contains('只是')) {
        await state.edit((b) => b['englishCorrection'] = dayOf(now()));
      }
      if (line.contains('只是') && !_englishContext) {
        return const LocalAnswer('明白了，不能把那段时间的安排当作你的长期偏好。');
      }
      if (line.contains('只是')) return _tomorrow(removeTrend: true);
      final sourceBox = await state.read(withClues: false);
      return LocalAnswer('要把加班曾影响晚间英语学习这段经历保存在本机，仅用于相关日程建议吗？', {
        '仅这次使用': () async => const LocalAnswer('这次不保存。'),
        '保存并用于日程建议': () async {
          try {
            await db.personalMemoryStore.save(
              title: '英语学习改期经历',
              content: '加班曾影响晚间英语学习',
              source: 'conversation',
              sourceRef: 'self:english-overtime',
              allowedUses: [MemoryUse.scheduleSuggestion],
              experienceSource: sourceId,
              experienceGeneration: sourceBox['sourceGeneration'] as int? ?? 0,
            );
          } on PersonalMemoryException catch (error) {
            if (error.code == 'stale') return _expired;
            return const LocalAnswer('这次未保存，请在我的记忆中核对。');
          }
          return const LocalAnswer('已保存在我的记忆中，可以随时纠正、停用或忘记。');
        },
      });
    }
    if (RegExp(r'^以后别(?:再|主动)?提英语改期(?:的事)?了?$').hasMatch(line)) return _mute();
    if (line == '跟加班无关' || line == '忘掉英语改期经验' || line == '撤回英语改期许可') {
      final memory = await _reason();
      if (memory == null) return const LocalAnswer('没有可用的这条经历。');
      return _revoke(
        memory,
        line.startsWith('忘')
            ? 'forget'
            : line.startsWith('跟')
            ? 'correct'
            : 'revoke',
      );
    }
    if (line == '查看英语改期经历' || line == '上次为什么改期') {
      final m = await _reason();
      return LocalAnswer(m?.content ?? '没有可用的原因记录。');
    }
    if (RegExp(r'^明天(?:帮我)?(?:找|安排|留)(?:个)?半小时(?:学英语|英语学习)$').hasMatch(line)) {
      return _tomorrow();
    }
    if (RegExp(r'^下周.*(?:英语照旧|英语学习照旧|这次照旧|不用调整)$').hasMatch(line)) {
      return const LocalAnswer('好，原安排不变。');
    }
    if (!RegExp(
      r'^(我)?下周(?:我)?(?:可能|又要|要|可能要)?(?:赶项目)?(?:晚上|晚间)(?:可能|可能要|要|又要|都要)?(?:加班|赶项目)了?$',
    ).hasMatch(line)) {
      return null;
    }
    if ((await PlanView.read(db, now(), withMemory: true)).english.isEmpty) {
      return const LocalAnswer('知道了，下周的安排先保持原样。');
    }
    return _english();
  }

  bool get _englishContext => _last?.text.contains('英语') == true;
  Future<PersonalMemory?> _reason() async {
    final links = OutreachState.experiences(await state.read(withClues: false));
    if (links.isEmpty) return null;
    final read = await db.personalMemoryStore.loadState();
    return read.items
        .where(
          (m) =>
              links.containsKey(m.id) &&
              m.sourceRef == 'self:english-overtime' &&
              m.source == 'conversation' &&
              m.privacy == MemoryPrivacy.ordinary &&
              m.content == '加班曾影响晚间英语学习' &&
              m.allows(
                MemoryUse.scheduleSuggestion,
                now().millisecondsSinceEpoch,
              ),
        )
        .firstOrNull;
  }

  Future<LocalAnswer> _mute() async {
    await state.edit((b) => b['stopEnglish'] = true);
    return const LocalAnswer('以后不会主动提英语改期。你仍然可以自己查看。');
  }

  Future<LocalAnswer> _revoke(PersonalMemory m, String mode) async {
    if (mode == 'forget') {
      await db.personalMemoryStore.forget(m);
    } else {
      await db.personalMemoryStore.save(
        id: m.id,
        expectedRevision: m.revision,
        title: m.title,
        content: mode == 'correct' ? '已纠正，改期原因未确认' : m.content,
        source: mode == 'correct' ? 'correction' : m.source,
        privacy: m.privacy,
        allowedUses: mode == 'correct'
            ? []
            : m.allowedUses
                  .where((u) => u != MemoryUse.scheduleSuggestion)
                  .toList(),
        enabled: mode != 'correct' && m.enabled,
      );
    }
    return const LocalAnswer('这条经历不再用于建议。已确认的日程不变。');
  }

  Future<LocalAnswer> _english({
    List<Move>? offered,
    Set<String> selected = const {},
    bool show = false,
    bool why = false,
    bool dates = false,
  }) async {
    final v = await PlanView.read(db, now(), withMemory: true);
    final reason = v.experience;
    if (reason == null || v.english.isEmpty) return _expired;
    final lines = <String>[], actions = <String, LocalAction>{};
    final moves = show || offered != null ? v.englishMoves : <Move>[];
    final changed =
        offered != null &&
        stamp([
              for (final m in offered) [m.version, m.start],
            ]) !=
            stamp([
              for (final m in moves) [m.version, m.start],
            ]);
    final chosen = changed ? <String>{} : selected;
    if (changed) lines.add('原方案已变化，请重新选择。');
    if (why) {
      lines.add('你之前说加班影响了晚间英语学习。下周只是可能冲突。');
      final evidence = v.evidence;
      if (evidence.length >= 3) {
        lines.add(
          '近四周有 ${evidence.length} 次晚间英语安排，其中 ${evidence.where((e) => e.current != e.original).length} 次改过时间。不能断定每次都因加班。',
        );
        if (dates) {
          lines.addAll(
            evidence.map((e) => '${e.date}  ${e.original} → ${e.current}'),
          );
        }
        actions[dates ? '收起日期' : '查看日期'] = () => _english(
          why: true,
          dates: !dates,
          offered: offered == null ? null : moves,
          selected: chosen,
        );
      }
      actions['回到调整方案'] = () =>
          _english(offered: offered == null ? null : moves, selected: chosen);
      actions['跟加班无关'] = () => _revoke(reason, 'correct');
      actions['忘掉这段经历'] = () => _revoke(reason, 'forget');
      actions['撤回许可'] = () => _revoke(reason, 'revoke');
    } else {
      if (!show && offered == null) {
        lines.add('下周晚上的英语学习可能碰上加班。要看看早上的空档吗？');
        actions['看看早上'] = () => _english(show: true);
      } else {
        if (moves.isEmpty) lines.add('没有合适的早晨空档，保持原安排。');
        for (final m in moves) {
          final e = m.event;
          final label =
              '${chosen.contains(e.id) ? "✓ " : ""}${e.startDate}  ${e.startTime} → ${clockText(m.start)}–${clockText(m.end)}';
          actions[label] = () {
            final next = {...chosen};
            if (!next.add(e.id)) next.remove(e.id);
            return _english(offered: moves, selected: next);
          };
        }
        if (moves.isNotEmpty) lines.add('勾选想调整的日期，没选的保持原样。');
        if (chosen.isNotEmpty) {
          actions['确认调整'] = () async {
            late List<ScheduleEvent> saved;
            final ok = await ScheduleCommands(db.scheduleStore).confirmMoves(
              db,
              moves,
              chosen,
              now,
              onCommitted: (rows) => saved = rows,
            );
            if (!ok) return _english(show: true);
            return LocalAnswer(
              '已调整 ${chosen.length} 次英语学习\n${moves.where((m) => chosen.contains(m.event.id)).map((m) => "${m.event.startDate} ${clockText(m.start)}").join("、")}',
              {'撤销调整': () => _undo(moves, saved)},
            );
          };
        }
      }
      actions['怎么想到的？'] = () => _english(
        why: true,
        offered: show || offered != null ? moves : null,
        selected: chosen,
      );
    }
    actions['这回先不改'] = () async => _stop;
    actions['以后别主动提'] = _mute;
    return LocalAnswer(lines.join('\n'), actions);
  }

  Future<LocalAnswer> _tomorrow({
    bool why = false,
    bool dates = false,
    bool removeTrend = false,
  }) async {
    final v = await PlanView.read(db, now(), withMemory: true);
    final day = dayOf(plusDays(now(), 1));
    final correction = v.box['englishCorrection'] as String?;
    final evidence = v.evidence
        .where((e) => correction == null || e.date.compareTo(correction) > 0)
        .toList();
    final moved = evidence.where((e) => e.current != e.original).length;
    final trend =
        v.allowed && !removeTrend && v.box['stopEnglish'] != true && moved >= 3;
    final actions = <String, LocalAction>{};
    for (final prefer in [480, 1200]) {
      final start = v.studySlots(day, prefer).firstOrNull;
      if (start == null) continue;
      actions['试试 ${clockText(start)}'] = () async => LocalAnswer(
        '明天 ${clockText(start)}–${clockText(start + 30)} 学英语，确认后才写入。',
        {
          '确认安排': () async {
            final ok = await ScheduleCommands(db.scheduleStore).addStudySlot(
              db,
              day,
              start,
              v.box['epoch'],
              v.evidenceVersion,
              now,
            );
            if (ok) return const LocalAnswer('已安排这一次英语学习。');
            return LocalAnswer(_expired.text, {
              '重新查看空档': () => _tomorrow(removeTrend: true),
            });
          },
          '换个时间': () => _tomorrow(removeTrend: removeTrend),
          '先不排了': () async => _stop,
        },
      );
    }
    if (actions.isEmpty) return const LocalAnswer('没有能确认的半小时空档，请检查日程和查阅许可。');
    if (trend) {
      if (why) {
        actions[dates ? '收起日期' : '查看日期'] = () =>
            _tomorrow(why: true, dates: !dates);
      } else {
        actions['你怎么知道的？'] = () => _tomorrow(why: true);
        actions['为什么建议早上'] = () => _tomorrow(why: true);
      }
      actions['以后别主动提'] = _mute;
    }
    final text = !trend
        ? '看看明天学英语的空档。'
        : why
        ? '近四周 ${evidence.length} 次晚间英语安排中有 $moved 次改了时间。'
        : '最近晚上学英语好几次都得挪时间。明早要不要试试？';
    return LocalAnswer(
      [
        text,
        if (trend && dates)
          for (final e in evidence) '${e.date}  ${e.original} → ${e.current}',
      ].join('\n'),
      actions,
    );
  }
}
