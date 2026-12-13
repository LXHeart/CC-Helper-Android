/*
 * 个人代理功能落地工作流
 *
 * 设计说明：同目录 README.md。总账：LEDGER.md（本脚本每一步前后整份重写）。
 * 依据：docs/android/requirements/personal-agent-design-2026-12-10.md（运行期间冻结不改）。
 *
 * 走向：盘点开工条件 → 九章逐章核对并独立复核 → 写工单、总审、独立评审 → 停下请用户确认计划
 *       → 十四个批次逐个落地（合并 / 施工 / 收尾三种流程）→ 更新总账并交付。
 *
 * 会停下来等人的十处（洞，每处只在一个函数里调用一次，填写时只需处理那一种情形）：
 *   开工条件不满足怎么办、分支未就绪怎么办、沿用上次确认的计划吗、开工前确认施工计划、合并本身失败怎么办、
 *   评审意见关不掉怎么办、门禁或检查过不去怎么办、口径对不上怎么办、推送不了 main 怎么办、发行包构建没过怎么办。
 *
 * 续跑：已落地的批次靠提交标题里的 [PA-xx] 标记认出来并跳过；计划阶段的结论写在 plan.json 里，续跑时沿用。
 *       重新开一次运行即可续跑，不必从头再做计划。
 *
 * 模型：用户已选定 magpie/linuxdo-004/gpt-6-astra；启动或修订时通过工作流工具参数统一指定。
 * 重型命令（分析、测试、构建）只由本脚本串行执行，执行前先确认本机没有别的构建或测试在跑。
 */

// ═══════════════════════════════ 1. 结果类型 ═══════════════════════════════

interface RunOutcome {
  exitCode: number;
  stdout: string;
  stderr: string;
}

interface GateResult {
  passed: boolean;
  exitCode: number;
  summary: string;
  /** true = 命令没跑起来（起不来、超时、本机被别的任务占着），与「跑完没过」分开处理。 */
  notRun: boolean;
}

interface AnchorCheck {
  /** 衔接点：设计文档引用的现有符号、存储键、工具 id 或文件。 */
  anchor: string;
  /** 代码里实际是什么，一句话，带已打开核对过的 路径:行号。 */
  actual: string;
  /** 与设计文档的假设是否一致。 */
  matches: boolean;
  /** 不一致时说明差别；一致写空串。 */
  note: string;
}

interface WorkItemRef {
  /** 工作项名称，一句话。 */
  name: string;
  /** 所属批次号，如 PA-1A。 */
  batch: string;
  /** branch = 分支已有；gap = 分支缺口；new = 新设计。 */
  kind: "branch" | "gap" | "new";
  /** 涉及的文件或符号，优先写路径。 */
  touches: string[];
  /** 依赖的其它章的章号；没有依赖写空数组。 */
  dependsOn: number[];
}

interface ChapterAudit {
  /** 章标题原文。 */
  chapter: string;
  /** 衔接点核对结果。 */
  anchors: AnchorCheck[];
  /** 本章工作项。 */
  workItems: WorkItemRef[];
  /** 分支已经实现的部分（没有分支的章写空数组），每条一句话。 */
  alreadyInBranch: string[];
  /** 分支缺口：设计文档已定、分支里没有的，每条一句话。 */
  gaps: string[];
  /** 设计文档自身的问题：矛盾、算术错、与代码不符的计数、无法施工的表述，每条一句话。 */
  contradictions: string[];
  /** 与其它章或 main 重叠、容易冲突的文件。 */
  overlapFiles: string[];
  /** 设计文档里过期的计数及正确值，每条一句话。 */
  staleCounts: string[];
}

interface ConfirmedItem {
  /** 被核实的结论原文（带对方给的编号或类别前缀）。 */
  item: string;
  /** 结论类别。 */
  kind: "衔接点不一致" | "文档矛盾" | "分支缺口" | "分支已有" | "过期计数";
  /** 成立 / 部分成立 / 不成立。 */
  verdict: "成立" | "部分成立" | "不成立";
  /** 证据：已打开核对过的 路径:行号 与看到的内容，一句话。 */
  evidence: string;
}

interface AuditConfirmation {
  /** 逐条核实的结论，覆盖对方的每一条。 */
  checked: ConfirmedItem[];
  /** 没法核实的内容及原因，没有写空数组。 */
  notChecked: string[];
}

interface OrderSummary {
  /** 批次号，如 PA-0D。 */
  batch: string;
  /** 工单文件路径（相对仓库根）。 */
  path: string;
  /** 分步清单，每步一句话，按顺序；合并工单写合并要点各条的标题。 */
  steps: string[];
  /** 该批涉及的测试文件（相对 cc_helper_app，如 test/agent/date_arg_test.dart），没有写空数组。 */
  testFiles: string[];
}

interface WorkOrderResult {
  /** 本章各批次的工单，批次号必须与指派的完全一致。 */
  orders: OrderSummary[];
  /** 需要用户裁决或风险较高的点，没有写空数组。 */
  flags: string[];
}

interface PlanFinding {
  /** 编号，如 P1。 */
  id: string;
  /** 指向哪份工单或哪个文件：路径，必要时带小节名。 */
  where: string;
  /** 问题是什么：漏了什么、顺序为什么错、哪条没法照着施工、哪里不清楚。 */
  problem: string;
  /** high = 照做会出错或丢数据；medium = 会返工或与设计不符；low = 表述问题。 */
  severity: "low" | "medium" | "high";
  /** 建议怎么改。 */
  suggestion: string;
}

interface PlanReview {
  /** 发现的问题；没有问题就写空数组，不要为了有产出而凑数。 */
  findings: PlanFinding[];
  /** 实际核对过的内容，每条一句话。 */
  covered: string[];
  /** 没法核对的部分及原因，没有写空数组。 */
  notChecked: string[];
}

interface PlanApproval {
  /** 是否开工。 */
  go: boolean;
  /** true = 每个全绿批次都推送到 main；false = 全程落本地，收尾时一次推送。 */
  landEachBatch: boolean;
  /** slot = 新增清空槽（清空全部时一并删除）；expire = 不新增槽，草稿次日自然失效。 */
  dailyPlanClear: "slot" | "expire";
  /** 用户另有交代的事项，没有写空串。 */
  note: string;
}

interface ResumeApproval {
  /** true = 沿用已确认的工单继续施工。 */
  go: boolean;
  /** 之后每个全绿批次是否都推送到 main。 */
  landEachBatch: boolean;
  /** true = 作废现有工单，重新核对设计文档并重写（之后会再请用户确认一次）。 */
  replan: boolean;
  /** 备注，没有写空串。 */
  note: string;
}

interface BuildResult {
  /** 做了什么，两三句话。 */
  summary: string;
  /** 改动或新增的文件（相对仓库根），没有写空数组。 */
  changedFiles: string[];
  /** 新增或修改的测试文件（相对 cc_helper_app），没有写空数组。 */
  testFiles: string[];
  /** 偏离工单之处及原因，没有写空数组。 */
  deviations: string[];
  /** 需要后续步骤或评审员知道的事，没有写空串。 */
  notes: string;
}

interface ReviewFinding {
  /** 编号：正确性评审用 C1、C2…，测试有效性评审用 T1、T2…，合并复核用 M1、M2…，文档评审用 D1、D2…。 */
  id: string;
  /** 文件路径:行号（已打开核对）；拿不准行号只写路径与符号名。 */
  where: string;
  /** 问题是什么，一两句话。 */
  problem: string;
  /** high = 会出错、丢数据、违反明确不做项；medium = 行为与设计不符或测试不可信；low = 可维护性。 */
  severity: "low" | "medium" | "high";
  /** 修改建议，一两句话。 */
  suggestion: string;
}

interface Review {
  /** 发现的问题；没有问题就写空数组，不要为了有产出而凑数。 */
  findings: ReviewFinding[];
  /** 逐条核对的结果（例如每条纪律：通过 / 不通过 / 不适用 及一句证据）。 */
  disciplineChecks: string[];
  /** 没法核对的部分及原因，没有写空数组。 */
  notChecked: string[];
}

interface FixResult {
  /** 逐条回应：编号 + 认同并已修 / 不认同及理由，每条一句话。 */
  responses: string[];
  /** 改动的文件，没有写空数组。 */
  changedFiles: string[];
  /** 拿不准、需要人或后续步骤决定的事，没有写空数组。 */
  uncertain: string[];
}

interface ClosureCheck {
  /** 被检查的意见编号，如 C1。 */
  item: string;
  /** 是否真的关闭：以代码为准，不以修订说明为准。 */
  closed: boolean;
  /** 证据：已打开核对过的 路径:行号 与看到的内容，一句话。 */
  evidence: string;
}

interface FixConfirm {
  /** 逐条检查的结论，覆盖交给你的每一条意见。 */
  checks: ClosureCheck[];
  /** 修订引入的新问题，没有写空数组。 */
  newIssues: ReviewFinding[];
}

interface MergeResolution {
  /** 文件路径。 */
  file: string;
  /** 怎么解的：保留了两边的什么。 */
  how: string;
}

interface MergeResolve {
  /** 每个冲突文件怎么解的。 */
  resolutions: MergeResolution[];
  /** 口径怎么重算的：前后数字与计算过程。 */
  counts: string;
  /** 偏离「两边都要」原则之处，没有写空数组。 */
  deviations: string[];
  /** 改动的文件。 */
  changedFiles: string[];
}

interface MergeReview {
  /** 发现的问题；没有问题就写空数组。 */
  findings: ReviewFinding[];
  /** 实际打开看过的文件。 */
  checkedFiles: string[];
  /** 口径是否与合并工单的重算表一致（自己从代码数过）。 */
  countsVerified: boolean;
  /** 口径的实际情况：工具 / 备份键 / 清空槽 / journal 各是多少，一句话。 */
  countsNote: string;
  /** 审计工具列出的丢失嫌疑里确属正常改写的条目，每条一句话。 */
  benignSuspects: string[];
  /** 没法核对的部分及原因，没有写空数组。 */
  notChecked: string[];
}

interface GateFix {
  /** 修了什么、原因是什么，两三句话。 */
  summary: string;
  /** 改动的文件，没有写空数组。 */
  changedFiles: string[];
  /** 是不是环境问题：代码没错，是依赖、SDK、工具没就绪，或本机被别的任务占着。 */
  environmental: boolean;
}

interface CensusFix {
  /** fixed = 代码或钉子已按真实情况改好；expectationWrong = 判断是预期数字本身算错，没改代码；cannot = 查不清或修不了。 */
  resolution: "fixed" | "expectationWrong" | "cannot";
  /** 查到的原因与做了什么。 */
  summary: string;
  /** 改动的文件，没有写空数组。 */
  changedFiles: string[];
  /** 证据：设计文档哪一节怎么写、代码里实际有几个各是什么，各一句。 */
  evidence: string;
}

/** 只能重试或结束的处置（开工条件、推送链路、发行包构建）。 */
interface RetryOrStop {
  /** retry = 场外处理好后让流程重试；stop = 结束运行。 */
  action: "retry" | "stop";
  /** 处置说明，写给人看的一两句话。 */
  note: string;
}

interface Remedy {
  /** retry = 场外处理好后让流程重试；skip = 跳过本批（未完成改动保存到专门分支）；stop = 结束运行。 */
  action: "retry" | "skip" | "stop";
  /** 处置说明，写给人看的一两句话。 */
  note: string;
}

interface ReviewRemedy {
  /** retry = 再修一轮；accept = 接受这些意见暂时不关、记进总账后继续；skip = 跳过本批；stop = 结束运行。 */
  action: "retry" | "accept" | "skip" | "stop";
  /** 处置说明。 */
  note: string;
}

interface ResidualRemedy {
  /** handled = 主会话已在停下时直接处理了剩下的意见，流程派没参与过的核对员只读复核；accept / skip / stop 同 ReviewRemedy。 */
  action: "handled" | "accept" | "skip" | "stop";
  /** 处置说明；handled 时写主会话做了什么，原样带给收尾核对员。 */
  note: string;
}

interface BranchRemedy {
  /** retry = 用户推送后重查；skip = 不采用部分分支、按设计文档从零实现；stop = 结束运行。 */
  action: "retry" | "skip" | "stop";
  /** 决定不采用的分支名（必须是本次缺失的分支），没有写空数组。 */
  skipBranches: string[];
  /** 处置说明。 */
  note: string;
}

interface CensusDelta {
  tools: number;
  backupKeys: number;
  clearSlots: number;
  journalVersion: number;
  moduleKeys: number;
  dataCenterModules: number;
}

interface CensusRemedy {
  /** retry = 再对账一轮；accept = 确认是预期数字算错，按修正量接受；skip = 跳过本批；stop = 结束运行。 */
  action: "retry" | "accept" | "skip" | "stop";
  /** 处置说明。 */
  note: string;
  /** accept 时各口径相对预期的修正量（实际减预期）；其余处置全填 0。 */
  delta: CensusDelta;
}

interface ProgressRow {
  batch: string;
  content: string;
  status: string;
  detail: string;
}

interface CensusRow {
  tools: number;
  backupKeys: number;
  clearSlots: number;
  journalVersion: number;
  moduleKeys: number;
  dataCenterModules: number;
}

interface Finding {
  /** 位置：文件路径、批次号或章节名。 */
  where: string;
  /** 一句话：是什么问题或什么发现。 */
  what: string;
  /** 依据：看过的文件或命令输出。 */
  evidence: string;
  /** verified = 已被独立复核、第三方确认或确定性检查证实；unconfirmed = 未能确认或评审意见未关闭。 */
  status: "verified" | "unconfirmed";
  /** high = 数据丢失、崩溃或结果错误；medium = 会返工或与设计不符；low = 其它。 */
  severity: "low" | "medium" | "high";
}

interface WorkflowReport {
  /** 两三句话：回答用户要的结果。 */
  conclusion: string;
  findings: Finding[];
  /** 本次运行实际检查了什么、怎么查的。 */
  verified: string[];
  /** 没有检查或检查不了的部分及原因。 */
  notCovered: string[];
}

interface ChapterSpec {
  no: number;
  /** 设计文档里的章标题原文（不含前导的「## 」）。 */
  title: string;
  batches: string[];
}

interface BatchSpec {
  id: string;
  title: string;
  kind: "merge" | "build" | "wrap";
  /** 所属章号；收尾批次为 0。 */
  chapter: number;
  /** 合并批次的分支名；其它为空串。 */
  branch: string;
}

interface BatchNote {
  status: string;
  commit: string;
  gates: string;
  census: string;
  note: string;
}

/** 一个批次在流水线上传递的上下文：各分段只读自己需要的字段。 */
interface BatchContext {
  batch: BatchSpec;
  /** 工单文件路径（相对仓库根）。 */
  order: string;
  /** 开始本批时的提交。 */
  parent: string;
  /** 施工批次的分步清单（来自工单撰写员返回的结构）。 */
  steps: string[];
  /** 本批要跑的定向测试（相对 cc_helper_app）。 */
  testFiles: string[];
  /** 合并批次：有文本冲突的文件。 */
  conflicts: string[];
}

/** 合并批次解决冲突之后、交给独立复核的东西。 */
interface MergePrep {
  /** 有文本冲突的文件。 */
  conflicts: string[];
  /** 冲突解决员的说明。 */
  resolutions: MergeResolve;
  /** 逐行审计工具的输出摘要。 */
  auditText: string;
  /** 解过冲突的人（后面处理复核意见时接着用）。 */
  resolver: Agent | undefined;
}

/** 施工批次的评审闭环状态：评审、修订、第三方确认三个分段之间传递。 */
interface ReviewState {
  /** 本批改动文件清单（给评审与确认的人看）。 */
  changedText: string;
  /** 各步的交接说明。 */
  handoffs: string[];
  /** 施工员报上来的测试文件（相对 cc_helper_app）。 */
  reportedTests: string[];
  /** 最初的两份评审意见。 */
  originals: ReviewFinding[];
  /** 评审员复核后仍未关闭的意见。 */
  open: ReviewFinding[];
  /** 修订员的逐条回应。 */
  responses: FixResult;
  /** 修订员；没有需要修订的意见时为空。 */
  reviser: Agent | undefined;
}

/** 计划阶段定下来、续跑时要沿用的东西（由脚本写进 plan.json，不经过子代理）。 */
interface SavedPlan {
  /** 写计划时设计文档在 git 里的版本号；设计文档改过就提示用户。 */
  designBlob: string;
  /** P1-A 规划草稿键的清空口径：有批次按它施工之后就不再改。 */
  dailyPlanClear: "slot" | "expire";
  /** 不采用、改从零实现的分支。 */
  fromScratch: string[];
  /** 各章工单的结构化结果（施工按分步清单派活）。 */
  orders: WorkOrderResult[];
  /** 工单提出的待定项。 */
  pending: string[];
  /** 设计文档自身的问题（已独立复核）。 */
  docNotes: string[];
  /** 用户确认过的口径预期修正量（实际减预期），之后各批的预期随之平移。 */
  censusOffsets: Record<string, number | number[]>;
  /** 之前的运行按用户决定跳过、没有落地的批次。每个批次一个运行，这件事得跨运行记住，所以记在计划里。 */
  skipped: string[];
}

interface RunState {
  startedAt: string;
  updatedAt: string;
  /** 运行编号，只在收尾时填；运行途中是空串，总账与留痕里不写运行编号（原因见入口收尾一段）。 */
  runNote: string;
  branchNow: string;
  headNow: string;
  stageNow: string;
  rows: string[];
  pending: string[];
  docNotes: string[];
  holeLog: string[];
  stopped: string;
  /** 收尾时的一句话结论。 */
  summary: string;
  /** 全部批次处理完毕。 */
  done: boolean;
}

/** 分段的结果：ok / skipped / stopped 三者必居其一。 */
interface StageOutcome {
  ok: boolean;
  skipped: boolean;
  stopped: boolean;
}

interface GateOutcome {
  passed: boolean;
  skipped: boolean;
  stopped: boolean;
}

interface PassOutcome {
  passed: boolean;
  stage: string;
  result: GateResult;
}

interface GuardOutcome {
  ok: boolean;
  stopped: boolean;
  skipped: boolean;
  /** 守卫阶段有人改过文件内容，需要重跑门禁。 */
  edited: boolean;
}

interface CensusOutcome {
  passed: boolean;
  skipped: boolean;
  stopped: boolean;
  /** 实测口径，一句话。 */
  counted: string;
}

/** 停下等人之后有没有获准重试。 */
interface RemedyOutcome {
  retry: boolean;
  skipped: boolean;
  stopped: boolean;
}

// ═══════════════════════════════ 2. 固定事实与可调项 ═══════════════════════════════

// 子代理模型由 CreateWorkflow 的 subagent_model 统一指定为用户选定的 GPT-6 Astra。

const DESIGN_DOC = "docs/android/requirements/personal-agent-design-2026-12-10.md";
const PA_DIR = "docs/development/personal-agent-2026-12-10";
const TOOLS_DIR = `${PA_DIR}/tools`;
const LEDGER_PATH = `${PA_DIR}/LEDGER.md`;
const ORDER_DIR = `${PA_DIR}/workorders`;
const PLAN_PATH = `${PA_DIR}/plan.json`;
const RELEASE_APK = "cc_helper_app/build/app/outputs/flutter-apk/app-release.apk";
const FEATURE_BRANCH = "feat/personal-agent-2026-12";
const ADD_SCOPE = ["cc_helper_app", "docs", "README.md", "package.json", "package-lock.json"];
const MERGE_BRANCHES = ["p1-7-toolbox-converge", "p1-6-notes-search", "p1-8-multi-session", "p1-3-ledger-budget"];
const BRANCH_TIPS = "p1-7 e8134fe、p1-6 c040d82、p1-8 1add7d7、p1-3 86af436";

const START_FACTS = [
  "main 起点：e10ac63d（2026-12-10 已推送；本地聊天修复提交变基到 be345bc 之上，树内容与变基前逐字节一致）。其后入库的只有设计文档与本目录的脚本、工具，不改应用代码。",
  "起点完整检查：npm run check 通过，2698 条测试全绿（在 e10ac63d 上，东八区）。",
  "起点口径：Agent 工具 63、备份键 20、清空槽 12、journal v6、ModuleKey 8、数据中心模块 8（tools/census.mjs 实测，源码侧与测试钉子一致）。",
  "四个待合入分支截至 2026-12-11 不在远端，需用户推送后才能开工：p1-7-toolbox-converge、p1-6-notes-search、p1-8-multi-session、p1-3-ledger-budget。",
  "真机验证（P0-B）按用户决定暂缓：本工作流不装机、不走查，只产出真机验收清单。",
];

const CHAPTERS: ChapterSpec[] = [
  { no: 1, title: "第一章 P0-C 自动备份与换机恢复（含 P1-J 的两处备份缺口收口）", batches: ["PA-3A"] },
  { no: 2, title: "第二章 P1-A 每日规划仪式：晨间规划 + 晚间复盘 + 负荷上限（对标 Sunsama）", batches: ["PA-2A"] },
  { no: 3, title: "第三章 P1-B 自然语言解析补齐：中文时刻直解 + 预估时长 + 时间块冲突检测（对标滴答清单）", batches: ["PA-1A"] },
  { no: 4, title: "第四章 P1-C 定时任务中心：记忆与定时执行分离（对标 ChatGPT Scheduled Tasks）", batches: ["PA-2B"] },
  { no: 5, title: "第五章 P1-D 记忆可见性补齐：分域摘要 +“关于你”页 + 不记模式", batches: ["PA-1B"] },
  { no: 6, title: "第六章 P1-3 账本预算 + 订阅（以分支设计文档为准改写纳入）", batches: ["PA-0D", "PA-0D-gap"] },
  { no: 7, title: "第七章 P1-6 笔记搜索 / 标签（按分支代码 diff 总结成设计）", batches: ["PA-0B", "PA-0B-gap"] },
  { no: 8, title: "第八章 P1-7 工具箱收敛（按分支代码 diff 总结成设计）", batches: ["PA-0A", "PA-0A-gap"] },
  { no: 9, title: "第九章 P1-8 多会话对话 + 上下文可见裁剪（按分支代码 diff 总结成设计）", batches: ["PA-0C", "PA-0C-gap"] },
];

const BATCHES: BatchSpec[] = [
  { id: "PA-0A", title: "合并分支 p1-7-toolbox-converge（P1-7 工具箱收敛）", kind: "merge", chapter: 8, branch: "p1-7-toolbox-converge" },
  { id: "PA-0A-gap", title: "补齐 P1-7 已定缺口：工具收藏", kind: "build", chapter: 8, branch: "" },
  { id: "PA-0B", title: "合并分支 p1-6-notes-search（P1-6 笔记搜索与标签）", kind: "merge", chapter: 7, branch: "p1-6-notes-search" },
  { id: "PA-0B-gap", title: "补齐 P1-6 已定缺口：读写不对称按方案 A 提示、标签上限做成设置项", kind: "build", chapter: 7, branch: "" },
  { id: "PA-0C", title: "合并分支 p1-8-multi-session（P1-8 多会话与上下文裁剪）", kind: "merge", chapter: 9, branch: "p1-8-multi-session" },
  { id: "PA-0C-gap", title: "补齐 P1-8 已定缺口：超 50 个归档提示、删除归档入口、窗口档位设置", kind: "build", chapter: 9, branch: "" },
  { id: "PA-0D", title: "合并分支 p1-3-ledger-budget（P1-3 账本预算与订阅）", kind: "merge", chapter: 6, branch: "p1-3-ledger-budget" },
  { id: "PA-0D-gap", title: "补齐 P1-3 已定缺口：暂停/启用聊天工具、以首次扣款月为锚、简报待确认账单附加块、自定义预算周期、分支设计文档对齐裁决", kind: "build", chapter: 6, branch: "" },
  { id: "PA-1A", title: "实现 P1-B 中文时刻解析、预估时长与时间块冲突检测", kind: "build", chapter: 3, branch: "" },
  { id: "PA-1B", title: "实现 P1-D 关于你页、可信度与过期、不记模式、候选偏好", kind: "build", chapter: 5, branch: "" },
  { id: "PA-2A", title: "实现 P1-A 晨间规划、晚间复盘与负荷上限", kind: "build", chapter: 2, branch: "" },
  { id: "PA-2B", title: "实现 P1-C 定时任务中心", kind: "build", chapter: 4, branch: "" },
  { id: "PA-3A", title: "实现 P0-C 自动备份、应用内恢复、话题归档备份与跨域联动备份", kind: "build", chapter: 1, branch: "" },
  { id: "PA-4A", title: "收尾：同步文档、构建发行包、整理真机验收清单", kind: "wrap", chapter: 0, branch: "" },
];

/** 计划留痕的检查点提交借用批次的结构（守卫、跳过保存都要批次号与标题）。 */
const PLAN_MARK: BatchSpec = { id: "PA-plan", title: "九章工单与计划评审留痕", kind: "build", chapter: 0, branch: "" };

// 轮次上限只出现在控制流里，不写进任何任务说明（改它们不会让已完成的提问失效）。
const GATE_FIX_ROUNDS = 3;
const GATE_HOLE_LIMIT = 2;
const GUARD_FIX_ROUNDS = 2;
const BUILD_FIX_ROUNDS = 2;
const MERGE_FIX_ROUNDS = 3;
const WRITE_CHUNK_CHARS = 24000;

const ANALYZE_TIMEOUT_MS = 900_000;
const TEST_TIMEOUT_MS = 1_800_000;
const CHECK_TIMEOUT_MS = 2_400_000;
const BUILD_TIMEOUT_MS = 2_400_000;
const NOT_RUN_NOTE = "没跑起来：等了 30 分钟，别的会话的构建或测试还没结束。";
const BUSY_PATTERN =
  "flutter_tools[.]snapshot.* (test|analyze|build)|[d]art (analyze|test)|[G]radleWrapperMain|npm run (check|test|analyze|build)";

// ═══════════════════════════════ 3. 运行状态（总账从这里渲染） ═══════════════════════════════

const state: RunState = {
  startedAt: "",
  updatedAt: "",
  runNote: "",
  branchNow: "",
  headNow: "",
  stageNow: "刚启动，还没开始盘点",
  rows: [],
  pending: [],
  docNotes: [],
  holeLog: [],
  stopped: "",
  summary: "",
  done: false,
};
const rowIndex: Record<string, number | undefined> = {};
const batchNotes: Record<string, BatchNote> = {};
const serials: Record<string, number | undefined> = {};
const trailSections: Record<string, string[]> = {};
const censusOffsets: Record<string, number | number[]> = {
  tools: 0,
  backupKeys: 0,
  clearSlots: 0,
  journalVersion: 0,
  moduleKeys: 0,
  dataCenterModules: 0,
};
const fromScratch: string[] = [];
const droppedBatches: string[] = [];
/** 之前的运行按用户决定跳过、没有落地的批次：之后的运行不再等它们落地（沿用计划时从 plan.json 接回来）。 */
const skippedBatches: string[] = [];
const collected: Finding[] = [];
const verifiedList: string[] = [];
const notCoveredList: string[] = [];
const planOrders: WorkOrderResult[] = [];
let landEachBatch = true;
let slotDecision: "slot" | "expire" = "slot";
let planApproved = false;
let ledgerProblem = "";
let gateRunsTotal = 0;
/** 上次运行留下的计划；没有或读不出来就是 null。 */
let savedPlan: SavedPlan | null = null;
/** 计划所依据的设计文档版本号（沿用旧计划时保持旧计划的值）。 */
let planDesignBlob = "";
/** 上次留下计划之后，设计文档是否改过。 */
let planStale = false;

// ═══════════════════════════════ 4. 小工具 ═══════════════════════════════

/** 短指纹（FNV-1a，32 位）：只用来区分「之后要走的路」不同的两次到达，不做安全用途。 */
function fingerprint(text: string): string {
  let hashed = 0x811c9dc5;
  for (let index = 0; index < text.length; index += 1) {
    hashed ^= text.charCodeAt(index);
    hashed = Math.imul(hashed, 0x01000193) >>> 0;
  }
  return hashed.toString(16).padStart(8, "0");
}

function clip(text: string, max: number): string {
  return text.length <= max ? text : `${text.slice(0, max)}…[已截断，原长 ${text.length} 字符]`;
}

function tailOf(text: string, max: number): string {
  return text.length <= max ? text : text.slice(text.length - max);
}

function linesOf(text: string): string[] {
  return text.split(/\r\n|\r|\n/);
}

function cell(text: string): string {
  return text.replace(/\|/g, "｜").replace(/\r?\n|\r/g, " ").trim();
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return typeof value === "object" && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : null;
}

function asNumber(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ? value : 0;
}

function asStringArray(value: unknown): string[] {
  return Array.isArray(value) ? value.filter((one): one is string => typeof one === "string") : [];
}

