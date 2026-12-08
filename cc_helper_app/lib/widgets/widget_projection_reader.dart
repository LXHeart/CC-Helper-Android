// ============================================================================
// widgets/widget_projection_reader.dart —— 投影**同源读取器**（批 9 S6）
// ----------------------------------------------------------------------------
// 依据：工程设计 §5.2/§5.3 + 需求稿 §10.3（数据同源）。
//
// 【职责】把「六域同源读取 + 纯函数计算 + 编码」收敛为**一个可复用体**：
//   · 前台引擎（widget_projection_engine.dart）与 headless 重算
//     （widget_projection_headless.dart）走**同一个读取器** → 前台 /
//     后台算出的投影口径一致（不会出现两套读取逻辑）。
//   · 读取面 = 与数据中心 / 简报同一仓储层（buildPersistedToolServices）
//     + notes/habits 独立键 Store（读侧语义同一 Store）；口径细节见
//     `widget_projection_compute.dart` 文件头「同源纪律」。
// ============================================================================

import 'dart:ui' show Brightness, PlatformDispatcher;

import 'package:flutter_timezone/flutter_timezone.dart';

import '../agent/data_repositories.dart' show ToolReadException, ToolServices;
import '../agent/domain_models.dart'
    show ExpiryRecord, LedgerRecord, TodoRecord, WeightEntry;
import '../agent/persisted_data.dart'
    show StorageSession, buildPersistedToolServices;
import '../core_logic/core/core.dart' show getDB;
import '../settings/settings_models.dart' show kDefaultExpiryThresholdDays;
import '../storage/envelope.dart' show CheckIn, Habit, Note;
import '../theme/app_theme.dart' show AppThemeMode, effectiveThemeMode;
import '../tokens/app_tokens.dart' show AppTokens;
import 'widget_projection.dart';
import 'widget_projection_compute.dart';
import 'widget_preferences.dart';

/// 六域同源读取器（前台引擎与 headless 共用）。
class WidgetProjectionReader {
  /// 构造读取器（session 必填；services 缺省 = 既有持久化仓储包）。
  WidgetProjectionReader({
    required this.session,
    ToolServices? services,
    this.themeModeOf,
    this.displayPreferences = WidgetDisplayPreferences.load,
    this.brightnessOf = _systemBrightness,
  }) : services = services ?? buildPersistedToolServices(session: session);

  /// 存储会话。
  final StorageSession session;

  /// 工具层仓储包（同源读取面）。
  final ToolServices services;

  /// 主题档读取口（默认跟随系统；生产由 main 注入偏好口）。
  final AppThemeMode Function()? themeModeOf;

  /// Reloaded persisted display preferences; injectable in pure reader tests.
  final Future<WidgetDisplayPreferences> Function() displayPreferences;

  /// System brightness seam, shared by foreground and background calculation.
  final Brightness Function() brightnessOf;

  /// 读取 + 计算 + 编码（[now] = 真实计算时刻；[revision] 引擎自增）。
  ///
  /// ⚠️ 任何存储异常都收敛为对应域 `readError`（**不伪装空库**），
  ///   返回的 JSON 总是可提交的（引擎 / headless 不需要再判空）。
  /// ⚠️ 亮度取 `PlatformDispatcher.instance`（不依赖 WidgetsBinding——
  ///   headless isolate 与纯 Dart 单测都没有引擎绑定）。
  Future<String> readJson({required DateTime now, int revision = 0}) async =>
      (await readObject(now: now, revision: revision)).encode();

  /// 读取 + 计算（不编码；方向 C 可操作版：actions 层要在编码前对
  ///   失败行置写 `writeError`，用同一读取器拿投影对象再加工）。
  Future<WidgetProjection> readObject({
    required DateTime now,
    int revision = 0,
    String? expiredUndoFeedbackId,
  }) async {
    final snapshot = await _readSnapshot(now);
    final preferences = await displayPreferences();
    final mode = effectiveThemeMode(
      themeModeOf?.call() ?? preferences.themeMode,
      brightnessOf(),
    );
    final tokens = mode == AppThemeMode.dark ? AppTokens.dark : AppTokens.light;
    return computeWidgetProjection(
      source: snapshot,
      now: now,
      zone: await _zoneName(),
      theme: WidgetProjectionTheme(
        isDark: mode == AppThemeMode.dark,
        surface: tokens.raw('card'),
        text: tokens.raw('text'),
        textSub: tokens.raw('sub'),
        line: tokens.raw('line'),
        danger: tokens.raw('danger'),
        ok: tokens.raw('ok'),
        // 方向 C 可操作版五色（勾选圈 / 打卡钮 / 撤销链接 / 置灰 / 已打卡灰底）。
        blue: tokens.raw('blue'),
        blueD: tokens.raw('blue-d'),
        faint: tokens.raw('faint'),
        block2: tokens.raw('block2'),
        text2: tokens.raw('text-2'),
      ),
      revision: revision,
      expiredUndoFeedbackId: expiredUndoFeedbackId,
      grouping: preferences.grouping.name,
      groupingReadFailed: preferences.groupingReadFailed,
    );
  }

