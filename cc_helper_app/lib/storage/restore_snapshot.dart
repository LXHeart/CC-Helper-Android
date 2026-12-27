// PA-3A · 恢复前的本机快照。调用方持有应用写队列和 RawStore 目录事务。
// 快照不复用清空槽，也不含密钥、清空日志或自动备份文件。
import 'dart:async';
import 'dart:convert';

import 'envelope.dart';
import 'raw_store.dart';
import 'settings_backup.dart';

/// 导入负载键 → 独立存储键。主信封、对话与动态归档键另行处理。
const Map<String, String> restoreStoreKeys = <String, String>{
  'todo': StorageKeys.todo,
  'personalMemory': StorageKeys.personalMemory,
  'preferences': StorageKeys.preferences,
  'weeklySummaries': StorageKeys.weeklySummaries,
  'notes': StorageKeys.notes,
  'habits': StorageKeys.habits,
  'schedule': StorageKeys.schedule,
  'sleep': StorageKeys.sleep,
  'ledgerBudget': StorageKeys.ledgerBudget,
  'scheduledTasks': StorageKeys.scheduledTasks,
};

/// 快照准备失败。只向上交原因码，不携带路径或数据。
class RestoreSnapshotException implements Exception {
  /// 构造快照错误。
  const RestoreSnapshotException(this.reason);

  /// 读取、序列化、写入与回读验证失败分别报告。
  final String reason;
}

/// 恢复前整库原始值，null 专指已确认不存在的键。
class RestoreSnapshot {
  RestoreSnapshot._(this._store, this._before);

  /// 本机临时快照。若回滚失败则保留，后续恢复不得覆盖它。
  static const String key = '${StorageKeys.main}_restore_snapshot';

  final RawStore _store;
  final Map<String, dynamic> _before;

  static final _blocked = Expando<bool>();

  /// 同一后端的独立仓储也必须拒绝访问，原始后端仅留给装载事务重试回滚。
  static void blockBusiness(RawStore store, bool blocked) {
    _blocked[store] = blocked ? true : null;
  }

  // 旧快照允许缺少本机触达键。仅在显式写集涉及它们时随事务保存。
  static const _optional = {
    'cc.outreach.v1',
    'cc.outreach.clues.v1',
    'cc.proactive.inbox.v1',
  };
  static const _fixedKeys = <String>{
    StorageKeys.main,
    StorageKeys.prefsShadow,
    StorageKeys.dailyPlan,
    StorageKeys.chat,
    StorageKeys.chatArchiveIndex,
  };

  // 快照存在且阶段为 rollbackRequired = 尚未提交。删除快照是唯一提交点。
  // 启动重试只还原本轮写集，绝不把未涉及的域回退到旧快照。
  static const _phase = 'rollbackRequired';

  /// 装载事务内检查、重放并核对未完成的回滚。未知版本、损坏或读失败一律保留现场。
  static Future<bool> recoverPending(RawStore store) async {
    try {
      final read = await store.read(key);
      if (read.state == RawReadState.absent) return true;
      // 核对与重放期间不能让独立读端把中间状态当作当前库。
      blockBusiness(store, true);
      if (read.state != RawReadState.present || read.value is! String) {
        return false;
      }
      final before = jsonDecode(read.value! as String);
      if (before is! Map<String, dynamic> ||
          before['version'] is! int ||
          !const {1, 2}.contains(before['version']) ||
          before['phase'] != _phase ||
          before['targets'] is! List) {
        return false;
      }
      final targets = (before['targets'] as List<dynamic>).cast<String>();
      final fixed = {..._fixedKeys, ...restoreStoreKeys.values};
      final prefix = StorageKeys.chatArchiveKey('');
      bool validName(String name) =>
          fixed.contains(name) ||
          _optional.contains(name) ||
          name == SettingsBackup.key ||
          (name.startsWith(prefix) &&
              RegExp(r'^[A-Za-z0-9_-]+$')
                  .hasMatch(name.substring(prefix.length)));
      final scoped = before['version'] == 2;
      if (scoped && !_validExperienceTargets(targets.toSet()) ||
          !scoped && !fixed.every(before.containsKey) ||
          targets.isEmpty ||
          !targets.every(
            (name) =>
                validName(name) &&
                name != StorageKeys.dailyPlan &&
                before.containsKey(name),
          )) {
        return false;
      }
      final snapshot = RestoreSnapshot._(store, before);
      return await snapshot.rollback(targets) &&
          await snapshot.discard() == RawReadState.absent;
    } on Object {
      return false;
    }
  }