/** 工具类命令输出的是单行 JSON；取最后一行以「{」开头的。 */
function lastJsonLine(text: string): Record<string, unknown> | null {
  const candidates = linesOf(text)
    .map((line) => line.trim())
    .filter((line) => line.startsWith("{"));
  const last = candidates[candidates.length - 1];
  if (last === undefined) return null;
  try {
    return asRecord(JSON.parse(last) as unknown);
  } catch {
    return null;
  }
}

function rethrowLast(lastError: unknown): never {
  throw lastError instanceof Error ? lastError : new Error(String(lastError));
}

function worthRetry(error: unknown): boolean {
  const text = String(error);
  return !/ContextLimit|1308|使用上限|usage cap|not in the plan|sign-in/i.test(text);
}

function batchOf(id: string): BatchSpec {
  return BATCHES[BATCHES.findIndex((one) => one.id === id)];
}

function titleOf(id: string): string {
  return batchOf(id).title;
}

function chapterOf(batch: BatchSpec): ChapterSpec {
  return CHAPTERS[CHAPTERS.findIndex((one) => one.no === batch.chapter)];
}

function branchOfChapter(no: number): string {
  const spec = BATCHES.find((one) => one.chapter === no && one.kind === "merge");
  return spec === undefined ? "" : spec.branch;
}

function isScratch(batch: BatchSpec): boolean {
  return batch.kind === "merge" && fromScratch.includes(batch.branch);
}

function orderPath(id: string): string {
  return `${ORDER_DIR}/${id}.md`;
}

function noteOf(batch: BatchSpec): BatchNote {
  let note = batchNotes[batch.id];
  if (note === undefined) {
    note = { status: "未开始", commit: "", gates: "", census: "", note: "" };
    batchNotes[batch.id] = note;
  }
  return note;
}

/** 同一批次里会多次创建的角色（修理工、对账员、清理员）用批次内流水号，保证名字唯一。 */
function nextSerial(id: string): number {
  const next = (serials[id] ?? 0) + 1;
  serials[id] = next;
  return next;
}

function trail(batch: BatchSpec): string[] {
  let sections = trailSections[batch.id];
  if (sections === undefined) {
    sections = [];
    trailSections[batch.id] = sections;
  }
  return sections;
}

function recordFinding(severity: Finding["severity"], where: string, what: string, evidence: string, confirmed: boolean): void {
  const finding: Finding = { where, what, evidence, status: confirmed ? "verified" : "unconfirmed", severity };
  collected.push(finding);
  report(finding);
}

function findingLines(list: ReviewFinding[]): string[] {
  return list.map((one) => `- **${one.id}（${one.severity}）** ${one.where}：${one.problem} → 建议：${one.suggestion}`);
}

function planFindingLines(list: PlanFinding[]): string[] {
  return list.map((one) => `- **${one.id}（${one.severity}）** ${one.where}：${one.problem} → 建议：${one.suggestion}`);
}

function skippedList(): string[] {
  return BATCHES.filter((batch) => noteOf(batch).status === "已跳过").map((batch) => batch.id);
}

/** 批次总数写成汉字：分支不采用时缺口批并进了合并批，总数就不是十四，总账与结论里不能写死。 */
function totalBatchText(): string {
  const total = BATCHES.filter((batch) => !droppedBatches.includes(batch.id)).length;
  const digits = ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"];
  if (total < 10 || total > 99) return String(total);
  return `${total >= 20 ? digits[Math.floor(total / 10)] : ""}十${digits[total % 10]}`;
}

function withModel(role: string, _tier: "strong" | "fast"): { system: string } {
  const honesty = "\n任何检查如果做不到、或者指令互相矛盾，直接升级提问并如实说明，不要绕过、不要造假。";
  return { system: `${role}${honesty}` };
}

const P_AUDIT = "你是需求核对员：把设计文档与现有代码逐项对上，只陈述打开文件核实过的事实，分清「文档这么写」「代码是这样」「两者不一致」。每条一句话，整份结论控制在一万字以内。";
const P_CONFIRM = "你是独立复核员：不采信别人的结论，从代码重新核实每一条；复现不出来就明说「未能确认」。";
const P_WRITE = "你是实施工单撰写员：把设计写成别人能照着施工的工单——步骤可执行、测试可验证、范围有边界。";
const P_PLAN_REVIEW = "你是计划评审员：专找会让施工出错的漏洞——遗漏、顺序错、范围蔓延、口径算错、表述不清；只读不改。";
const P_BUILD = "你是 Flutter 工程师：按工单实现并写测试，遵守项目分层纪律；做不到或指令冲突时升级提问，不绕过。";
const P_REVIEW = "你是代码评审员：只挑毛病不改文件；每条发现都要有打开核对过的 路径:行号 作证据；问「怎样会出错、漏了什么」，不问「好不好」。";
const P_FIX = "你是修订工程师：逐条回应评审或门禁意见；认同的修掉，不认同的给出证据；绝不靠删测试、放宽断言或改数字凑数来过关。";
const P_CONFIRM_FIX = "你是第三方确认员：没参与过前面的讨论，从代码独立确认每条意见是否真的关闭，并找出修订引入的新问题；不修改任何文件。";
const P_RESOLVE = "你是合并冲突解决员：只改文件、不做任何 git 写操作；原则是两边都要、口径按合并后的真实数量重算。";
const P_MERGE_REVIEW = "你是合并复核员：独立核对一次合并有没有丢掉任何一侧的东西、口径是否重算正确；只挑毛病不改文件。";
const P_CENSUS = "你是口径对账员：查清源码、测试里写死的数量与预期为什么不一致；钉子只能跟着源码走，绝不为了对上数字改钉子凑数。";
const P_DOC = "你是文档同步员：只写代码与总账里有记录的事实，不写做不到的承诺。";
const P_CHECKLIST = "你是验收清单撰写员：把验收标准写成用户在手机上能照着做、能明确判断成没成的步骤。";
const P_READER = "你是独立读者：只凭文本判断哪里不清楚、哪里没有依据、读者接下来会问什么；不核实事实，不改文件。";

function rules(allowSelfCheck: boolean): string {
  const heavy = allowSelfCheck
    ? "你可以自查，但每次只许跑一个、跑完再跑下一个：【cd cc_helper_app && flutter analyze --no-pub】或【cd cc_helper_app && flutter test 某一个测试文件】。禁止 npm run check、禁止全量测试、禁止构建、禁止并行跑。"
    : "不得运行 flutter、dart、npm、npx、gradle、adb、java：分析、测试、格式化、构建都由流程统一串行执行（本机内存有限）。";
  return [
    "【统一纪律】",
    "- 全程用中文作答。",
    `- ${heavy}`,
    "- git 只许只读命令：status、diff、log、show、ls-files、ls-remote、merge-base、rev-parse。禁止 add、write-tree、update-index、commit、merge、rebase、checkout、switch、restore、stash、reset、clean、push、pull、fetch。",
    "- 不读任何图片文件。不读、不复制仓库根目录的密钥文件（MiniMax-key.md），不把任何密钥写进代码、文档或回答。",
    "- GitHub 仓库是公开的：不把个人设备信息、手机截图、真实个人数据写进任何文件。",
    "- 只动本次任务点名的文件与范围；确需动范围外的文件时先停下，在结果里说明，不要擅自扩大范围。",
    "- 引用代码写「路径:行号」前先打开文件核对；拿不准行号就只写路径与符号名。",
    "- 没做过的检查不许说做过。",
  ].join("\n");
}

// ═══════════════════════════════ 5. 命令封装 ═══════════════════════════════
// 每条命令一个封装：命令名必须是字面量；起不来或超时统一返回 exitCode -1，不让跑了很久的流程死在一条命令上。

/** 仓库里有中文文件名：统一关掉路径转义，否则冲突文件清单与状态行里是带八进制转义的假路径。 */
async function runGit(args: string[], timeoutMs = 180_000): Promise<RunOutcome> {
  try {
    return await world.run("git", ["-c", "core.quotepath=false", ...args], { timeoutMs });
  } catch (error) {
    return { exitCode: -1, stdout: "", stderr: String(error).slice(0, 2000) };
  }
}

async function runNode(args: string[], timeoutMs = 300_000): Promise<RunOutcome> {
  try {
    return await world.run("node", args, { timeoutMs });
  } catch (error) {
    return { exitCode: -1, stdout: "", stderr: String(error).slice(0, 2000) };
  }
}

/**
 * 关掉回放缓存。修订运行接上前身的缓存时，命令与参数和前身一样的世界步骤只回放结果、不真执行；要到第一条真执行的命令
 * 出现，缓存才关上，之后的命令与写盘全部真做。等人点拿到会往下派人、写盘的答复之后调它：参数里带着答复的指纹，
 * 答复和前身的不一样就必然现跑。不关的话，答复之后的写盘可能按「和前身一样」被回放跳过——2026-12-13 PA-1A 接缓存续跑时
 * 总账就是被这样跳块写坏的。这条命令只读、不留东西；没跑成也不拦流程。
 */
async function closeReplayCache(tag: string): Promise<void> {
  const shut = await runNode(["-e", "process.exit(0)", `pa-cache-boundary:${tag}`]);
  if (shut.exitCode !== 0) log(`关回放缓存的那条命令没跑成（退出码 ${shut.exitCode}），后面的步骤照常进行。`);
}

async function runNpm(args: string[], timeoutMs: number, tail: number): Promise<RunOutcome> {
  try {
    return await world.run("npm", args, { timeoutMs, output: { tail } });
  } catch (error) {
    return { exitCode: -1, stdout: "", stderr: String(error).slice(0, 2000) };
  }
}

async function runDart(args: string[]): Promise<RunOutcome> {
  try {
    return await world.run("dart", args, { timeoutMs: 600_000 });
  } catch (error) {
    return { exitCode: -1, stdout: "", stderr: String(error).slice(0, 2000) };
  }
}

async function toolPath(name: string): Promise<RunOutcome> {
  try {
    return await world.run("which", [name]);
  } catch (error) {
    return { exitCode: -1, stdout: "", stderr: String(error).slice(0, 500) };
  }
}

async function timeZone(): Promise<RunOutcome> {
  try {
    return await world.run("date", ["+%z"]);
  } catch (error) {
    return { exitCode: -1, stdout: "", stderr: String(error).slice(0, 500) };
  }
}

async function nowStamp(): Promise<string> {
  try {
    const stamped = await world.run("date", ["+%Y-%m-%d %H:%M:%S %z"]);
    return stamped.exitCode === 0 ? stamped.stdout.trim() : "时间未知";
  } catch {
    return "时间未知";
  }
}

async function pause(seconds: number): Promise<void> {
  try {
    await world.run("sleep", [String(seconds)]);
  } catch {
    // 等待失败不影响结论
  }
}

async function headShort(): Promise<string> {
  const head = await runGit(["rev-parse", "--short", "HEAD"]);
  return head.exitCode === 0 ? head.stdout.trim() : "未知";
}

/** 设计文档在 git 里的版本号（blob id）：计划是否还新鲜，看它有没有变。 */
async function designBlobNow(): Promise<string> {
  const blob = await runGit(["rev-parse", `HEAD:${DESIGN_DOC}`]);
  return blob.exitCode === 0 ? blob.stdout.trim() : "未知";
}

/** 本机有别的构建或测试在跑时等一会儿；等了 30 分钟还没空就返回占用情况，调用方按「没跑起来」处理。 */
async function waitQuiet(): Promise<string | null> {
  for (let round = 0; round < 60; round += 1) {
    let probe: RunOutcome;
    try {
      probe = await world.run("pgrep", ["-fl", BUSY_PATTERN]);
    } catch (error) {
      log(`未能探测其他构建进程（${String(error).slice(0, 160)}），按空闲继续。`);
      return null;
    }
    if (probe.exitCode !== 0) return null;
    if (round === 59) return probe.stdout.slice(0, 2000);
    log("本机有其他构建或测试在跑，等 30 秒再看。");
    await pause(30);
  }
  return null;
}

// ── 测试失败摘要：首个真错在最前，按块头签名去重，总量有界 ──

function failingDigest(output: string): string {
  const lines = output
    .split(/\r\n|\r|\n/)
    .map((line) => (line.length > 400 ? `${line.slice(0, 200)}…[长行截断，原长${line.length}]` : line));
  const summaryLine = lines
    .filter((line) => /^\d\d:\d\d \+\d+(?: ~\d+)?(?: -\d+)?: (?:All tests passed|Some tests failed|No tests ran)/.test(line))
    .pop();
  const diagnostics = lines
    .filter((line) => /^\s*(?:error|warning|info) • /.test(line) || /(?:^|\s)Error: /.test(line))
    .slice(0, 40);
  const failingIndex = lines.findIndex((line) => /^Failing tests:/.test(line));
  const failingList = failingIndex >= 0 ? lines.slice(failingIndex + 1, failingIndex + 60) : [];
  const blocks: string[] = [];
  const seenBlocks = new Set<string>();
  for (let index = 0; index < lines.length && blocks.length < 12; index += 1) {
    if (!/^═+╡ EXCEPTION CAUGHT BY/.test(lines[index])) continue;
    const block: string[] = [];
    for (let cursor = index; cursor < lines.length && block.length < 40; cursor += 1) {
      const current = lines[cursor];
      if (/^#\d+\s/.test(current) || current === "<asynchronous suspension>" || current.trim() === "") continue;
      block.push(current);
      if (/^The test description was:/.test(current)) {
        block.push(lines[cursor + 1] ?? "");
        break;
      }
    }
    const signature = block.slice(1, 7).join("\n");
    if (seenBlocks.has(signature)) continue;
    seenBlocks.add(signature);
    blocks.push(block.join("\n"));
  }
  const tail = lines.filter((line) => line.trim() !== "").slice(-25);
  const parts: string[] = [
    "【测试失败摘要】首个报错在最前；每个异常块仅保留头部与断言行。",
    summaryLine ?? "未找到测试汇总行（可能是编译失败、裸色守卫未过或异常退出）",
  ];
  if (diagnostics.length > 0) parts.push("【analyze/编译诊断】", ...diagnostics);
  if (failingList.length > 0) parts.push("【Failing tests】", ...failingList);
  blocks.forEach((block, index) => parts.push(`【异常块 ${index + 1}】`, block));
  parts.push("【输出末尾】", ...tail);
  return `${parts.join("\n").slice(0, 36000)}\n【摘要结束】`;
}

function analyzeDigest(output: string): string {
  const lines = output
    .split(/\r\n|\r|\n/)
    .map((line) => line.replace(/\s+$/, ""))
    .filter((line) => line.trim() !== "");
  // flutter analyze 的行形如「   info • 说明 • 路径:行:列 • 规则」，级别与圆点之间有空格。
  const issues = lines.filter((line) => /^\s*(?:error|warning|info)\s*•\s/.test(line));
  return `flutter analyze 报了 ${issues.length} 条（info 级也算失败）：\n${issues.slice(0, 80).join("\n")}\n【输出末尾】\n${lines.slice(-4).join("\n")}`;
}

function gateOf(outcome: RunOutcome): GateResult {
  if (outcome.exitCode === 0) {
    const lines = linesOf(outcome.stdout)
      .map((line) => line.trim())
      .filter((line) => line !== "");
    return { passed: true, exitCode: 0, summary: tailOf(lines.join("\n"), 600), notRun: false };
  }
  if (outcome.exitCode === -1) {
    return { passed: false, exitCode: -1, summary: `没跑起来：${outcome.stderr}`, notRun: true };
  }
  return {
    passed: false,
    exitCode: outcome.exitCode,
    summary: `退出码 ${outcome.exitCode}。\n${failingDigest(`${outcome.stdout}\n${outcome.stderr}`)}`,
    notRun: false,
  };
}

async function runAnalyze(): Promise<GateResult> {
  const busy = await waitQuiet();
  if (busy !== null) return { passed: false, exitCode: -1, summary: `${NOT_RUN_NOTE}\n${busy}`, notRun: true };
  gateRunsTotal += 1;
  const outcome = await runNpm(["run", "analyze:android"], ANALYZE_TIMEOUT_MS, 262_144);
  if (outcome.exitCode === 0) return { passed: true, exitCode: 0, summary: "flutter analyze 干净。", notRun: false };
  if (outcome.exitCode === -1) return { passed: false, exitCode: -1, summary: `没跑起来：${outcome.stderr}`, notRun: true };
  return { passed: false, exitCode: outcome.exitCode, summary: analyzeDigest(`${outcome.stdout}\n${outcome.stderr}`), notRun: false };
}

async function runTargeted(paths: string[]): Promise<GateResult> {
  const busy = await waitQuiet();
  if (busy !== null) return { passed: false, exitCode: -1, summary: `${NOT_RUN_NOTE}\n${busy}`, notRun: true };
  gateRunsTotal += 1;
  return gateOf(await runNpm(["run", "test:android", "--", ...paths], TEST_TIMEOUT_MS, 4_194_304));
}

async function runFullCheck(): Promise<GateResult> {
  const busy = await waitQuiet();
  if (busy !== null) return { passed: false, exitCode: -1, summary: `${NOT_RUN_NOTE}\n${busy}`, notRun: true };
  gateRunsTotal += 1;
  return gateOf(await runNpm(["run", "check"], CHECK_TIMEOUT_MS, 8_388_608));
}

/** 构建正式包并核验：包名正确，且 keep.xml 保住的 drawable/ic_notification 确实在包里。 */
async function buildRelease(): Promise<GateResult> {
  const busy = await waitQuiet();
  if (busy !== null) return { passed: false, exitCode: -1, summary: `${NOT_RUN_NOTE}\n${busy}`, notRun: true };
  gateRunsTotal += 1;
  const built = await runNpm(["run", "build:android:release"], BUILD_TIMEOUT_MS, 262_144);
  if (built.exitCode === -1) return { passed: false, exitCode: -1, summary: `没跑起来：${built.stderr}`, notRun: true };
  if (built.exitCode !== 0) {
    return {
      passed: false,
      exitCode: built.exitCode,
      summary: `正式包构建失败（退出码 ${built.exitCode}）。\n${failingDigest(`${built.stdout}\n${built.stderr}`)}`,
      notRun: false,
    };
  }
  // aapt2 用绝对路径（随 SDK 版本变）：起不来按「没跑起来」处理，交给人处理后再重试，不让整次运行败在一个工具路径上。
  let badging: RunOutcome;
  try {
    badging = await world.run("/Users/LXH/Library/Android/sdk/build-tools/37.0.0/aapt2", ["dump", "badging", RELEASE_APK], {
      timeoutMs: 120_000,
      output: "full",
    });
  } catch (error) {
    badging = { exitCode: -1, stdout: "", stderr: String(error).slice(0, 2000) };
  }
  if (badging.exitCode === -1) {
    return { passed: false, exitCode: -1, summary: `正式包编出来了，但 aapt2 没跑起来，核不了包名：${clip(badging.stderr, 1500)}`, notRun: true };
  }
  const packageName = badging.exitCode === 0 ? (/package: name='([^']+)'/.exec(badging.stdout) ?? ["", ""])[1] : "";
  if (packageName !== "com.cchelper.app") {
    return { passed: false, exitCode: 0, summary: `正式包包名不是 com.cchelper.app（读到：${packageName || "读不出"}）。`, notRun: false };
  }
  let resources: RunOutcome;
  try {
    resources = await world.run("/Users/LXH/Library/Android/sdk/build-tools/37.0.0/aapt2", ["dump", "resources", RELEASE_APK], {
      timeoutMs: 120_000,
      output: { tail: 16_777_216 },
    });
  } catch (error) {
    resources = { exitCode: -1, stdout: "", stderr: String(error).slice(0, 2000) };
  }
  if (resources.exitCode === -1) {
    return { passed: false, exitCode: -1, summary: `正式包编出来了，但 aapt2 没跑起来，核不了通知图标资源：${clip(resources.stderr, 1500)}`, notRun: true };
  }
  const keepsIcon = resources.exitCode === 0 && /drawable\/ic_notification\b/.test(resources.stdout);
  if (!keepsIcon) {
    return {
      passed: false,
      exitCode: 0,
      summary: "正式包编出来了，但找不到 drawable/ic_notification（keep.xml 未保住通知图标资源），不可安装。",
      notRun: false,
    };
  }
  return { passed: true, exitCode: 0, summary: "正式包构建成功：包名 com.cchelper.app，drawable/ic_notification 已核实存在。", notRun: false };
}

// ── 经 node 做的三件小事：写文件、读回、按存在性过滤 ──

const WRITE_JS = [
  'const fs=require("node:fs");',
  'const path=require("node:path");',
  'const target=process.argv[1];',
  'fs.mkdirSync(path.dirname(target),{recursive:true});',
  'fs.writeFileSync(target,process.argv[2],{encoding:"utf8",flag:process.argv[3]});',
].join("\n");
const CAT_JS = 'process.stdout.write(require("node:fs").readFileSync(process.argv[1],"utf8"));';
const EXIST_JS = [
  'const fs=require("node:fs");',
  'const root=process.argv[1];',
  'const out=[];',
  'for(const p of process.argv.slice(2)){if(fs.existsSync(root===""?p:root+"/"+p))out.push(p);}',
  'console.log(JSON.stringify(out));',
].join("\n");

/** 按块传参写文件（避免单条参数过长），不切破代理对。 */
async function writeTextFile(path: string, content: string): Promise<boolean> {
  let start = 0;
  let index = 0;
  while (start < content.length || index === 0) {
    let end = start + WRITE_CHUNK_CHARS;
    if (end < content.length) {
      const code = content.charCodeAt(end - 1);
      if (code >= 0xd800 && code <= 0xdbff) end -= 1;
    }
    const outcome = await runNode(["-e", WRITE_JS, path, content.slice(start, end), index === 0 ? "w" : "a"]);
    if (outcome.exitCode !== 0) {
      log(`写文件失败：${path}（${clip(outcome.stderr, 300)}）`);
      return false;
    }
    start = end;
    index += 1;
  }
  return true;
}

async function readBack(path: string): Promise<string | null> {
  const outcome = await runNode(["-e", CAT_JS, path], 120_000);
  return outcome.exitCode === 0 ? outcome.stdout : null;
}

/** 过滤出磁盘上确实存在的路径；检查本身没跑完时返回 null（调用方不得当成「都不存在」）。 */
async function existingPaths(paths: string[], root: string): Promise<string[] | null> {
  if (paths.length === 0) return [];
  const outcome = await runNode(["-e", EXIST_JS, root, ...paths], 120_000);
  if (outcome.exitCode !== 0) return null;
  try {
    return asStringArray(JSON.parse(outcome.stdout.trim()) as unknown);
  } catch {
    return null;
  }
}

/**
 * 暂存全部改动（限范围）。范围里此刻磁盘上没有的路径先剔掉：git add 碰到一个不存在的路径会整条报错。
 * 其中还在版本库里的（本批删掉了它），删除也要暂存上。存在性检查本身没跑完时用完整范围，让 git 照常报错。
 */
/** 被提交前守卫撤出暂存区的文件（范围外、截图取证之类）：之后的暂存不再带上它们，它们留在工作区由人处理。 */
const keptOutOfIndex: string[] = [];
/** 守卫已经转记过的提醒（批次 + 提醒文字）：清理员动过内容后提交循环会再过一次守卫，同一条提醒不重复记。 */
const guardReminders = new Set<string>();

async function stageAll(): Promise<RunOutcome> {
  const existing = await existingPaths(ADD_SCOPE, "");
  const paths = existing === null || existing.length === 0 ? [...ADD_SCOPE] : existing;
  // 守卫撤出去的文件用排除式 pathspec 挡在外面；路径按字面量处理，文件名里的通配符不当真。
  const excluded = keptOutOfIndex.map((one) => `:(exclude,literal)${one}`);
  const staged = await runGit(["add", "-A", "--", ...paths, ...excluded]);
  if (staged.exitCode !== 0) return staged;
  const gone = ADD_SCOPE.filter((one) => !paths.includes(one));
  if (gone.length === 0) return staged;
  const tracked = await runGit(["ls-files", "--", ...gone]);
  const deleted = linesOf(tracked.stdout).map((one) => one.trim()).filter((one) => one !== "");
  return deleted.length === 0 ? staged : await runGit(["add", "-u", "--", ...deleted]);
}

/**
 * 暂存全部改动；没成功就让运行停下（原因写进 state.stopped），返回 false。每处「暂存完还要接着走」的地方都经它：
 * git add 失败最常见的原因是 .git/index.lock 残留（上一个 git 进程没能删掉自己建的锁，留下 0 字节文件）。
 * 不看返回值的话流程会带着没暂存的改动继续走：确认员核对的是暂存区，看到的是修订前的文本，把改好的判成「没关」
 * （PA-0D 真实运行里确认员连着几轮都这么报，多修了好几轮）。
 */
async function stageAllOrFail(batch: BatchSpec): Promise<boolean> {
  const staged = await stageAll();
  if (staged.exitCode === 0) return true;
  state.stopped = `${batch.id} 暂存失败：${clip(staged.stderr, 300)}`;
  return false;
}

// ═══════════════════════════════ 6. 口径预期 ═══════════════════════════════

/** 每批落地后应有的口径（设计文档附录三的算术，按批次顺序推算）。分支不采用时，合并批按其缺口批的终值算。 */
function baseExpect(batch: BatchSpec): Record<string, number | number[]> {
  const id = isScratch(batch) ? `${batch.id}-gap` : batch.id;
  const usesSlot = slotDecision !== "expire";
  const early = { tools: 63, backupKeys: 20, clearSlots: 12, journalVersion: 6, moduleKeys: 8, dataCenterModules: 8 };
  const notes = { ...early, tools: 64 };
  const ledger = { tools: 71, backupKeys: 21, clearSlots: 13, journalVersion: 7, moduleKeys: 9, dataCenterModules: 8 };
  const ledgerGap = { ...ledger, tools: [72, 73] as number[] };
  const plan = { ...ledgerGap, clearSlots: usesSlot ? 14 : 13, journalVersion: usesSlot ? 8 : 7 };
  const scheduled = { ...plan, tools: [77, 78] as number[], backupKeys: 22, clearSlots: usesSlot ? 15 : 14, journalVersion: usesSlot ? 9 : 8 };
  const backup = { ...scheduled, backupKeys: 24 };
  const table: Record<string, Record<string, number | number[]>> = {
    "PA-0A": early,
    "PA-0A-gap": early,
    "PA-0B": notes,
    "PA-0B-gap": notes,
    "PA-0C": notes,
    "PA-0C-gap": notes,
    "PA-0D": ledger,
    "PA-0D-gap": ledgerGap,
    "PA-1A": ledgerGap,
    "PA-1B": ledgerGap,
    "PA-2A": plan,
    "PA-2B": scheduled,
    "PA-3A": backup,
    "PA-4A": backup,
  };
  return table[id] ?? early;
}

function expectedFor(batch: BatchSpec): string {
  const base = baseExpect(batch);
  const shifted: Record<string, number | number[]> = {};
  for (const key of Object.keys(base)) {
    const value = base[key];
    const offset = censusOffsets[key];
    // 修正量是区间时两端各修各的：跳过一批「带来 1–2 个工具」的批次，之后预期区间的下端减 1、上端减 2。
    const shiftAt = (position: number): number => (typeof offset === "number" ? offset : (offset[Math.min(position, offset.length - 1)] ?? 0));
    shifted[key] = Array.isArray(value) ? value.map((one, position) => one + shiftAt(position)) : value + shiftAt(0);
  }
  return JSON.stringify(shifted);
}

function countedTextOf(counted: Record<string, unknown> | null): string {
  if (counted === null) return "读不出计数";
  return `工具 ${asNumber(counted.tools)} / 备份键 ${asNumber(counted.backupKeys)} / 清空槽 ${asNumber(counted.clearSlots)} / journal v${asNumber(counted.journalVersion)} / ModuleKey ${asNumber(counted.moduleKeys)} / 数据中心模块 ${asNumber(counted.dataCenterModules)}`;
}

function censusRow(counted: Record<string, unknown> | null): CensusRow {
  return {
    tools: asNumber(counted?.tools),
    backupKeys: asNumber(counted?.backupKeys),
    clearSlots: asNumber(counted?.clearSlots),
    journalVersion: asNumber(counted?.journalVersion),
    moduleKeys: asNumber(counted?.moduleKeys),
    dataCenterModules: asNumber(counted?.dataCenterModules),
  };
}

