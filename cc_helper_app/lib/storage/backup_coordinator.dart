part of 'storage_service.dart';

/// 与调用方共享同一写队列和恢复状态，预检不排队，提交必须在队列内重新校验。
extension _BackupCoordinator on StorageService {
  /// 仅在导出队列内调用。只有索引缺席代表没有归档，索引引用的原件缺席是错误。
  Future<({Map<String, dynamic> envelope, ChatArchiveTruncation truncation})?>
  _readChatArchivesForBackup() async {
    Object? decode(Object? value) =>
        value is String ? jsonDecode(value) : value;
    try {
      final raw = await rawStore.read(StorageKeys.chatArchiveIndex);
      if (raw.state == RawReadState.ioError) return null;
      final index = raw.state == RawReadState.absent
          ? const <String, dynamic>{
              'version': kChatArchiveBackupVersion,
              'sessions': <dynamic>[],
            }
          : decode(raw.value);
      return await buildChatArchivesBackup(index, (id) async {
        final file = await rawStore.read(StorageKeys.chatArchiveKey(id));
        return file.state == RawReadState.present ? decode(file.value) : null;
      });
    } on Object {
      return null;
    }
  }

  Future<StorageBackupResult> _export(int? now, {required bool rescue}) async {
    if (!gate.isOpen) {
      return StorageBackupResult(ok: false, reason: gate.reason);
    }
    // ⚠️ **临界体内不再排新任务**（队列纪律 ⑤）：本段只调 `_loadNow` 与
    //   各 Store 的 `loadState()`（**都不排队**）→ **不死锁**。
    late Future<StorageBackupResult> Function() encode;
    Future<StorageBackupResult?> exportInTransaction() async {
      final main = await _loadNow();
      if (!gate.isOpen) {
        return StorageBackupResult(ok: false, reason: gate.reason);
      }
      final db = main.db;
      if (!canWrite || db == null) {
        return const StorageBackupResult(ok: false, reason: 'mainReadFailed');
      }
      final todoRes = await todoStore.loadState();
      if (TodoStore.isReadError(todoRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'todoReadFailed',
          todoState: todoRes.state,
        );
      }
      // ⚠️ **批 9 · 14 键**：笔记 / 习惯读失败 → **整体导出失败**（AUX-AC-23）。
      final notesRes = await notesStore.loadState();
      if (NotesStore.isReadError(notesRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'notesReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
        );
      }
      final habitsRes = await habitsStore.loadState();
      if (HabitsStore.isReadError(habitsRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'habitsReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
        );
      }
      // ⚠️ **P1-1 · 17 键**：日程读失败 → **整体导出失败**（与 notes/habits 同口径）。
      final scheduleRes = await scheduleStore.loadState();
      if (ScheduleStore.isReadError(scheduleRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'scheduleReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
          scheduleState: scheduleRes.state,
        );
      }
      // ⚠️ **P1-4 · 20 键**：睡眠读失败 → **整体导出失败**（与 notes/habits 同口径）。
      final sleepRes = await sleepStore.loadState();
      if (SleepStore.isReadError(sleepRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'sleepReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
          sleepState: sleepRes.state,
        );
      }
      final memoryRes = await personalMemoryStore.loadState();
      if (!memoryRes.readable) {
        return const StorageBackupResult(
          ok: false,
          reason: 'personalMemoryReadFailed',
        );
      }
      // ⚠️ **P0-5 · 对话历史进备份**：与 notes / habits / personalMemory
      //   同口径 —— 读失败 / 损坏 / 部分损坏 → **整体导出失败**
      //   （`chatReadFailed`）；盘上无对话键 → 合法空信封。
      //   清洗 + 封顶在 `sanitizeChatBackupEnvelope`（去图片数据、去密钥、
      //   最多 500 条 / 512 KiB）；`truncated` 带回给调用方如实呈现。
      final chatRead = await rawStore.read(StorageKeys.chat);
      Map<String, dynamic> chatEnvelope;
      var chatListTruncated = false;
      var chatTextTruncated = false;
      if (chatRead.state == RawReadState.absent) {
        chatEnvelope = emptyChatBackupEnvelope();
      } else if (chatRead.state == RawReadState.ioError) {
        return const StorageBackupResult(ok: false, reason: 'chatReadFailed');
      } else {
        Object? decoded;
        try {
          final value = chatRead.value;
          decoded = value is String ? jsonDecode(value) : value;
        } on Object {
          return const StorageBackupResult(ok: false, reason: 'chatReadFailed');
        }
        final sanitized = sanitizeChatBackupEnvelope(decoded, forExport: true);
        if (!sanitized.ok || sanitized.envelope == null) {
          return const StorageBackupResult(ok: false, reason: 'chatReadFailed');
        }
        chatEnvelope = sanitized.envelope!;
        chatListTruncated = sanitized.truncated;
        chatTextTruncated = sanitized.textTruncated;
      }
      // ⚠️ **P1-2 · 19 键**：偏好 / 周摘要读失败 → **整体导出失败**。
      //   （P1-4 后备份为 20 键；本行读失败口径不变。）
      final preferencesRes = await preferenceStore.loadState();
      if (!preferencesRes.readable) {
        return const StorageBackupResult(
          ok: false,
          reason: 'preferencesReadFailed',
        );
      }
      final weeklyRes = await weeklySummaryStore.loadState();
      if (!weeklyRes.readable) {
        return const StorageBackupResult(
          ok: false,
          reason: 'weeklySummariesReadFailed',
        );
      }
      // ⚠️ **P1-3 · 21 键**：记账闭环读失败 → **整体导出失败**（同上口径）。
      final ledgerBudgetRes = await ledgerBudgetStore.loadState();
      if (LedgerBudgetStore.isReadError(ledgerBudgetRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'ledgerBudgetReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
          ledgerBudgetState: ledgerBudgetRes.state,
        );
      }
      // ⚠️ **P1-C（PA-2B）· 22 键**：定时任务读失败 / 损坏 / 版本不认识 →
      //   **整体导出失败**（`scheduledTasksReadFailed`；不以空数组冒充）。
      //   盘上无定时任务键 → 合法空信封（不是缺键）。
      final scheduledTasksRes = await scheduledTaskStore.loadState();
      if (ScheduledTaskStore.isReadError(scheduledTasksRes.state)) {
        return StorageBackupResult(
          ok: false,
          reason: 'scheduledTasksReadFailed',
          todoState: todoRes.state,
          notesState: notesRes.state,
          habitsState: habitsRes.state,
          scheduleState: scheduleRes.state,
          sleepState: sleepRes.state,
          ledgerBudgetState: ledgerBudgetRes.state,
          scheduledTasksState: scheduledTasksRes.state,
        );
      }
      // 只读本次队列内重载的原数组。旧库缺键可导出空表，显式 null 或坏行
      // 必须报错。仓储可保留超限的待确认记录，导出不能悄悄裁掉其中任何一条。
      final rawLinks = db.containsKey('crossDomainLinks')
          ? db['crossDomainLinks']
          : const <dynamic>[];
      final links = parseCrossDomainLinksStrict(rawLinks);
      if (links == null || exceedsLinkHistoryLimit(links.values)) {
        return const StorageBackupResult(
          ok: false,
          reason: 'crossDomainLinksReadFailed',
        );
      }
      final archives = await _readChatArchivesForBackup();
      if (archives == null) {
        return const StorageBackupResult(
          ok: false,
          reason: 'chatArchivesReadFailed',
        );
      }
      // 在 coreJsonEncode 把非有限值转为 null 前逐键校验，避免坏包参与轮转。
      if (db['schemaVersion'] is! int ||
          db['schemaVersion'] != migrator.currentSchemaVersion) {
        return const StorageBackupResult(ok: false, reason: 'mainReadFailed');
      }
      for (final key in _restoreMainKeys) {
        if (await _validateMainKey(key, db[key], db) == null) {
          return StorageBackupResult(
            ok: false,
            reason: key == 'items' ? 'itemsReadFailed' : 'mainReadFailed',
          );
        }
      }
      final payload = jsonDecode(coreExportPayload()) as Map<String, dynamic>;
      if (now != null) {
        payload['exportedAt'] = DateTime.fromMillisecondsSinceEpoch(now)
            .toUtc()
            .toIso8601String();
      }
      payload['todo'] = todoExportTasksPayload(todoRes.tasks, <String, dynamic>{
        'updatedAt': (todoRes.envelope?['updatedAt'] ?? 0),
      });
      payload['personalMemory'] = memoryRes.toJson();
      payload['preferences'] = preferencesRes.toJson();
      payload['weeklySummaries'] = weeklyRes.toJson();
      // loadState 已用各模块的 exportEnvelope 生成了校验后的快照。
      payload['notes'] = notesRes.envelope!;
      payload['habits'] = habitsRes.envelope!;
      chatEnvelope['backupCoverage'] = BackupCoverage(
        chatTextTruncated,
        chatListTruncated,
        archives.truncation,
      ).toJson();
      payload['chat'] = chatEnvelope;
      payload['schedule'] = scheduleRes.envelope!;
      payload['sleep'] = sleepRes.envelope!;
      payload['ledgerBudget'] = ledgerBudgetRes.envelope!;
      // ⚠️ **P1-C（PA-2B）**：定时任务进备份（**驼峰**键，census 可数；
      //   形状 = 存储信封 `{version, tasks, updatedAt}`，与盘上同构、
      //   **不含 `nextRunAt`**（读侧投影不落盘））。
      payload['scheduledTasks'] = ScheduledTaskStore.exportEnvelope(
        scheduledTasksRes.tasks,
        updatedAt: (scheduledTasksRes.envelope?['updatedAt'] ?? 0) as int,
      );
      payload['crossDomainLinks'] = jsonDecode(jsonEncode(rawLinks));
      payload['chat.archives'] = archives.envelope;
      final settings = await rawStore.read(SettingsBackup.key);
      if (settings.state != RawReadState.absent) {
        try {
          final raw = settings.value;
          final envelope = SettingsBackup.forTransfer(
            raw is String ? jsonDecode(raw) : raw,
          );
          if (envelope == null) throw const FormatException();
          payload['settings'] = envelope;
        } on Object {
          return const StorageBackupResult(
            ok: false,
            reason: 'settingsReadFailed',
          );
        }
      }
      // 读侧仍容忍旧形态。交给手动导出或自动轮转前，按恢复规则检查最终信封。
      for (final entry in restoreStoreKeys.entries) {
        if (await _validateStoreKey(
              entry.key,
              entry.value,
              payload[entry.key],
            ) ==
            null) {
          return StorageBackupResult(
            ok: false,
            reason: '${entry.key}ReadFailed',
          );
        }
      }
      _stripEntryMetadata(payload);
      _stripEntryMetadata(payload['todo'] as Map<String, dynamic>);
      final dir = chatImageDirectory(rawStore);
      encode = () async {
        try {
          var missing = const <String>[];
          final bundle = dir == null
              ? null
              : ImageBundle(dir, imageSupportDirectory);
          if (bundle != null) {
            missing = await bundle.export(payload);
            if (missing.isNotEmpty && !rescue) {
              return StorageBackupResult(
                ok: false,
                reason: 'imageReadFailed',
                missingImages: missing,
              );
            }
          }
          final encoded = bundle == null
              ? ImageBundle.encodeWithoutImages(payload)
              : await bundle.encode(payload);
          return StorageBackupResult(
            ok: true,
            missingImages: missing,
            json: encoded,
            reason: '',
            todoState: todoRes.state,
            notesState: notesRes.state,
            habitsState: habitsRes.state,
            chatTruncated: chatListTruncated || chatTextTruncated,
            chatTextTruncated: chatTextTruncated,
            chatListTruncated: chatListTruncated,
            chatArchiveTruncation: archives.truncation,
            scheduleState: scheduleRes.state,
            sleepState: sleepRes.state,
            ledgerBudgetState: ledgerBudgetRes.state,
            scheduledTasksState: scheduledTasksRes.state,
          );
        } on BackupTooLarge {
          return const StorageBackupResult(ok: false, reason: 'backupTooLarge');
        } on Object {
          return const StorageBackupResult(
            ok: false,
            reason: 'imageReadFailed',
          );
        }
      };
      return null;
    }

    final failure = await queue.submit<StorageBackupResult?>(() async {
      if (!gate.isOpen) {
        return StorageBackupResult(ok: false, reason: gate.reason);
      }
      // 主信封、活动对话与独立域取自同一个目录事务，不能混读另一引擎的恢复中间态。
      final business = RestoreBusinessStore(rawStore);
      try {
        return await business.transaction(() async {
          if (!business.accessAllowed) {
            _blockPendingSnapshot();
            return const StorageBackupResult(
              ok: false,
              reason: 'recoveryRequired',
            );
          }
          return exportInTransaction();
        });
      } on RawStoreTransactionException {
        return const StorageBackupResult(ok: false, reason: 'exportFailed');
      }
    });
    if (failure != null) return failure;
    return encode();
  }

