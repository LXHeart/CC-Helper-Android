// ============================================================================
// storage/daily_plan_store.dart —— 每日规划草稿存储（P1-A · PA-2A 步骤 4）
// ----------------------------------------------------------------------------
// 依据：
//   · 工单 docs/development/personal-agent-2026-12-10/workorders/PA-2A.md
//     §3 步骤 4、§4 测试 4、§5 纪律对照 #5 / #10；
//   · 设计 docs/android/requirements/personal-agent-design-2026-12-10.md
//     第二章 §2 目标 1 / 2、§3.2「3 件最重要的事」与「草稿有效期」、
//     §8「存储键」、§9 A7；总则「不说谎」。
//
// 【键与信封】
//   · 键 = `StorageKeys.dailyPlan`（独立键：不进主信封、不进导出备份；
//     归清空全部的槽位表管，见 `storage_service.dart` 的 `clearSlots`）。
//   · 信封（JSON 文本，经 RawStore 原子写）：
//       {version: 2, dateKey, updatedAt, recommended, selected, dismissed,
//        eveningCompleted, eveningDueToday}
//     · recommended = 晨间推荐的 3 件（按位次）；selected = 用户勾选
//       （null = 尚未勾选；「默认勾选 = 推荐」由展示层表达，不落盘）；
//     · dismissed = 晚间复盘里用户点过「不用了」的条目 id（设计 :292
//       「关闭本条，不再追问」；字段可省略，缺省 = 空列表 = 等价于没关过
//       任何一条）；
//     · eveningCompleted / eveningDueToday = 晚间复盘数 A / B
//       （null = 尚未生成）；
//     · 每件 = {id, title}：待办 id + 标题快照（快照只用于展示，真值以库为准）。
//   · 版本：当前 **2**。v1 是 PA-2A 开发过程中的中间格式（尚无「dismissed」
//     字段），未随任何发布版本落过盘。**读侧接受 v1 并按当前结构读出**
//     （缺 `dismissed` = 空列表；评审 M3：可解析的旧版本不能让整键永久卡在
//     `badVersion`），下次写入自然落 v2（懒迁移）；其它版本 / 结构不合法仍按
//     `badVersion` / `corrupted` 如实报读失败、原样不动（不猜结构、不误删）。
//     v1 若已过期（dateKey ≠ 今天），`load` / 启动装载照常把它当过期草稿删掉。
//
// 【当日失效】（设计 §3.2「仅当日有效；次日 00:00 后旧草稿失效」）
//   · dateKey = 草稿所属的设备本地日（YYYY-MM-DD）。
//   · 读：盘上草稿的 dateKey ≠ 今天 → 对今天而言没有草稿 → 返回 `empty`
//     （不返回草稿），并在同一写队列的事务里**重读确认后**删掉过期键
//     （不留历史；删不掉不改读结论，下次读再试）。
//   · 写：只落 dateKey = 今天的草稿（否则 `notToday`，不写盘）—— 生成与落盘
//     之间跨过午夜的草稿一落地就已过期，不假装存下了。
//
// 【读失败不伪装空】（总则「不说谎」）
//   · 读侧五态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
//   · 读不出来一律不写（`mutate` 回 `readFailed`）；坏档原样留在盘上，
//     也不会被「过期清理」误删（解析不出 dateKey 就不判它过期）。
//
// 【写纪律】与 `TodoStore.mutate` / `PersonalMemoryStore` 同款：
//   维护闸门开放 → 排既有写队列 → `RawStore.transaction`（跨引擎文件锁）→
//   清空 journal 在途则 `busy` → 读 → 改 → 写。写失败如实回码、不发
//   onChanged；通知在队列临界段之外发（此刻盘上已是新值）。
//
// 【不在本文件】草稿怎么算（`core_logic/ritual/`）、何时生成与展示
//   （步骤 5 / 8）、频控与推送（步骤 5 / 6）。
// ============================================================================

import 'dart:convert';

