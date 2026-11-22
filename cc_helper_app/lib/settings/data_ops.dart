// ============================================================================
// settings/data_ops.dart —— 设置页「数据」组的动作（导出 / 清空）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2「数据」组
//       + docs/android/architecture/development-plan.md §3 C-8（备份导出与清空契约）
//       + requirements/overview.md OV-6（不可逆操作必须显式确认，确认文案写清范围）
//
// 【归属说明】
//   计划 §4 批 7 的源码归属写明「`lib/settings/` 数据组行为」由 client-data-b7
//   落。本文件是**批 3 先行落地的最小实现**（设置页八分组必须完整可用）：
//     · 导出 = `StorageService.exportBackup()` 的**12 键信封**（**不含密钥**），
//       通道先给**剪贴板**；系统分享 / 文件通道留批 7（AF-5 三通道）；
//     · 清空全部 = `StorageService.clearAll()`（含密钥与临时态，undo journal
//       机制由批 7 补齐）；
//     · 模块级清空四行 = 账目 / 已完成待办走工具层仓储端口；物品 / 体重是
//       **Android 新增的两项独立清空能力**（AD-010②，走查门已照准），
//       在 storage 层补齐前**先在设置层按同一事务纪律落地**。
//
// 【纪律】
//   · 一切写走 `StorageService.commit`（快照回滚）；**失败不假报成功**（OV-2）；
//   · 清空**只清自己那一个域**（其余模块与密钥不受影响，AUX-AC-14）；
//   · **取消 = 什么都不做**（AUX-AC-07）。
// ============================================================================

import 'dart:convert';

import '../agent/data_repositories.dart';
import '../agent/persisted_data.dart';
import '../core_logic/core/core.dart';
import '../storage/storage_service.dart';
import 'key_store.dart';

/// 清空域（模块级清空四行）。
enum ClearScope {
  /// 账目。
  ledger,

  /// 已完成待办。
  completedTodos,

  /// 物品（**Android 新增独立清空能力**，AD-010②）。
  items,

  /// 体重记录（**Android 新增独立清空能力**，AD-010②）。
  weights,
}

/// 清空结果（**如实上报**，不谎报完成）。
class ClearOutcome {
  /// 构造清空结果。
  const ClearOutcome({required this.ok, this.reason, this.removed});

  /// 是否成功。
  final bool ok;

  /// 失败原因（成功时为 null）。
  final String? reason;

  /// 清掉的条数（**如实上报**，不编造）。
  final int? removed;
}

/// 导出结果（**12 键信封**；todo 读失败 → 整体导出失败，C-1）。
class ExportOutcome {
  /// 构造导出结果。
  const ExportOutcome({required this.ok, this.json, this.reason});

  /// 是否成功。
  final bool ok;

  /// 12 键 JSON 文本（成功时非空）。
  final String? json;

  /// 失败原因（成功时为 null）。
  final String? reason;
}

/// 设置页「数据」组的动作通道。
class DataOps {
  /// 构造动作通道。
  DataOps({required this.session, required this.keyStore});

  /// 存储会话。
  final StorageSession session;

  /// 密钥实现（**清空全部时一并清除**）。
  final FileKeyStore keyStore;

  /// 存储编排层。
  StorageService get storage => session.service;

  /// 导出 12 键备份（**不含密钥**；todo 读失败 → 整体失败）。
  Future<ExportOutcome> exportBackup() async {
    final result = await storage.exportBackup();
    if (!result.ok || result.json == null) {
      return ExportOutcome(ok: false, reason: _exportReason(result.reason));
    }
    return ExportOutcome(ok: true, json: result.json);
  }

  /// 清空全部数据（**含密钥与临时态**；AUX-AC-06）。
  Future<ClearOutcome> clearAll() async {
    final result = await storage.clearAll();
    if (!result.ok) {
      return ClearOutcome(ok: false, reason: _clearReason(result.status, result.reason));
    }
    // ⚠️ `clearAll` 已删掉密钥文件；这里同步**内存缓存**，免得界面还显示掩码。
    await keyStore.clear();
    return const ClearOutcome(ok: true, removed: null);
  }

  /// 模块级清空（**只清自己那一个域**；AUX-AC-14）。
  Future<ClearOutcome> clearModule(ClearScope scope) async {
    switch (scope) {
      case ClearScope.ledger:
        try {
          await PersistedLedgerRepository(session: session).clear();
          return const ClearOutcome(ok: true);
        } on ToolWriteException catch (error) {
          return ClearOutcome(ok: false, reason: error.reason);
        }
      case ClearScope.completedTodos:
        try {
          final removed = await PersistedTodoRepository(session: session).clearCompleted();
          return ClearOutcome(ok: true, removed: removed);
        } on ToolWriteException catch (error) {
          return ClearOutcome(ok: false, reason: error.reason);
        }
      case ClearScope.items:
        return _clearEnvelopeList('items');
      case ClearScope.weights:
        return _clearEnvelopeList('weights');
    }
  }

  /// 清空主信封里的一个列表（**物品 / 体重**：Android 新增能力）。
  Future<ClearOutcome> _clearEnvelopeList(String key) async {
    final service = storage;
    final ok = await service.commit(() async {
      final db = getDB();
      if (db == null) return false;
      db[key] = <dynamic>[];
      return service.save(db, quiet: true);
    });
    if (!ok) return const ClearOutcome(ok: false, reason: '保存失败，请重试');
    return const ClearOutcome(ok: true);
  }

  /// 导出失败原因（**可读中文，不回显内部报文**）。
  static String _exportReason(String? reason) {
    switch (reason) {
      case 'todoReadFailed':
        return '待办数据读不出来，导出没完成（没有拿空数据冒充完整备份）。';
      case 'mainReadFailed':
        return '数据读不出来，导出没完成。';
      case null:
        return '导出没完成。';
      default:
        return '导出没完成（$reason）。';
    }
  }

  /// 清空失败原因（**可读中文**）。
  static String _clearReason(String status, String reason) {
    switch (status) {
      case 'busy':
        return '正在维护数据，请稍后再试。';
      case 'recoveryRequired':
        return '数据处于待恢复状态，这次清空没完成。';
      case 'failed':
        return '清空没完成（$reason）。';
      default:
        return '清空没完成。';
    }
  }
}

/// 导出 JSON 的**字节数**（展示用；长 JSON 的剪贴板限制归真机矩阵 AF-5）。
int exportJsonLength(String json) => utf8.encode(json).length;
