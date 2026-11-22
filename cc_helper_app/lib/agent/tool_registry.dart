// ============================================================================
// C-6 · 工具注册表与结果卡片 payload（agent 工具面单一注册源）
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §3 C-6（2026-11-22-1）
// 本批（批 0）只落**签名级 stub**，不写实现。
//
// 【口径要点】
//   · `ToolSpec.id` 是**需求级稳定 ID**（`expiry.query` / `ledger.add` / `kit.convert` …，
//     全表见 agent-tools §3~§7）；
//   · [ToolResult.card] 是**唯一卡片模型**（摘要行 / 结构化字段列表 / 状态胶囊 / 动作集 / 披露行）；
//   · `ToolResult.data` 供数据中心「查看」深链消费；
//   · **确认流**：不可逆工具先回 `confirmPending` 卡（含范围 + 不可撤销提示），
//     用户同意才执行（OV-6 / CHAT-F06）；
//   · **幂等**：同一消息重试不产生第二条记录（TOOL-AC-21）；
//   · **歧义阶梯**（agent-tools §2.1）是 `execute` 前的**公共层**。
// ============================================================================

/// 工具执行状态。
enum ToolStatus {
  /// 成功。
  ok,

  /// 失败。
  failed,

  /// 已取消。
  cancelled,

  /// 待用户确认（不可逆操作）。
  confirmPending,
}

/// 卡片披露行（解释来源 / 影响范围 / 免责）。
class CardDisclosure {
  /// 构造披露行。
  const CardDisclosure({required this.text, this.tone});

  /// 披露文本。
  final String text;

  /// 语气（null = 中性）。
  final String? tone;
}

/// 卡片动作（按钮 / 菜单项）。
class CardAction {
  /// 构造卡片动作。
  const CardAction({
    required this.id,
    required this.label,
    this.destructive = false,
    this.requiresConfirm = false,
  });

  /// 动作 id（需求级稳定）。
  final String id;

  /// 动作文案。
  final String label;

  /// 是否为破坏性动作。
  final bool destructive;

  /// 是否需要二次确认。
  final bool requiresConfirm;
}

/// 结果卡片 payload（**唯一卡片模型**）。
class CardPayload {
  /// 构造结果卡片。
  const CardPayload({
    required this.summary,
    required this.fields,
    required this.statusLabel,
    required this.actions,
    required this.disclosures,
  });

  /// 摘要行。
  final String summary;

  /// 结构化字段列表（键值对，保持工具返回序）。
  final List<MapEntry<String, String>> fields;

  /// 状态胶囊文案（状态**不得只靠颜色**表意，DoD 38）。
  final String statusLabel;

  /// 动作集。
  final List<CardAction> actions;

  /// 披露行。
  final List<CardDisclosure> disclosures;
}

/// 工具执行上下文（供工具实现访问受控依赖）。
class ToolContext {
  /// 构造工具上下文。
  const ToolContext();
}

/// 工具执行结果。
class ToolResult {
  /// 构造工具结果。
  const ToolResult({
    required this.status,
    required this.card,
    this.data,
  });

  /// 执行状态。
  final ToolStatus status;

  /// 唯一卡片模型。
  final CardPayload card;

  /// 结构化数据（数据中心「查看」深链消费）。
  final Map<String, Object>? data;
}

/// 工具规格（agent 工具面**单一注册源**）。
///
/// 批 0 只落**签名级 stub**：各工具的实现由批 2（client-tools-b2）按
/// agent-tools §3~§7 全表补齐。
abstract class ToolSpec {
  /// 构造工具规格。
  const ToolSpec({
    required this.id,
    required this.description,
    required this.jsonSchema,
  });

  /// 需求级稳定工具 id。
  final String id;

  /// 工具说明（进 LLM 提示词）。
  final String description;

  /// OpenAI function parameters schema。
  final Map<String, Object> jsonSchema;

  /// 执行入口。
  ///
  /// ⚠️ 幂等与歧义阶梯由**公共层**（注册表调度侧）保证，本方法只负责业务语义。
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx);
}

/// 工具注册表（单一注册源）。
abstract class ToolRegistry {
  /// 全部已注册工具。
  List<ToolSpec> get tools;

  /// 按 id 取工具；未注册返回 null。
  ToolSpec? byId(String id);
}
