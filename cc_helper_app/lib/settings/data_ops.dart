// ============================================================================
// settings/data_ops.dart —— 设置页「数据」组的动作（导出 / 清空）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2「数据」组
//       + docs/android/architecture/development-plan.md §3 C-8（备份导出与清空契约）
//       + requirements/overview.md OV-6（不可逆操作必须显式确认，确认文案写清范围）
//
// 【归属说明（批 7 · client-data-b7）】
//   · 导出 = `StorageService.exportBackup()` 的 **22 键信封**（**不含密钥**），
//     通道由 **C-8 `BackupExporter` 实装**（剪贴板 / `share_plus` 系统分享 /
//     SAF 文件保存）—— 通道选择与执行都在本层，**导出本体（12 键口径）不动**；
//   · 清空全部 = `StorageService.clearAll()`（含密钥与临时态；
//     **持久 undo journal**，D-221 协议已落 storage 层）；
//   · 模块级清空四行 = **storage 层实装**（`StorageService.clearEnvelopeCollection`
//     / `clearCompletedTodos`）—— 批 3 曾在**设置层**先行落地，现已**下沉**；
//   · ⚠️ **模块级清空不写 clearAll 的 journal**（JS 无模块级 journal；
//     作用域 = 单键；失败即原样保留 + 如实报错）。
//
// 【枚举归一（批 7 · D-B7-03）】
//   批 3 存在 `ClearScope`（设置层）与 `ModuleKey`（C-8 契约）**两套同义枚举**
//   → 迟早漂移。现**只留 `ModuleKey` 一套**（C-8 冻结的那套），
//   `ClearScope` **已删除**（不再有第二个清空域枚举）。
//
// 【纪律】
//   · 一切写走 storage 层（快照回滚 / journal 回滚）；**失败不假报成功**（OV-2）；
//   · 清空**只清自己那一个域**（其余模块与密钥不受影响，AUX-AC-14）；
//   · **取消 = 什么都不做**（AUX-AC-07）。
// ============================================================================

import 'dart:convert';

import '../agent/persisted_data.dart';
import '../storage/backup.dart';
import '../storage/storage_service.dart';
import 'key_store.dart';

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

/// 导出结果（**22 键信封**；todo 读失败 → 整体导出失败，C-1）。
class ExportOutcome {
  /// 构造导出结果。
  const ExportOutcome({required this.ok, this.json, this.reason});

  /// 是否成功。
  final bool ok;

  /// 22 键 JSON 文本（成功时非空）。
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

  /// 导出器（**C-8 三通道实装**；剪贴板 / 系统分享 / SAF 文件保存）。
  StorageBackupExporter get exporter => StorageBackupExporter(service: storage);

  /// 清空器（**C-8 `DataClear` 实装**；模块级四行 + 清空全部）。
  ///
  /// ⚠️ **批 7 · F9**：注入 [keyStore.clear] 作回调 → **清空全部后同步密钥内存缓存**
  ///   （盘上删了密钥、内存里还留着明文 → 界面仍显示掩码 = 「清空了却还像配着」）。
  StorageDataClear get clearer =>
      StorageDataClear(service: storage, onCleared: keyStore.clear);

  /// 导出 22 键备份（**不含密钥**；todo / 日程 / 睡眠 / 对话历史 / 偏好 / 周摘要 /
  /// 预算与订阅 / 定时任务读失败 → 整体失败）。
  Future<ExportOutcome> exportBackup() async {
    final result = await storage.exportBackup();
    if (!result.ok || result.json == null) {
      return ExportOutcome(ok: false, reason: _exportReason(result.reason));
    }
    return ExportOutcome(ok: true, json: result.json);
  }

  /// 清空全部数据（**含密钥与临时态**；AUX-AC-06）。
  ///
  /// ⚠️ **走 C-8 适配器**（`clearer.clearAll()`）→ 密钥内存缓存的同步在适配器里
  ///   （F9）→ **不再有绕过缓存同步的路径**。
  Future<ClearOutcome> clearAll() async {
    final result = await clearer.clearAllDetailed();
    if (!result.ok) {
      return ClearOutcome(
        ok: false,
        reason: _clearReason(result.status, result.reason),
      );
    }
    return const ClearOutcome(ok: true, removed: null);
  }

  /// 模块级清空（**只清自己那一个域**；AUX-AC-14）。
  ///
  /// ⚠️ **调用 storage 层**（不再走工具层仓储端口）——模块级清空的事务 /
  ///   回滚纪律**只有一处实现**（`StorageService.clearEnvelopeCollection` /
  ///   `clearCompletedTodos`）。
  /// ⚠️ **分派也只一处**（批 7 · F10）：`dispatchModuleClear` 是**唯一**的
  ///   `ModuleKey → 存储动作` 映射（C-8 适配器与设置层共用 → 禁两套漂移）。
  Future<ClearOutcome> clearModule(ModuleKey module) async {
    final result = await dispatchModuleClear(storage, module);
    if (!result.ok) {
      return ClearOutcome(ok: false, reason: _moduleClearReason(result.reason));
    }
    return ClearOutcome(ok: true, removed: result.reportCount);
  }

  /// 导出失败原因（**可读中文，不回显内部报文**）。
  static String _exportReason(String? reason) {
    switch (reason) {
      case 'todoReadFailed':
        return '待办数据读不出来，导出没完成（没有拿空数据冒充完整备份）。';
      case 'personalMemoryReadFailed':
        return '个人记忆读不出来，导出没完成。';
      case 'chatReadFailed':
        return '对话历史读不出来，导出没完成。';
      case 'mainReadFailed':
        return '数据读不出来，导出没完成。';
      case null:
        return '导出没完成。';
      default:
        return '导出没完成（$reason）。';
    }
  }

  /// 清空全部失败原因（**可读中文**）。
  static String _clearReason(String status, String reason) {
    switch (status) {
      case 'busy':
        return '正在维护数据，请稍后再试。';
      case 'recoveryRequired':
        return '数据处于待恢复状态，这次清空没完成。';
      case 'outcomeUnknown':
        return '这次清空的结果没能确认，请打开应用重试一次。';
      case 'failed':
        return '清空没完成（$reason）。';
      default:
        return '清空没完成。';
    }
  }

  /// 模块级清空失败原因（**可读中文**；**不谎报完成**）。
  static String _moduleClearReason(String? reason) {
    switch (reason) {
      case 'notWritable':
        return '数据现在写不进去（读不出来或正在维护），这次没清。';
      case 'readFailed':
        return '待办数据读不出来，这次没清。';
      case 'saveFailed':
        return '这次没清成，数据原样保留（保存失败）。';
      case null:
        return '这次没清成，数据原样保留。';
      default:
        return '这次没清成，数据原样保留（$reason）。';
    }
  }
}

/// 导出 JSON 的**字节数**（展示用；长 JSON 的剪贴板限制归真机矩阵 AF-5）。
int exportJsonLength(String json) => utf8.encode(json).length;
