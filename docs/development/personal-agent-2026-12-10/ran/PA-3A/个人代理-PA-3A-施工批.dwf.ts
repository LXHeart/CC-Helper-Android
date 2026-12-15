
// 本文件由 tools/build_batch_workflows.mjs 装配生成，不要手改。
// 这一类的批次：PA-0A-gap、PA-0B-gap、PA-0C-gap、PA-0D-gap、PA-1A、PA-1B、PA-2A、PA-2B、PA-3A。共用逻辑逐字取自 workflow.dwf.ts，入口、派工看板、提问封装与停下来等人的几个函数取自 tools/batch-workflow-parts/。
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

const DESIGN_DOC = "docs/android/requirements/personal-agent-design-2026-12-10.md";

const PA_DIR = "docs/development/personal-agent-2026-12-10";

const TOOLS_DIR = `${PA_DIR}/tools`;

const LEDGER_PATH = `${PA_DIR}/LEDGER.md`;

const ORDER_DIR = `${PA_DIR}/workorders`;

const PLAN_PATH = `${PA_DIR}/plan.json`;

const FEATURE_BRANCH = "feat/personal-agent-2026-12";

const ADD_SCOPE = ["cc_helper_app", "docs", "README.md", "package.json", "package-lock.json"];

const MERGE_BRANCHES = ["p1-7-toolbox-converge", "p1-6-notes-search", "p1-8-multi-session", "p1-3-ledger-budget"];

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


const P_BUILD = "你是 Flutter 工程师：按工单实现并写测试，遵守项目分层纪律；做不到或指令冲突时升级提问，不绕过。";

const P_REVIEW = "你是代码评审员：只挑毛病不改文件；每条发现都要有打开核对过的 路径:行号 作证据；问「怎样会出错、漏了什么」，不问「好不好」。";

const P_FIX = "你是修订工程师：逐条回应评审或门禁意见；认同的修掉，不认同的给出证据；绝不靠删测试、放宽断言或改数字凑数来过关。";

const P_CONFIRM_FIX = "你是第三方确认员：没参与过前面的讨论，从代码独立确认每条意见是否真的关闭，并找出修订引入的新问题；不修改任何文件。";

const P_CENSUS = "你是口径对账员：查清源码、测试里写死的数量与预期为什么不一致；钉子只能跟着源码走，绝不为了对上数字改钉子凑数。";