import '../core_logic/todo/todo.dart' show todoFmtIso, todoIsRealDate;
import 'envelope.dart';
import 'maintenance_gate.dart';
import 'queue.dart';
import 'raw_store.dart';

/// 草稿信封的结构版本（当前 **2**；v1 → v2 新增 `dismissed` 字段）。
const int kDailyPlanVersion = 2;

/// 开发中间格式 v1 的版本号（评审 M3）。
///
/// v1 与当前格式只差 `dismissed` 字段（`DailyPlanDraft.decode` 已把缺省当
/// 空列表），从未随发布版本落盘；开发机 / 内测盘上的残留按「可解析即读出、
/// 下次写入落当前版本」做懒迁移，不让它永久卡在 `badVersion` 而丢掉勾选 /
/// 「不用了」/ 晚间快照的落盘能力。
const int kDailyPlanLegacyVersionV1 = 1;

/// 晨间推荐件数上限，手动勾选可超过推荐数量。
///
/// 与 `kRitualTopPickCount`（`core_logic/ritual/daily_ritual_logic.dart`）同值，
/// 由 `test/storage/daily_plan_store_test.dart` 钉住；存储层不反向依赖计算模块。
const int kDailyPlanMaxItems = 3;

/// `copyWith` 的可空字段「没有传」标记。
const Object _kDailyPlanUnset = Object();

/// 信封解码结果；`state` 为 `ok` 时 `draft` 与 `updatedAt` 有值。
typedef _DailyPlanDecoded = ({
  String state,
  DailyPlanDraft? draft,
  int updatedAt,
});

/// 复盘数的解码结果（`ok` 为假 = 取值不合法，与「未生成」的 null 区分开）。
typedef _DailyPlanCount = ({bool ok, int? value});

/// 一件（推荐或勾选的）事：待办 id + 标题快照。
class DailyPlanItem {
  /// 构建一件。
  const DailyPlanItem({required this.id, required this.title});

  /// 待办 id。
  final String id;

  /// 标题快照（只用于展示；真值以待办库为准）。
  final String title;

  /// 存储形态。
  Map<String, dynamic> toMap() => <String, dynamic>{'id': id, 'title': title};

  @override
  bool operator ==(Object other) =>
      other is DailyPlanItem && other.id == id && other.title == title;

  @override
  int get hashCode => Object.hash(id, title);

  @override
  String toString() => 'DailyPlanItem($id, $title)';
}

/// 当日草稿（不可变；[dateKey] 一经构建不可改）。
class DailyPlanDraft {
  /// 构建草稿。
  const DailyPlanDraft({
    required this.dateKey,
    required this.recommended,
    this.selected,
    this.timing = const {},
    this.dismissed = const <String>[],
    this.eveningCompleted,
    this.eveningDueToday,
  });

  /// 当日尚无任何内容的空草稿。
  const DailyPlanDraft.empty(String dateKey)
    : this(dateKey: dateKey, recommended: const <DailyPlanItem>[]);

  /// 草稿所属的设备本地日（`YYYY-MM-DD`）。
  final String dateKey;

  /// 晨间推荐（按位次，最多 [kDailyPlanMaxItems] 件）。
  final List<DailyPlanItem> recommended;

  /// 用户勾选；null = 尚未勾选（展示层按「默认勾选 = 推荐」表达）。
  final List<DailyPlanItem>? selected;

  /// 当日分钟数。from、to 为窗口，m、s、e 分别为时长、开始和结束。
  final Map<String, int> timing;

  /// 晚间复盘里用户点过「不用了」的条目 id（设计 :292「关闭本条，不再
  /// 追问」；只关当日的这一条，次日随草稿一起失效）。
  final List<String> dismissed;

  /// 晚间复盘数 A（当天完成数）；null = 尚未生成。
  final int? eveningCompleted;

  /// 晚间复盘数 B（未完成且到期日为今天的项数）；null = 尚未生成。
  final int? eveningDueToday;