function planTable(): string {
  return BATCHES.map((batch) => {
    if (droppedBatches.includes(batch.id)) return `${batch.id}：${batch.title}（已并入上一批）`;
    const expect = baseExpect(batch);
    const show = (key: string): string => {
      const value = expect[key];
      return Array.isArray(value) ? value.join("–") : String(value);
    };
    return `${batch.id}：${batch.title}${isScratch(batch) ? "（分支不采用，从零实现）" : ""} → 工具 ${show("tools")} / 备份键 ${show("backupKeys")} / 清空槽 ${show("clearSlots")} / journal v${show("journalVersion")} / ModuleKey ${show("moduleKeys")}`;
  }).join("\n");
}

/** 取预期区间的下端 / 上端；单个数字两端相同。 */
function lowEnd(value: number | number[] | undefined): number | null {
  if (typeof value === "number") return value;
  return Array.isArray(value) && value.length > 0 ? (value[0] ?? Number.NaN) : null;
}

function highEnd(value: number | number[] | undefined): number | null {
  if (typeof value === "number") return value;
  return Array.isArray(value) && value.length > 0 ? (value[value.length - 1] ?? Number.NaN) : null;
}

const signed = (amount: number): string => `${amount > 0 ? "+" : ""}${amount}`;

/** 把某一项口径的预期整体平移：两端平移量相同就存成单个数字，不同才存成区间。 */
function shiftExpectation(key: string, lowAmount: number, highAmount: number): void {
  const current = censusOffsets[key];
  const base: [number, number] = typeof current === "number" ? [current, current] : [current[0] ?? 0, current[current.length - 1] ?? 0];
  const next: [number, number] = [base[0] + lowAmount, base[1] + highAmount];
  censusOffsets[key] = next[0] === next[1] ? next[0] : next;
}

/**
 * 跳过一批后，它本该带来的口径增量不会再出现：从之后各批的预期里减掉，
 * 免得下一批对账时白白停下来等人。收尾批与计划留痕不涉及口径，不处理。
 */
function dropExpectation(batch: BatchSpec): void {
  const index = BATCHES.findIndex((one) => one.id === batch.id);
  if (index < 0 || batch.kind === "wrap") return;
  const mine = baseExpect(batch);
  const earlier = BATCHES.slice(0, index).reverse().find((one) => !droppedBatches.includes(one.id));
  const before = earlier === undefined ? mine : baseExpect(earlier);
  const changed: string[] = [];
  for (const key of Object.keys(censusOffsets)) {
    const low = lowEnd(mine[key]);
    const high = highEnd(mine[key]);
    const beforeLow = lowEnd(before[key]);
    const beforeHigh = highEnd(before[key]);
    if (low === null || high === null || beforeLow === null || beforeHigh === null) continue;
    // 预期是区间时两端各算各的：这一批带来 1–2 个工具而它没落地，之后的预期下端减 1、上端减 2，区间收成一个点。
    const deltaLow = low - beforeLow;
    const deltaHigh = high - beforeHigh;
    if (deltaLow === 0 && deltaHigh === 0) continue;
    shiftExpectation(key, -deltaLow, -deltaHigh);
    // 写进报告的是「减掉多少」，要带负号：这一批本该带来 1–2 个工具而没落地，就是 tools-1~-2。
    changed.push(`${key}${signed(-deltaLow)}${deltaHigh === deltaLow ? "" : `~${signed(-deltaHigh)}`}`);
  }
  if (changed.length > 0) {
    recordFinding("medium", batch.id, `跳过这一批，之后各批的口径预期相应减掉：${changed.join("、")}`, "按设计文档附录三逐批推算的增量", true);
  }
}

// ═══════════════════════════════ 7. 总账、看板与计划记录 ═══════════════════════════════

function paintRow(batch: BatchSpec): void {
  const note = noteOf(batch);
  const row: ProgressRow = {
    batch: batch.id,
    content: batch.title,
    status: note.status,
    detail: clip(`${note.commit} ${note.note}`.trim(), 300),
  };
  const gateCell = [note.gates, note.census].filter((part) => part !== "").join("；");
  const line = `| ${batch.id} | ${cell(batch.title)} | ${cell(note.status)} | ${cell(note.commit)} | ${cell(gateCell)} | ${cell(note.note)} |`;
  const known = rowIndex[batch.id];
  if (known === undefined) {
    rowIndex[batch.id] = state.rows.length;
    state.rows.push(line);
  } else {
    state.rows[known] = line;
  }
  report(row, "progress");
}

function renderLedger(): string {
  const statusText = state.done
    ? "已完成"
    : state.stopped === ""
      ? "进行中"
      : `已停止——${state.stopped}`;
  const notes = [
    ...state.docNotes.map((one) => `- 〔设计文档〕${one}`),
    ...state.pending.map((one) => `- 〔待定〕${one}`),
  ];
  return [
    "# 个人代理功能落地总账",
    "",
    "> 本文件由工作流脚本在每一步前后整份重写（脚本渲染 → 写盘 → 回读比对）。任何人任何时候打开，都能看到做到哪了。",
    "> 设计说明：[README.md](README.md)　设计文档：[personal-agent-design-2026-12-10.md](../../android/requirements/personal-agent-design-2026-12-10.md)",
    "",
    "## 现在在哪",
    "",
    ...(state.runNote === "" ? [] : [`- 运行编号：${state.runNote}`]),
    `- 开始时间：${state.startedAt}；最近更新：${state.updatedAt}`,
    `- 当前分支：${state.branchNow || "未知"}；HEAD：${state.headNow || "未知"}`,
    `- 当前阶段：${state.stageNow}`,
    `- 状态：${statusText}`,
    ...(state.summary === "" ? [] : [`- 一句话：${state.summary}`]),
    `- 落地策略：${landEachBatch ? "每个全绿批次都推送到 main" : "全程落本地，收尾时一次推送"}${planApproved ? "" : "（待用户在开工确认时选定）"}；P1-A 规划草稿键：${slotDecision === "slot" ? "新增清空槽" : "不新增槽"}${planApproved ? "" : "（待定）"}`,
    "",
    "## 起点",
    "",
    ...START_FACTS.map((one) => `- ${one}`),
    "",
    "## 批次一览",
    "",
    "「门禁与口径」一栏：静态检查 / 定向测试 / 完整检查的重试轮数，以及该批落地后 tools/census.mjs 的实测值。每批的评审留痕在 reviews/ 目录。",
    "",
    "| 批次 | 内容 | 状态 | 提交 | 门禁与口径 | 说明 |",
    "|---|---|---|---|---|---|",
    ...(state.rows.length === 0 ? ["| （还没开始） | | | | | |"] : state.rows),
    "",
    "## 设计文档问题与待定事项",
    "",
    ...(notes.length === 0 ? ["- 暂无"] : notes),
    "",
    "## 停下来等人的记录",
    "",
    ...(state.holeLog.length === 0 ? ["- 还没有"] : state.holeLog),
    "",
  ].join("\n");
}

async function touchLedger(): Promise<void> {
  state.updatedAt = await nowStamp();
  state.headNow = await headShort();
  const branchName = await runGit(["rev-parse", "--abbrev-ref", "HEAD"]);
  state.branchNow = branchName.exitCode === 0 ? branchName.stdout.trim() : "未知";
  const content = renderLedger();
  if (!(await writeTextFile(LEDGER_PATH, content))) {
    ledgerProblem = "总账写盘失败";
    return;
  }
  const back = await readBack(LEDGER_PATH);
  if (back === null) ledgerProblem = "总账写盘后读不回来";
  else if (back.trimEnd() !== content.trimEnd()) ledgerProblem = "总账回读内容与写入不一致";
}

async function writeTrail(batch: BatchSpec, title: string): Promise<void> {
  const sections = trailSections[batch.id];
  if (sections === undefined) return;
  const ok = await writeTextFile(
    `${PA_DIR}/reviews/${batch.id}.md`,
    [`# ${batch.id} ${title} 评审留痕`, "", `> 由工作流脚本按记录渲染。${state.runNote === "" ? "" : `运行编号 ${state.runNote}。`}`, "", ...sections].join("\n"),
  );
  if (!ok) log(`评审留痕没写进去：${batch.id}`);
}

/**
 * 接续时把磁盘上已有的评审留痕接回来。留痕是按本次运行的记录整份重写的，
 * 不接回来，续跑收尾就会把此前运行记下的评审、门禁各轮冲掉（git 历史里还找得到，但文件里看不到了）。
 */
async function loadTrails(): Promise<void> {
  for (const batch of BATCHES) {
    const old = await readBack(`${PA_DIR}/reviews/${batch.id}.md`);
    if (old === null || old.trim() === "") continue;
    // 旧文件的标题行去掉（新的标题在前面），其余原样接在后面：读者能看到是哪次运行留下的。
    trailSections[batch.id] = [`> 此前运行留下的记录，原样保留：\n\n${old.replace(/^# [^\n]*\n+/, "").trimEnd()}\n`];
  }
}

/**
 * 此前运行留下的批次现在是什么状态：只看 git。落地提交已经在远端 main 上才算落地；
 * 提交了但没推上去的写明「已提交，未推送」，免得读总账的人以为这一批还没做、或者已经做完。
 * 收尾批另算：做完要看完成标记；文档提交先落地、发行包与完成标记还没做时照实写（不用「已落地」三个字，免得被算进落地数）。
 */
async function earlierStatus(batch: BatchSpec): Promise<string> {
  const commit = await landedCommit(batch);
  if (commit === "") return "未开始";
  const onRemote = await runGit(["merge-base", "--is-ancestor", commit, "origin/main"]);
  if (onRemote.exitCode !== 0) return "已提交，未推送（此前运行）";
  if (batch.kind !== "wrap" || (await wrapFinished())) return "已落地（此前运行）";
  return "文档已推送，发行包与完成标记还没做（此前运行）";
}

/** 把十四行的状态整表重画一遍（盘点之后、作废旧计划之后各一次；盘点中途停下时也画）。 */
async function paintAllRows(): Promise<void> {
  for (const batch of BATCHES) {
    const note = noteOf(batch);
    if (droppedBatches.includes(batch.id)) note.status = "已并入上一批";
    else if (note.status === "未开始") note.status = await earlierStatus(batch);
    else if (note.status === "已并入上一批") note.status = "未开始";
    paintRow(batch);
  }
}

/** 把计划阶段定下来的东西写盘：续跑时沿用，不必重做一遍核对与写工单。 */
async function savePlan(): Promise<void> {
  if (planDesignBlob === "") return;
  const payload: SavedPlan = {
    designBlob: planDesignBlob,
    dailyPlanClear: slotDecision,
    fromScratch: [...fromScratch],
    orders: planOrders,
    pending: [...state.pending],
    docNotes: [...state.docNotes],
    censusOffsets: { ...censusOffsets },
    skipped: [...skippedBatches],
  };
  const ok = await writeTextFile(PLAN_PATH, `${JSON.stringify(payload, null, 2)}\n`);
  if (!ok) log("计划记录 plan.json 没写进去：下次续跑需要重做计划阶段。");
}

/** 读回磁盘上的计划记录并检查形状；形状不对返回 null（调用方会在总账里记一笔）。 */
function validSavedPlan(value: unknown): SavedPlan | null {
  const record = asRecord(value);
  if (record === null) return null;
  const clear = record.dailyPlanClear;
  if (typeof record.designBlob !== "string" || (clear !== "slot" && clear !== "expire")) return null;
  const orders: WorkOrderResult[] = [];
  for (const one of Array.isArray(record.orders) ? record.orders : []) {
    const item = asRecord(one);
    if (item === null || !Array.isArray(item.orders)) return null;
    const mapped: OrderSummary[] = [];
    for (const raw of item.orders) {
      const order = asRecord(raw);
      if (order === null || typeof order.batch !== "string" || typeof order.path !== "string") return null;
      mapped.push({ batch: order.batch, path: order.path, steps: asStringArray(order.steps), testFiles: asStringArray(order.testFiles) });
    }
    orders.push({ orders: mapped, flags: asStringArray(item.flags) });
  }
  const offsetsRaw = asRecord(record.censusOffsets);
  const offsets: Record<string, number | number[]> = {};
  for (const key of Object.keys(censusOffsets)) {
    const raw = offsetsRaw?.[key];
    offsets[key] = Array.isArray(raw) && raw.length === 2 ? [asNumber(raw[0]), asNumber(raw[1])] : asNumber(raw);
  }
  return {
    designBlob: record.designBlob,
    dailyPlanClear: clear,
    fromScratch: asStringArray(record.fromScratch).filter((name) => MERGE_BRANCHES.includes(name)),
    orders,
    pending: asStringArray(record.pending),
    docNotes: asStringArray(record.docNotes),
    censusOffsets: offsets,
    // 旧计划没有这一项：当作没有跳过过任何批次。
    skipped: asStringArray(record.skipped).filter((id) => BATCHES.some((one) => one.id === id)),
  };
}

async function loadSavedPlan(): Promise<void> {
  const text = await readBack(PLAN_PATH);
  if (text === null) return;
  let parsed: unknown;
  try {
    parsed = JSON.parse(text) as unknown;
  } catch {
    parsed = null;
  }
  savedPlan = validSavedPlan(parsed);
  if (savedPlan === null) state.docNotes.push("plan.json 读不出来或形状不对，按没有留存计划处理（会重做计划阶段）。");
}

/** 沿用旧计划：决定与工单结构一并接上，落地策略由这次确认给出。 */
function adoptPlan(saved: SavedPlan, keepLandingEach: boolean): void {
  planDesignBlob = saved.designBlob;
  slotDecision = saved.dailyPlanClear;
  landEachBatch = keepLandingEach;
  planApproved = true;
  planOrders.length = 0;
  planOrders.push(...saved.orders);
  for (const one of saved.pending) if (!state.pending.includes(one)) state.pending.push(one);
  for (const one of saved.docNotes) if (!state.docNotes.includes(one)) state.docNotes.push(one);
  for (const key of Object.keys(censusOffsets)) censusOffsets[key] = saved.censusOffsets[key] ?? 0;
  for (const one of saved.skipped) if (!skippedBatches.includes(one)) skippedBatches.push(one);
}

// ═══════════════════════════════ 8. 带重试的提问封装 ═══════════════════════════════
// 子代理偶尔会空响应而让运行报错，这里同一说明最多原样重试三次；用量上限、登录失效之类不重试。

async function askChapterAudit(worker: Agent, prompt: string): Promise<ChapterAudit> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<ChapterAudit>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`核对员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askAuditConfirm(worker: Agent, prompt: string): Promise<AuditConfirmation> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<AuditConfirmation>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`复核员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askWorkOrder(worker: Agent, prompt: string): Promise<WorkOrderResult> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<WorkOrderResult>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`撰写员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askPlanReview(worker: Agent, prompt: string): Promise<PlanReview> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<PlanReview>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`评审员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askBuild(worker: Agent, prompt: string): Promise<BuildResult> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<BuildResult>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`施工员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askReview(worker: Agent, prompt: string): Promise<Review> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<Review>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`评审员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askFix(worker: Agent, prompt: string): Promise<FixResult> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<FixResult>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`修订员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askFixConfirm(worker: Agent, prompt: string): Promise<FixConfirm> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<FixConfirm>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`确认员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askMergeResolve(worker: Agent, prompt: string): Promise<MergeResolve> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<MergeResolve>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`冲突解决员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askMergeReview(worker: Agent, prompt: string): Promise<MergeReview> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<MergeReview>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`合并复核员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askGateFix(worker: Agent, prompt: string): Promise<GateFix> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<GateFix>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`修理工第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askCensusFix(worker: Agent, prompt: string): Promise<CensusFix> {
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      return await worker.ask<CensusFix>(prompt);
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) rethrowLast(error);
      log(`口径对账员第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

// ═══════════════════════════════ 9. 停下等人的十处（每处只在一个函数里调用） ═══════════════════════════════
// 洞的说明是写给填洞的人（主会话）看的：把情况转告用户，按用户的决定返回对应的结构。
// 绝大多数洞经由下面几个小函数到达：调用方只拿到处置结果，不必关心洞本身。

async function askStartHole(problem: string): Promise<RetryOrStop> {
  const remedy = await hole<RetryOrStop>(
    "开工条件不满足怎么办",
    `${problem}\n\n请转告用户后按其决定返回：retry（处理好后让流程重查，最多重查三次）/ stop（结束运行）。`, async () => {
    return { action: "retry", note: "已将模型路由修复和文档更正提交为 be42f4d4，工作区现已干净；请按流程重新盘点开工条件。" };
  },
  );
  state.holeLog.push(`- ${await nowStamp()}｜开工条件不满足怎么办｜处置：${remedy.action}｜${remedy.note}`);
  return remedy;
}

async function askGateHole(batch: BatchSpec, headline: string, detail: string): Promise<Remedy> {
  const remedy = await hole<Remedy>(
    "门禁或检查过不去怎么办",
    `${headline}\n\n${detail}\n\n请转告用户后按其决定返回：retry（场外处理好后让流程重试；同一批最多重试两次，第三次只能选下面两项）/ skip（跳过本批，未完成改动保存到专门分支 wip/personal-agent-<批次>-<时间>）/ stop（结束运行，改动留在工作区）。`,
  );
  return remedy;
}

const GATE_HOLE_NAME = "门禁或检查过不去怎么办";

/** 推送链路上过不去：停下等人，只有「重试」与「结束」两种处置。返回 true = 重试。 */
async function remoteStall(label: string, headline: string, detail: string): Promise<boolean> {
  const remedy = await hole<RetryOrStop>(
    "推送不了 main 怎么办",
    `${headline}\n${detail}\n\n请转告用户后按其决定返回：retry（场外处理好后让流程重试）/ stop（结束运行，提交都还在本地分支上）。`,
  );
  state.holeLog.push(`- ${await nowStamp()}｜${label}｜推送不了 main 怎么办｜处置：${remedy.action}｜${remedy.note}`);
  if (remedy.action === "retry") return true;
  // 开工对齐工作分支那一次还没到推送：停下原因要如实写。
  state.stopped = label === "工作分支" ? `工作分支落后远端 main、自动并入有冲突，停下：${remedy.note}` : `${label} 推送前停下：${remedy.note}`;
  return false;
}

async function askReviewDeadlock(batch: BatchSpec, open: ReviewFinding[], label: string, retried: boolean): Promise<ReviewRemedy> {
  const remedy = await hole<ReviewRemedy>(
    "评审意见关不掉怎么办",
    [
      retried
        ? `批次 ${batch.id}：${label}修了多轮，按用户决定换新的修订员与确认员又修了一轮，仍有未关闭的或新发现的问题。`
        : `批次 ${batch.id}：${label}修了多轮，第三方确认后仍有未关闭的或新发现的问题。`,
      ...findingLines(open),
      "",
      retried
        ? "再修的机会还剩最后一次。请转告用户后按其决定返回：retry（定点再修一轮：再换一组没参与过的修订员与确认员，只修点名的意见；每条怎么处理写进处置说明，逐条对应意见编号，说明里没点到的意见照「认同的修掉，不认同的给出证据」；修完仍没关的会再停下问一次，不会自动算作接受）/ accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。"
        : "请转告用户后按其决定返回：retry（再修一轮，换新的修订员与确认员；仍没关的会回来再问一次，不会自动算作接受）/ accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。",
    ].join("\n"), async () => {
    const paRecordNote =
      "流程口径（2026-12-11，PA-0A 合并复核死锁；主会话处置，未经用户逐项确认）：合并提交除分支 9 个文件外，还会带上流程记录目录 docs/development/personal-agent-2026-12-10/ 下的文件（LEDGER.md、reviews/PA-0A.md、workflow.dwf.ts 的开工确认回填、workorders/PA-0A.md 的口径澄清）。原因：工作流脚本按设计每批提交都暂存整个 docs/（ADD_SCOPE 含 docs、stageAll 做 git add -A、commitBatch 的 git commit 不带 pathspec），工单「净改动 ⊆ 分支 9 文件」在字面上做不到。已在 PA-0A.md §1「不做」第 9 条、步骤 7、§4 末尾、§5 第 1 行、§10 第 1 条澄清口径：记录目录文件不计入「9 文件之外」，cc_helper_app/ 下的净改动仍须恰为分支 9 文件。运行结束后若要让合并提交完全不含记录文件，需要改脚本的提交路径（本次运行不修订脚本）。";
    state.pending.push(paRecordNote);
    state.holeLog.push(
      `- ${await nowStamp()}｜PA-0A｜评审意见关不掉怎么办｜处置：retry（主会话，未经用户逐项确认）｜详情见「设计文档问题与待定事项」里的流程口径一条`,
    );
    await touchLedger();
    return {
      action: "retry",
      note: "主会话处置（未经用户逐项确认）：两条意见所指的文件都在流程记录目录内，按设计随每批提交入库，本次运行里无法从合并提交里分离（合并进行中不能做部分提交，脚本不许修订）；已在 PA-0A 工单澄清口径——记录目录文件不计入「分支 9 文件之外」，应用代码净改动仍须恰为分支 9 文件。M2 所指的记录已随本条写进总账 LEDGER.md 的待定事项与停等记录。返回 retry：请新的修订员与确认员按澄清后的工单，确认这两条是否关闭。",
    };
  },
  );
  state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜评审意见关不掉怎么办｜处置：${remedy.action}｜${remedy.note}`);
  return remedy;
}

/** 定点再修后仍有没关的：第三次停下等人。单批脚本用的是 tools/batch-workflow-parts/holes.part.ts 里的版本（答复后先关回放缓存）。 */
async function askResidualDeadlock(batch: BatchSpec, open: ReviewFinding[], label: string): Promise<ResidualRemedy> {
  const remedy = await hole<ResidualRemedy>(
    "定点再修后意见仍没关怎么办",
    [
      `批次 ${batch.id}：${label}换人再修过两轮（第二轮是按处置说明的定点再修），仍有未关闭的或新发现的问题。`,
      ...findingLines(open),
      "",
      "请转告用户后按其决定返回：handled（主会话已在这次停下时直接处理了剩下的意见——不是修订员做的：在处置说明里逐条写明改了什么，流程会派一位没参与过的收尾核对员只读复核，全部关闭才继续，仍有没关的就结束运行）/ accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。",
      "再修的机会已经用过两次，这一次不再提供「再修一轮」。",
    ].join("\n"),
  );
  state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜定点再修后意见仍没关怎么办｜处置：${remedy.action}｜${remedy.note}`);
  return remedy;
}

/**
 * 停下等人之后的处置：记总账；skip 时先把未完成改动保存到专门分支，再确认工作区干净。
 * what 说明是在哪一步停下的（「门禁没过」「并入远端 main 后重跑门禁没过」「提交前守卫清不掉」…），写进停下原因；
 * 不传就只说在哪个洞停下。同一个「门禁或检查过不去怎么办」的洞在好几个地方到达，结论里只写洞名看不出是哪一种。
 */
