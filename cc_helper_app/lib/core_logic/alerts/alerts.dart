// ============================================================================
// core_logic/alerts/ —— L1 移植层：L1 `alerts.js`（156 行 / 3 导出）→ Dart
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2「模块映射表」
//       （`alerts.js` → `core_logic/alerts/`；**落盘改经 storage 层接口注入**）。
//
// 【移植纪律】
//   · 本包**纯 Dart、零 Flutter 依赖**；
//   · **判定复用 core**（`decorate` / `reachedBuckets` / `hasBit` / `addBit`）；
//   · **落盘不内嵌** —— 存储能力经 [AlertStorage] 接口注入（§2.2 备注）；
//   · 原 JS 实现是**权威**：Dart 输出必须与金样本**逐值一致**。
//
// 【映射来源】tool/l1_golden/source/utils/alerts.js（历史业务规则兼容快照）
//
// 【口径要点】
//   · 档位用「区间」而非「点集」；**同一物品同一档位只提醒一次**（去重位置于
//     `item.alerted`）；一次扫描**只发一条**提醒（取最紧迫档位），越过的档位
//     **一并置位、不补发**；
//   · **档位到达/去重记录** 与 **是否发通知** 是两件事（CR-007）：已静音
//     （`ackAt`）或已终局归档（`handledAt`）的物品**照常置位**，但**不产生普通提醒**；
//   · 免打扰时段内**静默挂起**终局提示（**绝不提前写 `handledAt`** · CR-008）。
// ============================================================================

import 'dart:convert';

import '../core/core.dart';

/// 提醒扫描的**存储能力**（由 storage 层实现；本包**不碰 IO**）。
///
/// 照搬 `alerts.js` 对 `storage.js` 的依赖面：
/// · [canWrite] —— 是否允许写入；
/// · [commitInternal] —— 在统一写队列里执行一次「改内存 + 落盘」的内部事务。
abstract class AlertStorage {
  /// 是否允许写入（读资格正常 + 无模块级错误）。
  bool get canWrite;

  /// 执行一次内部事务（改库 + 落盘）；成功返回 true。
  ///
  /// 事务体在**出队时**执行（照搬 `commitInternal` 的队列语义）。
  Future<bool> commitInternal(Future<bool> Function() apply);
}

/// 扫描结果（同步返回的**预览**；落盘后另有回执）。
class AlertScanResult {
  /// 构造扫描结果。
  const AlertScanResult({
    required this.alerts,
    required this.finals,
    this.ok = false,
  });

  /// 本次新触发的普通提醒（装饰后的物品）。
  final List<CoreRecord> alerts;

  /// 本次新触发的终局提示（装饰后的物品）。
  final List<CoreRecord> finals;

  /// 事务是否成功落盘。
  final bool ok;
}

/// 一趟「普通提醒」扫描：对新到达且未记录的档位**置位去重位**。
///
/// 幂等（已置的档位跳过）。
///
/// ⚠️ **提醒关闭时照常记录 `alerted`**（保证重新开启后**不补发历史提醒**），
///   但不产生任何提示。
bool alertsPassAlerts(CoreDb db, List<CoreRecord> freshOut) {
  var changed = false;
  final items = db['items'];
  if (items is! List) return false;
  final threshold = db['threshold'] is num
      ? (db['threshold'] as num).toInt()
      : 7;
  for (final raw in items) {
    if (raw is! Map) continue;
    // ⚠️ **读用拷贝，写用原对象**：原实现是**就地改 `item.alerted`**（去重位落库靠它）
    //   → 写必须落到 `raw` 上；用拷贝写会**丢置位**（提醒会被重复触发）。
    final it = coreAsRecord(raw);
    final d = coreDecorate(it);
    if (d['status'] == 'invalid') continue;
    final days = d['days'];
    final reached = coreReachedBuckets(
      days is num ? days.toInt() : -1,
      threshold,
    );
    if (reached.isEmpty) continue;
    // 静音 / 已处理：只置位，不提醒（CR-007）
    final silenced = coreTruthy(it['ackAt']) || coreTruthy(it['handledAt']);
    var fire = false;
    for (final ch in reached) {
      if (coreHasBit(raw['alerted'], ch)) continue;
      raw['alerted'] = coreAddBit(raw['alerted'], ch);
      changed = true;
      fire = true;
    }
    if (fire && !silenced && db['notify'] == true) freshOut.add(d);
  }
  return changed;
}

/// 一趟「终局」扫描：对曾静音且已过期的物品写一次 `handledAt` 归档。
///
/// 幂等。免打扰期间**静默挂起**（不提示也**绝不写 handledAt** · CR-008）。
bool alertsPassFinals(CoreDb db, List<CoreRecord> finalsOut) {
  if (db['notify'] != true) return false;
  final dnd = coreInDnd();
  var changed = false;
  final items = db['items'];
  if (items is! List) return false;
  for (final raw in items) {
    if (raw is! Map) continue;
    final it = coreAsRecord(raw);
    if (!coreTruthy(it['ackAt'])) continue; // 只对「先别提醒」过的物品做终局提示
    if (coreTruthy(it['handledAt'])) continue; // 已提示过 → 不再提示
    final d = coreDecorate(it);
    if (d['status'] != 'expired') continue; // 还没到期 → 等到期那天
    if (dnd) continue; // 免打扰：静默挂起，不提示也不归档（CR-008）
    // ⚠️ **就地改原对象**（见 `alertsPassAlerts` 的同款说明）。
    raw['handledAt'] = coreNow().millisecondsSinceEpoch;
    changed = true;
    finalsOut.add(d);
  }
  return changed;
}

