// ============================================================================
// notify/alert_storage_adapter.dart —— L1 `AlertStorage` 的**真信封适配器**
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2（alerts 落盘经 storage 接口注入）
//
// 【归属】批 6（client-notify-b6）。
//
// 【纪律】
//   · **只消费** storage 层（写队列 / 信封）——**不改** `lib/storage/**`；
//   · 事务语义照搬 L1 `commitInternal`：**改内存库 → 落盘 → 失败快照回滚**
//     （失败时 `alertsScan` 的 `ok=false` → 上层不投递，绝不谎称已通知）。
// ============================================================================

import '../core_logic/alerts/alerts.dart';
import '../core_logic/core/core.dart';
import '../storage/storage_service.dart';

/// 提醒扫描的存储适配器（把 L1 的 `AlertStorage` 口接到真信封上）。
class StorageAlertStorage implements AlertStorage {
  /// 构造适配器。
  StorageAlertStorage(this.service, {this.background = false});

  /// 后台引擎可能持有恢复前装载的旧库，提交时只合并未变化的目标。
  final bool background;

  /// 存储编排层。
  final StorageService service;

  @override
  bool get canWrite => service.canWrite;

  @override
  Future<bool> commitInternal(Future<bool> Function() apply) async {
    if (background) return service.commitBackgroundAlerts(apply);
    // ⚠️ **快照回滚由 `StorageService.commit` 兜底**：兑现值不为真 → 内存库回滚。
    return service.commit(() async {
      final applied = await apply();
      if (applied != true) return false;
      final db = getDB();
      if (db == null) return false;
      return service.save(db, quiet: true);
    });
  }
}