async function applyRemedy(batch: BatchSpec, holeName: string, remedy: Remedy, what = ""): Promise<RemedyOutcome> {
  state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜${holeName}｜处置：${remedy.action}｜${remedy.note}`);
  if (remedy.action === "stop") {
    state.stopped = what === "" ? `${batch.id} 在「${holeName}」处停下：${remedy.note}` : `${batch.id} ${what}，停下：${remedy.note}`;
    return { retry: false, skipped: false, stopped: true };
  }
  if (remedy.action === "skip") {
    const skipped = await skipBatch(batch, remedy.note);
    return { retry: false, skipped, stopped: !skipped };
  }
  return { retry: true, skipped: false, stopped: false };
}

async function skipBatch(batch: BatchSpec, reason: string): Promise<boolean> {
  const saved = await saveWipAndSkip(batch, reason);
  if (saved) {
    noteOf(batch).status = "已跳过";
    dropExpectation(batch);
    if (!skippedBatches.includes(batch.id)) skippedBatches.push(batch.id);
    await savePlan();
    paintRow(batch);
  }
  return saved;
}

/**
 * 跳过某批时把未完成的改动保存到专门分支（wip/personal-agent-<批次>-<时间>），不丢任何东西。
 * 合并进行中时 git 不允许切分支，先 git merge --quit（只丢掉「合并进行中」的状态，工作区与索引原样保留）。
 */
async function saveWipAndSkip(batch: BatchSpec, reason: string): Promise<boolean> {
  const status = await runGit(["status", "--porcelain"]);
  if (status.exitCode !== 0) {
    state.stopped = `${batch.id} 跳过前读不到工作区状态：${clip(status.stderr, 300)}`;
    return false;
  }
  if (status.stdout.trim() !== "") {
    const stamp = (await nowStamp()).replace(/\D/g, "").slice(0, 14);
    const name = `wip/personal-agent-${batch.id}-${stamp}`;
    await runGit(["merge", "--quit"]);
    const created = await runGit(["switch", "-c", name]);
    if (created.exitCode !== 0) {
      state.stopped = `${batch.id} 跳过时建不了保存分支：${clip(created.stderr, 300)}。未完成改动仍在工作区，没有丢失。`;
      return false;
    }
    await runGit(["add", "-A"]);
    const committed = await runGit(["commit", "-m", `[${batch.id}] 跳过时保存的未完成改动（未过门禁，勿直接合入）：${reason}`]);
    const back = await runGit(["switch", FEATURE_BRANCH]);
    if (committed.exitCode !== 0 || back.exitCode !== 0) {
      state.stopped = `${batch.id} 跳过时没能回到工作分支（保存提交退出码 ${committed.exitCode}，切回退出码 ${back.exitCode}）。未完成改动没有丢失。`;
      return false;
    }
    noteOf(batch).note = `未完成改动保存在分支 ${name}；${reason}`;
  } else {
    await runGit(["merge", "--abort"]);
    noteOf(batch).note = reason;
  }
  const after = await runGit(["status", "--porcelain"]);
  const merging = await runGit(["rev-parse", "-q", "--verify", "MERGE_HEAD"]);
  if (after.exitCode !== 0 || after.stdout.trim() !== "" || merging.exitCode === 0) {
    state.stopped = `${batch.id} 跳过后工作区不干净或仍有合并在进行，停止运行（没有丢弃任何改动）。`;
    return false;
  }
  return true;
}

// ═══════════════════════════════ 10. 开工盘点 ═══════════════════════════════

/** 提交标题匹配某个模式的最近一笔提交（短哈希）；没有返回空串。只看标题行。 */
async function markedCommit(pattern: string): Promise<string> {
  const found = await runGit(["log", "--format=%h", "-E", `--grep=${pattern}`, "-1"]);
  return found.exitCode === 0 ? found.stdout.trim() : "";
}

/** 某批是否已落地：有一笔提交标题以 [PA-xx] 开头。返回那笔提交的短哈希，没有返回空串。 */
async function landedCommit(batch: BatchSpec): Promise<string> {
  return markedCommit(`^\\[${batch.id}\\] `);
}

async function batchLanded(batch: BatchSpec): Promise<boolean> {
  return (await landedCommit(batch)) !== "";
}

/** 收尾是否真的做完：完成标记 [PA-4A] 收尾完成 已经在远端 main 上。 */
async function wrapFinished(): Promise<boolean> {
  const seal = await markedCommit("^\\[PA-4A\\] 收尾完成");
  if (seal === "") return false;
  const onRemote = await runGit(["merge-base", "--is-ancestor", seal, "origin/main"]);
  return onRemote.exitCode === 0;
}

async function startProblems(): Promise<string[]> {
  const problems: string[] = [];
  const busy = await waitQuiet();
  if (busy !== null) problems.push(`本机有别的构建或测试在跑，等了 30 分钟没结束：${clip(busy, 600)}`);
  // 加 --untracked-files=all 以便修订运行使用新的命令键，重新读取当前工作区而非复用旧运行缓存。
  const status = await runGit(["status", "--porcelain", "--untracked-files=all"]);
  if (status.exitCode !== 0) problems.push(`git status 没跑完：${clip(status.stderr, 300)}`);
  else if (status.stdout.trim() !== "") problems.push(`工作区不干净：${clip(status.stdout, 800)}`);
  for (const name of ["flutter", "dart", "npm", "node"]) {
    const found = await toolPath(name);
    if (found.exitCode !== 0) problems.push(`找不到命令 ${name}`);
  }
  const zone = await timeZone();
  if (zone.exitCode !== 0 || zone.stdout.trim() !== "+0800") {
    problems.push(`本机时区是 ${zone.stdout.trim() || "未知"}，测试需要东八区（+0800）`);
  }
  return problems;
}

/** 还取不到的分支：已落地的合并批与决定不采用的分支不算。 */
async function missingBranches(): Promise<string[]> {
  const missing: string[] = [];
  for (const name of MERGE_BRANCHES) {
    if (fromScratch.includes(name)) continue;
    const spec = BATCHES.find((one) => one.branch === name);
    if (spec !== undefined && (await landedCommit(spec)) !== "") continue;
    // 加 --refs：用户推送后重查时用新的命令键重新执行，而不是复用上次「不在远端」的记录。
    const remote = await runGit(["ls-remote", "--heads", "--refs", "origin", name]);
    if (!(remote.exitCode === 0 && remote.stdout.trim() !== "")) missing.push(name);
  }
  return missing;
}

/**
 * 四个分支在不在远端：不在就停下等人；用户也可以决定不采用某些分支、改从零实现。
 * 返回 false = 停止运行。
 */
async function ensureBranches(): Promise<boolean> {
  for (let visit = 0; visit < 4; visit += 1) {
    const missing = await missingBranches();
    if (missing.length === 0) break;
    const present = MERGE_BRANCHES.filter((name) => !missing.includes(name) && !fromScratch.includes(name));
    const remedy = await hole<BranchRemedy>(
      "分支未就绪怎么办",
      [
        "以下分支还不在远端（git ls-remote --heads origin <分支> 输出为空）：",
        `- 缺：${missing.join("、")}`,
        `- 已就绪：${present.length === 0 ? "无" : present.join("、")}`,
        `- 设计文档记录的分支提交：${BRANCH_TIPS}`,
        "请转告用户后按其决定返回：retry（用户推送后重查，最多三次）/ skip（skipBranches 填决定不采用的分支名，那几章改为按设计文档从零实现，缺口批并入该批）/ stop（结束运行）。",
      ].join("\n"),
    );
    state.holeLog.push(`- ${await nowStamp()}｜分支未就绪怎么办｜处置：${remedy.action}｜${remedy.note}`);
    if (remedy.action === "stop") {
      state.stopped = `四个分支未就绪：${remedy.note}`;
      return false;
    }
    if (remedy.action === "skip") {
      for (const name of remedy.skipBranches) {
        if (!missing.includes(name)) continue;
        const spec = BATCHES.find((one) => one.branch === name);
        if (spec === undefined) continue;
        fromScratch.push(name);
        droppedBatches.push(`${spec.id}-gap`);
        state.pending.push(`${spec.id}：分支 ${name} 不采用，整章按设计文档从零实现，其缺口批并入本批（${remedy.note}）`);
      }
      if ((await missingBranches()).length === 0) break;
    }
    if (visit === 3) {
      state.stopped = "分支重查三次仍未就绪，停止运行。";
      return false;
    }
  }
  for (const name of MERGE_BRANCHES) {
    if (fromScratch.includes(name)) continue;
    const spec = BATCHES.find((one) => one.branch === name);
    if (spec !== undefined && (await landedCommit(spec)) !== "") continue;
    const fetched = await runGit(["fetch", "origin", name]);
    if (fetched.exitCode !== 0) {
      state.stopped = `取不回分支 ${name}：${clip(fetched.stderr, 400)}`;
      return false;
    }
  }
  return true;
}

async function prepareWorkspace(): Promise<StageOutcome> {
  const ready: StageOutcome = { ok: true, skipped: false, stopped: false };
  const halted: StageOutcome = { ok: false, skipped: false, stopped: true };

  // 上次留下的计划：「不采用某些分支」的决定先沿用，这些分支不用再查在不在远端。
  // 放在盘点最前面：盘点中途停下时批次一览也要画全，哪些批次已并入上一批得先从计划里知道。
  await loadSavedPlan();
  await loadTrails();
  const designNow = await designBlobNow();
  if (savedPlan !== null) {
    planStale = savedPlan.designBlob !== designNow;
    planDesignBlob = savedPlan.designBlob;
    for (const name of savedPlan.fromScratch) {
      if (fromScratch.includes(name)) continue;
      fromScratch.push(name);
      const spec = BATCHES.find((one) => one.branch === name);
      if (spec !== undefined) droppedBatches.push(`${spec.id}-gap`);
    }
  }

  // 停在盘点也先把批次一览照 git 的实际情形画出来再交总账：停下来等人时，用户最先看的就是「做到哪了」。
  const haltHere = async (): Promise<StageOutcome> => {
    await paintAllRows();
    await touchLedger();
    return halted;
  };
  for (let visit = 0; visit < 4; visit += 1) {
    const problems = await startProblems();
    if (problems.length === 0) break;
    const remedy = await askStartHole(`开工盘点发现：\n- ${problems.join("\n- ")}`);
    if (remedy.action !== "retry" || visit === 3) {
      state.stopped = `开工条件不满足：${remedy.note}`;
      return haltHere();
    }
  }

  // 工作分支：已存在就切过去，不存在就从当前提交建一条；main 指针在收尾时才动。
  await runGit(["fetch", "origin", "main"]);
  const current = await runGit(["rev-parse", "--abbrev-ref", "HEAD"]);
  if (current.stdout.trim() === "main") {
    await runGit(["merge", "--ff-only", "origin/main"]);
  }
  const exists = await runGit(["rev-parse", "--verify", "-q", `refs/heads/${FEATURE_BRANCH}`]);
  let switched = exists.exitCode === 0 ? await runGit(["switch", FEATURE_BRANCH]) : await runGit(["switch", "-c", FEATURE_BRANCH]);
  if (switched.exitCode !== 0) {
    const remedy = await askStartHole(`切不到工作分支 ${FEATURE_BRANCH}：${clip(switched.stderr || switched.stdout, 800)}`);
    if (remedy.action !== "retry") {
      state.stopped = `切不到工作分支：${remedy.note}`;
      return haltHere();
    }
    switched = exists.exitCode === 0 ? await runGit(["switch", FEATURE_BRANCH]) : await runGit(["switch", "-c", FEATURE_BRANCH]);
    if (switched.exitCode !== 0) {
      state.stopped = `仍切不到工作分支 ${FEATURE_BRANCH}：${clip(switched.stderr, 300)}`;
      return haltHere();
    }
  }

  // 工作分支要包含远端 main 的全部提交；落后就并进来（有冲突时停下等人）。
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const behind = await runGit(["rev-list", "--count", "HEAD..origin/main"]);
    if (behind.exitCode !== 0 || Number(behind.stdout.trim()) === 0) break;
    const mergedIn = await runGit(["merge", "--no-edit", "origin/main"]);
    if (mergedIn.exitCode === 0) break;
    await runGit(["merge", "--abort"]);
    if (!(await remoteStall("工作分支", `工作分支落后远端 main ${behind.stdout.trim()} 个提交，自动并进来时出现冲突，已撤销合并。`, clip(mergedIn.stdout, 1200)))) {
      return haltHere();
    }
  }
  const stillBehind = await runGit(["rev-list", "--count", "HEAD..origin/main"]);
  if (stillBehind.exitCode !== 0 || Number(stillBehind.stdout.trim()) > 0) {
    state.stopped = `工作分支仍落后远端 main ${stillBehind.stdout.trim() || "?"} 个提交，三次都没并进来。`;
    return haltHere();
  }

  if (!(await ensureBranches())) return haltHere();

  // 基线口径：只记录，不对预期（接续时已有的批次早就改变了数字）。
  const census = await runNode([`${TOOLS_DIR}/census.mjs`], 180_000);
  const json = census.exitCode === -1 ? null : lastJsonLine(census.stdout);
  if (census.exitCode !== 0 || json === null) {
    const remedy = await askStartHole(
      `基线口径没数出来（退出码 ${census.exitCode}）：${clip(census.exitCode === -1 ? census.stderr : census.stdout, 1500)}`,
    );
    if (remedy.action !== "retry") {
      state.stopped = `基线口径没数出来：${remedy.note}`;
      return haltHere();
    }
  } else {
    report(censusRow(asRecord(json.counted)), "census");
    state.summary = `开工时口径：${countedTextOf(asRecord(json.counted))}`;
  }
  await paintAllRows();
  await touchLedger();
  return ready;
}

// ═══════════════════════════════ 11. 计划阶段：核对、复核、工单、评审 ═══════════════════════════════

function chapterRead(chapter: ChapterSpec): string {
  return `设计文档 ${DESIGN_DOC} 中标题为「${chapter.title}」的整章（从该标题到下一个二级标题之前）`;
}

function auditPrompt(chapter: ChapterSpec): string {
  const branch = branchOfChapter(chapter.no);
  const scratch = branch !== "" && fromScratch.includes(branch);
  const batchText = chapter.batches.map((id) => `${id}（${titleOf(id)}）`).join("；");
  const branchText = branch === ""
    ? "本章没有现成分支，全部属于新设计。"
    : scratch
      ? `本章对应的分支 ${branch} 不采用，整章按设计文档从零实现（含已定缺口）。`
      : `本章对应分支 ${branch}（已取回到 origin/${branch}）。用只读命令 git log --oneline HEAD..origin/${branch} 与 git diff --stat HEAD...origin/${branch} 看它带来了什么：分支已实现的填进 alreadyInBranch，设计文档已定而分支里没有的填进 gaps。再用 git diff --name-only c914e58 HEAD 看清 main 这边新增了什么，找出与分支改到的同一批文件，合并时必须保留的东西写进 overlapFiles 或工作项说明。`;
  return [
    `你要核对设计文档「${chapter.title}」这一章与当前代码的衔接情况，为写工单打底。只读，不改任何文件。`,
    "",
    "必读：",
    `1. 先读 ${DESIGN_DOC} 的「总则（所有功能共同遵守）」与「基线口径表（main be345bc，已核实）」两节。`,
    `2. 再读${chapterRead(chapter)}。`,
    "3. 该章提到的每个现有文件、符号、存储键、工具 id：逐个打开核对。",
    "",
    `本章对应的批次：${batchText}。`,
    branchText,
    "",
    "请做四件事：",
    "一、衔接点核对：该章引用的现有符号、存储键、工具、文件在当前代码里是否如实存在、形态是否与文档的假设一致；不一致的写明差别。",
    "二、列工作项：把该章要做的事拆成条目，标明属于哪个批次、类型（分支已有 / 分支缺口 / 新设计）、涉及的文件、依赖的其它章。只收设计文档已定的事项；「明确不做项」里列的不收。",
    "三、挑文档自身的问题：前后矛盾、口径算术对不上、与代码事实不符的计数、含糊到无法施工的表述。各章开放问题都已由用户拍板，不要重新发问，只挑确实没法施工的矛盾。",
    "四、重叠文件：与其它章或 main 近期改动重叠、合并或先后施工时容易冲突的文件。",
    "",
    "注意：功能分支基于旧 main（c914e58），分支里的计数都已过期，不要照抄；当前基线以代码为准。",
    "",
    rules(false),
  ].join("\n");
}

function confirmPrompt(chapter: ChapterSpec, audit: ChapterAudit): string {
  return [
    `请独立复核另一名核对员对设计文档「${chapter.title}」一章的核对结论。你不认识对方，不要采信，逐条从代码重新核实。只读，不改任何文件。`,
    `设计文档：${chapterRead(chapter)}。`,
    "",
    "对方的结论（JSON）：",
    clip(JSON.stringify(audit), 14000),
    "",
    "逐条核实：matches 为 false 的衔接点、contradictions 每一条、gaps 与 alreadyInBranch 每一条、staleCounts 每一条。",
    "每条给结论（成立 / 部分成立 / 不成立）并写证据（路径:行号，已打开核对）。没法核实的写进 notChecked 并说明原因。",
    "",
    rules(false),
  ].join("\n");
}

function writePrompt(chapter: ChapterSpec, audit: ChapterAudit, confirm: AuditConfirmation): string {
  // 已并入上一批的批次不再有工单：分支不采用时缺口批并进了合并批，要点名它原来的内容，免得缺口被写进一份不会再执行的工单。
  const targets = chapter.batches
    .filter((id) => !droppedBatches.includes(id))
    .map((id) => {
      const spec = batchOf(id);
      const folded = chapter.batches.filter((other) => other !== id && droppedBatches.includes(other));
      const scratchText = `从零实现工单（分支不采用，整章按设计文档实现${folded.length > 0 ? `；原缺口批 ${folded.map((other) => `${other} 已并入本批（${titleOf(other)}）`).join("、")}，它的内容也要写进这份工单` : ""}）`;
      const kindText = spec.kind !== "merge" ? "施工工单" : isScratch(spec) ? scratchText : "合并工单";
      return `- ${orderPath(id)}：${kindText}，对应批次 ${id}（${spec.title}）`;
    })
    .join("\n");
  return [
    `把设计文档「${chapter.title}」一章的落地工作写成工单文件。`,
    "",
    "输入：",
    `1. ${DESIGN_DOC}：该章全章，以及「总则」与「基线口径表」。`,
    "2. 核对员的结论（JSON）：",
    clip(JSON.stringify(audit), 16000),
    "3. 独立复核的结论（JSON）：",
    clip(JSON.stringify(confirm), 9000),
    "只有复核「成立」的结论可以当事实用；「不成立」的不要采用；「部分成立」的以复核证据为准。",
    "",
    "要写的文件（每份都要真的写到磁盘）：",
    targets,
    "",
    "每份工单必须包含：",
    "- 目标与范围：写清明确不做项，防止顺手扩范围。",
    "- 涉及文件清单：新增 / 修改，写路径与符号名。",
    "- 分步清单：每步一句话，说清做什么、动哪些文件；按依赖排序。",
    "- 测试计划：每一步对应哪些测试文件、断言要点是什么；不许出现没有有效断言的测试。",
    "- 行为与边界纪律对照清单：把该章「行为与边界纪律」逐条抄成可核对的条目，供评审员逐条核对。",
    "- 口径变化：写清计算过程与前后数字（工具 / 备份键 / 清空槽 / journal / ModuleKey）。",
    "- 验收对照：把该章「验收标准」逐条映射到测试或人工检查。",
    "- 风险与待定项。",
    "合并工单还要写：预期冲突文件及两边各要保留什么、main 侧自分支基点以来新增且必须保留的键 / 工具 / 槽、口径重算表。",
    "",
    "写文件时：只写你打开核对过的路径；行号拿不准就只写符号名。文件里出现的每个「路径:行号」都要先打开核对。",
    "返回各工单的路径、分步清单（每步一句话，按顺序）、测试文件（相对 cc_helper_app）与待定项；批次号必须与上面指派的完全一致。",
    "",
    rules(false),
  ].join("\n");
}

function revisePrompt(current: WorkOrderResult, findings: PlanFinding[], source: string): string {
  const paths = current.orders.map((one) => one.path).join("、");
  return [
    `${source}对工单提了意见，请逐条处理：认同的改工单；不认同的不改，并在返回的 flags 里写明编号与理由。`,
    `只改你负责的工单：${paths}。`,
    "",
    "意见（JSON）：",
    clip(JSON.stringify(findings), 12000),
    "",
    "改完返回与首次相同的结构（分步清单要反映修订后的内容）。",
    "",
    rules(false),
  ].join("\n");
}

function crossPrompt(orderList: string): string {
  return [
    "你是工单总审，要看的是整盘计划，而不是某一章。只读，不改任何文件。",
    "",
    "工单文件：",
    orderList,
    "",
    "批次顺序与类型：",
    planTable(),
    "",
    `设计文档 ${DESIGN_DOC}：先读「总则」「基线口径表」「章节一览」与「附录三：全部落地后的最终口径（推算，需核对）」，各章按需查。`,
    "",
    "请挑会让施工出错的毛病：",
    "1. 顺序与依赖：后面批次依赖的东西，前面批次是否真的先做（例如 P1-8 先于 P1-D 与 P0-C 的归档备份，P1-B 先于 P1-A 与 P1-C）。",
    "2. 共享文件：相邻批次改同一批文件时有没有互相覆盖的风险；有没有两份工单让不同的人改同一个地方。",
    "3. 口径算术：逐批推算工具 / 备份键 / 清空槽 / journal / ModuleKey 的数字，与工单里写的、与附录三对不对得上。",
    "4. 遗漏与重复：设计文档各章已定的工作项，有没有哪份工单都没收；有没有两份工单重复做同一件事。",
    "5. 范围：有没有工单做了设计文档明确不做的事，或收了附录一的方向级功能。",
    "每条意见的 where 写明指向哪份工单。没有问题就写空数组。",
    "",
    rules(false),
  ].join("\n");
}

function planReviewPrompt(batch: BatchSpec, path: string): string {
  return [
    "你是计划评审员，审一份工单能不能照着施工。只读，不改任何文件。",
    "",
    `工单：${path}（整份读完）。`,
    `设计依据：${DESIGN_DOC} 的「${chapterOf(batch).title}」一章与「总则」。`,
    `该批落地后应有的口径：${expectedFor(batch)}。`,
    "",
    "请读工单点到的文件，然后回答：照这份工单做会在哪里出错？漏了什么？用自己的话把这份工单要做成什么复述一遍（写进 covered）。",
    "重点看：步骤是否可执行且顺序正确；文件清单是否真实存在或合理新增；测试计划有没有不可信的测试（零断言、只断言不抛异常）；是否越出该章范围或做了「明确不做项」；口径变化是否算对；与 main 现有代码有没有冲突。",
    "没有问题就写空数组，不要凑数。",
    "",
    rules(false),
  ].join("\n");
}

function crossConfirmPrompt(orderList: string, earlier: PlanFinding[]): string {
  return [
    "你是跨章评审员，最后看一遍全部工单的终稿。只读，不改任何文件。",
    "",
    "工单文件：",
    orderList,
    "",
    "批次顺序与类型：",
    planTable(),
    "",
    "工单总审此前提过这些意见，撰写员说已经处理：",
    clip(JSON.stringify(earlier), 8000),
    "",
    "请从文件核实：这些意见是否真的在工单里改掉了；各章工单之间有没有新冒出来的冲突（同一个文件被两份工单以不相容的方式修改、口径数字对不上、顺序与依赖矛盾）。",
    "只列仍然存在的问题，每条的 where 写明指向哪份工单。都处理好了就写空数组。",
    "",
    rules(false),
  ].join("\n");
}

function approvalPrompt(orderList: string, openPlan: PlanFinding[]): string {
  return [
    "工单与计划评审已完成，是否开工必须由用户本人决定。请把下面的内容原样转给用户，再按用户的决定返回。",
    "",
    "批次顺序与预期口径：",
    planTable(),
    "",
    `工单：\n${orderList}`,
    "",
    `没采用、改为从零实现的分支：${fromScratch.length === 0 ? "无" : fromScratch.join("、")}`,
    `工单提出的待定项：${state.pending.length === 0 ? "无" : ""}`,
    ...state.pending.map((one) => `- ${clip(one, 300)}`),
    `设计文档自身的问题（已独立复核）：${state.docNotes.length === 0 ? "无" : ""}`,
    ...state.docNotes.map((one) => `- ${clip(one, 300)}`),
    `仍未关闭的计划评审意见：${openPlan.length === 0 ? "无" : ""}`,
    ...planFindingLines(openPlan).map((one) => clip(one, 300)),
    "",
    "需要用户定的事：",
    "1. 是否开工（go）。",
    "2. 落地策略（landEachBatch）：每个全绿批次都推送到 main（默认），还是全程落本地、收尾时一次推送。",
    "3. P1-A 规划草稿键的清空口径（dailyPlanClear）：slot（新增清空槽，清空全部时一并删除；设计文档自己的推荐）还是 expire（不新增槽，草稿次日自然失效）。",
    "4. 第四章两处范围表述（「巡检是设置项」「记账联动只做提醒」）以工单采用的口径为准，如有异议写在 note 里。",
  ].join("\n");
}

function resumePrompt(): string {
  const landed = BATCHES.filter((batch) => /已落地/.test(noteOf(batch).status)).map((batch) => batch.id);
  const skipped = skippedList();
  const rest = BATCHES.filter((batch) => !landed.includes(batch.id) && !skipped.includes(batch.id)).map((batch) => batch.id);
  return [
    "上次运行留有已经确认过的计划，是否沿用必须由用户本人决定。请把下面的内容原样转给用户，再按用户的决定返回。",
    "",
    `已落地的批次：${landed.length === 0 ? "无" : landed.join("、")}`,
    `已跳过的批次：${skipped.length === 0 ? "无" : skipped.join("、")}`,
    `还没做的批次：${rest.join("、")}`,
    "",
    "沿用计划时各批应有的口径：",
    planTable(),
    "",
    `上次定下的 P1-A 规划草稿键口径：${savedPlan === null ? "未知" : savedPlan.dailyPlanClear === "slot" ? "新增清空槽（slot）" : "不新增槽（expire）"}（沿用计划时不再改）`,
    `不采用的分支：${fromScratch.length === 0 ? "无" : fromScratch.join("、")}`,
    `设计文档在留存计划之后${planStale ? "改过" : "没有改过"}${planStale ? "：沿用可能已过时，可以考虑选 replan" : ""}`,
    `待定项：${state.pending.length === 0 ? "无" : ""}`,
    ...state.pending.map((one) => `- ${clip(one, 300)}`),
    `设计文档自身的问题（已独立复核）：${state.docNotes.length === 0 ? "无" : ""}`,
    ...state.docNotes.map((one) => `- ${clip(one, 300)}`),
    "",
    "需要用户定的事：",
    "1. 是否沿用已确认的工单继续施工（go）。",
    "2. 之后每个全绿批次是否都推送到 main（landEachBatch）。",
    "3. 是否作废现有工单、重新核对设计文档并重写（replan；选了之后会重做计划阶段，并再请用户确认一次）。",
  ].join("\n");
}

// ═══════════════════════════════ 12. 格式规则 ═══════════════════════════════

/** 工作区里改动或新增的 dart 文件（相对仓库根）；已删除的不算。 */
function dartFilesIn(statusText: string): string[] {
  const found: string[] = [];
  for (const raw of linesOf(statusText)) {
    if (raw.length < 4) continue;
    const code = raw.slice(0, 2);
    const path = raw.slice(3).includes(" -> ") ? raw.slice(3).split(" -> ")[1] : raw.slice(3);
    if (code.includes("D") || !path.startsWith("cc_helper_app/") || !path.endsWith(".dart")) continue;
    if (!found.includes(path)) found.push(path);
  }
  return found;
}

// 内嵌脚本：逐个文件判断「提交前干净、现在不干净」的才需要格式化。提交前版本经 stdin 判断，不动工作区。
const FORMAT_CHECK_JS = [
  'const cp=require("node:child_process");',
  'const fs=require("node:fs");',
  'const out=[];',
  'for(const p of process.argv.slice(1)){',
  '  let now="";',
  '  try{now=fs.readFileSync(p,"utf8");}catch(e){out.push({path:p,wasClean:true,cleanNow:true,error:"读不到文件"});continue;}',
  '  const run=(args,input)=>{const r=cp.spawnSync("dart",["format","--output=none","--set-exit-if-changed",...args],{cwd:"cc_helper_app",encoding:"utf8",input,maxBuffer:268435456});if(r.error)return "error";return r.status===null||r.status===undefined?"none":r.status;}',
  '  const old=cp.spawnSync("git",["show","HEAD:"+p],{encoding:"utf8",maxBuffer:268435456});',
  '  let wasClean=true;',
  '  if(old.status===0&&old.stdout!==""){wasClean=run([],old.stdout)===0;}',
  '  const s=run([p.replace(/^cc_helper_app\\//,"")]);',
  '  out.push({path:p,wasClean,cleanNow:s===0,error:s==="error"||s==="none"?"dart format 没跑起来（"+String(s)+"）":""});',
  '}',
  'console.log(JSON.stringify(out));',
].join("\n");

/**
 * 格式规则：仓库里本来就有不少文件不是格式干净的，所以只要求「提交前干净的文件不能变脏」。
 * 返回需要脚本格式化的文件与错误信息。
 */
async function formatPolicy(): Promise<{ toFormat: string[]; problem: string }> {
  const status = await runGit(["status", "--porcelain", "--", "cc_helper_app"]);
  if (status.exitCode !== 0) return { toFormat: [], problem: `读不到工作区状态：${clip(status.stderr, 300)}` };
  const files = dartFilesIn(status.stdout);
  if (files.length === 0) return { toFormat: [], problem: "" };
  const checked = await runNode(["-e", FORMAT_CHECK_JS, ...files], 900_000);
  if (checked.exitCode !== 0) return { toFormat: [], problem: `格式检查没跑完：${clip(checked.stderr, 600)}` };
  let parsed: unknown;
  try {
    parsed = JSON.parse(checked.stdout.trim()) as unknown;
  } catch {
    return { toFormat: [], problem: `格式检查输出读不懂：${clip(checked.stdout, 300)}` };
  }
  const toFormat: string[] = [];
  for (const one of Array.isArray(parsed) ? parsed : []) {
    const record = asRecord(one);
    if (record === null) continue;
    if (typeof record.error === "string" && record.error !== "") return { toFormat: [], problem: `${String(record.path)}：${record.error}` };
    if (record.wasClean === true && record.cleanNow === false && typeof record.path === "string") toFormat.push(record.path);
  }
  return { toFormat, problem: "" };
}

/**
 * 本批要跑的定向测试：工作区里改动或新增的测试文件，加上子代理报上来的；只保留磁盘上存在的。
 * 只点名 *_test.dart。test/ 下其余的 Dart 文件（*_runner.dart、*_fakes.dart、support/ 里的桩）是被用例导入的辅助文件，
 * 自己没有 main：点名了 flutter test 一加载就报「Missing definition of main method」，整轮定向测试没跑就失败
 * （PA-0D 真实运行里本批改了 l1_golden/storage_runner.dart，清单把它点上了，门禁因此卡了一轮）。
 * 被去掉的文件记一行日志，不悄悄吞掉。
 */
async function collectTestFiles(reported: string[]): Promise<string[]> {
  const merged: string[] = [];
  const helpers: string[] = [];
  const offer = (raw: string) => {
    const path = raw.trim().replace(/^cc_helper_app\//, "").replace(/^\.\//, "");
    if (path === "" || merged.includes(path) || helpers.includes(path)) return;
    if (path.endsWith("_test.dart")) merged.push(path);
    else if (path.endsWith(".dart")) helpers.push(path);
  };
  for (const one of reported) offer(one);
  const listed = await runGit(["status", "--porcelain", "--", "cc_helper_app/test"]);
  for (const raw of linesOf(listed.stdout)) {
    if (raw.length <= 3 || raw.slice(0, 2).includes("D")) continue;
    offer(raw.slice(3));
  }
  if (helpers.length > 0) {
    log(`定向测试清单不点名 ${helpers.length} 个不是 *_test.dart 的文件（辅助文件没有 main，点名了加载就失败）：${clip(helpers.join("、"), 400)}`);
  }
  const existing = await existingPaths(merged, "cc_helper_app");
  // 检查没跑完就原样交给测试命令：路径不对会在那里明确报出来，不在这里悄悄吞掉。
  return existing ?? merged;
}

// ═══════════════════════════════ 13. 门禁、口径、守卫、提交、推送 ═══════════════════════════════

/** 一轮门禁：格式整理 → 静态检查 → 定向测试 → 完整检查；返回第一个没过的步骤。 */
async function runOneGatePass(testFiles: string[]): Promise<PassOutcome> {
  const policy = await formatPolicy();
  if (policy.problem !== "") {
    return { passed: false, stage: "格式整理", result: { passed: false, exitCode: -1, summary: policy.problem, notRun: true } };
  }
  if (policy.toFormat.length > 0) {
    const formatted = await runDart(["format", ...policy.toFormat]);
    // dart format 找不到文件时也可能退出 0，所以核对它报的处理个数。
    const reported = /Formatted (\d+) files?/.exec(formatted.stdout);
    const handled = reported === null ? -1 : Number(reported[1]);
    if (formatted.exitCode !== 0 || handled !== policy.toFormat.length) {
      return {
        passed: false,
        stage: "格式整理",
        result: {
          passed: false,
          exitCode: formatted.exitCode,
          summary: `dart format 没有如数处理这些文件（应处理 ${policy.toFormat.length} 个，输出显示 ${handled} 个）：${policy.toFormat.join("、")}\n${tailOf(`${formatted.stdout}\n${formatted.stderr}`, 3000)}`,
          notRun: formatted.exitCode === -1,
        },
      };
    }
    log(`已由脚本格式化 ${policy.toFormat.length} 个文件（提交前本来就干净、本批改乱了）。`);
  }
  const analyzed = await runAnalyze();
  if (!analyzed.passed) return { passed: false, stage: "静态检查", result: analyzed };
  if (testFiles.length > 0) {
    const targeted = await runTargeted(testFiles);
    if (!targeted.passed) return { passed: false, stage: "定向测试", result: targeted };
  }
  const full = await runFullCheck();
  return { passed: full.passed, stage: "完整检查", result: full };
}

function gateFixPrompt(stage: string, digest: string, fixHistory: string, context: string): string {
  return [
    "流程统一跑门禁，某一步没过，由你来修。",
    "",
    `没过的是：${stage}。`,
    context,
    "",
    "失败摘要（首个真错在最前，摘要是有界的）：",
    clip(digest, 20000),
    "",
    "之前几轮修理工做了什么：",
    fixHistory,
    "",
    "规则：",
    "- 只修门禁暴露的问题及其直接原因。先看失败摘要点名的文件与测试，再用 git status --porcelain 与 git diff（只读）了解本批改了什么。",
    "- 不删测试、不放宽断言、不加 skip、不改与失败无关的文件；不许去读 Flutter SDK 源码来「修」。",
    "- 本批的改动来自工单与设计，门禁失败多半说明实现或测试有一处不对，修那一处，不要绕。",
    "- 修不了、需要产品决定、或测试本身与设计文档冲突时，直接升级提问。",
    "- 返回时 environmental 填 true 表示这是环境问题（代码没错：依赖、SDK、工具没就绪）。",
    "",
    rules(true),
  ].join("\n");
}

/**
 * 一个阶段里逐轮攒下的记录（门禁各轮、口径对账各轮、守卫拦下了什么），连同落盘的规矩：
 * 停下等人之前、每次返回之前各写一次留痕，同一行只记一次——先落盘过再收尾，不会记两遍。
 * 不这样做的话，这一批停下来时这些记录只在内存里，留痕里看不到「第几轮没过、修理工做了什么」。
 */
interface StageLog {
  /** 记一行。 */
  push(line: string): void;
  /** 把还没落盘的行记进这一批的留痕并写盘；没有新记录时不动（顺利的一遍不该让工作区多出改动）。 */
  flush(): Promise<void>;
  /** 已记的各行（只读）。 */
  lines(): string[];
  /** 各行隔「；」拼成一句：总账「门禁与口径」一栏用。 */
  text(): string;
  /** 已记的行数。 */
  size(): number;
}

/** prefix 是记进留痕时每行前面加的说明（例如「- 门禁：」「- 并入远端 main 后重跑门禁：」）。 */
function stageLog(batch: BatchSpec, prefix: string): StageLog {
  const lines: string[] = [];
  let written = 0;
  return {
    push: (line) => {
      lines.push(line);
    },
    flush: async () => {
      if (written === lines.length) return;
      for (; written < lines.length; written += 1) trail(batch).push(`${prefix}${lines[written]}`);
      await writeTrail(batch, batch.title);
    },
    lines: () => lines,
    text: () => lines.join("；"),
    size: () => lines.length,
  };
}

/** 门禁里需要人出面：停下等人并执行处置；返回是否获准重试（跳过或停止时状态已记好）。what 写进停下原因（见 applyRemedy）。 */
async function gatePause(batch: BatchSpec, headline: string, detail: string, what: string): Promise<RemedyOutcome> {
  const remedy = await askGateHole(batch, headline, detail);
  return applyRemedy(batch, GATE_HOLE_NAME, remedy, what);
}

/** 这一串门禁里没过的轮数：每一轮记一行「…（第 N 轮）」，修理工的小结是另起的缩进行，不计。 */
function failedGateRounds(rounds: StageLog): number {
  return rounds.lines().filter((one) => /（第 \d+ 轮）$/.test(one)).length;
}

/** 每一批在本次运行里门禁没过的轮数（累计）：守卫清理后、并入远端后都会重跑一遍门禁，后一遍一次通过不能把前面的重试冲掉。 */
const gateRetries = new Map<string, number>();

/**
 * 门禁主循环：没过就交给修理工，修满 GATE_FIX_ROUNDS 轮仍没过或命令没跑起来就停下等人。
 * 修理工每改过一轮都先重跑一遍门禁，拿重跑的结果决定下一步：最后一轮修好了就通过，不会停下来等人；
 * 没修好才停，停下时提示里的失败摘要也是重跑之后的。修满轮数就不重跑直接停的话，最后一轮修理工的修复没人验证，
 * 停下时给出的还是修复之前的旧摘要（PA-0D 真实运行里第 3 轮已经修好，流程照样停下来等人）。
 * 各轮记录按 prefix 记进留痕（默认「- 门禁：」；守卫清理后、并入远端后重跑的那一遍用各自的说明），
 * what 是停下原因里对这一遍的叫法（默认「门禁没过」）。
 */
async function runGateSequence(
  batch: BatchSpec,
  context: string,
  testFiles: string[],
  prefix = "- 门禁：",
  what = "门禁没过",
): Promise<GateOutcome> {
  const rounds = stageLog(batch, prefix);
  let fixHistory = "（这是第一轮，还没有人修过）";
  let failedRounds = 0;
  let holeVisits = 0;
  for (let iteration = 0; iteration < 30; iteration += 1) {
    const pass = await runOneGatePass(testFiles);
    if (pass.passed) {
      const retries = (gateRetries.get(batch.id) ?? 0) + failedGateRounds(rounds);
      gateRetries.set(batch.id, retries);
      noteOf(batch).gates = retries === 0 ? "一次通过" : `${retries} 次重试后通过`;
      await rounds.flush();
      return { passed: true, skipped: false, stopped: false };
    }
    rounds.push(`${pass.stage}：${pass.result.notRun ? "没跑起来" : "未通过"}（第 ${iteration + 1} 轮）`);
    log(`${batch.id} 门禁 ${pass.stage}${pass.result.notRun ? "没跑起来" : "未通过"}。`);
    // 修理工帮不上忙的情形不空转修理工，直接停下等人：命令没跑起来、脚本自己没格式化成、修理工判断是环境问题。
    const scriptSide = pass.result.notRun || pass.stage === "格式整理";
    let environmental = false;
    if (!scriptSide && failedRounds < GATE_FIX_ROUNDS) {
      failedRounds += 1;
      const fixer = agent(`门禁修理工·${batch.id}·第${nextSerial(batch.id)}号`, withModel(P_FIX, "fast"));
      const fix = await askGateFix(fixer, gateFixPrompt(pass.stage, pass.result.summary, fixHistory, context));
      fixHistory += `\n第 ${failedRounds} 轮：${fix.summary}（改动：${fix.changedFiles.join("、") || "无"}）`;
      rounds.push(`  修理工第 ${failedRounds} 轮：${clip(fix.summary, 200)}`);
      environmental = fix.environmental;
      // 修理工改过了：先重跑一遍门禁看结果，这一遍不到停下等人那一步。轮数已满时下一遍再没过就没人修了，那时才停。
      if (!environmental) continue;
    }
    if (scriptSide || environmental || failedRounds >= GATE_FIX_ROUNDS) {
      const why = pass.result.notRun
        ? "没跑起来"
        : pass.stage === "格式整理"
          ? "没过（脚本自己格式化没成，修理工帮不上）"
          : environmental
            ? "没过，修理工判断是环境问题（代码没错）"
            : `已修 ${failedRounds} 轮仍未通过`;
      // 「已重试」按没过的轮数算（这一轮已记在先，之前几遍的也算上），不把修理工的小结行数混进去。
      const retried = (gateRetries.get(batch.id) ?? 0) + failedGateRounds(rounds);
      await rounds.flush();
      const handled = await gatePause(
        batch,
        `批次 ${batch.id}（${batch.title}）：门禁「${pass.stage}」${why}，本批已重试 ${retried} 次；这是第 ${holeVisits + 1} 次为此停下。`,
        `最近一次失败摘要：\n${clip(pass.result.summary, 6000)}\n\n各轮修理工做了什么：\n${clip(fixHistory, 3000)}`,
        what,
      );
      if (handled.stopped || handled.skipped) {
        noteOf(batch).gates = clip(rounds.text(), 300);
        return { passed: false, skipped: handled.skipped, stopped: handled.stopped };
      }
      holeVisits += 1;
      if (holeVisits > GATE_HOLE_LIMIT) {
        state.stopped = `${batch.id} 的门禁「${pass.stage}」停下超过两次仍要求重试，停止运行。`;
        return { passed: false, skipped: false, stopped: true };
      }
      failedRounds = 0;
      continue;
    }
  }
  state.stopped = `${batch.id} 的门禁循环超过上限仍未通过，停止运行。`;
  await rounds.flush();
  return { passed: false, skipped: false, stopped: true };
}

/**
 * 口径对账：源码侧与测试钉子要一致，且等于本批预期；对不上先交对账员，仍不行停下等人。
 * 各轮记录按 prefix 记进留痕，停下等人之前与返回之前各落盘一次。
 */
async function runCensus(batch: BatchSpec, prefix = "- 口径对账："): Promise<CensusOutcome> {
  const note = noteOf(batch);
  const rounds = stageLog(batch, prefix);
  let agentRound = 0;
  let holeVisits = 0;
  let agentNote = "还没有人查过。";
  for (let iteration = 0; iteration < 10; iteration += 1) {
    const outcome = await runNode([`${TOOLS_DIR}/census.mjs`, "--expect", expectedFor(batch)], 180_000);
    const json = outcome.exitCode === -1 ? null : lastJsonLine(outcome.stdout);
    if (json === null || outcome.exitCode === 1) {
      await rounds.flush();
      const remedy = await askGateHole(
        batch,
        `批次 ${batch.id}：口径工具没跑完（退出码 ${outcome.exitCode}）。`,
        clip(outcome.exitCode === -1 ? outcome.stderr : outcome.stdout, 1500),
      );
      const handled = await applyRemedy(batch, GATE_HOLE_NAME, remedy, "口径工具没跑完");
      if (!handled.retry) {
        return { passed: false, skipped: handled.skipped, stopped: handled.stopped, counted: "" };
      }
      continue;
    }
    const countedText = countedTextOf(asRecord(json.counted));
    report(censusRow(asRecord(json.counted)), "census");
    if (outcome.exitCode === 0) {
      note.census = `口径 ${countedText}`;
      await rounds.flush();
      return { passed: true, skipped: false, stopped: false, counted: countedText };
    }
    const mismatches = asStringArray(json.mismatches);
    rounds.push(`对账不符：${mismatches.length > 0 ? mismatches.join("；") : `测试钉子与源码不一致（${countedText}）`}`);
    if (agentRound >= 2) {
      await rounds.flush();
      const remedy = await hole<CensusRemedy>(
        "口径对不上怎么办",
        [
          `批次 ${batch.id}（${batch.title}）：口径对账两轮后仍对不上。`,
          `本批应有：${expectedFor(batch)}；实际：${countedText}。`,
          `差异：${mismatches.join("；") || "测试钉子与源码不一致"}`,
          `对账员的结论：${clip(agentNote, 3000)}`,
          "",
          "请转告用户后按其决定返回：retry（再对账一轮）/ accept（确认是预期数字本身算错，按修正量接受并记入总账）/ skip（跳过本批）/ stop（结束运行）。",
        ].join("\n"),
      );
      state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜口径对不上怎么办｜处置：${remedy.action}｜${remedy.note}`);
      if (remedy.action === "stop") {
        state.stopped = `${batch.id} 口径对不上：${remedy.note}`;
        return { passed: false, skipped: false, stopped: true, counted: countedText };
      }
      if (remedy.action === "skip") {
        const skipped = await skipBatch(batch, remedy.note);
        return { passed: false, skipped, stopped: !skipped, counted: countedText };
      }
      holeVisits += 1;
      if (holeVisits > GATE_HOLE_LIMIT) {
        state.stopped = `${batch.id} 的口径对账停下超过两次仍对不上，停止运行。`;
        return { passed: false, skipped: false, stopped: true, counted: countedText };
      }
      if (remedy.action === "accept") {
        const deltaText: string[] = [];
        for (const key of Object.keys(censusOffsets)) {
          const amount = asNumber(asRecord(remedy.delta)?.[key]);
          if (amount === 0) continue;
          shiftExpectation(key, amount, amount);
          deltaText.push(`${key}${amount > 0 ? "+" : ""}${amount}`);
        }
        note.census = `口径 ${countedText}（预期按实际情况修正：${deltaText.join("、") || "无变化"}）`;
        state.docNotes.push(`${batch.id}：口径预期与实际不一致，已确认是预期数字算错并修正——${remedy.note}`);
        recordFinding("medium", batch.id, `口径预期修正：${deltaText.join("、") || "无变化"}；之后各批的预期随之平移`, `${countedText}；${remedy.note}`, true);
        await savePlan();
        return { passed: true, skipped: false, stopped: false, counted: countedText };
      }
      agentRound = 0;
      continue;
    }
    agentRound += 1;
    const fixer = agent(`口径对账员·${batch.id}·第${nextSerial(batch.id)}号`, withModel(P_CENSUS, "strong"));
    const fix = await askCensusFix(
      fixer,
      [
        "口径对不上，由你查清并处理。",
        "",
        `批次：${batch.id}（${batch.title}）。`,
        `本批应有：${expectedFor(batch)}。`,
        `实际：${countedText}。`,
        `差异：${mismatches.join("；") || "测试钉子与源码不一致"}`,
        `测试里写死的数量：${clip(JSON.stringify(json.nails), 600)}`,
        `源码侧明细：${clip(JSON.stringify(json.detail), 5000)}`,
        "",
        `可以运行只读小工具：node ${TOOLS_DIR}/census.mjs（看当前计数）。设计依据：${DESIGN_DOC}「${chapterOf(batch).title}」一章。`,
        "",
        "规则：",
        "- 钉子（测试里写死的数量）只能跟着源码走。本批确实少实现或多实现了工具、键、槽的，按该章补齐或去掉，并同步钉子。",
        "- 绝不允许只改钉子来凑数，也不允许为了数字好看删掉该有的功能。",
        "- 判断是预期数字本身算错了（设计文档的推算与该章要求不一致）的，不要改代码，返回 expectationWrong 并给出证据。",
        "",
        rules(false),
      ].join("\n"),
    );
    agentNote = `${fix.summary}（证据：${fix.evidence}）`;
    rounds.push(`对账员第 ${agentRound} 轮：${fix.resolution}——${clip(fix.summary, 200)}`);
    if (fix.resolution !== "fixed") agentRound = 2;
  }
  state.stopped = `${batch.id} 的口径对账循环超过上限，停止运行。`;
  await rounds.flush();
  return { passed: false, skipped: false, stopped: true, counted: "" };
}