/// 扫描提醒（置位去重位，返回**本次新触发**的提醒列表）。
///
/// [storage] 存储能力（注入）；[onSettled] 落盘回执回调（可空）。
Future<AlertScanResult> alertsScanAlerts(
  AlertStorage storage, [
  void Function(AlertScanResult result)? onSettled,
]) {
  return alertsScan(storage, true, false, onSettled);
}

/// 扫描终局提示（对「先别提醒」过、且已过期的物品做**一次**终局提示，然后归档）。
Future<AlertScanResult> alertsScanFinals(
  AlertStorage storage, [
  void Function(AlertScanResult result)? onSettled,
]) {
  return alertsScan(storage, false, true, onSettled);
}

/// 进入工具时的一次性提醒流程（普通提醒 + 终局提示）。
Future<AlertScanResult> alertsScanAll(
  AlertStorage storage, [
  void Function(AlertScanResult result)? onSettled,
]) {
  return alertsScan(storage, true, true, onSettled);
}

/// 扫描的共同实现（照搬 `alerts.js` 的 `scan(withAlerts, withFinals, onSettled)`）。
///
/// ⚠️ **同步返回预览**（照搬原实现：两个页面都当同步对象用），
///   落盘结果经 [onSettled] 回执。
Future<AlertScanResult> alertsScan(
  AlertStorage storage,
  bool withAlerts,
  bool withFinals,
  void Function(AlertScanResult result)? onSettled,
) async {
  const empty = <CoreRecord>[];
  if (!storage.canWrite) {
    const result = AlertScanResult(alerts: empty, finals: empty, ok: false);
    onSettled?.call(result);
    return Future<AlertScanResult>.value(result);
  }

  // 预览：在库的一份**深拷贝**上跑（不污染真库）。
  // ⚠️ **批 10 S10-3 · C05-1**：此前把 `getDB()` 真库直接传进 `_passCopy`，
  //   `alerted` 去重位与 `handledAt` 归档在**预览阶段**就写进了内存真库；
  //   写队列的快照在出队时才取（此刻预览已改）→ 本次落盘一旦失败，快照回滚
  //   恢复的仍是「已置位」状态 → 之后每次扫描都判定档位已到达，提醒与终局
  //   提示**永不补发**。预览必须改在**深拷贝**上跑；落盘趟（下方队列内）仍对
  //   真库重跑（置位/归档只发生在成功的事务里）。
  final db = getDB();
  if (db == null) {
    const result = AlertScanResult(alerts: empty, finals: empty, ok: false);
    onSettled?.call(result);
    return Future<AlertScanResult>.value(result);
  }
  final preview = _passCopy(_deepCopyDb(db), withAlerts, withFinals);

  // 落盘：在统一写队列里对**真库**重跑一遍（照搬 `commitInternal`）。
  final ok = await storage.commitInternal(() async {
    final current = getDB();
    if (current == null) return false;
    final actual = _passCopy(current, withAlerts, withFinals);
    if (!actual.changed) return true;
    return true;
  });

  final result = AlertScanResult(
    alerts: preview.alerts,
    finals: preview.finals,
    ok: ok,
  );
  onSettled?.call(result);
  return result;
}

/// 扫描的内部实现（返回结果 + 是否置位/归档过）。
({List<CoreRecord> alerts, List<CoreRecord> finals, bool changed}) _passCopy(
  CoreDb db,
  bool withAlerts,
  bool withFinals,
) {
  final alerts = <CoreRecord>[];
  final finals = <CoreRecord>[];
  var changed = false;
  if (withAlerts) changed = alertsPassAlerts(db, alerts) || changed;
  if (withFinals) changed = alertsPassFinals(db, finals) || changed;
  return (alerts: alerts, finals: finals, changed: changed);
}

/// 库对象的一份**深拷贝**（JSON 往返，逐值等价）。
///
/// ⚠️ 库对象是「平面对象 + List/Map」的 JSON 形态（落盘/快照都经 `jsonEncode`）
///   → JSON 往返即**无损**深拷贝（storage 层 `commit` 快照同款手法）。
///   预览趟必须用它：`alertsPassAlerts` / `alertsPassFinals` 的写是**就地改
///   传入库里的条目对象**（`raw['alerted']` / `raw['handledAt']`）→ 传拷贝，
///   置位/归档才不会落到真库（C05-1）。
CoreDb _deepCopyDb(CoreDb db) {
  return jsonDecode(jsonEncode(db)) as CoreDb;
}
