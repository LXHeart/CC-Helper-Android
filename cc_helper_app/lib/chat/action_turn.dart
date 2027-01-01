part of 'chat_controller.dart';

typedef _ActionTurnInput = ({
  ModelPoolConfig pool,
  ActionScope scope,
  _Draft? editing,
  DateTime submittedAt,
});

class _ActionUnavailable implements Exception {
  const _ActionUnavailable();
}

extension _ActionTurn on ChatController {
  // 只区分用途，不从原句提取标题、时间或提醒参数。其他业务仍用原有入口。
  ActionScope? _actionScope(ChatEntry entry, _Draft? prior) {
    final pool = _submittedPools[entry.id];
    if (pool == null || !pool.hasAiActions || entry.attachments.isNotEmpty) {
      return null;
    }
    final words = entry.text;
    if (LocalCommand.cancel(words) ||
        LocalCommand.accept(words) ||
        focusedMaterialTask(words) != null ||
        NotesIntentGate.detect(words).authorized ||
        _preferenceRequest.hasMatch(words) ||
        _memoryQuery.hasMatch(words) ||
        BriefingChange.matches(words) ||
        _discussion.hasMatch(words) ||
        _explicitTool.hasMatch(words) &&
            pool.actionCapability != AiCapability.tools) {
      return null;
    }
    final draft = prior?.draft;
    return actionTopic(
      pool,
      words,
      prior: prior?.scope,
      missingTitle:
          draft?.missing == 'title' ||
          draft is _RecordDraft && draft.needsAnswer ||
          draft is _HealthDraft && draft.needsAnswer ||
          draft is _BudgetDraft && draft.needsAnswer ||
          draft is _TaskDraft && draft.check(draft.anchor).question != null ||
          draft is _KitDraft && draft.missing != null ||
          (draft is ReminderDraft || draft is ScheduleDraft) &&
              draft?.action != 'alarm.set' &&
              !draft!.fields.containsKey('title'),
    );
  }

  Future<void> _startActionTurn(
    ChatEntry entry,
    _Draft? prior,
    int generation,
    DateTime submittedAt,
    ActionScope scope,
  ) async {
    final id = entry.id;
    final pool = _submittedPools[id]!;
    final cap = pool.actionCapability;
    _dispatchTasks[id] = cap;
    _lockedLocal.add(id);
    if (entry.voiceStatus != null) _activeVoiceTurns.add(id);
    final editing = prior?.scope == scope ? prior : null;
    _draft = null;
    _clearLocal();
    final restricted = _localOnlyTurns.contains(id) && pool.hasCloudModel(cap);
    final changed = !pool.sameTargets(_deviceRef.read(modelPoolProvider), [
      cap,
    ]);
    final sensitive = ChatRuleEngine.matchesSecret(entry.text);
    if (restricted || sensitive || changed) {
      _update(id, (e) => e.copyWith(status: ChatStatus.done));
      if (entry.voiceStatus != null) _persistVoiceEntry(_find(id)!);
      _activeVoiceTurns.remove(id);
      if (!changed &&
          !sensitive &&
          editing == null &&
          !_explicitTool.hasMatch(entry.text)) {
        await _offlineAction(
          entry,
          scope,
          submittedAt,
          generation,
          () => !_turnCancelled(id, generation: generation),
        );
      } else {
        if (editing?.pendingId case final old?) _cancelConfirmation(old);
        _appendAgentReply(
          changed ? _changedTarget : '本次未发送，没有保存。请在本机手动设置。',
          private: true,
        );
      }
      return;
    }
    _editingReminder = editing?.pendingId;
    try {
      await _deviceChat(
        entry,
        const {},
        generation,
        null,
        capability: cap,
        actionInput: (
          pool: pool,
          scope: scope,
          editing: editing,
          submittedAt: submittedAt,
        ),
      );
    } finally {
      if (_isCurrentLifecycle(generation)) _editingReminder = null;
    }
  }