  /// 复制并替换部分字段。
  ///
  /// 三个可空字段不传 = 保持原值，显式传 `null` = 清空（置回「尚未勾选 /
  /// 尚未生成」）；传错类型会抛 [TypeError]，由 [DailyPlanStore.mutate]
  /// 归为 `saveFailed`。
  DailyPlanDraft copyWith({
    List<DailyPlanItem>? recommended,
    Map<String, int>? timing,
    Object? selected = _kDailyPlanUnset,
    List<String>? dismissed,
    Object? eveningCompleted = _kDailyPlanUnset,
    Object? eveningDueToday = _kDailyPlanUnset,
  }) {
    return DailyPlanDraft(
      dateKey: dateKey,
      recommended: recommended ?? this.recommended,
      timing: timing ?? this.timing,
      selected: identical(selected, _kDailyPlanUnset)
          ? this.selected
          : selected as List<DailyPlanItem>?,
      dismissed: dismissed ?? this.dismissed,
      eveningCompleted: identical(eveningCompleted, _kDailyPlanUnset)
          ? this.eveningCompleted
          : eveningCompleted as int?,
      eveningDueToday: identical(eveningDueToday, _kDailyPlanUnset)
          ? this.eveningDueToday
          : eveningDueToday as int?,
    );
  }

  /// 完整信封的存储形态（[updatedAt] = 写入时刻，毫秒）。
  Map<String, dynamic> toMap({required int updatedAt}) => <String, dynamic>{
    'version': kDailyPlanVersion,
    'dateKey': dateKey,
    'updatedAt': updatedAt,
    'recommended': recommended
        .map((DailyPlanItem item) => item.toMap())
        .toList(),
    'selected': selected?.map((DailyPlanItem item) => item.toMap()).toList(),
    if (timing.isNotEmpty) 'timing': timing,
    'dismissed': dismissed,
    'eveningCompleted': eveningCompleted,
    'eveningDueToday': eveningDueToday,
  };

  /// 从存储形态解码草稿字段；结构或取值域不合法 → null（不静默丢字段）。
  ///
  /// 只校验结构与取值域，**不判日期是否为今天**（当日失效由存储层判）。
  static DailyPlanDraft? decode(Object? raw) {
    if (raw is! Map) return null;
    final dateKey = raw['dateKey'];
    if (dateKey is! String || !todoIsRealDate(dateKey)) return null;
    final timing = raw['timing'] ?? const {};
    if (timing is! Map ||
        timing.entries.any(
          (entry) =>
              entry.key is! String ||
              entry.value is! int ||
              (entry.value as int) < 0 ||
              (entry.value as int) > 1440,
        )) {
      return null;
    }
    final recommended = _decodeDailyPlanItems(raw['recommended']);
    if (recommended == null || recommended.length > kDailyPlanMaxItems) {
      return null;
    }
    final rawSelected = raw['selected'];
    List<DailyPlanItem>? selected;
    if (rawSelected != null) {
      selected = _decodeDailyPlanItems(rawSelected);
      if (selected == null) return null;
    }
    final dismissed = _decodeDismissed(raw['dismissed']);
    if (dismissed == null) return null;
    final completed = _decodeDailyPlanCount(raw['eveningCompleted']);
    if (!completed.ok) return null;
    final dueToday = _decodeDailyPlanCount(raw['eveningDueToday']);
    if (!dueToday.ok) return null;
    return DailyPlanDraft(
      dateKey: dateKey,
      timing: Map<String, int>.from(timing),
      recommended: recommended,
      selected: selected,
      dismissed: dismissed,
      eveningCompleted: completed.value,
      eveningDueToday: dueToday.value,
    );
  }

  @override
  String toString() =>
      'DailyPlanDraft($dateKey, recommended=${recommended.length}, '
      'selected=${selected?.length}, eveningCompleted=$eveningCompleted, '
      'eveningDueToday=$eveningDueToday)';
}