  Future<StorageRestoreResult> _prepareRestore(
    Object? decoded,
    Map<String, RestoreHandler> injected, {
    required bool commit,
  }) async {
    final keys = <String>{
      ..._restoreMainKeys,
      ...restoreStoreKeys.keys,
      if (decoded is Map && decoded.containsKey('settings')) 'settings',
      if (injected.containsKey('crossDomainLinks')) 'crossDomainLinks',
      if (injected.containsKey('chat.archives') ||
          (decoded is Map && decoded.containsKey('chat.archives')))
        'chat.archives',
      // 活动键与归档共用同一历史源的独占段。
      'chat',
    };
    final plan = _RestorePlan(keys);
    if (decoded is! Map<String, dynamic>) {
      return plan.result(reason: 'invalidBackup');
    }
    plan.keyCount = decoded.length;
    plan.present.addAll(keys.where(decoded.containsKey));
    final schema = decoded['schemaVersion'];
    if (schema is! int || schema < 1) {
      return plan.result(reason: 'badVersion', failedKey: 'schemaVersion');
    }
    if (schema > migrator.currentSchemaVersion) {
      return plan.result(reason: 'futureVersion', failedKey: 'schemaVersion');
    }
    if (decoded.containsKey('exportedAt')) {
      final time = decoded['exportedAt'];
      if (time is! String ||
          time.length < 10 ||
          !todoIsRealDate(time.substring(0, 10)) ||
          DateTime.tryParse(time) == null) {
        return plan.result(reason: 'invalidKey', failedKey: 'exportedAt');
      }
      plan.exportedAt = DateTime.parse(time);
    }
    if (decoded.containsKey('missingImages')) {
      final count = decoded['missingImages'];
      if (count is! int || count <= 0) {
        return plan.result(reason: 'invalidBackup');
      }
    }
    if (decoded.keys.any(
      (key) =>
          key != 'schemaVersion' &&
          key != 'exportedAt' &&
          key != 'imageFiles' &&
          key != 'missingImages' &&
          !keys.contains(key),
    )) {
      return plan.result(reason: 'unknownKey');
    }
    if (plan.present.isEmpty) return plan.result(reason: 'emptyBackup');

    // 与调用者解耦。迁移器会就地改旧物品，用户取消时也不能改动传入的原件。
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(
        jsonEncode({
          for (final entry in decoded.entries)
            if (entry.key != 'imageFiles') entry.key: entry.value,
        }),
      ) as Map<String, dynamic>;
      if (decoded.containsKey('imageFiles')) {
        data['imageFiles'] = decoded['imageFiles'];
      }
    } on Object {
      return plan.result(reason: 'invalidBackup');
    }
    final directory = chatImageDirectory(rawStore);
    if (directory == null && data.containsKey('imageFiles')) {
      return plan.result(reason: 'invalidBackup');
    }
    final bundle = directory == null
        ? null
        : ImageBundle(directory, imageSupportDirectory);
    var keepFiles = false;
    try {
      try {
        await bundle?.restore(data, commit: commit);
      } on InvalidBackupImage catch (error) {
        return plan.result(reason: 'invalidImage', failedKey: error.name);
      } on Object {
        return plan.result(reason: 'invalidBackup');
      }
      final staged = <String, dynamic>{};
      final handlers = _restoreHandlers(data, staged, injected);
      for (final key in plan.present) {
        final handler = handlers[key];
        if (handler == null ||
            (key == 'crossDomainLinks' && handler.writeMain == null) ||
            ((key == 'chat' || key == 'chat.archives') &&
                injected['chat']?.withHistoryLock == null)) {
          return plan.result(reason: 'missingHandler', failedKey: key);
        }
        try {
          final value = await handler.validate(data[key]);
          if (value == null) {
            return plan.result(reason: 'invalidKey', failedKey: key);
          }
          plan.values[key] = value;
        } on Object {
          return plan.result(reason: 'invalidKey', failedKey: key);
        }
      }
      if (!commit) return plan.result();
      if (_snapshotPending) return plan.result(reason: 'snapshotPending');
      if (!gate.isOpen) return plan.result(reason: gate.reason);
      try {
        Future<StorageRestoreResult> run() => rawStore.transaction(() async {
          final old = plan.present.contains('chat')
              ? await referencedChatImages(rawStore)
              : null;
          final result = await _restoreInTransaction(plan, handlers, staged);
          if (result.ok) await removeUnusedChatImages(rawStore, old);
          return result;
        });
        // 先排存储队列，再预留历史写链，最后取得目录事务，绝不反向等队列。
        final lock = injected['chat']?.withHistoryLock;
        final result = await (lock == null ? run() : lock(run));
        keepFiles =
            result.ok || result.reason == 'rollbackFailed' || _snapshotPending;
        return result;
      } on Object {
        keepFiles = _snapshotPending;
        return plan.result(reason: 'transactionUnavailable');
      }
    } finally {
      if (!keepFiles) await bundle?.rollback();
    }
  }

  Map<String, RestoreHandler> _restoreHandlers(
    Map<String, dynamic> data,
    Map<String, dynamic> staged,
    Map<String, RestoreHandler> injected,
  ) => <String, RestoreHandler>{
    ...injected,
    'settings': RestoreHandler(
      validate: (raw) {
        final data = SettingsBackup.forTransfer(raw);
        return data == null
            ? null
            : RestoreValue(data, (data['values'] as Map).length);
      },
      write: (value) => rawStore.write(SettingsBackup.key, jsonEncode(value)),
    ),
    for (final key in _restoreMainKeys)
      key: RestoreHandler(
        validate: (value) => _validateMainKey(key, value, data),
        // 这九个逻辑键共用一份主信封，收齐后只做一次原子替换。
        write: (value) async {
          staged[key] = value;
          return true;
        },
      ),
    for (final entry in restoreStoreKeys.entries)
      entry.key: RestoreHandler(
        validate: (value) => _validateStoreKey(entry.key, entry.value, value),
        write: (value) => rawStore.write(entry.value, jsonEncode(value)),
      ),
  };

  Future<RestoreValue?> _validateMainKey(
    String key,
    Object? raw,
    Map<String, dynamic> data,
  ) async {
    switch (key) {
      case 'threshold':
        return raw is int && storageThresholdSet.contains(raw)
            ? RestoreValue(raw, 1)
            : null;
      case 'notify':
      case 'dnd':
      case 'analytics':
        return raw is bool ? RestoreValue(raw, 1) : null;
      case 'categories':
      case 'items':
        if (raw is! List) return null;
        var rows = raw;
        if (key == 'items' &&
            data['schemaVersion'] != migrator.currentSchemaVersion) {
          // 只取迁移后的物品，迁移器给缺键补的默认值不得覆盖本机数据。
          final migrated = await migrator.migrate(<String, Object?>{
            'schemaVersion': data['schemaVersion'],
            'items': raw,
            'threshold': data['threshold'],
            'deviceId': 'preview',
          });
          final items = migrated.db?['items'];
          if (!migrated.ok || items is! List || items.length != raw.length) {
            return null;
          }
          rows = items;
        }
        final ids = <String>{};
        for (final row in rows) {
          if (row is! Map) return null;
          final id = row['id'];
          final name = row['name'];
          if (id is! String ||
              id.trim().isEmpty ||
              !ids.add(id) ||
              name is! String ||
              name.trim().isEmpty) {
            return null;
          }
          if (key == 'items') {
            for (final field in const ['createdAt', 'ackAt', 'handledAt']) {
              final millis = row[field];
              if (millis != null &&
                  (millis is! num ||
                      !millis.isFinite ||
                      millis < -8640000000000000 ||
                      millis > 8640000000000000)) {
                return null;
              }
            }
          }
        }
        return RestoreValue(rows, rows.length);
      case 'weights':
        return raw is List && weightIsReadableRecords(raw)
            ? RestoreValue(raw, raw.length)
            : null;
      case 'ledgerEntries':
        return raw is List && ledgerIsReadableEntries(raw)
            ? RestoreValue(raw, raw.length)
            : null;
      case 'weightSettings':
        if (raw is! Map || raw.isEmpty) return null;
        final clean = weightNormSettings(raw);
        for (final field in raw.keys) {
          if (!clean.containsKey(field) || clean[field] != raw[field]) {
            return null;
          }
        }
        return RestoreValue(clean, 1);
      default:
        return null;
    }
  }

  // 以临时内存读视图复用各 Store 的真实读分支和迁移链。只读 loadState，
  // 不调用 mutate（它会重入目录事务），也绝不直接落盘未校验的源信封。
  Future<RestoreValue?> _validateStoreKey(
    String key,
    String storageKey,
    Object? raw,
  ) async {
    if (raw == null) return null;
    if (raw is Map) {
      final version = raw['version'];
      final updatedAt = raw['updatedAt'];
      if (version is! int ||
          version < 1 ||
          (raw.containsKey('updatedAt') &&
              (updatedAt is! int || updatedAt < 0))) {
        return null;
      }
    } else if (key != 'todo' || raw is! List) {
      return null;
    }
    final source = MemoryRawStore(<String, Object>{storageKey: raw});
    switch (key) {
      case 'todo':
        final read = await TodoStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (TodoStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.tasks.length);
      case 'personalMemory':
        final read = await PersonalMemoryStore(
          rawStore: source,
          queue: queue,
          gate: gate,
        ).loadState();
        if (!read.readable) return null;
        return RestoreValue(read.toJson(), read.items.length);
      case 'preferences':
        final read = await PreferenceStore(
          rawStore: source,
          queue: queue,
          gate: gate,
        ).loadState();
        if (!read.readable) return null;
        return RestoreValue(read.toJson(), read.items.length);
      case 'weeklySummaries':
        final read = await WeeklySummaryStore(
          rawStore: source,
          queue: queue,
          gate: gate,
        ).loadState();
        if (!read.readable) return null;
        return RestoreValue(read.toJson(), read.items.length);
      case 'notes':
        final read = await NotesStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (NotesStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.notes.length);
      case 'habits':
        final read = await HabitsStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (HabitsStore.isReadError(read.state)) return null;
        return RestoreValue(
          read.envelope!,
          read.habits.length + read.checkins.length,
        );
      case 'schedule':
        final read = await ScheduleStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (ScheduleStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.events.length);
      case 'sleep':
        final read = await SleepStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (SleepStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.records.length);
      case 'ledgerBudget':
        final read = await LedgerBudgetStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (LedgerBudgetStore.isReadError(read.state)) return null;
        return RestoreValue({
          ...read.envelope!,
          if (read.recoveryOriginal != null)
            'recoveryOriginal': read.recoveryOriginal,
        }, read.budgets.length + read.subscriptions.length + read.bills.length);
      case 'scheduledTasks':
        final read = await ScheduledTaskStore(
          rawStore: source,
          queue: queue,
        ).loadState();
        if (ScheduledTaskStore.isReadError(read.state)) return null;
        return RestoreValue(read.envelope!, read.tasks.length);
      default:
        return null;
    }
  }

  // 消费额度按 (todoId, deadlineRevision) 归属，技术代、重排和恢复均不能重置。
  // 正在发布与已失败待补投的认领同样不能重置。
  Future<Object> _keepPublishedCycles(Object value, Object? previous) async {
    if (previous == null) return value;
    final source = MemoryRawStore({StorageKeys.todo: previous});
    final read = await TodoStore(rawStore: source, queue: queue).loadState();
    if (TodoStore.isReadError(read.state)) return value;
    final published = <(String, int), Map<String, dynamic>>{};
    for (final task in read.tasks) {
      final ledger = todoNormalizeLedger(task['ledger']);
      if (ledger != null && ledger['state'] == 'consumed') {
        published[(
              task['id'] as String,
              todoNormalizeDeadlineRevision(task['deadlineRevision']),
            )] =
            ledger;
      }
    }
    if (published.isEmpty) return value;
    final envelope = value as Map<String, dynamic>;
    final rows = (envelope['tasks'] as List).cast<TodoTask>();
    final tasks = <TodoTask>[];
    for (final row in rows) {
      final cycle = (
        row['id'] as String,
        todoNormalizeDeadlineRevision(row['deadlineRevision']),
      );
      final ledger = published[cycle];
      final incoming = todoNormalizeLedger(row['ledger']);
      final alreadyPublished =
          incoming?['state'] == 'consumed' && incoming?['publishState'] == 'ok';
      tasks.add(
        ledger == null || (alreadyPublished && ledger['publishState'] != 'ok')
            ? row
            : {...row, 'ledger': ledger},
      );
    }
    return {
      ...envelope,
      'tasks': tasks,
      ..._localDeliveryFields(tasks, read.deliveries),
    };
  }

  // 同一规则只前移消费水位，避免旧包让已执行的动作再次创建记录。
  Future<Object> _keepTaskProgress(Object value, Object? previous) async {
    final incoming = value as Map<String, dynamic>;
    for (final row
        in (incoming['tasks'] as List).cast<Map<String, dynamic>>()) {
      if (!(row['id'] as String).startsWith('follow-')) continue;
      final trigger = row['trigger'] as Map;
      final date = DateTime.tryParse(
        '${trigger['onceDate']}T${trigger['time']}',
      );
      if (date == null ||
          !date.isAfter(coreNow()) ||
          row['lastRunAt'] != null) {
        row['status'] = 'paused';
        (row['action'] as Map)['shown'] = true;
      }
    }
    if (previous == null) return value;
    final read = await ScheduledTaskStore(
      rawStore: MemoryRawStore({StorageKeys.scheduledTasks: previous}),
      queue: queue,
    ).loadState();
    if (ScheduledTaskStore.isReadError(read.state)) return value;
    final local = {for (final task in read.tasks) task.id: task};
    final envelope = incoming;
    final rows = (envelope['tasks'] as List).cast<Map<String, dynamic>>();
    for (final row in rows) {
      final old = local[row['id']];
      if (old == null || !sameRaw(old.trigger.toMap(), row['trigger'])) {
        continue;
      }
      if (old.id.startsWith('follow-') &&
          (old.isPaused ||
              old.lastRunAt != null ||
              old.action['shown'] == true)) {
        row['status'] = 'paused';
        row['action'] = {...old.action, 'shown': true};
      }
      final last = row['lastRunAt'] as int?;
      final water =
          row['consumedThrough'] as int? ??
          max(last ?? row['createdAt'] as int, row['updatedAt'] as int);
      final newerWater = old.consumedThroughMs > water;
      final newerRun =
          old.lastRunAt != null && (last == null || old.lastRunAt! > last);
      // 超窗只推进水位，暂停回算错过次数甚至不动水位。执行时刻单独取最新，
      // 结果和原因则必须跟随最近一次消费或同一暂停窗口的更新。
      final samePoint = old.consumedThroughMs == water && old.lastRunAt == last;
      final moreMisses =
          samePoint &&
          old.isPaused &&
          row['status'] == 'paused' &&
          old.updatedAt == row['updatedAt'] &&
          old.missedCount > (row['missedCount'] as int);
      if (newerWater) row['consumedThrough'] = old.consumedThroughMs;
      if (newerRun) row['lastRunAt'] = old.lastRunAt;
      final localProgress =
          newerWater ||
          (old.consumedThroughMs == water && newerRun) ||
          moreMisses;
      if (localProgress) row['missedCount'] = old.missedCount;
      // 认领和最终回写共用水位与执行时刻。相同执行点的已确认结果优先于占位，
      // 包内、本机任一侧为占位都不能抹掉另一侧的成功或具体失败原因。
      final localPending = old.lastError == kScheduledTaskErrorClaimPending;
      final incomingPending =
          row['lastError'] == kScheduledTaskErrorClaimPending;
      final preferLocal = samePoint && localPending != incomingPending
          ? incomingPending && old.lastResult != null
          : localProgress;
      if (preferLocal) {
        row['lastResult'] = old.lastResult;
        row['lastError'] = old.lastError;
      }
    }
    return envelope;
  }

  Future<StorageRestoreResult> _restoreInTransaction(
    _RestorePlan plan,
    Map<String, RestoreHandler> handlers,
    Map<String, dynamic> staged,
  ) async {
    if (!gate.isOpen) return plan.result(reason: gate.reason);
    final prior = await rawStore.read(RestoreSnapshot.key);
    if (prior.state == RawReadState.ioError) {
      return plan.result(reason: 'snapshotReadFailed');
    }
    if (prior.state == RawReadState.present) {
      _blockPendingSnapshot();
      return plan.result(reason: 'snapshotPending');
    }
    final journal = await rawStore.read(StorageKeys.clearUndo);
    if (journal.state != RawReadState.absent) {
      return plan.result(reason: 'recoveryRequired');
    }
    // 不调用 load()，以免消费清空日志、清理草稿或再次申请目录锁。
    final StorageReadState read;
    try {
      read = await _loadNow(forRestore: true);
    } on Object {
      _readFailure('ioError');
      return plan.result(reason: 'mainReadFailed');
    }
    final original = read.db;
    if (!canWrite || original == null) {
      return plan.result(reason: 'mainReadFailed');
    }
    final archiveIds =
        plan.values['chat.archives']?.archiveIds ?? const <String>[];
    final targets = <String>{
      if (plan.present.any(_restoreMainKeys.contains)) ...[
        StorageKeys.main,
        StorageKeys.prefsShadow,
      ],
      for (final key in plan.present)
        if (restoreStoreKeys.containsKey(key)) restoreStoreKeys[key]!,
      if (plan.present.contains('crossDomainLinks')) StorageKeys.main,
      if (plan.present.contains('chat.archives')) ...[
        StorageKeys.chatArchiveIndex,
        ...archiveIds.map(StorageKeys.chatArchiveKey),
      ],
      if (plan.present.contains('chat')) StorageKeys.chat,
      if (plan.present.contains('settings')) SettingsBackup.key,
      OutreachState.key,
      OutreachState.cluesKey,
      'cc.proactive.inbox.v1',
    };
    final RestoreSnapshot snapshot;
    try {
      snapshot = await RestoreSnapshot.snapshot(
        rawStore,
        targets: targets,
        archiveIds: archiveIds,
      );
    } on RestoreSnapshotException catch (error) {
      if (error.reason == 'snapshotPending' ||
          error.reason == 'snapshotCleanupFailed') {
        _blockPendingSnapshot();
      }
      return plan.result(reason: error.reason);
    }
    final attempted = <String>{};
    String? current;
    var reason = 'writeFailed';
    _restoring = true;
    try {
      final next = decodeSnapshot(encodeSnapshot(original));
      for (final key in plan.present.where(_restoreMainKeys.contains)) {
        current = key;
        await handlers[key]!.write(plan.values[key]!.value);
      }
      if (staged.isNotEmpty) {
        // 主信封整体写失败时不能误报成最后一个逻辑键出错。
        current = null;
        reason = 'mainWriteFailed';
        next.addAll(staged);
        attempted.add(StorageKeys.main);
        if (!await rawStore.write(StorageKeys.main, jsonEncode(next))) {
          throw StateError(reason);
        }
        reason = 'prefsWriteFailed';
        attempted.add(StorageKeys.prefsShadow);
        if (!await _writePrefs(next)) throw StateError(reason);
        reason = 'writeFailed';
      }
      for (final key in plan.present) {
        if (_restoreMainKeys.contains(key)) continue;
        current = key;
        if (key == 'settings') {
          attempted.add(SettingsBackup.key);
        } else if (key == 'crossDomainLinks') {
          attempted.add(StorageKeys.main);
        } else if (key == 'chat.archives') {
          attempted.add(StorageKeys.chatArchiveIndex);
          attempted.addAll(archiveIds.map(StorageKeys.chatArchiveKey));
        } else {
          attempted.add(
            key == 'chat' ? StorageKeys.chat : restoreStoreKeys[key]!,
          );
        }
        final value = plan.values[key]!.value;
        final handler = handlers[key]!;
        final ok = switch (key) {
          'crossDomainLinks' => await handler.writeMain!(value, next),
          'chat' => await snapshot.writeChat(() => handler.write(value)),
          'todo' => await handler.write(
            await _keepPublishedCycles(value, snapshot.previousTodo),
          ),
          'scheduledTasks' => await handler.write(
            await _keepTaskProgress(value, snapshot.previousScheduledTasks),
          ),
          _ => await handler.write(value),
        };
        if (!ok) throw const FormatException('恢复写入失败');
      }
      if (plan.present.any(
        {
          'personalMemory',
          'notes',
          'todo',
          'schedule',
          'chat',
          'chat.archives',
        }.contains,
      )) {
        attempted.addAll([
          OutreachState.key,
          OutreachState.cluesKey,
          'cc.proactive.inbox.v1',
        ]);
        await OutreachState.invalidateDeviceData(rawStore);
      }
      current = null;
      final commitState = await snapshot.discard();
      if (commitState == RawReadState.ioError) {
        // 所有正向写已完成，快照可能已经删除。没有持久依据不得反向写半库。
        // 后续装载在目录锁内重新核查：仍有快照就回滚，确认缺席则读取新库。
        _blockPendingSnapshot();
        return plan.result(reason: 'snapshotCommitUnknown');
      }
      if (commitState == RawReadState.present) {
        reason = 'snapshotCleanupFailed';
        throw const FormatException('快照清理失败');
      }
      if (attempted.contains(StorageKeys.todo)) {
        todoStore._revisedAlarms.clear();
      }
      if (attempted.contains(StorageKeys.main)) {
        setDB(next);
        _readState = 'ok';
      }
      return plan.result(committed: true);
    } on Object {
      final restored = await snapshot.rollback(attempted);
      if (!restored) {
        // 保留快照供排查，不能把不完整的磁盘状态当作正常库继续写。
        _blockPendingSnapshot();
        return plan.result(reason: 'rollbackFailed', failedKey: current);
      }
      if (await snapshot.discard() != RawReadState.absent) {
        _blockPendingSnapshot();
        reason = 'snapshotCleanupFailed';
      }
      return plan.result(reason: reason, failedKey: current, rolledBack: true);
    } finally {
      _restoring = false;
    }
  }
}