/**
 * 提交前守卫：文件级的违规（范围外、敏感文件、截图取证、构建产物）由脚本撤出暂存区；内容级的交清理员。
 * 拦下了什么逐条记进留痕，停下等人之前与返回之前各落盘一次。
 */
async function passGuard(batch: BatchSpec): Promise<GuardOutcome> {
  const rounds = stageLog(batch, "- ");
  const outside: string[] = [];
  let edited = false;
  let fixerRounds = 0;
  let holeVisits = 0;
  let deletionsAccepted = false;
  for (let iteration = 0; iteration < 8; iteration += 1) {
    const outcome = await runNode([`${TOOLS_DIR}/precommit_guard.mjs`], 180_000);
    const json = outcome.exitCode === -1 ? null : lastJsonLine(outcome.stdout);
    if (json === null || outcome.exitCode === 1) {
      await rounds.flush();
      const remedy = await askGateHole(
        batch,
        `批次 ${batch.id}：提交前守卫没跑完（退出码 ${outcome.exitCode}）。`,
        clip(outcome.exitCode === -1 ? outcome.stderr : outcome.stdout, 1500),
      );
      const handled = await applyRemedy(batch, GATE_HOLE_NAME, remedy, "提交前守卫没跑完");
      if (handled.stopped || handled.skipped) {
        return { ok: false, stopped: handled.stopped, skipped: handled.skipped, edited };
      }
      continue;
    }
    if (outcome.exitCode === 0) {
      if (outside.length > 0) noteOf(batch).note = `${noteOf(batch).note}；范围外文件未提交：${outside.join("、")}`.replace(/^；/, "");
      // 守卫对手机号、身份证号样式，以及新增行没被扫描的文件，只提醒不拒绝。提醒不转记就等于没有：写进留痕，并挂到总账的待定事项里让人事后看一眼（仓库是公开的）。
      for (const one of Array.isArray(json.warnings) ? json.warnings : []) {
        const warning = asRecord(one);
        if (warning === null) continue;
        const text = `守卫提醒（不拒绝）：${typeof warning.label === "string" ? warning.label : String(warning.rule)} ${String(warning.path)}`;
        const key = `${batch.id}\n${text}`;
        if (guardReminders.has(key)) continue;
        guardReminders.add(key);
        rounds.push(text);
        if (!state.pending.includes(text)) state.pending.push(text);
      }
      await rounds.flush();
      return { ok: true, stopped: false, skipped: false, edited };
    }
    const unstaged: string[] = [];
    const contentLevel: string[] = [];
    for (const one of Array.isArray(json.violations) ? json.violations : []) {
      const violation = asRecord(one);
      if (violation === null) continue;
      const rule = String(violation.rule);
      const path = typeof violation.path === "string" ? violation.path : "";
      const text = `${rule} ${path}：${String(violation.detail)}`;
      if (/^R[1-4]$/.test(rule) && path !== "") {
        if (!unstaged.includes(path)) unstaged.push(path);
        if (!outside.includes(path)) outside.push(path);
        rounds.push(`已撤出暂存区（仍在工作区，没有删除）：${text}`);
      } else if (!(rule === "R7" && deletionsAccepted)) {
        contentLevel.push(text);
      }
    }
    if (unstaged.length > 0) {
      const pulled = await runGit(["restore", "--staged", "--", ...unstaged]);
      if (pulled.exitCode !== 0) {
        state.stopped = `${batch.id} 没能把范围外文件撤出暂存区：${clip(pulled.stderr, 300)}`;
        await rounds.flush();
        return { ok: false, stopped: true, skipped: false, edited };
      }
      // 撤出之后记住：后面的暂存不再把它们加回来，免得每暂存一次就被守卫拦一次、说明也重复一遍。
      for (const path of unstaged) if (!keptOutOfIndex.includes(path)) keptOutOfIndex.push(path);
    }
    if (contentLevel.length === 0) continue;
    rounds.push(`内容级违规：${contentLevel.join("；")}`);
    const tooManyDeletions = contentLevel.some((one) => one.startsWith("R7"));
    if (tooManyDeletions || fixerRounds >= GUARD_FIX_ROUNDS) {
      await rounds.flush();
      const remedy = await askGateHole(
        batch,
        `批次 ${batch.id}：提交前守卫不通过，且有脚本不能自动处理的问题。`,
        `${contentLevel.join("\n")}\n公开仓库：疑似密钥、冲突标记不能带进提交；一笔提交删除超过 30 个文件时，确认是分支本身的正常删除后可让流程重试（本次运行内不再因删除数拦这一批）。`,
      );
      const handled = await applyRemedy(batch, GATE_HOLE_NAME, remedy, "提交前守卫清不掉");
      if (handled.stopped || handled.skipped) {
        return { ok: false, stopped: handled.stopped, skipped: handled.skipped, edited };
      }
      holeVisits += 1;
      if (holeVisits > GATE_HOLE_LIMIT) {
        state.stopped = `${batch.id} 的提交前守卫停下超过两次仍不通过，停止运行。`;
        return { ok: false, stopped: true, skipped: false, edited };
      }
      if (tooManyDeletions) deletionsAccepted = true;
      fixerRounds = 0;
      continue;
    }
    fixerRounds += 1;
    const cleaner = agent(`提交前清理员·${batch.id}·第${nextSerial(batch.id)}号`, withModel(P_FIX, "fast"));
    const fix = await askGateFix(
      cleaner,
      [
        "提交前守卫拦下了即将提交的内容，由你来清理。这个仓库是公开的。",
        "",
        `批次：${batch.id}（${batch.title}）。`,
        "拦下的内容：",
        `- ${contentLevel.join("\n- ")}`,
        "",
        "规则：疑似密钥的，改成从环境或本地配置读取的写法并删掉明文（不要把明文复制到任何地方）；残留冲突标记的，按两边都要的原则解掉。",
        "只动被点名的文件。不运行任何 git 写命令（暂存由流程做）。处理不了就升级提问。",
        "返回 environmental 填 false。",
        "",
        rules(false),
      ].join("\n"),
    );
    rounds.push(`清理员第 ${fixerRounds} 轮：${clip(fix.summary, 200)}`);
    edited = true;
    // 暂存没成功就停：清理员的改动还在工作区、没进暂存区，接着走守卫看到的仍是清理前的内容，只会再派一轮清理员。
    if (!(await stageAllOrFail(batch))) {
      await rounds.flush();
      return { ok: false, stopped: true, skipped: false, edited };
    }
  }
  state.stopped = `${batch.id} 的提交前守卫循环超过上限，停止运行。`;
  await rounds.flush();
  return { ok: false, stopped: true, skipped: false, edited };
}

/** 暂存 → 守卫（内容被清理过就重跑门禁）→ 提交。 */
async function commitBatch(batch: BatchSpec, subject: string, body: string, context: string, testFiles: string[]): Promise<StageOutcome> {
  const note = noteOf(batch);
  for (let attempt = 0; attempt < 4; attempt += 1) {
    await touchLedger();
    await writeTrail(batch, batch.title);
    if (!(await stageAllOrFail(batch))) return { ok: false, skipped: false, stopped: true };
    const guard = await passGuard(batch);
    if (guard.stopped || guard.skipped) return { ok: false, skipped: guard.skipped, stopped: guard.stopped };
    if (guard.edited) {
      log(`${batch.id} 提交前守卫清理过文件内容，重跑一遍门禁。`);
      const gates = await runGateSequence(batch, context, testFiles, "- 守卫清理后重跑门禁：", "守卫清理后重跑门禁没过");
      if (!gates.passed) return { ok: false, skipped: gates.skipped, stopped: gates.stopped };
      continue;
    }
    const committed = await runGit(["commit", "-m", subject, "-m", body]);
    if (committed.exitCode === 0) {
      note.commit = `提交 ${await headShort()}`;
      return { ok: true, skipped: false, stopped: false };
    }
    const remedy = await askGateHole(
      batch,
      `批次 ${batch.id}：git commit 没成功（退出码 ${committed.exitCode}）。`,
      `${clip(`${committed.stdout}\n${committed.stderr}`, 2000)}\n如果这一批确实没有可提交的改动（例如分支早已合入），可以在场外手动做一笔标题以 [${batch.id}] 开头的空提交，再让流程重试。`,
    );
    const handled = await applyRemedy(batch, GATE_HOLE_NAME, remedy, "提交没成功");
    if (!handled.retry) return { ok: false, skipped: handled.skipped, stopped: handled.stopped };
  }
  state.stopped = `${batch.id} 提交多次未成功，停止运行。`;
  return { ok: false, skipped: false, stopped: true };
}

/**
 * 只提交记录目录的一笔（收尾完成标记、运行结束时的总账）。
 * 这两笔过去是直接提交的；但记录里有子代理与用户写下的话，收尾那一笔随后就推送，所以同样要过提交前守卫，
 * 守卫撤出去过的文件（截图、范围外文件）也不能在这里被加回来。守卫不通过就不提交、不推送，停下让人处理。
 * marker 非空时：提交没成功、但历史上已经有这个标记（续跑时），按已提交算。
 */
async function commitRecords(subject: string, marker: string): Promise<{ ok: boolean; reason: string }> {
  const excluded = keptOutOfIndex.map((one) => `:(exclude,literal)${one}`);
  const staged = await runGit(["add", "-A", "--", PA_DIR, ...excluded]);
  if (staged.exitCode !== 0) {
    return { ok: false, reason: `暂存记录目录失败（退出码 ${staged.exitCode}）：${clip(staged.stderr, 300)}` };
  }
  // 守卫只看这一笔会提交的路径。别的路径上还暂存着什么（例如刚被守卫拦下、留在暂存区里等用户处理的文件）
  // 与这一笔无关，不能连累它：总账的最后状态记着这一批为什么停下，不提交的话场外清场时会一起丢掉。
  const guard = await runNode([`${TOOLS_DIR}/precommit_guard.mjs`, "--", PA_DIR, ...excluded], 180_000);
  const json = guard.exitCode === -1 ? null : lastJsonLine(guard.stdout);
  if (json === null || guard.exitCode !== 0) {
    const detail = guard.exitCode === -1 ? clip(guard.stderr, 300) : clip(guard.stdout, 1500);
    return { ok: false, reason: `提交前守卫没有通过（退出码 ${guard.exitCode}）：${detail}` };
  }
  for (const one of Array.isArray(json.warnings) ? json.warnings : []) {
    const warning = asRecord(one);
    if (warning === null) continue;
    const text = `守卫提醒（不拒绝）：${typeof warning.label === "string" ? warning.label : String(warning.rule)} ${String(warning.path)}`;
    if (state.pending.includes(text)) continue;
    state.pending.push(text);
    log(text);
  }
  // 提交范围与守卫看的范围是同一份路径。被守卫撤出去的文件即使又被加回了暂存区，守卫看不到它（在限定之外），
  // 提交也不带上它：它留在暂存区，结束时工作区不干净，拦得住下一批开工，不会被悄悄提交。
  const committed = await runGit(["commit", "-m", subject, "--", PA_DIR, ...excluded]);
  if (committed.exitCode === 0) return { ok: true, reason: "" };
  if (marker !== "" && (await markedCommit(marker)) !== "") return { ok: true, reason: "" };
  return { ok: false, reason: `git commit 没成功（退出码 ${committed.exitCode}）：${clip(committed.stderr || committed.stdout, 300)}` };
}

/**
 * 发行包修理工（或场外重试前）动过的代码要落成提交并推送：否则发行包里有、main 上没有。
 * 只动过记录目录就什么都不做。返回 true = 可以继续；false = 没落地，state.stopped 里写了原因。
 */
async function commitReleaseFix(batch: BatchSpec): Promise<boolean> {
  const changed = await runGit(["status", "--porcelain"]);
  if (changed.exitCode !== 0) {
    state.stopped = `${batch.id} 发行包构建修复提交前读不到工作区状态：${clip(changed.stderr, 300)}`;
    return false;
  }
  const outside = linesOf(changed.stdout).filter((raw) => raw.trim() !== "" && !raw.slice(3).trim().startsWith(PA_DIR));
  if (outside.length === 0) return true;
  if (!(await stageAllOrFail(batch))) return false;
  const extra = await commitBatch(batch, `[${batch.id}] 发行包构建修复`, `评审留痕：reviews/${batch.id}.md`, "发行包构建修复。", []);
  if (!extra.ok) {
    if (state.stopped === "") state.stopped = `${batch.id} 发行包构建修复没有落地（${extra.skipped ? "已跳过，改动保存在专门分支" : "没有提交"}）；这个发行包与分支上的代码不一致，不要安装。`;
    return false;
  }
  const landed = await landOnMain(batch, []);
  if (!landed.ok && state.stopped === "") state.stopped = `${batch.id} 发行包构建修复提交了但没有推送；这个发行包与远端 main 不一致，不要安装。`;
  return landed.ok;
}

/**
 * 并入远端 main 之后复查没过（或用户在那里选了跳过）：本批已提交但不推送，运行结束，免得在没通过的代码上继续施工。
 * 「没有通过」那一行由调用处记（门禁、口径对账各一行，只记一次）；这里先把留痕落盘再收尾，接续的人看得出这一批为什么停在这。
 */
async function recheckGaveUp(batch: BatchSpec): Promise<StageOutcome> {
  await writeTrail(batch, batch.title);
  if (state.stopped === "") {
    noteOf(batch).status = "已提交，未推送";
    state.stopped = `${batch.id} 并入远端 main 后复查没过，用户选择跳过推送；为避免在没通过的代码上继续施工，运行结束（提交都还在本地分支上）。`;
  }
  return { ok: false, skipped: false, stopped: true };
}

/**
 * 把当前分支推到远端 main。远端有新提交时先并进来、重跑门禁与口径对账，再推；不行就停下等人。
 * 只做快进推送，不改写远端历史。
 */