/// 草稿读盘结果（五态；读取失败不与「没有草稿」混同）。
class DailyPlanRead {
  /// 构建读盘结果。
  const DailyPlanRead(
    this.state, {
    this.draft,
    this.updatedAt = 0,
    this.staleDiscarded = false,
  });

  /// 状态：`empty` / `ok` / `corrupted` / `badVersion` / `ioError`。
  final String state;

  /// 当日草稿（只在 `ok` 时非 null）。
  final DailyPlanDraft? draft;

  /// 存储原值 `updatedAt`（只在 `ok` 时有意义）。
  final int updatedAt;

  /// 本次读是否顺手删掉了一份过期草稿（读结论仍是 `empty`）。
  final bool staleDiscarded;

  /// 是否读成功（含「当日没有草稿」的空态）。
  bool get readable => state == 'ok' || state == 'empty';
}

/// 草稿写入结果（如实回码，不谎报成功）。
class DailyPlanWriteResult {
  /// 构建写入结果。
  const DailyPlanWriteResult({
    required this.ok,
    required this.reason,
    this.draft,
    this.written = false,
    this.readState,
  });

  /// 是否成功（`fn` 返回 null 的「本次不写」也算成功）。
  final bool ok;

  /// 原因码：`''`（成功）/ `busy` / `readFailed` / `notToday` /
  /// `invalidDraft` / `saveFailed`。
  final String reason;

  /// 临界体内确认的当日草稿：写入成功 = 写下去的那份；其余 = 写之前的
  /// 当日草稿（没有则 null）。
  final DailyPlanDraft? draft;

  /// 本次是否真的落了盘。
  final bool written;

  /// 读失败时的读态（`corrupted` / `badVersion` / `ioError`；其余为 null）。
  final String? readState;
}

