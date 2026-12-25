// ============================================================================
// agent/tools/tool_registry_impl.dart —— 工具注册表**组装**（单一注册源）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §3~§7（工具全表）+ §1（首期范围）
//       + docs/android/architecture/development-plan.md §3 C-6（注册表单一注册源）
//       + 批 9 需求稿 §6.4 / §7.4（notes 5 项 / habit 7 项；P1-6 笔记升级
//         再加 notes.attachSummary → notes 6 项）
//
// 【注册范围（PA-2B 后）】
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
//   kit     4 项（calc/finance/text/life；29 个本地计算 / 查询动作按类合并）
//   notes   6 项（add/append/query/update/delete/attachSummary；
//                 P1-6：attachSummary = 附件摘要追加）
//   habit   7 项（add/check_in/uncheck/query/stats/update/delete）
//   alarm   1 项（批 11 S11-4 · AD-036：set —— 拉起系统时钟新建闹钟界面）
//   schedule 5 项（P1-1：add/query/update/delete/to_todo —— 第七域日程）
//   sleep    5 项（P1-4：add/query/update/delete/stats —— 第八域睡眠）
//   habit   +2 项（P1-4：water_log / exercise_log —— 带量打卡）
//   scheduled_task 5 项（PA-2B：add/query/pause/resume/run，试运行并入
//                 query.dryRun，删除仅在界面确认）
//   ────────────────────────────────
//   合计 **73 项**（77 项减去被合并的 8 个 kit 入口，再加入 4 个合并入口；
//   另含暂停 / 恢复订阅 1 项与定时任务 5 项）。
//
// 【工具箱 AI 化】
//   · 29 个计算 / 查询类 UI 工具收敛为 `kit.calc / kit.finance / kit.text /
//     kit.life` 4 个可调用入口；
//   · 随机密码、番茄时钟、手持弹幕、记分牌、屏幕尺子仍是界面专用；
//   · 原有 34 个工具箱界面入口全部保留。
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
    // 通过系统时钟设置闹钟，应用内不另存闹钟数据。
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
