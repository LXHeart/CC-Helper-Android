/* zcode-workflow
description: "个人代理落地（每批一个工作流）· 合并批：把 args.batch 指定的功能分支合进工作分支：解决冲突并对齐口径，没参与的人独立复核，过门禁、口径对账后提交并推送 main。"
whenToUse: "排在前面的批次都已落地，要接着做一个合并批时。一次运行只做一批；跑完由主会话向用户汇报，等用户确认后再开下一批。"
args:
  batch:
    type: string
    description: "要做的批次号：PA-0A、PA-0B、PA-0C、PA-0D。"
    required: true
  skipped:
    type: string
    description: "之前的运行里按用户决定跳过、没有落地的批次号，多个用逗号隔开。不填则要求排在前面的批次全部已落地。"
*/

// 本文件由 tools/build_batch_workflows.mjs 装配生成，不要手改。
// 这一类的批次：PA-0A、PA-0B、PA-0C、PA-0D。共用逻辑逐字取自 workflow.dwf.ts，入口、派工看板、提问封装与停下来等人的几个函数取自 tools/batch-workflow-parts/。
// 改了任何一处来源就重新装配：node docs/development/personal-agent-2026-12-10/tools/build_batch_workflows.mjs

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

const DESIGN_DOC = "docs/android/requirements/personal-agent-design-2026-12-10.md";

const PA_DIR = "docs/development/personal-agent-2026-12-10";

const TOOLS_DIR = `${PA_DIR}/tools`;

const LEDGER_PATH = `${PA_DIR}/LEDGER.md`;

const ORDER_DIR = `${PA_DIR}/workorders`;

const PLAN_PATH = `${PA_DIR}/plan.json`;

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


// 轮次上限只出现在控制流里，不写进任何任务说明（改它们不会让已完成的提问失效）。
const GATE_FIX_ROUNDS = 3;

const GATE_HOLE_LIMIT = 2;

const GUARD_FIX_ROUNDS = 2;

const MERGE_FIX_ROUNDS = 3;

const WRITE_CHUNK_CHARS = 24000;


const ANALYZE_TIMEOUT_MS = 900_000;

const TEST_TIMEOUT_MS = 1_800_000;

const CHECK_TIMEOUT_MS = 2_400_000;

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


function chapterOf(batch: BatchSpec): ChapterSpec {
  return CHAPTERS[CHAPTERS.findIndex((one) => one.no === batch.chapter)];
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


const P_FIX = "你是修订工程师：逐条回应评审或门禁意见；认同的修掉，不认同的给出证据；绝不靠删测试、放宽断言或改数字凑数来过关。";

const P_CONFIRM_FIX = "你是第三方确认员：没参与过前面的讨论，从代码独立确认每条意见是否真的关闭，并找出修订引入的新问题；不修改任何文件。";

const P_RESOLVE = "你是合并冲突解决员：只改文件、不做任何 git 写操作；原则是两边都要、口径按合并后的真实数量重算。";

const P_MERGE_REVIEW = "你是合并复核员：独立核对一次合并有没有丢掉任何一侧的东西、口径是否重算正确；只挑毛病不改文件。";

const P_CENSUS = "你是口径对账员：查清源码、测试里写死的数量与预期为什么不一致；钉子只能跟着源码走，绝不为了对上数字改钉子凑数。";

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
  const outcome = await timedGate("静态检查（flutter analyze）", ["run", "analyze:android"], ANALYZE_TIMEOUT_MS, 262_144);
  if (outcome.exitCode === 0) return { passed: true, exitCode: 0, summary: "flutter analyze 干净。", notRun: false };
  if (outcome.exitCode === -1) return { passed: false, exitCode: -1, summary: `没跑起来：${outcome.stderr}`, notRun: true };
  return { passed: false, exitCode: outcome.exitCode, summary: analyzeDigest(`${outcome.stdout}\n${outcome.stderr}`), notRun: false };
}


async function runTargeted(paths: string[]): Promise<GateResult> {
  const busy = await waitQuiet();
  if (busy !== null) return { passed: false, exitCode: -1, summary: `${NOT_RUN_NOTE}\n${busy}`, notRun: true };
  gateRunsTotal += 1;
  const targeted = await timedGate(`定向测试（${paths.length} 个测试文件）`, ["run", "test:android", "--", ...paths], TEST_TIMEOUT_MS, 4_194_304);
  return gateOf(targeted);
}


async function runFullCheck(): Promise<GateResult> {
  const busy = await waitQuiet();
  if (busy !== null) return { passed: false, exitCode: -1, summary: `${NOT_RUN_NOTE}\n${busy}`, notRun: true };
  gateRunsTotal += 1;
  const full = await timedGate("完整检查（npm run check，通常七分钟上下）", ["run", "check"], CHECK_TIMEOUT_MS, 8_388_608);
  return gateOf(full);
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
    ? "本次运行已完成"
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
    `- 落地策略：${landEachBatch ? "每个全绿批次都推送到 main" : "全程落本地，收尾时一次推送"}；P1-A 规划草稿键：${slotDecision === "slot" ? "新增清空槽" : "不新增槽"}`,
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
  if (savedPlan === null) state.docNotes.push("plan.json 读不出来或形状不对，按没有留存计划处理。单批脚本不重新规划：没有可沿用的已确认计划时，核对批次那一步会停下。");
}


/** 沿用旧计划：决定与工单结构一并接上，落地策略由这次确认给出。 */
function adoptPlan(saved: SavedPlan, keepLandingEach: boolean): void {
  planDesignBlob = saved.designBlob;
  slotDecision = saved.dailyPlanClear;
  landEachBatch = keepLandingEach;
  planOrders.length = 0;
  planOrders.push(...saved.orders);
  for (const one of saved.pending) if (!state.pending.includes(one)) state.pending.push(one);
  for (const one of saved.docNotes) if (!state.docNotes.includes(one)) state.docNotes.push(one);
  for (const key of Object.keys(censusOffsets)) censusOffsets[key] = saved.censusOffsets[key] ?? 0;
  for (const one of saved.skipped) if (!skippedBatches.includes(one)) skippedBatches.push(one);
}