function rules(allowSelfCheck: boolean): string {
  const heavy = allowSelfCheck
    ? "你可以自查，但每次只许跑一个、跑完再跑下一个：【cd cc_helper_app && flutter analyze --no-pub】或【cd cc_helper_app && flutter test 某一个测试文件】。禁止 npm run check、禁止全量测试、禁止构建、禁止并行跑。"
    : "不得运行 flutter、dart、npm、npx、gradle、adb、java：分析、测试、格式化、构建都由流程统一串行执行（本机内存有限）。";
  return [
    "【统一纪律】",
    "- 全程用中文作答。请用仓库相对路径，依赖路径把主目录写成 ~/。",
    "- PA-3A 施工、评审、修订和确认均按以下交接执行。开工实测 77 工具、22 备份键、15 清空槽、journal v9、ModuleKey 9、数据中心模块 8。增加 crossDomainLinks 和 chat.archives 后共 24 个备份键，其他计数不动。",
    "- 原工单的 scheduled_tasks 是旧简称。以 PA-2B 实际导出为准，负载键 scheduledTasks，信封 {version: 1, tasks, updatedAt}，本机键 StorageKeys.scheduledTasks（shelf-life-manager-v1_scheduled_tasks）。恢复覆盖已有 22 键及两个新增键，核实定时任务 consumedThrough 的保留。未确认草稿和 nextRunAt 不进备份。",
    "- 前台检查保持原有提醒扫描、简报、晨间仪式的时序和生命周期守卫。恢复在同一串行队列临界区内完成快照、写盘、失败回滚，避免在队列内再等待本队列。逐键校验失败不写盘、缺键保留、回滚、重复恢复不重复创建记录均须有自动化验证。",
    "- 用户此前决定暂缓真机。第 16 步仅在工单允许的设计文档第一章列出换机验收项，并逐项写明未走查、包大小未实测。禁止连接设备、装机、调用手机工具或操作真实个人数据。自动化测试照常完成，不能代替实机证据。",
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
  const content = publicRecord(renderLedger());
  if (!(await writeTextFile(LEDGER_PATH, content))) {
    ledgerProblem = "总账写盘失败";
    return;
  }
  const back = await readBack(LEDGER_PATH);
  if (back === null) ledgerProblem = "总账写盘后读不回来";
  else if (back.trimEnd() !== content.trimEnd()) ledgerProblem = "总账回读内容与写入不一致";
}


function publicRecord(text: string): string {
  return text.replace(/\/(?:Users|home)\/[^/\s]+\//g, "~/");
}

async function writeTrail(batch: BatchSpec, title: string): Promise<void> {
  const sections = trailSections[batch.id];
  if (sections === undefined) return;
  const path = `${PA_DIR}/reviews/${batch.id}.md`;
  const content = publicRecord(
    [`# ${batch.id} ${title} 评审留痕`, "", `> 由工作流脚本按记录渲染。${state.runNote === "" ? "" : `运行编号 ${state.runNote}。`}`, "", ...sections].join("\n"),
  );
  if (!(await writeTextFile(path, content)) || (await readBack(path)) !== content) {
    throw new Error(`${batch.id} 评审记录写入或回读校验失败，停止提交。`);
  }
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

async function askBuild(worker: Agent, prompt: string): Promise<BuildResult> {
  const opened = await beginTask(worker, prompt, "按说明完成交给你的任务");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<BuildResult>(prompt);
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

async function askReview(worker: Agent, prompt: string): Promise<Review> {
  const opened = await beginTask(worker, prompt, "按说明完成交给你的任务");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<Review>(prompt);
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
      ].join("\n"), async () => {
      // 主会话 2026-12-15 的决定：用户未在场，不替用户放宽标准，选「再修一轮」。
      const ids = open.map((one) => one.id).join("、");
      return {
        action: "retry",
        note: `主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准，选再修一轮。仍没关的意见 ${open.length} 条：${ids}。换新的修订员与确认员；再修之后仍有没关的会回来再问一次，不会自动算作接受。`,
      };
    },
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
    ].join("\n"), async () => {
    // 主会话 2026-12-15 的决定：用户未在场，不替用户放宽标准；这是最后一次再修机会，按处置说明定点再修。
    const expected = ["C26", "C28", "C29", "C30", "C31"];
    const lines = [
      "主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准，定点再修下面点名的意见。",
      "点名的五条都认同，按确认员的建议修并补用例；都在应用层解决，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。",
      "C26：全量重排已经串行，剩下的是发布门日程回调的顺延分支——_handleScheduleCallback 读完日程后还异步读权限和开关，_applySchedule 的 defer 分支仍按读到的旧事件直接排桥。排桥前在同一事件的串行段内重读日程：事件已删或 updatedAt 变了就不排，返回值能区分「没排」；排完再重读，变了就按最新事件重算。走 syncAll 的 reconcile 分支不动。",
      "C28：认领占位（lastError 为 kScheduledTaskErrorClaimPending）和最终结果共用同一执行点与水位。水位与 lastRunAt 相等时，包内是占位而本机是同一执行点的最终结果，保留本机的 lastResult 与 lastError；反过来本机是占位、包内是最终结果时，也不让占位盖掉最终结果。补用例：认领期间导出的包，在本机写完成功或带具体原因的失败后恢复，任务行显示确认后的结果。",
      "C29：把「发布前的资格」（任务在、未完成、同版本、同认领）和「发布后的结果归属」（投递凭据仍是这一笔）分开判断。发布后的回写只核对凭据与账上的 generation、consumedAtEpoch 一致，任务此时已完成也照常把结果记下（成功记 ok，失败把凭据置为不再在途），不改完成状态；发布前那次复核仍要求未完成。补确认员列的交错用例，断言只投一次。",
      "C30：恢复对账在途时不再一律延后。普通同步照常跑，但跳过对账名单里的任务（对账开始时读到的那批），名单外的任务（含用户新建的）立即处理；名单里的过期活账在对账裁决前不被普通同步降级；对账自己写账引起的同步仍合并到对账结束后。补确认员列的用例，核对新任务的设备排程与账。",
      "C31：扫描的队列任务里不再经会话的 load() 等后面的重载。入队前已经装载过，出队后直接读当前内存态并检查读状态，是错误态就不写、如实返回。补确认员列的用例：同一会话先阻塞队首，再依次排入扫描和错误重载，放行后两者和后续写入都能结束。",
      "做不通的不要硬做，停下来说清卡点再来问。全程不运行测试；用例写完整，未执行前不标通过，交接里单列待核对与未实测项。",
    ];
    const present = open.map((one) => one.id);
    const unmentioned = present.filter((id) => !expected.includes(id));
    const absent = expected.filter((id) => !present.includes(id));
    if (unmentioned.length > 0) lines.push(`清单里另有没点名的意见 ${unmentioned.join("、")}：认同的修掉，不认同的给出证据。`);
    if (absent.length > 0) lines.push(`说明点到了清单里已经没有的编号 ${absent.join("、")}，忽略那几条。`);
    const remedy: ReviewRemedy = { action: "retry", note: lines.join("\n") };
    return remedy;
  },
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
    ].join("\n"), async () => {
        const initial = ["C32", "C33", "C34"];
        if (batch.id !== "PA-3A" || open.length !== initial.length ||
            !initial.every((id) => open.some((one) => one.id === id))) {
          return { action: "stop", note: "本次清单与上次核对前的三项不一致，保留现场供主会话核对。" };
        }
        // 只把第三次核对新增的问题交给第四位核对员，保留前面三次的结论与证据。
        const latest: ReviewFinding[] = [{"id": "T19", "where": "cc_helper_app/test/notify/reminder_commander_test.dart:648-674，cc_helper_app/test/support/fake_raw_store.dart:105-112，cc_helper_app/lib/storage/storage_service.dart:825-826、1042-1051", "problem": "新用例让版本 2 写盘失败后，只拿盘上的版本 1 同步，随后又成功写入版本 2。按代码推演，即使把刷新标记的清理和登记误移到写盘之前，错误登记的 (2, 1) 也匹配不到 (1, 1)，后续成功写入又掩盖了错误，现有断言无法识别这一回归。", "severity": "medium", "suggestion": "写盘失败后直接断言 needsAlarmRefresh(id, 2, 1) 为假，再在版本 2 排桥失败、等待重试时注入版本 3 写盘失败，确认版本 2 的刷新请求仍在且并发重试只成功重挂一次。"}];
        trail(batch).push("## 第一次收尾核对（运行 dwfrun-9a456ead-f9cd-4b93-b9e9-3d76991caa82，以下为当时记录）\n- 处理说明：主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准。三条都认同，已由主会话直接处理并补用例；只动应用层与一份测试，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。\nC32（恢复名单按 ID 整条跳过）：recovery_reconciler.reconcile 的 onSnapshot 改为交出本轮读到的任务快照（id→任务）；reminder_commander 新增 sameReminderPlan（只比完成、截止日期与时刻、截止版本、提醒配置，不含账），sameReminderTask 改为先比它再比账（结果不变）；syncAll 的 skipTask 改为收任务；reminder_engine._reservedForBackup 只在任务与快照逐项相同时才跳过——阻塞期间改期、完成或新设提醒的任务立即交给普通同步，旧快照随后的撤桥因任务已改而退出；没改过的待裁决活账仍留给对账。\n用例（restore_backup_test.dart）：恢复首发阻塞时给名单内无账待办新设下一分钟的截止提醒，跨分钟前排桥且到点只投一次。\nC33（同版日程两轮重排不分先后）：schedule_reminder.dart 每轮全量同步在读库前取只增的批次号，发布门顺延取自己的批次号；各事件记下最近一次完成设备动作的批次与事件版本（_settled）；旧批次走到同一版事件时，更新批次已处理过就跳过，不按自己较晚的到达时刻重算、撤桥。顺延本身不受此限（它是对桥的纠正），记录只往更新的批次覆盖、不回退（事件已删除时移除）。\n用例：同版日程两轮重排，首轮跨过基础点后才放行也不撤销第二轮排好的顺延闹钟。\nC34（恢复旧包把 updatedAt 恢复成旧值）：scheduled_task_engine._claimAndRun 加参数 unconsumedOnly，只有到点扫描传 true——认领事务内再核「计划点严格晚于当前 consumedThroughMs」，否则按已消费返回；暂停补跑两条路径（resumeTask catchUp、confirmResumeCatchUp）保持默认 false、行为不变。\n用例：到点扫描等通知权限期间手动执行并重导扫描前的包，放行后按水位判已消费不重复执行（新增测试替身 _PermissionPausingGateway）。\n实际执行（主会话，运行停下、无子代理时，一次只跑一个）：\n1. 三条新用例：flutter test --concurrency=1 test/storage/restore_backup_test.dart --name \"名单内无账待办|同版日程两轮重排|到点扫描等通知权限期间\" → 3 条全过。\n2. 反向对照：三处修复各临时关掉再跑同三条 → C32「提醒对账和后续同步未收敛」、C33 多出一次 cancel:schedule:quiet、C34 executedCount 实际 1；随后五个源文件按字节还原（cmp 一致）。\n3. 导入这五个改动源文件的 13 个测试文件整体串行跑两遍（清理静态检查提示前后各一遍）→ 各 357 条全过、0 失败。\n4. 对六个改动文件 flutter analyze → 无问题。顺带清掉这三个文件里此前修订轮留下的 4 条静态检查提示（reminder_commander 2 条、schedule_reminder 1 条、测试文件 1 条），不改变行为。\n未执行：完整 npm run check、Kotlin 编译、真机——留给第 13 步门禁与后续。\n提醒：全量 flutter analyze 此刻还有 36 条问题（35 条提示，加 test/settings/auto_backup_preferences_test.dart:93 一处编译错误 SerialWriteQueue 未定义），都在我这次没碰的文件里、来自此前的施工与修订轮，留给门禁的修复轮。\n已知不在本次范围：日程基础点已过之后才开始的普通同步仍会按「过点不排」撤掉发布门顺延的闹钟（P1-1 既有行为，未运行验证）。\n- C32：已关闭——cc_helper_app/lib/notify/recovery_reconciler.dart:343-353 交出本轮任务快照，cc_helper_app/lib/notify/reminder_engine.dart:128-150 与 cc_helper_app/lib/notify/reminder_commander.dart:169-190、250-257、293-307 按完成状态、截止时间、版本和提醒配置放行变更，撤桥前再核对任务及台账，cc_helper_app/test/storage/restore_backup_test.dart:1209-1255 已断言原无账任务跨分钟前排桥、未改活账受保护、旧快照不撤新桥且两次回调只投一次（本轮仅静态核对，按要求未运行测试）。\n- C33：未关闭——cc_helper_app/lib/notify/schedule_reminder.dart:109-118、145-152、175-187、211-229 在同一 isolate 内能拦住已登记的旧批次，但新批次排桥成功后若复读失败就没有登记，旧批次仍可过点撤桥，且 cc_helper_app/test/storage/restore_backup_test.dart:1495-1498、1625-1652 用的是 07:30 截止时提醒，按 cc_helper_app/lib/notify/reminder_planner.dart:460-469、513-514 和 cc_helper_app/lib/notify/publish_gate.dart:185-188，07:33 已超窗，未覆盖意见要求的 08:05 仍可投递的顺延目标（未运行测试）。\n- C34：已关闭——cc_helper_app/lib/storage/storage_service.dart:4674-4703、4796-4798 保留同规则较新水位与执行时刻，cc_helper_app/lib/notify/scheduled_task_engine.dart:1218-1225、1356-1362、1877-1885、1899-1906、1922-1961 仅对普通到点扫描在认领事务内拒绝不晚于现水位的计划点，两条确认补跑路径不受此限，cc_helper_app/test/storage/restore_backup_test.dart:400-413、1846-1899 已断言权限等待期间手动执行再重导旧包后仅有一条待办且执行时间和水位均未回退（未运行测试）。\n- **C35（high）** cc_helper_app/lib/notify/schedule_reminder.dart:180-186、203-228，cc_helper_app/lib/notify/todo_alarm_bridge.dart:184-189、211-243：新批次即使排桥返回 false 或撤桥失败，只要复读内容一致也会写入 _settled。若第二轮临时排桥失败、第一轮在基础点前恢复且桥已可用，第一轮仍被跳过，设备上可能没有任何闹钟。 → 建议：按设备动作返回值记录是否成功，保留此前成功的记录，成功排桥后也要防止复读异常丢掉本次记录。补测第二轮返回 false、第一轮过点前接手成功，以及排桥成功后复读一次失败、旧批次跨点放行两种顺序。\n- **C36（low）** cc_helper_app/lib/notify/schedule_reminder.dart:112-126、149-152、175-177、211-225：静态 _settled 为每个处理过的日程保留记录，普通删除或导入另一批日程后，已消失的 ID 不再进入遍历，首次复读发现已删除也会提前返回。只有设备动作在途时恰逢删除才会执行 remove，长期运行时历史 ID 会持续累积。 → 建议：按仍在执行的批次保留必要记录，当没有更早的同步批次可能访问时释放对应记录，并覆盖多轮导入、删除及清空后的回收。\n\n## 第二次收尾核对（主会话处理剩余意见）\n- 处理说明：主会话于 2026-12-15 决定直接修复并再次交独立复核，未代用户接受任何未关闭项。上次收尾核对确认 C32、C34 已关闭，C33 的登记时机与用例覆盖未达标，并新发现 C35、C36。原件见 29186790 与上一运行的收尾核对记录，改动前已在本地保留 1c9b8ebe。以下五项请按当前代码逐条核对，原意见中的行号指修复前版本。\nC32 由恢复对账交出任务快照，普通同步按完成状态、截止日期及时刻、截止版本与提醒配置比较任务。名单内新设提醒也能及时排程，未改动的待裁决活账仍受保护。用例覆盖阻塞期间为无账待办设下一分钟提醒、跨分钟前排桥、到点只发一次。\nC33 日程同步在读库前取批次号，发布门顺延单独取号。设备操作成功即在复读前登记。更新批次已处理同一版本时，旧批次跳过。用例改成 08:30 开始、提前一小时，第二轮在 07:30 前排好顺延闹钟，07:31 放行首轮仍保留 08:05 的目标，到点经发布门只投一次。\nC34 定时任务只在普通扫描认领事务中要求计划点晚于当前消费水位。明确确认的暂停补跑保留原行为。用例覆盖等待权限期间手动执行、重导旧包、再放行扫描。\nC35 排程和撤销返回失败不登记，保留之前的成功记录。新增两条用例，分别覆盖新批次排程失败后首轮过点前接手、排程成功后复读失败且首轮跨点放行不撤销。\nC36 全量同步与顺延都在 finally 中注销批次。没有更早批次可能读取的登记随即移除，没有在途批次时清空。用例覆盖多轮替换、删除和清空后登记数归零。以上用例在 test/storage/restore_backup_test.dart。\n主会话串行验证了四条日程用例。反向对照中，忽略设备返回值、延后登记、不回收、取消跳过分别触发 1、1、4、2 条预期失败，每次都按字节还原。八个相关文件 335 条通过。\n按正式检查的格式策略整理已跟踪文件后，修复静态分析的 46 条问题，其中包括测试缺少队列导入、恢复分支仅在返回 Future 时等待。全量 flutter analyze 无问题。本批 21 个测试文件首次 558 通过、17 失败。修复对话页测试视口、生命周期迁移顺序、会话与队列创建环境和归档回收的等待条件后，复测 575 条通过。\n主会话额外启动的一遍 npm run check 已中止，未计通过。中断前有 11 条清空入口点击失败、1 条示例日期与系统日期重合，小组件启动用例还在等待。另改三个测试文件，点击前滚动到目标，笔记日期避开设备当天且保留整包断言，小组件让内存盘事务与平台消息各自推进，暂停写入时检查快照并在放行后核对业务读取。三个文件定向 28 + 6 条通过，静态分析无问题。请一并核对这些测试的断言是否有效。\n完整检查由第 13 步执行。Kotlin 编译另行核对。真机走查和装机仍暂缓。\n- C32：已关闭——本次仅静态核对，未运行测试、构建或设备检查，cc_helper_app/lib/notify/recovery_reconciler.dart:343-347 交出任务快照，cc_helper_app/lib/notify/reminder_engine.dart:128-150 与 cc_helper_app/lib/notify/reminder_commander.dart:172-184 按完成状态、截止日期及时刻、版本和提醒配置保护未变任务，cc_helper_app/test/storage/restore_backup_test.dart:1224-1271 断言名单内无账待办新设提醒后跨分钟前已排桥、超窗活账仍保留、到点回放实际载荷只发布一次。\n- C33：已关闭——cc_helper_app/lib/notify/schedule_reminder.dart:109-128、151-166、241-255 在读库前取批次号，顺延独立取号，旧轮遇到更新轮已处理的同版事件即跳过，cc_helper_app/test/storage/restore_backup_test.dart:1640-1689 用 08:30 开始、提前一小时的同版事件断言 07:31 放行首轮后仍仅有一次排桥且 08:05 目标有效。\n- C34：已关闭——cc_helper_app/lib/storage/storage_service.dart:4684-4709 保留同规则的较新水位和执行时刻，cc_helper_app/lib/notify/scheduled_task_engine.dart:1877-1885、1922-1959 在普通扫描的认领事务中拒绝不晚于当前水位的计划点，两个明确补跑入口 1218-1225、1356-1362 沿用默认分支，cc_helper_app/test/storage/restore_backup_test.dart:1946-1999 断言等待权限时手动执行再重导旧包后只创建一条待办且执行时刻不回退。\n- C35：已关闭——cc_helper_app/lib/notify/schedule_reminder.dart:191-199、273-293 将排桥和撤桥的实际返回值传给登记函数，失败时不动此前记录，成功时先登记再复读，cc_helper_app/test/storage/restore_backup_test.dart:1701-1734 覆盖新轮排桥失败后旧轮接手和成功后复读失败仍挡住过点旧轮撤桥两种顺序。\n- C36：已关闭——cc_helper_app/lib/notify/schedule_reminder.dart:137-139、164-166、202-213 在全量同步和顺延的 finally 中注销批次，按最早在途批次清除无用记录并在全部结束时清空，cc_helper_app/test/storage/restore_backup_test.dart:1679-1689、1736-1752 断言重叠期间保留登记、结束后归零及多轮替换和清空后不累积。\n\n### 第二次收尾核对新增意见\n\n出自运行 dwfrun-faa414a6-d5d4-412a-94dd-b985e4cf4511。本轮测试意见原编号 T1，与首轮重名，此处及之后统一记为 T18。\n- **C37（high）** cc_helper_app/lib/notify/reminder_engine.dart:118-135、147-150，cc_helper_app/lib/agent/commands/todo_commands.dart:258-279，cc_helper_app/lib/core_logic/todo/todo.dart:821-833，cc_helper_app/lib/notify/reminder_commander.dart:599-646，cc_helper_app/lib/notify/publish_gate.dart:169-172、276-279：恢复首发阻塞期间，给无账待办设 18:01 截止提醒，等排桥完成后又改成 19:01 截止、提前一小时提醒，两次基础点都是 18:01，但第二次编辑递增了截止版本并保留活账。普通同步和恢复收尾都会命中 sameTarget 而不更新桥上的载荷，旧快照也无法处理已改任务，到点唯一的旧版本载荷会被发布门按 oldRevision 丢弃。 → 建议：让截止版本变化时即使目标时刻相同也能用新版本重挂闹钟，保持同目标不空增技术代。补测阻塞期间连续上述两次编辑，在 18:01 前放行恢复，核对最后有效载荷的截止版本与库内相同并回放验证只发一次。\n- **T18（medium）** cc_helper_app/test/storage/restore_backup_test.dart:484-497、1507-1509、1685-1698，cc_helper_app/test/notify/reminder_engine_fakes.dart:52-59，cc_helper_app/lib/notify/publish_gate.dart:179-183、348-349：新增的 08:05 投递断言把手写的 deferredAlarm 送入发布门，桥状态只核对了 ID、版本和时刻。若实际排桥载荷的 generation 误改为非零，真实回调会转入重新对账，测试仍会拿固定的 0 得到已投递结果。 → 建议：从 bridge.scheduled.single 取出本轮实际载荷，核对 source 和目标时刻，并用同一载荷两次调用发布门，保留只发布一次的断言。\n\n## 第三次收尾核对（主会话处理新增意见）\n- 处理说明：主会话在 2026-12-15 对第二次收尾核对新增的 C37 与 T18（原输出 T1）逐项修复。两次独立核对原记录见 29186790、42f38ecb。C32 至 C36 在第二次复核中均已关闭。本次未替用户接受缺陷。原意见行号指修复前版本。\nC37 在真实恢复监听的测试中已复现。18:01 截止改成 19:01 截止并提前一小时提醒，设备载荷版本实际为 2，库内为 3。TodoStore 在写入成功且活账技术代相同时记录改期后的版本。指挥器在同一目标重挂前重新核对该标记，成功才按版本和技术代确认。失败可重试，并发同步不重复更新。标记只留本会话，终态、删除、换代、清空及待办恢复提交时清理，冷启动和恢复对账仍按现行记录强制重挂。\n恢复测试在到点前结束阻塞，断言实际载荷版本 3、技术代 1、目标不变，旧载荷被拒绝，实际新载荷重复回调只投一次。指挥器另测普通与免打扰两个分支，包括写盘失败、排程失败、并发重试和仅改标题。\nT18 改用 bridge.scheduled.single，核对来源、目标、编号、截止版本与技术代，08:05 用同一个设备载荷回调两次，核对只投一次。临时将日程技术代改为 1 后，测试在实际值 1 与期望值 0 不符处失败。\n主会话验证了六条定向用例和两条重试用例，四个改动文件 flutter analyze 无问题。单独去掉冷启动联动透传或三条规则中的任一观测点，各在相应断言处失败。五次反向对照都按字节还原，五条正向复测通过。Android 调试 Kotlin 离线缺少 checker-qual 3.41.0，改由项目的依赖源解析后 :app:compileDebugKotlin 通过。正式检查由本工作流执行，装机和真机验收仍暂缓。\n- C37：已关闭——只读核对（未运行测试或构建）确认 cc_helper_app/lib/storage/storage_service.dart:989-1009、1042-1051 在写盘成功后登记同代改期，cc_helper_app/lib/notify/reminder_commander.dart:599-654 在同目标排桥前复核标记、沿用技术代并仅在成功后确认，cc_helper_app/test/storage/restore_backup_test.dart:1273-1319 在首发阻塞期间连续改期、到点前放行，核对实际载荷版本与库内均为 3、技术代仍为 1、目标仍为 18:01，回放旧载荷被拒且新载荷两次回调只投一次。\n- T18：已关闭——只读核对（未运行测试）确认 cc_helper_app/test/storage/restore_backup_test.dart:484-497、1739-1754 从桥实际记录的 scheduled.single 取得排程，核对 08:05、alarm、schedule:quiet、版本 1 和技术代 0，向发布门两次传入同一 payload 并断言只投一次，能识别 cc_helper_app/lib/notify/publish_gate.dart:179-183、348-349 所示的非零技术代转对账分支。\n- **T19（medium）** cc_helper_app/test/notify/reminder_commander_test.dart:648-674，cc_helper_app/test/support/fake_raw_store.dart:105-112，cc_helper_app/lib/storage/storage_service.dart:825-826、1042-1051：新用例让版本 2 写盘失败后，只拿盘上的版本 1 同步，随后又成功写入版本 2。按代码推演，即使把刷新标记的清理和登记误移到写盘之前，错误登记的 (2, 1) 也匹配不到 (1, 1)，后续成功写入又掩盖了错误，现有断言无法识别这一回归。 → 建议：写盘失败后直接断言 needsAlarmRefresh(id, 2, 1) 为假，再在版本 2 排桥失败、等待重试时注入版本 3 写盘失败，确认版本 2 的刷新请求仍在且并发重试只成功重挂一次。", "");
        open.splice(0, open.length, ...latest);
        const lines = [
          "主会话于 2026-12-15 处理第三次收尾复核新增的 T19。上轮已关闭 C37、T18，记录见 97632a74。本轮仅修改 test/notify/reminder_commander_test.dart，保留正式检查与全部验收条件。",
          "原测试在错误地提前登记和清理后仍两条通过。现对正常、免打扰两组测试注入两次真实写失败，分别断言失败原因、写入尝试、盘上原文不变。第一次确认版本 2 没有登记。版本 2 已落盘但设备重挂失败时再让版本 3 写盘失败，核对版本 2 的待重挂请求仍在，版本 3 没有登记。并发重试成功后检查登记已经清除。",
          "主会话临时调换生产代码顺序验证。把清理和登记都放在写入之前时，两条都在第 673 行按预期失败。只把清理提前时，两条都在第 691 行按预期失败。每次还原 storage_service.dart 后均逐字比对，最终两条正向用例通过，单文件静态分析无问题。测试命令为 flutter test --no-pub --concurrency=1 --reporter expanded --plain-name 同目标改期后更新载荷失败 test/notify/reminder_commander_test.dart。",
        ];
        const remedy: ResidualRemedy = { action: "handled", note: lines.join("\n") };
        return remedy;
  },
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
  if (batch.id === "PA-3A") {
    if (steps.length !== 16 || !steps[15].includes("换机走查")) throw new Error("PA-3A 工单发生变化，请重新核对换机走查范围。");
    steps = steps.map((s, i) => i === 15 ? "换机恢复走查暂缓。依工单第 7 节第 6 项在设计文档第一章列出逐项未走查和包大小未实测，保留将来实机验收所需步骤。" : s);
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
  const what = JSON.stringify(open);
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
      `修订回应：${again.responses.join("；")}`,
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
  const what = JSON.stringify(open);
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
      `修订回应：${again.responses.join("；")}`,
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
    `${batch.id} 第三次收尾核对已关闭 C37 和 T18。主会话处理了新增意见，交新核对员复核 ${open.length} 项（${open.map((one) => one.id).join("、")}）。${clip(handled.split("\n")[0], 600)}`,
  );
  await restoreStopRecords();
  await touchLedger();
  if (forMerge && !(await stageAllOrFail(batch))) return null;
  const checker = spawn(forMerge ? `合并收尾核对员·${batch.id}·一` : `收尾核对员·${batch.id}·四`, withModel(P_CONFIRM_FIX, "strong"));
  const confirm = await askFixConfirm(
    checker,
    [
      "主会话在运行停下时直接处理了一批评审意见（不是修订员做的）。请从代码独立确认每条是否真的关闭（不要采信处理说明），并找出处理引入的新问题。只读，不改任何文件。",
      forMerge ? `批次 ${batch.id}：把 origin/${batch.branch} 合进当前分支。合并工单：${order}。` : `批次 ${batch.id}。工单：${order}。`,
      `待确认的意见：${JSON.stringify(open)}`,
      `处理说明（主会话直接处理，逐条对应意见编号）：${clip(handled, 3000)}`,
      "本次仅核对 T19，checks 给一项，item 只填 T19，证据用当前文件及行号。查 cc_helper_app/test/notify/reminder_commander_test.dart 中同目标改期后更新载荷失败的两组用例、test/support/fake_raw_store.dart 的写失败以及 lib/storage/storage_service.dart 中 _writeTasks 和 needsAlarmRefresh。独立判断两处失败若被提前修改刷新标记，测试能否检出。只读，不运行测试。仅将本次测试改动引入的具体问题放入 newIssues，附可复现条件和证据。",
      "意见说的是「整件事没做」或涵盖几处的，逐项核对，都做了才算关闭；只做了一部分的算未关闭，写明缺哪几项。",
      "",
      rules(false),
    ].join("\n"),
  );
  const outcome = remainingAfter(confirm, open);
  outcome.left = closeLatest(confirm, open);
  trail(batch).push(
    "## 第四次收尾核对（主会话补强失败时序测试）",
    `- 处理说明：${handled}`,
    ...outcome.checks.map((one) => `- ${one.item}：${one.closed ? "已关闭" : "未关闭"}——${one.evidence}`),
    ...findingLines(outcome.fresh),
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
  const recheck = [...tail];
  const last = await askResidualDeadlock(batch, recheck, label);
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
  const rest = await residualCheck(batch, recheck, forMerge, order, last.note);
  if (rest === null) return { left: tail, note: last.note, skipped: false, stopped: true };
  if (rest.length > 0) {
    state.stopped = `${batch.id} 评审意见关不掉：第四次收尾核对仍有 ${rest.length} 项未关闭或新发现。${rest.map((item) => `${item.id} ${item.problem}`).join("。")}`;
    return { left: rest, note: last.note, skipped: false, stopped: true };
  }
  return { left: rest, note: last.note, skipped: false, stopped: false };
}



function closeLatest(confirm: FixConfirm, open: ReviewFinding[]): ReviewFinding[] {
  return open.filter((item) => {
    const matches = confirm.checks.filter((one) => one.item === item.id);
    return matches.length !== 1 || !matches[0].closed || matches[0].evidence.trim() === "";
  });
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


// PA-3A 工单 §4 要求在归档键加入前，实测一次包含联动记录的 23 键版本。
async function checkPa3Intermediate(context: BatchContext, changed: string[], handoffs: string[]): Promise<boolean> {
  const batch = context.batch;
  const expected = { tools: 77, backupKeys: 23, clearSlots: 15, journalVersion: 9, moduleKeys: 9, dataCenterModules: 8 };
  const names = "schemaVersion exportedAt threshold notify dnd analytics categories items weights weightSettings ledgerEntries todo personalMemory preferences weeklySummaries notes habits chat schedule sleep ledgerBudget scheduledTasks crossDomainLinks".split(" ");
  const tests = [
    "test/storage/storage_export_clear_queue_test.dart", "test/storage/chat_history_backup_test.dart",
    "test/storage/auto_backup_store_test.dart", "test/settings/data_group_auto_backup_test.dart",
    "test/storage/restore_backup_test.dart", "test/agent/cross_domain_backup_test.dart",
  ];
  const label = "归档接入前的 23 键检查";
  const rounds = stageLog(batch, `- ${label}：`);
  let fixes = 0;
  let pauses = 0;
  for (let attempt = 1; attempt <= GATE_FIX_ROUNDS + GATE_HOLE_LIMIT + 1; attempt += 1) {
    log(`${label}，第 ${attempt} 次。`);
    const out = await runNode([`${TOOLS_DIR}/census.mjs`, "--expect", JSON.stringify(expected)], 180_000);
    const data = lastJsonLine(out.stdout);
    const counted = asRecord(data?.counted);
    const keys = asStringArray(asRecord(data?.detail)?.backupKeyNames);
    if (counted !== null) report(censusRow(counted), "census");
    const matched = out.exitCode === 0 && data?.ok === true && data.nailsConsistent === true &&
      Object.entries(expected).every(([k, n]) => counted?.[k] === n) &&
      keys.length === names.length && names.every((name) => keys.includes(name));
    let notRun = out.exitCode === -1 || out.exitCode === 1 || data === null;
    let issue = `计数工具退出码 ${out.exitCode}，${countedTextOf(counted)}。实际字段 ${keys.join("、")}。测试计数 ${JSON.stringify(data?.nails)}。${clip(out.stderr, 600)}`;
    if (matched) {
      const tested = await runTargeted(tests);
      if (tested.passed && /\+[1-9]\d*:\s*All tests passed/.test(tested.summary)) {
        const message = `${label}通过，${countedTextOf(counted)}，三处测试计数一致，${tests.length} 个文件定向测试通过。`;
        rounds.push(message);
        await rounds.flush();
        verifiedList.push(message);
        handoffs.push(message);
        log(message);
        return true;
      }
      notRun = tested.notRun;
      issue = `定向测试未通过或未读到有效通过条数。${tested.summary}`;
    }
    rounds.push(`第 ${attempt} 次未通过，${clip(issue, 300)}`);
    if (!notRun && fixes < GATE_FIX_ROUNDS) {
      fixes += 1;
      const worker = spawn(`联动备份检查修订员·${batch.id}·第${fixes}轮`, withModel(P_FIX, "fast"));
      const fix = await askFix(worker, [
        `${label}没有通过。工单 ${context.order} 第 1–13 步已施工。此刻仅有原 22 键及 crossDomainLinks，chat.archives 留到第 14 步。`,
        "只修失败及直接原因，逐项回应。先查生产导出及恢复，再核对各处精确断言。不得删减测试、放宽断言、改计数工具或预先实现归档。流程会重新对账并串行复测。",
        issue, rules(false),
      ].join("\n"));
      for (const path of fix.changedFiles) if (!changed.includes(path)) changed.push(path);
      const reply = `第 ${fixes} 轮修订，${fix.responses.join("；")}。待核对 ${fix.uncertain.join("；") || "无"}`;
      rounds.push(reply);
      handoffs.push(reply);
      continue;
    }
    await rounds.flush();
    if (pauses >= GATE_HOLE_LIMIT) break;
    pauses += 1;
    const action = await gatePause(batch, `${label}第 ${attempt} 次未通过，尚未派第 14 步。`, clip(issue, 6000), label);
    if (!action.retry) return false;
    await closeReplayCache(`pa3-intermediate:${pauses}:${fingerprint(state.holeLog.join("\n"))}`);
  }
  state.stopped = `${label}仍未通过，暂停归档接入。`;
  return false;
}

// ── 施工批次：按工单分步实现 → 两位评审员分头挑毛病 → 修订并复核 → 第三方确认 ──
/** 施工第一阶段：每一步换一个新的施工员，按工单做完一步，把交接说明传给下一步。 */
async function buildSteps(context: BatchContext): Promise<ReviewState | null> {
  const batch = context.batch;
  const chapter = chapterOf(batch);
  const handoffs: string[] = [];
  const changed: string[] = [];
  const reportedTests: string[] = [];
  const stepList = context.steps;
  for (let index = 0; index < stepList.length; index += 1) {
    if (batch.id === "PA-3A" && index === 13 && !(await checkPa3Intermediate(context, changed, handoffs))) return null;
    const builder = spawn(`施工员·${batch.id}·第${index + 1}步`, withModel(P_BUILD, "fast"));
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
        handoffs.length === 0 ? "（你是第一步）" : handoffs.join("\n"),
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
  const correctReviewer = spawn(`正确性评审员·${batch.id}`, withModel(P_REVIEW, "strong"));
  const testReviewer = spawn(`测试有效性评审员·${batch.id}`, withModel(P_REVIEW, "fast"));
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
  if (reviewed.open.length === 0) {
    log("评审没有提出意见，不需要修订。");
    return reviewed;
  }
  const reviser = spawn(`修订员·${batch.id}`, withModel(P_FIX, "fast"));
  const correctReviewer = spawn(`正确性评审员·${batch.id}·复核`, withModel(P_REVIEW, "strong"));
  const testReviewer = spawn(`测试有效性评审员·${batch.id}·复核`, withModel(P_REVIEW, "fast"));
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
        `意见：${JSON.stringify(open)}`,
        "",
        "返回：逐条回应、改动文件、拿不准的事。",
        "",
        rules(false),
      ].join("\n"),
    );
    const recheck = [
      "修订员已回应并修改。请逐条确认你提的意见是否关闭：打开文件核对，不要凭上一次的印象。",
      "仍成立的保留并说明；已关闭的不要再列。另外看修订有没有引入新问题（新问题的编号接着往下编）。",
      `修订回应：${responses.responses.join("；")}`,
      `本轮仍未关闭的意见：${JSON.stringify(open)}`,
      "",
      rules(false),
    ].join("\n");
    // 两位复核员看的是同一份修订，互不依赖；后面的第三方确认要看到两份结论，这里等齐。
    const [correctLeft, testingLeft] = await Promise.all([
      askReview(correctReviewer, `你复核正确性（C 系列），只使用 C 编号。工单 ${context.order}。\n${recheck}`),
      askReview(testReviewer, `你复核测试有效性（T 系列），只使用 T 编号。工单 ${context.order}。\n${recheck}`),
    ]);
    const combined = [...correctLeft.findings, ...testingLeft.findings];
    open = combined.filter((one, position) => combined.findIndex((other) => other.id === one.id) === position);
    log(`修订第 ${round + 1} 轮结束：两位评审员复核后仍认为未关闭的正确性 ${correctLeft.findings.length} 条、测试有效性 ${testingLeft.findings.length} 条。`);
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
  if (revised.originals.length === 0) {
    log("评审没有提出意见，不需要第三方确认。");
    return { ok: true, skipped: false, stopped: false };
  }
  let open = revised.open;
  let responses = revised.responses;
  // 第一轮一定做：评审员修后复核说「都关了」不算数（同一个人修后重读会锚定在自己上一次的结论上），要由没参与的人从代码确认。
  for (let round = 0; round < 2 && (round === 0 || open.length > 0); round += 1) {
    const confirmer = spawn(`确认员·${batch.id}${round === 0 ? "" : "·二"}`, withModel(P_CONFIRM_FIX, "strong"));
    const confirm = await askFixConfirm(
      confirmer,
      [
        "你没有参与过前面的讨论。请从代码独立确认每条评审意见是否真的关闭（不要采信修订说明），并找出修订引入的新问题。只读，不改任何文件。",
        "",
        `批次 ${batch.id}。工单：${context.order}。本批改动文件：${revised.changedText}`,
        `最初的意见（checks 必须覆盖这里的每一条，item 填编号，如 C1、T3）：${JSON.stringify(revised.originals)}`,
        `修订回应：${responses.responses.join("；")}`,
        `复核或上轮确认后仍未关闭的意见：${open.length === 0 ? "无（请仍逐条独立确认，不要采信）" : JSON.stringify(open)}`,
        "复核或上轮确认新增的意见也要独立核对。仍成立且不属于最初意见的逐条放进 newIssues，保留原编号和证据。",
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
    log(`第三方确认（第 ${round + 1} 次）：原意见判定仍未关闭 ${outcome.left.length} 条，新发现 ${outcome.fresh.length} 条。`);
    if (open.length === 0) break;
    if (round === 0) {
      const again = await askFix(
        revised.reviser ?? spawn(`修订员·${batch.id}`, withModel(P_FIX, "fast")),
        [
          "第三方确认员认为下面这些意见还没关闭，或者是修订引入的新问题，请处理。认同的修掉，不认同的给出证据。",
          `意见：${JSON.stringify(open)}`,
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
const KIND: BatchSpec["kind"] = "build";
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
const LAUNCH_BATCH = "PA-3A";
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
    phase("按工单分步实现");
    await announceBatch(context, false);
    await publishLedger(`按工单分步实现（共 ${context.steps.length} 步，每一步换一名施工员）`);
    const work = await buildSteps(context);
    if (work === null) {
      const skipped = noteOf(picked).status === "已跳过";
      stage = { ok: false, skipped, stopped: !skipped };
    } else {
      phase("两位评审员分头挑毛病");
      await publishLedger("两位评审员并行评审：一位看正确性，一位看测试有效性");
      const reviewed = await reviewStage(context, work);
      phase("按评审意见修订并复核");
      await publishLedger("修订员逐条处理评审意见，两位评审员各自复核");
      const revised = await reviseStage(context, reviewed);
      phase("请没看过的人确认问题都关了");
      await publishLedger("没参与过的确认员从代码独立确认每条意见是否关闭");
      stage = await confirmStage(context, revised);
      if (stage.ok) {
        phase("跑静态检查、定向测试与完整检查");
        await publishLedger("跑静态检查、定向测试与完整检查（完整检查通常七分钟上下）");
        context.testFiles = await collectTestFiles(revised.reportedTests);
        stage = await gateStage(
          context,
          `这是施工批次：改动来自按工单施工与评审修订。各步交接：${clip(revised.handoffs.join("\n"), 3000)}`,
        );
      }
    }
    if (stage.ok) {
      phase("口径对账后提交并推送");
      await publishLedger("口径对账，然后提交并推送 main");
      // 合并批的分支被决定不采用时也走这条流水线：整章从零实现，提交标题里写明。
      const rebuilt = picked.kind === "merge";
      stage = await censusCommitLand(
        picked,
        `[${picked.id}] ${picked.title}${rebuilt ? "（分支不采用，按设计文档从零实现，含已定缺口）" : ""}`,
        `父提交 ${context.parent}。`,
        "这是施工批次：改动来自按工单施工与评审修订。",
        context.testFiles,
      );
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
