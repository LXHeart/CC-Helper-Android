part of 'chat_controller.dart';

/// 每个对话控制器持有一个投递器。只经回调读当前生命周期和更新消息。
class ChatDeliveryCoordinator {
  /// 由控制器提供会话状态与写入回调。
  ChatDeliveryCoordinator({
    required this.ref,
    required this.generation,
    required this.isCurrent,
    required this.foreground,
    required this.hasPendingSends,
    required this.readState,
    required this.find,
    required this.append,
    required this.replace,
    required this.suggest,
    required this.observeOpen,
  });

  /// 当前会话的依赖。
  final Ref ref;

  /// 读取当前会话代次。
  final int Function() generation;

  /// 判断投递开始时的会话是否仍有效。
  final bool Function(int) isCurrent;

  /// 应用是否处于前台。
  final bool Function() foreground;

  /// 是否有未处理完的用户消息。
  final bool Function() hasPendingSends;

  /// 读取即时消息列表和加载状态。
  final ChatState Function() readState;

  /// 查找已展示的消息。
  final ChatEntry? Function(String) find;

  /// 展示新消息。
  final void Function(ChatEntry) append;

  /// 原位更新旧版简报。
  final void Function(ChatEntry) replace;

  /// 展示简报中的联动建议。
  final void Function(CrossDomainLink) suggest;

  /// 将用户打开的来信标记为已读。
  final Future<bool> Function(String) observeOpen;
  Future<void> _briefingQueue = Future<void>.value();

  /// 同一批前台检查串行执行。设置发生变化时，用新配置再检查一次。
  Future<void> deliverBriefingIfNeeded() {
    final generation = this.generation();
    return _briefingQueue = _briefingQueue.then((_) async {
      if (!isCurrent(generation)) return;
      try {
        await _deliverDueBriefings(generation);
      } on Object {
        // 读写失败时保留未播状态，下次前台检查重试。
      }
    });
  }

  // 旧版单日简报与新版早报共用已播日期，旧消息和原位升级后的消息仍用原 id。
  bool _isMorningReport(ChatEntry entry, String day) {
    final card = entry.card;
    return entry.role == ChatRole.agent &&
        card != null &&
        isDailyBriefing(card) &&
        formatIsoDate(entry.createdAt) == day &&
        (card.summary == BriefingCopy.summary(day) ||
            card.summary == BriefingPeriod.morning.label);
  }