  // A local experience write must not scan unrelated chat, notes or tasks.
  static bool _validExperienceTargets(Set<String> keys) =>
      keys.containsAll({StorageKeys.personalMemory, 'cc.outreach.v1'}) &&
      {
        StorageKeys.personalMemory,
        'cc.outreach.v1',
        StorageKeys.notes,
      }.containsAll(keys);

  /// 同时记录已归档的话题和将要写入的新话题，以便撤销新增文件。
  static Future<RestoreSnapshot> snapshot(
    RawStore store, {
    required Set<String> targets,
    Iterable<String> archiveIds = const <String>[],
  }) async {
    final scoped = _validExperienceTargets(targets);
    final before = <String, Object?>{
      'version': scoped ? 2 : 1,
      'phase': _phase,
      'targets': targets.toList(),
    };
    Future<void> capture(String name) async {
      final raw = await store.read(name);
      if (raw.state == RawReadState.ioError ||
          (raw.state == RawReadState.present && raw.value == null)) {
        throw const RestoreSnapshotException('snapshotReadFailed');
      }
      before[name] = raw.state == RawReadState.present ? raw.value : null;
    }

    try {
      final prior = await store.read(key);
      if (prior.state == RawReadState.ioError) {
        throw const RestoreSnapshotException('snapshotReadFailed');
      }
      if (prior.state == RawReadState.present) {
        throw const RestoreSnapshotException('snapshotPending');
      }
      if (scoped) {
        for (final name in targets) {
          await capture(name);
        }
      } else {
        for (final name in [..._fixedKeys, ...restoreStoreKeys.values]) {
          await capture(name);
        }
        for (final name in targets.intersection(_optional)) {
          await capture(name);
        }
        if (targets.contains(SettingsBackup.key)) {
          await capture(SettingsBackup.key);
        }
        final ids = archiveIds.toSet();
        final index = before[StorageKeys.chatArchiveIndex];
        if (index != null) {
          final decoded = index is String ? jsonDecode(index) : index;
          if (decoded is! Map || decoded['sessions'] is! List) {
            throw const RestoreSnapshotException('snapshotReadFailed');
          }
          for (final row in decoded['sessions'] as List<dynamic>) {
            if (row is! Map || row['id'] is! String) {
              throw const RestoreSnapshotException('snapshotReadFailed');
            }
            ids.add(row['id'] as String);
          }
        }
        for (final id in ids) {
          // 归档 id 来自文件内容，不能直接拼成路径。
          if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) {
            throw const RestoreSnapshotException('snapshotReadFailed');
          }
          await capture(StorageKeys.chatArchiveKey(id));
        }
      }
    } on RestoreSnapshotException {
      rethrow;
    } on Object {
      throw const RestoreSnapshotException('snapshotReadFailed');
    }