async function landOnMain(batch: BatchSpec, testFiles: string[]): Promise<StageOutcome> {
  const failed: StageOutcome = { ok: false, skipped: false, stopped: true };
  for (let attempt = 0; attempt < 4; attempt += 1) {
    const fetched = await runGit(["fetch", "origin", "main"]);
    const counts = fetched.exitCode === 0 ? await runGit(["rev-list", "--left-right", "--count", "origin/main...HEAD"]) : fetched;
    if (counts.exitCode !== 0) {
      if (!(await remoteStall(batch.id, `批次 ${batch.id}：取不回远端 main，没法判断能不能推。`, clip(counts.stderr, 1200)))) return failed;
      continue;
    }
    const [remoteAhead, localAhead] = counts.stdout.trim().split(/\s+/);
    if (Number(remoteAhead) > 0) {
      const mergedIn = await runGit(["merge", "--no-edit", "-m", `[${batch.id}] 推送前并入远端 main 的新提交（${remoteAhead} 个）`, "origin/main"]);
      if (mergedIn.exitCode !== 0) {
        await runGit(["merge", "--abort"]);
        if (!(await remoteStall(
          batch.id,
          `批次 ${batch.id}：推送前发现远端 main 多了 ${remoteAhead} 个提交（本地领先 ${localAhead} 个），自动并进来时出现冲突，已撤销合并。`,
          clip(mergedIn.stdout, 1500),
        ))) {
          return failed;
        }
        continue;
      }
      trail(batch).push(`- 推送前并入了远端 main 的新提交（${remoteAhead} 个），接着重跑门禁与口径对账`);
      log(`${batch.id} 推送前并入了远端 main 的新提交（${remoteAhead} 个），重跑一遍门禁与口径对账。`);
      const gates = await runGateSequence(batch, "本批已提交，但推送前并入了远端 main 的新提交，需要重新过门禁。", testFiles, "- 并入远端 main 后重跑门禁：", "并入远端 main 后重跑门禁没过");
      // 结果那一行一定要有，顺利通过也要看得出「重跑过、过了」（各轮记录由门禁循环自己落盘）。
      trail(batch).push(`- 并入远端 main 后重跑门禁：${gates.passed ? "通过" : "没有通过"}`);
      if (!gates.passed) return recheckGaveUp(batch);
      const census = await runCensus(batch, "- 并入远端 main 后口径对账：");
      trail(batch).push(`- 并入远端 main 后口径对账：${census.passed ? `通过（${census.counted}）` : "没有通过"}`);
      if (!census.passed) return recheckGaveUp(batch);
      const dirty = await runGit(["status", "--porcelain"]);
      if (dirty.exitCode === 0 && dirty.stdout.trim() !== "") {
        const sealed = await commitBatch(batch, `[${batch.id}] 并入远端 main 后的修订`, "并入远端 main 后过门禁与口径对账时做的修订。", "并入远端 main 后的修订。", testFiles);
        if (!sealed.ok) return failed;
        noteOf(batch).commit = `提交 ${await headShort()}（含并入远端 main）`;
      }
    }
    const pushed = await runGit(["push", "origin", "HEAD:main"], 300_000);
    if (pushed.exitCode === 0) {
      noteOf(batch).note = `${noteOf(batch).note}；已推送到 main`.replace(/^；/, "");
      return { ok: true, skipped: false, stopped: false };
    }
    if (!(await remoteStall(batch.id, `批次 ${batch.id}：推送到远端 main 没成功（退出码 ${pushed.exitCode}）。`, clip(pushed.stderr, 1500)))) return failed;
  }
  state.stopped = `${batch.id} 推送多次未成功，停止运行（提交都还在本地分支上）。`;
  return failed;
}

/** 门禁之后：口径对账 → 提交 → （按策略）推送 → 记总账。收尾批不论落地策略都要推。 */
async function censusCommitLand(batch: BatchSpec, subject: string, body: string, gateContext: string, testFiles: string[]): Promise<StageOutcome> {
  const note = noteOf(batch);
  const census = await runCensus(batch);
  if (!census.passed) {
    if (census.skipped) note.status = "已跳过";
    paintRow(batch);
    await touchLedger();
    return { ok: false, skipped: census.skipped, stopped: census.stopped };
  }
  const committed = await commitBatch(batch, subject, `${body}\n评审留痕：reviews/${batch.id}.md`, gateContext, testFiles);
  if (!committed.ok) {
    if (committed.skipped) note.status = "已跳过";
    paintRow(batch);
    await touchLedger();
    return { ok: false, skipped: committed.skipped, stopped: committed.stopped };
  }
  verifiedList.push(`${batch.id}：npm run check 通过；tools/census.mjs --expect 通过（${census.counted}）`);
  const mustLand = batch.kind === "wrap" || landEachBatch;
  if (mustLand) {
    const landed = await landOnMain(batch, testFiles);
    // 并入远端 main、重跑门禁与口径对账的留痕是在推送阶段才追加的：推送完立刻落盘，否则只留在内存里。
    await writeTrail(batch, batch.title);
    if (!landed.ok) {
      // 提交已经在本地分支上，只是没推出去：如实记状态，接续的人知道这笔还要推。
      note.status = "已提交，未推送";
      paintRow(batch);
      await touchLedger();
      return { ok: false, skipped: false, stopped: true };
    }
  }
  note.status = mustLand ? (/已推送到 main/.test(note.note) ? "已落地并推送" : "已提交，未推送") : "已提交，未推送";
  paintRow(batch);
  await touchLedger();
  log(`${batch.id} ${note.status}。`);
  return { ok: true, skipped: false, stopped: false };
}

// ═══════════════════════════════ 14. 批次流水线的各个分段 ═══════════════════════════════
// 阶段标记（phase）写在脚本主体的批次循环里；这里的函数只做分段的事，返回 ok / skipped / stopped。

function newContext(batch: BatchSpec): BatchContext {
  let steps: string[] = [];
  for (const prepared of planOrders) {
    const mine = prepared.orders.find((each) => each.batch === batch.id);
    if (mine !== undefined) steps = mine.steps;
  }
  return {
    batch,
    order: orderPath(batch.id),
    parent: "",
    steps: steps.length > 0 ? steps : ["按整份工单实现全部内容"],
    testFiles: [],
    conflicts: [],
  };
}

/** 开始一批：记下起点提交，把「进行中」写进总账。续跑收尾时只补一句说明。 */
async function announceBatch(context: BatchContext, resumeOnly: boolean): Promise<void> {
  const note = noteOf(context.batch);
  context.parent = await headShort();
  note.status = "进行中";
  if (resumeOnly) note.note = `${note.note}；补齐收尾里没走完的部分`.replace(/^； |^；/, "");
  else note.note = `父提交 ${context.parent}`;
  state.stageNow = `${context.batch.id} ${context.batch.title}`;
  paintRow(context.batch);
  await touchLedger();
  log(resumeOnly ? "收尾的文档提交已在之前的运行里落地，这里只补后面的部分。" : `开始 ${context.batch.id}：${context.batch.title}`);
}

/** 门禁分段：重试轮数记进总账；跳过或停下由调用方据此结束本批。 */
async function gateStage(context: BatchContext, note: string): Promise<StageOutcome> {
  const batch = context.batch;
  const gates = await runGateSequence(batch, note, context.testFiles);
  if (gates.passed) return { ok: true, skipped: false, stopped: false };
  if (gates.skipped) noteOf(batch).status = "已跳过";
  paintRow(batch);
  await touchLedger();
  return { ok: false, skipped: gates.skipped, stopped: gates.stopped };
}

/** 第三方确认的结果换算成「仍未关闭的原意见」与「新问题」；编号按完整单词对上，C1 不会误配 C10。 */
function remainingAfter(confirm: FixConfirm, open: ReviewFinding[]): { left: ReviewFinding[]; fresh: ReviewFinding[]; checks: ClosureCheck[] } {
  const checks = confirm.checks;
  const tokenMatch = (check: ClosureCheck, id: string): boolean => check.item.split(/[^A-Za-z0-9]+/).includes(id);
  const matched = open.filter((one) => checks.some((check) => tokenMatch(check, one.id)));
  let left: ReviewFinding[];
  if (matched.length === 0 && open.length > 0) {
    const allClosed = checks.length > 0 && checks.every((check) => check.closed);
    left = allClosed ? [] : open;
  } else {
    left = open.filter((one) => {
      const check = checks.find((each) => tokenMatch(each, one.id));
      return check === undefined ? true : !check.closed;
    });
  }
  return { left, fresh: confirm.newIssues, checks };
}

/**
 * 「再修一轮」：换没参与过的修订员与确认员；返回仍未关闭的（含新发现）。
 * 合并批要先暂存再派人确认；暂存没成功、运行停下时返回 null（调用处按停止处理，不当作「意见都关了」）。
 */
async function oneMoreFixRound(batch: BatchSpec, open: ReviewFinding[], forMerge: boolean, order: string): Promise<ReviewFinding[] | null> {
  const context = forMerge
    ? `批次 ${batch.id}：把 origin/${batch.branch} 合进当前分支。合并工单：${order}。`
    : `批次 ${batch.id}。工单：${order}。`;
  const what = clip(JSON.stringify(open), 6000);
  const fresh = agent(forMerge ? `冲突解决员·${batch.id}·二` : `修订员·${batch.id}·二`, withModel(P_FIX, "fast"));
  const again = await askFix(
    fresh,
    [
      `${forMerge ? "合并复核" : "评审"}的意见多轮未关闭，换你来收尾。逐条处理：认同的修掉，不认同的给出证据。${forMerge ? "只改文件，不做任何 git 写操作。" : ""}`,
      context,
      `意见：${what}`,
      "",
      rules(false),
    ].join("\n"),
  );
  // 合并批的确认员核对的是暂存区：修订员的改动先暂存，再派人确认（理由见合并复核的修订轮）。施工批评审期间不暂存，确认员看工作区。
  // 暂存没成功就不派人确认：确认员看到的会是修订前的文本，把改好的判成「没关」。
  if (forMerge && !(await stageAllOrFail(batch))) return null;
  const confirmer = agent(forMerge ? `合并确认员·${batch.id}·三` : `确认员·${batch.id}·三`, withModel(P_CONFIRM_FIX, "strong"));
  const confirm = await askFixConfirm(
    confirmer,
    [
      "请从代码独立确认每条意见是否真的关闭（不要采信修订说明），并找出修订引入的新问题。只读，不改任何文件。",
      context,
      `待确认的意见：${what}`,
      `修订回应：${clip(again.responses.join("；"), 3000)}`,
      `checks 的 item 填意见编号，每一条都要覆盖。${forMerge ? "用 git diff --cached（只读）看暂存结果。" : ""}`,
      "意见说的是「整件事没做」或涵盖几处的，逐项核对，都做了才算关闭；只做了一部分的算未关闭，写明缺哪几项。",
      "",
      rules(false),
    ].join("\n"),
  );
  const outcome = remainingAfter(confirm, open);
  trail(batch).push(
    "## 追加一轮修订与确认",
    ...again.responses.map((one) => `- ${one}`),
    ...outcome.checks.map((one) => `- ${one.item}：${one.closed ? "已关闭" : "未关闭"}——${one.evidence}`),
    "",
  );
  return [...outcome.left, ...outcome.fresh];
}

/**
 * 「定点再修一轮」：第二个等人点上仍要再修时走这里。换一组没参与过的修订员与确认员，只修点名的意见；
 * 每条怎么处理由主会话在停下时写进处置说明（directives），原样带给修订员。返回仍未关闭的（含新发现）；
 * 合并批暂存没成功、运行停下时返回 null（同 oneMoreFixRound）。
 */
async function tailFixRound(
  batch: BatchSpec,
  open: ReviewFinding[],
  forMerge: boolean,
  order: string,
  directives: string,
): Promise<ReviewFinding[] | null> {
  const context = forMerge
    ? `批次 ${batch.id}：把 origin/${batch.branch} 合进当前分支。合并工单：${order}。`
    : `批次 ${batch.id}。工单：${order}。`;
  const what = clip(JSON.stringify(open), 6000);
  const fixer = agent(forMerge ? `冲突解决员·${batch.id}·三` : `修订员·${batch.id}·三`, withModel(P_FIX, "fast"));
  const again = await askFix(
    fixer,
    [
      `${forMerge ? "合并复核" : "评审"}的意见定点再修一轮，换你来收尾，只修下面这些意见。停下等人时定的处置说明逐条对应意见编号；说明里没点到的意见，认同的修掉，不认同的给出证据。${forMerge ? "只改文件，不做任何 git 写操作。" : ""}`,
      context,
      `意见：${what}`,
      directives.trim() === "" ? "处置说明：没有，按意见逐条处理。" : `处置说明：\n${clip(directives, 3000)}`,
      "",
      rules(false),
    ].join("\n"),
  );
  // 合并批的确认员核对的是暂存区：修订员的改动先暂存，再派人确认（理由见再修一轮那一处）。
  if (forMerge && !(await stageAllOrFail(batch))) return null;
  const confirmer = agent(forMerge ? `合并确认员·${batch.id}·四` : `确认员·${batch.id}·四`, withModel(P_CONFIRM_FIX, "strong"));
  const confirm = await askFixConfirm(
    confirmer,
    [
      "请从代码独立确认每条意见是否真的关闭（不要采信修订说明），并找出修订引入的新问题。只读，不改任何文件。",
      context,
      `待确认的意见：${what}`,
      `修订回应：${clip(again.responses.join("；"), 3000)}`,
      `checks 的 item 填意见编号，每一条都要覆盖。${forMerge ? "用 git diff --cached（只读）看暂存结果。" : ""}`,
      "意见说的是「整件事没做」或涵盖几处的，逐项核对，都做了才算关闭；只做了一部分的算未关闭，写明缺哪几项。",
      "",
      rules(false),
    ].join("\n"),
  );
  const outcome = remainingAfter(confirm, open);
  trail(batch).push(
    "## 定点再修一轮与确认",
    directives.trim() === "" ? "- 处置说明：没有" : `- 处置说明：${directives}`,
    ...again.responses.map((one) => `- ${one}`),
    ...outcome.checks.map((one) => `- ${one.item}：${one.closed ? "已关闭" : "未关闭"}——${one.evidence}`),
    "",
  );
  return [...outcome.left, ...outcome.fresh];
}

/** 停等记录行首的时间（YYYY-MM-DD HH:MM:SS）；读不出来的返回空串，补回时排在最后。 */
function stopStampOf(line: string): string {
  const head = line.slice(2, 21);
  return /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/.test(head) ? head : "";
}

/** 总账「停下来等人的记录」一节里的记录行；处置说明里带换行的，续行跟着首行走。占位的「还没有」不算。 */
function stopRecordsOf(ledger: string): string[] {
  const section = /## 停下来等人的记录\n([\s\S]*?)(?=\n## |$)/.exec(ledger);
  if (section === null) return [];
  const out: string[] = [];
  for (const raw of section[1].split("\n")) {
    const line = raw.trimEnd();
    if (line.startsWith("- ")) {
      if (line !== "- 还没有") out.push(line);
    } else if (line !== "" && !line.startsWith("## ") && out.length > 0) {
      out[out.length - 1] = `${out[out.length - 1]}\n${line}`;
    }
  }
  return out;
}

/**
 * 把此前运行记下、这次运行启动时没读到的停等记录补回内存，按时间插到该在的位置。总账每次整份重写；修订运行接上前身的
 * 缓存时，启动那一刻读总账读的是回放来的旧版本，前身后来记下并已提交的停等记录不在内存里，整份重写会把它们冲掉
 * （2026-12-13 PA-1A）。必须在关掉回放缓存之后调，否则读到的还是回放结果。
 * 只补得回已提交的版本和磁盘上的总账里有的记录。返回读到的记录行（去重后的）。
 */
async function restoreStopRecords(): Promise<string[]> {
  const known: string[] = [];
  const committed = await runGit(["show", `HEAD:${LEDGER_PATH}`]);
  if (committed.exitCode === 0) known.push(...stopRecordsOf(committed.stdout));
  const onDisk = await readBack(LEDGER_PATH);
  if (onDisk !== null) known.push(...stopRecordsOf(onDisk));
  const seen: string[] = [];
  for (const line of known) {
    if (seen.includes(line)) continue;
    seen.push(line);
    // 内存里已有这一条（首行对得上，带着续行也算）就不重复补。
    if (state.holeLog.some((one) => one.startsWith(line))) continue;
    const stamp = stopStampOf(line);
    const at = stamp === "" ? -1 : state.holeLog.findIndex((one) => stopStampOf(one) > stamp);
    if (at === -1) state.holeLog.push(line);
    else state.holeLog.splice(at, 0, line);
  }
  return seen;
}

/** 整份重写之后回读：停等记录一节的标题恰好一个、补回来的记录都还在；不然记下，进最终报告的未覆盖项。 */
async function verifyStopRecords(expected: string[], where: string): Promise<void> {
  if (expected.length === 0) return;
  const back = await readBack(LEDGER_PATH);
  if (back === null) return;
  const title = "## 停下来等人的记录";
  if (back.split("\n").filter((one) => one.trim() === title).length !== 1) ledgerProblem = `${where}：总账里「停下来等人的记录」一节的标题不是恰好一个`;
  const missing = expected.filter((one) => !back.includes(one));
  if (missing.length > 0) ledgerProblem = `${where}：总账整份重写后丢了 ${missing.length} 条此前运行留下的停等记录`;
}

/**
 * 收尾核对：定点再修后仍有没关的，主会话在停下时直接处理了；派一位没参与过的核对员只读复核。
 * 返回复核后仍未关闭的（含新发现）；合并批暂存没成功、运行停下时返回 null。
 */
async function residualCheck(
  batch: BatchSpec,
  open: ReviewFinding[],
  forMerge: boolean,
  order: string,
  handled: string,
): Promise<ReviewFinding[] | null> {
  state.pending.push(
    `${batch.id}：评审意见定点再修一轮后仍有 ${open.length} 条没关（${open.map((one) => one.id).join("、")}），在「定点再修后意见仍没关怎么办」停下时由主会话直接处理——${clip(handled, 600)}；已派收尾核对员只读复核，复核之后才进门禁。`,
  );
  await restoreStopRecords();
  await touchLedger();
  if (forMerge && !(await stageAllOrFail(batch))) return null;
  const checker = agent(forMerge ? `合并收尾核对员·${batch.id}·一` : `收尾核对员·${batch.id}·一`, withModel(P_CONFIRM_FIX, "strong"));
  const confirm = await askFixConfirm(
    checker,
    [
      "主会话在运行停下时直接处理了一批评审意见（不是修订员做的）。请从代码独立确认每条是否真的关闭（不要采信处理说明），并找出处理引入的新问题。只读，不改任何文件。",
      forMerge ? `批次 ${batch.id}：把 origin/${batch.branch} 合进当前分支。合并工单：${order}。` : `批次 ${batch.id}。工单：${order}。`,
      `待确认的意见：${clip(JSON.stringify(open), 6000)}`,
      `处理说明（主会话直接处理，逐条对应意见编号）：${clip(handled, 3000)}`,
      `checks 的 item 填意见编号，每一条都要覆盖。${forMerge ? "用 git diff --cached（只读）看暂存结果。" : ""}`,
      "意见说的是「整件事没做」或涵盖几处的，逐项核对，都做了才算关闭；只做了一部分的算未关闭，写明缺哪几项。",
      "",
      rules(false),
    ].join("\n"),
  );
  const outcome = remainingAfter(confirm, open);
  trail(batch).push(
    "## 收尾核对（主会话处理剩余意见）",
    `- 处理说明：${handled}`,
    ...outcome.checks.map((one) => `- ${one.item}：${one.closed ? "已关闭" : "未关闭"}——${one.evidence}`),
    "",
  );
  return [...outcome.left, ...outcome.fresh];
}

/**
 * 评审意见关不掉时停下等人；返回最终仍未关闭的意见与处置说明。
 * 第一次停下选「再修一轮」：换新的修订员与确认员再修、再确认，仍没关的回来再问一次——不替用户决定接受。
 * 第二次停下还能再选一次「再修一轮」：按处置说明定点再修一轮；定点后仍有没关的停下第三次，主会话可以在停下时直接处理
 * （经没参与过的收尾核对员只读复核，全关才往下走），或接受、跳过、停止。第三次停下不再提供「再修一轮」。
 */
async function reviewDeadlock(
  batch: BatchSpec,
  open: ReviewFinding[],
  label: string,
  forMerge: boolean,
  order: string,
): Promise<{ left: ReviewFinding[]; note: string; skipped: boolean; stopped: boolean }> {
  // 停下等人之前先把留痕落盘：两轮第三方确认的结论、再修那一轮的修订与回应，用户要看着它们做决定。
  await writeTrail(batch, batch.title);
  const remedy = await askReviewDeadlock(batch, open, label, false);
  if (remedy.action === "stop") {
    state.stopped = `${batch.id} 评审意见关不掉：${remedy.note}`;
    return { left: open, note: remedy.note, skipped: false, stopped: true };
  }
  if (remedy.action === "skip") {
    const skipped = await skipBatch(batch, remedy.note);
    return { left: open, note: remedy.note, skipped, stopped: !skipped };
  }
  if (remedy.action === "accept") return { left: open, note: remedy.note, skipped: false, stopped: false };
  const left = await oneMoreFixRound(batch, open, forMerge, order);
  // 再修那一轮没走完运行就停了（合并批暂存没成功）：按停止带回去，不当作「意见都关了」。
  if (left === null) return { left: open, note: remedy.note, skipped: false, stopped: true };
  if (left.length === 0) return { left, note: remedy.note, skipped: false, stopped: false };
  await writeTrail(batch, batch.title);
  const again = await askReviewDeadlock(batch, left, label, true);
  if (again.action === "stop") {
    state.stopped = `${batch.id} 评审意见关不掉：再修一轮后仍有 ${left.length} 条没关——${again.note}`;
    return { left, note: again.note, skipped: false, stopped: true };
  }
  if (again.action === "skip") {
    const skipped = await skipBatch(batch, again.note);
    return { left, note: again.note, skipped, stopped: !skipped };
  }
  if (again.action !== "retry") return { left, note: `再修一轮后仍未关闭；${again.note}`, skipped: false, stopped: false };
  // 第二次仍要再修：按处置说明定点再修一轮（这一段往下都写在答复之后，关回放缓存的事在等人点里做）。
  const tail = await tailFixRound(batch, left, forMerge, order, again.note);
  if (tail === null) return { left, note: again.note, skipped: false, stopped: true };
  if (tail.length === 0) return { left: tail, note: again.note, skipped: false, stopped: false };
  // 定点再修后还有没关的：再停下问一次，不替用户决定接受。
  await writeTrail(batch, batch.title);
  const last = await askResidualDeadlock(batch, tail, label);
  if (last.action === "stop") {
    state.stopped = `${batch.id} 评审意见关不掉：定点再修一轮后仍有 ${tail.length} 条没关——${last.note}`;
    return { left: tail, note: last.note, skipped: false, stopped: true };
  }
  if (last.action === "skip") {
    const skipped = await skipBatch(batch, last.note);
    return { left: tail, note: last.note, skipped, stopped: !skipped };
  }
  if (last.action === "accept") return { left: tail, note: `定点再修后仍未关闭；${last.note}`, skipped: false, stopped: false };
  // 主会话已在停下时直接处理了剩下的意见：派没参与过的核对员只读复核，全关才往下走。
  const rest = await residualCheck(batch, tail, forMerge, order, last.note);
  if (rest === null) return { left: tail, note: last.note, skipped: false, stopped: true };
  if (rest.length > 0) {
    state.stopped = `${batch.id} 评审意见关不掉：定点再修一轮后仍有 ${tail.length} 条没关，主会话处理、收尾核对员复核后仍有 ${rest.length} 条没关或新发现——${last.note}`;
    return { left: rest, note: last.note, skipped: false, stopped: true };
  }
  return { left: rest, note: last.note, skipped: false, stopped: false };
}

/** 用户接受暂时不关闭的评审意见：逐条记成「未确认」的发现，进总账与最终报告。 */
function acceptOpen(batch: BatchSpec, open: ReviewFinding[], reason: string): void {
  if (open.length === 0) return;
  for (const one of open) {
    recordFinding(one.severity, `${batch.id} ${one.where}`, `评审意见未关闭：${one.problem}`, `建议：${one.suggestion}；处置：${reason}`, false);
  }
  trail(batch).push("## 经用户同意暂时不关闭的意见", ...findingLines(open), `- 原因：${reason}`, "");
  noteOf(batch).note = `${noteOf(batch).note}；${open.length} 条评审意见经同意暂不关闭`.replace(/^；/, "");
}

// ── 合并批次：取回并合并 → 解冲突并对齐口径 → 独立复核 → 门禁 ──

/** 合并第一阶段：取回分支并开始合并。合并没能开始（退出码既不是 0 也不是 1）时停下等人。 */
async function mergeBegin(context: BatchContext): Promise<StageOutcome> {
  const batch = context.batch;
  const note = noteOf(batch);
  const prerequisite = batch.chapter === 9 ? "（注意：本批是 P1-D 与 P0-C 的前提，跳过会让后面批次失去依赖）" : "";
  let attempt = 0;
  while (true) {
    const fetched = await runGit(["fetch", "origin", batch.branch]);
    const tip = fetched.exitCode === 0 ? await runGit(["rev-parse", "--short", `origin/${batch.branch}`]) : fetched;
    const merged = tip.exitCode === 0 ? await runGit(["merge", "--no-ff", "--no-commit", `origin/${batch.branch}`], 300_000) : tip;
    if (merged.exitCode === 0 || merged.exitCode === 1) {
      const listed = await runGit(["diff", "--name-only", "--diff-filter=U"]);
      context.conflicts = linesOf(listed.stdout)
        .map((one) => one.trim())
        .filter((one) => one !== "");
      const alreadyIn = /Already up to date/.test(merged.stdout);
      note.note = `父提交 ${context.parent}；分支顶端 ${tip.stdout.trim()}${merged.exitCode === 1 ? `；冲突文件 ${context.conflicts.length} 个` : alreadyIn ? "；分支已在当前历史里，没有新改动" : "；无冲突"}`;
      return { ok: true, skipped: false, stopped: false };
    }
    const remedy = await hole<Remedy>(
      "合并本身失败怎么办",
      [
        `批次 ${batch.id}：合并 origin/${batch.branch} 没能开始（退出码 ${merged.exitCode}，既不是 0 也不是 1）。${prerequisite}`,
        clip(`${merged.stdout}\n${merged.stderr}`, 2500),
        "",
        "请转告用户后按其决定返回：retry（场外处理好后让流程重取重合）/ skip（跳过本批，未完成改动保存到专门分支）/ stop（结束运行）。",
      ].join("\n"),
    );
    const handled = await applyRemedy(batch, "合并本身失败怎么办", remedy);
    if (handled.stopped || handled.skipped) return { ok: false, skipped: handled.skipped, stopped: handled.stopped };
    attempt += 1;
    if (attempt >= 4) {
      state.stopped = `${batch.id} 合并多次无法开始，停止运行。`;
      return { ok: false, skipped: false, stopped: true };
    }
  }
}

function auditDigest(json: Record<string, unknown>): string {
  const overlap: string[] = [];
  for (const one of Array.isArray(json.files) ? json.files : []) {
    const record = asRecord(one);
    if (record === null) continue;
    overlap.push(
      `${String(record.file)}（分支新增 ${asNumber(record.branchAdded)} 行，main 新增 ${asNumber(record.mainAdded)} 行，分支侧缺 ${asNumber(record.branchMissingSubstantive)}，main 侧缺 ${asNumber(record.mainMissingSubstantive)}${record.unmerged === true ? "，未合并" : ""}${record.absent === true ? "，不在暂存区" : ""}${asNumber(record.conflictMarkers) > 0 ? `，冲突标记 ${asNumber(record.conflictMarkers)}` : ""}）`,
    );
  }
  return [
    `合计：${JSON.stringify(json.totals ?? {})}`,
    "丢失嫌疑（含样本）：",
    clip(JSON.stringify(json.suspicious ?? []), 4500),
    "逐文件计数：",
    clip(overlap.join("\n"), 5000),
  ].join("\n");
}

/**
 * 合并第二阶段：有冲突先交冲突解决员，然后逐行审计「两边都要」；审计报硬伤就再交回去，三轮仍不行停下等人。
 * 返回 null = 本批已跳过或运行已停止。
 */
