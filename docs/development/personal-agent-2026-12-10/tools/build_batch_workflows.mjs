#!/usr/bin/env node
// 装配「每批一个工作流」的三个脚本：合并批（batch-merge）、施工批（batch-build）、收尾批（batch-wrap）。
//
// 共用逻辑不复制一份再各改各的。三个脚本都从 workflow.dwf.ts（十四批连跑的大脚本，现在是共用逻辑的唯一来源）
// 按引用关系抽取：入口用到哪些声明，就带上哪些声明及其依赖，逐字复用；这一类批次用不到的不进脚本。
// 只新写四样东西，放在 batch-workflow-parts/：
//   entry.part.ts     运行起点：开工盘点、核对这一批能不能开工、本批流水线、交付（不设接续守卫：单批脚本靠缓存接着做）。
//                     `//#only <类型…>` 到 `//#end` 之间的行只进列出的脚本；`@KIND@` 换成本脚本的批次类型。
//   board.part.ts     「谁在做什么」看板：子代理派出前后、耗时的检查命令起止，各记一笔日志、各报一张卡。
//   ask.prototype.ts  提问封装的模板：给第 8 节每个提问函数加上派工记录。
//   holes.part.ts     四个函数，顶替大脚本里的同名函数：两个洞函数（去掉大脚本里为当时那次运行回填的自动填法，单批脚本里一律停下来等人）；
//                     查功能分支的两个函数（只查这一次运行要合并的那一个分支）。
// 另有少数几处在大脚本里说得不对或不够显眼的地方（见 PATCHES）：按原文锚定打补丁，每处必须恰好匹配一次，
// 源脚本改了对不上就装配失败，不会悄悄生成一份不对的脚本。带 kinds 的补丁只进列出的那几类脚本，
// 例如「查功能分支在不在远端」只进合并脚本。
//
// 用法：
//   node docs/development/personal-agent-2026-12-10/tools/build_batch_workflows.mjs            生成到 workflows/
//   node docs/development/personal-agent-2026-12-10/tools/build_batch_workflows.mjs --check     只核对，不写文件
//   node docs/development/personal-agent-2026-12-10/tools/build_batch_workflows.mjs --out <目录> 生成到别处
//   node docs/development/personal-agent-2026-12-10/tools/build_batch_workflows.mjs --launch <批次号>
//       生成某一批的启动副本（.zcode/workflow-drafts/个人代理-<批次号>-<类型>.dwf.ts）：与 workflows/ 里那一类脚本逐字相同，
//       只把启动参数的兜底填上批次号。修订新开的运行不带启动参数，启动副本要靠它认得要做哪一批（见 launch_copy.mjs）。
//       已经有同名副本时不覆盖——那可能是一个还在跑的运行的脚本；换名字留档或删掉以后再来。
//       --launch-dir <目录> 把启动副本写到别处（空跑的哨兵自检用）。

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { fillLaunchBatch, launchFileName } from "./launch_copy.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const PA_ROOT = dirname(HERE);
const SOURCE = join(PA_ROOT, "workflow.dwf.ts");
const PARTS = join(HERE, "batch-workflow-parts");
const OUT_DEFAULT = join(PA_ROOT, "workflows");
/** 仓库根（记录目录在 docs/development/ 下，往上三层）；启动副本默认放在它的 .zcode/workflow-drafts/。 */
const REPO_ROOT = dirname(dirname(dirname(PA_ROOT)));
const LAUNCH_DIR_DEFAULT = join(REPO_ROOT, ".zcode", "workflow-drafts");

const KINDS = ["merge", "build", "wrap"];
const KIND_NAME = { merge: "合并批", build: "施工批", wrap: "收尾批" };
const KIND_FILE = { merge: "batch-merge.dwf.ts", build: "batch-build.dwf.ts", wrap: "batch-wrap.dwf.ts" };
/** 看板那一节的节号；入口紧随其后。 */
const BOARD_SECTION = 15;

function fail(message) {
  throw new Error(message);
}

// ── 把一份脚本按顶层声明切开 ──
// 顶层声明从列 0 的 interface / type / const / let / function 开始，到下一条列 0 的注释或声明之前为止。
// 紧贴声明上方的注释（中间没有空行）跟着声明走；隔着空行的只有「// ── … ──」小节标题与零散说明行，也跟着下一条声明走。
// 「// ═══ N. 标题 ═══」是节标题，连同其后到第一个空行为止的说明行，归这一节。

const SECTION_RE = /^\/\/ ═+ (\d+)\. (.+?) ═+$/;
const DECL_RE = /^(interface|type|const|let|async function|function)\s+([A-Za-z_$][A-Za-z0-9_$]*)/;
const BLOCK_COMMENT_RE = /^\/\*/;