    final String encoded;
    final Map<String, dynamic> copy;
    try {
      encoded = jsonEncode(before);
      copy = jsonDecode(encoded) as Map<String, dynamic>;
      if (!sameRaw(before, copy)) {
        throw const FormatException('快照往返不一致');
      }
    } on Object {
      throw const RestoreSnapshotException('snapshotUnsupported');
    }
    final snapshot = RestoreSnapshot._(store, copy);
    try {
      if (!await store.write(key, encoded)) {
        throw const RestoreSnapshotException('snapshotWriteFailed');
      }
      final check = await store.read(key);
      if (check.state != RawReadState.present || check.value != encoded) {
        throw const RestoreSnapshotException('snapshotVerifyFailed');
      }
    } on Object catch (error) {
      if (await snapshot.discard() != RawReadState.absent) {
        throw const RestoreSnapshotException('snapshotCleanupFailed');
      }
      if (error is RestoreSnapshotException) rethrow;
      throw const RestoreSnapshotException('snapshotWriteFailed');
    }
    return snapshot;
  }

  /// 按写入的逆序还原。只碰本次尝试过的键，失败的键也要核对是否实际落盘。
  /// 一键失败仍继续还原其余键，最终以逐键回读为准。
  Future<bool> rollback(Iterable<String> attempted) async {
    var complete = true;
    for (final name in attempted.toSet().toList().reversed) {
      if (!_before.containsKey(name)) {
        complete = false;
        continue;
      }
      final value = _before[name];
      bool matches(RawRead read) => value == null
          ? read.state == RawReadState.absent
          : read.state == RawReadState.present && sameRaw(read.value, value);
      try {
        if (matches(await _store.read(name))) continue;
        if (value == null) {
          await _store.remove(name);
        } else {
          await _store.write(name, value as Object);
        }
        if (!matches(await _store.read(name))) complete = false;
      } on Object {
        complete = false;
      }
    }
    return complete;
  }

  /// 同一目录事务内读取的本机待办原值，供恢复时核对已发布周期。
  Object? get previousTodo => _before[StorageKeys.todo];

  /// 在本次快照内核对定时任务的已执行点。
  Object? get previousScheduledTasks => _before[StorageKeys.scheduledTasks];

  // 恢复本身已取得目录事务。仅放行本次注入的历史写入，不放行并发业务调用。
  static final _chatWriter = Object();

  /// 在写集内提交活动对话，沿用原历史源的校验和序列化。
  Future<bool> writeChat(Future<bool> Function() action) async {
    final access = _BusinessAccess(_store, true);
    try {
      return await runZoned(action, zoneValues: {_chatWriter: access});
    } finally {
      access.active = false;
    }
  }

  /// 清除临时快照。删除可能已生效才抛错，只有回读到原快照才能反向写库。
  Future<RawReadState> discard() async {
    try {
      if (await _store.remove(key)) return RawReadState.absent;
    } on Object {
      // 继续持有目录锁，按原始内容核实提交点。
    }
    try {
      final read = await _store.read(key);
      if (read.state == RawReadState.absent) return RawReadState.absent;
      if (read.state == RawReadState.present &&
          read.value == jsonEncode(_before)) {
        return RawReadState.present;
      }
    } on Object {
      // 读取错误或无法识别的快照都不能作为回滚依据。
    }
    return RawReadState.ioError;
  }
}

/// 业务操作取到目录锁后检查持久快照。已启动的其他引擎也能看到维护状态。
/// 同一笔业务事务中的读写共享这次判定，不再嵌套申请目录锁。
class RestoreBusinessStore implements RawStore {
  /// 装载、快照和回滚自身使用原始后端。
  RestoreBusinessStore(this._store);
  final RawStore _store;
  static final _accessKey = Object();
  bool get _blocked => RestoreSnapshot._blocked[_store] == true;

  /// 只有当前业务事务已在目录锁内确认没有遗留快照，才能访问底层原始键。
  _BusinessAccess? get _access {
    final access = Zone.current[_accessKey];
    if (access is _BusinessAccess &&
        access.active &&
        identical(access.store, _store)) {
      return access;
    }
    return null;
  }

  /// 没有已核对的事务，或刚进入维护期时均不得直接读取底层原始键。
  bool get accessAllowed => !_blocked && _access?.allowed == true;

  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      _store.transaction(() async {
        var allowed = false;
        try {
          allowed =
              !_blocked &&
              (await _store.read(RestoreSnapshot.key)).state ==
                  RawReadState.absent;
        } on Object {
          // 无法证明缺席时，各仓储沿用自己的读取错误 / 忙碌分支。
        }
        final access = _BusinessAccess(_store, allowed);
        try {
          return await runZoned(action, zoneValues: {_accessKey: access});
        } finally {
          access.active = false;
        }
      });

  /// 单次操作也在锁内核对。维护期间返回各接口约定的失败值。
  Future<T> guarded<T>(T failure, Future<T> Function() action) async {
    if (_blocked) return failure;
    final access = _access;
    if (access != null) {
      if (!access.allowed) return failure;
      return action();
    }
    try {
      return await transaction(() async {
        if (!accessAllowed) return failure;
        return action();
      });
    } on RawStoreTransactionException {
      return failure;
    }
  }

  @override
  Future<RawRead> read(String key) =>
      guarded(const RawRead(RawReadState.ioError), () => _store.read(key));

  @override
  Future<bool> write(String key, Object value) {
    final writer = Zone.current[RestoreSnapshot._chatWriter];
    if (key == StorageKeys.chat &&
        writer is _BusinessAccess &&
        writer.active &&
        identical(writer.store, _store)) {
      return _store.write(key, value);
    }
    return guarded(false, () => _store.write(key, value));
  }

  @override
  Future<bool> remove(String key) => guarded(false, () => _store.remove(key));

  @override
  Future<RawReadState> removeState(String key) =>
      guarded(RawReadState.ioError, () => _store.removeState(key));
}

class _BusinessAccess {
  _BusinessAccess(this.store, this.allowed);
  final RawStore store;
  final bool allowed;
  bool active = true;
}