  Future<void> _deliverDueBriefings(int generation) async {
    final settings = await ref.read(briefingPreferencesProvider.future);
    if (!isCurrent(generation)) return;
    final prefs = await ref.read(settingsPrefsProvider.future);
    if (!isCurrent(generation)) return;
    final clock = ref.read(briefingClockProvider);
    final now = clock();
    final day = formatIsoDate(now);
    final due = settings.due(now);
    if (due.isEmpty) return;
    final services = ref.read(toolServicesProvider);
    final builder = DailyBriefings(services, now, loadReminderPreviewInputs);
    final history = ref.read(chatHistoryProvider);
    final engine = CrossDomainEngine(
      services: services,
      links: ref.read(crossDomainLinkStoreProvider),
      settings: CrossDomainSettings.fromPrefs(prefs),
      clock: clock,
    );
    final sentKeys = {
      BriefingPeriod.morning: SettingsPrefKeys.briefingSentDate,
      BriefingPeriod.evening: SettingsPrefKeys.eveningSentDate,
    };
    final morning = readState().entries
        .where((e) => _isMorningReport(e, day))
        .firstOrNull;
    bool sent(BriefingPeriod p) =>
        prefs.getString(sentKeys[p]!) == day ||
        (p == BriefingPeriod.morning && morning != null) ||
        find('briefing-$day-${p.name}') != null;
    for (final config in due) {
      if (!isCurrent(generation)) return;
      final id = 'briefing-$day-${config.period.name}';
      final legacy =
          config.period == BriefingPeriod.morning &&
              morning?.card?.rows.isEmpty == true &&
              find(id) == null
          ? morning
          : null;
      if (legacy == null && sent(config.period)) continue;
      final firstToday = !BriefingPeriod.values.any(sent);
      final extras = <CardField>[...?legacy?.card?.fields];
      var links = const <BriefingItem>[];
      if (firstToday) {
        final weekly = await ref
            .read(storageSessionProvider)
            .service
            .weeklySummaryStore
            .latest()
            .catchError((_) => null);
        if (weekly != null && weekly.weekStart == mondayKeyOf(now)) {
          extras.add(
            CardField(
              label: BriefingCopy.weeklyTitle,
              value: BriefingCopy.weeklyDetail(weekly),
            ),
          );
        }
        try {
          links = await engine.briefingExtras(day);
          for (final item in links) {
            extras.insert(
              item.pinned ? 0 : extras.length,
              CardField(
                label: item.title,
                value: item.detail,
                pinned: item.pinned,
              ),
            );
          }
        } on Object {
          extras.add(
            const CardField(label: '联动提醒', value: BriefingCopy.readFailed),
          );
        }
      }
      if (legacy == null && config.enabled.contains('ledger')) {
        final bills = await ledgerBudgetBriefingExtras(
          services: services,
          dateKey: day,
        );
        for (final item in bills) {
          extras.add(
            CardField(label: item.title, value: item.detail, route: item.route),
          );
        }
      }
      final card = await builder.build(config, extras: extras);
      if (!isCurrent(generation) ||
          formatIsoDate(clock()) != day ||
          !foreground()) {
        return;
      }
      final latest = ref
          .read(briefingPreferencesProvider)
          .value
          ?.configs[config.period];
      if (latest?.version != config.version ||
          config.at(now).isAfter(clock())) {
        return;
      }
      final entry = ChatHistoryEntry(
        id: legacy?.id ?? id,
        role: 'agent',
        text: legacy?.text ?? BriefingCopy.guidance,
        createdAt: legacy?.createdAt ?? now,
        card: card,
        notesDerived:
            legacy?.notesDerived == true || config.enabled.contains('notes'),
        memoryDerived:
            legacy?.memoryDerived == true ||
            extras.any((f) => f.label == BriefingCopy.weeklyTitle),
      );
      if (history is PersistedChatHistorySource) {
        final saved = legacy == null
            ? await history.appendBriefingOnce(entry)
            : await history.upgradeBriefingOnce(entry);
        if (!saved) continue;
      } else if (legacy != null) {
        if (history case final ChatHistoryUpdater updater) {
          await updater.replace(entry);
        }
      } else if (history case final ChatHistoryWriter writer) {
        await writer.append(entry);
      } else {
        return;
      }
      if (!isCurrent(generation)) return;
      final message = ChatEntry(
        id: entry.id,
        role: ChatRole.agent,
        text: entry.text,
        status: ChatStatus.done,
        createdAt: entry.createdAt,
        card: card,
        historyReadOnly: legacy != null,
        notesDerived: entry.notesDerived,
        memoryDerived: entry.memoryDerived,
      );
      if (legacy == null) {
        append(message);
      } else {
        replace(message);
      }
      // 日期偏好使当日归档或清空后也不重播。
      try {
        await prefs.setString(sentKeys[config.period]!, day);
      } on Object {
        // 历史快照仍可独立防重。
      }
      if (!firstToday || !isCurrent(generation)) continue;
      try {
        await engine.recordBriefingLinks(day, links);
        if (!isCurrent(generation)) return;
        final suggestions = await engine.scanExpirySuggestions(dateKey: day);
        if (!isCurrent(generation)) return;
        for (final link in suggestions) {
          suggest(link);
        }
      } on Object {
        // 联动失败不影响下一份简报。
      }
    }
  }

  /// 应用内打开和通知点击共用同一条历史。绝不在此补调模型或清掉草稿。
  Future<void> deliverReviewIfNeeded({String? id}) async {
    final epoch = generation();
    bool ready() =>
        isCurrent(epoch) &&
        foreground() &&
        !readState().processing &&
        !readState().loadingOlder &&
        readState().historyError == null &&
        !hasPendingSends() &&
        !readState().entries.any(
          (entry) =>
              entry.status == ChatStatus.queued ||
              entry.status == ChatStatus.streaming,
        );
    if (!ready()) return;
    if (id != null && find(id) != null) {
      if (await observeOpen(id) && ready()) {
        ref.read(alertFocusProvider.notifier).focus(id);
      }
      return;
    }
    try {
      final history = ref.read(chatHistoryProvider);
      if (history is! PersistedChatHistorySource) return;
      final review = ref.read(proactiveReviewProvider);
      final message = await history.receiveOnce(
        (persist) => review.take(
          id: id,
          persist: (item) async =>
              ready() &&
              await persist(
                ChatHistoryEntry(
                  id: item.id,
                  role: 'agent',
                  text: item.text,
                  createdAt: item.createdAt,
                  memoryDerived: item.fromMemory,
                  proactiveDerived: true,
                  memorySource: item.sourceRevision,
                ),
              ),
        ),
      );
      if (!isCurrent(epoch)) return;
      if (message == null) {
        if (id != null &&
            find(id) != null &&
            await observeOpen(id) &&
            ready()) {
          ref.read(alertFocusProvider.notifier).focus(id);
        }
        return;
      }
      unawaited(cancelReviewNotification());
      if (find(message.id) == null) {
        append(
          ChatEntry(
            id: message.id,
            role: ChatRole.agent,
            text: message.text,
            status: ChatStatus.done,
            createdAt: message.createdAt,
            memoryDerived: message.fromMemory,
            reviewSource: message.sourceRevision,
          ),
        );
      }
      if (id != null) ref.read(alertFocusProvider.notifier).focus(id);
    } on Object {
      // 历史或收件箱不可读时不合成新消息。
    }
  }
}