  Future<void> _offlineAction(
    ChatEntry entry,
    ActionScope scope,
    DateTime submittedAt,
    int generation,
    bool Function() active,
  ) async {
    if (scope == ActionScope.task || scope == ActionScope.kit) {
      _appendAgentReply(
        scope == ActionScope.task
            ? '未能核对定时任务，未执行。请在定时任务中心操作。'
            : '未能理解计算请求，请打开工具箱直接使用。',
        private: true,
      );
      return;
    }
    if (scope == ActionScope.budget || scope == ActionScope.subscription) {
      _appendAgentReply('本机无法核对这次请求，请在数据中心查看或设置预算和订阅。', private: true);
      return;
    }
    if (scope == ActionScope.habit ||
        scope == ActionScope.weight ||
        scope == ActionScope.sleep) {
      final focus = _businessIntent(entry.text, null);
      if (focus != null &&
          focus.kind ==
              switch (scope) {
                ActionScope.habit => _Kind.water,
                ActionScope.weight => _Kind.weight,
                _ => _Kind.sleep,
              }) {
        await _runBusiness(entry, focus, active, generation);
        return;
      }
      final query = LocalCommand.query(entry.text);
      if (query != null && scope.actions.contains(query.$1)) {
        await _deviceExecute(entry, query.$1, query.$2, active);
      } else {
        _appendAgentReply('本机无法核对这次请求，请手动记录。', private: true);
      }
      return;
    }
    if (scope == ActionScope.notes || scope == ActionScope.expiry) {
      final focus = _businessIntent(entry.text, null);
      if (focus != null &&
          focus.kind ==
              (scope == ActionScope.notes ? _Kind.notes : _Kind.expiry)) {
        await _runBusiness(entry, focus, active, generation);
        return;
      }
      final row = scope == ActionScope.notes
          ? LocalCommand.writing(entry.text)
          : LocalCommand.query(entry.text);
      if (row != null && row.$1 == 'notes.add') {
        _previewWrites(entry, [row], generation);
      } else if (row != null && row.$1 == 'expiry.query') {
        await _deviceExecute(entry, row.$1, row.$2, active);
      } else {
        _appendAgentReply('本机没能完整理解这次请求，未保存。请手动核对。', private: true);
      }
      return;
    }
    if (scope == ActionScope.ledger) {
      final meal = LocalCommand.meal(entry.text, submittedAt);
      final rows = meal != null
          ? [meal]
          : LocalCommand.expenses(
              entry.text,
              _deviceRef.read(ruleEngineProvider),
            );
      if (rows != null && rows.length == 1) {
        _previewWrites(entry, rows, generation);
      } else {
        _appendAgentReply('本机无法完整核对这笔账，请手动记账。', private: true);
      }
      return;
    }
    final request = ReminderRequest.draft(entry.text);
    if (request == null || scope == ActionScope.schedule && !request.schedule) {
      _appendAgentReply('本机未能识别完整安排，请补充事项和时间，或手动添加。', private: true);
      return;
    }
    await _reminderPlan(entry, request.startingAt(submittedAt), active, null);
  }