function sliceTopLevel(text, label, stopBefore = null) {
  if (!text.endsWith("\n")) fail(`${label}：文件末尾要有换行`);
  const lines = text.slice(0, -1).split("\n");
  const firstHeader = lines.findIndex((one) => SECTION_RE.test(one));
  const start = firstHeader < 0 ? 0 : firstHeader;
  for (const one of lines.slice(0, start)) {
    if (one.trim() !== "" && !/^\s*(?:\/\*|\*)/.test(one)) fail(`${label}：第一个节标题之前出现了不是注释的行：${one.slice(0, 80)}`);
  }
  const decls = [];
  const sections = new Map();
  const events = [];
  let sectionNo = 0;
  let groups = [];
  const addComment = (line) => {
    const last = groups[groups.length - 1];
    if (last === undefined || last.closed) groups.push({ lines: [line], closed: false });
    else last.lines.push(line);
  };
  let i = start;
  let stoppedAt = lines.length;
  while (i < lines.length) {
    const line = lines[i];
    if (line.trim() === "") {
      const last = groups[groups.length - 1];
      if (last !== undefined) last.closed = true;
      i += 1;
      continue;
    }
    const header = SECTION_RE.exec(line);
    if (header !== null) {
      if (groups.some((one) => one.lines.length > 0)) fail(`${label}：第 ${i + 1} 行的节标题上方有没归属的注释`);
      if (Number(header[1]) === stopBefore) {
        // 这一节起不是共用逻辑（大脚本的运行起点由 entry.part.ts 取代），到节标题前为止。
        stoppedAt = i;
        break;
      }
      sectionNo = Number(header[1]);
      if (sections.has(sectionNo)) fail(`${label}：节 ${sectionNo} 出现了两次`);
      const head = [line];
      i += 1;
      while (i < lines.length && lines[i].startsWith("//") && lines[i].trim() !== "") {
        head.push(lines[i]);
        i += 1;
      }
      sections.set(sectionNo, head);
      events.push({ kind: "section", lines: head });
      continue;
    }
    const decl = DECL_RE.exec(line);
    if (decl !== null) {
      if ((decl[1] === "const" || decl[1] === "let") && /^,\s*[A-Za-z_$][A-Za-z0-9_$]*\s*(?::[^=]*)?=/.test(line.slice(decl[0].length))) {
        fail(`${label}：第 ${i + 1} 行一条语句声明了多个名字，切片会漏掉后面的`);
      }
      // 声明体到下一条列 0 的注释或声明为止；体内列 0 上只允许出现收尾的 } ] ) 开头的行
      // （}、};、];、].join(…)，以及参数太长时另起一行的函数签名收尾「): Promise<…> {」）。
      let j = i + 1;
      while (j < lines.length) {
        const current = lines[j];
        if (current !== "" && !/^[ \t]/.test(current) && (current.startsWith("//") || current.startsWith("/*") || DECL_RE.test(current))) break;
        j += 1;
      }
      const body = lines.slice(i, j);
      for (let at = 1; at < body.length; at += 1) {
        if (body[at] !== "" && !/^[ \t]/.test(body[at]) && !/^[\}\])]/.test(body[at])) {
          fail(`${label}：第 ${i + at + 1} 行是列 0 上既不是声明也不是注释的行：${body[at].slice(0, 80)}`);
        }
      }
      const comments = groups.flatMap((one) => one.lines);
      groups = [];
      const item = { name: decl[2], comments, body, section: sectionNo };
      decls.push(item);
      events.push({ kind: "decl", item });
      i = j;
      continue;
    }
    if (line.startsWith("//")) {
      addComment(line);
      i += 1;
      continue;
    }
    if (BLOCK_COMMENT_RE.test(line)) {
      const block = [line];
      i += 1;
      if (!line.trimEnd().endsWith("*/")) {
        while (i < lines.length && !lines[i].trimEnd().endsWith("*/")) {
          block.push(lines[i]);
          i += 1;
        }
        if (i >= lines.length) fail(`${label}：第 ${line.slice(0, 40)} 起的块注释没有收尾`);
        block.push(lines[i]);
        i += 1;
      }
      for (const one of block) addComment(one);
      continue;
    }
    fail(`${label}：第 ${i + 1} 行是列 0 上既不是声明也不是注释的行：${line.slice(0, 80)}`);
  }
  if (stopBefore !== null && stoppedAt === lines.length) fail(`${label}：找不到第 ${stopBefore} 节的节标题，没法确定共用逻辑到哪里为止`);
  if (groups.some((one) => one.lines.length > 0)) fail(`${label}：文件末尾有没归属任何声明的注释`);
  // 自检：切开的东西按原顺序拼回去，非空行必须与原文逐行相同（空行不参与）。
  const rebuilt = [
    ...lines.slice(0, start),
    ...events.flatMap((one) => (one.kind === "section" ? one.lines : [...one.item.comments, ...one.item.body])),
  ].filter((one) => one.trim() !== "");
  const original = lines.slice(0, stoppedAt).filter((one) => one.trim() !== "");
  if (rebuilt.length !== original.length || rebuilt.some((one, at) => one !== original[at])) {
    fail(`${label}：切片自检没过——按顺序拼回去与原文不一致`);
  }
  const seen = new Set();
  for (const one of decls) {
    if (seen.has(one.name)) fail(`${label}：顶层声明 ${one.name} 出现了两次`);
    seen.add(one.name);
  }
  return { decls, sections, preamble: lines.slice(0, start) };
}

function idsOf(text) {
  return new Set(text.match(/[A-Za-z_$][A-Za-z0-9_$]*/g) ?? []);
}

// ── 源脚本里要改的几处：按原文锚定，每处恰好匹配一次 ──

const PAUSE = "⏸ 停下来等人：";