// ═══════════════════════════════ 8. 带重试的提问封装 ═══════════════════════════════
// 子代理偶尔会空响应而让运行报错，这里同一说明最多原样重试三次；用量上限、登录失效之类不重试。
// 单批脚本里，每个提问封装派出前后各记一笔：日志里一行，「谁在做什么」看板上一张卡。

async function askFix(worker: Agent, prompt: string): Promise<FixResult> {
  const opened = await beginTask(worker, prompt, "按说明完成交给你的任务");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<FixResult>(prompt);
      await finishTask(opened, "已完成", resultShown(result));
      return result;
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) {
        await finishTask(opened, "没做成", `没有给出有效结果：${clip(String(error), 150)}`);
        rethrowLast(error);
      }
      log(`${opened.role} 第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askFixConfirm(worker: Agent, prompt: string): Promise<FixConfirm> {
  const opened = await beginTask(worker, prompt, "按说明完成交给你的任务");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<FixConfirm>(prompt);
      await finishTask(opened, "已完成", resultShown(result));
      return result;
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) {
        await finishTask(opened, "没做成", `没有给出有效结果：${clip(String(error), 150)}`);
        rethrowLast(error);
      }
      log(`${opened.role} 第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askMergeResolve(worker: Agent, prompt: string): Promise<MergeResolve> {
  const opened = await beginTask(worker, prompt, "按说明完成交给你的任务");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<MergeResolve>(prompt);
      await finishTask(opened, "已完成", resultShown(result));
      return result;
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) {
        await finishTask(opened, "没做成", `没有给出有效结果：${clip(String(error), 150)}`);
        rethrowLast(error);
      }
      log(`${opened.role} 第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askMergeReview(worker: Agent, prompt: string): Promise<MergeReview> {
  const opened = await beginTask(worker, prompt, "按说明完成交给你的任务");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<MergeReview>(prompt);
      await finishTask(opened, "已完成", resultShown(result));
      return result;
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) {
        await finishTask(opened, "没做成", `没有给出有效结果：${clip(String(error), 150)}`);
        rethrowLast(error);
      }
      log(`${opened.role} 第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askGateFix(worker: Agent, prompt: string): Promise<GateFix> {
  const opened = await beginTask(worker, prompt, "按说明完成交给你的任务");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<GateFix>(prompt);
      await finishTask(opened, "已完成", resultShown(result));
      return result;
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) {
        await finishTask(opened, "没做成", `没有给出有效结果：${clip(String(error), 150)}`);
        rethrowLast(error);
      }
      log(`${opened.role} 第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

async function askCensusFix(worker: Agent, prompt: string): Promise<CensusFix> {
  const opened = await beginTask(worker, prompt, "按说明完成交给你的任务");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<CensusFix>(prompt);
      await finishTask(opened, "已完成", resultShown(result));
      return result;
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) {
        await finishTask(opened, "没做成", `没有给出有效结果：${clip(String(error), 150)}`);
        rethrowLast(error);
      }
      log(`${opened.role} 第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}

// ═══════════════════════════════ 9. 停下来等人的地方（每处只在一个函数里调用） ═══════════════════════════════
// 洞的说明是写给填洞的人（主会话）看的：把情况转告用户，按用户的决定返回对应的结构。
// 绝大多数洞经由下面几个小函数到达：调用方只拿到处置结果，不必关心洞本身。

/**
 * 开工条件不满足：停下等人。大脚本里这个洞带着为当时那次运行回填的自动填法，单批脚本不沿用——
 * 每个批次一个工作流，开工条件不满足时停下来问用户，不替用户决定。
 */
async function askStartHole(problem: string): Promise<RetryOrStop> {
  log("⏸ 停下来等人决定：开工条件不满足怎么办。");
  const remedy = await hole<RetryOrStop>(
    "开工条件不满足怎么办",
    `${problem}\n\n请转告用户后按其决定返回：retry（处理好后让流程重查，最多重查三次）/ stop（结束运行）。`,
  );
  state.holeLog.push(`- ${await nowStamp()}｜开工条件不满足怎么办｜处置：${remedy.action}｜${remedy.note}`);
  return remedy;
}


async function askGateHole(batch: BatchSpec, headline: string, detail: string): Promise<Remedy> {
  log(`⏸ 停下来等人：${batch.id} 的「门禁或检查过不去怎么办」——${headline}`);
  const remedy = await hole<Remedy>(
    "门禁或检查过不去怎么办",
    `${headline}\n\n${detail}\n\n请转告用户后按其决定返回：retry（场外处理好后让流程重试；同一批最多重试两次，第三次只能选下面两项）/ skip（跳过本批，未完成改动保存到专门分支 wip/personal-agent-<批次>-<时间>）/ stop（结束运行，改动留在工作区）。`,
  );
  return remedy;
}


const GATE_HOLE_NAME = "门禁或检查过不去怎么办";


/** 推送链路上过不去：停下等人，只有「重试」与「结束」两种处置。返回 true = 重试。 */
async function remoteStall(label: string, headline: string, detail: string): Promise<boolean> {
  log(`⏸ 停下来等人：推送不了 main 怎么办——${headline}`);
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


/**
 * 评审意见关不掉：停下等人。retried = 按用户决定已经换人再修过一轮，这次还能再选一次「再修一轮」（按处置说明定点再修，
 * 之后还有没关的走 askResidualDeadlock）。大脚本里这个洞同样带着自动填法，单批脚本不沿用。
 * 两次停下是两个等人点：洞填过一次以后，洞体在每次到达时都会执行；两处共用一个洞的话，第一次停下时填的「再修一轮」
 * 会在再修之后没再问人又执行一遍（2026-12-12 PA-0D-gap 第二次运行就是这样停下，结论还写成了「用户仍要求再修」）。
 */
async function askReviewDeadlock(batch: BatchSpec, open: ReviewFinding[], label: string, retried: boolean): Promise<ReviewRemedy> {
  const head = [
    retried
      ? `批次 ${batch.id}：${label}修了多轮，按用户决定换新的修订员与确认员又修了一轮，仍有未关闭的或新发现的问题。`
      : `批次 ${batch.id}：${label}修了多轮，第三方确认后仍有未关闭的或新发现的问题。`,
    ...findingLines(open),
    "",
  ];
  if (!retried) {
    log(`⏸ 停下来等人决定：${batch.id} 的评审意见关不掉怎么办（仍有 ${open.length} 条）。`);
    const remedy = await hole<ReviewRemedy>(
      "评审意见关不掉怎么办",
      [
        ...head,
        "请转告用户后按其决定返回：retry（再修一轮，换新的修订员与确认员；仍没关的会回来再问一次，不会自动算作接受）/ accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。",
      ].join("\n"),
    );
    // 答复之后要往下派人、写盘：先把回放缓存关掉，免得修订运行接缓存时这些步骤被回放跳过。
    if (remedy.action === "retry") await closeReplayCache(`review:${batch.id}:${fingerprint(remedy.note)}`);
    state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜评审意见关不掉怎么办｜处置：${remedy.action}｜${remedy.note}`);
    return remedy;
  }
  log(`⏸ 停下来等人决定：${batch.id} 再修一轮后意见仍没关怎么办（仍有 ${open.length} 条）。`);
  const remedy = await hole<ReviewRemedy>(
    "再修一轮后意见仍没关怎么办",
    [
      ...head,
      "再修的机会还剩最后一次。请转告用户后按其决定返回：retry（定点再修一轮：再换一组没参与过的修订员与确认员，只修点名的意见；每条怎么处理写进处置说明，逐条对应意见编号，说明里没点到的意见照「认同的修掉，不认同的给出证据」；修完仍没关的会再停下问一次，不会自动算作接受）/ accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。",
    ].join("\n"),
  );
  if (remedy.action === "retry") await closeReplayCache(`again:${batch.id}:${fingerprint(remedy.note)}`);
  state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜再修一轮后意见仍没关怎么办｜处置：${remedy.action}｜${remedy.note}`);
  return remedy;
}


/**
 * 定点再修后仍有没关的：第三次停下等人。handled = 主会话已在这次停下时直接处理了剩下的意见（之后由没参与过的收尾核对员
 * 只读复核）；这里不再提供「再修一轮」。和上面两个一样是单独的等人点：洞填过一次以后，洞体在每次到达时都会执行。
 */
async function askResidualDeadlock(batch: BatchSpec, open: ReviewFinding[], label: string): Promise<ResidualRemedy> {
  log(`⏸ 停下来等人决定：${batch.id} 定点再修后意见仍没关怎么办（仍有 ${open.length} 条）。`);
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
  if (remedy.action === "handled") await closeReplayCache(`residual:${batch.id}:${fingerprint(remedy.note)}`);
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


/** 还取不到的分支：单批脚本只看这一次运行要合并的那一个分支（别的合并批各走各的运行，到那时再查）。 */
async function missingBranches(): Promise<string[]> {
  // 与运行起点取同一个批次号：启动参数没填时用启动副本里写死的 LAUNCH_BATCH（声明在入口里，调用到这里时早已初始化）。
  const wanted = BATCHES.find((one) => one.id === (String(args.batch ?? "").trim() || LAUNCH_BATCH));
  // 只有合并批用得着功能分支；已决定不采用的走施工脚本，已经落地的也不用再查。
  if (wanted === undefined || wanted.kind !== "merge" || wanted.branch === "" || fromScratch.includes(wanted.branch)) return [];
  if ((await landedCommit(wanted)) !== "") return [];
  const remote = await runGit(["ls-remote", "--heads", "--refs", "origin", wanted.branch]);
  return remote.exitCode === 0 && remote.stdout.trim() !== "" ? [] : [wanted.branch];
}


/**
 * 这一批要合并的分支在不在远端：不在就停下等人。返回 false = 停止运行。
 * 大脚本查的是全部四个分支，用户还可以决定「不采用某些分支」，由后面的计划阶段把那一章改成从零实现。
 * 单批脚本只做一批、沿用已确认的计划，没有计划阶段，所以：
 *   - 只查这一次运行要合并的那一个分支（施工批与收尾批不查，装配时不带上这个函数）；分支本身由合并第一步自己取回；
 *   - 「不采用这个分支」在这里接不住——整章从零实现要先重写这一章的工单并请用户确认。把它当作停下，
 *     写明原因交回主会话；计划（plan.json）没有改动，免得下一次开施工脚本时拿到一份还是「合并」口径的工单。
 */
async function ensureBranches(): Promise<boolean> {
  for (let visit = 0; visit < 4; visit += 1) {
    const missing = await missingBranches();
    if (missing.length === 0) return true;
    const wanted = BATCHES.find((one) => one.branch === missing[0]);
    log("⏸ 停下来等人：分支未就绪怎么办。");
    const remedy = await hole<BranchRemedy>(
      "分支未就绪怎么办",
      [
        `批次 ${wanted === undefined ? "" : wanted.id} 要合并的分支还不在远端（git ls-remote --heads origin <分支> 输出为空）：`,
        `- 缺：${missing.join("、")}`,
        `- 设计文档记录的分支提交：${BRANCH_TIPS}`,
        "",
        "请转告用户后按其决定返回：retry（用户推送后重查，最多三次）/ stop（结束运行）。",
        "用户如果要放弃这个分支、整章从零实现：也选 stop，并在处置说明里写明「不采用分支」——那要先重写这一章的工单并请用户确认，单批脚本不做这件事，交回主会话处理。",
      ].join("\n"),
    );
    state.holeLog.push(`- ${await nowStamp()}｜分支未就绪怎么办｜处置：${remedy.action}｜${remedy.note}`);
    if (remedy.action === "retry") {
      if (visit === 3) break;
      continue;
    }
    if (remedy.action === "skip") {
      state.stopped = `分支未就绪，用户决定不采用分支 ${remedy.skipBranches.join("、")}，整章从零实现（${remedy.note}）。整章从零实现要先重写这一章的工单并请用户确认，单批脚本不做这件事，计划（plan.json）没有改动；请回主会话重新规划，再用 workflows/batch-build.dwf.ts 做这一批。`;
    } else {
      state.stopped = `分支未就绪：${remedy.note}`;
    }
    return false;
  }
  state.stopped = "分支重查三次仍未就绪，停止运行。";
  return false;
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
  await loadHoleLog();
  await paintAllRows();
  await touchLedger();
  return ready;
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
      // 日志说的是这一遍：守卫清理后、并入远端后重跑的那一遍一次通过，就不该再写「重试 N 次后」。
      const passedAfter = failedGateRounds(rounds);
      log(`${batch.id} 门禁通过${passedAfter === 0 ? "" : `（重试 ${passedAfter} 次后）`}。`);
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
      const fixer = spawn(`门禁修理工·${batch.id}·第${nextSerial(batch.id)}号`, withModel(P_FIX, "fast"));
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
    log(`${batch.id} 口径对账：应有 ${expectedFor(batch)}。`);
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
      log(`${batch.id} 口径对账通过：${countedText}。`);
      await rounds.flush();
      return { passed: true, skipped: false, stopped: false, counted: countedText };
    }
    const mismatches = asStringArray(json.mismatches);
    rounds.push(`对账不符：${mismatches.length > 0 ? mismatches.join("；") : `测试钉子与源码不一致（${countedText}）`}`);
    log(`${batch.id} 口径对账不符（应有 ${expectedFor(batch)}，实测 ${countedText}）：${clip(mismatches.join("；") || "测试钉子与源码不一致", 600)}`);
    if (agentRound >= 2) {
      await rounds.flush();
      log("⏸ 停下来等人：口径对不上怎么办。");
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
    const fixer = spawn(`口径对账员·${batch.id}·第${nextSerial(batch.id)}号`, withModel(P_CENSUS, "strong"));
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
      log("提交前守卫通过。");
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
    const cleaner = spawn(`提交前清理员·${batch.id}·第${nextSerial(batch.id)}号`, withModel(P_FIX, "fast"));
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
      const sealedShort = await headShort();
      note.commit = `提交 ${sealedShort}`;
      log(`已提交：${subject}（提交 ${sealedShort}）。`);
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
  log(`${batch.id} 开始推送 main。`);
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
      log(`${batch.id} 已推送到远端 main。`);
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
  const fresh = spawn(forMerge ? `冲突解决员·${batch.id}·二` : `修订员·${batch.id}·二`, withModel(P_FIX, "fast"));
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
  const confirmer = spawn(forMerge ? `合并确认员·${batch.id}·三` : `确认员·${batch.id}·三`, withModel(P_CONFIRM_FIX, "strong"));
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
  const fixer = spawn(forMerge ? `冲突解决员·${batch.id}·三` : `修订员·${batch.id}·三`, withModel(P_FIX, "fast"));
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
  const confirmer = spawn(forMerge ? `合并确认员·${batch.id}·四` : `确认员·${batch.id}·四`, withModel(P_CONFIRM_FIX, "strong"));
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
  const checker = spawn(forMerge ? `合并收尾核对员·${batch.id}·一` : `收尾核对员·${batch.id}·一`, withModel(P_CONFIRM_FIX, "strong"));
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
  log(`${batch.id} 取回 origin/${batch.branch} 并开始合并。`);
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
      log(
        `${batch.id} 合并 origin/${batch.branch}：${
          merged.exitCode === 1 ? `有冲突文件 ${context.conflicts.length} 个，交冲突解决员` : alreadyIn ? "分支已在当前历史里，没有新改动" : "无冲突"
        }。`,
      );
      note.note = `父提交 ${context.parent}；分支顶端 ${tip.stdout.trim()}${merged.exitCode === 1 ? `；冲突文件 ${context.conflicts.length} 个` : alreadyIn ? "；分支已在当前历史里，没有新改动" : "；无冲突"}`;
      return { ok: true, skipped: false, stopped: false };
    }
    log("⏸ 停下来等人：合并本身失败怎么办。");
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
      if (resolver === undefined) resolver = spawn(`冲突解决员·${batch.id}`, withModel(P_RESOLVE, "strong"));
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
    log(`${batch.id} 合并审计${audit.exitCode === 0 ? "通过" : "发现硬伤，交回冲突解决员"}：${auditText.split("\n")[0]}。`);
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
  const reviewer = spawn(`合并复核员·${batch.id}`, withModel(P_MERGE_REVIEW, "strong"));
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
  log(`${batch.id} 合并复核：提出 ${review.findings.length} 条意见；口径核对${review.countsVerified ? "一致" : "不一致"}。`);
  for (let round = 0; round < 2 && open.length > 0; round += 1) {
    // 第一轮由解过冲突的人处理；第二轮换一个新会话，免得上下文越滚越大。
    const worker =
      round === 0
        ? (prep.resolver ?? spawn(`冲突解决员·${batch.id}`, withModel(P_RESOLVE, "strong")))
        : spawn(`冲突解决员·${batch.id}·续`, withModel(P_RESOLVE, "strong"));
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
    const confirmer = spawn(`合并确认员·${batch.id}${round === 0 ? "" : "·二"}`, withModel(P_CONFIRM_FIX, "strong"));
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


// ═══════════════════════════════ 15. 谁在做什么：派工看板 ═══════════════════════════════
// 所有子代理都经 spawn 创建、经第 8 节的提问封装派出，耗时的检查命令经 timedGate 跑：
// 派出前后各记一笔日志、各报一张看板卡。看运行的人不必翻子代理会话，就知道此刻谁在做什么、做了多久、结果如何。

/** 派出后记在手里、做完时要用的几项。 */
interface OpenTask {
  key: string;
  role: string;
  task: string;
  /** 派出时刻（秒）。 */
  begun: number;
}


const agentNames = new Map<Agent, string>();

let taskSerial = 0;


/** 建子代理并记下名字：看板与日志用名字说清楚是谁。名字也是修订运行时认出已完成的提问的键，保持稳定。 */
function spawn(name: string, persona: { system: string }): Agent {
  const worker = agent(name, persona);
  agentNames.set(worker, name);
  return worker;
}


/** 现在的时刻（秒）：脚本不读时钟，时间只从世界命令来。 */
async function nowEpoch(): Promise<number> {
  try {
    const stamped = await world.run("date", ["+%s"]);
    return stamped.exitCode === 0 ? Number(stamped.stdout.trim()) : 0;
  } catch {
    return 0;
  }
}


/** 秒数写成「4 分 12 秒」这样的说法；取不到时间时为空。 */
function spent(seconds: number): string {
  const total = Math.round(seconds);
  if (!(total > 0)) return "";
  const hours = Math.floor(total / 3600);
  const minutes = Math.floor((total % 3600) / 60);
  const rest = total % 60;
  if (hours > 0) return `${hours} 小时${minutes > 0 ? ` ${minutes} 分` : ""}`;
  return minutes > 0 ? `${minutes} 分${rest > 0 ? ` ${rest} 秒` : ""}` : `${rest} 秒`;
}


/** 从任务说明里取出给人看的一句话：施工步骤、门禁没过的那一步优先，其余取第一句。 */
function taskOf(prompt: string, fallback: string): string {
  const step = /本次只做第 (\d+) 步，共 (\d+) 步：「(.+)」/.exec(prompt);
  if (step !== null) return clip(`第 ${step[1]}/${step[2]} 步：${step[3]}`, 150);
  const failed = /没过的是：([^\n]+)/.exec(prompt);
  if (failed !== null) return clip(`修门禁没过的这一步：${failed[1]}`, 150);
  const first = prompt.split("\n").map((one) => one.trim()).find((one) => one !== "");
  return clip(first === undefined ? fallback : first, 150);
}


/** 结果摘要：按结果的形状取最要紧的一句，截到看板放得下的长度。 */
function resultShown(value: unknown): string {
  if (Array.isArray(value)) return clip(`返回 ${value.length} 项`, 160);
  const record = asRecord(value);
  if (record === null) return clip(typeof value === "string" ? value : JSON.stringify(value), 160);
  const changed = Array.isArray(record.changedFiles) ? `；改动 ${record.changedFiles.length} 个文件` : "";
  if (Array.isArray(record.findings)) return clip(`意见 ${record.findings.length} 条${changed}`, 160);
  if (Array.isArray(record.checks)) {
    const closed = record.checks.filter((one) => asRecord(one)?.closed === true).length;
    const fresh = Array.isArray(record.newIssues) ? record.newIssues.length : 0;
    return clip(`核对了 ${record.checks.length} 条，判定已关闭 ${closed} 条；新问题 ${fresh} 条`, 160);
  }
  if (Array.isArray(record.responses)) return clip(`回应 ${record.responses.length} 条${changed}`, 160);
  if (typeof record.counts === "string") return clip(`口径重算：${record.counts}`, 160);
  if (typeof record.summary === "string") return clip(`${record.summary}${changed}`, 160);
  return clip(JSON.stringify(value), 160);
}


/** 派出前：记一笔日志，看板上放一张「进行中」的卡。 */
async function beginTask(worker: Agent, prompt: string, fallback: string): Promise<OpenTask> {
  taskSerial += 1;
  const role = agentNames.get(worker) ?? "子代理";
  const task = taskOf(prompt, fallback);
  const key = `${String(taskSerial).padStart(3, "0")}·${role}`;
  log(`▶ ${role} 开始：${task}`);
  report({ key, role, task, status: "进行中", minutes: "", result: "" }, "agents");
  return { key, role, task, begun: await nowEpoch() };
}


/** 做完：记用时与结果摘要，看板上的卡挪到「已完成」或「没做成」。 */
async function finishTask(opened: OpenTask, done: string, result: string): Promise<void> {
  const minutes = spent((await nowEpoch()) - opened.begun);
  log(`${done === "已完成" ? "✓" : "✗"} ${opened.role} ${done}${minutes === "" ? "" : `（${minutes}）`}：${clip(result, 200)}`);
  report({ key: opened.key, role: opened.role, task: opened.task, status: done, minutes, result }, "agents");
}


/**
 * 跑一条耗时的检查命令（静态检查、定向测试、完整检查、构建正式包）：前后各记一笔，看板上有卡。
 * 跑着的这几分钟里，看运行的人看得出在跑什么。
 */
async function timedGate(label: string, npmArgs: string[], timeoutMs: number, tail: number): Promise<RunOutcome> {
  taskSerial += 1;
  const key = `${String(taskSerial).padStart(3, "0")}·${label}`;
  const task = clip(`npm ${npmArgs.join(" ")}`, 150);
  log(`▶ ${label}`);
  report({ key, role: label, task, status: "进行中", minutes: "", result: "" }, "agents");
  const begun = await nowEpoch();
  const outcome = await runNpm(npmArgs, timeoutMs, tail);
  const minutes = spent((await nowEpoch()) - begun);
  const result =
    outcome.exitCode === 0 ? "通过" : outcome.exitCode === -1 ? `没跑起来：${clip(outcome.stderr, 120)}` : `没过（退出码 ${outcome.exitCode}）`;
  const done = outcome.exitCode === 0 ? "已完成" : "没做成";
  log(`${done === "已完成" ? "✓" : "✗"} ${label}：${result}${minutes === "" ? "" : `，用时 ${minutes}`}`);
  report({ key, role: label, task, status: done, minutes, result }, "agents");
  return outcome;
}


/** 阶段切换时：把总账落盘并重新发布成卡片，看运行的人随时能打开总账看做到哪了。 */
async function publishLedger(note: string): Promise<void> {
  state.stageNow = target === null ? note : `${target.id}：${note}`;
  await touchLedger();
  try {
    await artifact.file("ledger", LEDGER_PATH, {
      title: "落地总账",
      description: "做到哪了、口径是多少、停下来等过谁；每个阶段切换时更新。",
      primary: true,
    });
  } catch (error) {
    log(`总账没能发布成卡片：${String(error).slice(0, 200)}`);
  }
}


/**
 * 接上此前运行留下的停等记录。总账每次运行都整份重写，不接回来，前面的批次停下来等过谁
 * 就从文件里看不到了（只有 git 历史里才有）。解析与收尾时补回用的是同一个函数（stopRecordsOf）：
 * 处置说明里带换行的，续行跟着首行走；两处解析不一致的话，收尾补回会把同一条再补一遍。
 */
async function loadHoleLog(): Promise<void> {
  const old = await readBack(LEDGER_PATH);
  if (old === null) return;
  for (const line of stopRecordsOf(old)) {
    if (!state.holeLog.includes(line)) state.holeLog.push(line);
  }
}

// ═══════════════════════════════ 16. 运行起点：一个运行只做 args.batch 这一批 ═══════════════════════════════
// 启动时传入 args.batch（批次号）。一个批次做完这个运行就结束；下一个批次另开一个运行——
// 主会话先向用户汇报这一批的结果，等用户确认以后再开下一个。
// 排在前面的批次没有落地时这里不开工：口径预期是按批次顺序累加的，前一批没做，这一批的预期就不对。

artifact.table("progress", {
  title: "批次进度",
  description: "十四个批次各自做到哪一步；本次运行只做其中一个。",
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
artifact.board("agents", {
  title: "谁在做什么",
  description: "每个子代理和每条耗时的检查命令：领到的任务、用时、结果。「进行中」一列就是此刻在做的事。",
  key: "key",
  status: "status",
  columns: ["进行中", "已完成", "没做成"],
  cardTitle: "role",
  detail: [
    { field: "task", label: "任务" },
    { field: "minutes", label: "用时" },
    { field: "result", label: "结果" },
  ],
});

/** 本脚本只做这一类批次。三类批次各有一个脚本：同一套流水线按批次类型拆开，阶段图里只留这一类用得到的阶段。 */
const KIND: BatchSpec["kind"] = "merge";
const KIND_NAME: Record<BatchSpec["kind"], string> = { merge: "合并批", build: "施工批", wrap: "收尾批" };
const KIND_SCRIPT: Record<BatchSpec["kind"], string> = {
  merge: "workflows/batch-merge.dwf.ts",
  build: "workflows/batch-build.dwf.ts",
  wrap: "workflows/batch-wrap.dwf.ts",
};

/** 这一批早已在之前的运行里做完时的说明；非空表示本次运行什么都不用做。 */
let alreadyDone = "";

/**
 * 核对这次运行要做的批次。任何一条不满足都写明原因并停止，不做任何改动：
 * 批次号要存在、类型要与本脚本相符、不能已并入别的批、已确认的计划还要能用、它前面的批次都要已落地。
 * 通过的返回批次规格，并接上已确认的计划（落地策略沿用用户的决定：每个全绿批次推送 main）。
 */
async function pickBatch(wanted: string): Promise<BatchSpec | null> {
  const doable = BATCHES.filter((one) => one.kind === KIND)
    .map((one) => one.id)
    .join("、");
  const found = BATCHES.find((one) => one.id === wanted);
  const halt = (reason: string): null => {
    state.stopped = reason;
    log(`没有开工：${reason}`);
    return null;
  };
  if (found === undefined) return halt(`没有叫「${wanted}」的批次。本脚本做${KIND_NAME[KIND]}：${doable}。`);
  // 已确认的计划里记着「某分支不采用、整章从零实现」时，那一批走的就是施工流水线（重新规划在主会话做，单批脚本不改计划）。
  const rebuilt = KIND === "build" && found.kind === "merge" && fromScratch.includes(found.branch);
  if (found.kind !== KIND && !rebuilt) return halt(`${wanted} 是${KIND_NAME[found.kind]}，要用 ${KIND_SCRIPT[found.kind]}。`);
  if (droppedBatches.includes(found.id)) return halt(`${found.id} 已并入上一批，不单独做（见 plan.json 的 fromScratch）。`);
  if (savedPlan === null) {
    // 计划文件不在磁盘上时读计划那一步什么都没记：这里补一条，总账里看得出是文件没了还是文件坏了。
    if ((await readBack(PLAN_PATH)) === null) state.pending.push("plan.json 不在磁盘上，已确认的计划没法沿用。");
    return halt("读不到已确认的计划（plan.json 缺失或读不出来）。施工与合并都按已确认的工单派活，没有计划不能开工。");
  }
  if (planStale) return halt("设计文档在计划确认之后改过，已确认的工单可能对不上。先请用户决定要不要重新规划。");
  if (fromScratch.includes(found.branch)) {
    return halt(`${found.id} 要合并的分支 ${found.branch} 已决定不采用、整章按设计文档从零实现。这一批改用 ${KIND_SCRIPT.build} 做。`);
  }
  // 收尾批另算：它的文档提交先落地，发行包与完成标记在后，做没做完只看完成标记（上面查过）。
  // 所以只有别的批次才按「有没有落地提交」判断早已完成；收尾批带着已落地的文档提交往下走，接的是构建那半截。
  const landedBefore = found.kind === "wrap" ? "" : await landedCommit(found);
  if (landedBefore !== "") {
    const onRemote = await runGit(["merge-base", "--is-ancestor", landedBefore, "origin/main"]);
    if (onRemote.exitCode !== 0) {
      return halt(`${found.id} 已提交（${landedBefore}）但还不在远端 main 上。先弄清上一轮为什么没有推送，处理以后再开下一批。`);
    }
    alreadyDone = `${found.id} 已在之前的运行里落地并推送（提交 ${landedBefore}），这次没有改动任何东西。`;
    log(alreadyDone);
    return null;
  }
  // 排在前面的批次都要已落地，或是用户决定跳过的。跳过的批次记在计划里（plan.json 的 skipped），之后的运行照此放行；
  // 启动参数 skipped 是场外决定跳过某批的口子：带进来之后同样记进计划，下次运行不必再传。
  const extra: string[] = String(args.skipped ?? "")
    .split(/[，,\s]+/)
    .map((one) => one.trim())
    .filter((one) => one !== "");
  for (const one of extra) {
    if (!BATCHES.some((each) => each.id === one)) return halt(`启动参数 skipped 里的「${one}」不是批次号。`);
  }
  const skipped = [...new Set([...savedPlan.skipped, ...extra])];
  const waiting: string[] = [];
  for (const one of BATCHES.slice(0, BATCHES.indexOf(found))) {
    if (droppedBatches.includes(one.id) || skipped.includes(one.id)) continue;
    if (!(await batchLanded(one))) waiting.push(one.id);
  }
  if (waiting.length > 0) {
    return halt(`${found.id} 排在 ${waiting.join("、")} 之后，这几批还没有落地。每个批次一个工作流，请先做完排在前面的批次。`);
  }
  adoptPlan(savedPlan, true);
  for (const one of extra) if (!skippedBatches.includes(one)) skippedBatches.push(one);
  // 这一批之前被跳过、现在重做：从跳过名单里拿掉，之后的运行不再把它当成跳过的。
  const redone = skippedBatches.indexOf(found.id);
  if (redone >= 0) skippedBatches.splice(redone, 1);
  // 名单有变化（启动参数带进来新的、或者这一批重做）就记回计划：之后的运行读得到，不必再传参数。
  if (extra.length > 0 || redone >= 0) await savePlan();
  for (const one of skippedBatches) {
    const text = extra.includes(one)
      ? `${one}：之前的运行按用户决定跳过，没有落地（本次运行由启动参数 skipped 放行，已记进 plan.json）`
      : `${one}：之前的运行按用户决定跳过，没有落地（记在 plan.json 的 skipped 里，之后的运行照此放行）`;
    if (!state.pending.includes(text)) state.pending.push(text);
  }
  return found;
}

phase("盘点开工条件");
// 这里不设接续守卫（大脚本 workflow.dwf.ts 的主流程里有）。单批脚本要的是「切模型就续跑」：换模型或修订新开的运行
// 会把前身做完的步骤当缓存接上（世界的读写、子代理的任务、等人点的答复都算），从没做完的那一步接着做。
// 守卫的参数里带运行编号，会让每条新运行从第一步起就接不上缓存、整批从头重做（2026-12-12 PA-0D-gap 实证）。
// 代价：运行途中读到的都是这条运行线启动那一刻的世界。所以同一批要从头重做时新开运行（CreateWorkflow），不靠换模型或修订。
// 同理，运行编号只在收尾时才写进总账与留痕（state.runNote），运行途中的写盘内容每条运行都一样。
const begunAt = await nowEpoch();
state.startedAt = await nowStamp();
// 启动参数没填批次号时用 LAUNCH_BATCH：装配到 workflows/ 的脚本里它是空串；某一批的启动副本里填着批次号
// （tools/build_batch_workflows.mjs --launch 写进来）。修订（AmendWorkflow）新开的运行不带启动参数，
// 没有这个兜底，修订出来的运行会停在「没有叫「」的批次」。
const LAUNCH_BATCH = "";
const wanted = String(args.batch ?? "").trim() || LAUNCH_BATCH;
log(`这次运行只做一批：${wanted || "（启动参数与启动副本里都没有批次号）"}。先盘点开工条件：本机空闲、工作区干净、工具齐全、工作分支与远端 main 对齐。`);
const ready = await prepareWorkspace();
if (ready.stopped) state.stageNow = "开工盘点后停止";

/** 这次运行要做的批次；盘点没过、核对不通过或早已完成时保持 null，后面的流水线不跑。 */
let target: BatchSpec | null = null;
let stage: StageOutcome = { ok: true, skipped: false, stopped: false };
if (!ready.stopped) {
  phase("核对这一批能不能开工");
  const picked = await pickBatch(wanted);
  if (picked === null) {
    state.stageNow = alreadyDone === "" ? "核对后停止，没有改动任何东西" : "早已完成，这次没有改动";
  } else {
    target = picked;
    const context = newContext(picked);
    phase("取回分支并开始合并");
    await announceBatch(context, false);
    await publishLedger(`取回 origin/${picked.branch} 并开始合并`);
    stage = await mergeBegin(context);
    if (stage.ok) {
      phase("解决冲突并对齐口径");
      await publishLedger("解决冲突、按合并后的真实数量重算口径，并逐行审计两边的东西都还在");
      const prep = await mergeResolve(context);
      if (prep !== null) {
        phase("独立复核合并结果");
        await publishLedger("没参与的人独立复核合并结果");
        stage = await mergeReview(context, prep);
        if (stage.ok) {
          phase("跑静态检查、定向测试与完整检查");
          await publishLedger("跑静态检查、定向测试与完整检查（完整检查通常七分钟上下）");
          stage = await gateStage(context, "这是合并批次：改动来自两侧分支的合并与冲突解决。");
        }
        if (stage.ok) {
          phase("口径对账后提交并推送");
          await publishLedger("口径对账，然后提交并推送 main");
          stage = await censusCommitLand(
            picked,
            `[${picked.id}] ${picked.title}：保留双方改动并重算口径`,
            `父提交 ${context.parent}；合并 origin/${picked.branch}。\n口径重算：${prep.resolutions.counts === "" ? "见评审留痕" : prep.resolutions.counts}`,
            "这是合并批次：改动来自两侧分支的合并与冲突解决。",
            context.testFiles,
          );
        }
      }
    }
  }
}

phase("更新总账并交付");
let conclusion = "";
let title = "";
let done = false;
if (target === null) {
  done = alreadyDone !== "";
  // 停在开工盘点（开工条件不满足、分支未就绪）的没走到核对那一步，总账里要如实写。
  state.stageNow = alreadyDone !== "" ? "早已完成，这次没有改动" : ready.stopped ? "开工盘点后停止" : "核对后停止，没有改动任何东西";
  conclusion = alreadyDone === "" ? `没有开工：${state.stopped}` : alreadyDone;
  title = alreadyDone === "" ? "没有开工" : `${wanted} 早已完成`;
} else {
  const note = noteOf(target);
  done =
    state.stopped === "" &&
    stage.ok &&
    /已落地/.test(note.status);
  // 跳过等情形下流水线正常返回、运行却没有停下原因：补上原因，总账的状态才是如实的「已停止」。
  if (!done && state.stopped === "") state.stopped = `${target.id} 没有做完：${note.status}。${clip(note.note, 600)}`;
  state.stageNow = `${target.id}：${done ? "已完成" : "没有做完"}`;
  conclusion = done
    ? `${target.id}（${target.title}）已完成：${note.status}。`
    : `${target.id}（${target.title}）没有做完——${state.stopped}`;
  title = `${target.id} ${done ? "已完成" : "未完成"}`;
  paintRow(target);
}
state.done = done;
// 运行停在这里：还写着「进行中」的批次一律改成「未完成」，免得读总账的人以为有人在施工。
// 上一轮运行被强行中断时留下的「进行中」也在这里改掉，不只看这一次做的那一批。
if (!done) {
  for (const batch of BATCHES) {
    if (noteOf(batch).status !== "进行中") continue;
    noteOf(batch).status = "未完成（运行在此停下）";
    paintRow(batch);
  }
}
const landedCount = BATCHES.filter((batch) => /已落地/.test(noteOf(batch).status) && !droppedBatches.includes(batch.id)).length;
const skippedCount = BATCHES.filter((batch) => noteOf(batch).status === "已跳过").length;
state.summary = `${totalBatchText()}个批次：落地 ${landedCount} 个${skippedCount > 0 ? `，跳过 ${skippedCount} 个` : ""}；本次运行只做一批——${conclusion}`;
// 收尾才写运行编号。换模型新开的运行按「命令 + 参数」接前身的缓存，从没做完的那一步接着做；
// 运行途中的写盘内容或命令参数里一出现运行编号，缓存就从那一步断开、后面整批从头重做。
state.runNote = `${run.id}${run.resumedFrom === undefined ? "" : `（接续自 ${run.resumedFrom}）`}`;
// 整份重写总账之前：接上前身缓存的运行，启动时读总账读的是回放来的旧版本，前身后来记下、已提交的停等记录不在内存里，
// 不补回来就会被这次重写冲掉（2026-12-13 PA-1A）。运行编号此刻已经定了，下面这条命令的参数必然是新的，回放缓存从它这里关上。
// 回放阶段留下的「总账回读不一致」读的是前身日志里的旧内容，不是这一次的真实读回：只在这样的运行里清掉，
// 下面的整份重写会重新回读，真有不一致会重新记上。从头开始的运行不清——那里的回读不一致就是真的。
await closeReplayCache(`wrap:${state.runNote}`);
if (state.runNote.includes("接续自")) ledgerProblem = "";
const committedStops = await restoreStopRecords();
// 合并进行中时只写总账、不动留痕：合并现场原样留给下一次运行接手。
const merging = await runGit(["rev-parse", "-q", "--verify", "MERGE_HEAD"]);
if (target !== null && merging.exitCode !== 0) await writeTrail(target, target.title);
await touchLedger();
await verifyStopRecords(committedStops, "收尾");

// 把总账的最后状态存进 git：只提交记录目录，不碰别的未完成改动；合并进行中时不做任何提交。
const leftover = await runGit(["status", "--porcelain"]);
if (leftover.exitCode === 0 && leftover.stdout.trim() !== "" && merging.exitCode !== 0) {
  // 按行拆分会带出末尾的空行，它不是文件：先滤掉，否则只要工作区有改动（哪怕只有总账自己）就会误报「有不属于记录目录的改动」。
  const onlyRecords = linesOf(leftover.stdout)
    .filter((raw) => raw.trim() !== "")
    .every((raw) => raw.slice(3).trim().startsWith(PA_DIR));
  const sealedCommit = await commitRecords(`[PA-ledger] 总账：${title}`, "");
  // 这一批已经在远端 main 上时，总账的最后状态也推上去：下一批开工时工作区才是干净的、分支才与远端对齐。
  // 只做快进推送；这一批没推上去（例如推送前用户选择停下）时，总账提交留在本地分支上，随下一批一起推。
  const batchOnRemote = target === null || /已落地并推送/.test(noteOf(target).status);
  if (sealedCommit.ok && state.done && batchOnRemote) {
    const pushedLedger =
      state.branchNow === "main" ? await runGit(["push", "origin", "main"], 300_000) : await runGit(["push", "origin", "HEAD:main"], 300_000);
    if (pushedLedger.exitCode !== 0) {
      notCoveredList.push(`总账的最后状态已提交但没有推送到 main（${clip(pushedLedger.stderr, 300)}）；它留在本地分支上，下一批提交时会一并推上去。`);
    }
  }
  if (!sealedCommit.ok) notCoveredList.push(`总账的最后状态没能提交进 git（${clip(sealedCommit.reason, 400)}）；文件本身已写盘，内容是完整的。`);
  if (!onlyRecords) notCoveredList.push("工作区里留有未完成的改动（不属于记录目录），原样保留，没有提交也没有丢弃。");
}
if (ledgerProblem !== "") notCoveredList.push(`总账写盘后未能完整回读核对：${ledgerProblem}`);

const finalCensus = await runNode([`${TOOLS_DIR}/census.mjs`], 180_000);
const finalJson = finalCensus.exitCode === -1 ? null : lastJsonLine(finalCensus.stdout);
const finalCounted = countedTextOf(asRecord(finalJson?.counted));
try {
  await artifact.file("ledger", LEDGER_PATH, {
    title: "落地总账",
    description: `${title}。做到哪了、口径是多少、停下来等过谁。结束时口径：${finalCounted}。`,
    primary: true,
  });
} catch (error) {
  log(`总账没能发布成卡片：${String(error).slice(0, 200)}`);
}
if (target !== null) {
  try {
    await artifact.file("review-trail", `${PA_DIR}/reviews/${target.id}.md`, {
      title: `${target.id} 评审留痕`,
      description: "每一步施工员做了什么、评审提了什么、怎么修的、第三方确认的结果。",
    });
  } catch (error) {
    log(`${target.id} 的评审留痕没能发布成卡片：${String(error).slice(0, 200)}`);
  }
}

const elapsed = spent((await nowEpoch()) - begunAt);
const result: WorkflowReport = {
  conclusion: `${conclusion}（本次运行用时 ${elapsed === "" ? "不到一分钟" : elapsed}。结束时口径：${finalCounted}。）`,
  findings: collected,
  verified: [
    ...verifiedList,
    "每个子代理领到的任务、用时与结果，以及每条检查命令的起止，都记在「谁在做什么」看板与运行日志里。",
    ...(state.done
      ? [
          `门禁与构建命令共执行 ${gateRunsTotal} 次，全部由脚本串行运行并按退出码判定。`,
          "评审意见由没参与过的第三方确认员从代码独立确认后才算关闭；未关闭的逐条列在发现里。",
        ]
      : []),
  ],
  notCovered: [
    "真机走查与装机：按用户决定暂缓，流程不装机、不走查。",
    "设计文档附录一的方向级功能与附录二的暂缓项：不在范围。",
    "本次运行只做一个批次：其余批次各走各自的工作流，跑完一批由主会话向用户汇报，等用户确认后再开下一批。",
    ...notCoveredList,
  ],
};
log(conclusion);
return result;
