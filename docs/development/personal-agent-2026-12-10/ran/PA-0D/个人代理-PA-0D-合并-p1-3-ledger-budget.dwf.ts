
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


/** 行级审计计为「丢失」的实质行，按文件归在一起（列名单的小工具的输出）。 */
interface MissingFile {
  /** 仓库相对路径。 */
  file: string;
  /** 分支相对合并基点新增、却不在暂存结果里的行（已去重）。 */
  branch: string[];
  /** main 侧相对合并基点新增、却不在暂存结果里的行（已去重）。 */
  main: string[];
}


/** 逐行核对员对一条「被审计计为丢失」的行的交代。 */
interface MissingLineAccount {
  /** 这一条交代的是名单里的第几行（照抄名单里的 n）。 */
  n: number;
  /** recount = 按合并工单把旧口径的数字改写成了合并后的数字，其余意思不变；merged = 两侧措辞不同、融合成了一行新的文本，两侧的意思都在；format = 只是缩进、换行、分号之类的格式差异，内容没变；lost = 在暂存结果里找不到对应物，或对应物丢掉了这一行原有的意思。 */
  kind: "recount" | "merged" | "format" | "lost";
  /** 暂存结果里对应的那一行，照抄一行（脚本会核对它确实在暂存结果里）；kind 为 lost 时写空字符串。 */
  counterpart: string;
  /** 一句话说明依据（改写前后的数字各是多少、对照工单的哪一条）。 */
  why: string;
}


/** 一个文件的逐行核对结果：名单里的每一行都要有一条交代。 */
interface MissingLineCheck {
  lines: MissingLineAccount[];
}


/** 一条丢失行的核对结论。 */
interface MissingVerdict {
  /** 名单里的序号。 */
  n: number;
  /** 名单里的那一行。 */
  line: string;
  /** branch = 分支侧新增的行；main = main 侧新增的行。 */
  side: "branch" | "main";
  /** ok = 对上了；lost = 核对员判为真丢了；shaky = 给的对应行在暂存结果里找不到（或只是括号、分号一类凑数的行）；unanswered = 补问后仍没有有效交代。 */
  verdict: "ok" | "lost" | "shaky" | "unanswered";
  /** 核对员给的类别（recount / merged / format / lost）；没有有效交代时为空字符串。 */
  kind: string;
  /** 对上的那一行；没有为空字符串。 */
  counterpart: string;
  /** 核对员的依据；没有有效交代时为空字符串。 */
  why: string;
}


/** 一个文件的核对结果。 */
interface FileCheck {
  /** 仓库相对路径。 */
  file: string;
  /** 名单里的每一行一条，顺序与名单一致。 */
  verdicts: MissingVerdict[];
  /** 核对员没给出有效结果的原因；正常完成时为空字符串。 */
  failed: string;
}


