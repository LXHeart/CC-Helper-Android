// ============================================================================
// agent/tools/tool_registry_impl.dart —— 工具注册表**组装**（单一注册源）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §3~§7（工具全表）+ §1（首期范围）
//       + docs/android/architecture/development-plan.md §3 C-6（注册表单一注册源）
//       + 批 9 需求稿 §6.4 / §7.4（notes 5 项 / habit 7 项；P1-6 笔记升级
//         再加 notes.attachSummary → notes 6 项）
//
// 【注册范围（批 9 S2 扩域后定案）】
//   expiry 11 项（query/add/update/delete/ack/restore/handle/stats +
//                 category.add/category.rename/category.delete）
//   ledger  6 项（query/add/update/delete/stats/clear）
//   ledger-budget 8 项（P1-3：budget.set/budget.query/subscription.add/
//                 subscription.query/subscription.confirm/
//                 subscription.dismiss/subscription.delete；
//                 + PA-0D-gap Q4：subscription.setActive —— 聊天侧
//                 暂停 / 恢复订阅，与数据中心开关同走命令层）
//   todo    7 项（query/add/update/complete/undo/clear_completed/uncomplete）
//   weight  6 项（query/add/update/delete/stats/settings）
//   kit     8 项（convert/datediff/bmi/random_pick/finance/text/lunar/kinship）
//   notes   6 项（add/append/query/update/delete/attachSummary；
//                 P1-6：attachSummary = 附件摘要追加）
//   habit   7 项（add/check_in/uncheck/query/stats/update/delete）
//   alarm   1 项（批 11 S11-4 · AD-036：set —— 拉起系统时钟新建闹钟界面）
//   schedule 5 项（P1-1：add/query/update/delete/to_todo —— 第七域日程）
//   sleep    5 项（P1-4：add/query/update/delete/stats —— 第八域睡眠）
//   habit   +2 项（P1-4：water_log / exercise_log —— 带量打卡）
//   ────────────────────────────────
//   合计 **72 项**（PA-0D 后 71 项 + PA-0D-gap Q4 暂停 / 恢复 1 项；
//                 按域称 = 非 ledger-budget 的 64 项 + ledger-budget 8 项
//                 （P1-3 记账闭环 7 + Q4 1）；
//                 工程设计 §2.6 注册表面）
//   P1-C 定时任务 +5 项（PA-2B 步骤 7：add/query/pause/resume/run ——
//                 `scheduled_task.*`；试运行并入 query.dryRun 不另设工具，
//                 删除无 agent 工具只在界面走确认门）→ **合计 77 项**
//
// 【批 8 补齐（主理人裁定：kit 纯计算八族纳入首期）】
//   · `kit.lunar`（农历 / 干支 / 生肖 / 节气 / 星座）—— 查表；
//     **表外 / 不存在日期如实报不支持，不猜**（TOOL-AC-20）；
//   · `kit.kinship`（亲戚关系计算）—— 词表驱动；算不了如实说，**不给空白**。
//
// 【**不设**工具（需求明确排除）】
//   · 应用级操作（密钥、通知开关、全量备份 / 清空）→ 设置页承载（agent-tools §1）；
//   · todo 单条删除 → 聊天工具不设（TOOL-AC-23；数据中心手动删除是 Android
//     本地入口增量，归 S3 走命令层）；
//   · 笔记 / 习惯的模块清空 → 不加聊天清空工具（§15.2 候选口径：设置页承载）。
// ============================================================================

import '../tool_registry.dart';
import 'alarm_tools.dart';
import 'expiry_tools.dart';
import 'habit_tools.dart';
import 'kit_tools.dart';
import 'ledger_budget_tools.dart';
import 'ledger_tools.dart';
import 'notes_tools.dart';
import 'schedule_tools.dart';
import 'scheduled_task_tools.dart';
import 'sleep_tools.dart';
import 'todo_tools.dart';
import 'weight_tools.dart';

/// 组装默认工具注册表（**全部已注册工具**）。
ToolRegistry buildDefaultToolRegistry() {
  final specs = <ToolSpec>[
    ...const ExpiryTools().specs(),
    ...const LedgerTools().specs(),
    // P1-3：记账闭环（月度预算 + 订阅/固定支出；中性事实功能，见设计文档）。
    ...const LedgerBudgetTools().specs(),
    ...const TodoTools().specs(),
    ...const WeightTools().specs(),
    ...const SleepTools().specs(),
    ...const KitTools().specs(),
    ...const NotesTools().specs(),
    ...const HabitTools().specs(),
    // 批 11 S11-4 · AD-036：系统闹钟拉起（拉起系统时钟界面预填，不落库）。
    ...const AlarmTools().specs(),
    // P1-1：第七域日程（手动录入 + 对话创建；不做系统日历同步）。
    ...const ScheduleTools().specs(),
    // P1-C（PA-2B 步骤 7）：定时任务中心（记忆与定时执行分离；执行全走本地
    //   规则、提醒复用既有管线；删除无 agent 工具）。
    ...const ScheduledTaskTools().specs(),
  ];
  return InMemoryToolRegistry(specs);
}

/// 已注册工具的 id 清单（测试与文档用）。
List<String> registeredToolIds() => buildDefaultToolRegistry().tools
    .map((spec) => spec.id)
    .toList(growable: false);
