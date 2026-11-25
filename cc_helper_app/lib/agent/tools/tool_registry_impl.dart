// ============================================================================
// agent/tools/tool_registry_impl.dart —— 工具注册表**组装**（单一注册源）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §3~§7（工具全表）+ §1（首期范围）
//       + docs/android/architecture/development-plan.md §3 C-6（注册表单一注册源）
//
// 【注册范围（批 8 补齐后定案）】
//   expiry 11 项（query/add/update/delete/ack/restore/handle/stats +
//                 category.add/category.rename/category.delete）
//   ledger  6 项（query/add/update/delete/stats/clear）
//   todo    6 项（query/add/update/complete/undo/clear_completed）
//   weight  6 项（query/add/update/delete/stats/settings）
//   kit     8 项（convert/datediff/bmi/random_pick/finance/text/lunar/kinship）
//   ────────────────────────────────
//   合计 **37 项**
//
// 【批 8 补齐（主理人裁定：kit 纯计算八族纳入首期）】
//   · `kit.lunar`（农历 / 干支 / 生肖 / 节气 / 星座）—— 查表；
//     **表外 / 不存在日期如实报不支持，不猜**（TOOL-AC-20）；
//   · `kit.kinship`（亲戚关系计算）—— 词表驱动；算不了如实说，**不给空白**。
//   ⚠️ 实现侧注释曾称「已裁定后移」，但 `decisions.md` 无对应 AD → 本批按
//     主理人裁定**补齐**（AD-009 定格「kit 纯计算八族纳入首期」）。
//
// 【**不设**工具（需求明确排除）】
//   · 应用级操作（密钥、通知开关、全量备份 / 清空）→ 设置页承载（agent-tools §1）；
//   · todo 单条删除 → 一期不做（agent-tools §5、TOOL-AC-23）。
// ============================================================================

import '../tool_registry.dart';
import 'expiry_tools.dart';
import 'kit_tools.dart';
import 'ledger_tools.dart';
import 'todo_tools.dart';
import 'weight_tools.dart';

/// 组装默认工具注册表（**全部已注册工具**）。
ToolRegistry buildDefaultToolRegistry() {
  final specs = <ToolSpec>[
    ...const ExpiryTools().specs(),
    ...const LedgerTools().specs(),
    ...const TodoTools().specs(),
    ...const WeightTools().specs(),
    ...const KitTools().specs(),
  ];
  return InMemoryToolRegistry(specs);
}

/// 已注册工具的 id 清单（测试与文档用）。
List<String> registeredToolIds() =>
    buildDefaultToolRegistry().tools.map((spec) => spec.id).toList(growable: false);