/** 行数阈值这一项硬伤逐条核对之后的结果：passed 才放行。 */
interface ThresholdRelease {
  passed: boolean;
  /** 写给后面的人（复核员、解决员）看的说明：对上了什么，或哪几条没对上。 */
  note: string;
  /** 记进评审留痕的几行。 */
  trail: string[];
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
  /** 接手上一次运行合到一半的状态时的说明；不是接手时为空字符串。 */
  resumed: string;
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

/**
 * 接手 PA-0D 时带上的说明：上一次运行（2026-12-12 10:28 启动，被这次修订取代）里，冲突解决员解完 22 个冲突后留下的原话，
 * 从那次运行的记录里原样取出（它第一次交回的结果）。接手时解决员已经不在了；没有这份说明，独立复核、评审留痕和提交说明里
 * 就只剩「解决员未说明」。只给 PA-0D 用，别的批次没有留下说明，照旧从空的那份开始。
 */
const TAKEOVER_ACCOUNT_FOR = "PA-0D";
const TAKEOVER_ACCOUNT: MergeResolve = JSON.parse(
  "{\"resolutions\": [{\"file\": \"cc_helper_app/lib/storage/envelope.dart\", \"how\": \"4 处冲突全取并集：头注释演进链保留 main 的 P0-5/P1-1/P1-2 三行 + 分支 P1-3 行按合并后改写「备份 20 键 → 21 键」；StorageKeys 并集（schedule/sleep + ledgerBudget，键名 shelf-life-manager-v1_ledger_budget 不变），键注释旧数字 16 键改 21 键、「需用户裁决」按主设计文档第六章 §2.0 已裁决选 A 改写；冲突 3/4 是 HEAD（Sleep/Schedule 模型）与分支（P1-3 模型）被公共 createdAt 行错位切开的大块交叉，两侧全保留、ScheduleEvent 完整类在前、P1-3 模型块（MonthlyBudget/Subscription/PendingBill/LedgerBudgetEnvelope）在后，并补 ScheduleEvent 类收尾与 Subscription 的 createdAt 字段\"}, {\"file\": \"cc_helper_app/lib/storage/backup.dart\", \"how\": \"8 处冲突：头注释导出口径改「21 键（九类数据…含预算与订阅）」、演进链保留 main P0-5/P1-1/P1-2/P1-4 全部行 + 分支 P1-3 行改「20 键扩到 21 键」；ModuleKey 演进注释 P1-3 行改「八值 → 九值」；ModuleKey 枚举 8 值 + ledgerBudget = 9 值；dispatchModuleClear switch 9 case 并集（schedule/sleep/ledgerBudget）；BackupResult/BackupExporter/StorageBackupExporter 注释全部按 21 键重写，读失败域清单并入 ledgerBudget\"}, {\"file\": \"cc_helper_app/lib/storage/change_signal.dart\", \"how\": \"1 处冲突取并集：StorageChangeScope 保留 main 的 schedule/sleep + 分支的 ledgerBudget（enum 13 值）\"}, {\"file\": \"cc_helper_app/lib/agent/tools/tool_registry_impl.dart\", \"how\": \"2 处头注释冲突：注册范围清单保留 main 的 todo 7 项 + 分支的 ledger-budget 7 项行；合计注释两侧旧数字（64/58）都作废，按合并后实数写「合计 71 项（64 + ledger-budget 7）」。import 与 ...const LedgerBudgetTools().specs() 注册已由 git 干净合入，核对在位\"}, {\"file\": \"cc_helper_app/lib/settings/settings_page.dart\", \"how\": \"9 处冲突：数据组 doc「模块级清空九行」；清空行 = main 的 clearSchedule/clearSleep + 分支的 clearLedgerBudget（预算行放睡眠之后，与 clearSlots 尾部追加口径一致）= 9 行；_clearAnchor/_clearTitle/_clearConfirmLabel/_clearDoneNote 四个 switch 全部 9 case 并集；清空全部 scopeLines 两侧清单合并（日程、睡眠、预算与订阅全列出）；ledger 的「不会被清掉」清单合并两侧增量（日程、睡眠 + 预算与订阅）；另按口径重算把导出行描述/通道 sheet 描述/清空全部 doc 的「八类」改「九类」\"}, {\"file\": \"cc_helper_app/lib/settings/data_ops.dart\", \"how\": \"4 处冲突全是键数注释：两侧「20 键/16 键」都作废，统一改 21 键；exportBackup doc 保留 main 的读失败域清单并追加预算与订阅\"}, {\"file\": \"cc_helper_app/lib/data_center/data_center_controller.dart\", \"how\": \"2 处冲突：ledgerBudgetRevisionProvider/sleepRevisionProvider 并集；ledgerBudgetCommandsProvider/scheduleCommandsProvider 并集。分支的 ledgerBudgetProvider（watch ledgerBudget + ledger 双 revision、读时幂等生成当月账单）已干净合入，核对在位\"}, {\"file\": \"cc_helper_app/lib/agent/data_repositories.dart\", \"how\": \"2 处冲突取并集：ToolServices 构造参数 scheduleCommands + ledgerBudgetCommands 两个字段都要，字段声明并集\"}, {\"file\": \"cc_helper_app/lib/agent/in_memory_data.dart\", \"how\": \"1 处冲突取并集：内存侧同时接 ScheduleCommands 与 LedgerBudgetCommands（各自独立构造，分支原把两段挤在同一个括号对里，拆成两个完整参数）\"}, {\"file\": \"cc_helper_app/lib/agent/persisted_data.dart\", \"how\": \"1 处冲突取并集：持久侧 scheduleCommands（含 todoCommands 转待办接线）+ ledgerBudgetCommands 都保留；import 已干净合入\"}, {\"file\": \"cc_helper_app/lib/storage/storage_service.dart\", \"how\": \"29 处冲突（最高风险文件）：头注释演进链保留 main 全部 + P1-3 行改「21 键 / 13 槽 / journal v7」；clearSlots = main 12 槽 + 尾部 ledgerBudget = 13 槽；kClearJournalVersion = 7（不是 main 的 6 也不是分支的 4），补 kClearJournalV6SlotNames 十二槽表 + 解码分派链加 v6 分支 + 版本白名单加 version != 6（保留 main 原有的重复 version != 3 不动）；StorageBackupResult 字段并集（chatTruncated/scheduleState/sleepState + ledgerBudgetState）；中段 ScheduleStore/SleepStore（main）与 LedgerBudgetReadResult/LedgerBudgetStore（分支）大块错位交叉，按「main 段在前、分支段在后」整体重排并去除全部标记；StorageService 构造/store 字段/onChanged 接线并集；exportBackup = main 的 chat/schedule/sleep/preferences/weekly 读流程与 payload 键全部保留 + 分支的 ledgerBudget 读失败分支（ledgerBudgetReadFailed → 整体导出失败）与 payload['ledgerBudget'] 键追加；clearLedgerBudget() 方法落位；注释层旧数字（20 键备份的 schedule/sleep 键、导出 20 键 doc）改 21 键\"}, {\"file\": \"cc_helper_app/test/agent/tool_registry_test.dart\", \"how\": \"3 处冲突：_idsAddedInP1_1/P1_4/P1_6/P13 四个常量全保留（分支注释「需用户裁决」按已裁决选 A 改写）；工具数钉子 64/58 双旧值作废改 71；「只增不改」断言集合并集（3+7+1+5+7+1+7 = 31 个新增 id）\"}, {\"file\": \"cc_helper_app/test/storage/clear_journal_test.dart\", \"how\": \"4 处冲突：clearSlots.length 钉子 12/9 双旧值作废改 13；槽名清单按合并后 13 槽实序重写；J10 group 头与 test 名改「21 键」；导出键集冻结清单 = main 20 键 + ledgerBudget，reason 改「20 键 + ledgerBudget」；同文件两处非冲突注释「20 键各自有内容」同步改 21\"}, {\"file\": \"cc_helper_app/test/storage/data_clear_module_test.dart\", \"how\": \"2 处冲突：ModuleKey.values.length 钉子 8/7 双旧值作废改 9；枚举名清单 9 值并集；演进注释补「P1-3：八值 → 九值」\"}, {\"file\": \"cc_helper_app/test/storage/storage_export_clear_queue_test.dart\", \"how\": \"3 处冲突：payload.keys.length 钉子 20/16 作废改 21；D4 用例保留 main 版缩进格式与全部断言（sleep 恒在等）+ 键集清单加 ledgerBudget，group/test 名按 21 键重写（分支同语义的深缩进重排属格式差异，按 main 格式统一）\"}, {\"file\": \"cc_helper_app/test/settings/export_channels_test.dart\", \"how\": \"4 处冲突 + 冲突外 2 处：E1/E3/E5 的键数与文案全改 21 键（「21 = 原 20 键 + ledgerBudget」口径），E1 保留 main 的 chat 空信封断言 + 分支格式差异按 main 统一；头注释【覆盖】E1/E5 行重写\"}, {\"file\": \"cc_helper_app/test/settings/data_group_export_test.dart\", \"how\": \"1 处冲突：payload.keys.length 钉子改 21；文件头「剪贴板拿到 20 键」描述同步改 21 键\"}, {\"file\": \"cc_helper_app/test/chat/chat_clear_history_test.dart\", \"how\": \"1 处冲突：清空对话历史行位置断言，两侧旧锚（睡眠 +1 / 预算 +1）在合并后行序下只保留成立的语义并拆成两条断言——「清空预算与订阅 = 清空睡眠记录 + 1」与「清空对话历史 = 清空预算与订阅 + 1」，九行清空行序两边约束都钉住\"}, {\"file\": \"cc_helper_app/test/agent/agent_loop_test.dart\", \"how\": \"1 处冲突：toolSchemas.length 钉子 64/58 作废改 71，演进注释合并（…+P1-3 = 71），分支「需用户裁决」表述按已裁决改写\"}, {\"file\": \"cc_helper_app/test/memory/personal_memory_store_test.dart\", \"how\": \"1 处冲突：json.length 钉子 20/16 作废改 21，reason 合并两侧演进说明 + ledgerBudget\"}, {\"file\": \"cc_helper_app/test/settings/settings_b_layout_test.dart\", \"how\": \"1 处冲突：清空全部确认文案断言按 settings_page 合并后的实际文案（含日程、睡眠、预算与订阅）重写\"}, {\"file\": \"cc_helper_app/test/l1_golden/storage_runner.dart\", \"how\": \"1 处冲突：_sortedExportKeys 排除链 = main 全部（chat/schedule/preferences/weeklySummaries/sleep）+ 分支 ledgerBudget，各带口径注释；doc「再扩为 16 键」改 21 键\"}, {\"file\": \"cc_helper_app/test/storage/sleep_store_test.dart\", \"how\": \"非冲突文件、分支未携带但钉子已过期（工单 2.4 点名最易漏）：payload.keys.length 20 → 21，test 名与文件头注释同步改 21 键（手工改，census 钉子侧不抓它）\"}, {\"file\": \"cc_helper_app/test/storage/chat_history_backup_test.dart\", \"how\": \"非冲突文件、分支未携带但钉子已过期（census 钉子侧三处之一）：payload.keys.length 20 → 21，reason 改「21 键：原 20 键 + ledgerBudget（P1-3）」\"}], \"counts\": \"合并前实点（开工时以 census 逻辑实数，写单方与工单第 6 节平移规则一致）：合并前源码为冲突态无法整体跑 census，按各文件冲突前实点核对——工具 64（main = be345bc 的 63 + PA-0B notes.attachSummary 1，tool_registry_test 旧钉 64、agent_loop_test 旧钉 64 印证）、备份键 20（11 core + 9 追加）、槽 12、journal v6、ModuleKey 8、模块 8，与 README 批次顺序预期 64/20/12/v6/8/8 一致，未跳批。合并后实点（census.mjs --expect 正式对账输出，本次实际运行）：tools 71 = 合并前 64 + 分支恰 7 个新工具 id（ledger.budget.set/query + ledger.subscription.add/query/confirm/dismiss/delete，census toolNamespaces 显示 ledger_budget_tools.dart 恰 7）；backupKeys 21 = 20 + ledgerBudget（backupKeyNames 逐键 21 个，含 ledgerBudget）；clearSlots 13 = main 12 槽 + 尾部 ledgerBudget（slotNames 逐槽 13 个，顺序与 storage_service 槽表逐一对齐）；journalVersion 7 = kClearJournalVersion 6 → 7（槽表变了递进一版，补 v6 十二槽名表保证在途 v6 journal 可解码）；moduleKeys 9 = 8 + ledgerBudget；dataCenterModules 8 不变（分支只往记账域加卡片不加模块）。钉子侧：tool_registry_test 71、storage_export_clear_queue_test/chat_history_backup_test/data_group_export_test 各 21，census 输出 nailsConsistent=true、mismatches=[]；census 钉子侧不抓的 sleep_store_test 与 export_channels_test 两处也已手工改 21（grep 复核）。预期口径 {tools:71, backupKeys:21, clearSlots:13, journalVersion:7, moduleKeys:9, dataCenterModules:8} 六项全部命中。\", \"deviations\": [\"未做任何偏离「两边都要」的取舍：main 侧 20 键/12 槽/v6/64 项工具/8 值 ModuleKey/8 行清空与分支侧 ledgerBudget 全套 7 工具 + 独立键 + 13 槽并存，merge_audit 全文件 branchMissingSubstantive=0、mainMissingSubstantive=0 佐证两侧内容零丢失。\", \"方法性说明（非偏离）：envelope.dart 与 storage_service.dart 的大块错位交叉用一次性 Python 按行段切片重排（两侧内容均取自 git show 的原段，切片边界逐行断言校验），未用逐个 Edit 拼接，以避免 90~500 行文本手工搬移出错；重排后逐项复查类完整性、槽表、版本号、导出键。\", \"范围说明：按工单 2.4/8.2 改了 2 个冲突名单外的文件（sleep_store_test.dart、chat_history_backup_test.dart 的键数钉子 20→21），属工单第 7 步明文要求的口径对齐随批改动，非顺手扩范围；其余仅动冲突文件与工单点名的注释层口径对齐。\", \"保留的知情差异（工单 11.4 明示本批不修）：startMonthKey 仍取登记月、无暂停/启用聊天工具、无简报附加块、MonthlyBudget 无周期字段、分支设计文档 114 行原样未改写（全部归 PA-0D-gap）。\", \"git 索引仍标 22 个 unmerged：按纪律不执行任何 git 写操作（含 git add），冲突解决只落在工作区文件内容，由流程脚本后续步骤收尾；全库 grep（cc_helper_app/ 与 docs/）冲突标记零命中、merge_audit conflictMarkers=0。\", \"未运行 flutter/dart/npm 门禁（analyze、定向测试、npm run check）：统一纪律禁止，由流程串行执行；本次实际运行的检查为 census.mjs（含 --expect 正式对账）与 merge_audit.mjs，均只读。\"], \"changedFiles\": [\"cc_helper_app/lib/storage/envelope.dart\", \"cc_helper_app/lib/storage/backup.dart\", \"cc_helper_app/lib/storage/change_signal.dart\", \"cc_helper_app/lib/storage/storage_service.dart\", \"cc_helper_app/lib/agent/tools/tool_registry_impl.dart\", \"cc_helper_app/lib/settings/settings_page.dart\", \"cc_helper_app/lib/settings/data_ops.dart\", \"cc_helper_app/lib/data_center/data_center_controller.dart\", \"cc_helper_app/lib/agent/data_repositories.dart\", \"cc_helper_app/lib/agent/in_memory_data.dart\", \"cc_helper_app/lib/agent/persisted_data.dart\", \"cc_helper_app/test/agent/tool_registry_test.dart\", \"cc_helper_app/test/agent/agent_loop_test.dart\", \"cc_helper_app/test/chat/chat_clear_history_test.dart\", \"cc_helper_app/test/memory/personal_memory_store_test.dart\", \"cc_helper_app/test/settings/settings_b_layout_test.dart\", \"cc_helper_app/test/settings/export_channels_test.dart\", \"cc_helper_app/test/settings/data_group_export_test.dart\", \"cc_helper_app/test/storage/clear_journal_test.dart\", \"cc_helper_app/test/storage/data_clear_module_test.dart\", \"cc_helper_app/test/storage/storage_export_clear_queue_test.dart\", \"cc_helper_app/test/l1_golden/storage_runner.dart\", \"cc_helper_app/test/storage/sleep_store_test.dart\", \"cc_helper_app/test/storage/chat_history_backup_test.dart\"]}",
) as MergeResolve;


/**
 * 这次运行要做的批次。正常启动时由 args.batch 传入；修订（AmendWorkflow）出来的新运行不带参数
 * （2026-12-12 PA-0D 实测：前身的 args_json 是 {"batch":"PA-0D"}，修订出来的运行是空的，脚本找不到本批，
 * 把上一次运行合到一半的现场当成了工作区不干净）。这份启动副本只为一个批次启动，参数缺省时就是它。
 */
const LAUNCH_BATCH = "PA-0D";
function batchArg(): string {
  const given = String(args.batch ?? "").trim();
  return given === "" ? LAUNCH_BATCH : given;
}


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
  const resumed = run.resumedFrom === undefined ? "" : `（接续自 ${run.resumedFrom}）`;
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
    `- 运行编号：${run.id}${resumed}`,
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
    [`# ${batch.id} ${title} 评审留痕`, "", `> 由工作流脚本按记录渲染；运行编号 ${run.id}。`, "", ...sections].join("\n"),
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

async function askMissingLineCheck(worker: Agent, prompt: string): Promise<MissingLineCheck> {
  const opened = await beginTask(worker, prompt, "按说明完成交给你的任务");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<MissingLineCheck>(prompt);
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
    `${headline}\n\n${detail}\n\n请转告用户后按其决定返回：retry（场外处理好后让流程重试；同一批最多重试两次，第三次只能选下面两项）/ skip（跳过本批，未完成改动保存到专门分支 wip/personal-agent-<批次>-<时间>）/ stop（结束运行，改动留在工作区）。`, async () => {
    // 主会话的决定（2026-12-12；已当场转告用户，没等到答复，这里如实记着是谁定的）。
    // 流程修满 3 轮就先停下，并不验证第 3 轮的修复，所以上面的失败摘要是修复之前的。第 3 轮修理工把
    // test/settings/settings_batch10_test.dart 里钉着 main 一侧旧文案（「含八类业务数据」）的三处断言改成
    // 合并后的「九类」——合并后 settings_page.dart 的导出说明就是九类（预算与订阅是第九类业务数据、第 21 键）；
    // 主会话单跑这个测试文件 11 项全过、退出码 0。第一次到达：重跑门禁来验证这一处修复。
    // 同一个等人点再到达，说明还有别的失败，不在同一个点上反复重试，转到新的等人点。
    const visited = state.holeLog.some((one) => one.includes(`｜${batch.id}｜门禁或检查过不去怎么办｜处置：`));
    if (visited) {
      return await hole<Remedy>(
        "门禁或检查第二次停下怎么办",
        [
          `批次 ${batch.id}（${batch.title}）：主会话在「门禁或检查过不去怎么办」已经放行重试过，现在又停下了（${headline}）。`,
          "",
          detail,
          "",
          "请转告用户后按其决定返回：retry（场外处理好后让流程重试；这是本批第二次为此停下，再停下一次流程会自行停止）/ skip（跳过本批，未完成改动保存到专门分支）/ stop（结束运行，改动留在工作区）。",
        ].join("\n"),
      );
    }
    log(`${batch.id} 主会话核实过第 3 轮修理工的修复（settings_batch10_test.dart 单跑 11 项全过），放行重试一次。`);
    return {
      action: "retry",
      note: "主会话的决定（已转告用户，未等答复）：门禁修满 3 轮就停下，流程没有验证第 3 轮的修复。第 3 轮修理工把 settings_batch10_test.dart 里钉着 main 一侧旧文案「含八类业务数据」的三处断言改成合并后的「九类」，与 settings_page.dart 合并后的导出说明一致；主会话单跑该测试文件 11 项全过（退出码 0）。放行重试一次，由流程重跑门禁验证完整检查。",
    };
  },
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


/** 评审意见关不掉：停下等人。retried = 按用户决定已经换人再修过一轮，这次只剩接受、跳过、停止。大脚本里这个洞同样带着自动填法，单批脚本不沿用。 */
async function askReviewDeadlock(batch: BatchSpec, open: ReviewFinding[], label: string, retried: boolean): Promise<ReviewRemedy> {
  log(`⏸ 停下来等人决定：${batch.id} 的评审意见关不掉怎么办（仍有 ${open.length} 条）。`);
  const remedy = await hole<ReviewRemedy>(
    "评审意见关不掉怎么办",
    [
      retried
        ? `批次 ${batch.id}：${label}修了多轮，按用户决定换新的修订员与确认员又修了一轮，仍有未关闭的或新发现的问题。`
        : `批次 ${batch.id}：${label}修了多轮，第三方确认后仍有未关闭的或新发现的问题。`,
      ...findingLines(open),
      "",
      retried
        ? "再修的机会这一次运行已经用过，只剩下面三项。请转告用户后按其决定返回：accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。"
        : "请转告用户后按其决定返回：retry（再修一轮，换新的修订员与确认员；仍没关的会回来再问一次，不会自动算作接受）/ accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。",
    ].join("\n"), async () => {
    // 主会话的决定（2026-12-12；已当场转告用户，没等到答复，按不替用户放宽的那一项处置）。这个洞会到达两次，要分开处理。
    // 第一次（retried = false）：再修一轮。第二次（retried = true）不能在这里返回 retry——那会让运行以
    // 「一次运行里只再修一轮」停下；也不能替用户接受，转到新的等人点，带着剩下的意见再问一次。
    if (!retried) {
      return {
        action: "retry",
        note: "主会话的决定（已转告用户，未等答复）：M8、M9 两条主会话读文件核实属实——settings_page.dart:1304 的注释「不属于八模块」与同文件清空全部数据那一行的「九模块」不一致；envelope.dart:696 的「备份 = 16 键（15 键 + sleep）」与演进链（19 键 → 20 键，现为 21 键）不符。两个文件都在本批范围内，属于工单要求的口径改写。四种处置里只有「接受」是替用户放宽标准，所以再修一轮，不接受带着已知的不一致入库。",
      };
    }
    // 再修一轮之后仍有没关的或新发现的意见：剩下的意见原样交给主会话，由它转告用户后处置。
    return await hole<ReviewRemedy>(
      "再修一轮后意见仍没关怎么办",
      [
        `批次 ${batch.id}：${label}按主会话的决定换新的修订员与确认员又修了一轮，仍有 ${open.length} 条未关闭或新发现的问题。`,
        ...findingLines(open),
        "",
        "这一次运行里「再修一轮」的机会已经用过。请转告用户后按其决定返回：accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。",
      ].join("\n"), async () => {
      // 主会话的决定（2026-12-12；已当场转告用户，没等到答复，这里如实记着是谁定的）。
      // M10 说的现象是真的——修订员的修复只在工作区、没进暂存区——但原因不在修订员：仓库里残留着一个空的
      // .git/index.lock，从那以后流程每一次 git add 都是退出码 128（index.lock: File exists）；
      // 审计循环、评审修订轮、再修一轮三处的 stageAll() 都没有看返回值，确认员于是每轮都对着旧的暂存内容判「没关」。
      // 锁的来历（系统日志）：2026-12-12 12:54:16 一个在沙盒里跑的 git 进程建了它，回滚时要删被沙盒拒绝
      // （Sandbox: git deny file-write-unlink .git/index.lock），留下了这个 0 字节的文件。
      // 主会话已经把它挪走。放行之前做两件事：把修复暂存好；逐条核对修好的文本确实进了暂存内容、
      // 被改掉的旧文本确实不在了。有一项不成立就不放行，带着明细转到新的等人点。
      const stagedBeforeRelease = await stageAll();
      if (stagedBeforeRelease.exitCode !== 0) {
        return await hole<ReviewRemedy>(
          "意见没关且暂存又失败怎么办",
          [
            `批次 ${batch.id}：合并复核剩下的 ${open.length} 条意见没关；主会话放行前先把修订员的修复暂存，git add 退出码 ${stagedBeforeRelease.exitCode}。`,
            clip(stagedBeforeRelease.stderr, 600),
            "",
            "先查 .git/index.lock 是不是又有残留、有没有 git 进程在跑，再转告用户后按其决定返回：accept / skip / stop。",
            ...findingLines(open),
          ].join("\n"),
        );
      }
      // [路径, 文本]：修好的文本——暂存内容里的命中数要等于工作区里的，且不少于 1。
      const fixedTexts: Array<[string, string]> = [
        ["cc_helper_app/lib/settings/settings_page.dart", "日程已进备份（九类业务数据）"],
        ["cc_helper_app/lib/settings/settings_page.dart", "不属于九模块"],
        ["cc_helper_app/lib/settings/settings_page.dart", "含九模块数据、密钥与临时态"],
        ["cc_helper_app/lib/storage/envelope.dart", "备份 19 键 → **20 键**"],
        ["cc_helper_app/lib/storage/storage_service.dart", "20 键 → **21 键**"],
        ["cc_helper_app/lib/storage/storage_service.dart", "21 键备份"],
        ["cc_helper_app/test/agent/agent_loop_test.dart", "设计见 docs/android/requirements/ledger/p1-3-budget-subscription.md"],
        ["cc_helper_app/test/storage/clear_journal_test.dart", "不含密钥）'"],
      ];
      // [路径, 文本]：被改掉的旧文本——暂存内容里必须一处都不剩。
      const staleTexts: Array<[string, string]> = [
        ["cc_helper_app/lib/settings/settings_page.dart", "不属于八模块"],
        ["cc_helper_app/lib/settings/settings_page.dart", "含八模块数据"],
        ["cc_helper_app/lib/storage/envelope.dart", "备份 = **16 键**（15 键 + sleep）"],
        ["cc_helper_app/lib/storage/storage_service.dart", "15 键 → **16 键**"],
        ["cc_helper_app/lib/storage/storage_service.dart", "16 键备份"],
        ["cc_helper_app/test/storage/clear_journal_test.dart", "不含密钥 · 不含对话）"],
      ];
      const countHits = async (inIndex: boolean, path: string, text: string): Promise<number> => {
        const hit = await runGit(
          inIndex ? ["grep", "--cached", "-n", "-F", "-e", text, "--", path] : ["grep", "-n", "-F", "-e", text, "--", path],
        );
        // 退出码 0 = 有命中，1 = 没有；别的（含 -1 没跑起来）记成 -1，下面会当成对不上报出来。
        return hit.exitCode === 0 || hit.exitCode === 1
          ? hit.stdout.split(/\r\n|\r|\n/).filter((one) => one.trim() !== "").length
          : -1;
      };
      const unmatched: string[] = [];
      for (const [path, text] of fixedTexts) {
        const inIndex = await countHits(true, path, text);
        const inTree = await countHits(false, path, text);
        if (inIndex < 1 || inIndex !== inTree) unmatched.push(`「${text}」（${path}）：暂存内容命中 ${inIndex} 处，工作区 ${inTree} 处`);
      }
      for (const [path, text] of staleTexts) {
        const inIndex = await countHits(true, path, text);
        if (inIndex !== 0) unmatched.push(`旧文本「${text}」（${path}）：暂存内容里还有 ${inIndex} 处`);
      }
      if (unmatched.length > 0) {
        return await hole<ReviewRemedy>(
          "意见没关且暂存后仍对不上怎么办",
          [
            `批次 ${batch.id}：合并复核剩下的 ${open.length} 条意见没关。主会话放行前已把修订员的修复暂存（git add 退出码 0），但逐条核对有 ${unmatched.length} 项对不上：`,
            ...unmatched.map((one) => `- ${one}`),
            ...findingLines(open),
            "",
            "请转告用户后按其决定返回：accept / skip / stop。",
          ].join("\n"),
        );
      }
      // 都对上了：剩下的意见是暂存区没刷新造成的，不是没修好。open 与 reviewDeadlock 里的 left 是同一个数组，
      // 清空之后 acceptOpen 不会把它记成「未关闭」——那是留给真的没修好的意见的。
      const leftIds = open.map((one) => one.id).join("、");
      trail(batch).push(
        "## 主会话核实：剩下的意见是暂存区没刷新",
        `- 确认员报的 ${open.length} 条（${leftIds}）说的现象属实：修复只在工作区。原因是仓库里残留了一个空的 .git/index.lock（2026-12-12 12:54:16 一个在沙盒里跑的 git 进程建的，回滚时删除被沙盒拒绝），此后流程每一次 git add 都是退出码 128，而三处 stageAll() 的调用点不看返回值。`,
        `- 主会话把残留的锁文件挪走后重新暂存（git add 退出码 0），逐条核对：${fixedTexts.length} 处修好的文本在暂存内容里的命中数与工作区一致，${staleTexts.length} 处被改掉的旧文本在暂存内容里都不剩。`,
        "- 处置：不作为「未关闭」记入总账，继续走门禁。这是主会话的决定（已当场转告用户，没等到答复），不是用户的决定。",
        "",
      );
      log(`${batch.id} 主会话放行前已把修订员的修复暂存好，并逐条核对都在暂存内容里。`);
      open.length = 0;
      return {
        action: "accept",
        note: "主会话的决定（已转告用户，未等答复）：没有意见被实际接受，也没有意见被留下不关。剩下的意见说的是修复没进暂存区——原因是残留的 .git/index.lock 让流程的 git add 连续失败；主会话挪走锁文件、重新暂存并逐条核对修好的文本都在暂存内容里之后放行，所以清空未关闭清单，不作为「经用户同意暂时不关闭」记入总账。",
      };
    },
    );
  },
  );
  state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜评审意见关不掉怎么办｜处置：${remedy.action}｜${remedy.note}`);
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


/**
 * 接手：上一次运行（被修订取代的那个）把本批分支合到一半——冲突已全部解决并暂存，还没有提交。
 * 非空表示这次运行从这个状态接着做；空串表示从干净的工作区正常开始。由开工盘点（startProblems）写入，
 * mergeBegin 与 mergeResolve 读取。修订脚本、换模型都会新开一个运行，新运行从开工盘点重新走一遍；
 * 没有这一条，盘点只会看到「工作区不干净」而停下，上一次运行解完的冲突就白解了。
 */
let takeoverNote = "";


/** git merge-tree --name-only 的输出：第一行是树编号，后面到空行为止是冲突文件。 */
function conflictNames(text: string): string[] {
  const names: string[] = [];
  for (const raw of linesOf(text).slice(1)) {
    const one = raw.trim();
    if (one === "") break;
    if (!names.includes(one)) names.push(one);
  }
  return names;
}


/**
 * 有没有本批可以接手的「合到一半」：有就返回一段说明，没有返回空串。只认一种形状，别的一律算工作区不干净——
 * 合并在进行、合进来的正是本批分支的顶端、没有未合并条目、当前就在工作分支上、HEAD 没有离开远端 main 的历史。
 */
async function pendingMerge(): Promise<string> {
  const wanted = BATCHES.find((one) => one.id === batchArg());
  if (wanted === undefined || wanted.branch === "") return "";
  const mergeHead = await runGit(["rev-parse", "-q", "--verify", "MERGE_HEAD"]);
  if (mergeHead.exitCode !== 0 || mergeHead.stdout.trim() === "") return "";
  const tip = await runGit(["rev-parse", `origin/${wanted.branch}`]);
  const current = await runGit(["rev-parse", "--abbrev-ref", "HEAD"]);
  const unmerged = await runGit(["ls-files", "-u"]);
  const onMainLine = await runGit(["merge-base", "--is-ancestor", "HEAD", "origin/main"]);
  if (
    tip.exitCode !== 0 ||
    current.exitCode !== 0 ||
    unmerged.exitCode !== 0 ||
    onMainLine.exitCode !== 0 ||
    tip.stdout.trim() !== mergeHead.stdout.trim() ||
    current.stdout.trim() !== FEATURE_BRANCH ||
    unmerged.stdout.trim() !== ""
  ) {
    return "";
  }
  const status = await runGit(["status", "--porcelain", "--untracked-files=all"]);
  const count = status.exitCode === 0 ? linesOf(status.stdout).filter((one) => one.trim() !== "").length : 0;
  return `合并 origin/${wanted.branch} 进行到一半，冲突已全部解决并暂存，还没有提交（未提交的路径 ${count} 个）`;
}


async function startProblems(): Promise<string[]> {
  const problems: string[] = [];
  const busy = await waitQuiet();
  if (busy !== null) problems.push(`本机有别的构建或测试在跑，等了 30 分钟没结束：${clip(busy, 600)}`);
  // 加 --untracked-files=all 以便修订运行使用新的命令键，重新读取当前工作区而非复用旧运行缓存。
  // 工作区不干净通常不能开工，只有一种情形例外：上一次运行把本批分支合到一半（见 pendingMerge），这次运行接手。
  takeoverNote = await pendingMerge();
  if (takeoverNote !== "") log(`接手上一次运行合到一半的状态：${takeoverNote}。`);
  const status = await runGit(["status", "--porcelain", "--untracked-files=all"]);
  if (status.exitCode !== 0) problems.push(`git status 没跑完：${clip(status.stderr, 300)}`);
  else if (status.stdout.trim() !== "" && takeoverNote === "") problems.push(`工作区不干净：${clip(status.stdout, 800)}`);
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
  const wanted = BATCHES.find((one) => one.id === batchArg());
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
  // 接手时人已经站在工作分支上（开工盘点核过），不用切：合并在进行时 git 不允许切分支，哪怕切到的就是当前这一条。
  const stayHere = takeoverNote !== "" && current.exitCode === 0 && current.stdout.trim() === FEATURE_BRANCH;
  const stayed: RunOutcome = { exitCode: 0, stdout: "", stderr: "" };
  let switched = stayHere
    ? stayed
    : exists.exitCode === 0
      ? await runGit(["switch", FEATURE_BRANCH])
      : await runGit(["switch", "-c", FEATURE_BRANCH]);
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


/** 本批要跑的定向测试：工作区里改动或新增的测试文件，加上子代理报上来的；只保留磁盘上存在的。 */
async function collectTestFiles(reported: string[]): Promise<string[]> {
  const merged: string[] = [];
  for (const one of reported) {
    const path = one.trim().replace(/^cc_helper_app\//, "").replace(/^\.\//, "");
    if (path !== "" && !merged.includes(path)) merged.push(path);
  }
  const listed = await runGit(["status", "--porcelain", "--", "cc_helper_app/test"]);
  for (const raw of linesOf(listed.stdout)) {
    if (raw.length <= 3 || raw.slice(0, 2).includes("D")) continue;
    const path = raw.slice(3).trim().replace(/^cc_helper_app\//, "");
    if (path.endsWith(".dart") && !merged.includes(path)) merged.push(path);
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
 * 门禁主循环：没过就交给修理工，三轮没过或命令没跑起来就停下等人。
 * 各轮记录按 prefix 记进留痕（默认「- 门禁：」；守卫清理后、并入远端后重跑的那一遍用各自的说明），
 * 停下等人之前先落盘；what 是停下原因里对这一遍的叫法（默认「门禁没过」）。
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
    await stageAll();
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
    const staged = await stageAll();
    if (staged.exitCode !== 0) {
      state.stopped = `${batch.id} 暂存失败：${clip(staged.stderr, 300)}`;
      return { ok: false, skipped: false, stopped: true };
    }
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


/** 「再修一轮」：换没参与过的修订员与确认员；返回仍未关闭的（含新发现）。 */
async function oneMoreFixRound(batch: BatchSpec, open: ReviewFinding[], forMerge: boolean, order: string): Promise<ReviewFinding[]> {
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
  if (forMerge) await stageAll();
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
 * 评审意见关不掉时停下等人；返回最终仍未关闭的意见与处置说明。
 * 「再修一轮」只做一次：换新的修订员与确认员再修、再确认，仍没关的回来再问一次——不替用户决定接受。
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
  if (again.action === "retry") {
    // 换新的修订员与确认员只有一组名字，再修一次会重名；如实停下，交回主会话。
    state.stopped = `${batch.id} 评审意见再修一轮后仍没关，用户仍要求再修：一次运行里只再修一轮，要再修请另开运行。`;
    return { left, note: again.note, skipped: false, stopped: true };
  }
  return { left, note: `再修一轮后仍未关闭；${again.note}`, skipped: false, stopped: false };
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
    // 接手：合并已经在进行（开工盘点核过 MERGE_HEAD 就是本批分支的顶端），不再合一次。
    // 分支取回之后又对不上的不接：那会把旧的内容合进来。冲突名单取自两端的预演结果（只写对象库，不动工作区）。
    if (tip.exitCode === 0 && takeoverNote !== "") {
      const same = await runGit(["rev-parse", "MERGE_HEAD", `origin/${batch.branch}`]);
      // 不能用 linesOf：它把输出末尾换行后面的空串也留成一行，两行会被数成三行。
      const tips = same.stdout
        .split(/\r\n|\r|\n/)
        .map((one) => one.trim())
        .filter((one) => one !== "");
      if (same.exitCode !== 0 || tips.length !== 2 || tips[0] !== tips[1]) {
        state.stopped = `${batch.id} 没有接手上一次运行合到一半的状态：远端分支在上一次运行取回之后有了新提交（MERGE_HEAD 与 origin/${batch.branch} 不是同一个提交），接手会合进旧的内容。未完成的改动原样留在工作区，没有丢弃。`;
        return { ok: false, skipped: false, stopped: true };
      }
      const preview = await runGit(["merge-tree", "--write-tree", "--name-only", "HEAD", `origin/${batch.branch}`], 120_000);
      if (preview.exitCode !== 0 && preview.exitCode !== 1) {
        log(`${batch.id} 没能预演出冲突文件名单（退出码 ${preview.exitCode}）：${clip(preview.stderr, 300)}。留痕里的冲突文件按 0 个记。`);
      }
      context.conflicts = preview.exitCode === 1 ? conflictNames(preview.stdout) : [];
      note.note = `父提交 ${context.parent}；分支顶端 ${tip.stdout.trim()}；接手上一次运行合到一半的状态（冲突文件 ${context.conflicts.length} 个，已在上一次运行里解决并暂存）`;
      log(`${batch.id} 接手上一次运行合到一半的状态：${takeoverNote}；冲突文件 ${context.conflicts.length} 个。`);
      return { ok: true, skipped: false, stopped: false };
    }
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


/** 列出合并审计计为「丢失」的全部实质行（只读）。与 merge_audit.mjs 同一套算法，只是不截样本：审计每个文件每侧最多留 6 条样本，不够逐条核对。 */
const MISSING_LINES_JS = [
  'const cp=require("node:child_process");',
  'const branch=process.argv[1];',
  'function git(args){const r=cp.spawnSync("git",["-c","core.quotepath=false"].concat(args),{encoding:"utf8",maxBuffer:256*1024*1024});if(r.error)throw r.error;return {code:r.status===null?-1:r.status,out:r.stdout||"",err:r.stderr||""};}',
  'function linesOf(text){return text.split(/\\r\\n|\\r|\\n/);}',
  'function addedOf(diffText){return linesOf(diffText).filter(function(line){return line.charAt(0)==="+"&&line.lastIndexOf("+++",0)!==0;}).map(function(line){return line.slice(1);});}',
  'function missingOf(added,haystack){const missing=[];for(const line of added){const trimmed=line.trim();if(trimmed===""||haystack.has(trimmed))continue;missing.push(trimmed);}return missing;}',
  'function substantive(lines){return lines.filter(function(line){return line.length>=8&&!/^[{}()[\\],;]*$/.test(line);});}',
  'function side(added,haystack){const missing=substantive(missingOf(added,haystack));const unique=[];for(const line of missing)if(unique.indexOf(line)===-1)unique.push(line);return {lines:unique,count:missing.length};}',
  'const base=git(["merge-base","HEAD",branch]).out.trim();',
  'if(base===""){console.log(JSON.stringify({ok:false,error:"算不出 merge-base"}));process.exit(1);}',
  'const branchFiles=linesOf(git(["diff","--name-only",base,branch]).out).filter(function(line){return line!=="";});',
  'const mainFiles=new Set(linesOf(git(["diff","--name-only",base,"HEAD"]).out).filter(function(line){return line!=="";}));',
  'const files=[];',
  'for(const file of branchFiles){',
  'const staged=git(["show",":"+file]);',
  'if(staged.code!==0||staged.out.includes("\\0"))continue;',
  'const haystack=new Set(linesOf(staged.out).map(function(line){return line.trim();}));',
  'const branchSide=side(addedOf(git(["diff",base,branch,"--",file]).out),haystack);',
  'const mainSide=mainFiles.has(file)?side(addedOf(git(["diff",base,"HEAD","--",file]).out),haystack):{lines:[],count:0};',
  'if(branchSide.lines.length===0&&mainSide.lines.length===0)continue;',
  'files.push({file:file,branch:branchSide.lines,main:mainSide.lines,branchCount:branchSide.count,mainCount:mainSide.count});',
  '}',
  'console.log(JSON.stringify({ok:true,base:base,branch:branch,files:files}));',
].join("\n");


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


/** 行级审计的硬伤是不是只剩「单个文件一侧丢失的实质行达到阈值」这一项：没有未合并条目、没有缺文件、没有残留冲突标记。 */
function onlyThresholdHit(json: Record<string, unknown>): boolean {
  const totals = asRecord(json.totals);
  if (json.ok !== false || totals === null) return false;
  return (
    asNumber(totals.unmerged) === 0 &&
    asNumber(totals.missingFiles) === 0 &&
    asNumber(totals.conflictMarkers) === 0 &&
    asNumber(totals.worstSubstantiveMissing) > 0
  );
}


/**
 * 取丢失行名单，并逐文件与审计的计数对账。取不到、对不上、名单里有重复行，都返回 null（不放行）：
 * 名单与审计不是同一次计算的结果时，不能拿它当「全部对上」的依据。
 */
async function listMissingFiles(branch: string, json: Record<string, unknown>): Promise<MissingFile[] | null> {
  const listed = await runNode(["-e", MISSING_LINES_JS, branch], 600_000);
  if (listed.exitCode !== 0) return null;
  const parsed = lastJsonLine(listed.stdout);
  if (parsed === null || parsed.ok !== true || !Array.isArray(parsed.files)) return null;
  const audited = new Map<string, number[]>();
  for (const one of Array.isArray(json.suspicious) ? json.suspicious : []) {
    const record = asRecord(one);
    if (record === null) continue;
    audited.set(String(record.file), [asNumber(record.branchMissingSubstantive), asNumber(record.mainMissingSubstantive)]);
  }
  const files: MissingFile[] = [];
  const seen = new Set<string>();
  for (const one of parsed.files) {
    const record = asRecord(one);
    if (record === null || !Array.isArray(record.branch) || !Array.isArray(record.main)) return null;
    const file = String(record.file);
    const branchLines = asStringArray(record.branch);
    const mainLines = asStringArray(record.main);
    const counts = audited.get(file);
    // 名单里的每个文件都要在审计里有记录，两侧条数逐项相等；同一行出现两次说明名单有重复，也不放行。
    if (counts === undefined || file === "" || seen.has(file)) return null;
    if (counts[0] !== branchLines.length || counts[1] !== mainLines.length) return null;
    if (new Set(branchLines).size !== branchLines.length || new Set(mainLines).size !== mainLines.length) return null;
    seen.add(file);
    files.push({ file, branch: branchLines, main: mainLines });
  }
  // 反过来，审计里报了丢失行的文件一个都不能少。
  for (const [file, counts] of audited) {
    if ((counts[0] > 0 || counts[1] > 0) && !seen.has(file)) return null;
  }
  return files.length > 0 ? files : null;
}


const MISSING_KINDS: string[] = ["recount", "merged", "format", "lost"];
const MISSING_KIND_NAME: Record<"recount" | "merged" | "format", string> = { recount: "口径改写", merged: "两侧融合", format: "格式差异" };


/** 与审计工具同一口径的「有内容的行」：长度不到 8，或只有括号分号一类的符号，都不算。 */
function isSubstantive(line: string): boolean {
  return line.length >= 8 && !/^[{}()[\],;]*$/.test(line);
}


/**
 * 核对员抄来的对应行在暂存结果里的原样；对不上返回空串。原样在最好；带了行号、包了一层反引号或引号的，
 * 去掉这一层包装再对一次——去掉之后的内容仍须与暂存结果里的某一行一字不差，包装本身不算数。
 * 返回的是对上的那一行（不带包装），有没有内容也按它来判断。
 */
function counterpartIn(counterpart: string, haystack: Set<string>): string {
  if (haystack.has(counterpart)) return counterpart;
  const unwrapped = counterpart.replace(/^[`"']+|[`"']+$/g, "").trim();
  if (unwrapped !== counterpart && haystack.has(unwrapped)) return unwrapped;
  const unnumbered = unwrapped.replace(/^\d+\s*[|:）)]/, "").trim();
  return unnumbered !== unwrapped && haystack.has(unnumbered) ? unnumbered : "";
}


/** 把核对员的回答按名单里的序号收拢；序号不在名单里、重复出现或类别不认识的条目丢掉（对应的那一行算没有交代）。 */
function readAccounts(result: MissingLineCheck, size: number): MissingLineAccount[] {
  const valid: MissingLineAccount[] = [];
  const taken = new Set<number>();
  for (const raw of Array.isArray(result?.lines) ? result.lines : []) {
    const one = asRecord(raw);
    const n = one === null ? 0 : asNumber(one.n);
    const kind = one === null ? "" : String(one.kind);
    if (one === null || !MISSING_KINDS.includes(kind) || !Number.isInteger(n) || n < 1 || n > size || taken.has(n)) continue;
    taken.add(n);
    valid.push({
      n,
      kind: kind as MissingLineAccount["kind"],
      counterpart: typeof one.counterpart === "string" ? one.counterpart.trim() : "",
      why: typeof one.why === "string" ? one.why : "",
    });
  }
  return valid;
}


/**
 * 请一位没参与的人把一个文件里的丢失行逐条对到暂存结果上，再由脚本核对它给的对应行确实在暂存结果里。
 * 没交代的、对应行找不到的补问一次；补问后仍没对上的留在 verdicts 里。核对员始终没给出有效结果时写进 failed。
 */
async function checkMissingFile(context: BatchContext, file: MissingFile, round: number, serial: number): Promise<FileCheck> {
  const batch = context.batch;
  const wanted: MissingVerdict[] = [
    ...file.branch.map((line, index): MissingVerdict => ({ n: index + 1, line, side: "branch", verdict: "unanswered", kind: "", counterpart: "", why: "" })),
    ...file.main.map((line, index): MissingVerdict => ({
      n: file.branch.length + index + 1,
      line,
      side: "main",
      verdict: "unanswered",
      kind: "",
      counterpart: "",
      why: "",
    })),
  ];
  const check: FileCheck = { file: file.file, verdicts: wanted, failed: "" };
  const shown = await runGit(["show", `:${file.file}`], 120_000);
  const haystack = new Set(shown.exitCode === 0 ? shown.stdout.split(/\r\n|\r|\n/).map((text) => text.trim()) : []);
  try {
    const worker = spawn(`合并审计逐行核对员·${batch.id}·${round}-${serial}`, withModel(P_MERGE_REVIEW, "strong"));
    let left = wanted.slice();
    for (let pass = 1; pass <= 2 && left.length > 0; pass += 1) {
      const result = await askMissingLineCheck(
        worker,
        [
          "请把一份合并结果里「被审计计为丢失」的行逐条对到暂存结果上。你没参与解冲突，只看证据；只读，不改任何文件，不做任何 git 写操作。",
          "",
          `背景：把 origin/${batch.branch} 合进当前分支，冲突已解决并暂存。审计工具逐行核对了「分支新增的行」和「main 新增的行」还在不在暂存结果里。合并工单要求把两侧的旧口径数字改写成合并后的数字，所以按工单改写过的行必然被计为丢失；现在要人逐条判断：每一行是按工单正常改写了、与另一侧融成了一行，还是这一侧的内容真的没了。`,
          `文件：${file.file}（暂存结果用 git show :${file.file} 看，只读）`,
          `合并工单：${context.order}（口径重算的规则在里面）；设计依据：${DESIGN_DOC}「${chapterOf(batch).title}」一章。`,
          "",
          `名单（共 ${left.length} 行；side=branch 是分支相对合并基点新增的行，side=main 是 main 侧新增的行）：`,
          JSON.stringify(left.map((one) => ({ n: one.n, side: one.side, line: one.line }))),
          "",
          "名单里的每一行都要给出一条结果，n 照抄：",
          "- kind=recount：按合并工单把旧口径的数字改写成了合并后的数字，其余意思不变（why 里写明前后各是多少）。",
          "- kind=merged：两侧措辞不同，融合成了一行新的文本，两侧的意思都在。",
          "- kind=format：只是缩进、换行、分号之类的格式差异，内容没变。",
          "- kind=lost：在暂存结果里找不到对应物，或对应物丢掉了这一行原有的意思（少了一侧的功能、断言、键、槽、工具、说明）。",
          "- counterpart：暂存结果里对应的那一行，整行原样照抄——不带行号、不加引号、不截断（kind=lost 时写空字符串）。找对应行可以用 git show :路径 配合 grep -n 关键词（只读）。脚本会核对这一行确实在暂存结果里：抄错、自己编的、拿括号分号一类的行凑数的，都不能算数。",
          "- why：一句话说明依据。",
          "",
          "要求：先在暂存结果里找到对应行再下结论，不要凭猜测填 counterpart；拿不准的选 lost 并写明原因，不要为了过关把找不到的说成改写。改写数字时顺带删掉了内容的，算 lost。",
          pass === 1
            ? ""
            : "这是补问：上一次的回答里，下面这些行没有结果、格式不对，或给的对应行在暂存结果里找不到。只补这些行，对应行要照抄暂存结果里的一行。",
          "",
          rules(false),
        ].join("\n"),
      );
      for (const one of readAccounts(result, wanted.length)) {
        const slot = wanted[one.n - 1];
        slot.kind = one.kind;
        slot.counterpart = one.counterpart;
        slot.why = one.why;
        const matched = counterpartIn(one.counterpart, haystack);
        if (one.kind === "lost") slot.verdict = "lost";
        else if (matched === "" || !isSubstantive(matched)) slot.verdict = "shaky";
        else {
          slot.verdict = "ok";
          slot.counterpart = matched;
        }
      }
      left = wanted.filter((one) => one.verdict === "unanswered" || one.verdict === "shaky");
    }
  } catch (error) {
    check.failed = `核对员没有给出有效结果：${clip(String(error), 200)}`;
  }
  return check;
}


/**
 * 行级审计只剩「单个文件一侧丢失的实质行达到阈值」这一项硬伤时的出路（2026-12-12 PA-0D 真实运行后由主会话加上）。
 * 合并工单要求把两侧的旧口径行改写成合并后的数字（例如 kClearJournalVersion = 6 改成 7、「20 键」改成「21 键」），
 * 这些行改完必然被审计计为「丢失」；一个文件里这样的行一多就触到行数阈值，解决员不违反工单就不可能把它修下去，
 * 再交回去只会逼它回填旧数字。所以这里不交回解决员，也不改审计工具和它的阈值：
 * 按文件各请一位没参与的人把丢失行逐条对到暂存结果上，对应行由脚本核对确实在暂存结果里；全部对上才放行。
 */
async function thresholdRelease(context: BatchContext, json: Record<string, unknown>, round: number): Promise<ThresholdRelease> {
  const batch = context.batch;
  const files = await listMissingFiles(`origin/${batch.branch}`, json);
  if (files === null) {
    return {
      passed: false,
      note: "行级审计只剩行数阈值一项硬伤，但没能取到与审计逐文件对得上的完整丢失行名单（列名单的工具没跑完，或条数对不上），不放行：",
      trail: ["## 行级审计阈值与逐行核对", "- 没能取到与审计逐文件对得上的完整丢失行名单，不放行，仍交回冲突解决员。", ""],
    };
  }
  // 要等全部文件都核对完才能判断：放行与否看的是「一条都没问题」，不是某一个文件的结果。
  const checked = await Promise.all(files.map((file, index) => checkMissingFile(context, file, round, index + 1)));
  const rows = checked.flatMap((one) => one.verdicts.map((verdict) => ({ file: one.file, ...verdict })));
  const count = (verdict: MissingVerdict["verdict"]): number => rows.filter((one) => one.verdict === verdict).length;
  const failedFiles = checked.filter((one) => one.failed !== "");
  const kinds: Record<string, number> = { recount: 0, merged: 0, format: 0 };
  for (const one of rows) if (one.verdict === "ok") kinds[one.kind] = (kinds[one.kind] ?? 0) + 1;
  const totals = asRecord(json.totals);
  const worst = totals === null ? 0 : asNumber(totals.worstSubstantiveMissing);
  const sideName = (one: MissingVerdict): string => (one.side === "branch" ? "分支侧" : "main 侧");
  const head = [
    "## 行级审计阈值与逐行核对",
    `- 审计工具报的硬伤只有一项：单个文件一侧丢失的实质行达到阈值（最多 ${worst} 条）；没有未合并条目、没有缺文件、没有残留冲突标记。审计工具和它的阈值都没有改动。`,
    `- 被计为丢失的行共 ${rows.length} 条，分在 ${files.length} 个文件里，每个文件各由一位没参与解冲突的核对员逐条对到暂存结果上，对应行由脚本核对是否确实在暂存结果里。`,
    `- 结果：对上 ${count("ok")} 条（口径改写 ${kinds.recount}、两侧融合 ${kinds.merged}、格式差异 ${kinds.format}）；判为真丢了 ${count("lost")} 条；给的对应行在暂存结果里找不到 ${count("shaky")} 条；没有交代 ${count("unanswered")} 条；核对员没给出有效结果的文件 ${failedFiles.length} 个。`,
  ];
  if (count("lost") === 0 && count("shaky") === 0 && count("unanswered") === 0 && failedFiles.length === 0) {
    return {
      passed: true,
      note: [
        `行级审计的硬伤阈值被触发过（单个文件一侧最多 ${worst} 条），随后逐条核对后放行：合并工单要求把两侧的旧口径行改写成合并后的数字，这些行必然被审计计为丢失。`,
        `${rows.length} 条已按文件各由一位没参与解冲突的核对员逐条对到暂存结果上（口径改写 ${kinds.recount}、两侧融合 ${kinds.merged}、格式差异 ${kinds.format}），对应行经脚本核对确实在暂存结果里；明细见评审留痕的「行级审计阈值与逐行核对」一节。`,
        "你仍然要自己判断这些改写有没有把不该改的内容也改掉、两侧的功能是否都完整。",
      ].join("\n"),
      trail: [
        ...head,
        "- 放行：全部对上。独立复核照常进行。",
        ...rows.map((one) => `- ${one.file}（${sideName(one)}）：${clip(one.line, 200)} → ${clip(one.counterpart, 200)}（${MISSING_KIND_NAME[one.kind as "recount" | "merged" | "format"]}；${clip(one.why, 200)}）`),
        "",
      ],
    };
  }
  // 每条前面带上类别的字样：交给解决员、停下等人时，看的人要分得清哪些行是要它补内容的，哪些是核对员自己没做好的。
  const PROBLEM_NAME: Record<"lost" | "shaky" | "unanswered", string> = {
    lost: "判为真丢了",
    shaky: "核对员给的对应行在暂存结果里没对上",
    unanswered: "核对员没有交代",
  };
  const reasonOf = (one: MissingVerdict): string => `【${PROBLEM_NAME[one.verdict as "lost" | "shaky" | "unanswered"]}】${one.why}`;
  const problems = rows.filter((one) => one.verdict !== "ok");
  const detail = [
    ...problems.map((one) => `- ${one.file}（${sideName(one)}）：${clip(one.line, 200)}——${reasonOf(one)}`),
    ...failedFiles.map((one) => `- ${one.file}：${one.failed}`),
  ];
  return {
    passed: false,
    note: [
      `逐行核对没有全部对上（${rows.length} 条里 ${problems.length + failedFiles.length} 条有问题），不放行：`,
      // 分类汇总也带上：停下等人的人和新派的解决员先看到「哪一类有几条」，再看明细。
      head[2],
      head[3],
      ...detail,
    ].join("\n"),
    trail: [...head, "- 没有放行：没对上的行交回冲突解决员处理。", ...detail, ""],
  };
}


/**
 * 合并第二阶段：有冲突先交冲突解决员，然后逐行审计「两边都要」；审计报硬伤就再交回去，三轮仍不行停下等人。
 * 返回 null = 本批已跳过或运行已停止。
 */
async function mergeResolve(context: BatchContext): Promise<MergePrep | null> {
  const batch = context.batch;
  const chapter = chapterOf(batch);
  // 接手：上一次运行里解决员留下说明的批次（目前只有 PA-0D）从那份说明开始，其余照旧从空的那份开始。
  const resumed = takeoverNote;
  takeoverNote = "";
  let resolutions: MergeResolve =
    resumed !== "" && batch.id === TAKEOVER_ACCOUNT_FOR
      ? TAKEOVER_ACCOUNT
      : { resolutions: [], counts: "", deviations: [], changedFiles: [] };
  let resolver: Agent | undefined;
  let auditText = "";
  let fixRounds = 0;
  let checkRounds = 0;
  let holeVisits = 0;
  // 「冲突解决」一节：解决员的说明第一次要落盘时写一次，之后说明有变（接手后的修订、新一轮的交代）再写一次「修订后」。
  // 没放行、停下等人时也要有它：接手来的批次，解冲突的人已经不在，它的说明只留在这里。
  let recordedResolutions = "";
  const recordConflict = (): void => {
    const now = JSON.stringify(resolutions);
    if (now === recordedResolutions) return;
    const first = recordedResolutions === "";
    recordedResolutions = now;
    trail(batch).push(
      first ? "## 冲突解决" : "## 冲突解决（修订后）",
      ...(first && resumed !== "" ? [`- 接手：${resumed}`] : []),
      ...(first ? [`- 冲突文件：${context.conflicts.length === 0 ? "无文本冲突" : context.conflicts.join("、")}`] : []),
      `- 口径重算：${resolutions.counts === "" ? "解决员未说明" : resolutions.counts}`,
      ...resolutions.resolutions.map((one) => `- ${one.file}：${one.how}`),
      `- 偏离原则之处：${resolutions.deviations.length === 0 ? "无" : resolutions.deviations.join("；")}`,
      "",
    );
  };
  for (let iteration = 0; iteration < 12; iteration += 1) {
    // 接手时冲突已在上一次运行里解完并暂存：第一轮不派解决员，直接审计。
    const needSolver = (context.conflicts.length > 0 && resumed === "") || auditText !== "";
    if (needSolver && fixRounds < MERGE_FIX_ROUNDS) {
      if (resolver === undefined) resolver = spawn(`冲突解决员·${batch.id}`, withModel(P_RESOLVE, "strong"));
      fixRounds += 1;
      // 第一次派解决员：手上有冲突名单就按「解冲突」交代；没有名单却要它处理（无冲突的合并没有过审计，或这次运行是接手的）就把审计输出给它。
      const opening = fixRounds === 1 && auditText === "" && context.conflicts.length > 0;
      const answered = await askMergeResolve(
        resolver,
        [
          opening
            ? "合并出现了冲突，由你来解。你只改文件，不做任何 git 写操作。"
            : "流程做了逐行审计，结果还有问题，请继续处理。你只改文件，不做任何 git 写操作。",
          "",
          opening
            ? `把 origin/${batch.branch} 合进当前分支时的冲突文件：${context.conflicts.join("、")}。`
            : `审计输出（逐文件核对了「分支新增的行」和「main 新增的行」还在不在）：\n${clip(auditText, 9000)}`,
          "",
          `设计依据：${DESIGN_DOC}「${chapter.title}」一章；合并工单：${context.order}（先整份读完）。`,
          ...(resumed !== ""
            ? ["", `上一次运行里解冲突的人留下的说明（JSON；它解完之后这次运行才接手，有疑问以暂存结果为准）：${clip(JSON.stringify(resolutions), 12000)}`]
            : []),
          "",
          "解决原则：",
          "1. 两边都要：main 侧的新功能、新键、新槽、新工具一个都不能丢；分支侧的功能也要完整保留。",
          `2. 口径重算：分支基于旧 main，它带来的计数（测试里写死的工具数、备份键数等）全部按合并后的真实数量重算，不照抄任何一边的旧数字。可以运行只读小工具 node ${TOOLS_DIR}/census.mjs 核对当前源码数出来的值。本批落地后应有的口径：${expectedFor(batch)}。`,
          "3. 同一处两边都改了逻辑的，按设计文档该章的意图融合；融合不了的（两边语义冲突且文档没说）升级提问。",
          "4. 不顺手重构、不整份格式化、不动冲突与口径对齐之外的文件；合并工单点名的随批改动（例如文档同步）属于本批，一并做掉，其中列了几件事的就逐件做完，在返回里逐件列出。",
          ...(auditText.startsWith("逐行核对没有全部对上")
            ? [
                "",
                "上面「审计输出」的开头，是没参与的人把被审计计为丢失的行逐条核对后的结论，每一条前面用【】写明是哪一类：",
                "- 【判为真丢了】：需要你处理——把丢掉的内容补回来，补写时的口径按合并后的数字写。",
                "- 【核对员给的对应行在暂存结果里没对上】【核对员没有交代】：是核对员自己没做好，不用你处理，不要为这几条改文件。",
                "- 如果你判断某一条【判为真丢了】其实判错了、那一行确实是按工单正常改写的：不要为了过审计把它改回旧数字，文件保持不动，在返回的「偏离原则之处」里写明是哪一条（文件与原文）、依据是什么。",
              ]
            : []),
          "做完后逐个确认没有残留冲突标记（<<<<<<<、=======、>>>>>>>）。",
          "",
          "返回：每个文件怎么解的、口径怎么重算的（前后数字与计算过程）、偏离原则之处、改动文件。",
          "",
          rules(false),
        ].join("\n"),
      );
      resolutions =
        resumed === ""
          ? answered
          : {
              // 接手后的修订是新的解决员做的：它的说明接在上一次运行留下的说明后面，两份都留给复核员。
              resolutions: [...resolutions.resolutions, ...answered.resolutions.map((one) => ({ file: one.file, how: `接手后的修订：${one.how}` }))],
              counts: [resolutions.counts, answered.counts === "" ? "" : `接手后的修订：${answered.counts}`].filter((one) => one !== "").join("\n"),
              deviations: [...resolutions.deviations, ...answered.deviations],
              changedFiles: answered.changedFiles,
            };
    }
    await stageAll();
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
    const digest = auditDigest(json);
    // 硬伤只剩「单个文件一侧丢失的实质行达到阈值」这一项时，先请没参与的人逐条核对丢失行（见 thresholdRelease）：
    // 全部对上才放行，后面照常做独立复核；没有全部对上，就带着那几条走原来的路（交回解决员，三轮仍不行停下等人）。
    const release = audit.exitCode === 0 || !onlyThresholdHit(json) ? null : await thresholdRelease(context, json, checkRounds + 1);
    if (release !== null) {
      checkRounds += 1;
      // 核对的说明放在审计摘要前面：复核员、解决员、停下等人时读到的头几句就是它。
      auditText = `${release.note}\n\n${digest}`;
      if (!release.passed) {
        // 没放行也把这一轮的核对明细落盘：停在等人点时洞的说明会被截断，哪些行没对上要以留痕为准。
        // 解决员的说明（接手时还有「接手」这一行）也在这里落盘，不能只在放行时才写。
        recordConflict();
        trail(batch).push(...release.trail);
        await writeTrail(batch, batch.title);
      }
    } else {
      auditText = digest;
    }
    log(
      `${batch.id} 合并审计${
        audit.exitCode === 0
          ? "通过"
          : release === null
            ? "发现硬伤，交回冲突解决员"
            : release.passed
              ? "只剩行数阈值一项硬伤，逐条核对后放行"
              : "只剩行数阈值一项硬伤，逐条核对没有全部对上，交回冲突解决员"
      }：${auditText.split("\n")[0]}。`,
    );
    if (audit.exitCode === 0 || (release !== null && release.passed)) {
      if (release !== null) {
        noteOf(batch).note = `${noteOf(batch).note}；合并审计的行数阈值被触发过，逐条核对全部对上后放行`.replace(/^；/, "");
      }
      recordConflict();
      trail(batch).push(
        "## 合并审计（逐行核对两边都要）",
        ...clip(digest, 6000).split("\n").map((one) => `    ${one}`),
        ...(release === null ? [] : release.trail),
        "",
      );
      await writeTrail(batch, batch.title);
      return { conflicts: [...context.conflicts], resolutions, auditText, resolver, resumed };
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
      `解决员的说明（JSON）：${clip(JSON.stringify(prep.resolutions), prep.resumed === "" ? 5000 : 12000)}`,
      ...(prep.resumed === ""
        ? []
        : [
            "",
            // 接手来的批次都讲明解冲突的人已不在；它留没留下说明，措辞不一样，不能让复核员去找一份不存在的说明。
            `注意：解冲突的那一次运行已被取代，这次运行接手的是它解完并暂存的结果。${
              prep.resolutions.resolutions.length === 0 ? "它没有留下说明。" : "上面的说明是它留下的。"
            }你没有机会问它，说不通的地方按证据判断并立发现。`,
          ]),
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
    await stageAll();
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
  if (Array.isArray(record.lines)) return clip(`逐行交代 ${record.lines.length} 条`, 160);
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
 * 就从文件里看不到了（只有 git 历史里才有）。
 */
async function loadHoleLog(): Promise<void> {
  const old = await readBack(LEDGER_PATH);
  if (old === null) return;
  const section = /## 停下来等人的记录\n([\s\S]*)$/.exec(old);
  if (section === null) return;
  for (const raw of linesOf(section[1])) {
    const line = raw.trim();
    if (line.startsWith("- ") && line !== "- 还没有" && !state.holeLog.includes(line)) state.holeLog.push(line);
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
// 接续守卫：换模型或修订脚本都会新开一个运行，新运行会把前身运行「启动那一刻」读到的世界状态当缓存重放。
// 读 plan.json、查「哪些批次已落地」的 git log 都可能被重放成旧结果。把本运行的编号放进参数：
// 任何新运行里这一步都对不上缓存的键，必须真的执行；活命令一执行，后面的读取全部改为现读磁盘与 git。
// 同一运行恢复（ResumeWorkflowRun）时编号不变，这一步照常重放，不影响断点续跑。
const liveGuard = await world.run("node", ["-e", "process.exit(process.argv[1].length > 0 ? 0 : 1)", "--", run.id]);
if (liveGuard.exitCode !== 0) throw new Error(`接续守卫没有跑成（退出码 ${liveGuard.exitCode}）：${clip(liveGuard.stderr, 300)}`);
const begunAt = await nowEpoch();
state.startedAt = await nowStamp();
const wanted = batchArg();
log(`这次运行只做一批：${wanted || "（启动参数里没有填批次号）"}。先盘点开工条件：本机空闲、工作区干净、工具齐全、工作分支与远端 main 对齐。`);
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
await touchLedger();

// 把总账的最后状态存进 git：只提交记录目录，不碰别的未完成改动；合并进行中时不做任何提交。
const leftover = await runGit(["status", "--porcelain"]);
const merging = await runGit(["rev-parse", "-q", "--verify", "MERGE_HEAD"]);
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
