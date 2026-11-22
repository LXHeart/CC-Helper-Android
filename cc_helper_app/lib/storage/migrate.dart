// ============================================================================
// storage/migrate.dart —— 信封迁移（schemaVersion 4→5）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-1「迁移/恢复口径」。
//
// 【迁移口径】
//   · `schemaVersion` **低于当前值（5）** → 跑迁移链后入库；
//   · **无法迁移 / 坏结构** → 进 maintenance gate 的 `recoveryRequired`
//     （**不伪装空库**，AUX-AC-10）；
//   · 恢复 = 信封整体替换 + **影子键重建**（沿用既有恢复语义）。
//
// ⚠️ 批 0 只落**签名级 stub**（批 2 实现）。
// ============================================================================

/// 迁移结果。
class MigrationResult {
  /// 构造迁移结果。
  const MigrationResult({
    required this.ok,
    required this.schemaVersion,
    this.reason,
    this.needsRecovery = false,
  });

  /// 是否迁移成功。
  final bool ok;

  /// 迁移后的版本号。
  final int schemaVersion;

  /// 失败原因。
  final String? reason;

  /// 是否需要进 `recoveryRequired`（坏结构 / 无法迁移）。
  final bool needsRecovery;
}

/// 迁移器（维护 gate 语义照搬：`admit/close/setPhase/open`、
/// `ready/recoveryRequired/outcomeUnknown`）。
abstract class EnvelopeMigrator {
  /// 当前 schema 版本（= 5）。
  int get currentSchemaVersion;

  /// 把一份信封迁到当前版本。
  ///
  /// 版本号变化 → 跑迁移链；坏结构 → 返回 `needsRecovery = true`。
  Future<MigrationResult> migrate(Map<String, Object?> raw);
}