/// 每日规划草稿存储（独立键 [StorageKeys.dailyPlan]；仅当日有效）。
class DailyPlanStore {
  /// 构建草稿存储层（[now] = 注入时钟，按设备本地日取「今天」）。
  DailyPlanStore({
    required this.rawStore,
    required this.queue,
    required this.gate,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// 底层原始存储（文件 IO 只在 storage 层发生）。
  final RawStore rawStore;

  /// 串行写队列（与主库 / 待办共用一条链）。
  final WriteQueue queue;

  /// 维护闸门（清空 / 恢复期间不写）。
  final MaintenanceGate gate;

  /// 注入时钟。
  final DateTime Function() _now;

  /// 草稿键。
  static const String key = StorageKeys.dailyPlan;

  /// 真写成功后的回调（失败 / 本次不写 / 过期清理都不发）。
  void Function()? onChanged;

  /// 「今天」（设备本地日，`YYYY-MM-DD`；每次取都读一次时钟）。
  String get todayKey => _dateKeyOf(_now());

  /// 读当日草稿。
  ///
  /// 盘上没有草稿、或草稿不属于今天 → `empty`（过期草稿不返回，见文件头
  /// 「当日失效」）；读不出来按五态如实返回，**不伪装成 `empty`**。
  Future<DailyPlanRead> load() async {
    final today = _dateKeyOf(_now());
    final raw = await _readRaw();
    if (raw.state == RawReadState.absent) {
      return const DailyPlanRead('empty');
    }
    if (raw.state == RawReadState.ioError) {
      return const DailyPlanRead('ioError');
    }
    final decoded = _decodeDailyPlanEnvelope(raw.value);
    if (decoded.state != 'ok') {
      return DailyPlanRead(decoded.state);
    }
    final draft = decoded.draft!;
    if (draft.dateKey == today) {
      return DailyPlanRead('ok', draft: draft, updatedAt: decoded.updatedAt);
    }
    // ⚠️ 过期草稿：不返回，顺手删掉（不留历史）；删不掉不改读结论。
    final discarded = await _discardStale(today);
    return DailyPlanRead('empty', staleDiscarded: discarded);
  }

  /// **读 → 改 → 写**（写路径唯一入口）。
  ///
  /// · [fn] 拿到「当日草稿」（没有则空草稿，`dateKey` = 今天），返回新草稿；
  ///   返回 null = 本次不写（`ok`、`written == false`）。
  /// · 读不出来（`corrupted` / `badVersion` / `ioError`）→ `readFailed`，
  ///   **一律不写**（否则会整份覆盖坏档）。
  /// · 新草稿的 `dateKey` ≠ 今天 → `notToday`（过期草稿不落盘）；过不了读侧
  ///   同一套结构校验 → `invalidDraft`（不许写出读不回来的东西）。
  /// · 本方法不抛异常：维护闸门关闭 / 清空 journal 在途 / 事务锁等待超时 →
  ///   `busy`；写盘失败或事务失败 → `saveFailed`。
  Future<DailyPlanWriteResult> mutate(
    DailyPlanDraft? Function(DailyPlanDraft current) fn,
  ) async {
    if (!gate.isOpen) {
      return const DailyPlanWriteResult(ok: false, reason: 'busy');
    }
    final DailyPlanWriteResult result;
    try {
      result = await queue.submit<DailyPlanWriteResult>(() async {
        return rawStore.transaction<DailyPlanWriteResult>(() async {
          if (!gate.isOpen) {
            return const DailyPlanWriteResult(ok: false, reason: 'busy');
          }
          final journal = await rawStore.read(StorageKeys.clearUndo);
          if (journal.state != RawReadState.absent) {
            return const DailyPlanWriteResult(ok: false, reason: 'busy');
          }
          // ⚠️ 「今天」与写入时刻取**同一次**时钟读数（任务出队时才取）。
          final stamped = _now();
          final today = _dateKeyOf(stamped);
          final current = await _loadCurrent(today);
          if (!current.readable) {
            return DailyPlanWriteResult(
              ok: false,
              reason: 'readFailed',
              draft: current.draft,
              readState: current.state,
            );
          }
          final DailyPlanDraft? next;
          try {
            next = fn(current.draft ?? DailyPlanDraft.empty(today));
          } on Object {
            return const DailyPlanWriteResult(ok: false, reason: 'saveFailed');
          }
          if (next == null) {
            return DailyPlanWriteResult(
              ok: true,
              reason: '',
              draft: current.draft,
            );
          }
          if (next.dateKey != today) {
            return DailyPlanWriteResult(
              ok: false,
              reason: 'notToday',
              draft: current.draft,
            );
          }
          if (DailyPlanDraft.decode(next.toMap(updatedAt: 0)) == null) {
            return DailyPlanWriteResult(
              ok: false,
              reason: 'invalidDraft',
              draft: current.draft,
            );
          }
          final ok = await rawStore.write(
            key,
            jsonEncode(next.toMap(updatedAt: stamped.millisecondsSinceEpoch)),
          );
          if (!ok) {
            return DailyPlanWriteResult(
              ok: false,
              reason: 'saveFailed',
              draft: current.draft,
            );
          }
          return DailyPlanWriteResult(
            ok: true,
            reason: '',
            draft: next,
            written: true,
          );
        });
      });
    } on RawStoreTransactionException catch (error) {
      // ⚠️ 文件后端：锁等待超时 = 回调没执行 = 什么都没写 → busy；
      //   其余事务失败 = 结果不明 → 不谎报成功。
      return DailyPlanWriteResult(
        ok: false,
        reason: error.code == 'lockTimeout' ? 'busy' : 'saveFailed',
      );
    } on Object {
      return const DailyPlanWriteResult(ok: false, reason: 'saveFailed');
    }
    // ⚠️ 队列临界段之外发通知（此刻盘上已是新值；失败 / 不写不发）。
    if (result.ok && result.written) onChanged?.call();
    return result;
  }

  /// 写回晨间推荐 + 用户勾选（agent 层草稿口的写入口；内部仍走 [mutate]）。
  ///
  /// [selected] 为 null = 清回「尚未勾选」；非 null = 以本次列表整体替换。
  Future<DailyPlanWriteResult> saveSelection({
    required List<DailyPlanItem> recommended,
    required List<DailyPlanItem>? selected,
    Map<String, int>? timing,
    String? dateKey,
  }) {
    return mutate(
      (current) => dateKey != null && dateKey != current.dateKey
          ? DailyPlanDraft.empty(dateKey)
          : current.copyWith(
              timing: timing,
              recommended: List<DailyPlanItem>.unmodifiable(recommended),
              selected: selected == null
                  ? null
                  : List<DailyPlanItem>.unmodifiable(selected),
            ),
    );
  }

  /// 写回「已关闭（不用了）」的晚间条目 id（去重 + 排序；内部仍走 [mutate]）。
  Future<DailyPlanWriteResult> saveDismissed(Iterable<String> ids) {
    final ordered = <String>{...ids}.toList()..sort();
    return mutate(
      (current) =>
          current.copyWith(dismissed: List<String>.unmodifiable(ordered)),
    );
  }

  /// 写回晚间复盘数 A / B（页面装载时快照；内部仍走 [mutate]）。
  Future<DailyPlanWriteResult> saveEveningSnapshot({
    required int completed,
    required int dueToday,
  }) {
    return mutate(
      (current) => current.copyWith(
        eveningCompleted: completed,
        eveningDueToday: dueToday,
      ),
    );
  }

  /// 读一次原始值（读抛异常不等于键不存在 → 如实报读不出来）。
  Future<RawRead> _readRaw() async {
    try {
      return await rawStore.read(key);
    } on Object {
      return const RawRead(RawReadState.ioError);
    }
  }

  /// 临界体内用的当日草稿读法：过期草稿等同「没有」（不在这里删）。
  Future<DailyPlanRead> _loadCurrent(String today) async {
    final raw = await _readRaw();
    if (raw.state == RawReadState.absent) {
      return const DailyPlanRead('empty');
    }
    if (raw.state == RawReadState.ioError) {
      return const DailyPlanRead('ioError');
    }
    final decoded = _decodeDailyPlanEnvelope(raw.value);
    if (decoded.state != 'ok') {
      return DailyPlanRead(decoded.state);
    }
    final draft = decoded.draft!;
    return draft.dateKey == today
        ? DailyPlanRead('ok', draft: draft, updatedAt: decoded.updatedAt)
        : const DailyPlanRead('empty');
  }

  /// 删掉盘上的过期草稿（best-effort；返回是否确实删掉）。
  ///
  /// ⚠️ 与清空槽同一纪律：排既有写队列 + 事务 + 清空 journal 在途则不动。
  /// ⚠️ **事务内重读确认**盘上仍是「可解析且非今日」的草稿才删 → 不会误删
  ///   另一引擎刚写入的今日草稿，也不动读不出来的坏档。
  Future<bool> _discardStale(String today) async {
    if (!gate.isOpen) return false;
    try {
      return await queue.submit<bool>(() async {
        return rawStore.transaction<bool>(() async {
          if (!gate.isOpen) return false;
          final journal = await rawStore.read(StorageKeys.clearUndo);
          if (journal.state != RawReadState.absent) return false;
          final current = await _readRaw();
          if (current.state == RawReadState.absent) return true;
          if (current.state != RawReadState.present) return false;
          final decoded = _decodeDailyPlanEnvelope(current.value);
          if (decoded.state != 'ok' || decoded.draft!.dateKey == today) {
            return false;
          }
          final state = await rawStore.removeState(key);
          return state == RawReadState.absent;
        });
      });
    } on Object {
      return false;
    }
  }

  /// 启动装载时顺手清掉**不属于今天**的草稿（C7）。
  ///
  /// ⚠️ **只给 `StorageService` 的装载事务调用**（本方法不排队、不开事务：
  ///   调用方必须已在同一条队列 + 同一个 `rawStore.transaction` 内）；其它
  ///   场合请用 [load]（读时懒删）或 [mutate]（写入口）。
  /// ⚠️ 坏档 / 读失败 / 清空 journal 在途 → 原样不动（不误删、不猜）；任何
  ///   异常吞掉（清理失败不阻断启动，下次装载再试）。
  Future<void> purgeStaleInLoadTransaction() async {
    try {
      if (!gate.isOpen) return;
      final journal = await rawStore.read(StorageKeys.clearUndo);
      if (journal.state != RawReadState.absent) return;
      final raw = await _readRaw();
      if (raw.state != RawReadState.present) return;
      final decoded = _decodeDailyPlanEnvelope(raw.value);
      if (decoded.state != 'ok') return;
      if (decoded.draft!.dateKey == _dateKeyOf(_now())) return;
      await rawStore.removeState(key);
    } on Object {
      // best-effort：启动清理失败不影响装载结果。
    }
  }

  /// 设备本地日 → `YYYY-MM-DD`（与仪式计算模块同一口径：先 `toLocal()`）。
  static String _dateKeyOf(DateTime now) {
    final local = now.toLocal();
    return todoFmtIso(local.year, local.month, local.day);
  }
}

/// 解一份草稿件列表；不合法（非列表 / 超上限 / 缺字段 / id 重复）→ null。
List<DailyPlanItem>? _decodeDailyPlanItems(Object? raw) {
  if (raw is! List) return null;
  final out = <DailyPlanItem>[];
  final ids = <String>{};
  for (final entry in raw) {
    if (entry is! Map) return null;
    final id = entry['id'];
    final title = entry['title'];
    if (id is! String || id.isEmpty || title is! String) return null;
    if (!ids.add(id)) return null;
    out.add(DailyPlanItem(id: id, title: title));
  }
  return List<DailyPlanItem>.unmodifiable(out);
}

/// 解「已关闭」的条目 id 列表：缺失 / null = 空列表（该字段可省略，等价于
/// 「没关过任何一条」）；非列表 / 空串 / 重复 id → null（不合法，不静默丢字段）。
List<String>? _decodeDismissed(Object? raw) {
  if (raw == null) return const <String>[];
  if (raw is! List) return null;
  final out = <String>[];
  final ids = <String>{};
  for (final entry in raw) {
    if (entry is! String || entry.isEmpty) return null;
    if (!ids.add(entry)) return null;
    out.add(entry);
  }
  return List<String>.unmodifiable(out);
}

/// 解一个复盘数：缺失 / null = 未生成；非负整数 = 取值；其余 → 不合法。
_DailyPlanCount _decodeDailyPlanCount(Object? raw) {
  if (raw == null) return (ok: true, value: null);
  if (raw is int && raw >= 0) return (ok: true, value: raw);
  return (ok: false, value: null);
}

/// 解整份信封：先判版本（不认识的版本不猜形状），再校验结构与草稿字段。
_DailyPlanDecoded _decodeDailyPlanEnvelope(Object? value) {
  Object? parsed;
  try {
    parsed = value is String ? jsonDecode(value) : value;
  } on Object {
    return (state: 'corrupted', draft: null, updatedAt: 0);
  }
  if (parsed is! Map) return (state: 'corrupted', draft: null, updatedAt: 0);
  final version = parsed['version'];
  // ⚠️ v1 = 可解析的旧格式（评审 M3）：按当前结构读出（缺 dismissed → 空
  //   列表），下次写入落 v2。其它版本仍按 badVersion 原样保留。
  if (version is! int ||
      (version != kDailyPlanVersion && version != kDailyPlanLegacyVersionV1)) {
    return (state: 'badVersion', draft: null, updatedAt: 0);
  }
  final updatedAt = parsed['updatedAt'];
  if (updatedAt is! int || updatedAt < 0) {
    return (state: 'corrupted', draft: null, updatedAt: 0);
  }
  final draft = DailyPlanDraft.decode(parsed);
  if (draft == null) return (state: 'corrupted', draft: null, updatedAt: 0);
  return (state: 'ok', draft: draft, updatedAt: updatedAt);
}