  Future<void> _modelAction(
    ChatEntry entry,
    _ActionTurnInput input,
    int generation,
    bool Function() active,
    void Function(ModelCallStatus) report,
  ) async {
    final (:pool, :editing, :submittedAt, :scope) = input;
    final cap = pool.actionCapability;
    final local = pool.localFor(cap);
    final instruction = switch (scope) {
      ActionScope.reminder when local != null =>
        editing == null
            ? localReminderInstruction
            : localReminderEditInstruction,
      ActionScope.reminder => reminderInstruction,
      ActionScope.schedule => scheduleInstruction,
      ActionScope.ledger => ledgerInstruction,
      ActionScope.notes => _noteInstruction,
      ActionScope.expiry => _itemInstruction,
      ActionScope.habit => _habitInstruction,
      ActionScope.weight => _weightInstruction,
      ActionScope.sleep => _sleepInstruction,
      ActionScope.budget => _budgetInstruction,
      ActionScope.subscription => _subscriptionInstruction,
      ActionScope.task => _taskInstruction,
      ActionScope.kit => _kitInstruction,
    };
    final id = entry.id;
    final clock = _deviceRef.read(briefingClockProvider);
    final old = editing?.pendingId;
    var cardId =
        _cardEntryByConfirmation[old]?.entryId ?? editing?.replacingCard;
    bool valid() =>
        active() && pool.sameTargets(_deviceRef.read(modelPoolProvider), [cap]);
    void keep(ActionDraft draft, String text) {
      _appendAgentReply(text, private: true);
      _draft = _Draft(
        _deviceHistory.last.id,
        id,
        draft: draft,
        replacingCard: cardId,
        candidates: editing?.candidates,
        saved: editing?.saved ?? false,
      );
    }

    // 等待模型时冻结旧卡。用户仍可点取消，迟到的回复不能恢复已取消的操作。
    bool stillEditing() =>
        old == null ||
        _deviceRef.read(confirmationRegistryProvider).byId(old) != null;
    void retire() {
      if (old != null) _cancelConfirmation(old);
    }

    Future<void> unavailable() async {
      if (!valid() || !stillEditing()) return;
      if (editing != null) {
        retire();
        keep(editing.draft!, '本次未能理解改动，已暂停原卡。请重试或取消。');
      } else if (_explicitTool.hasMatch(entry.text)) {
        _appendAgentReply('工具模型不可用，本次未执行。', private: true);
      } else {
        await _offlineAction(entry, scope, submittedAt, generation, valid);
      }
    }

    final Map<String, dynamic> result;
    try {
      if (local != null) {
        final models = await _deviceRef.read(activeModelsProvider.future);
        if (!valid()) return;
        if (!models.contains(local)) throw const _ActionUnavailable();
        if (entry.text.runes.length > 1000) {
          report(ModelCallStatus.blocked);
          _appendAgentReply(_tooLong, private: true);
          return;
        }
        final runtime = _deviceRef.read(localRuntimeProvider);
        final output = await runtime
            .generate(
              '<|im_start|>system\n$instruction<|im_end|>\n<|im_start|>user\n${_safePrompt(entry.text)}<|im_end|>\n<|im_start|>assistant\n',
              [],
              (_) {},
            )
            .timeout(
              const Duration(seconds: 60),
              onTimeout: () {
                if (valid()) unawaited(runtime.cancel());
                throw TimeoutException('action');
              },
            );
        if (!valid()) return;
        final parsed = SpecialInference.parse(output);
        result = scope == ActionScope.reminder
            ? localReminderResult(parsed, editing: editing != null)
            : parsed;
      } else {
        result = await _special
            .request(
              client: _deviceRef.read(llmClientProvider),
              pool: pool,
              capability: cap,
              input: entry.text,
              operationId: id,
              active: valid,
              scope: scope,
              instruction: cap == AiCapability.tools
                  ? '只调用一次 propose_${scope.name}，以参数提交以下对象，不返回文字。\n$instruction'
                  : instruction,
            )
            .timeout(
              const Duration(seconds: 60),
              onTimeout: () {
                if (valid()) _cancelSpecial();
                throw TimeoutException('action');
              },
            );
      }
    } on Object catch (error) {
      if (error is _ActionUnavailable ||
          error is TimeoutException ||
          error is PlatformException ||
          error is Network ||
          error is Timeout ||
          error is NoKey) {
        report(
          error is _ActionUnavailable
              ? ModelCallStatus.unavailable
              : error is TimeoutException
              ? ModelCallStatus.timedOut
              : ModelCallStatus.failed,
        );
        return unavailable();
      }
      rethrow;
    }
    if (!valid() || !stillEditing()) return;
    final kind = result['kind'];
    if (kind == 'none' || kind == 'unsupported') {
      if (result.length != 1) throw const FormatException();
      if (editing != null &&
          (kind == 'unsupported' || scope == ActionScope.task)) {
        retire();
      }
      _appendAgentReply(
        kind == 'none' ? '未执行操作。' : '这次的要求无法完整处理，请分开说明或手动设置。',
        private: true,
      );
      return;
    }
    final previous = editing?.draft;
    if (kind == 'patch' && editing?.saved == true && previous is _HealthDraft) {
      _appendAgentReply(previous.savedMessage, private: true);
      _draft = editing!.withUser(id);
      return;
    }
    if (scope == ActionScope.task &&
        editing?.saved == true &&
        kind == 'patch') {
      _appendAgentReply('已保存的定时任务请到定时任务中心修改，没有重新创建。', private: true);
      return;
    }
    final draft = switch (scope) {
      ActionScope.task => _TaskDraft.decode(result, submittedAt, editing),
      ActionScope.kit => _KitDraft.decode(
        result,
        submittedAt,
        previous as _KitDraft?,
      ),
      ActionScope.reminder => ReminderDraft.decode(
        result,
        submittedAt,
        previous: previous as ReminderDraft?,
        explicitReminder: entry.text.contains('提醒我'),
        explicitAdvance: ReminderRequest.mentionsAdvance(entry.text),
      ),
      ActionScope.notes || ActionScope.expiry => _RecordDraft.decode(
        result,
        submittedAt,
        scope,
        editing,
        _deviceRef.read(toolServicesProvider).noteMaxTags,
      ),
      ActionScope.habit ||
      ActionScope.weight ||
      ActionScope.sleep => _HealthDraft.decode(
        result,
        submittedAt,
        scope,
        previous as _HealthDraft?,
      ),
      ActionScope.budget || ActionScope.subscription => _BudgetDraft.decode(
        result,
        submittedAt,
        scope,
        previous as _BudgetDraft?,
      ),
      ActionScope.ledger => LedgerDraft.decode(
        result,
        submittedAt,
        previous: previous as LedgerDraft?,
      ),
      ActionScope.schedule => ScheduleDraft.decode(
        result,
        submittedAt,
        previous: previous as ScheduleDraft?,
      ),
    };
    if (!scope.actions.contains(draft.action)) throw const FormatException();
    if (draft is _KitDraft) {
      await _calculate(entry, draft, valid);
      return;
    }
    if (draft is _TaskDraft) retire();
    if (draft is _TaskDraft ||
        draft is ScheduleDraft ||
        draft is LedgerDraft ||
        draft is _RecordDraft ||
        draft is _BudgetDraft ||
        draft is _HealthDraft) {
      await _businessDraft(
        entry,
        draft,
        generation,
        valid,
        choices: editing?.candidates,
      );
      return;
    }
    if (kind == 'propose') {
      cardId = null;
    } else {
      retire();
    }
    final plan = draft.check(clock());
    if (plan.question case final question?) {
      keep(draft, question);
      return;
    }
    final spec = _deviceRef.read(toolRegistryProvider).byId(draft.action);
    if (spec == null ||
        !validateAgainstSchema(spec.jsonSchema, plan.args).isValid) {
      keep(draft, '当前工具无法完整处理这些设置，请核对。');
      return;
    }
    if (draft.action == 'alarm.set') {
      final when = plan.remindAt!;
      final day = plan.args.containsKey('days') ? '每天' : todayIso(when);
      final time = when.toIso8601String().substring(11, 16);
      _previewWrites(
        entry,
        [(draft.action, plan.args, '独立闹钟 · $day $time ${plan.args["label"]}')],
        generation,
        draft: draft,
      );
      return;
    }
    final status = await _deviceExecute(
      entry,
      draft.action,
      plan.args,
      valid,
      replaceCardId: cardId,
    );
    if (!valid()) return;
    final pending = _latestPending();
    if (status != ToolStatus.confirmPending || pending?.messageId != id) {
      _draft = _Draft(
        _deviceHistory.last.id,
        id,
        draft: draft,
        replacingCard: cardId,
      );
      return;
    }
    final token = pending!.confirmationId;
    _reminderGuards[token] = draft;
    _draft = _Draft(
      _cardEntryByConfirmation[token]!.entryId,
      id,
      draft: draft,
      pendingId: token,
    );
  }
}