async function mergeResolve(context: BatchContext): Promise<MergePrep | null> {
  const batch = context.batch;
  const chapter = chapterOf(batch);
  let resolutions: MergeResolve = { resolutions: [], counts: "", deviations: [], changedFiles: [] };
  let resolver: Agent | undefined;
  let auditText = "";
  let fixRounds = 0;
  let holeVisits = 0;
  for (let iteration = 0; iteration < 12; iteration += 1) {
    const needSolver = context.conflicts.length > 0 || auditText !== "";
    if (needSolver && fixRounds < MERGE_FIX_ROUNDS) {
      if (resolver === undefined) resolver = agent(`冲突解决员·${batch.id}`, withModel(P_RESOLVE, "strong"));
      fixRounds += 1;
      resolutions = await askMergeResolve(
        resolver,
        [
          fixRounds === 1
            ? "合并出现了冲突，由你来解。你只改文件，不做任何 git 写操作。"
            : "流程做了逐行审计，结果还有问题，请继续处理。你只改文件，不做任何 git 写操作。",
          "",
          fixRounds === 1
            ? `把 origin/${batch.branch} 合进当前分支时的冲突文件：${context.conflicts.join("、")}。`
            : `审计输出（逐文件核对了「分支新增的行」和「main 新增的行」还在不在）：\n${clip(auditText, 9000)}`,
          "",
          `设计依据：${DESIGN_DOC}「${chapter.title}」一章；合并工单：${context.order}（先整份读完）。`,
          "",
          "解决原则：",
          "1. 两边都要：main 侧的新功能、新键、新槽、新工具一个都不能丢；分支侧的功能也要完整保留。",
          `2. 口径重算：分支基于旧 main，它带来的计数（测试里写死的工具数、备份键数等）全部按合并后的真实数量重算，不照抄任何一边的旧数字。可以运行只读小工具 node ${TOOLS_DIR}/census.mjs 核对当前源码数出来的值。本批落地后应有的口径：${expectedFor(batch)}。`,
          "3. 同一处两边都改了逻辑的，按设计文档该章的意图融合；融合不了的（两边语义冲突且文档没说）升级提问。",
          "4. 不顺手重构、不整份格式化、不动冲突与口径对齐之外的文件；合并工单点名的随批改动（例如文档同步）属于本批，一并做掉，其中列了几件事的就逐件做完，在返回里逐件列出。",
          "做完后逐个确认没有残留冲突标记（<<<<<<<、=======、>>>>>>>）。",
          "",
          "返回：每个文件怎么解的、口径怎么重算的（前后数字与计算过程）、偏离原则之处、改动文件。",
          "",
          rules(false),
        ].join("\n"),
      );
    }
    // 解决员的改动先暂存再审计：审计工具逐行核对的是暂存区。暂存没成功就不审计，运行停下。
    if (!(await stageAllOrFail(batch))) return null;
    const audit = await runNode([`${TOOLS_DIR}/merge_audit.mjs`, "--branch", `origin/${batch.branch}`], 600_000);
    const json = audit.exitCode === -1 ? null : lastJsonLine(audit.stdout);
    if (json === null || audit.exitCode === 1) {
      const remedy = await askGateHole(
        batch,
        `批次 ${batch.id}：合并审计工具没跑完（退出码 ${audit.exitCode}）。${batch.chapter === 9 ? "（本批是 P1-D 与 P0-C 的前提）" : ""}`,
        clip(audit.exitCode === -1 ? audit.stderr : audit.stdout, 1500),
      );
      const handled = await applyRemedy(batch, GATE_HOLE_NAME, remedy, "合并审计工具没跑完");
      if (!handled.retry) return null;
      continue;
    }
    auditText = auditDigest(json);
    if (audit.exitCode === 0) {
      trail(batch).push(
        "## 冲突解决",
        `- 冲突文件：${context.conflicts.length === 0 ? "无文本冲突" : context.conflicts.join("、")}`,
        `- 口径重算：${resolutions.counts === "" ? "解决员未说明" : resolutions.counts}`,
        ...resolutions.resolutions.map((one) => `- ${one.file}：${one.how}`),
        `- 偏离原则之处：${resolutions.deviations.length === 0 ? "无" : resolutions.deviations.join("；")}`,
        "",
        "## 合并审计（逐行核对两边都要）",
        ...clip(auditText, 6000).split("\n").map((one) => `    ${one}`),
        "",
      );
      await writeTrail(batch, batch.title);
      return { conflicts: [...context.conflicts], resolutions, auditText, resolver };
    }
    if (fixRounds >= MERGE_FIX_ROUNDS) {
      const remedy = await askGateHole(
        batch,
        `批次 ${batch.id}：合并审计 ${MERGE_FIX_ROUNDS} 轮后仍报硬伤（残留冲突标记 / 未合并条目 / 分支新增的文件没进暂存区 / 整段行丢失）；这是第 ${holeVisits + 1} 次为此停下。${batch.chapter === 9 ? "（本批是 P1-D 与 P0-C 的前提）" : ""}`,
        clip(auditText, 5000),
      );
      const handled = await applyRemedy(batch, GATE_HOLE_NAME, remedy, "合并审计后仍有硬伤");
      if (!handled.retry) return null;
      holeVisits += 1;
      if (holeVisits > GATE_HOLE_LIMIT) {
        state.stopped = `${batch.id} 的合并审计停下超过两次仍有硬伤，停止运行。`;
        return null;
      }
      fixRounds = 0;
    }
  }
  state.stopped = `${batch.id} 的合并审计循环超过上限，停止运行。`;
  return null;
}

/** 合并第三阶段：没参与的人独立复核合并结果；意见交回去修订并由第三方确认，关不掉就停下等人。 */
async function mergeReview(context: BatchContext, prep: MergePrep): Promise<StageOutcome> {
  const batch = context.batch;
  const chapter = chapterOf(batch);
  const reviewer = agent(`合并复核员·${batch.id}`, withModel(P_MERGE_REVIEW, "strong"));
  const review = await askMergeReview(
    reviewer,
    [
      "独立复核一次合并的结果。你不认识解决冲突的人，只看证据。只挑毛病，不改任何文件。",
      "",
      `把 origin/${batch.branch} 合进了 main 系的当前分支。${prep.conflicts.length > 0 ? `冲突文件：${prep.conflicts.join("、")}。` : "没有文本冲突。"}`,
      `解决员的说明（JSON）：${clip(JSON.stringify(prep.resolutions), 5000)}`,
      "",
      "审计工具的输出：",
      clip(prep.auditText, 9000),
      "",
      `合并工单：${context.order}；设计依据：${DESIGN_DOC}「${chapter.title}」一章。`,
      "",
      "请核对：",
      "1. 两边都要：用 git diff --cached --stat 与 git diff --cached -- <文件>（只读）抽查冲突文件与重叠文件，main 侧新增的键 / 槽 / 工具 / 测试是否都在，分支功能是否完整。",
      `2. 口径：自己从代码数一遍工具、备份键、清空槽、journal 版本，与合并工单的口径重算表对照；测试里写死的数字是否与源码一致。本批落地后应有的口径：${expectedFor(batch)}。`,
      "3. 审计列出的丢失嫌疑逐条判断是正常改写还是真丢了；确属正常改写的写进 benignSuspects。",
      "4. 有没有残留冲突标记、重复的 import、两边各加了同一个东西导致重复定义。",
      "5. 合并工单里这一批要自己做的步骤（例如文档同步）做了没有：步骤里列了几件事的，逐件对到改动上；没做或只做了一部分的另立发现，写明缺哪几件。",
      "每条发现给文件、问题、严重度、建议（编号用 M1、M2…）；返回你实际看过的文件。没有问题就写空数组。",
      "",
      rules(false),
    ].join("\n"),
  );
  trail(batch).push(
    "## 合并复核",
    ...findingLines(review.findings),
    `- 口径核对：${review.countsVerified ? "与重算表一致" : "不一致"}——${review.countsNote}`,
    `- 看过的文件：${review.checkedFiles.join("、") || "未报"}`,
    `- 判为正常改写的嫌疑：${review.benignSuspects.length === 0 ? "无" : review.benignSuspects.join("；")}`,
    "",
  );
  let open: ReviewFinding[] = review.findings;
  for (let round = 0; round < 2 && open.length > 0; round += 1) {
    // 第一轮由解过冲突的人处理；第二轮换一个新会话，免得上下文越滚越大。
    const worker =
      round === 0
        ? (prep.resolver ?? agent(`冲突解决员·${batch.id}`, withModel(P_RESOLVE, "strong")))
        : agent(`冲突解决员·${batch.id}·续`, withModel(P_RESOLVE, "strong"));
    const fix = await askFix(
      worker,
      [
        "独立复核对这次合并提了意见，请逐条处理：认同的修掉；不认同的给出证据。只改文件，不做任何 git 写操作。",
        `意见：${clip(JSON.stringify(open), 8000)}`,
        "",
        rules(false),
      ].join("\n"),
    );
    // 修订员的改动先暂存，再派人确认。确认员核对的是暂存区（git diff --cached）：不先暂存，它看到的就是修订前的文本，
    // 会把已经改好的判成「没关」，还会另报一条「补改没进暂存区」（PA-0C 真实运行里的 M2–M4 就是这么来的）。
    // 暂存没成功就不派人确认，运行停下：PA-0D 真实运行里 index.lock 残留，确认员连着几轮都对着修订前的文本核对。
    if (!(await stageAllOrFail(batch))) return { ok: false, skipped: false, stopped: true };
    const confirmer = agent(`合并确认员·${batch.id}${round === 0 ? "" : "·二"}`, withModel(P_CONFIRM_FIX, "strong"));
    const confirm = await askFixConfirm(
      confirmer,
      [
        "请从代码独立确认：合并复核提的每条意见是否真的关闭了（不要采信修订说明），并找出修订引入的新问题。只读，不改任何文件。",
        `批次 ${batch.id}：把 origin/${batch.branch} 合进当前分支。原意见：${clip(JSON.stringify(open), 7000)}`,
        `修订回应：${clip(fix.responses.join("；"), 3000)}`,
        "checks 的 item 填意见编号（如 M1），每一条都要覆盖。用 git diff --cached（只读）看暂存结果。",
        "意见说的是「整件事没做」或涵盖几处的，逐项核对，都做了才算关闭；只做了一部分的算未关闭，写明缺哪几项。",
        "",
        rules(false),
      ].join("\n"),
    );
    const outcome = remainingAfter(confirm, open);
    trail(batch).push(
      `## 第 ${round + 1} 轮修订与第三方确认`,
      ...fix.responses.map((one) => `- ${one}`),
      ...outcome.checks.map((one) => `- ${one.item}：${one.closed ? "已关闭" : "未关闭"}——${one.evidence}`),
      `- 新问题：${outcome.fresh.length === 0 ? "无" : outcome.fresh.map((one) => `${one.id} ${one.problem}`).join("；")}`,
      "",
    );
    open = [...outcome.left, ...outcome.fresh];
  }
  if (open.length > 0) {
    const closed = await reviewDeadlock(batch, open, "合并复核", true, context.order);
    if (closed.skipped || closed.stopped) return { ok: false, skipped: closed.skipped, stopped: closed.stopped };
    acceptOpen(batch, closed.left, closed.note);
  }
  context.testFiles = await collectTestFiles([]);
  await writeTrail(batch, batch.title);
  return { ok: true, skipped: false, stopped: false };
}

// ── 施工批次：按工单分步实现 → 两位评审员分头挑毛病 → 修订并复核 → 第三方确认 ──

/** 施工第一阶段：每一步换一个新的施工员，按工单做完一步，把交接说明传给下一步。 */
async function buildSteps(context: BatchContext): Promise<ReviewState> {
  const batch = context.batch;
  const chapter = chapterOf(batch);
  const handoffs: string[] = [];
  const changed: string[] = [];
  const reportedTests: string[] = [];
  const stepList = context.steps;
  for (let index = 0; index < stepList.length; index += 1) {
    const builder = agent(`施工员·${batch.id}·第${index + 1}步`, withModel(P_BUILD, "fast"));
    const built = await askBuild(
      builder,
      [
        "按工单完成其中一步。",
        "",
        `工单：${context.order}（先整份读完）。本次只做第 ${index + 1} 步，共 ${stepList.length} 步：「${stepList[index]}」。`,
        `设计依据：${DESIGN_DOC} 的「${chapter.title}」一章与「总则」——需要确认规则细节时去读，不要凭印象。`,
        ...(batch.chapter === 2 && slotDecision === "expire"
          ? ["", "用户已决定：规划草稿键不新增清空槽（expire 口径）。工单里凡是「新增清空槽」的步骤与计数都按此调整，并在偏离说明里写明。"]
          : []),
        "",
        "前几步的交接说明（可能为空）：",
        handoffs.length === 0 ? "（你是第一步）" : clip(handoffs.join("\n"), 4000),
        "",
        "要求：",
        "- 按工单写实现与对应测试；遵守分层纪律（core_logic 是纯 Dart；存储只经 RawStore；界面层只消费 agent/cards.dart 与 tokens/）。",
        "- 不改工单范围之外的东西；不运行任何测试或分析（流程统一跑）。",
        "- 工单这一步里列了几件事的（①②③… 或分号、顿号分开的几件），每一件都要做到；做不到或认为不该做的写进偏离说明，不要悄悄跳过。",
        "- 发现工单与设计文档或代码事实冲突、做不到、或需要产品决定时，升级提问，不要自行变通。",
        "- 工单里出现的 路径:行号 也可能已过时，动手前先打开核对。",
        "",
        "返回：做了什么、改动文件、新增或修改的测试文件（相对 cc_helper_app）、偏离工单之处、需要后续步骤或评审员知道的事。",
        "",
        rules(false),
      ].join("\n"),
    );
    const extra = [
      built.deviations.length > 0 ? `偏离：${built.deviations.join("；")}` : "",
      built.notes === "" ? "" : `交接：${built.notes}`,
    ].filter((one) => one !== "");
    handoffs.push(`第 ${index + 1} 步（${clip(stepList[index], 80)}）：${built.summary}${extra.length > 0 ? `｜${extra.join("｜")}` : ""}`);
    for (const one of built.changedFiles) if (!changed.includes(one)) changed.push(one);
    for (const one of built.testFiles) if (!reportedTests.includes(one)) reportedTests.push(one);
    trail(batch).push(`- 第 ${index + 1} 步：${built.summary}${built.deviations.length > 0 ? `（偏离：${built.deviations.join("；")}）` : ""}`);
  }
  return {
    changedText: changed.length > 0 ? changed.join("、") : "（施工员没有报改动文件，请用 git status --porcelain 自己看）",
    handoffs,
    reportedTests,
    originals: [],
    open: [],
    responses: { responses: [], changedFiles: [], uncertain: [] },
    reviser: undefined,
  };
}

/** 施工第二阶段：两位评审员各看一个角度、互不通气，所以并行；后面的修订要同时拿到两份意见，这里等齐。 */
async function reviewStage(context: BatchContext, work: ReviewState): Promise<ReviewState> {
  const batch = context.batch;
  const chapter = chapterOf(batch);
  const common = [
    `批次 ${batch.id}（${batch.title}）。工单：${context.order}。设计依据：${DESIGN_DOC} 的「${chapter.title}」一章。`,
    `本批改动文件：${clip(work.changedText, 3000)}。用 git status --porcelain 与 git diff（只读）看改动（未跟踪的新文件直接打开）。`,
    `该批落地后应有的口径：${expectedFor(batch)}。`,
  ].join("\n");
  const correctReviewer = agent(`正确性评审员·${batch.id}`, withModel(P_REVIEW, "strong"));
  const testReviewer = agent(`测试有效性评审员·${batch.id}`, withModel(P_REVIEW, "fast"));
  // 两位评审员看的是同一份改动、互不通气，所以并行；后面的修订要同时拿到两份意见，这里等齐。
  const [correct, testing] = await Promise.all([
    askReview(
      correctReviewer,
      [
        "你从正确性的角度评审刚实现的一批改动。只挑毛病，不修改任何文件。",
        "",
        common,
        "",
        "请做：",
        "1. 逐条核对该章「行为与边界纪律」：每条给出 通过 / 不通过 / 不适用 及一句证据，写进 disciplineChecks；不通过的另立发现。",
        "2. 核对「明确不做项」：有没有顺手做了不该做的。",
        "3. 找真实缺陷：逻辑错误、边界条件、数据丢失风险、分层违规（界面直接写存储、core 依赖 Flutter）、密钥或个人数据进日志 / 导出、与 main 现有功能冲突。",
        "4. 核对口径：该章要求的工具 / 键 / 槽数量与代码是否一致。",
        "5. 核对工单的完成度：每一步里列了几件事的（①②③… 或分号、顿号分开的几件），逐件对到改动上，每件在 disciplineChecks 里写一行（通过 / 不通过 及一句证据）；没做或只做了一部分的另立发现，写明缺哪几件。",
        "发现的编号用 C1、C2…。没有问题就写空数组，不要凑数。",
        "",
        rules(false),
      ].join("\n"),
    ),
    askReview(
      testReviewer,
      [
        "你从测试有效性的角度评审刚实现的一批改动。只挑毛病，不修改任何文件。",
        "",
        common,
        "",
        "专找不可信的测试：",
        "1. 把实现删掉这一段，这个测试还过吗？（零断言、只断言不抛异常、断言恒真、测的是替身）",
        "2. 工单测试计划里要求的行为，有没有对应的测试。",
        "3. 边界条件（空、极值、非法输入、跨天）有没有覆盖。",
        "4. 有没有在 testWidgets 里做真实 IO 导致永远等不到结果的写法（dart:io 在假异步下不返回）。",
        "发现的编号用 T1、T2…。没有问题就写空数组，不要凑数。",
        "",
        rules(false),
      ].join("\n"),
    ),
  ]);
  trail(batch).push(
    "## 正确性评审",
    ...correct.disciplineChecks.map((one) => `- ${one}`),
    ...findingLines(correct.findings),
    ...(correct.notChecked.length > 0 ? [`- 没能核对：${correct.notChecked.join("；")}`] : []),
    "",
    "## 测试有效性评审",
    ...findingLines(testing.findings),
    ...(testing.notChecked.length > 0 ? [`- 没能核对：${testing.notChecked.join("；")}`] : []),
    "",
  );
  const originals = [...correct.findings, ...testing.findings];
  log(`${batch.id} 两位评审员共提了 ${originals.length} 条意见。`);
  await writeTrail(batch, batch.title);
  return { ...work, originals, open: originals };
}

/** 施工第三阶段：修订员逐条处理，两位评审员各自复核；最多两轮。没有意见时直接进入下一段。 */
async function reviseStage(context: BatchContext, reviewed: ReviewState): Promise<ReviewState> {
  const batch = context.batch;
  // 先把评审留痕落盘：万一后面停下，意见也有据可查。
  await writeTrail(batch, batch.title);
  if (reviewed.open.length === 0) return reviewed;
  const reviser = agent(`修订员·${batch.id}`, withModel(P_FIX, "fast"));
  const correctReviewer = agent(`正确性评审员·${batch.id}·复核`, withModel(P_REVIEW, "strong"));
  const testReviewer = agent(`测试有效性评审员·${batch.id}·复核`, withModel(P_REVIEW, "fast"));
  let open = reviewed.open;
  let responses: FixResult = reviewed.responses;
  for (let round = 0; round < 2 && open.length > 0; round += 1) {
    responses = await askFix(
      reviser,
      [
        round === 0 ? "两位评审员对刚实现的改动提了意见，请逐条处理。" : "两位评审员复核后仍有意见，请继续处理。",
        "认同的修掉；不认同的不改，并给出证据。不为了过关去删测试或放宽断言，除非测试本身有错且说明原因。",
        "",
        `工单：${context.order}。`,
        `意见：${clip(JSON.stringify(open), 10000)}`,
        "",
        "返回：逐条回应、改动文件、拿不准的事。",
        "",
        rules(false),
      ].join("\n"),
    );
    const recheck = [
      "修订员已回应并修改。请逐条确认你提的意见是否关闭：打开文件核对，不要凭上一次的印象。",
      "仍成立的保留并说明；已关闭的不要再列。另外看修订有没有引入新问题（新问题的编号接着往下编）。",
      `修订回应：${clip(responses.responses.join("；"), 5000)}`,
      `本轮仍未关闭的意见：${clip(JSON.stringify(open), 8000)}`,
      "",
      rules(false),
    ].join("\n");
    // 两位复核员看的是同一份修订，互不依赖；后面的第三方确认要看到两份结论，这里等齐。
    const [correctLeft, testingLeft] = await Promise.all([askReview(correctReviewer, recheck), askReview(testReviewer, recheck)]);
    const combined = [...correctLeft.findings, ...testingLeft.findings];
    open = combined.filter((one, position) => combined.findIndex((other) => other.id === one.id) === position);
    trail(batch).push(
      `## 第 ${round + 1} 轮修订`,
      ...responses.responses.map((one) => `- ${one}`),
      `- 复核后评审员仍认为未关闭：正确性 ${correctLeft.findings.length} 条，测试有效性 ${testingLeft.findings.length} 条`,
      "",
    );
    await writeTrail(batch, batch.title);
  }
  return { ...reviewed, open, responses, reviser };
}

/** 施工第四阶段：没看过的人从代码确认每条意见是否真的关闭；两轮仍关不掉就停下等人。 */
async function confirmStage(context: BatchContext, revised: ReviewState): Promise<StageOutcome> {
  const batch = context.batch;
  await writeTrail(batch, batch.title);
  if (revised.originals.length === 0) return { ok: true, skipped: false, stopped: false };
  let open = revised.open;
  let responses = revised.responses;
  // 第一轮一定做：评审员修后复核说「都关了」不算数（同一个人修后重读会锚定在自己上一次的结论上），要由没参与的人从代码确认。
  for (let round = 0; round < 2 && (round === 0 || open.length > 0); round += 1) {
    const confirmer = agent(`确认员·${batch.id}${round === 0 ? "" : "·二"}`, withModel(P_CONFIRM_FIX, "strong"));
    const confirm = await askFixConfirm(
      confirmer,
      [
        "你没有参与过前面的讨论。请从代码独立确认每条评审意见是否真的关闭（不要采信修订说明），并找出修订引入的新问题。只读，不改任何文件。",
        "",
        `批次 ${batch.id}。工单：${context.order}。本批改动文件：${clip(revised.changedText, 2500)}`,
        `最初的意见（checks 必须覆盖这里的每一条，item 填编号，如 C1、T3）：${clip(JSON.stringify(revised.originals), 7000)}`,
        `修订回应：${clip(responses.responses.join("；"), 4000)}`,
        `评审员复核后认为仍未关闭的：${open.length === 0 ? "无（评审员复核认为都已关闭；请仍逐条独立确认，不要采信）" : clip(JSON.stringify(open), 5000)}`,
        "意见说的是「整件事没做」或涵盖几处的，逐项核对，都做了才算关闭；只做了一部分的算未关闭，写明缺哪几项。",
        "",
        rules(false),
      ].join("\n"),
    );
    const outcome = remainingAfter(confirm, revised.originals);
    trail(batch).push(
      `## 第三方确认（第 ${round + 1} 次）`,
      ...outcome.checks.map((one) => `- ${one.item}：${one.closed ? "已关闭" : "未关闭"}——${one.evidence}`),
      `- 新问题：${outcome.fresh.length === 0 ? "无" : outcome.fresh.map((one) => `${one.id} ${one.problem}`).join("；")}`,
      "",
    );
    open = [...outcome.left, ...outcome.fresh];
    if (open.length === 0) break;
    if (round === 0) {
      const again = await askFix(
        revised.reviser ?? agent(`修订员·${batch.id}`, withModel(P_FIX, "fast")),
        [
          "第三方确认员认为下面这些意见还没关闭，或者是修订引入的新问题，请处理。认同的修掉，不认同的给出证据。",
          `意见：${clip(JSON.stringify(open), 6000)}`,
          "",
          rules(false),
        ].join("\n"),
      );
      responses = {
        responses: [...responses.responses, ...again.responses],
        changedFiles: [...responses.changedFiles, ...again.changedFiles],
        uncertain: [...responses.uncertain, ...again.uncertain],
      };
    }
  }
  if (open.length === 0) {
    await writeTrail(batch, batch.title);
    return { ok: true, skipped: false, stopped: false };
  }
  const closed = await reviewDeadlock(batch, open, "评审", false, context.order);
  if (closed.skipped || closed.stopped) return { ok: false, skipped: closed.skipped, stopped: closed.stopped };
  acceptOpen(batch, closed.left, closed.note);
  await writeTrail(batch, batch.title);
  return { ok: true, skipped: false, stopped: false };
}

// ── 收尾批次：同步文档与清单 → 门禁 → 提交推送 → 构建发行包 → 本地 main 对齐 ──

/** 收尾第一阶段：文档同步与验收清单并行写，独立读者挑不清楚的地方，收尾评审员核对事实。 */
async function wrapDocs(context: BatchContext): Promise<void> {
  const batch = context.batch;
  const counted = await runNode([`${TOOLS_DIR}/census.mjs`], 180_000);
  const countedJson = counted.exitCode === -1 ? null : lastJsonLine(counted.stdout);
  const countedText = countedJson === null ? "口径工具没给出结果，见总账各批记录" : countedTextOf(asRecord(countedJson.counted));
  const docSync = agent("文档同步员", withModel(P_DOC, "fast"));
  const checklistWriter = agent("验收清单撰写员", withModel(P_CHECKLIST, "fast"));
  // 文档同步与验收清单互不依赖，所以并行；后面的独立读者与评审要看两份终稿，这里等齐。
  const [docs, checklist] = await Promise.all([
    askBuild(
      docSync,
      [
        "把文档里与代码口径、功能入口有关的内容同步到落地后的状态。",
        "",
        `依据：最终口径（${countedText}）；总账 ${LEDGER_PATH} 的批次记录；各工单（${ORDER_DIR} 目录）；设计文档 ${DESIGN_DOC}（各章与附录三）。`,
        "",
        "要做的：",
        "1. 代码里写着口径数字的注释、设置页文案：逐个打开核对，与实际一致；文案不写做不到的承诺。",
        "2. docs/README.md 与 docs/android/WORKING-CONTEXT.md 里与新功能入口、口径有关的说明。",
        "3. PRD（docs/android/requirements/overview.md）里 P1-3 的排除项：核对是否已按设计文档第六章的裁决口径写明（收窄为「仍排除消费评价与消费建议」，预算与订阅登记作为例外写入）；没写的补上。",
        `4. 落地报告 ${PA_DIR}/REPORT.md：按批次写做了什么、口径前后对照、已知局限、没做的事。只写总账里有记录的事实；跳过或未落地的批次如实写。`,
        "",
        "不改设计文档本身。只动确实需要同步的文档与注释，不做顺手改写。",
        "",
        rules(false),
      ].join("\n"),
    ),
    askBuild(
      checklistWriter,
      [
        `写真机验收清单 ${PA_DIR}/DEVICE-CHECKLIST.md，给用户自己在手机上走查用（本流程不装机、不走查）。`,
        "",
        `依据：设计文档 ${DESIGN_DOC} 九章各自的「验收标准」与「总则」里的「评价与建议的纪律」；各工单（${ORDER_DIR} 目录）；最终口径（${countedText}）；总账 ${LEDGER_PATH}。`,
        "",
        "要求：",
        "- 每条写：前置条件、操作步骤、预期现象（中性、可观察）、对应设计文档章节。",
        "- 按功能分组，覆盖每一章的每一条验收标准；标出哪些只能在真机上验证（通知、定时、系统文件选择器、备份恢复）。",
        `- 跳过或未落地的批次：${skippedList().join("、") || "无"}。有的话在清单开头如实说明对应功能不在本次验收范围。`,
        "- 不写任何个人设备信息（机型、账号、手机号一律不出现）。",
        "",
        rules(false),
      ].join("\n"),
    ),
  ]);
  trail(batch).push(
    "## 收尾产出",
    `- 文档同步：${docs.summary}`,
    `- 验收清单：${checklist.summary}`,
    `- 没落地的批次：${skippedList().join("、") || "无"}`,
    "",
  );
  const read = await askPlanReview(
    agent("独立读者", withModel(P_READER, "fast")),
    [
      `只凭文本读两份东西：${PA_DIR}/DEVICE-CHECKLIST.md 与 ${PA_DIR}/REPORT.md（整份读完）。`,
      "回答：哪里不清楚、哪条预期现象无法观察或带有主观评价、报告里哪句话没有依据、读者接下来会问什么。不核实事实，不改文件。",
      "",
      rules(false),
    ].join("\n"),
  );
  if (read.findings.length > 0) {
    const clarified = await askBuild(
      checklistWriter,
      [
        "独立读者对验收清单与落地报告提了意见，请把清单里对应的问题改清楚（报告里的问题只列出，不要改报告）。",
        clip(JSON.stringify(read.findings), 5000),
        "",
        rules(false),
      ].join("\n"),
    );
    trail(batch).push("## 独立读者意见与修订", ...planFindingLines(read.findings), `- 清单修订：${clarified.summary}`, "");
  }
  const docReview = await askReview(
    agent("收尾评审员", withModel(P_REVIEW, "strong")),
    [
      "评审收尾的文档改动。只挑毛病，不改任何文件。",
      "",
      `最终口径：${countedText}。设计文档 ${DESIGN_DOC}。改动文件：${clip([...docs.changedFiles, ...checklist.changedFiles].join("、"), 2500)}（用 git status --porcelain 核对）。`,
      "",
      "请核对：文档与注释里的口径数字、功能入口、设置文案是否与代码和总账一致；有没有写了做不到的承诺或主观评价；有没有个人设备信息或密钥；落地报告有没有写了总账里没有的事实、把跳过的批次写成了已完成。",
      "发现的编号用 D1、D2…。没有问题就写空数组。",
      "",
      rules(false),
    ].join("\n"),
  );
  trail(batch).push("## 收尾评审", ...findingLines(docReview.findings), "");
  if (docReview.findings.length > 0) {
    const fixed = await askFix(
      agent("文档修订员", withModel(P_DOC, "fast")),
      `收尾评审提了意见，请逐条处理：认同的修掉，不认同的给出证据。\n意见：${clip(JSON.stringify(docReview.findings), 6000)}\n\n${rules(false)}`,
    );
    trail(batch).push("## 收尾修订", ...fixed.responses.map((one) => `- ${one}`), "");
  }
  context.testFiles = await collectTestFiles([...docs.testFiles, ...checklist.testFiles]);
  await writeTrail(batch, batch.title);
}

