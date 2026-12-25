import 'dart:convert';

import '../storage/raw_store.dart';
import '../storage/storage_service.dart';
import 'tool_registry.dart';

/// 读操作、可逆写和必须经确认卡的操作。
enum ToolRisk {
  /// 查询和计算。
  read,

  /// 可编辑或撤销的记录。
  write,

  /// 删除、批量清理和启用自动任务。
  destructive,
}

/// 注册工具不自动授予删除权限。工具自行解析目标并生成对应的确认卡。
abstract final class ToolPolicy {
  static const _restricted = {
    'expiry.delete',
    'expiry.handle',
    'expiry.category.delete',
    'ledger.delete',
    'ledger.clear',
    'ledger.subscription.delete',
    'todo.clear_completed',
    'weight.delete',
    'notes.delete',
    'habit.delete',
    'schedule.delete',
    'sleep.delete',
    'scheduled_task.add',
    'scheduled_task.resume',
  };

  static const _writes = {
    'expiry.add',
    'expiry.update',
    'expiry.ack',
    'expiry.restore',
    'expiry.category.add',
    'expiry.category.rename',
    'habit.add',
    'habit.check_in',
    'habit.uncheck',
    'habit.update',
    'habit.water_log',
    'habit.exercise_log',
    'ledger.budget.set',
    'ledger.subscription.add',
    'ledger.subscription.confirm',
    'ledger.subscription.dismiss',
    'ledger.subscription.setActive',
    'ledger.add',
    'ledger.update',
    'notes.add',
    'notes.append',
    'notes.update',
    'notes.attachSummary',
    'schedule.add',
    'schedule.update',
    'schedule.to_todo',
    'scheduled_task.pause',
    'scheduled_task.run',
    'sleep.add',
    'sleep.update',
    'todo.add',
    'todo.update',
    'todo.complete',
    'todo.undo',
    'todo.uncomplete',
    'weight.add',
    'weight.update',
    'weight.settings',
  };

  /// 只记录已注册的动作名，绝不保存调用参数或模型返回的正文。
  static String action(ToolSpec spec, Map<String, Object> args) {
    if (!spec.id.startsWith('kit.')) return spec.id.split('.').last;
    final properties = spec.jsonSchema['properties'];
    final field = properties is Map ? properties['action'] : null;
    final options = field is Map ? field['enum'] : null;
    final action = args['action'];
    return action is String && options is List && options.contains(action)
        ? action
        : 'query';
  }

  /// null 表示声明与授权不一致，执行器在调用工具前拒绝。
  static ToolRisk? risk(ToolSpec spec, Map<String, Object> args) {
    if (_restricted.contains(spec.id)) {
      return spec.needsConfirm && spec.isWrite ? ToolRisk.destructive : null;
    }
    const dangerous = {
      'delete',
      'clear',
      'clear_completed',
      'remove',
      'purge',
      'reset',
      'destroy',
    };
    if (spec.needsConfirm ||
        dangerous.contains(spec.id.split('.').last) ||
        dangerous.contains(args['action']) ||
        (spec.isWrite && !_writes.contains(spec.id))) {
      return null;
    }
    return spec.isWrite || spec.id == 'alarm.set'
        ? ToolRisk.write
        : ToolRisk.read;
  }
}

/// 独立于备份的本地操作记录，沿用业务写队列。
class ToolActivityStore {
  /// 使用当前会话的存储目录。
  const ToolActivityStore(this._storage);
  final StorageService _storage;
  static const _key = 'cc.ai.activity.v1';

  Future<List<Map<String, dynamic>>> _recent(DateTime now) async {
    final read = await _storage.rawStore.read(_key);
    if (read.state == RawReadState.absent) return [];
    if (read.state != RawReadState.present) {
      throw StateError('activityReadFailed');
    }
    final data = jsonDecode(read.value as String) as List;
    final cutoff = now
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch;
    return data
        .whereType<Map<String, dynamic>>()
        .where((row) => row['time'] is int && (row['time'] as int) >= cutoff)
        .take(2000)
        .toList();
  }

  /// 新记录在前。读取时也清理过期记录。
  Future<List<Map<String, dynamic>>> list() => _storage.queue.submit(() async {
    final rows = await _recent(DateTime.now());
    if (rows.isEmpty) {
      await _storage.rawStore.remove(_key);
    } else {
      await _storage.rawStore.write(_key, jsonEncode(rows));
    }
    return rows;
  });

  /// 记录失败不影响业务结果，避免已经成功的写被重试。
  Future<void> record(
    ToolSpec spec,
    String action,
    ToolStatus result,
    bool confirmed,
  ) async {
    try {
      await _storage.queue.submit(() async {
        final now = DateTime.now();
        final rows = await _recent(now);
        await _storage.rawStore.write(
          _key,
          jsonEncode([
            {
              'time': now.millisecondsSinceEpoch,
              'tool': spec.id,
              'action': action,
              'status': result.name,
              'confirmed': confirmed,
            },
            ...rows.take(1999),
          ]),
        );
      });
    } on Object {
      return;
    }
  }
}