const PATCHES = [
  // 总账：单批脚本里「完成」指这一次运行；计划早已由用户确认，不再写「待定」（开关本身见 DROPPED）。
  { name: "renderLedger", find: '    ? "已完成"\n', replace: '    ? "本次运行已完成"\n' },
  { name: "renderLedger", find: '${planApproved ? "" : "（待用户在开工确认时选定）"}', replace: "" },
  { name: "renderLedger", find: '${planApproved ? "" : "（待定）"}', replace: "" },
  { name: "adoptPlan", find: "  planApproved = true;\n", replace: "" },
  {
    name: "loadSavedPlan",
    find: "按没有留存计划处理（会重做计划阶段）。",
    replace: "按没有留存计划处理。单批脚本不重新规划：没有可沿用的已确认计划时，核对批次那一步会停下。",
  },
  {
    name: "prepareWorkspace",
    find: "  await paintAllRows();\n  await touchLedger();\n  return ready;\n",
    replace: "  await loadHoleLog();\n  await paintAllRows();\n  await touchLedger();\n  return ready;\n",
  },
  // 耗时的检查命令走 timedGate：看板上有卡，日志里有起止与用时。
  {
    name: "runAnalyze",
    find: '  const outcome = await runNpm(["run", "analyze:android"], ANALYZE_TIMEOUT_MS, 262_144);\n',
    replace: '  const outcome = await timedGate("静态检查（flutter analyze）", ["run", "analyze:android"], ANALYZE_TIMEOUT_MS, 262_144);\n',
  },
  {
    name: "runTargeted",
    find: '  return gateOf(await runNpm(["run", "test:android", "--", ...paths], TEST_TIMEOUT_MS, 4_194_304));\n',
    replace:
      '  const targeted = await timedGate(`定向测试（${paths.length} 个测试文件）`, ["run", "test:android", "--", ...paths], TEST_TIMEOUT_MS, 4_194_304);\n' +
      "  return gateOf(targeted);\n",
  },
  {
    name: "runFullCheck",
    find: '  return gateOf(await runNpm(["run", "check"], CHECK_TIMEOUT_MS, 8_388_608));\n',
    replace:
      '  const full = await timedGate("完整检查（npm run check，通常七分钟上下）", ["run", "check"], CHECK_TIMEOUT_MS, 8_388_608);\n' +
      "  return gateOf(full);\n",
  },
  {
    name: "buildRelease",
    find: '  const built = await runNpm(["run", "build:android:release"], BUILD_TIMEOUT_MS, 262_144);\n',
    replace:
      '  const built = await timedGate("构建正式发行包（npm run build:android:release）", ["run", "build:android:release"], BUILD_TIMEOUT_MS, 262_144);\n',
  },
  {
    name: "buildRelease",
    find: "  let badging: RunOutcome;\n",
    replace: '  log("正式包构建通过，接着用 aapt2 核验包名与通知图标资源。");\n  let badging: RunOutcome;\n',
  },
  // 关键节点补一句日志：看运行日志的人不用翻子代理会话。
  {
    name: "runGateSequence",
    find: '      noteOf(batch).gates = retries === 0 ? "一次通过" : `${retries} 次重试后通过`;\n',
    replace:
      '      noteOf(batch).gates = retries === 0 ? "一次通过" : `${retries} 次重试后通过`;\n' +
      '      // 日志说的是这一遍：守卫清理后、并入远端后重跑的那一遍一次通过，就不该再写「重试 N 次后」。\n' +
      "      const passedAfter = failedGateRounds(rounds);\n" +
      '      log(`${batch.id} 门禁通过${passedAfter === 0 ? "" : `（重试 ${passedAfter} 次后）`}。`);\n',
  },
  {
    name: "runCensus",
    find: '    const outcome = await runNode([`${TOOLS_DIR}/census.mjs`, "--expect", expectedFor(batch)], 180_000);\n',
    replace: "    log(`${batch.id} 口径对账：应有 ${expectedFor(batch)}。`);\n" + '    const outcome = await runNode([`${TOOLS_DIR}/census.mjs`, "--expect", expectedFor(batch)], 180_000);\n',
  },
  {
    name: "runCensus",
    find: "      note.census = `口径 ${countedText}`;\n",
    replace: "      note.census = `口径 ${countedText}`;\n      log(`${batch.id} 口径对账通过：${countedText}。`);\n",
  },
  {
    name: "runCensus",
    find: '    rounds.push(`对账不符：${mismatches.length > 0 ? mismatches.join("；") : `测试钉子与源码不一致（${countedText}）`}`);\n',
    replace:
      '    rounds.push(`对账不符：${mismatches.length > 0 ? mismatches.join("；") : `测试钉子与源码不一致（${countedText}）`}`);\n' +
      '    log(`${batch.id} 口径对账不符（应有 ${expectedFor(batch)}，实测 ${countedText}）：${clip(mismatches.join("；") || "测试钉子与源码不一致", 600)}`);\n',
  },
  {
    name: "passGuard",
    find: '    if (outcome.exitCode === 0) {\n      if (outside.length > 0)',
    replace: '    if (outcome.exitCode === 0) {\n      log("提交前守卫通过。");\n      if (outside.length > 0)',
  },
  {
    name: "commitBatch",
    find: "      note.commit = `提交 ${await headShort()}`;\n",
    replace: "      const sealedShort = await headShort();\n      note.commit = `提交 ${sealedShort}`;\n      log(`已提交：${subject}（提交 ${sealedShort}）。`);\n",
  },
  {
    name: "landOnMain",
    find: "  const failed: StageOutcome = { ok: false, skipped: false, stopped: true };\n",
    replace: "  const failed: StageOutcome = { ok: false, skipped: false, stopped: true };\n  log(`${batch.id} 开始推送 main。`);\n",
  },
  {
    name: "landOnMain",
    find: '      noteOf(batch).note = `${noteOf(batch).note}；已推送到 main`.replace(/^；/, "");\n',
    replace: "      log(`${batch.id} 已推送到远端 main。`);\n" + '      noteOf(batch).note = `${noteOf(batch).note}；已推送到 main`.replace(/^；/, "");\n',
  },
  {
    name: "mergeBegin",
    find: "  let attempt = 0;\n  while (true) {\n",
    replace: "  log(`${batch.id} 取回 origin/${batch.branch} 并开始合并。`);\n  let attempt = 0;\n  while (true) {\n",
  },
  {
    name: "mergeBegin",
    find: "      const alreadyIn = /Already up to date/.test(merged.stdout);\n",
    replace:
      "      const alreadyIn = /Already up to date/.test(merged.stdout);\n" +
      "      log(\n" +
      "        `${batch.id} 合并 origin/${batch.branch}：${\n" +
      '          merged.exitCode === 1 ? `有冲突文件 ${context.conflicts.length} 个，交冲突解决员` : alreadyIn ? "分支已在当前历史里，没有新改动" : "无冲突"\n' +
      "        }。`,\n" +
      "      );\n",
  },
  {
    name: "mergeBegin",
    find: '    const remedy = await hole<Remedy>(\n      "合并本身失败怎么办",\n',
    replace: `    log("${PAUSE}合并本身失败怎么办。");\n` + '    const remedy = await hole<Remedy>(\n      "合并本身失败怎么办",\n',
  },
  {
    name: "mergeResolve",
    find: "    auditText = auditDigest(json);\n",
    replace:
      "    auditText = auditDigest(json);\n" +
      '    log(`${batch.id} 合并审计${audit.exitCode === 0 ? "通过" : "发现硬伤，交回冲突解决员"}：${auditText.split("\\n")[0]}。`);\n',
  },
  {
    name: "mergeReview",
    find: "  let open: ReviewFinding[] = review.findings;\n",
    replace:
      "  let open: ReviewFinding[] = review.findings;\n" +
      '  log(`${batch.id} 合并复核：提出 ${review.findings.length} 条意见；口径核对${review.countsVerified ? "一致" : "不一致"}。`);\n',
  },
  {
    name: "reviseStage",
    find: "  if (reviewed.open.length === 0) return reviewed;\n",
    replace: '  if (reviewed.open.length === 0) {\n    log("评审没有提出意见，不需要修订。");\n    return reviewed;\n  }\n',
  },
  {
    name: "reviseStage",
    find: "    open = combined.filter((one, position) => combined.findIndex((other) => other.id === one.id) === position);\n",
    replace:
      "    open = combined.filter((one, position) => combined.findIndex((other) => other.id === one.id) === position);\n" +
      "    log(`修订第 ${round + 1} 轮结束：两位评审员复核后仍认为未关闭的正确性 ${correctLeft.findings.length} 条、测试有效性 ${testingLeft.findings.length} 条。`);\n",
  },
  {
    name: "confirmStage",
    find: "  if (revised.originals.length === 0) return { ok: true, skipped: false, stopped: false };\n",
    replace:
      '  if (revised.originals.length === 0) {\n    log("评审没有提出意见，不需要第三方确认。");\n    return { ok: true, skipped: false, stopped: false };\n  }\n',
  },
  {
    name: "confirmStage",
    find: "    if (open.length === 0) break;\n",
    replace:
      "    log(`第三方确认（第 ${round + 1} 次）：原意见判定仍未关闭 ${outcome.left.length} 条，新发现 ${outcome.fresh.length} 条。`);\n" +
      "    if (open.length === 0) break;\n",
  },
  {
    name: "buildStage",
    find: '    const remedy = await hole<RetryOrStop>(\n      "发行包构建没过怎么办",\n',
    replace: `    log("${PAUSE}发行包构建没过怎么办。");\n` + '    const remedy = await hole<RetryOrStop>(\n      "发行包构建没过怎么办",\n',
  },
  // 只有合并脚本查功能分支在不在远端：施工批与收尾批用不着功能分支，不被别的批次的分支挡住。
  // 这一行删掉以后，查分支的两个函数（连同「分支未就绪怎么办」这个洞）在施工、收尾脚本里就没有人引用，不进脚本。
  {
    name: "prepareWorkspace",
    kinds: ["build", "wrap"],
    find: "  if (!(await ensureBranches())) return haltHere();\n",
    replace: "",
  },
  {
    name: "runCensus",
    find: '      const remedy = await hole<CensusRemedy>(\n        "口径对不上怎么办",\n',
    replace: `      log("${PAUSE}口径对不上怎么办。");\n` + '      const remedy = await hole<CensusRemedy>(\n        "口径对不上怎么办",\n',
  },
  {
    name: "askGateHole",
    find: '  const remedy = await hole<Remedy>(\n    "门禁或检查过不去怎么办",\n',
    replace: "  log(`⏸ 停下来等人：${batch.id} 的「门禁或检查过不去怎么办」——${headline}`);\n" + '  const remedy = await hole<Remedy>(\n    "门禁或检查过不去怎么办",\n',
  },
  {
    name: "remoteStall",
    find: '  const remedy = await hole<RetryOrStop>(\n    "推送不了 main 怎么办",\n',
    replace: "  log(`⏸ 停下来等人：推送不了 main 怎么办——${headline}`);\n" + '  const remedy = await hole<RetryOrStop>(\n    "推送不了 main 怎么办",\n',
  },
];