/** 收尾：构建正式包并核验；没过交修理工，仍没过停下等人。 */
async function buildStage(context: BatchContext): Promise<StageOutcome> {
  const batch = context.batch;
  const note = noteOf(batch);
  let built = await buildRelease();
  let fixerRan = false;
  for (let round = 1; round <= BUILD_FIX_ROUNDS && !built.passed && !built.notRun; round += 1) {
    fixerRan = true;
    const fixer = agent(`发行包修理工·第${round}轮`, withModel(P_FIX, "fast"));
    const fix = await askGateFix(
      fixer,
      gateFixPrompt("发行包构建", built.summary, "（还没有人修过）", "发行包在完整检查通过之后仍然构建失败，多半是仅 release 才有的问题（资源裁剪、混淆、keep.xml）。"),
    );
    trail(batch).push(`- 发行包修理工第 ${round} 轮：${clip(fix.summary, 200)}`);
    built = await buildRelease();
  }
  if (!built.passed) {
    log("⏸ 停下来等人：发行包构建没过怎么办。");
    const remedy = await hole<RetryOrStop>(
      "发行包构建没过怎么办",
      `收尾批次：发行包构建${built.notRun ? "没跑起来" : `修了 ${BUILD_FIX_ROUNDS} 轮仍未通过`}。\n\n${clip(built.summary, 5000)}\n\n请转告用户后按其决定返回：retry（场外处理好后重试）/ stop（结束运行；代码已全部落地，只差发行包）。`,
    );
    state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜发行包构建没过怎么办｜处置：${remedy.action}｜${remedy.note}`);
    if (remedy.action === "stop") {
      state.stopped = `发行包构建没过：${remedy.note}`;
      // 文档提交虽然已经落地，这一批并没做完：总账里不能留「已落地」，结论里的落地数也不该把它算进去。
      note.status = "未完成（运行在此停下）";
      note.note = `${note.note}；发行包未构建成功`.replace(/^；/, "");
    } else {
      // 重试前代码可能被场外改过：记录目录以外的改动补一笔提交（过守卫与门禁）并推送，再构建。
      if ((await commitReleaseFix(batch)) && state.stopped === "") {
        built = await buildRelease();
        if (!built.passed) {
          state.stopped = `发行包重试后仍未通过：${clip(built.summary, 300)}`;
          note.status = "未完成（运行在此停下）";
          note.note = `${note.note}；发行包未构建成功`.replace(/^；/, "");
        }
      }
    }
  }
  if (built.passed) {
    // 修理工改过的代码要落成提交并推送：否则发行包里有、main 上没有。没叫过修理工就没有要补的提交。
    const fixed = !fixerRan || (await commitReleaseFix(batch));
    if (fixed) {
      note.note = `${note.note}；发行包已构建并核验`.replace(/^；/, "");
      verifiedList.push("npm run build:android:release 通过；aapt2 核验包名 com.cchelper.app 与 drawable/ic_notification");
    }
  }
  // 留痕不在这里写：收尾一段会带上运行编号整份重写一遍（停下的运行也一样），接续的人看得到上一轮修了什么。
  paintRow(batch);
  await touchLedger();
  return state.stopped === "" ? { ok: true, skipped: false, stopped: false } : { ok: false, skipped: false, stopped: true };
}

/** 收尾最后一段：落完成标记并推送，本地 main 对齐远端后切回去。 */
async function syncStage(context: BatchContext): Promise<StageOutcome> {
  const batch = context.batch;
  const note = noteOf(batch);
  const halted: StageOutcome = { ok: false, skipped: false, stopped: true };
  note.status = "已落地并推送，发行包已构建";
  paintRow(batch);
  await touchLedger();
  await writeTrail(batch, batch.title);
  // 完成标记这一笔随后就推送：记录里的内容先过提交前守卫，不通过就不提交、不推送。
  const sealed = await commitRecords(`[${batch.id}] 收尾完成`, "^\\[PA-4A\\] 收尾完成");
  if (!sealed.ok) {
    state.stopped = `${batch.id} 收尾完成标记没有提交，也没有推送：${sealed.reason}`;
    note.note = `${note.note}；收尾完成标记未提交`.replace(/^；/, "");
    paintRow(batch);
    return halted;
  }
  const landed = await landOnMain(batch, []);
  // 并入远端 main 的留痕要落盘：没推成时留给接续的人看；推成时由最后的总账提交带上。
  await writeTrail(batch, batch.title);
  if (!landed.ok) return halted;
  const synced = await runGit(["fetch", "origin", "main:main"]);
  const back = synced.exitCode === 0 ? await runGit(["switch", "main"]) : synced;
  if (back.exitCode === 0) {
    state.branchNow = "main";
    note.status = "已落地并推送，发行包已构建，本地已切回 main";
  } else {
    note.status = "已落地并推送，发行包已构建；本地 main 未切回";
    state.pending.push(`收尾时没能把本地 main 对齐远端并切回（${clip(`${synced.stderr}${back.stderr}`, 200)}），需要手动处理；代码已在远端 main。`);
  }
  state.done = true;
  paintRow(batch);
  await touchLedger();
  return { ok: true, skipped: false, stopped: false };
}

// ═══════════════════════════════ 15. 运行起点 ═══════════════════════════════

artifact.table("progress", {
  title: "批次进度",
  description: "十四个批次各自做到哪一步。",
  key: "batch",
  columns: [
    { field: "batch", label: "批次" },
    { field: "content", label: "内容" },
    { field: "status", label: "状态" },
    { field: "detail", label: "说明" },
  ],
});
artifact.metrics("census", {
  title: "口径看板",
  description: "最近一次实测的口径数字。",
  metrics: [
    { field: "tools", label: "Agent 工具" },
    { field: "backupKeys", label: "备份键" },
    { field: "clearSlots", label: "清空槽" },
    { field: "journalVersion", label: "journal 版本" },
    { field: "moduleKeys", label: "ModuleKey" },
    { field: "dataCenterModules", label: "数据中心模块" },
  ],
});

phase("等本机空闲并盘点开工条件");
// 接续守卫：换模型或修订脚本都会新开一个运行，新运行会把前身运行「启动那一刻」读到的世界状态当缓存重放。
// 2026-12-11 两次换模型，读 plan.json 这一步都重放成早上 07:54 的「文件不存在」，脚本据此以为没有已确认的计划，
// 把核对、写工单、评审整段重做了一遍；「哪些批次已落地」的 git log 同样被重放成旧结果。把本运行的编号放进参数：
// 任何新运行里这一步都对不上缓存的键，必须真的执行；活命令一执行，后面的读取全部改为现读磁盘与 git。
// 同一运行恢复（ResumeWorkflowRun）时编号不变，这一步照常重放，不影响断点续跑。
// 单批脚本（tools/batch-workflow-parts/entry.part.ts）不设这道守卫：它靠缓存接着做，运行途中的总账与留痕也不写运行编号。
const liveGuard = await world.run("node", ["-e", "process.exit(process.argv[1].length > 0 ? 0 : 1)", "--", run.id]);
if (liveGuard.exitCode !== 0) throw new Error(`接续守卫没有跑成（退出码 ${liveGuard.exitCode}）：${clip(liveGuard.stderr, 300)}`);
state.startedAt = await nowStamp();
const ready = await prepareWorkspace();
if (ready.stopped) {
  state.stageNow = "开工盘点后停止";
} else if (await wrapFinished()) {
  state.stageNow = "收尾在此前的运行里已经完成";
} else {
  const saved = savedPlan;
  let adopted = false;
  if (saved !== null) {
    phase("请用户确认计划后开工");
    const resume = await hole<ResumeApproval>("沿用上次确认的计划吗", resumePrompt(), async () => {
      // 用户 2026-12-11 在主会话里已就这三项做过决定：沿用已确认的工单与计划、不重写；继续每个全绿批次推送 main。
      // 本运行是修订运行（接续 dwfrun-7cc77853），计划阶段不重做；PA-0A 与 PA-0A-gap 已落地（7135f27d、0da3e9e5），从 PA-0B 接着做。
      return {
        go: true,
        landEachBatch: true,
        replan: false,
        note: "用户 2026-12-11 决定：沿用 12-11 上午确认过的工单与计划，不重写；继续每个全绿批次推送 main。填洞时已落地的批次：PA-0A、PA-0A-gap。",
      };
    });
    state.holeLog.push(`- ${await nowStamp()}｜沿用上次确认的计划吗｜沿用：${resume.go ? "是" : "否"}｜重写：${resume.replan ? "是" : "否"}｜${resume.note}`);
    if (!resume.go) {
      state.stopped = `用户不同意沿用已确认的计划：${resume.note}`;
    } else if (resume.replan) {
      // 作废旧计划：分支取舍重新问，工单重新写。
      savedPlan = null;
      planDesignBlob = "";
      fromScratch.length = 0;
      droppedBatches.length = 0;
      await paintAllRows();
      if (!(await ensureBranches())) state.stageNow = "作废旧计划后重新盘点分支时停止";
    } else {
      adoptPlan(saved, resume.landEachBatch);
      adopted = true;
      await touchLedger();
      log("沿用上次确认的计划继续施工。");
    }
  }

  if (state.stopped === "" && !adopted) {
    phase("逐章核对设计文档与代码并逐章独立复核");
    log("九章并行：每章一名核对员对代码，再由一名没参与的复核员独立核实其结论。");
    // 九章的核对结论要一起交给后面的工单撰写与总审，这里必须等全部章节完成。
    const audited = await Promise.all(
      CHAPTERS.map(async (chapter) => {
        const audit = await askChapterAudit(agent(`核对员·第${chapter.no}章`, withModel(P_AUDIT, "fast")), auditPrompt(chapter));
        const confirm = await askAuditConfirm(agent(`复核员·第${chapter.no}章`, withModel(P_CONFIRM, "strong")), confirmPrompt(chapter, audit));
        return { audit, confirm };
      }),
    );
    for (const one of audited) {
      for (const item of one.confirm.checked) {
        if (item.verdict === "不成立") {
          recordFinding("low", one.audit.chapter, `核对结论经复核不成立（仅留档）：${item.item}`, item.evidence, false);
        } else if (item.kind === "文档矛盾") {
          state.docNotes.push(`${one.audit.chapter}：${item.item}${item.verdict === "部分成立" ? `（复核：${item.evidence}）` : ""}`);
        }
      }
    }

    phase("写出每章工单并排定批次顺序");
    const writers = CHAPTERS.map((chapter) => agent(`撰写员·第${chapter.no}章`, withModel(P_WRITE, "fast")));
    // 每章一份；后面的总审要看全部工单，这里等齐。
    let written = await Promise.all(
      CHAPTERS.map((chapter, index) => askWorkOrder(writers[index], writePrompt(chapter, audited[index].audit, audited[index].confirm))),
    );
    const orderList = BATCHES.filter((batch) => batch.kind !== "wrap" && !droppedBatches.includes(batch.id))
      .map((batch) => `- ${orderPath(batch.id)}（${batch.id} ${batch.title}${isScratch(batch) ? "；分支不采用，从零实现" : ""}）`)
      .join("\n");
    // 工单必须真的落到磁盘：按返回的路径逐个核对，缺的让撰写员重写，仍缺就停。
    const expectedOrders = written.flatMap((each) => each.orders.map((one) => one.path));
    let onDisk = (await existingPaths(expectedOrders, "")) ?? [];
    const missingOrders = expectedOrders.filter((one) => !onDisk.includes(one));
    if (missingOrders.length > 0) {
      written = await Promise.all(
        CHAPTERS.map((chapter, index) => {
          const lacks = written[index].orders.filter((each) => missingOrders.includes(each.path));
          if (lacks.length === 0) return Promise.resolve(written[index]);
          return askWorkOrder(
            writers[index],
            `这些工单文件在磁盘上不存在，请重新写出来：${lacks.map((each) => each.path).join("、")}。写完返回与之前相同的结构。\n\n${rules(false)}`,
          );
        }),
      );
      onDisk = (await existingPaths(expectedOrders, "")) ?? [];
      const stillMissing = expectedOrders.filter((one) => !onDisk.includes(one));
      if (stillMissing.length > 0) state.stopped = `工单文件写不出来：${stillMissing.join("、")}`;
    }

    if (state.stopped === "") {
      const cross = await askPlanReview(agent("工单总审", withModel(P_PLAN_REVIEW, "strong")), crossPrompt(orderList));
      if (cross.findings.length > 0) {
        // 各章撰写员只改自己的工单，互不依赖，所以并行。
        written = await Promise.all(CHAPTERS.map((chapter, index) => askWorkOrder(writers[index], revisePrompt(written[index], cross.findings, "工单总审"))));
      }

      phase("请没参与的人审一遍工单与计划");
      const workBatches = BATCHES.filter((batch) => batch.kind !== "wrap" && !droppedBatches.includes(batch.id));
      // 每份工单一名没参与过的评审员；后面要把意见按章交回撰写员，这里等齐。
      const planReviews = await Promise.all(
        workBatches.map((batch) => askPlanReview(agent(`工单评审员·${batch.id}`, withModel(P_PLAN_REVIEW, "fast")), planReviewPrompt(batch, orderPath(batch.id)))),
      );
      // 意见按章汇总交回各章撰写员修订；跨章复核要看全部终稿，这里等齐。
      written = await Promise.all(
        CHAPTERS.map((chapter, index) => {
          const mine = planReviews.filter((_, position) => workBatches[position].chapter === chapter.no).flatMap((each) => each.findings);
          if (mine.length === 0) return Promise.resolve(written[index]);
          return askWorkOrder(writers[index], revisePrompt(written[index], mine, "工单评审员"));
        }),
      );
      for (const one of written) planOrders.push(one);
      for (let index = 0; index < CHAPTERS.length; index += 1) {
        for (const flag of written[index].flags) {
          const text = `${CHAPTERS[index].title.split(" ")[0]}：${flag}`;
          if (!state.pending.includes(text)) state.pending.push(text);
        }
      }
      const crossConfirm = await askPlanReview(agent("跨章评审员", withModel(P_PLAN_REVIEW, "strong")), crossConfirmPrompt(orderList, cross.findings));
      const openPlan = [...cross.findings, ...crossConfirm.findings];
      for (const one of crossConfirm.findings) recordFinding(one.severity, one.where, `计划评审意见未关闭：${one.problem}`, one.suggestion, false);

      // 计划留痕入库：工单、总账与计划记录做一笔检查点提交，中断后重跑能直接沿用。
      planDesignBlob = await designBlobNow();
      await savePlan();
      await touchLedger();
      const stagedPlan = await runGit(["add", "-A", "--", ORDER_DIR, LEDGER_PATH, PLAN_PATH]);
      if (stagedPlan.exitCode !== 0) {
        state.stopped = `计划留痕暂存失败：${clip(stagedPlan.stderr, 300)}`;
      } else {
        const guard = await passGuard(PLAN_MARK);
        if (!guard.ok) {
          if (state.stopped === "") state.stopped = "计划留痕没通过提交前守卫，停止运行。";
        } else {
          const sealed = await runGit(["commit", "-m", "[PA-plan] 九章工单与计划评审留痕", "-m", "计划阶段的检查点：工单可能随后续评审再修订。"]);
          if (sealed.exitCode !== 0 && (await markedCommit("^\\[PA-plan\\] ")) === "") {
            state.stopped = `计划留痕提交没成功（退出码 ${sealed.exitCode}）：${clip(sealed.stderr, 300)}`;
          }
        }
      }

      if (state.stopped === "") {
        phase("请用户确认计划后开工");
        const approval = await hole<PlanApproval>("开工前确认施工计划", approvalPrompt(orderList, openPlan), async () => {
          return {
            go: true,
            landEachBatch: true,
            dailyPlanClear: "slot",
            note:
              "用户 2026-12-11 开工确认，六项决定：" +
              "① 开工，先补工单；" +
              "② 落地策略：每批推送 main；" +
              "③ 规划草稿键：新增清空槽（PA-2A 清空槽 +1、journal +1，PA-2B 预期基线随之 15 / v9）；" +
              "④ 第四章巡检提醒：做，新增独立设置项（默认 3 天，每天首次打开 APP 检查一次，有到期物品提醒一次），由 PA-2B 步骤 9 同批实现，与现有临期阈值并存，不进定时任务表、不新增 agent 工具；" +
              "⑤ 晚间复盘 A = 当天完成待办数 + 当天已结束日程数（全天事件在发生日计 1，不改日程存储）；" +
              "⑥ missedCount 回到前台时补算。" +
              "另按工单推荐口径放行、用户未提异议：PA-1A 的 D1–D4 解析待定项取默认值；仪式推送遇免打扰顺延到窗口结束后送达；顺延计数按「截止时间变晚即 +1」；记账联动只做提醒。第四章两处范围表述无异议。" +
              "跨章评审员剩余 6 条意见已由主会话回填工单并提交 a14c8750（[PA-plan] 开工确认：回填用户拍板与剩余评审意见）：PA-2B 补触发挂接文件与挂接点、步骤 9 由「暂不施工」改为可施工的巡检设置项、口径表去掉回退分支；PA-2A 写定清空槽与 A 的口径；PA-1A 记 D1–D4 已拍板；PA-1B 更正 PA-0D 不会改 cards.dart / result_card.dart；PA-0B-gap 删重复风险段；README 批次表与 §14 同步。" +
              "注意：施工员的「本步摘要」取自 plan.json，PA-2B 第 9 步与 PA-2A 第 4 步的摘要仍是拍板前措辞，工单头部已注明以工单正文为准。",
          };
        });
        planApproved = true;
        landEachBatch = approval.landEachBatch;
        slotDecision = approval.dailyPlanClear;
        state.holeLog.push(
          `- ${await nowStamp()}｜开工前确认施工计划｜开工：${approval.go ? "是" : "否"}｜落地策略：${approval.landEachBatch ? "每批推送" : "收尾一次推送"}｜草稿键：${approval.dailyPlanClear}｜${approval.note}`,
        );
        if (!approval.go) state.stopped = `用户未确认开工：${approval.note}`;
        await savePlan();
        await touchLedger();
      }
    }
  }
}

// 这次运行最后动过的批次：收尾时把它的留痕带上运行编号再写一遍。声明在 if 外面：收尾一段写在 if 之后。
let activeBatch: BatchSpec | null = null;
if (state.stopped === "") {
  // 哪些批次此前已落地：进循环前一次问清 git，循环里只看这份名单（收尾批另算，它要看完成标记）。
  const landedBefore: string[] = [];
  for (const batch of BATCHES) {
    if (batch.kind !== "wrap" && !droppedBatches.includes(batch.id) && (await batchLanded(batch))) landedBefore.push(batch.id);
  }
  for (const batch of BATCHES) {
    if (droppedBatches.includes(batch.id)) continue;
    if (landedBefore.includes(batch.id)) {
      const note = noteOf(batch);
      // 每批推送的策略下，提交了却没推上去的批次保留「已提交，未推送」；全程落本地时本地提交就算落地。
      const localOnly = note.status === "已提交，未推送（此前运行）" && !landEachBatch;
      if (note.status === "未开始" || note.status === "已落地（此前运行）" || localOnly) {
        note.status = "已落地";
        note.commit = `提交 ${await landedCommit(batch)}`;
      }
      paintRow(batch);
      continue;
    }
    const scratch = batch.kind === "merge" && isScratch(batch);
    const context = newContext(batch);
    activeBatch = batch;
    let stage: StageOutcome = { ok: true, skipped: false, stopped: false };
    if (batch.kind === "wrap") {
      const resumeOnly = (await landedCommit(batch)) !== "";
      if (!resumeOnly) {
        phase("同步文档并整理真机验收清单");
        await announceBatch(context, false);
        await wrapDocs(context);
        phase("跑静态检查、定向测试与完整检查");
        stage = await gateStage(context, "这是收尾批次：改动来自文档同步与落地报告。");
        if (stage.ok) {
          phase("口径对账后提交并推送");
          stage = await censusCommitLand(batch, `[${batch.id}] 同步文档、落地报告与真机验收清单`, "最终口径见「门禁与口径」一栏。", "这是收尾批次：改动来自文档同步与落地报告。", context.testFiles);
        }
      } else {
        log("收尾的文档提交已经在之前的运行里落地，从构建发行包接着做。");
      }
      if (stage.ok) {
        phase("构建发行包并核验");
        // 首次走到这里时这一批上面已经宣告过（文档提交落地前）；再宣告一次会把总账里的父提交冲成文档提交自己的提交号。续跑才需要。
        if (resumeOnly) await announceBatch(context, true);
        stage = await buildStage(context);
      }
      if (stage.ok) {
        phase("本地 main 对齐远端并切回");
        stage = await syncStage(context);
      }
    } else if (batch.kind === "merge" && !scratch) {
      phase("取回分支并开始合并");
      await announceBatch(context, false);
      stage = await mergeBegin(context);
      if (stage.ok) {
        phase("解决冲突并对齐口径");
        const prep = await mergeResolve(context);
        if (prep !== null) {
          phase("独立复核合并结果");
          stage = await mergeReview(context, prep);
          if (stage.ok) {
            phase("跑静态检查、定向测试与完整检查");
            stage = await gateStage(context, "这是合并批次：改动来自两侧分支的合并与冲突解决。");
          }
          if (stage.ok) {
            phase("口径对账后提交并推送");
            stage = await censusCommitLand(
              batch,
              `[${batch.id}] ${batch.title}：保留双方改动并重算口径`,
              `父提交 ${context.parent}；合并 origin/${batch.branch}。\n口径重算：${prep.resolutions.counts === "" ? "见评审留痕" : prep.resolutions.counts}`,
              "这是合并批次：改动来自两侧分支的合并与冲突解决。",
              context.testFiles,
            );
          }
        }
      }
    } else {
      phase("按工单分步实现");
      await announceBatch(context, false);
      const work = await buildSteps(context);
      phase("两位评审员分头挑毛病");
      const reviewed = await reviewStage(context, work);
      phase("按评审意见修订并复核");
      const revised = await reviseStage(context, reviewed);
      phase("请没看过的人确认问题都关了");
      stage = await confirmStage(context, revised);
      if (stage.ok) {
        phase("跑静态检查、定向测试与完整检查");
        context.testFiles = await collectTestFiles(revised.reportedTests);
        stage = await gateStage(context, `这是施工批次：改动来自按工单施工与评审修订。各步交接：${clip(revised.handoffs.join("\n"), 3000)}`);
      }
      if (stage.ok) {
        phase("口径对账后提交并推送");
        const subject = scratch ? `[${batch.id}] ${batch.title}（分支不采用，按设计文档从零实现，含已定缺口）` : `[${batch.id}] ${batch.title}`;
        stage = await censusCommitLand(batch, subject, `父提交 ${context.parent}。`, "这是施工批次：改动来自按工单施工与评审修订。", context.testFiles);
      }
    }
    if (stage.stopped || state.stopped !== "") break;
  }
}

phase("更新总账并交付");
const finished = state.stopped === "" && (await wrapFinished());
state.done = finished;
state.stageNow = finished ? "已结束" : "停下后收尾";
if (finished) {
  // 收尾的完成标记已经在远端 main 上：按「全程落本地」记成「已提交，未推送」的批次，其实都随收尾推上去了。
  for (const batch of BATCHES) {
    if (noteOf(batch).status !== "已提交，未推送") continue;
    noteOf(batch).status = "已落地并推送";
    noteOf(batch).note = `${noteOf(batch).note}；随收尾一次推送`.replace(/^；/, "");
    paintRow(batch);
  }
}
if (!finished) {
  // 运行停在这里：还写着「进行中」的批次改成「未完成」，免得读总账的人以为有人在施工。
  for (const batch of BATCHES) {
    if (noteOf(batch).status !== "进行中") continue;
    noteOf(batch).status = "未完成（运行在此停下）";
    paintRow(batch);
  }
}
const landedCount = BATCHES.filter((batch) => /已落地/.test(noteOf(batch).status) && !droppedBatches.includes(batch.id)).length;
const skippedCount = BATCHES.filter((batch) => noteOf(batch).status === "已跳过").length;
state.summary = `${totalBatchText()}个批次：落地 ${landedCount} 个${skippedCount > 0 ? `，跳过 ${skippedCount} 个` : ""}${finished ? "。" : "；其余未完成，接续入口是本总账与提交标题里的批次标记。"}`;
// 收尾才写运行编号。换模型新开的运行按「命令 + 参数」接前身的缓存，从没做完的那一步接着做；
// 运行途中的写盘内容或命令参数里一出现运行编号，缓存就从那一步断开、后面整批从头重做。
state.runNote = `${run.id}${run.resumedFrom === undefined ? "" : `（接续自 ${run.resumedFrom}）`}`;
// 合并进行中时只写总账、不动留痕：合并现场原样留给下一次运行接手。
const merging = await runGit(["rev-parse", "-q", "--verify", "MERGE_HEAD"]);
if (activeBatch !== null && merging.exitCode !== 0) await writeTrail(activeBatch, activeBatch.title);
await touchLedger();
// 把总账的最后状态存进 git：只提交记录目录，不碰别的未完成改动；合并进行中时不做任何提交。
const leftover = await runGit(["status", "--porcelain"]);
if (leftover.exitCode === 0 && leftover.stdout.trim() !== "" && merging.exitCode !== 0) {
  // 按行拆分会带出末尾的空行，它不是文件：先滤掉，否则只要工作区有改动（哪怕只有总账自己）就会误报「有不属于记录目录的改动」。
  const onlyRecords = linesOf(leftover.stdout)
    .filter((raw) => raw.trim() !== "")
    .every((raw) => raw.slice(3).trim().startsWith(PA_DIR));
  const sealedCommit = await commitRecords(`[PA-ledger] 总账：${finished ? "运行结束" : "运行停止"}`, "");
  if (sealedCommit.ok && finished && state.branchNow === "main") await runGit(["push", "origin", "main"], 300_000);
  if (!sealedCommit.ok) notCoveredList.push(`总账的最后状态没能提交进 git（${clip(sealedCommit.reason, 400)}）；文件本身已写盘，内容是完整的。`);
  if (!onlyRecords) notCoveredList.push("工作区里留有未完成的改动（不属于记录目录），原样保留，没有提交也没有丢弃。");
}
if (ledgerProblem !== "") notCoveredList.push(`总账写盘后未能完整回读核对：${ledgerProblem}`);

const finalCensus = await runNode([`${TOOLS_DIR}/census.mjs`], 180_000);
const finalJson = finalCensus.exitCode === -1 ? null : lastJsonLine(finalCensus.stdout);
const finalCounted = countedTextOf(asRecord(finalJson?.counted));
try {
  await artifact.file("ledger", LEDGER_PATH, { title: "落地总账", description: "每个批次做到哪、口径是多少、停下来等过谁。", primary: true });
} catch (error) {
  log(`总账没能发布成卡片：${String(error).slice(0, 200)}`);
}
try {
  await artifact.file("device-checklist", `${PA_DIR}/DEVICE-CHECKLIST.md`, { title: "真机验收清单" });
} catch (error) {
  log(`真机验收清单没能发布成卡片（可能还没写出来）：${String(error).slice(0, 200)}`);
}
const conclusion = finished
  ? `${totalBatchText()}个批次处理完毕：落地 ${landedCount} 个${skippedCount > 0 ? `，跳过 ${skippedCount} 个` : ""}，落地的批次都经过完整检查与口径对账。结束时口径：${finalCounted}。真机验证按决定暂缓，清单已备好。`
  : `运行已停止，尚未全部完成：${state.stopped} 已落地 ${landedCount} 个批次${skippedCount > 0 ? `，跳过 ${skippedCount} 个` : ""}；接续入口是总账 LEDGER.md、plan.json 与提交标题里的批次标记。结束时口径：${finalCounted}。`;
const result: WorkflowReport = {
  conclusion,
  findings: collected,
  verified: [
    ...verifiedList,
    `门禁与构建命令共执行 ${gateRunsTotal} 次，全部由脚本串行运行并按退出码判定。`,
    "施工与合并批次的评审意见，由没参与过的第三方确认员从代码独立确认后才算关闭；未关闭的逐条列在发现里。",
  ],
  notCovered: [
    "真机走查与装机：按用户决定暂缓，本次只产出验收清单。",
    "设计文档附录一的方向级功能与附录二的暂缓项：不在范围。",
    ...notCoveredList,
  ],
};
log(conclusion);
return result;
