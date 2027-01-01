part of 'chat_controller.dart';

const _scheduleChanged = '日程已被修改或删除，请重新核对。';

extension _ActionPreview on ChatController {
  Future<List<ScheduleEvent>> _schedules() => const ScheduleQueryTool().readAll(
    _deviceRef.read(toolServicesProvider).scheduleCommands!,
  );

  Future<bool> _sameSchedule(ScheduleEvent target) async {
    final events = await _schedules();
    return events.any(
      (e) => e.id == target.id && sameRaw(e.toMap(), target.toMap()),
    );
  }

  // 序号严格对应刚展示的列表，选取与版本检查均不需要请求模型。
  Future<bool> _selectCandidate(
    ChatEntry entry,
    _Draft prior,
    int generation,
  ) async {
    final match = RegExp(r'^第?([0-9零一二三四五六七八九十百]+)(?:个|条|场|盒|件|晚|项)?[。！!]?$')
        .firstMatch(entry.text.trim());
    if (match == null) return false;
    final number = match[1]!;
    final n =
        int.tryParse(number) ??
        (number.length == 1 ? '一二三四五六七八九十'.indexOf(number) + 1 : 0);
    final id = entry.id;
    _lockedLocal.add(id);
    if (_localOnlyTurns.contains(prior.userId)) _localOnlyTurns.add(id);
    _update(id, (e) => e.copyWith(status: ChatStatus.done));
    if (entry.voiceStatus != null) _persistVoiceEntry(_find(id)!);
    final candidates = prior.candidates!;
    if (n < 1 || n > candidates.length) {
      _appendAgentReply('请从刚才的列表中选择序号。', private: true);
      _draft = prior.withUser(id);
      return true;
    }
    _draft = null;
    final pool = _submittedPools[id];
    bool active() =>
        !_turnCancelled(id, generation: generation) &&
        pool != null &&
        pool.allowsAction(prior.scope!) &&
        pool.sameTargets(_deviceRef.read(modelPoolProvider), [
          pool.actionCapability,
        ]);
    if (!active()) return true;
    try {
      await _businessDraft(
        entry,
        prior.draft!,
        generation,
        active,
        selected: candidates[n - 1],
      );
    } on Object {
      if (active()) _appendAgentReply('没能核对所选记录，没有修改。', private: true);
    }
    return true;
  }

  Future<void> _businessDraft(
    ChatEntry entry,
    ActionDraft draft,
    int generation,
    bool Function() active, {
    _Choice? selected,
    List<_Choice>? choices,
  }) async {
    void askUser(String text, {List<_Choice>? candidates}) {
      _appendAgentReply(text, private: true);
      _draft = _Draft(
        _deviceHistory.last.id,
        entry.id,
        draft: draft,
        candidates: candidates,
      );
    }

    if (draft is _TaskDraft) {
      await _taskPlan(entry, draft, active, generation, selected);
      return;
    }
    if (draft is _BudgetDraft) {
      final resolved = await _resolveBudget(entry, draft, active, selected);
      if (resolved == null || !active()) return;
      draft = resolved;
    }
    if (draft is _HealthDraft) {
      final resolved = await _resolveHealth(
        entry,
        draft,
        active,
        generation,
        selected,
        choices,
      );
      if (resolved == null || !active()) return;
      draft = resolved;
    }
    if (draft is _RecordDraft) {
      final resolved = await _resolveRecord(
        entry,
        draft,
        active,
        selected,
        choices,
      );
      if (resolved == null || !active()) return;
      draft = resolved;
    }
    if (draft is ScheduleDraft && draft.targetTitle != null) {
      var event = selected?.event;
      if (event == null) {
        final events = await _schedules();
        if (!active()) return;
        final title = draft.targetTitle;
        final hits = events.where((e) => e.title == title).take(11).toList();
        if (hits.isEmpty || hits.length > 10) {
          _appendAgentReply(
            hits.isEmpty ? '没有找到同名日程，未做修改。' : '同名日程超过十场，请到日程详情选择。',
            private: true,
          );
          return;
        }
        if (hits.length > 1) {
          final labels = [
            for (final (i, e) in hits.indexed)
              '${i + 1}. ${e.title} · ${e.startDate} ${e.startTime ?? "全天"} ${e.location ?? ""}',
          ];
          askUser(
            '请按序号选择要修改的日程。\n${labels.join("\n")}',
            candidates: [
              for (final e in hits)
                _Choice(e.id, e.title, e.updatedAt, event: e),
            ],
          );
          return;
        }
        event = hits.single;
      }
      if (!const {null, 'none'}.contains(event.repeat)) {
        _appendAgentReply('重复日程请在详情中核对修改范围，没有改动。', private: true);
        return;
      }
      draft = draft.bind(event);
    }
    if (draft is ScheduleDraft && draft.target != null) {
      final same = await _sameSchedule(draft.target!);
      if (!active()) return;
      if (!same) {
        _appendAgentReply(_scheduleChanged, private: true);
        return;
      }
    }
    final plan = draft.check(_deviceRef.read(briefingClockProvider)());
    if (plan.question case final question?) return askUser(question);
    final spec = _deviceRef.read(toolRegistryProvider).byId(draft.action);
    if (spec == null ||
        !validateAgainstSchema(spec.jsonSchema, plan.args).isValid) {
      return askUser('当前工具无法完整处理这些设置，请核对。');
    }
    final summary = switch (draft) {
      ScheduleDraft d => d.preview(plan),
      LedgerDraft d => d.preview(plan),
      _RecordDraft d => d.preview(plan),
      _HealthDraft d => d.preview(plan),
      _BudgetDraft d => d.preview(plan),
      _ => throw const FormatException(),
    };
    _previewWrites(
      entry,
      [(draft.action, plan.args, summary)],
      generation,
      draft: draft,
    );
  }
}