  /// **六域同源读取**（各域独立捕获读失败，不互相牵连——模块级隔离
  ///   D-B6-01；主信封整体坏 → 三域一起 readError）。
  Future<WidgetSourceSnapshot> _readSnapshot(DateTime now) async {
    final service = session.service;
    final mainOk = service.readState == 'ok' || service.readState == 'empty';
    final moduleErrors = service.moduleErrors;
    final monthKey = _monthKeyOf(now);

    // ---- 主信封三域（items / ledger / weight；模块级错误各自挂各自）----
    var items = <ExpiryRecord>[];
    var itemsFailed = !mainOk || _moduleBad(moduleErrors, 'items');
    var ledgerMonth = <LedgerRecord>[];
    var hasAnyLedgerEntry = false;
    var ledgerFailed = !mainOk || _moduleBad(moduleErrors, 'ledgerEntries');
    var weights = <WeightEntry>[];
    var weightUnit = 'kg';
    var weightFailed = !mainOk || _moduleBad(moduleErrors, 'weights');
    if (mainOk) {
      if (!itemsFailed) {
        try {
          // ⚠️ limit 放大：投影行取 5、**总数要全量**（仓储默认 50 是
          //   工具层翻页上限，投影统计不受它约束）。
          items = await services.expiry.list(limit: 1 << 30);
        } on ToolReadException {
          itemsFailed = true;
        }
      }
      if (!ledgerFailed) {
        try {
          // 月内列表沿用**仓储的 monthKey 过滤**（= 数据中心 filterLedger
          // 的 startsWith 同一规则）；「账本是否全空」用一次全量读判定
          // （区分「本月无支出」与「账本全空」，§6.4 空域边界）。
          final all = await services.ledger.list();
          hasAnyLedgerEntry = all.isNotEmpty;
          ledgerMonth = all
              .where((LedgerRecord e) => e.dateKey.startsWith(monthKey))
              .toList();
        } on ToolReadException {
          ledgerFailed = true;
        }
      }
      if (!weightFailed) {
        try {
          weights = await services.weight.list();
          weightUnit = (await services.weight.profile()).unit;
        } on ToolReadException {
          weightFailed = true;
        }
      }
    }

    // ---- 待办（TodoStore + 仓储 scope；F-02 同源计数）----
    var todoState = 'empty';
    var todoOpen = <TodoRecord>[];
    var todoOverdue = <TodoRecord>[];
    var todoToday = <TodoRecord>[];
    var todoDone = <TodoRecord>[];
    try {
      final todo = services.todo;
      todoOpen = await todo.list(scope: 'open');
      todoOverdue = await todo.list(scope: 'overdue');
      todoToday = await todo.list(scope: 'today');
      // 已完成（撤销窗口行来源；方向 C 可操作版）。
      todoDone = await todo.list(scope: 'done');
      todoState = todoOpen.isEmpty ? 'empty' : 'ok';
    } on ToolReadException {
      todoState = 'ioError';
    }

    // ---- 笔记 / 习惯（各自独立键 Store；读侧状态语义同一 Store）----
    var notesState = 'empty';
    var notes = <Note>[];
    try {
      final result = await service.notesStore.loadState();
      notesState = result.state;
      notes = result.notes;
    } on Object {
      notesState = 'ioError';
    }
    var habitsState = 'empty';
    var habits = <Habit>[];
    var checkins = <CheckIn>[];
    try {
      final result = await service.habitsStore.loadState();
      habitsState = result.state;
      habits = result.habits;
      checkins = result.checkins;
    } on Object {
      habitsState = 'ioError';
    }

    return WidgetSourceSnapshot(
      todoState: todoState,
      todoOpen: todoOpen,
      todoOverdue: todoOverdue,
      todoToday: todoToday,
      todoDone: todoDone,
      items: items,
      itemsReadFailed: itemsFailed,
      notesState: notesState,
      notes: notes,
      habitsState: habitsState,
      habits: habits,
      checkins: checkins,
      ledgerMonth: ledgerMonth,
      hasAnyLedgerEntry: hasAnyLedgerEntry,
      ledgerReadFailed: ledgerFailed,
      weights: weights,
      weightUnit: weightUnit,
      weightReadFailed: weightFailed,
      monthKey: monthKey,
      expiryThreshold: getDB()?['threshold'] is num
          ? (getDB()!['threshold'] as num).toInt()
          : kDefaultExpiryThresholdDays,
    );
  }

  /// 设备 IANA 时区名（取不到 → 空串；不阻断提交）。
  Future<String> _zoneName() async {
    try {
      return (await FlutterTimezone.getLocalTimezone()).identifier;
    } on Object {
      return '';
    }
  }

  /// 模块级错误是否存在（键缺失 / 空串 = 无错）。
  static bool _moduleBad(Map<String, String> errors, String key) {
    final reason = errors[key];
    return reason != null && reason.isNotEmpty;
  }

  /// `now` → `YYYY-MM`。
  static String _monthKeyOf(DateTime now) {
    final month = now.month.toString().padLeft(2, '0');
    return '${now.year}-$month';
  }
}

Brightness _systemBrightness() =>
    PlatformDispatcher.instance.platformBrightness;
