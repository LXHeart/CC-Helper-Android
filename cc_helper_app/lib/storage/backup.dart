// ============================================================================
// C-8 · 备份导出与清空契约
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-8（2026-11-22-1）
// 本批（批 0）只落**签名级 stub**，不写实现。
//
// 【导出口径】
//   · 备份 JSON = **12 键**信封（C-1）；
//   · **不含密钥**（OV-7）；
//   · **todo 读取失败 = 整体导出失败**（不得以空数组冒充）。
//
// 【三通道】（AF-5）
//   剪贴板 / `share_plus` 系统分享 / SAF 文件保存。
//
// 【清空口径】
//   · 四行：账目 / 已完成待办 / 物品 / 体重（各自**强确认**）；
//   · 物品、体重为 **Android 新增能力**（AD-012 ③）——小程序 L1 无对应函数
//     （expiry 仅全量清空、weight 明确不清）；
//   · 新增两操作在 storage 层实现，**复用清空事务 / journal / 回滚纪律**；
//   · 该扩展已登记为 **L1 语义的有意扩展**（AD-010 ②）。
// ============================================================================

/// 可清空的模块。
enum ModuleKey {
  /// 账目。
  ledger,

  /// 已完成待办。
  completedTodos,

  /// 物品。
  items,

  /// 体重。
  weights,
}

/// 导出结果。
class BackupResult {
  /// 构造导出结果。
  const BackupResult({required this.ok, this.json, this.reason});

  /// 是否成功。
  final bool ok;

  /// 导出内容（12 键信封 JSON；失败时为 null）。
  final String? json;

  /// 失败原因（如 todo 读取失败）。
  final String? reason;
}

/// 单通道导出结果。
class ChannelResult {
  /// 构造通道结果。
  const ChannelResult({required this.ok, this.reason});

  /// 是否成功。
  final bool ok;

  /// 失败原因。
  final String? reason;
}

/// 清空结果。
class ClearResult {
  /// 构造清空结果。
  const ClearResult({required this.ok, this.reason});

  /// 是否成功。
  final bool ok;

  /// 失败原因。
  final String? reason;
}

/// 备份导出接口（三通道）。
abstract class BackupExporter {
  /// 导出 12 键信封 JSON。
  ///
  /// **不含密钥**；todo 读取失败 → 整体失败。
  Future<BackupResult> exportJson();

  /// 通道一：复制到剪贴板。
  Future<ChannelResult> toClipboard(String json);

  /// 通道二：`share_plus` 系统分享。
  Future<ChannelResult> toShare(String json);

  /// 通道三：SAF 文件保存。
  Future<ChannelResult> toFile(String json);
}

/// 数据清空接口。
abstract class DataClear {
  /// 清空单个模块（四行之一，各自强确认）。
  Future<ClearResult> clearModule(ModuleKey m);

  /// 清空全部（含密钥与临时态；undo journal 机制照搬）。
  Future<ClearResult> clearAll();
}