/** 大脚本里已经过时的说明行：不进单批脚本（出现次数必须与这里写的一致）。 */
const STALE_COMMENTS = [
  { line: "// 子代理模型由 CreateWorkflow 的 subagent_model 统一指定为用户选定的 GPT-6 Astra。", times: 1 },
];

/** 整个不带走的状态变量：单批脚本沿用已确认的计划，没有「计划待确认」这回事。写它的语句由 PATCHES 删掉。 */
const DROPPED = ["planApproved"];

/** 节标题里跟着大脚本说的几处：换成与单批脚本相符的说法。 */
const HEADER_PATCHES = [
  { find: "// ═══════════════════════════════ 9. 停下等人的十处（每处只在一个函数里调用） ═══════════════════════════════", replace: "// ═══════════════════════════════ 9. 停下来等人的地方（每处只在一个函数里调用） ═══════════════════════════════" },
];

/** 节标题后面追加的一句说明。 */
const HEADER_NOTES = new Map([[8, "// 单批脚本里，每个提问封装派出前后各记一笔：日志里一行，「谁在做什么」看板上一张卡。"]]);

const WRAPPER_RE = /^async function (ask[A-Z][A-Za-z0-9]*)\(worker: Agent, prompt: string\): Promise<([A-Za-z0-9_]+)> \{\n/;

// ── 读入与切片 ──

function readPart(name) {
  const path = join(PARTS, name);
  if (!existsSync(path)) fail(`找不到部件文件 ${path}`);
  return readFileSync(path, "utf8");
}

function parseArgs(argv) {
  const options = { check: false, out: OUT_DEFAULT, launch: null, launchDir: LAUNCH_DIR_DEFAULT };
  for (let at = 0; at < argv.length; at += 1) {
    const one = argv[at];
    if (one === "--check") options.check = true;
    else if (one === "--out") {
      const next = argv[at + 1];
      if (next === undefined || next.startsWith("--")) fail("--out 后面要跟一个目录");
      options.out = next;
      at += 1;
    } else if (one === "--launch" || one === "--launch-dir") {
      const next = argv[at + 1];
      if (next === undefined || next.startsWith("--")) fail(`${one} 后面要跟${one === "--launch" ? "一个批次号" : "一个目录"}`);
      if (one === "--launch") options.launch = next;
      else options.launchDir = next;
      at += 1;
    } else fail(`不认识的参数：${one}`);
  }
  if (options.launch !== null && options.check) fail("--launch 只生成启动副本，不与 --check 同用");
  if (options.launch !== null && options.out !== OUT_DEFAULT) fail("--launch 的启动副本有自己的存放位置，不与 --out 同用");
  return options;
}

/** 入口部件按脚本类型取舍：`//#only a b` … `//#end` 之间的行只进列出的类型；`@KIND@` 换成本脚本的类型。 */
function preprocessEntry(text, kind, label) {
  const out = [];
  let keep = null;
  for (const line of text.slice(0, -1).split("\n")) {
    const only = /^\s*\/\/#only ([a-z ]+)$/.exec(line);
    if (only !== null) {
      if (keep !== null) fail(`${label}：//#only 嵌套了`);
      keep = only[1].split(/\s+/);
      continue;
    }
    if (/^\s*\/\/#end$/.test(line)) {
      if (keep === null) fail(`${label}：//#end 前面没有 //#only`);
      keep = null;
      continue;
    }
    if (keep !== null && !keep.includes(kind)) continue;
    out.push(line);
  }
  if (keep !== null) fail(`${label}：//#only 没有对应的 //#end`);
  // 占位符在入口部件里已经带着引号（"@KIND@"），这里只换里面那一段；换完还留着的说明写法不对。
  const joined = out.join("\n").replaceAll('"@KIND@"', `"${kind}"`);
  if (joined.includes("@KIND@")) fail(`${label}：@KIND@ 只能写成 "@KIND@"`);
  return `${joined}\n`;
}

function yamlDouble(text) {
  return JSON.stringify(text);
}

function main() {
  const options = parseArgs(process.argv.slice(2));
  const source = readFileSync(SOURCE, "utf8");
  const library = sliceTopLevel(source, "workflow.dwf.ts", BOARD_SECTION);
  const board = sliceTopLevel(readPart("board.part.ts"), "board.part.ts");
  const holes = sliceTopLevel(readPart("holes.part.ts"), "holes.part.ts");
  const entrySource = readPart("entry.part.ts");
  const prototype = readPart("ask.prototype.ts").slice(0, -1);
  for (const placeholder of ["__NAME__", "__TYPE__", "__FALLBACK__"]) {
    if (!prototype.includes(placeholder)) fail(`ask.prototype.ts 里缺少占位符 ${placeholder}`);
  }
  if (!entrySource.endsWith("\n")) fail("entry.part.ts：文件末尾要有换行");

  // 批次表：文件头的说明里要列出本脚本做哪几批，从源脚本的 BATCHES 里读，不另抄一份。
  const batchLine = library.decls.find((one) => one.name === "BATCHES");
  if (batchLine === undefined) fail("源脚本里找不到 BATCHES");
  const batches = [];
  for (const line of batchLine.body) {
    const one = /\{ id: "([^"]+)", title: "([^"]+)", kind: "(\w+)", chapter: \d+, branch: "([^"]*)" \},?/.exec(line);
    if (one !== null) batches.push({ id: one[1], title: one[2], kind: one[3], branch: one[4] });
  }
  if (batches.length === 0) fail("源脚本 BATCHES 里的行对不上，一个批次都没读出来");

  // 声明表：库 + 看板；两个洞函数顶替同名的库声明（留在原来那一节的位置）。
  let order = 0;
  const table = new Map();
  const put = (item, origin) => {
    order += 1;
    table.set(item.name, { ...item, order, origin, text: item.body.join("\n"), replacedBy: null, patches: [] });
  };
  for (const item of library.decls) put(item, "library");
  for (const name of DROPPED) {
    if (!table.delete(name)) fail(`想丢掉声明 ${name}，库里没有它`);
  }
  const boardSections = new Set(board.sections.keys());
  if (boardSections.size !== 1 || !boardSections.has(BOARD_SECTION)) fail(`board.part.ts 的节标题应当恰好是第 ${BOARD_SECTION} 节`);
  for (const item of board.decls) put({ ...item, section: BOARD_SECTION }, "board");
  if (holes.decls.length === 0) fail("holes.part.ts 里一个声明都没有");
  for (const item of holes.decls) {
    const target = table.get(item.name);
    if (target === undefined || target.origin !== "library") fail(`holes.part.ts 的 ${item.name} 不是用来顶替库里同名声明的`);
    // 第 9 节是停下来等人的地方；第 10 节的 ensureBranches 也是一处停下等人，只是放在开工盘点里。
    if (target.section !== 9 && target.section !== 10) fail(`holes.part.ts 的 ${item.name} 顶替的不是第 9、10 节的函数`);
    target.replacedBy = item.body.join("\n");
    target.comments = item.comments;
  }

  // 过时的说明行不带走。
  for (const stale of STALE_COMMENTS) {
    let seen = 0;
    for (const item of table.values()) {
      const before = item.comments.length;
      item.comments = item.comments.filter((one) => one !== stale.line);
      seen += before - item.comments.length;
    }
    if (seen !== stale.times) fail(`过时的说明行出现了 ${seen} 次（预期 ${stale.times} 次）：${stale.line.slice(0, 50)}`);
  }

  // 登记补丁：在声明体内按原文锚定，到 textFor 里才按脚本类型打上去。
  // 带 kinds 的补丁只进列出的那几类脚本（同一处逻辑在不同类型的脚本里取舍不同时就靠它）。
  const byName = new Map(table.values().map((one) => [one.name, one]));
  for (const patch of PATCHES) {
    const item = byName.get(patch.name);
    if (item === undefined) fail(`补丁找不到声明 ${patch.name}`);
    // 顶替文整段换掉了原文：打在原文上的补丁不会生效，留着只会让人以为那一处改过了。
    if (item.replacedBy !== null) fail(`补丁打在 ${patch.name} 上，但这个声明已被 holes.part.ts 顶替，补丁不会生效`);
    if (patch.replace.includes("agent(")) fail(`${patch.name} 的补丁文里写了 agent(：补丁文不经过换成 spawn( 的那一步`);
    item.patches.push(patch);
  }

  // 子代理一律经 spawn 创建（记下名字，看板与日志用）；库里的 agent( 因此全部换成 spawn(。
  let spawned = 0;
  for (const item of table.values()) {
    if (item.origin !== "library") continue;
    spawned += (item.text.match(/\bagent\(/g) ?? []).length;
    item.text = item.text.replace(/\bagent\(/g, () => "spawn(");
    if (item.replacedBy !== null) {
      spawned += (item.replacedBy.match(/\bagent\(/g) ?? []).length;
      item.replacedBy = item.replacedBy.replace(/\bagent\(/g, () => "spawn(");
    }
  }
  if (spawned === 0) fail("库里的子代理创建点一个都没认出来");

  // 提问封装：库里的原样函数不带走，按模板重新生成；类型从原函数的签名里读。
  const wrapperTypes = new Map();
  for (const item of table.values()) {
    if (item.origin !== "library") continue;
    const head = WRAPPER_RE.exec(item.text);
    if (head !== null && item.section === 8) wrapperTypes.set(head[1], head[2]);
  }
  if (wrapperTypes.size === 0) fail("第 8 节里一个提问封装都没认出来");

  const sectionHeaders = new Map(library.sections);
  for (const [number, head] of board.sections) sectionHeaders.set(number, [...head]);
  for (const patch of HEADER_PATCHES) {
    let seen = 0;
    for (const [number, head] of sectionHeaders) {
      const at = head.indexOf(patch.find);
      if (at < 0) continue;
      head[at] = patch.replace;
      seen += 1;
    }
    if (seen !== 1) fail(`节标题补丁匹配到 ${seen} 次（应恰好一次）：${patch.find.slice(0, 50)}`);
  }
  for (const [number, note] of HEADER_NOTES) {
    if (!sectionHeaders.has(number)) fail(`想给第 ${number} 节追加说明，但源脚本里没有这一节`);
    sectionHeaders.get(number).push(note);
  }

  /** 一个声明进某一类脚本的样子：被顶替的用顶替文，提问封装用模板，其余用打过补丁的原文（只打对这一类生效的补丁）。 */
  const textFor = (item, kind) => {
    if (item.replacedBy !== null) return item.replacedBy;
    if (wrapperTypes.has(item.name)) {
      return prototype
        .replaceAll("__NAME__", item.name)
        .replaceAll("__TYPE__", wrapperTypes.get(item.name))
        .replaceAll("__FALLBACK__", "按说明完成交给你的任务");
    }
    let text = item.text;
    for (const patch of item.patches) {
      if (patch.kinds !== undefined && !patch.kinds.includes(kind)) continue;
      const count = text.split(patch.find).length - 1;
      if (count !== 1) {
        fail(`${KIND_NAME[kind]}脚本：补丁在 ${patch.name} 里匹配到 ${count} 次（应恰好一次）：${JSON.stringify(patch.find.slice(0, 70))}`);
      }
      text = text.replace(patch.find, () => patch.replace);
    }
    return text;
  };

  const generated = {};
  for (const kind of KINDS) {
    const entry = preprocessEntry(entrySource, kind, "entry.part.ts");
    // 引用闭包：入口用到的声明，以及它们（按最终文本）用到的声明。
    const keep = new Set();
    const work = [...idsOf(entry)].filter((one) => table.has(one));
    while (work.length > 0) {
      const name = work.pop();
      if (keep.has(name)) continue;
      keep.add(name);
      for (const dep of idsOf(textFor(table.get(name), kind))) if (table.has(dep) && !keep.has(dep)) work.push(dep);
    }
    const kept = [...table.values()].filter((one) => keep.has(one.name)).sort((a, b) => a.section - b.section || a.order - b.order);

    const lines = [];
    const ids = kind === "wrap" ? ["PA-4A"] : batches.filter((one) => one.kind === kind).map((one) => one.id);
    const what = {
      merge: "把 args.batch 指定的功能分支合进工作分支：解决冲突并对齐口径，没参与的人独立复核，过门禁、口径对账后提交并推送 main。",
      build: "按已确认的工单分步实现 args.batch 指定的批次：每一步换一名施工员，两位评审员挑毛病，修订后由没参与的人确认，过门禁、口径对账后提交并推送 main。",
      wrap: "收尾（PA-4A）：同步文档、写落地报告与真机验收清单，过门禁并推送 main，构建正式发行包并核验。",
    }[kind];
    const when = {
      merge: "排在前面的批次都已落地，要接着做一个合并批时。一次运行只做一批；跑完由主会话向用户汇报，等用户确认后再开下一批。",
      build: "排在前面的批次都已落地，要接着做一个施工批时。一次运行只做一批；跑完由主会话向用户汇报，等用户确认后再开下一批。",
      wrap: "其余批次都已落地，要做最后的收尾批时。",
    }[kind];
    lines.push(
      "/* zcode-workflow",
      `description: ${yamlDouble(`个人代理落地（每批一个工作流）· ${KIND_NAME[kind]}：${what}`)}`,
      `whenToUse: ${yamlDouble(when)}`,
      "args:",
      "  batch:",
      "    type: string",
      `    description: ${yamlDouble(`要做的批次号：${ids.join("、")}。`)}`,
      "    required: true",
      "  skipped:",
      "    type: string",
      '    description: "之前的运行里按用户决定跳过、没有落地的批次号，多个用逗号隔开。不填则要求排在前面的批次全部已落地。"',
      "*/",
      "",
      "// 本文件由 tools/build_batch_workflows.mjs 装配生成，不要手改。",
      `// 这一类的批次：${ids.join("、")}。共用逻辑逐字取自 workflow.dwf.ts，入口、派工看板、提问封装与停下来等人的几个函数取自 tools/batch-workflow-parts/。`,
      "// 改了任何一处来源就重新装配：node docs/development/personal-agent-2026-12-10/tools/build_batch_workflows.mjs",
      "",
    );
    let current = null;
    for (const item of kept) {
      if (item.section !== current) {
        const head = sectionHeaders.get(item.section);
        if (head === undefined) fail(`第 ${item.section} 节有保留下来的声明（${item.name}），却找不到节标题`);
        lines.push(...head, "");
        current = item.section;
      }
      lines.push([...item.comments, textFor(item, kind)].join("\n"), "");
    }
    lines.push(entry);
    const text = lines.join("\n");
    generated[kind] = { text, kept, wrappers: kept.filter((one) => wrapperTypes.has(one.name)).map((one) => one.name) };
  }
  return { options, generated, table, board, library, batches };
}

// ── 生成结果的自检 ──

function duplicates(list) {
  const seen = new Set();
  const again = new Set();
  for (const one of list) {
    if (seen.has(one)) again.add(one);
    seen.add(one);
  }
  return [...again];
}

/**
 * 只留代码：注释换成空格，字符串与模板字面量的文字部分去掉（模板里 ${…} 的表达式保留）。
 * 查禁用写法、数调用点时用——提示词里出现的 require、process 之类是写给子代理看的文字，不是代码。
 * 换行数保持不变，报错时行号还对得上。
 */
function codeOnly(text) {
  let out = "";
  let i = 0;
  // 一层一层地扫：代码层记花括号深度，模板层等到反引号或 ${ 才换层；模板可以嵌套，所以用栈。
  const frames = [{ template: false, depth: 0 }];
  const top = () => frames[frames.length - 1];
  const newlinesIn = (part) => "\n".repeat((part.match(/\n/g) ?? []).length);
  const lastCode = () => {
    for (let at = out.length - 1; at >= 0; at -= 1) {
      const one = out[at];
      if (one !== " " && one !== "\n") return out.slice(Math.max(at - 12, 0), at + 1);
    }
    return "";
  };
  while (i < text.length) {
    const c = text[i];
    const d = text[i + 1];
    if (top().template) {
      if (c === "\\") {
        if (text[i + 1] === "\n") out += "\n";
        i += 2;
      } else if (c === "`") {
        frames.pop();
        i += 1;
      } else if (c === "$" && d === "{") {
        frames.push({ template: false, depth: 0 });
        out += "${";
        i += 2;
      } else {
        if (c === "\n") out += "\n";
        i += 1;
      }
    } else if (c === "/" && d === "/") {
      const end = text.indexOf("\n", i);
      const stop = end < 0 ? text.length : end;
      out += newlinesIn(text.slice(i, stop));
      i = stop;
    } else if (c === "/" && d === "*") {
      const end = text.indexOf("*/", i + 2);
      const stop = end < 0 ? text.length : end + 2;
      out += newlinesIn(text.slice(i, stop));
      i = stop;
    } else if (c === '"' || c === "'") {
      let j = i + 1;
      while (j < text.length && text[j] !== c && text[j] !== "\n") {
        if (text[j] === "\\") j += 1;
        j += 1;
      }
      out += `${c}${newlinesIn(text.slice(i, j + 1))}${c}`;
      i = j + 1;
    } else if (c === "`") {
      frames.push({ template: true, depth: 0 });
      out += "``";
      i += 1;
    } else if (c === "{") {
      top().depth += 1;
      out += c;
      i += 1;
    } else if (c === "}") {
      if (top().depth === 0 && frames.length > 1) frames.pop();
      else if (top().depth > 0) top().depth -= 1;
      out += c;
      i += 1;
    } else if (
      c === "/" &&
      d !== undefined &&
      d !== "/" &&
      d !== "*" &&
      (!/[A-Za-z0-9_$\])]/.test(lastCode()) || /(?:^|[^\w$])(?:return|typeof|case|in|of|instanceof|new|delete|void|do|else|yield|await)$/.test(lastCode()))
    ) {
      // 正则字面量：前面是运算符、括号、逗号、行首或关键字时，斜杠开的是正则而不是除法。
      let j = i + 1;
      let inClass = false;
      while (j < text.length && text[j] !== "\n") {
        if (text[j] === "\\") j += 1;
        else if (text[j] === "[") inClass = true;
        else if (text[j] === "]") inClass = false;
        else if (text[j] === "/" && !inClass) break;
        j += 1;
      }
      out += newlinesIn(text.slice(i, j + 1));
      i = j + 1;
    } else {
      out += c;
      i += 1;
    }
  }
  return out;
}

/**
 * 带着函数体的洞：hole<T>("名字", 提示, async () => { … }) 是「运行时填过」的样子——大脚本每填一次洞，运行结束时会把
 * 洞体拼回源文件（函数体后面还跟着一个逗号）。那种处置是为当时那次运行写的（比如「本运行到此为止」），
 * 带进单批脚本就会在同一个地方照着停下来。在只留代码的文本里数括号把各个参数分开，任何一个参数是函数就算；名字从原文按同样的顺序取。
 */
function filledHoles(text, code) {
  const names = [...text.matchAll(/\bhole<[A-Za-z0-9_]+>\(\s*"([^"]+)"/g)].map((one) => one[1]);
  const out = [];
  let seen = 0;
  for (const call of code.matchAll(/\bhole<[A-Za-z0-9_]+>\(/g)) {
    const name = names[seen];
    seen += 1;
    let depth = 0;
    let start = call.index + call[0].length;
    let end = -1;
    let filled = false;
    for (let at = call.index + call[0].length - 1; at < code.length; at += 1) {
      const c = code[at];
      let stop = start;
      if (c === "(" || c === "[" || c === "{") depth += 1;
      else if (c === ")" || c === "]" || c === "}") {
        depth -= 1;
        if (depth === 0) end = at;
      } else if (c === "," && depth === 1) start = at + 1;
      else continue;
      if (/^\s*(?:async\b|function\b|\(\s*\)\s*=>)/.test(code.slice(stop, at))) filled = true;
      if (end >= 0) break;
    }
    if (end < 0 || filled) out.push(name ?? "？");
  }
  return out;
}

function audit(kind, text, kept) {
  const problems = [];
  const code = codeOnly(text);
  for (const one of filledHoles(text, code)) {
    problems.push(`洞「${one}」带着函数体：这是运行时填过、被拼回脚本文件的样子，那样的处置是为当时那次运行写的，不能带进单批脚本——把来源里的这一处还原成未填的形态（只留名字与提示两个参数）`);
  }
  const first = text.split("\n").find((one) => one.trim() !== "");
  if (first !== "/* zcode-workflow") problems.push("文件第一个非空行不是元数据块的起始 /* zcode-workflow");
  // 名字要从原文里取（codeOnly 把字符串内容抹掉了）；数目与只留代码的文本对一遍，确认都是字面量。
  const phases = [...text.matchAll(/^\s*phase\("([^"]+)"\);$/gm)].map((one) => one[1]);
  if ([...code.matchAll(/^\s*phase\(/gm)].length !== phases.length) problems.push("有阶段名不是字面量");
  for (const one of duplicates(phases)) problems.push(`阶段名重复：${one}`);
  const holes = [...text.matchAll(/\bhole<[A-Za-z0-9_]+>\(\s*"([^"]+)"/g)].map((one) => one[1]);
  for (const one of duplicates(holes)) problems.push(`洞名重复：${one}`);
  for (const one of holes) if (phases.includes(one)) problems.push(`「${one}」既是阶段名又是洞名`);
  const holeCalls = [...code.matchAll(/\bhole<[A-Za-z0-9_]+>\(/g)].length;
  if (holeCalls !== holes.length) problems.push(`有 ${holeCalls - holes.length} 处洞的名字不是字面量`);
  for (const one of holes) {
    if (!text.split("\n").some((line) => line.includes("⏸") && line.includes(one))) problems.push(`洞「${one}」停下前没有记一笔日志`);
  }
  for (const [pattern, why] of [
    [/\bDate\.now\(/, "Date.now"],
    [/\bMath\.random\(/, "Math.random"],
    [/\bfetch\(/, "fetch"],
    [/\brequire\(/, "require"],
    [/^(?:import|export|declare)\b/m, "列 0 的 import / export / declare"],
    [/\bprocess\.|\bBuffer\b/, "process / Buffer"],
  ]) {
    if (pattern.test(code)) problems.push(`脚本里出现了不允许的写法：${why}`);
  }
  // 运行编号只能经 state.runNote 在收尾时进文件：换模型新开的运行按「命令 + 参数」接前身的缓存，
  // 命令参数或写盘内容里一出现运行编号，缓存就从那一步断开、后面整批从头重做。注释里的不算。
  for (const [index, line] of text.split("\n").entries()) {
    if (!/\brun\.(?:id|resumedFrom)\b/.test(line) || /^\s*(?:\/\/|\/\*|\*)/.test(line)) continue;
    if (/^\s*state\.runNote\s*=/.test(line)) continue;
    problems.push(`第 ${index + 1} 行用了 run.id / run.resumedFrom，却不是在给 state.runNote 赋值：运行编号只能在收尾时经 state.runNote 写进文件`);
  }
  const agentCalls = [...code.matchAll(/\bagent\(/g)].length;
  if (agentCalls !== 1) problems.push(`agent( 应当只出现在 spawn 里一次，实际 ${agentCalls} 次`);
  if (!/^function spawn\(/m.test(text)) problems.push("缺少 spawn");
  const presets = new Set([...text.matchAll(/artifact\.(?:table|metrics|board|chart)\("([^"]+)"(?:,|\))/g)].map((one) => one[1]));
  const declaredPreset = [...text.matchAll(/artifact\.(?:table|metrics|board|chart)\(/g)].length;
  if (declaredPreset !== presets.size) problems.push(`有 ${declaredPreset - presets.size} 处看板 / 图表的 id 不是字面量`);
  const declaredContent = [...text.matchAll(/artifact\.(?:file|markdown)\(/g)].length;
  const literalContent = [...text.matchAll(/artifact\.(?:file|markdown)\("/g)].length;
  if (literalContent !== declaredContent) problems.push(`有 ${declaredContent - literalContent} 处发布内容的 id 不是字面量`);
  const tags = new Set();
  for (const line of text.split("\n")) {
    if (!/\breport\(/.test(line)) continue;
    for (const one of line.matchAll(/"([a-z][a-z-]*)"\s*\)/g)) tags.add(one[1]);
  }
  for (const one of tags) if (!presets.has(one)) problems.push(`report 把内容报给了没声明的看板「${one}」`);
  const defined = new Set([...text.matchAll(/^(?:async )?function ([A-Za-z_$][A-Za-z0-9_$]*)\(/gm)].map((one) => one[1]));
  const called = new Set([...text.matchAll(/\b(ask[A-Z][A-Za-z0-9]*)\(/g)].map((one) => one[1]));
  for (const one of called) if (!defined.has(one)) problems.push(`调用了没有定义的提问封装 ${one}`);
  // 留下来的声明都要被别处用到（按名字在整个文本里出现的次数看）；只在自己声明里出现的，多半是被注释或提示词里的同名词误带进来的。
  const loose = kept
    .filter((item) => (code.match(new RegExp(`\\b${item.name}\\b`, "g")) ?? []).length < 2)
    .map((one) => one.name);
  for (const one of loose) problems.push(`声明 ${one} 留下来了，却没有任何地方用到它`);
  // 入口在列 0 新声明的名字不能与留下来的声明重名。
  const entryTop = [...code.matchAll(/^(?:const|let|async function|function) ([A-Za-z_$][A-Za-z0-9_$]*)/gm)].map((one) => one[1]);
  const allTop = [...code.matchAll(/^(?:interface|type|const|let|async function|function) ([A-Za-z_$][A-Za-z0-9_$]*)/gm)].map((one) => one[1]);
  for (const one of duplicates(allTop)) problems.push(`顶层名字重复：${one}`);
  for (const one of duplicates(entryTop)) problems.push(`入口里的名字与留下来的声明重名：${one}`);
  return { problems, phases, holes, presets: [...presets], tags: [...tags] };
}

function printSummary(kind, file, info, report) {
  const bySection = new Map();
  for (const item of info.kept) bySection.set(item.section, (bySection.get(item.section) ?? 0) + 1);
  console.log(`\n${file}：${info.text.split("\n").length} 行，${info.kept.length} 个声明`);
  console.log(`  各节声明数：${[...bySection].map(([number, count]) => `${number}×${count}`).join("  ")}`);
  console.log(`  阶段：${report.phases.join(" → ")}`);
  console.log(`  洞：${report.holes.join("、")}`);
  console.log(`  看板：${report.presets.join("、")}；提问封装：${info.wrappers.length} 个`);
  for (const one of report.problems) console.log(`  ✗ ${one}`);
  if (report.problems.length === 0) console.log("  ✓ 自检通过");
}

/**
 * 生成某一批的启动副本：按这一批的类型装配，把启动参数的兜底填上批次号，再过一遍同一套自检。
 * 只做启动副本，不动 workflows/ 里的三份脚本（那三份与来源是否一致由 --check 核对）。
 */
function launch(options, assembled) {
  const picked = assembled.batches.find((one) => one.id === options.launch);
  if (picked === undefined) {
    fail(`没有叫「${options.launch}」的批次。源脚本 BATCHES 里有：${assembled.batches.map((one) => one.id).join("、")}`);
  }
  if (!KINDS.includes(picked.kind)) fail(`批次 ${picked.id} 的类型「${picked.kind}」不在 ${KINDS.join("、")} 里`);
  const info = assembled.generated[picked.kind];
  // 先核对这一类脚本本身没问题，再填批次号；填过之后再查一遍，两遍都过才写出。
  for (const [stage, text] of [["装配结果", info.text], ["启动副本", fillLaunchBatch(info.text, picked.id)]]) {
    const report = audit(picked.kind, text, info.kept);
    printSummary(picked.kind, `${stage}${stage === "启动副本" ? `（批次 ${picked.id}）` : ""}`, info, report);
    if (report.problems.length > 0) fail(`自检发现 ${report.problems.length} 个问题（${stage}），没有写出任何文件`);
  }
  const path = join(options.launchDir, launchFileName(picked.id, KIND_NAME[picked.kind]));
  if (existsSync(path)) {
    fail(`${path} 已经有了，不覆盖。它可能是上一个运行（或者还在跑的运行）的脚本：要留档就换个名字挪走，不要了就删掉，然后再来。`);
  }
  mkdirSync(options.launchDir, { recursive: true });
  writeFileSync(path, fillLaunchBatch(info.text, picked.id));
  console.log(`\n已写出启动副本：${path}`);
  console.log(`  它与 workflows/${KIND_FILE[picked.kind]} 逐字相同，只把启动参数的兜底填成了 ${picked.id}；修订新开的运行不带启动参数，也认得要做哪一批。`);
  console.log("  开运行：CreateWorkflow({ path: 这一份, args: { batch }, name, subagent_model })——启动参数照传，兜底只在修订出来的运行里起作用。");
  console.log("  同一个工作树同一时刻只开一个批次工作流；提交给运行之后不要改动这一份（填洞除外，它由运行自己写回）。");
}

function run() {
  const assembled = main();
  const { options, generated } = assembled;
  if (options.launch !== null) {
    launch(options, assembled);
    return;
  }
  let bad = 0;
  for (const kind of KINDS) {
    const info = generated[kind];
    const report = audit(kind, info.text, info.kept);
    printSummary(kind, KIND_FILE[kind], info, report);
    bad += report.problems.length;
  }
  if (bad > 0) fail(`自检发现 ${bad} 个问题，没有写出任何文件`);
  for (const kind of KINDS) {
    const path = join(options.out, KIND_FILE[kind]);
    const want = generated[kind].text;
    if (options.check) {
      if (!existsSync(path)) fail(`${path} 不存在（去掉 --check 重新生成）`);
      if (readFileSync(path, "utf8") !== want) fail(`${path} 与装配结果不一致：重新装配后再提交，不要手改`);
    } else {
      mkdirSync(options.out, { recursive: true });
      writeFileSync(path, want);
    }
  }
  console.log(options.check ? "\n三个脚本与装配结果一致。" : `\n已写出 3 个脚本到 ${options.out}`);
}

run();
