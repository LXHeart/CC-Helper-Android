// batch_scenarios.mjs —— 单批脚本的空跑剧本：一个批次一个运行（workflows/batch-*.dwf.ts）。
// 与 scenarios.mjs 的分工：那边演的是大脚本（规划 + 十四批连跑），这边演的是拆开以后的三个单批脚本。
// 新增核对的都是拆分带来的东西：启动参数与批次校验、每批自己的收尾与总账推送、「谁在做什么」看板、派工前后的日志、
// 停下以后再开一次运行时的接续（上一轮的停等记录与留痕要带上、没做完的改动要清场、已提交没推送的要先弄清）。
// 途中的「出状况」怎么安排，沿用 scenarios.mjs 里大脚本剧本的做法（施工员少做一点、修理工偷懒、评审员咬定意见），这里不重复解释。
// 断言只认四样东西：脚本返回的结论与发现；总账、计划、评审留痕；夹具仓库里真实的 git 历史；执行器记下的时间线与看板。
import { chmodSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { builderDelta, defaultAnswer, resolveText } from "./behaviors.mjs";
import { APP, CJK_PATH, DESIGN_DOC, PA_DIR, SHARED, isNail, nailText, syncNails } from "./fixture.mjs";
import { FINDING, HEAL_AND_RETRY, REMEDY, REVIEW, STUBBORN, askWith, checker, setFailure, stepWith, verified } from "./scenarios.mjs";
import { fillLaunchBatch } from "../launch_copy.mjs";

export const LEDGER = `${PA_DIR}/LEDGER.md`;
const PLAN = `${PA_DIR}/plan.json`;
export const BRANCH = "feat/personal-agent-2026-12";
/** 与三个单批脚本里的 BATCHES 一致（装配时从大脚本原样带来）：批次号、类型、标题。 */
const BATCHES = [
  ["PA-0A", "merge", "合并分支 p1-7-toolbox-converge（P1-7 工具箱收敛）"],
  ["PA-0A-gap", "build", "补齐 P1-7 已定缺口：工具收藏"],
  ["PA-0B", "merge", "合并分支 p1-6-notes-search（P1-6 笔记搜索与标签）"],
  ["PA-0B-gap", "build", "补齐 P1-6 已定缺口：读写不对称按方案 A 提示、标签上限做成设置项"],
  ["PA-0C", "merge", "合并分支 p1-8-multi-session（P1-8 多会话与上下文裁剪）"],
  ["PA-0C-gap", "build", "补齐 P1-8 已定缺口：超 50 个归档提示、删除归档入口、窗口档位设置"],
  ["PA-0D", "merge", "合并分支 p1-3-ledger-budget（P1-3 账本预算与订阅）"],
  ["PA-0D-gap", "build", "补齐 P1-3 已定缺口：暂停/启用聊天工具、以首次扣款月为锚、简报待确认账单附加块、自定义预算周期、分支设计文档对齐裁决"],
  ["PA-1A", "build", "实现 P1-B 中文时刻解析、预估时长与时间块冲突检测"],
  ["PA-1B", "build", "实现 P1-D 关于你页、可信度与过期、不记模式、候选偏好"],
  ["PA-2A", "build", "实现 P1-A 晨间规划、晚间复盘与负荷上限"],
  ["PA-2B", "build", "实现 P1-C 定时任务中心"],
  ["PA-3A", "build", "实现 P0-C 自动备份、应用内恢复、话题归档备份与跨域联动备份"],
  ["PA-4A", "wrap", "收尾：同步文档、构建发行包、整理真机验收清单"],
];
const SPEC = Object.fromEntries(BATCHES.map(([id, kind, title]) => [id, { id, kind, title }]));
const ORDER = BATCHES.map(([id]) => id);
/** 收尾批之前的十三个施工或合并批次。 */
const WORK_IDS = ORDER.filter((id) => SPEC[id].kind !== "wrap");
const WRAP_PHASES = ["盘点开工条件", "核对这一批能不能开工", "同步文档并整理真机验收清单", "跑静态检查、定向测试与完整检查", "口径对账后提交并推送", "构建发行包并核验", "本地 main 对齐远端并切回", "更新总账并交付"];
/** 收尾批的文档提交、完成标记这两笔的标题。 */
const WRAP_DOC_SUBJECT = "[PA-4A] 同步文档、落地报告与真机验收清单";
const WRAP_SEAL_SUBJECT = "[PA-4A] 收尾完成";
const SCRIPT = { merge: "workflows/batch-merge.dwf.ts", build: "workflows/batch-build.dwf.ts", wrap: "workflows/batch-wrap.dwf.ts" };
const KIND_NAME = { merge: "合并批", build: "施工批", wrap: "收尾批" };
const FIXED_NOT_COVERED = [
  "真机走查与装机：按用户决定暂缓，流程不装机、不走查。",
  "设计文档附录一的方向级功能与附录二的暂缓项：不在范围。",
  "本次运行只做一个批次：其余批次各走各自的工作流，跑完一批由主会话向用户汇报，等用户确认后再开下一批。",
];
const REVIEWS = `${PA_DIR}/reviews`;
const ORDERS = `${PA_DIR}/workorders`;
const FINAL = { tools: 77, backupKeys: 24, clearSlots: 15, journalVersion: 9, moduleKeys: 9, dataCenterModules: 8 };
const ZERO_OFFSETS = { tools: 0, backupKeys: 0, clearSlots: 0, journalVersion: 0, moduleKeys: 0, dataCenterModules: 0 };
/**
 * 启动副本：装配好的单批脚本，加上写死的批次号——tools/build_batch_workflows.mjs --launch 生成的就是这一份。
 * 剧本用 scenario.overrides 指定「这一条剧本跑的是哪一份脚本文本」，默认读 workflows/ 里装配出来的那一份。
 */
const LAUNCH_BUILD = fillLaunchBatch(readFileSync(new URL("../../workflows/batch-build.dwf.ts", import.meta.url), "utf8"), "PA-0D-gap");
const LAUNCH_MERGE = fillLaunchBatch(readFileSync(new URL("../../workflows/batch-merge.dwf.ts", import.meta.url), "utf8"), "PA-0C");
/** 残留的 .git/index.lock：别的 git 进程没能删掉自己建的锁，留下 0 字节文件，之后所有要写索引的 git 命令都失败（夹具里是真 git，不用造假）。 */
const staleLock = (env) => writeFileSync(join(env.repo, ".git", "index.lock"), "");
/** 场外清掉残留的锁。 */
const clearLock = (env) => rmSync(join(env.repo, ".git", "index.lock"), { force: true });
/** 定向测试命令点名的文件（相对 cc_helper_app）；门禁可能跑不止一遍，所以去重。 */
const targetedNames = (env) =>
  [
    ...new Set(
      env.commands.filter((one) => one.cmd === "npm" && one.args.includes("test:android")).flatMap((one) => one.args.slice(one.args.indexOf("--") + 1)),
    ),
  ].sort();
/** 完整检查（npm run check）跑了几遍。 */
const checkRuns = (env) => env.commands.filter((one) => one.cmd === "npm" && one.args[0] === "run" && one.args[1] === "check").length;

/** 一次单批运行：默认用这一批所属类型的脚本；给 kind 时用那一份（演「拿错脚本」）。批次号不存在时没有类型可查，用合并脚本。serial 是本轮的运行编号。 */
function run(batch, { kind, args, serial, ...rest } = {}) {
  return { id: `dwfrun-batch${String(serial).padStart(4, "0")}`, script: kind ?? SPEC[batch]?.kind ?? "merge", args: { ...(batch === null ? {} : { batch }), ...args }, ...rest };
}
/** 夹具：带着此前运行留下的计划与工单；假时钟每次问「现在几点」拨快 37 秒，看板上的「用时」才量得出东西。 */
const seeded = { seed: true };
/** 状态文件是每次运行各一份，所以时钟要每次运行各上一次（dryrun.mjs 的 prepareEvery）。 */
const withClock = () => (env) => env.updateState((state) => void (state.clock = { from: 1765400000, tick: 37 }));

// ── 取证的小工具 ────────────────────────────────────────────────────────────
function gitOk(env, args) {
  const result = env.git(args);
  if (result.status !== 0) throw new Error(`剧本核对：git ${args.join(" ")} 失败（${result.status}）：${String(result.stderr).slice(0, 300)}`);
  return result.stdout;
}
const subjects = (env, ref) => gitOk(env, ["log", "--format=%s", ref]).split("\n").filter(Boolean);
const read = (env, rel) => {
  const path = join(env.repo, rel);
  return existsSync(path) ? readFileSync(path, "utf8") : null;
};
function rowsOf(env) {
  const rows = {};
  for (const line of (read(env, LEDGER) ?? "").split("\n")) {
    const found = /^\| (PA-[0-9A-Za-z-]+) \|/.exec(line);
    if (found !== null) rows[found[1]] = line;
  }
  return rows;
}
const holeNames = (env) => env.holeLog.map((one) => one.name);
/**
 * 停下等人那一刻磁盘上这一批的留痕：答案函数先把它记下来，再照原样作答。
 * 事后看文件，分不出留痕是停下之前还是之后写的；要核对「停下等人之前各轮记录已经落盘」，只能在那一刻取。
 * 按这一次运行的环境存（WeakMap），不共用一个格子：同一条剧本的两次空跑会同时进行（反向对照），共用会互相覆盖。
 */
const captureTrail = (answer, holder, id) => async (context) => {
  holder.set(context.env, read(context.env, `${REVIEWS}/${id}.md`));
  return answer(context);
};
/** 核对停下那一刻的留痕。这一次运行根本没走到停下等人、没取到留痕，也如实报出来（那多半是另一处被改坏了）。 */
function hasAtPause(c, holder, env, needle, label) {
  const text = holder.get(env);
  c.ok(text !== undefined, `${label}（这一次运行没有走到停下等人，没取到留痕）`);
  c.has(text ?? "", needle, label);
}
const asks = (env, pattern) => env.askLog.filter((one) => pattern.test(one.name));
const names = (env, pattern) => asks(env, pattern).map((one) => one.name);
/** 某个等人点答完之后执行的第一条世界步骤。「关回放缓存」应当排在最前：之后的派人与写盘不能被回放跳过。 */
function firstCommandAfterHole(env, name) {
  const at = env.timeline.findIndex((one) => one.kind === "hole" && one.name === name);
  return at < 0 ? undefined : env.commands.find((one) => one.at > at);
}
/** 这条世界步骤是不是「关回放缓存」的那条只读命令（node -e … pa-cache-boundary:<前缀>…）。 */
const isBoundary = (command, prefix) =>
  command !== undefined && command.cmd === "node" && String(command.args.at(-1)).startsWith(`pa-cache-boundary:${prefix}`);
const agentsOf = (env) => env.agents.map((one) => one.name);
const branchOf = (env) => gitOk(env, ["branch", "--show-current"]).trim();
const planOf = (env) => JSON.parse(read(env, PLAN) ?? "null");
/** 最近一笔标题匹配某正则的提交的短哈希（只看标题行）；没有返回空串。 */
const hashOf = (env, pattern, ref = "origin/main") => gitOk(env, ["log", "--format=%h", "-E", `--grep=${pattern}`, "-1", ref]).trim();
/** 口径工具此刻数出来的数字，写成总账与留痕里的那种说法。 */
const censusText = async (env) => {
  const { counted } = await env.census();
  return `工具 ${counted.tools} / 备份键 ${counted.backupKeys} / 清空槽 ${counted.clearSlots} / journal v${counted.journalVersion} / ModuleKey ${counted.moduleKeys} / 数据中心模块 ${counted.dataCenterModules}`;
};
/** 某一批在工作分支上最近一笔落地提交的短哈希（停下的那一轮留下、场外处理前后都该是同一笔）。 */
const markOf = (env, id = "PA-1B") => hashOf(env, `^\\[${id}\\] `, "HEAD");
/**
 * 场外让远端拒收一切推送（pre-receive 钩子退出码非零），模拟远端维护、权限之类的推送失败；on 传 false 时撤掉。
 * 本机全局 git 配置把 core.hooksPath 指到了别处（~/.gitconfig），仓库自己的 hooks 目录会被忽略：
 * 夹具的裸远端要把这一项单独指回自己的 hooks 目录，否则钩子装了也不生效。
 */
function remoteRefuses(env, on) {
  const hooks = join(env.origin, "hooks");
  const path = join(hooks, "pre-receive");
  rmSync(path, { force: true });
  if (on) {
    mkdirSync(hooks, { recursive: true });
    writeFileSync(path, "#!/bin/sh\necho \"场外：远端暂时拒收\" >&2\nexit 1\n");
    chmodSync(path, 0o755);
  }
  gitOk(env, ["--git-dir", env.origin, "config", "core.hooksPath", hooks]);
}
/** 场外提交：把工作区里现有的改动全部提交。 */
function offsiteCommit(env, message) {
  gitOk(env, ["add", "-A"]);
  gitOk(env, ["commit", "-q", "-m", message]);
}
/** 场外把计划与设计文档恢复成夹具基线里的样子并提交（上一轮之前的场外改动就此撤销）。 */
async function restoreRecords(env) {
  const root = gitOk(env, ["rev-list", "--max-parents=0", "HEAD"]).trim();
  gitOk(env, ["checkout", root, "--", PLAN, DESIGN_DOC]);
  if (gitOk(env, ["status", "--porcelain"]).trim() !== "") offsiteCommit(env, "场外：恢复计划与设计文档");
}
/** 看板上每张卡最后的状态：同一个编号报多次时留最后一次。 */
function cards(env) {
  const out = new Map();
  for (const one of env.reports) {
    if (one.artifactId === "agents") out.set(one.item.key, one.item);
  }
  return out;
}
const ledgerVersions = (env) => env.artifacts.filter((one) => one.kind === "file" && one.id === "ledger").length;
/** 某个角色在看板上的那张卡（看板上留的是最后一次上报的状态）；没有这个角色时返回 undefined。 */
const cardOf = (env, role) => [...cards(env).values()].find((one) => one.role === role);
/** 时间线里一个角色派出的位置；没有派出过返回 -1。 */
const openedAt = (env, role) => env.timeline.findIndex((one) => one.kind === "log" && one.text.startsWith(`▶ ${role} 开始：`));
const closedAt = (env, role) => env.timeline.findIndex((one) => one.kind === "log" && isClose(one.text, role));
const MINUTES = /^(?:\d+ 小时(?: \d+ 分)?|\d+ 分(?: \d+ 秒)?|\d+ 秒)$/;
/** 一行收尾日志是不是这个角色的：子代理「✓ 名字 已完成（…）：」，检查命令「✓ 标签：通过，用时 …」。 */
function isClose(text, role) {
  for (const mark of ["✓", "✗"]) {
    if (!text.startsWith(`${mark} ${role}`)) continue;
    const next = text.charAt(mark.length + 1 + role.length);
    if (next === " " || next === "：") return true;
  }
  return false;
}

// ── 每个单批运行都要过的核对 ────────────────────────────────────────────────
/**
 * 看得见谁在做什么：每次派工（子代理或检查命令）前有一行「▶ …」，后有一行「✓ / ✗ …」，看板上对应一张卡；
 * 每次停下来等人之前有一行带「⏸」的日志，写明是为哪个洞停的；总账卡每个阶段刷新一次，不超运行环境的份数上限（每编号 16 份）。
 */
function expectVisible(c, env) {
  const logs = env.logs;
  const begun = logs.filter((one) => one.startsWith("▶ "));
  const finished = logs.filter((one) => /^[✓✗] /.test(one));
  const table = cards(env);
  c.eq(table.size, begun.length, "看板上的卡应与「▶」日志一样多（每次派工一张卡）");
  c.eq(finished.length, begun.length, "「✓ / ✗」日志应与「▶」日志一样多（派出去的都收了尾）");
  for (const card of table.values()) {
    c.ok(["已完成", "没做成"].includes(card.status), `运行结束时不该还有「进行中」的卡：${card.key}（${card.task}）`);
    const opened = logs.findIndex((one) => one === `▶ ${card.role}` || one.startsWith(`▶ ${card.role} 开始：`));
    const closed = logs.findIndex((one) => isClose(one, card.role));
    c.ok(opened >= 0 && closed > opened, `卡 ${card.key} 的前后两行日志：应在派出前后各一行（派出第 ${opened} 行，收尾第 ${closed} 行）`);
    c.ok(MINUTES.test(card.minutes), `卡 ${card.key} 的用时应是「37 秒」这样的说法：${card.minutes}`);
    c.ok(card.task !== "" && card.result !== "", `卡 ${card.key} 应写明任务与结果`);
  }
  c.ok(
    logs.filter((one) => one.startsWith("✓ ")).every((one) => /（(?:\d+ 小时(?: \d+ 分)?|\d+ 分(?: \d+ 秒)?|\d+ 秒)）：/.test(one) || /，用时 /.test(one)),
    "「✓」日志应带用时：子代理「已完成（37 秒）：」，检查命令「，用时 37 秒」",
  );
  for (const [index, one] of env.timeline.entries()) {
    if (one.kind !== "hole") continue;
    const before = env.timeline[index - 1];
    c.ok(before !== undefined && before.kind === "log" && before.text.startsWith("⏸ 停下来等人") && before.text.includes(one.name), `到达洞「${one.name}」之前应紧挨着一行写明洞名的「⏸」日志：${before?.text ?? "（没有）"}`);
  }
  // 子代理问到的那一刻，它那张卡已在看板上、状态是「进行中」：派出日志在提问之前，中间没有它的收尾日志。
  c.eq(env.timeline.filter((one) => one.kind === "ask").length, env.askLog.length, "时间线里每次提问都应有一笔");
  env.timeline.forEach((one, index) => {
    if (one.kind !== "ask") return;
    const before = env.timeline.slice(0, index);
    const closed = (entry) => entry.kind === "log" && isClose(entry.text, one.name);
    const openedAt = before
      .map((entry, at) => (entry.kind === "log" && entry.text.startsWith(`▶ ${one.name} 开始：`)) ? at : -1)
      .filter((at) => at >= 0)
      .pop();
    c.ok(openedAt !== undefined, `问到 ${one.name} 之前应先有它的派出日志`);
    c.ok(openedAt === undefined || !before.slice(openedAt).some(closed), `问到 ${one.name} 时它已经收过尾了：派工日志与提问对不上`);
  });
  c.ok(ledgerVersions(env) <= 16, `总账卡每次发布算一份，一次运行最多 16 份：${ledgerVersions(env)}`);
  const ids = env.artifacts.map((one) => one.id);
  c.ok(new Set(ids).size === ids.length || ids.filter((one, at) => ids.indexOf(one) !== at).every((one) => one === "ledger" || one === "review-trail"), `同一编号只应由一种看板或文件使用：${ids.join("、")}`);
  // 切模型就续跑：换模型新开的运行按「命令 + 参数」接前身的缓存。收尾（「更新总账并交付」）之前的世界步骤里
  // 一出现本次运行的编号，缓存就从那一步断开、后面整批从头重做；运行编号只在收尾时才写进总账与留痕。
  const closing = env.timeline.findIndex((one) => one.kind === "phase" && one.name === "更新总账并交付");
  if (closing >= 0) {
    const leaked = env.commands.filter((one) => one.at < closing && JSON.stringify(one.args).includes(env.runId));
    c.ok(leaked.length === 0, `收尾之前的世界步骤不应带运行编号：${leaked[0] === undefined ? "" : `${leaked[0].cmd} ${JSON.stringify(leaked[0].args).slice(0, 160)}`}`);
  }
}

/**
 * 顺利落地的一批共同的事实：结论、总账、远端 main、工作区，加可见性核对。
 * untracked：结束时允许留在工作区里的未跟踪文件（提交前守卫从暂存区撤出去的那几类：截图、范围外的文件）。
 */
function expectLanded(c, env, id, { untracked = [], holes = [], commits } = {}) {
  c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
  if (env.result === null) return;
  const spec = SPEC[id];
  c.has(env.result.conclusion, `${id}（${spec.title}）已完成：`, "结论");
  c.has(env.result.conclusion, "本次运行用时 ", "结论应带用时");
  c.has(env.result.conclusion, "结束时口径：", "结论应带结束时口径");
  c.eq(holeNames(env), holes, holes.length === 0 ? "顺利落地时不应停下等人" : "停下等人的顺序");
  c.has(read(env, LEDGER) ?? "", "- 状态：本次运行已完成", "总账状态");
  c.has(rowsOf(env)[id] ?? "", "| 已落地并推送", `${id} 在总账里的状态`);
  const onRemote = subjects(env, "origin/main");
  // 收尾批落两笔：文档与验收清单一笔，完成标记一笔（「[PA-4A] 收尾完成」）；其余批次一笔。发行包修理工改过代码时多一笔修复提交。
  c.eq(onRemote.filter((one) => one.startsWith(`[${id}] `)).length, commits ?? (spec.kind === "wrap" ? 2 : 1), `远端 main 上 [${id}] 提交数`);
  if (spec.kind === "wrap") c.ok(onRemote.includes(`[${id}] 收尾完成`), "收尾批的完成标记应在远端 main 上");
  c.eq(onRemote.filter((one) => one === `[PA-ledger] 总账：${id} 已完成`).length, 1, "这一批的总账完成提交应在远端 main 上");
  c.eq(
    // 带空格或中文的路径 git 会加引号，比较前去掉。
    gitOk(env, ["-c", "core.quotepath=false", "status", "--porcelain", "--untracked-files=all"]).replaceAll('"', "").trim(),
    untracked.map((one) => `?? ${one}`).join("\n"),
    untracked.length === 0 ? "结束时工作区应干净" : "结束时工作区只应剩下被守卫撤出去、没进提交的文件",
  );
  c.eq(gitOk(env, ["rev-parse", "HEAD"]).trim(), gitOk(env, ["rev-parse", "origin/main"]).trim(), "本地应与远端 main 一致（下一批开工时才是干净的、对齐的）");
  c.eq(env.result.notCovered.slice(0, 3), FIXED_NOT_COVERED, "未覆盖清单前三条应是固定项");
  c.has(env.result.verified.join("\n"), "每个子代理领到的任务、用时与结果，以及每条检查命令的起止，都记在「谁在做什么」看板与运行日志里。", "已核对清单应说明派工记录在哪");
  c.eq(env.artifacts.find((one) => one.kind === "board" && one.id === "agents")?.definition.columns, ["进行中", "已完成", "没做成"], "派工看板的列");
  c.ok(env.artifacts.some((one) => one.kind === "file" && one.id === "review-trail"), "应发布评审留痕");
  expectVisible(c, env);
}

/**
 * 没有开工：结论与总账写明原因，没有建子代理；总账的最后状态提交进 git，但这一批没落地所以不推送。
 * 核对批次时不停下等人；停在开工盘点（开工条件不满足、分支未就绪）时带上那几次停等，阶段也只有盘点与交付两个。
 */
function expectHalt(c, env, reason, { holes = [], phases = ["盘点开工条件", "核对这一批能不能开工", "更新总账并交付"], leftover = "" } = {}) {
  c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
  if (env.result === null) return;
  c.has(env.result.conclusion, `没有开工：${reason}`, "结论");
  c.has(read(env, LEDGER) ?? "", `- 状态：已停止——${reason}`, "总账状态行");
  c.eq(holeNames(env), holes, holes.length === 0 ? "核对批次时不停下等人，直接不开工" : "停下等人的顺序");
  c.eq(env.agents, [], "没有开工时不应建任何子代理");
  c.eq(cards(env).size, 0, "没有开工时看板上不应有卡");
  c.eq(env.phases, phases, "阶段");
  // 因为工作区不干净才不开工的那一次，挡路的文件原样留着（leftover 是它们在 git status 里的样子）。
  c.eq(gitOk(env, ["status", "--porcelain"]).trim(), leftover, leftover === "" ? "结束时工作区应干净（总账的最后状态已提交）" : "只应剩下挡路的文件（总账的最后状态已提交）");
  c.ok(subjects(env, "HEAD").includes("[PA-ledger] 总账：没有开工"), "「没有开工」的总账提交应留在本地");
  c.eq(env.result.notCovered.slice(0, 3), FIXED_NOT_COVERED, "未覆盖清单前三条应是固定项");
  // 批次一览照 git 的实际情形列全：没有「（还没开始）」的占位行，此前落地的批次看得出已落地，一句话里的落地数与表对得上。
  const ledger = read(env, LEDGER) ?? "";
  c.ok(!ledger.includes("| （还没开始） |"), "没有开工时批次一览也应列出各批次（照 git 的实际情形）");
  const landedRows = Object.values(rowsOf(env)).filter((row) => /^\| PA-[0-9A-Za-z-]+ \| [^|]* \| 已落地/.test(row)).length;
  c.has(ledger, `落地 ${landedRows} 个`, "一句话里的落地数应与批次一览对得上");
}

/** 开工了但没有做完：结论与总账写明停下的原因，这一批在总账里是「未完成（运行在此停下）」；可见性核对照做。 */
function expectNotDone(c, env, id, stopped, row = "未完成（运行在此停下）") {
  c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
  if (env.result === null) return;
  c.has(env.result.conclusion, `${id}（${SPEC[id].title}）没有做完——${stopped}`, "结论");
  c.has(read(env, LEDGER) ?? "", `- 状态：已停止——${stopped}`, "总账状态行");
  // 已提交没推送的那种停下，行里记的是更具体的「已提交，未推送」。
  c.has(rowsOf(env)[id] ?? "", row, `${id} 在总账里的状态`);
  expectVisible(c, env);
}

/** 当作此前运行的结果：把这几批「快速落地」进夹具。 */
const landed = (ids) => async (env) => landFast(env, ids);
/** 场外清场：把上一轮留在工作区里的未完成改动收走（硬复位，再清掉未跟踪的文件），相当于用户自己收拾干净了再重开。 */
function clearWorkspace(env) {
  for (const args of [["reset", "-q", "--hard", "HEAD"], ["clean", "-fdq"]]) {
    const result = env.git(args);
    if (result.status !== 0) throw new Error(`剧本：场外清场 git ${args.join(" ")} 失败：${String(result.stderr).slice(0, 300)}`);
  }
}

/**
 * 把一批「快速落地」进夹具，当作此前运行的结果：合并批真的合并功能分支（有冲突时与冲突解决员的默认演技一样两边都留），
 * 施工批按默认演技改口径、写占位文件。提交标题与脚本落地时写的一样，之后的运行才认得出这一批已落地。
 */
async function landFast(env, ids, { push = true } = {}) {
  gitOk(env, ["fetch", "-q", "origin"]);
  const exists = env.git(["rev-parse", "--verify", "-q", `refs/heads/${BRANCH}`]).status === 0;
  gitOk(env, exists ? ["switch", "-q", BRANCH] : ["switch", "-q", "-c", BRANCH]);
  gitOk(env, ["reset", "-q", "--hard", "origin/main"]);
  for (const id of ids) {
    const spec = SPEC[id];
    const subject = spec.kind === "merge" ? `[${id}] ${spec.title}：保留双方改动并重算口径` : `[${id}] ${spec.title}`;
    if (spec.kind === "merge") {
      const branch = /合并分支 ([a-z0-9-]+)/.exec(spec.title)[1];
      // 退出码 1 = 有文本冲突（p1-6 与 p1-3 两边各改了同一个钉子），与脚本里一样交给下面「两边都留」的处理；其余非零才算失败。
      const merged = env.git(["merge", "--no-edit", "--no-commit", `origin/${branch}`]);
      if (merged.status !== 0 && merged.status !== 1) throw new Error(`剧本：快速落地 ${id} 时合并失败（${merged.status}）：${String(merged.stderr).slice(0, 300)}`);
    } else {
      await env.mutate(builderDelta(id, ""));
      await env.write(`${APP}/lib/dryrun_feature_${id}.dart`, `// 空跑桩：${id} 的实现占位。\nclass ${id.replace(/-/g, "_")}Feature {}\n`);
    }
    const unmerged = env.git(["-c", "core.quotepath=false", "diff", "--name-only", "--diff-filter=U"]).stdout.split("\n").filter(Boolean);
    for (const file of unmerged) {
      const text = await env.read(file);
      if (isNail(file)) await env.write(file, nailText(file.replace(/^cc_helper_app\//, "")));
      else await env.write(file, resolveText(text ?? ""));
    }
    env.syncNails();
    gitOk(env, ["add", "-A"]);
    gitOk(env, ["commit", "-q", "-m", subject]);
  }
  if (push) gitOk(env, ["push", "-q", "origin", "HEAD:main"]);
}

/** 同 stubbornReview，但定点再修之后那位新的确认员（·四）走默认演技、认可关闭：定点再修把意见修掉了的情形。 */
const stubbornUntilTail = (id) => {
  const stubborn = stubbornReview(id);
  return async (context) => (/^确认员·[0-9A-Za-z-]+·四$/.test(context.name) ? undefined : stubborn(context));
};

/** 两位评审员咬定 C1 / T1 不放，每一任确认员都说没关：修订与第三方确认两轮都关不掉，走到「评审意见关不掉怎么办」。 */
function stubbornReview(id) {
  return askWith([
    [new RegExp(`^正确性评审员·${id}`), () => REVIEW(FINDING("C1"))],
    [new RegExp(`^测试有效性评审员·${id}`), () => REVIEW(FINDING("T1"))],
    [
      new RegExp(`^确认员·${id}`),
      () => ({
        checks: [
          { item: "C1", closed: false, evidence: "空跑桩：确认员认为没关" },
          { item: "T1", closed: false, evidence: "空跑桩：确认员认为没关" },
        ],
        newIssues: [],
      }),
    ],
  ]);
}

/**
 * 修订员处理意见时往冲突文件末尾补一行。它只改文件、不暂存——暂存是流程的事，所以这一行在不在暂存区里，
 * 取决于流程是先暂存再派人确认，还是确认之后才暂存（PA-0C 真实运行里是后者：确认员对着修订前的文本核对）。
 */
async function fixWithMark(context, mark) {
  const text = await context.env.read(SHARED);
  if (text === null) throw new Error(`dryrun: 读不到 ${SHARED}`);
  await context.env.write(SHARED, `${text}${mark}\n`);
  return { responses: [`按意见补了一行：${mark}`], changedFiles: [SHARED], uncertain: [] };
}
/** 确认员咬定这一条没关。 */
const notClosed = (item) => () => ({ checks: [{ item, closed: false, evidence: "空跑桩：确认员认为没关" }], newIssues: [] });
/**
 * 合并确认员被问到的那一刻，修订员的补记在不在暂存区：这一份文件工作区与暂存区之间还有没有差异、暂存版里有没有那一行补记。
 * 与 captureTrail 同理：事后去看，分不出是确认之前还是之后暂存的，只能在那一刻取。
 */
const captureAtConfirm = (answer, holder, mark) => async (context) => {
  const { env } = context;
  holder.set(env, {
    unstaged: env.git(["diff", "--name-only", "--", SHARED]).stdout.trim(),
    indexedHasMark: env.git(["show", `:${SHARED}`]).stdout.includes(mark),
  });
  return answer(context);
};
/** 合并确认员核对的是暂存区，所以它被问到时修订必须已经暂存；否则它对着修订前的文本核对，把改好的判成「没关」。 */
function expectStagedBeforeConfirm(c, holder, env, mark) {
  const seen = holder.get(env);
  c.ok(seen !== undefined, "这一次运行没有问到这位合并确认员，没取到那一刻的暂存区");
  if (seen === undefined) return;
  c.eq(seen.unstaged, "", "合并确认员被问到时，修订员的改动应已在暂存区（这一份文件工作区与暂存区之间没有差异）");
  c.ok(seen.indexedHasMark, `合并确认员在暂存区里应看得到修订后的文本（暂存版含「${mark}」）`);
}
const MERGE_FIX_MARK = "复核意见处理后的补记（空跑桩）";
const MERGE_FIX_MARK_1 = "第 1 轮修订的补记（空跑桩）";
const MERGE_FIX_MARK_2 = "第 2 轮修订的补记（空跑桩）";
const MERGE_FIX_MARK_AGAIN = "再修一轮的补记（空跑桩）";
const MERGE_FIX_MARK_TAIL = "定点再修一轮的补记（空跑桩）";

// ═══════════════════════════════ 剧本 ═══════════════════════════════
/** 门禁停下等人那一刻磁盘上的 PA-1A 留痕（见 captureTrail）。 */
const gateStuckTrail = new WeakMap();
/** 口径对账停下等人那一刻磁盘上的 PA-1A 留痕（见 captureTrail）。 */
const censusStopTrail = new WeakMap();
/** 评审意见关不掉、第一次停下等人那一刻磁盘上的留痕（见 captureTrail）。 */
const deadlockFirstTrail = new WeakMap();
/** 再修一轮之后、第二次停下等人那一刻磁盘上的留痕（见 captureTrail）。 */
const deadlockSecondTrail = new WeakMap();
/** 合并批：处理复核意见的修订轮里，合并确认员被问到那一刻的暂存区（见 captureAtConfirm）。 */
const mergeFixStaged = new WeakMap();
/** 合并批：再修一轮里，新的合并确认员被问到那一刻的暂存区（见 captureAtConfirm）。 */
const mergeAgainStaged = new WeakMap();
/** 定点再修之后、第三次停下等人那一刻磁盘上的留痕（见 captureTrail）。 */
const deadlockThirdTrail = new WeakMap();
/** 停下等人时写进处置说明的文字里带换行：这条停等记录在总账里占两行，续行要跟着首行走。 */
const MULTILINE_NOTE = "先停下来我自己看代码\n第二行：处置说明里带换行";
/** 再开同一批时，开工后头一次派人之前磁盘上的总账（见 batch-stop-continuation）。 */
const startupLedger = new WeakMap();
/** 合并批：定点再修一轮里，新的合并确认员被问到那一刻的暂存区（见 captureAtConfirm）。 */
const mergeTailStaged = new WeakMap();
/** 第二个等人点上主会话写进处置说明的每条怎么处理（定点再修的修订员应当拿到它）。 */
const TAIL_DIRECTIVES = "定点修：C1 改代码，T1 补测试";
const MERGE_TAIL_DIRECTIVES = "定点修：M1 的补记换成复核后的说法";
/** 第三个等人点上主会话写的处理说明（收尾核对员应当拿到它）。 */
const HANDLED_NOTE = "主会话把 T1 缺的测试补上了，C1 的注释改了";
/** 咬定两条都没关：给每一任确认员与收尾核对员用。 */
const stillOpen = () => ({
  checks: [
    { item: "C1", closed: false, evidence: "空跑桩：认为没关" },
    { item: "T1", closed: false, evidence: "空跑桩：认为没关" },
  ],
  newIssues: [],
});
/**
 * 续跑运行收尾时要补回的那条停等记录：前身记下并已提交，处置说明里带换行。
 * 时间戳要早于假时钟的起点（2025-12-11 04:26）：补回是按时间插进这次运行自己的记录里，
 * 比这次运行还晚的话，「按时间插」与「一律接在最后」的结果相同，剧本就盯不住。
 */
const LOST_STAMP = "2025-12-10 12:00:00";
const LOST_STOP = `- ${LOST_STAMP} +0800｜PA-0D｜口径对不上怎么办｜处置：retry｜空跑桩：前身记下并已提交、这次启动没读到的记录\n  续行：处置说明里带换行`;
/** 定点再修那一轮的共同事实：修订员拿到了处置说明；第二个等人点答完之后、派人之前先关回放缓存；留痕落盘。 */
function expectTailFix(c, env, id) {
  c.has(asks(env, new RegExp(`^修订员·${id}·三$`))[0]?.prompt ?? "", `处置说明：\n${TAIL_DIRECTIVES}`, "定点再修的修订员应拿到停下时写进处置说明的每条怎么处理");
  c.ok(isBoundary(firstCommandAfterHole(env, "再修一轮后意见仍没关怎么办"), "again:"), "第二个等人点答「再修一轮」之后、派人之前应先关回放缓存");
  c.has(read(env, `${REVIEWS}/${id}.md`) ?? "", "## 定点再修一轮与确认", "定点再修那一轮的修订与确认要落盘");
  c.has(read(env, `${REVIEWS}/${id}.md`) ?? "", `- 处置说明：${TAIL_DIRECTIVES}`, "留痕应记下定点再修依据的处置说明");
}

export const SCENARIOS = [
  {
    id: "batch-chain",
    title: "一路顺利：十四个批次各开一次运行，依次落地并推送；每批跑完工作区干净、与远端对齐",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: ORDER.map((id, index) =>
      run(id, {
        serial: index + 1,
        verify: async (c, env) => {
          expectLanded(c, env, id);
          // 顺利的一批只有固定几个子代理会话（README §8.1）：合并批 1 个合并复核员，有文本冲突才多 1 个冲突解决员；
          // 施工批每步一个施工员（夹具用的是已确认的真实工单）加两位评审员；收尾批 4 个。
          const agents = agentsOf(env);
          if (SPEC[id].kind === "merge") {
            c.eq(agents.filter((one) => one.startsWith("合并复核员")).length, 1, `${id} 合并复核员`);
            c.ok(agents.every((one) => /^(合并复核员|冲突解决员)·/.test(one)), `${id} 顺利时不该有别的子代理：${agents.join("、")}`);
          }
          if (SPEC[id].kind === "build") {
            const steps = planOf(env).orders.flatMap((group) => group.orders).find((one) => one.batch === id)?.steps.length ?? -1;
            c.eq(agents.length, steps + 2, `${id} 顺利时的子代理会话数（工单 ${steps} 步，每步一个施工员，加两位评审员）`);
          }
          if (SPEC[id].kind === "wrap") c.eq(agents.length, 4, "收尾批顺利时的子代理会话数");
          const onRemote = subjects(env, "origin/main");
          for (const one of ORDER.slice(0, index + 1)) c.ok(onRemote.some((text) => text.startsWith(`[${one}] `)), `第 ${index + 1} 次运行后远端 main 上应有 [${one}]`);
          // 每次运行落一笔批次提交、一笔总账提交；收尾那一次多一笔完成标记。
          c.eq(
            onRemote.filter((one) => one.startsWith("[PA-")).length,
            2 * (index + 1) + (id === "PA-4A" ? 1 : 0),
            `第 ${index + 1} 次运行后远端 main 上的批次提交与总账提交数`,
          );
          c.lacks((read(env, LEDGER) ?? "").split("\n## 设计文档问题")[0], "进行中", "总账里不该留着「进行中」");
          if (SPEC[id].kind === "merge") c.eq(env.phases, ["盘点开工条件", "核对这一批能不能开工", "取回分支并开始合并", "解决冲突并对齐口径", "独立复核合并结果", "跑静态检查、定向测试与完整检查", "口径对账后提交并推送", "更新总账并交付"], `${id} 阶段顺序`);
          if (SPEC[id].kind === "build") c.eq(env.phases, ["盘点开工条件", "核对这一批能不能开工", "按工单分步实现", "两位评审员分头挑毛病", "按评审意见修订并复核", "请没看过的人确认问题都关了", "跑静态检查、定向测试与完整检查", "口径对账后提交并推送", "更新总账并交付"], `${id} 阶段顺序`);
          if (SPEC[id].kind === "wrap") {
            c.eq(env.phases, ["盘点开工条件", "核对这一批能不能开工", "同步文档并整理真机验收清单", "跑静态检查、定向测试与完整检查", "口径对账后提交并推送", "构建发行包并核验", "本地 main 对齐远端并切回", "更新总账并交付"], "收尾阶段顺序");
            c.ok(env.artifacts.some((one) => one.kind === "file" && one.id === "device-checklist"), "收尾应发布真机验收清单");
            c.eq(await env.census().then((one) => one.counted).catch(() => null), FINAL, "全部落地后的口径");
            c.eq(onRemote.filter((one) => one === "[PA-4A] 收尾完成").length, 1, "收尾完成标记");
          }
        },
      }),
    ),
  },
  {
    id: "batch-gating",
    title: "批次校验：前序没落地、脚本类型不符、批次号不存在都不开工；已落地的再做一次报告早已完成；启动参数 skipped 放行并记进计划，被跳过的批次回头重做时拿掉",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      run("PA-0C", { serial: 1, verify: (c, env) => expectHalt(c, env, "PA-0C 排在 PA-0A、PA-0A-gap、PA-0B、PA-0B-gap 之后，这几批还没有落地。每个批次一个工作流，请先做完排在前面的批次。") }),
      run("PA-0C-gap", { serial: 2, verify: (c, env) => expectHalt(c, env, "PA-0C-gap 排在 PA-0A、PA-0A-gap、PA-0B、PA-0B-gap、PA-0C 之后，这几批还没有落地。每个批次一个工作流，请先做完排在前面的批次。") }),
      run("PA-0C-gap", { serial: 3, kind: "merge", verify: (c, env) => expectHalt(c, env, "PA-0C-gap 是施工批，要用 workflows/batch-build.dwf.ts。") }),
      run("PA-0C", { serial: 4, kind: "build", verify: (c, env) => expectHalt(c, env, "PA-0C 是合并批，要用 workflows/batch-merge.dwf.ts。") }),
      run("PA-4A", { serial: 5, kind: "build", verify: (c, env) => expectHalt(c, env, "PA-4A 是收尾批，要用 workflows/batch-wrap.dwf.ts。") }),
      run("PA-9Z", { serial: 6, verify: (c, env) => expectHalt(c, env, "没有叫「PA-9Z」的批次。本脚本做合并批：PA-0A、PA-0B、PA-0C、PA-0D。") }),
      run(null, { serial: 7, kind: "merge", verify: (c, env) => expectHalt(c, env, "没有叫「」的批次。本脚本做合并批：PA-0A、PA-0B、PA-0C、PA-0D。") }),
      run("PA-0A", { serial: 8, args: { skipped: "PA-9Z" }, verify: (c, env) => expectHalt(c, env, "启动参数 skipped 里的「PA-9Z」不是批次号。") }),
      run("PA-0A", { serial: 9, verify: (c, env) => expectLanded(c, env, "PA-0A") }),
      {
        ...run("PA-0A", { serial: 10 }),
        verify: async (c, env) => {
          const mark = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-0A\\] ", "-1", "origin/main"]).trim();
          c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
          if (env.result === null) return;
          c.has(env.result.conclusion, `PA-0A 已在之前的运行里落地并推送（提交 ${mark}），这次没有改动任何东西。`, "结论");
          c.has(read(env, LEDGER) ?? "", "- 状态：本次运行已完成", "总账状态");
          c.has(rowsOf(env)["PA-0A"] ?? "", "| 已落地（此前运行） |", "早已落地的那一行：盘点时按 git 历史记成「已落地（此前运行）」");
          c.has(read(env, LEDGER) ?? "", "- 当前阶段：早已完成，这次没有改动", "总账的当前阶段");
          c.eq(holeNames(env), [], "早已完成时不应停下等人");
          c.eq(env.agents, [], "早已完成时不应建子代理");
          c.eq(cards(env).size, 0, "早已完成时看板上不应有卡");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：PA-0A 早已完成").length, 1, "早已完成也要把总账的最后状态推上去（否则下一批开工时工作区不干净）");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "结束时工作区应干净");
          c.eq(env.phases, ["盘点开工条件", "核对这一批能不能开工", "更新总账并交付"], "阶段");
        },
      },
      run("PA-0C", { serial: 11, verify: (c, env) => expectHalt(c, env, "PA-0C 排在 PA-0A-gap、PA-0B、PA-0B-gap 之后，这几批还没有落地。每个批次一个工作流，请先做完排在前面的批次。") }),
      run("PA-0C-gap", {
        serial: 12,
        args: { skipped: "PA-0A-gap，PA-0B PA-0B-gap,PA-0C" },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0C-gap");
          c.eq(planOf(env).skipped, ["PA-0A-gap", "PA-0B", "PA-0B-gap", "PA-0C"], "启动参数里跳过的批次应记进计划，之后的运行不必再传");
          for (const one of ["PA-0A-gap", "PA-0B", "PA-0B-gap", "PA-0C"]) {
            c.has(read(env, LEDGER) ?? "", `- 〔待定〕${one}：之前的运行按用户决定跳过，没有落地（本次运行由启动参数 skipped 放行，已记进 plan.json）`, `总账待定事项里应有「${one} 被跳过」`);
          }
        },
      }),
      {
        // 上一轮连 PA-0C 自己也跳过了。回头重做它：不用带参数，它自己从跳过名单里拿掉，另外三批照样放行。
        ...run("PA-0C", { serial: 13 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0C");
          c.eq(planOf(env).skipped, ["PA-0A-gap", "PA-0B", "PA-0B-gap"], "重做的那一批应从跳过名单里拿掉，其余照旧");
          c.has(read(env, LEDGER) ?? "", "- 〔待定〕PA-0B：之前的运行按用户决定跳过，没有落地（记在 plan.json 的 skipped 里，之后的运行照此放行）", "总账待定事项里仍应有被跳过的批次");
          c.lacks(read(env, LEDGER) ?? "", "PA-0C：之前的运行按用户决定跳过", "重做的那一轮总账里不该再写它被跳过");
        },
      },
    ],
  },

  {
    id: "batch-build-bumpy",
    title: "施工批磕磕绊绊：静态检查没过由修理工修好、脚本自己格式化、守卫撤出截图并叫清理员、两位评审员并行挑毛病；留下的截图挡住下一批开工，收走后重查",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0A-gap", { serial: 1 }),
        prepare: landed(["PA-0A"]),
        ask: askWith([
          [
            /^施工员·PA-0A-gap·第1步$/,
            (context) =>
              stepWith(context, async (env) => {
                await env.write(`${APP}/lib/dry_messy.dart`, "// 空跑桩：提交前不存在、现在不干净的文件\n// UNFORMATTED\n");
                await env.write(`${APP}/lib/dry_secret.dart`, `// 空跑桩：带一眼假密钥的文件\nconst dryKey = "${env.fakeSecret()}";\n`);
                // 守卫对手机号样式只提醒不拒绝：这个文件应当照常进提交，提醒要被转记下来。
                await env.write(`${APP}/lib/dry_phone.dart`, `// 空跑桩：带一眼假手机号的文件\nconst dryPhone = "${env.fakePhone()}";\n`);
                await env.write("docs/shot.png", "不是真的图片，只是路径像截图\n");
                await env.write("docs/走查/通知栏 截图.png", "不是真的图片，只是文件名像真机截图\n");
                await env.write("outside/scope.txt", "范围外的文件\n");
                await env.updateState((state) => void (state.fail.analyze = 1));
              }),
          ],
          [/^正确性评审员·PA-0A-gap$/, () => REVIEW(FINDING("C1"))],
          [/^测试有效性评审员·PA-0A-gap$/, () => REVIEW(FINDING("T1"))],
        ]),
        verify: async (c, env) => {
          const leftovers = ["docs/shot.png", "docs/走查/通知栏 截图.png", "outside/scope.txt"];
          expectLanded(c, env, "PA-0A-gap", { untracked: leftovers });
          c.eq(holeNames(env), [], "这些都由脚本自己处理，不停下等人");
          // 门禁：静态检查没过一次，修理工拿到有界的失败摘要；改乱的文件由脚本自己格式化。
          const fixers = names(env, /^门禁修理工/);
          c.eq(fixers, ["门禁修理工·PA-0A-gap·第1号"], "门禁修理工清单");
          const prompt = asks(env, /^门禁修理工/)[0]?.prompt ?? "";
          c.has(prompt, "没过的是：静态检查。", "修理工应知道没过的是哪一步");
          c.has(prompt, "flutter analyze 报了 2 条", "静态检查摘要应数出两条诊断");
          c.has(prompt, "undefined_identifier", "静态检查摘要应带首条诊断");
          c.eq(cardOf(env, fixers[0])?.task, "修门禁没过的这一步：静态检查。", "看板上修理工的任务应写明修的是哪一步");
          c.ok(env.logs.includes("已由脚本格式化 1 个文件（提交前本来就干净、本批改乱了）。"), "改乱的文件应由脚本自己格式化");
          c.ok(env.logs.includes("PA-0A-gap 门禁通过（重试 1 次后）。"), "日志应说明门禁是重试后通过的");
          c.has(rowsOf(env)["PA-0A-gap"] ?? "", "1 次重试后通过；口径", "总账应记下重试次数（此前一直记成 0 次）");
          c.ok(env.logs.includes("PA-0A-gap 提交前守卫清理过文件内容，重跑一遍门禁。"), "守卫清理后重跑门禁前应记一笔，两遍「门禁通过」才分得清");
          // 守卫：文件级的由脚本撤出暂存区（文件留在工作区），内容级的交清理员，手机号样式只提醒。
          const cleaners = asks(env, /^提交前清理员/);
          c.eq(cleaners.length, 1, "清理员只应被叫一次");
          c.has(cleaners[0]?.prompt ?? "", "R5", "清理员应拿到密钥规则");
          const commit = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-0A-gap\\] ", "-1", "origin/main"]).trim();
          const files = gitOk(env, ["-c", "core.quotepath=false", "show", "--name-only", "--format=", commit]).split("\n").filter(Boolean);
          c.ok(!files.includes("docs/shot.png"), "截图不应进提交");
          c.ok(!files.includes("docs/走查/通知栏 截图.png"), "中文文件名的截图不应进提交");
          c.ok(!files.includes("outside/scope.txt"), "范围外文件不应进提交");
          const committed = gitOk(env, ["show", `${commit}:${APP}/lib/dry_secret.dart`]);
          c.lacks(committed, "sk-", "提交里的密钥应是清理过的");
          c.has(committed, "__从本地配置读取__", "清理后的写法");
          c.ok(files.includes(`${APP}/lib/dry_phone.dart`), "手机号样式只是提醒：文件应照常进提交");
          const trail = read(env, `${REVIEWS}/PA-0A-gap.md`) ?? "";
          c.has(trail, "守卫提醒（不拒绝）：手机号样式 cc_helper_app/lib/dry_phone.dart", "守卫的提醒应记进留痕");
          c.eq(trail.split("守卫提醒（不拒绝）").length - 1, 1, "守卫的提醒只应记一次");
          c.has(trail, "已撤出暂存区（仍在工作区，没有删除）：R3 docs/走查/通知栏 截图.png", "留痕应记下撤出的是哪个文件");
          c.lacks(trail, "\\345", "中文文件名不应被转义成八进制");
          c.has(read(env, LEDGER) ?? "", "- 〔待定〕守卫提醒（不拒绝）：手机号样式 cc_helper_app/lib/dry_phone.dart", "守卫的提醒应挂进总账的待定事项");
          for (const one of leftovers) c.ok((await env.read(one)) !== null, `守卫只撤出暂存区，${one} 应还在工作区里`);
          // 评审：两位评审员各提一条，并行派出；修订员处理后两位复核，再由没参与过的确认员逐条确认。
          c.ok(
            openedAt(env, "正确性评审员·PA-0A-gap") >= 0 &&
              openedAt(env, "测试有效性评审员·PA-0A-gap") > openedAt(env, "正确性评审员·PA-0A-gap") &&
              closedAt(env, "正确性评审员·PA-0A-gap") > openedAt(env, "测试有效性评审员·PA-0A-gap"),
            "两位评审员应并行派出：第二位派出在第一位收尾之前",
          );
          // 工单里有几步就换几名施工员（这里是已确认工单里的 8 步），全部做完才轮到评审。
          const builders = Array.from({ length: 8 }, (one, at) => `施工员·PA-0A-gap·第${at + 1}步`);
          c.eq(
            agentsOf(env),
            [
              ...builders,
              "正确性评审员·PA-0A-gap",
              "测试有效性评审员·PA-0A-gap",
              "修订员·PA-0A-gap",
              "正确性评审员·PA-0A-gap·复核",
              "测试有效性评审员·PA-0A-gap·复核",
              "确认员·PA-0A-gap",
              fixers[0],
              cleaners[0]?.name,
            ],
            "子代理派出的先后",
          );
          c.eq(cardOf(env, "正确性评审员·PA-0A-gap")?.result, "意见 1 条", "看板上评审员的结果应写明意见条数");
          c.has(cardOf(env, "确认员·PA-0A-gap")?.result ?? "", "核对了 2 条，判定已关闭 2 条", "看板上确认员的结果应写明核对与关闭的条数");
          c.eq(cardOf(env, "施工员·PA-0A-gap·第1步")?.task, "第 1/8 步：settings_store.dart 新增 SettingsPrefKeys.toolFavorites（推荐 'cc_helper.tool_favorites'，实现时 grep 确认无冲突），插在 devToolsHidden 后，注释写明仅收藏区展示态、不进备份信封/清空槽…[已截断，原长 160 字符]", "看板上施工员的任务应写明第几步与步骤标题");
          c.has(trail, "## 第 1 轮修订", "留痕应有修订轮");
          c.has(trail, "## 第三方确认（第 1 次）", "留痕应有第三方确认");
          c.has(asks(env, /^确认员·PA-0A-gap$/)[0]?.prompt ?? "", "无（评审员复核认为都已关闭；请仍逐条独立确认，不要采信）", "第三方确认员应知道评审员的复核结论，并且不被它带着走");
        },
      },
      {
        ...run("PA-0B", { serial: 2 }),
        holes: {
          "开工条件不满足怎么办": [
            async ({ env }) => {
              for (const one of ["docs/shot.png", "docs/走查/通知栏 截图.png", "outside/scope.txt"]) await env.remove(one);
              return { action: "retry", note: "上一批留下的截图和范围外文件已经收走" };
            },
          ],
        },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0B", { holes: ["开工条件不满足怎么办"] });
          c.has(env.holeLog[0]?.prompt ?? "", "工作区不干净：", "停下时应说明是工作区不干净");
          c.has(env.holeLog[0]?.prompt ?? "", "docs/shot.png", "停下时应列出挡路的文件");
          c.has(read(env, LEDGER) ?? "", "｜开工条件不满足怎么办｜处置：retry｜上一批留下的截图和范围外文件已经收走", "总账里的等人记录");
          c.eq(agentsOf(env)[0], "合并复核员·PA-0B", "工作区干净之后才派第一个子代理");
        },
      },
    ],
  },
  {
    id: "batch-gate-stuck",
    title: "门禁修不好：连停三次后停止运行，改动留在工作区；场外清场后再开同一批，从开工盘点重查，带上此前的停等记录重做并落地",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1A", { serial: 1 }),
        prepare: landed(["PA-0A", "PA-0A-gap", "PA-0B", "PA-0B-gap", "PA-0C", "PA-0C-gap", "PA-0D", "PA-0D-gap"]),
        holes: {
          "门禁或检查过不去怎么办": [
            REMEDY("retry", "再试一次"),
            REMEDY("retry", "再试一次"),
            captureTrail(REMEDY("retry", "再试一次"), gateStuckTrail, "PA-1A"),
          ],
        },
        ask: askWith([
          [/^施工员·PA-1A·第1步$/, (context) => stepWith(context, setFailure("check", 999))],
          [/^门禁修理工·PA-1A·第\d+号$/, () => STUBBORN],
        ]),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-1A", "PA-1A 的门禁「完整检查」停下超过两次仍要求重试，停止运行。");
          c.eq(holeNames(env), ["门禁或检查过不去怎么办", "门禁或检查过不去怎么办", "门禁或检查过不去怎么办"], "停下等人的顺序");
          c.eq(names(env, /^门禁修理工·PA-1A·第\d+号$/).length, 9, "三次停下之间各修三轮");
          c.eq(cardOf(env, "完整检查（npm run check，通常七分钟上下）")?.status, "没做成", "没过的检查命令在看板上应是「没做成」");
          // 停下等人那一刻，门禁各轮与修理工做过什么已经在磁盘上的留痕里：用户要对着它决定重试还是停下。
          hasAtPause(c, gateStuckTrail, env, "- 门禁：完整检查：未通过（第 1 轮）", "停下那一刻留痕里应有门禁各轮");
          hasAtPause(c, gateStuckTrail, env, "- 门禁：  修理工第 3 轮：没修好（空跑桩）", "停下那一刻留痕里应有修理工做过什么");
          c.ok(!subjects(env, "HEAD").some((one) => one.startsWith("[PA-1A] ")), "没过门禁的批次不应有提交");
          c.has(read(env, LEDGER) ?? "", "｜PA-1A｜门禁或检查过不去怎么办｜处置：retry｜再试一次", "总账里的等人记录");
          c.ok(subjects(env, "HEAD").includes("[PA-ledger] 总账：PA-1A 未完成"), "总账的最后状态应提交");
          c.ok(!subjects(env, "origin/main").includes("[PA-ledger] 总账：PA-1A 未完成"), "这一批没落地，总账提交不推送");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
          c.ok((env.result?.notCovered ?? []).some((one) => one.includes("工作区里留有未完成的改动")), "未覆盖清单应说明工作区留有改动");
          c.ok(gitOk(env, ["status", "--porcelain"]).includes("dryrun_feature_PA-1A.dart"), "施工员的改动应原样留在工作区");
          c.eq(env.artifacts.some((one) => one.kind === "file" && one.id === "review-trail"), true, "没做完也要发布评审留痕");
        },
      },
      {
        ...run("PA-1A", { serial: 2 }),
        holes: {
          "开工条件不满足怎么办": [
            async ({ env }) => {
              clearWorkspace(env);
              return { action: "retry", note: "上一轮没做完的改动已经场外收走" };
            },
          ],
        },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-1A", { holes: ["开工条件不满足怎么办"] });
          c.has(env.holeLog[0]?.prompt ?? "", "工作区不干净：", "停下时应说明是工作区不干净");
          c.has(env.holeLog[0]?.prompt ?? "", "dryrun_feature_PA-1A.dart", "停下时应点名上一轮留下的文件");
          c.has(read(env, LEDGER) ?? "", "｜开工条件不满足怎么办｜处置：retry｜上一轮没做完的改动已经场外收走", "总账里的等人记录");
          c.has(read(env, LEDGER) ?? "", "｜PA-1A｜门禁或检查过不去怎么办｜处置：retry｜再试一次", "上一轮的停等记录应接回来");
          c.eq(names(env, /^门禁修理工/), [], "重做时门禁一次过，不应再有修理工");
          const trail = read(env, `${REVIEWS}/PA-1A.md`) ?? "";
          c.has(trail, "运行编号 dwfrun-batch0001", "留痕应带上上一轮的编号");
          c.has(trail, "此前运行留下的记录，原样保留", "上一轮的留痕应接在后面");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：PA-1A 未完成").length, 1, "上一轮留在本地的总账提交随这一批推上去");
        },
      },
    ],
  },

  {
    id: "batch-review-deadlock",
    title: "评审意见关不掉：接受后带着未关闭的意见落地并逐条进发现；再修一轮之后仍没关的回来再问（停止 / 接受 / 再要一轮定点再修，定点之后仍没关的如实停下），不替用户决定接受",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1B", { serial: 1 }),
        prepare: landed(["PA-0A", "PA-0A-gap", "PA-0B", "PA-0B-gap", "PA-0C", "PA-0C-gap", "PA-0D", "PA-0D-gap", "PA-1A"]),
        holes: { "评审意见关不掉怎么办": [captureTrail(REMEDY("accept", "这两条留到以后处理"), deadlockFirstTrail, "PA-1B")] },
        ask: stubbornReview("PA-1B"),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-1B", { holes: ["评审意见关不掉怎么办"] });
          c.has(env.holeLog[0]?.prompt ?? "", "批次 PA-1B：评审修了多轮，第三方确认后仍有未关闭的或新发现的问题。", "停下时应说明是哪一批、为什么停下");
          c.eq(names(env, /^确认员·PA-1B/), ["确认员·PA-1B", "确认员·PA-1B·二"], "两任确认员都说没关才停下等人");
          const open = env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭"));
          c.eq(open.map((one) => one.what), ["评审意见未关闭：空跑桩意见 C1", "评审意见未关闭：空跑桩意见 T1"], "经同意暂不关闭的意见应逐条进发现");
          c.eq(open.map((one) => one.status), ["unconfirmed", "unconfirmed"], "暂不关闭的意见不算已确认");
          c.has(rowsOf(env)["PA-1B"] ?? "", "2 条评审意见经同意暂不关闭", "PA-1B 行说明");
          c.has(read(env, `${REVIEWS}/PA-1B.md`) ?? "", "## 经用户同意暂时不关闭的意见", "PA-1B 留痕");
          // 第一次停下等人那一刻，两轮第三方确认的结论已经在磁盘上的留痕里：用户要看着它们决定接受还是再修一轮。
          hasAtPause(c, deadlockFirstTrail, env, "## 第三方确认（第 2 次）", "第一次停下那一刻留痕里应有两轮第三方确认的结论");
          c.has(read(env, LEDGER) ?? "", "｜PA-1B｜评审意见关不掉怎么办｜处置：accept｜这两条留到以后处理", "总账里的等人记录");
        },
      },
      {
        ...run("PA-2A", { serial: 2 }),
        prepare: async (env) => clearWorkspace(env),
        // 两次停下是两个等人点：第一次停下时给的「再修一轮」，不会被第二次停下再执行一遍。
        holes: {
          "评审意见关不掉怎么办": [captureTrail(REMEDY("retry", "换人再修一轮"), deadlockFirstTrail, "PA-2A")],
          "再修一轮后意见仍没关怎么办": [captureTrail(REMEDY("stop", "先停下来我自己看代码"), deadlockSecondTrail, "PA-2A")],
        },
        ask: stubbornReview("PA-2A"),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-2A", "PA-2A 评审意见关不掉：再修一轮后仍有 2 条没关——先停下来我自己看代码");
          c.eq(holeNames(env), ["评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办"], "停下等人的顺序：再修一轮之后又停一次");
          c.has(env.holeLog[1]?.prompt ?? "", "换新的修订员与确认员又修了一轮，仍有未关闭的或新发现的问题。", "第二次停下时应说明已经再修过一轮");
          c.has(env.holeLog[1]?.prompt ?? "", "retry（定点再修一轮", "第二次停下时应提供定点再修一轮");
          c.ok(isBoundary(firstCommandAfterHole(env, "评审意见关不掉怎么办"), "review:"), "第一个等人点答「再修一轮」之后、派人之前应先关回放缓存");
          c.eq(names(env, /^确认员·PA-2A/), ["确认员·PA-2A", "确认员·PA-2A·二", "确认员·PA-2A·三"], "再修一轮之后由新的确认员再看一次");
          // 原修订员三次（两轮修订各一次、第一任确认员说没关后再处理一次），再修一轮换新的修订员一次。
          c.eq(names(env, /^修订员·PA-2A/), ["修订员·PA-2A", "修订员·PA-2A", "修订员·PA-2A", "修订员·PA-2A·二"], "再修一轮由新的修订员做");
          c.ok(!subjects(env, "HEAD").some((one) => one.startsWith("[PA-2A] ")), "没过确认的批次不应有提交");
          c.ok(!subjects(env, "origin/main").some((one) => one === "[PA-ledger] 总账：PA-2A 未完成"), "这一批没落地，总账提交不推送");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
          c.ok(gitOk(env, ["status", "--porcelain"]).includes("dryrun_feature_PA-2A.dart"), "施工员的改动应原样留在工作区");
          const trail = read(env, `${REVIEWS}/PA-2A.md`) ?? "";
          c.has(trail, "## 追加一轮修订与确认", "再修那一轮的修订与确认要落盘");
          hasAtPause(c, deadlockFirstTrail, env, "## 第三方确认（第 2 次）", "第一次停下那一刻留痕里应有两轮第三方确认的结论");
          // 第二次停下等人那一刻，再修那一轮的修订与新的确认已经在磁盘上的留痕里。
          hasAtPause(c, deadlockSecondTrail, env, "## 追加一轮修订与确认", "第二次停下那一刻留痕里应有再修一轮的修订与确认");
          c.lacks(trail, "## 经用户同意暂时不关闭的意见", "用户选的是停止：没关的意见不能被写成「经同意暂不关闭」");
          c.eq(env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭")).length, 0, "停下时意见原样留着，不算暂不关闭");
        },
      },
      {
        ...run("PA-2B", { serial: 3 }),
        // 上一轮停在 PA-2A，那一批没有落地：场外收走没做完的改动，再把它落掉，下一批的前序才齐。
        prepare: async (env) => {
          await clearWorkspace(env);
          await landed(["PA-2A"])(env);
        },
        holes: {
          "评审意见关不掉怎么办": [REMEDY("retry", "换人再修一轮")],
          "再修一轮后意见仍没关怎么办": [REMEDY("accept", "修不动了，先这样")],
        },
        ask: stubbornReview("PA-2B"),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-2B", { holes: ["评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办"] });
          c.has(
            read(env, LEDGER) ?? "",
            "｜PA-2B｜再修一轮后意见仍没关怎么办｜处置：accept｜修不动了，先这样",
            "总账里的等人记录：第二次停下记在它自己的等人点上",
          );
          c.eq(names(env, /^修订员·PA-2B/), ["修订员·PA-2B", "修订员·PA-2B", "修订员·PA-2B", "修订员·PA-2B·二"], "先按用户决定再修一轮");
          c.has(rowsOf(env)["PA-2B"] ?? "", "2 条评审意见经同意暂不关闭", "再修后仍没关、用户选了接受：记成经同意暂不关闭");
          c.eq(env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭")).map((one) => one.status), ["unconfirmed", "unconfirmed"], "接受不等于关闭");
          c.has(read(env, `${REVIEWS}/PA-2B.md`) ?? "", "- 原因：再修一轮后仍未关闭；修不动了，先这样", "留痕应写明是再修一轮之后接受的");
        },
      },
      {
        ...run("PA-3A", { serial: 4 }),
        holes: {
          "评审意见关不掉怎么办": [REMEDY("retry", "换人再修一轮")],
          "再修一轮后意见仍没关怎么办": [REMEDY("retry", TAIL_DIRECTIVES)],
          "定点再修后意见仍没关怎么办": [captureTrail(REMEDY("stop", "先停下来我自己看代码"), deadlockThirdTrail, "PA-3A")],
        },
        ask: stubbornReview("PA-3A"),
        verify: async (c, env) => {
          // 第二次停下还能再要一轮定点再修（换一组新的人，按处置说明修）；定点之后仍没关的停下第三次，这里不再提供「再修一轮」，
          // 用户选停止就如实停下。
          expectNotDone(c, env, "PA-3A", "PA-3A 评审意见关不掉：定点再修一轮后仍有 2 条没关——先停下来我自己看代码");
          c.eq(holeNames(env), ["评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办", "定点再修后意见仍没关怎么办"], "停下等人的顺序：再修一轮、定点再修之后又停一次");
          c.has(env.holeLog[1]?.prompt ?? "", "retry（定点再修一轮", "第二次停下时应提供定点再修一轮");
          c.has(env.holeLog[2]?.prompt ?? "", "换人再修过两轮（第二轮是按处置说明的定点再修）", "第三次停下时应说明已经定点再修过一轮");
          c.lacks(env.holeLog[2]?.prompt ?? "", "retry（", "第三次停下时不再提供「再修一轮」");
          c.eq(names(env, /^修订员·PA-3A/), ["修订员·PA-3A", "修订员·PA-3A", "修订员·PA-3A", "修订员·PA-3A·二", "修订员·PA-3A·三"], "再修一轮、定点再修一轮各换一位新的修订员");
          c.eq(names(env, /^确认员·PA-3A/), ["确认员·PA-3A", "确认员·PA-3A·二", "确认员·PA-3A·三", "确认员·PA-3A·四"], "定点再修之后由又一位新的确认员再看一次");
          expectTailFix(c, env, "PA-3A");
          c.ok(isBoundary(firstCommandAfterHole(env, "评审意见关不掉怎么办"), "review:"), "第一个等人点答「再修一轮」之后、派人之前应先关回放缓存");
          c.eq(new Set(agentsOf(env)).size, agentsOf(env).length, "子代理名称不应重复");
          const trail = read(env, `${REVIEWS}/PA-3A.md`) ?? "";
          // 第三次停下等人那一刻，定点再修那一轮的修订与新的确认已经在磁盘上的留痕里。
          hasAtPause(c, deadlockThirdTrail, env, "## 定点再修一轮与确认", "第三次停下那一刻留痕里应有定点再修的修订与确认");
          c.lacks(trail, "## 经用户同意暂时不关闭的意见", "没关的意见不能被写成「经同意暂不关闭」");
          c.eq(env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭")).length, 0, "停下时意见原样留着，不算暂不关闭");
          c.has(read(env, LEDGER) ?? "", "｜PA-3A｜定点再修后意见仍没关怎么办｜处置：stop｜先停下来我自己看代码", "总账里的等人记录：第三次停下记在它自己的等人点上");
        },
      },
    ],
  },
  {
    id: "batch-review-tail",
    title: "定点再修一轮：第二次停下仍要再修时换一组新的人、按处置说明只修点名的意见，修完全关就落地；定点后仍没关、用户选接受，记成经同意暂不关闭并写明是定点再修之后",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-2A", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 10)),
        holes: {
          "评审意见关不掉怎么办": [REMEDY("retry", "换人再修一轮")],
          "再修一轮后意见仍没关怎么办": [REMEDY("retry", TAIL_DIRECTIVES)],
        },
        ask: stubbornUntilTail("PA-2A"),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-2A", { holes: ["评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办"] });
          c.eq(names(env, /^修订员·PA-2A/), ["修订员·PA-2A", "修订员·PA-2A", "修订员·PA-2A", "修订员·PA-2A·二", "修订员·PA-2A·三"], "再修一轮、定点再修一轮各换一位新的修订员");
          c.eq(names(env, /^确认员·PA-2A/), ["确认员·PA-2A", "确认员·PA-2A·二", "确认员·PA-2A·三", "确认员·PA-2A·四"], "定点再修之后由又一位新的确认员确认，它认可关闭");
          expectTailFix(c, env, "PA-2A");
          c.ok(isBoundary(firstCommandAfterHole(env, "评审意见关不掉怎么办"), "review:"), "第一个等人点答「再修一轮」之后、派人之前应先关回放缓存");
          c.has(asks(env, /^确认员·PA-2A·四$/)[0]?.prompt ?? "", '"id":"T1"', "定点再修之后的确认员应对着原来没关的意见核对");
          c.eq(env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭")).length, 0, "定点再修后关掉了：没有意见被接受");
          const trail = read(env, `${REVIEWS}/PA-2A.md`) ?? "";
          c.has(trail, "- C1：已关闭", "定点再修之后 C1 应关闭");
          c.has(trail, "- T1：已关闭", "定点再修之后 T1 应关闭");
          c.lacks(trail, "## 经用户同意暂时不关闭的意见", "定点再修后关掉了：没有意见被接受");
          c.has(read(env, LEDGER) ?? "", `｜PA-2A｜再修一轮后意见仍没关怎么办｜处置：retry｜${TAIL_DIRECTIVES}`, "总账里的等人记录：第二次停下应带上处置说明");
        },
      },
      {
        ...run("PA-2B", { serial: 2 }),
        holes: {
          "评审意见关不掉怎么办": [REMEDY("retry", "换人再修一轮")],
          "再修一轮后意见仍没关怎么办": [REMEDY("retry", TAIL_DIRECTIVES)],
          "定点再修后意见仍没关怎么办": [REMEDY("accept", "修不动了，先这样")],
        },
        ask: stubbornReview("PA-2B"),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-2B", { holes: ["评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办", "定点再修后意见仍没关怎么办"] });
          expectTailFix(c, env, "PA-2B");
          c.has(read(env, LEDGER) ?? "", "｜PA-2B｜定点再修后意见仍没关怎么办｜处置：accept｜修不动了，先这样", "总账里的等人记录：第三次停下记在它自己的等人点上");
          c.has(rowsOf(env)["PA-2B"] ?? "", "2 条评审意见经同意暂不关闭", "定点再修后仍没关、用户选了接受：记成经同意暂不关闭");
          c.eq(env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭")).map((one) => one.status), ["unconfirmed", "unconfirmed"], "接受不等于关闭");
          c.has(read(env, `${REVIEWS}/PA-2B.md`) ?? "", "- 原因：定点再修后仍未关闭；修不动了，先这样", "留痕应写明是定点再修之后接受的");
        },
      },
    ],
  },
  {
    id: "batch-review-handled",
    title: "定点再修后仍有没关的：停下第三次，主会话在场外直接处理之后由没参与过的收尾核对员只读复核——全关才进门禁落地，处理这件事要进总账；核对仍说没关就结束运行，不进门禁、不再问",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-2B", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 11)),
        holes: {
          "评审意见关不掉怎么办": [REMEDY("retry", "换人再修一轮")],
          "再修一轮后意见仍没关怎么办": [REMEDY("retry", TAIL_DIRECTIVES)],
          "定点再修后意见仍没关怎么办": [REMEDY("handled", HANDLED_NOTE)],
        },
        ask: stubbornReview("PA-2B"),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-2B", { holes: ["评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办", "定点再修后意见仍没关怎么办"] });
          expectTailFix(c, env, "PA-2B");
          c.eq(names(env, /^确认员·PA-2B/), ["确认员·PA-2B", "确认员·PA-2B·二", "确认员·PA-2B·三", "确认员·PA-2B·四"], "定点再修之后的确认员仍说没关，才停下第三次");
          c.eq(names(env, /^收尾核对员·/), ["收尾核对员·PA-2B·一"], "主会话处理之后由一位没参与过的收尾核对员复核");
          const check = asks(env, /^收尾核对员·PA-2B·一$/)[0]?.prompt ?? "";
          c.has(check, "主会话在运行停下时直接处理了一批评审意见（不是修订员做的）", "收尾核对员应知道这些意见是主会话直接处理的");
          c.has(check, `处理说明（主会话直接处理，逐条对应意见编号）：${HANDLED_NOTE}`, "收尾核对员应拿到主会话写下的处理说明");
          c.has(check, '"id":"T1"', "收尾核对员应对着原来没关的意见核对");
          c.ok(isBoundary(firstCommandAfterHole(env, "定点再修后意见仍没关怎么办"), "residual:"), "第三个等人点答「主会话已处理」之后、派人之前应先关回放缓存");
          c.eq(env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭")).length, 0, "收尾核对认可关闭：没有意见被接受");
          const trail = read(env, `${REVIEWS}/PA-2B.md`) ?? "";
          c.has(trail, "## 收尾核对（主会话处理剩余意见）", "收尾核对的结论要落盘");
          c.has(trail, `- 处理说明：${HANDLED_NOTE}`, "留痕应记下主会话的处理说明");
          c.has(
            read(env, LEDGER) ?? "",
            `〔待定〕PA-2B：评审意见定点再修一轮后仍有 2 条没关（C1、T1），在「定点再修后意见仍没关怎么办」停下时由主会话直接处理——${HANDLED_NOTE}`,
            "主会话在场外处理过剩余意见这件事要进总账待定项",
          );
          c.has(read(env, LEDGER) ?? "", `｜PA-2B｜定点再修后意见仍没关怎么办｜处置：handled｜${HANDLED_NOTE}`, "总账里的等人记录：第三次停下记在它自己的等人点上");
        },
      },
      {
        ...run("PA-3A", { serial: 2 }),
        holes: {
          "评审意见关不掉怎么办": [REMEDY("retry", "换人再修一轮")],
          "再修一轮后意见仍没关怎么办": [REMEDY("retry", TAIL_DIRECTIVES)],
          "定点再修后意见仍没关怎么办": [REMEDY("handled", "主会话自认为补齐了")],
        },
        // 每一任确认员（含定点再修之后那位）和收尾核对员都说没关。
        ask: askWith([
          [/^正确性评审员·PA-3A/, () => REVIEW(FINDING("C1"))],
          [/^测试有效性评审员·PA-3A/, () => REVIEW(FINDING("T1"))],
          [/^(确认员|收尾核对员)·PA-3A/, stillOpen],
        ]),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-3A", "PA-3A 评审意见关不掉：定点再修一轮后仍有 2 条没关，主会话处理、收尾核对员复核后仍有 2 条没关或新发现——主会话自认为补齐了");
          c.eq(holeNames(env), ["评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办", "定点再修后意见仍没关怎么办"], "停下等人的顺序：收尾核对没过不再问第四次");
          c.eq(checkRuns(env), 0, "收尾核对仍说没关：不应进门禁，也不应再问第四次");
          c.eq(names(env, /^收尾核对员·/), ["收尾核对员·PA-3A·一"], "收尾核对只做一次");
          c.ok(!subjects(env, "HEAD").some((one) => one.startsWith("[PA-3A] ")), "没过收尾核对的批次不应有提交");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
          c.lacks(read(env, `${REVIEWS}/PA-3A.md`) ?? "", "## 经用户同意暂时不关闭的意见", "主会话处理过不等于用户接受：没关的意见不能被写成「经同意暂不关闭」");
        },
      },
    ],
  },
  {
    id: "batch-resume-stops",
    title: "接上前身缓存的续跑运行收尾：整份重写总账之前先关回放缓存，把已提交版本里有、这次启动没读到的停等记录按时间补回（处置说明带换行的整条补，排在这次运行自己开工时那一条的前面）并回读核对，回放阶段留下的「回读不一致」不带进最终报告；从头开始的运行里回读不一致照常进未覆盖清单",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1B", { serial: 1, resumedFrom: "dwfrun-batch0000" }),
        prepare: async (env) => {
          await landed(ORDER.slice(0, 9))(env);
          // 接续运行的两种现场在夹具里造不出来，由执行器在命令上拦（harness.mjs 的 resumedRunFacts）。
          await env.updateState((state) => {
            state.committedStops = [LOST_STOP];
            state.corruptLedgerReads = 1;
            // 开工时本机被占着：这次运行自己也停一次、记下一条时间更晚的停等记录，收尾补回的那条该排在它前面。
            state.busyMode = "forever";
          });
        },
        holes: { "开工条件不满足怎么办": [HEAL_AND_RETRY("别的会话的构建结束了")] },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-1B", { holes: ["开工条件不满足怎么办"] });
          const ledger = read(env, LEDGER) ?? "";
          c.eq(ledger.split(LOST_STOP).length - 1, 1, "收尾应补回已提交版本里有、这次运行没读到的停等记录（恰好一条，带续行）");
          c.eq(ledger.split("\n").filter((one) => one.trim() === "## 停下来等人的记录").length, 1, "补回之后总账里停等记录一节的标题应恰好一个");
          const section = ledger.includes("## 停下来等人的记录") ? ledger.slice(ledger.indexOf("## 停下来等人的记录")).split("\n").filter((one) => one.startsWith("- ")) : [];
          const at = section.indexOf(LOST_STOP.split("\n")[0]);
          c.ok(at >= 0 && (at === 0 || section[at - 1].slice(2, 21) <= LOST_STAMP) && (at + 1 >= section.length || section[at + 1].slice(2, 21) >= LOST_STAMP), "补回的记录应按时间插在该在的位置");
          // 这次运行开工时自己也停过一次（时间更晚）：补回的前身那条应排在它前面，不能一律接在最后。
          const own = section.findIndex((one) => one.includes("｜开工条件不满足怎么办｜"));
          c.ok(at >= 0 && own > at, "补回的那条应排在这次运行自己的停等记录之前");
          c.lacks(env.result.notCovered.join("\n"), "总账写盘后未能完整回读核对", "接续运行收尾后不应带着回放阶段留下的回读不一致");
          c.lacks(env.result.notCovered.join("\n"), "总账整份重写后丢了", "收尾回读核对不应报停等记录丢失");
          c.has(read(env, `${REVIEWS}/PA-1B.md`) ?? "", "运行编号 dwfrun-batch0001（接续自 dwfrun-batch0000）", "留痕应写明接续自哪一次运行");
          // 收尾（「更新总账并交付」）开始之后的第一条世界步骤就是关回放缓存：读已提交版本与后面的整份重写都真做。
          const closing = env.timeline.findIndex((one) => one.kind === "phase" && one.name === "更新总账并交付");
          c.ok(isBoundary(env.commands.find((one) => one.at > closing), "wrap:"), "收尾整份重写之前应先关回放缓存");
          c.ok(env.commands.some((one) => one.cmd === "git" && one.at > closing && one.args.at(-1) === `HEAD:${LEDGER}`), "收尾应从已提交的版本读停等记录");
        },
      },
      {
        ...run("PA-2A", { serial: 2 }),
        // 从头开始的运行：状态文件是跨轮共用的，上一轮设的「已提交的停等记录」要撤掉。
        prepare: (env) =>
          env.updateState((state) => {
            state.corruptLedgerReads = 1;
            state.committedStops = [];
          }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-2A");
          c.has(env.result.notCovered.join("\n"), "总账写盘后未能完整回读核对：总账回读内容与写入不一致", "从头开始的运行里，回读不一致应照常进未覆盖清单");
        },
      },
    ],
  },
  {
    id: "batch-stop-continuation",
    title: "处置说明里带换行的停等记录：停下之后场外清场、再开同一批，启动时读回来的是完整的一条（续行跟着首行走），收尾从已提交的版本补回时不重复——开工后与落地时总账里都恰好一条、续行还在",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1B", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 9)),
        holes: { "评审意见关不掉怎么办": [REMEDY("stop", MULTILINE_NOTE)] },
        ask: stubbornReview("PA-1B"),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-1B", "PA-1B 评审意见关不掉：先停下来我自己看代码");
          c.has(read(env, LEDGER) ?? "", `｜PA-1B｜评审意见关不掉怎么办｜处置：stop｜${MULTILINE_NOTE}`, "停下时总账里的等人记录应带着续行");
          c.ok(subjects(env, "HEAD").includes("[PA-ledger] 总账：PA-1B 未完成"), "总账的最后状态应提交");
        },
      },
      {
        ...run("PA-1B", { serial: 2 }),
        holes: {
          "开工条件不满足怎么办": [
            async ({ env }) => {
              clearWorkspace(env);
              return { action: "retry", note: "上一轮没做完的改动已经场外收走" };
            },
          ],
        },
        // 开工后头一次派人之前记下总账：上一轮的停等记录此时已从磁盘读回内存、随总账重新写盘。
        ask: async (context) => {
          if (!startupLedger.has(context.env)) startupLedger.set(context.env, read(context.env, LEDGER) ?? "");
          return undefined;
        },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-1B", { holes: ["开工条件不满足怎么办"] });
          const head = "｜PA-1B｜评审意见关不掉怎么办｜处置：stop｜先停下来我自己看代码";
          const startup = startupLedger.get(env) ?? "";
          c.eq(startup.split(head).length - 1, 1, "开工后头一次派人之前，总账里这条停等记录应恰好一条");
          c.has(startup, `｜PA-1B｜评审意见关不掉怎么办｜处置：stop｜${MULTILINE_NOTE}`, "启动时读回来的停等记录应带着续行");
          const ledger = read(env, LEDGER) ?? "";
          c.eq(ledger.split(head).length - 1, 1, "收尾补回之后，总账里这条停等记录应恰好一条");
          c.has(ledger, `｜PA-1B｜评审意见关不掉怎么办｜处置：stop｜${MULTILINE_NOTE}`, "落地时总账里的停等记录应带着续行");
          c.lacks(env.result.notCovered.join("\n"), "总账整份重写后丢了", "收尾回读核对不应报停等记录丢失");
          c.eq(ledger.split("\n").filter((one) => one.trim() === "## 停下来等人的记录").length, 1, "停等记录一节的标题应恰好一个");
        },
      },
    ],
  },
  {
    id: "batch-merge-tail",
    title: "合并批的定点再修：第二次停下仍要再修时换新的冲突解决员与合并确认员，按处置说明修；新的合并确认员被问到时，定点再修的改动已经在暂存区",
    fixture: { conflict: true, seed: true },
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0A", { serial: 1 }),
        holes: {
          "评审意见关不掉怎么办": [REMEDY("retry", "换人再修一轮")],
          "再修一轮后意见仍没关怎么办": [REMEDY("retry", MERGE_TAIL_DIRECTIVES)],
        },
        ask: askWith([
          [/^合并复核员·PA-0A$/, () => ({ findings: [FINDING("M1")], checkedFiles: [SHARED], countsVerified: true, countsNote: "空跑桩", benignSuspects: [], notChecked: [] })],
          // 两轮修订各由一位解决员往冲突文件里补一行，三任确认员都说没关；再修一轮、定点再修一轮各换一位新的解决员。
          [/^冲突解决员·PA-0A$/, (context) => (context.nth === 2 ? fixWithMark(context, MERGE_FIX_MARK_1) : undefined)],
          [/^冲突解决员·PA-0A·续$/, (context) => fixWithMark(context, MERGE_FIX_MARK_2)],
          [/^冲突解决员·PA-0A·二$/, (context) => fixWithMark(context, MERGE_FIX_MARK_AGAIN)],
          [/^冲突解决员·PA-0A·三$/, (context) => fixWithMark(context, MERGE_FIX_MARK_TAIL)],
          [/^合并确认员·PA-0A$/, notClosed("M1")],
          [/^合并确认员·PA-0A·二$/, notClosed("M1")],
          [/^合并确认员·PA-0A·三$/, notClosed("M1")],
          // 定点再修之后那位新的确认员认可关闭（走默认演技），被问到之前先记下那一刻的暂存区。
          [/^合并确认员·PA-0A·四$/, captureAtConfirm(() => undefined, mergeTailStaged, MERGE_FIX_MARK_TAIL)],
        ]),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0A", { holes: ["评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办"] });
          c.eq(names(env, /^冲突解决员·PA-0A/), ["冲突解决员·PA-0A", "冲突解决员·PA-0A", "冲突解决员·PA-0A·续", "冲突解决员·PA-0A·二", "冲突解决员·PA-0A·三"], "再修一轮、定点再修一轮各换一位新的解决员");
          c.eq(names(env, /^合并确认员·PA-0A/), ["合并确认员·PA-0A", "合并确认员·PA-0A·二", "合并确认员·PA-0A·三", "合并确认员·PA-0A·四"], "三任确认员都说没关才停下第二次；定点再修后由又一位新的确认员确认");
          expectStagedBeforeConfirm(c, mergeTailStaged, env, MERGE_FIX_MARK_TAIL);
          c.has(asks(env, /^冲突解决员·PA-0A·三$/)[0]?.prompt ?? "", `处置说明：\n${MERGE_TAIL_DIRECTIVES}`, "定点再修的冲突解决员应拿到停下时写进处置说明的每条怎么处理");
          c.ok(isBoundary(firstCommandAfterHole(env, "再修一轮后意见仍没关怎么办"), "again:"), "第二个等人点答「再修一轮」之后、派人之前应先关回放缓存");
          const trail = read(env, `${REVIEWS}/PA-0A.md`) ?? "";
          c.has(trail, "## 定点再修一轮与确认", "定点再修那一轮的修订与确认要落盘");
          c.has(trail, `- 处置说明：${MERGE_TAIL_DIRECTIVES}`, "留痕应记下定点再修依据的处置说明");
          c.has(trail, "- M1：已关闭", "定点再修之后 M1 应关闭");
          c.lacks(trail, "## 经用户同意暂时不关闭的意见", "定点再修后关掉了：没有意见被接受");
          c.eq(env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭")).length, 0, "关掉了的意见不应进发现");
          c.has(read(env, LEDGER) ?? "", `｜PA-0A｜再修一轮后意见仍没关怎么办｜处置：retry｜${MERGE_TAIL_DIRECTIVES}`, "总账里的等人记录");
          for (const mark of [MERGE_FIX_MARK_1, MERGE_FIX_MARK_2, MERGE_FIX_MARK_AGAIN, MERGE_FIX_MARK_TAIL]) c.has(gitOk(env, ["show", `origin/main:${SHARED}`]), mark, "各轮的补记都应随合并提交落地");
        },
      },
    ],
  },
  {
    id: "batch-merge-conflict",
    title: "合并批有文本冲突：解决员先偷懒、逐行审计报硬伤后才解，独立复核提意见再处理；复核员第一次没给出有效结果时原样重试",
    fixture: { conflict: true, seed: true },
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0A", { serial: 1 }),
        ask: askWith([
          // 第一轮偷懒不解：暂存后冲突标记进了暂存区，审计报硬伤，第二轮才解。第三次是处理复核意见 M1：往冲突文件里补一行，不暂存。
          [
            /^冲突解决员·PA-0A$/,
            (context) => {
              if (context.nth === 1) return { resolutions: [], counts: "还没解（空跑桩）", deviations: [], changedFiles: [] };
              return context.nth === 3 ? fixWithMark(context, MERGE_FIX_MARK) : undefined;
            },
          ],
          [/^合并复核员·PA-0A$/, () => ({ findings: [FINDING("M1")], checkedFiles: [SHARED], countsVerified: true, countsNote: "空跑桩", benignSuspects: [], notChecked: [] })],
          // 第一次提问模拟网络中断：脚本应原样重试，而不是让整次运行出错。两次提问之前都先记下那一刻的暂存区。
          [
            /^合并确认员·PA-0A$/,
            captureAtConfirm((context) => {
              if (context.nth === 1) throw new Error("network_error: 空跑桩模拟的网络中断");
              return undefined;
            }, mergeFixStaged, MERGE_FIX_MARK),
          ],
        ]),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0A");
          // 三次：第一轮偷懒没解；逐行审计报硬伤后第二轮；独立复核提了 M1，修订仍由同一个解决员做。
          const solver = asks(env, /^冲突解决员·PA-0A$/);
          c.eq(solver.length, 3, "冲突解决员应被叫三次（没解 → 审计报硬伤 → 处理复核意见）");
          c.has(solver[0]?.prompt ?? "", `冲突文件：${CJK_PATH}。`, "第一轮提示里的冲突文件应是真实中文路径");
          c.ok((solver[1]?.prompt ?? "").startsWith("流程做了逐行审计，结果还有问题"), "第二轮提示应带着审计结果");
          c.ok((solver[2]?.prompt ?? "").startsWith("独立复核对这次合并提了意见"), "第三轮提示应是处理复核意见");
          const trail = read(env, `${REVIEWS}/PA-0A.md`) ?? "";
          c.has(trail, "## 合并审计", "留痕应有合并审计");
          c.has(trail, CJK_PATH, "留痕里的冲突文件应是真实中文路径");
          c.lacks(trail, "\\345", "冲突文件清单不应是八进制转义的假路径");
          const merged = gitOk(env, ["show", `origin/main:${CJK_PATH}`]);
          c.ok(merged.includes("shared: p1-7") && merged.includes("shared: main"), "中文路径文件两边内容都应保留");
          c.ok(env.logs.includes("PA-0A 合并 origin/p1-7-toolbox-converge：有冲突文件 1 个，交冲突解决员。"), "日志应说明合并有冲突、交给了谁");
          c.ok(env.logs.some((one) => one.startsWith("PA-0A 合并审计发现硬伤，交回冲突解决员：")), "日志应说明审计报了硬伤");
          c.ok(env.logs.includes("PA-0A 合并复核：提出 1 条意见；口径核对一致。"), "日志应说明复核提了几条意见");
          c.eq(asks(env, /^合并确认员·PA-0A$/).length, 2, "网络中断后应原样重试一次");
          c.ok(env.logs.includes("合并确认员·PA-0A 第 1 次未给出有效结果，原样重试。"), "重试日志");
          c.eq(agentsOf(env).filter((one) => one === "合并确认员·PA-0A").length, 1, "重试不应再建一个同名子代理");
          c.eq([...cards(env).values()].filter((one) => one.role === "合并确认员·PA-0A").length, 1, "重试的是同一次派工：看板上只有一张卡");
          c.eq(cardOf(env, "合并确认员·PA-0A")?.status, "已完成", "重试成功后那张卡应是「已完成」");
          // 修订员的补记先暂存、后派人确认：确认员核对的是暂存区，它被问到时看到的应是修订后的文本。
          expectStagedBeforeConfirm(c, mergeFixStaged, env, MERGE_FIX_MARK);
          c.has(gitOk(env, ["show", `origin/main:${SHARED}`]), MERGE_FIX_MARK, "修订员的补记应随合并提交落地");
          c.has(rowsOf(env)["PA-0A"] ?? "", "冲突文件 1 个", "PA-0A 行");
        },
      },
    ],
  },
  {
    id: "batch-merge-deadlock",
    title: "合并批的评审意见两轮都关不掉：停下等人，选再修一轮后换新的解决员与确认员；新的确认员被问到时，再修的改动已经在暂存区",
    fixture: { conflict: true, seed: true },
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0A", { serial: 1 }),
        holes: { "评审意见关不掉怎么办": [REMEDY("retry", "换人再修一轮")] },
        ask: askWith([
          [/^合并复核员·PA-0A$/, () => ({ findings: [FINDING("M1")], checkedFiles: [SHARED], countsVerified: true, countsNote: "空跑桩", benignSuspects: [], notChecked: [] })],
          // 两轮修订各由一位解决员往冲突文件里补一行；两任确认员都说没关。
          [/^冲突解决员·PA-0A$/, (context) => (context.nth === 2 ? fixWithMark(context, MERGE_FIX_MARK_1) : undefined)],
          [/^冲突解决员·PA-0A·续$/, (context) => fixWithMark(context, MERGE_FIX_MARK_2)],
          [/^合并确认员·PA-0A$/, notClosed("M1")],
          [/^合并确认员·PA-0A·二$/, notClosed("M1")],
          // 再修一轮：换新的解决员补一行，新的确认员被问到之前先记下那一刻的暂存区（这次它认可关闭，走默认演技）。
          [/^冲突解决员·PA-0A·二$/, (context) => fixWithMark(context, MERGE_FIX_MARK_AGAIN)],
          [/^合并确认员·PA-0A·三$/, captureAtConfirm(() => undefined, mergeAgainStaged, MERGE_FIX_MARK_AGAIN)],
        ]),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0A", { holes: ["评审意见关不掉怎么办"] });
          c.has(env.holeLog[0]?.prompt ?? "", "批次 PA-0A：合并复核修了多轮，第三方确认后仍有未关闭的或新发现的问题。", "停下时应说明是哪一批、为什么停下");
          c.eq(names(env, /^冲突解决员·PA-0A/), ["冲突解决员·PA-0A", "冲突解决员·PA-0A", "冲突解决员·PA-0A·续", "冲突解决员·PA-0A·二"], "解冲突、处理复核意见各一次，第二轮换人，再修一轮再换人");
          c.eq(names(env, /^合并确认员·PA-0A/), ["合并确认员·PA-0A", "合并确认员·PA-0A·二", "合并确认员·PA-0A·三"], "两轮都没关才停下等人；再修一轮后由新的确认员再看一次");
          expectStagedBeforeConfirm(c, mergeAgainStaged, env, MERGE_FIX_MARK_AGAIN);
          const trail = read(env, `${REVIEWS}/PA-0A.md`) ?? "";
          c.has(trail, "## 追加一轮修订与确认", "再修那一轮的修订与确认要落盘");
          c.has(trail, "- M1：已关闭", "再修一轮之后 M1 应关闭");
          c.lacks(trail, "## 经用户同意暂时不关闭的意见", "再修后关掉了：没有意见被接受");
          c.eq(env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭")).length, 0, "关掉了的意见不应进发现");
          c.has(read(env, LEDGER) ?? "", "｜PA-0A｜评审意见关不掉怎么办｜处置：retry｜换人再修一轮", "总账里的等人记录");
          for (const mark of [MERGE_FIX_MARK_1, MERGE_FIX_MARK_2, MERGE_FIX_MARK_AGAIN]) c.has(gitOk(env, ["show", `origin/main:${SHARED}`]), mark, "各轮的补记都应随合并提交落地");
        },
      },
    ],
  },
  {
    id: "batch-merge-fail",
    title: "合并本身没能开始：场外处理后重取重合；一直开始不了时停下，再开同一批接着做并带上此前的记录",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0A", { serial: 1 }),
        prepare: (env) => env.updateState((state) => void (state.mergeRefuse = 2)),
        holes: { "合并本身失败怎么办": [REMEDY("retry", "挡路的文件挪走了"), REMEDY("retry", "还有一个也挪走了")] },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0A", { holes: ["合并本身失败怎么办", "合并本身失败怎么办"] });
          c.has(env.holeLog[0]?.prompt ?? "", "批次 PA-0A：合并 origin/p1-7-toolbox-converge 没能开始（退出码 2，既不是 0 也不是 1）。", "停下时应说明合并没能开始与退出码");
          c.has(env.holeLog[0]?.prompt ?? "", "would be overwritten by merge", "停下时应带上 git 的原话");
          c.ok(env.logs.includes("⏸ 停下来等人：合并本身失败怎么办。"), "停下前应记一笔写明洞名的日志");
          c.ok(env.logs.includes("PA-0A 取回 origin/p1-7-toolbox-converge 并开始合并。"), "开工后应记一笔取回分支");
          c.has(read(env, LEDGER) ?? "", "｜PA-0A｜合并本身失败怎么办｜处置：retry｜挡路的文件挪走了", "总账里的等人记录");
          c.eq(env.commands.filter((one) => one.cmd === "git" && one.args.includes("--no-ff")).length, 3, "两次没能开始，第三次才开始");
          c.eq(agentsOf(env)[0], "合并复核员·PA-0A", "合并没有开始时不应派出任何子代理");
        },
      },
      {
        ...run("PA-0B", { serial: 2 }),
        // 上一轮落地了 PA-0A；PA-0B 还排在 PA-0A-gap 之后，场外先把那一批落掉。
        prepare: async (env) => {
          await landed(["PA-0A-gap"])(env);
          env.updateState((state) => void (state.mergeRefuse = 99));
        },
        holes: { "合并本身失败怎么办": [REMEDY("stop", "工作区里有我来不及提交的文件")] },
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-0B", "PA-0B 在「合并本身失败怎么办」处停下：工作区里有我来不及提交的文件");
          c.eq(agentsOf(env), [], "合并没能开始就停下：不应建任何子代理");
          c.ok(!subjects(env, "HEAD").some((one) => one.startsWith("[PA-0B] ")), "没有提交");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "合并没有开始，工作区应干净");
          c.eq(env.git(["rev-parse", "-q", "--verify", "MERGE_HEAD"]).status === 0, false, "不应处在合并中");
          c.ok(subjects(env, "HEAD").includes("[PA-ledger] 总账：PA-0B 未完成"), "总账的最后状态应提交");
          c.ok(!subjects(env, "origin/main").includes("[PA-ledger] 总账：PA-0B 未完成"), "这一批没落地，总账提交不推送");
        },
      },
      {
        ...run("PA-0B", { serial: 3 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0B");
          c.has(read(env, LEDGER) ?? "", "｜PA-0B｜合并本身失败怎么办｜处置：stop｜工作区里有我来不及提交的文件", "上一轮的停等记录应接回来");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：PA-0B 未完成").length, 1, "上一轮留在本地的总账提交随这一批推上去");
        },
      },
    ],
  },
  {
    id: "batch-wrap-fix",
    title: "收尾批：发行包构建没过，修理工改了代码后通过——修好的代码落成提交、排在完成标记之前并推送",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-4A", { serial: 1 }),
        prepare: landed(WORK_IDS),
        ask: askWith([
          [
            /^验收清单撰写员$/,
            async (context) => {
              const base = await defaultAnswer(context);
              if (context.nth === 1) await context.env.updateState((state) => void (state.fail.build = 1));
              return base;
            },
          ],
          [
            /^发行包修理工·第\d轮$/,
            async ({ env }) => {
              await env.heal();
              await env.write(`${APP}/lib/dry_release_fix.dart`, "// 空跑桩：发行包修理工改的文件\nclass DryReleaseFix {}\n");
              return { summary: "把只在 release 才出现的问题修掉了（空跑桩）", changedFiles: [`${APP}/lib/dry_release_fix.dart`], environmental: false };
            },
          ],
        ]),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-4A", { commits: 3 });
          c.eq(holeNames(env), [], "修理工修好了就不停下等人");
          c.eq(names(env, /^发行包修理工/), ["发行包修理工·第1轮"], "发行包修理工只应来一轮");
          c.eq(env.phases, WRAP_PHASES, "收尾阶段顺序");
          const fix = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-4A\\] 发行包构建修复", "-1", "origin/main"]).trim();
          const seal = gitOk(env, ["log", "--format=%h", `--grep=^${WRAP_SEAL_SUBJECT.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}$`, "-1", "origin/main"]).trim();
          c.ok(fix !== "" && seal !== "", "修复提交与完成标记都应在远端 main 上");
          c.eq(env.git(["merge-base", "--is-ancestor", fix, seal]).status, 0, "修复提交应排在收尾完成标记之前");
          c.has(gitOk(env, ["show", `origin/main:${APP}/lib/dry_release_fix.dart`]), "DryReleaseFix", "修好的文件应在远端 main 上");
          c.has(rowsOf(env)["PA-4A"] ?? "", "发行包已构建并核验", "PA-4A 行说明");
          c.eq(await branchOf(env), "main", "收尾后本地应切回 main");
          c.eq(cardOf(env, "发行包修理工·第1轮")?.status, "已完成", "看板上修理工的卡应是「已完成」");
          c.has(cardOf(env, "发行包修理工·第1轮")?.task ?? "", "发行包构建", "看板上应写明修的是发行包构建");
          c.has(read(env, `${REVIEWS}/PA-4A.md`) ?? "", "- 发行包修理工第 1 轮：把只在 release 才出现的问题修掉了（空跑桩）", "留痕应记下修理工做了什么");
          c.has(read(env, LEDGER) ?? "", "发行包已构建并核验", "总账里 PA-4A 的说明");
        },
      },
    ],
  },
  {
    id: "batch-wrap-resume",
    title: "收尾时发行包构建不过：停下，文档提交已在远端、完成标记不在；再开同一批，只补构建与完成标记，带上此前的留痕与停等记录",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-4A", { serial: 1 }),
        prepare: landed(WORK_IDS),
        holes: { "发行包构建没过怎么办": [REMEDY("stop", "构建环境有问题，先停")] },
        ask: askWith([
          [
            /^验收清单撰写员$/,
            async (context) => {
              const base = await defaultAnswer(context);
              if (context.nth === 1) await context.env.updateState((state) => void (state.fail.build = 999));
              return base;
            },
          ],
          [/^发行包修理工·第\d轮$/, () => STUBBORN],
        ]),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-4A", "发行包构建没过：构建环境有问题，先停");
          c.eq(holeNames(env), ["发行包构建没过怎么办"], "停下等人的顺序");
          c.eq(names(env, /^发行包修理工/), ["发行包修理工·第1轮", "发行包修理工·第2轮"], "停下之前先修了两轮");
          c.ok(env.logs.includes("⏸ 停下来等人：发行包构建没过怎么办。"), "停下前应记一笔写明洞名的日志");
          const onRemote = subjects(env, "origin/main");
          c.ok(onRemote.includes(WRAP_DOC_SUBJECT), "收尾的文档提交应已在远端");
          c.ok(!onRemote.some((one) => one.startsWith(WRAP_SEAL_SUBJECT)), "完成标记不应在远端");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
          const row = rowsOf(env)["PA-4A"] ?? "";
          c.has(row, "未完成（运行在此停下）", "PA-4A 行状态");
          c.has(row, "发行包未构建成功", "PA-4A 行说明");
          c.has(read(env, LEDGER) ?? "", "｜PA-4A｜发行包构建没过怎么办｜处置：stop｜构建环境有问题，先停", "总账里的等人记录");
          c.has(read(env, `${REVIEWS}/PA-4A.md`) ?? "", "- 发行包修理工第 2 轮：", "停下时发行包修理工做过什么的记录也要落盘");
          c.ok(subjects(env, "HEAD").includes("[PA-ledger] 总账：PA-4A 未完成"), "总账的最后状态应提交");
          c.ok(!subjects(env, "origin/main").includes("[PA-ledger] 总账：PA-4A 未完成"), "这一批没做完，总账提交不推送");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "停下后工作区应干净");
        },
      },
      {
        ...run("PA-4A", { serial: 2 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-4A");
          c.ok(env.logs.includes("收尾的文档提交已经在之前的运行里落地，从构建发行包接着做。"), "日志应说明只补后面的部分");
          c.eq(env.phases, ["盘点开工条件", "核对这一批能不能开工", "构建发行包并核验", "本地 main 对齐远端并切回", "更新总账并交付"], "续跑的阶段：不重复文档与门禁");
          c.eq(names(env, /^文档同步员$|^验收清单撰写员$|^独立读者$|^收尾评审员$|^文档修订员$|^施工员|^门禁修理工/), [], "续跑收尾不应重写文档，也不该再过门禁");
          c.eq(subjects(env, "origin/main").filter((one) => one === WRAP_DOC_SUBJECT).length, 1, "文档提交只应有一笔");
          c.eq(names(env, /^发行包修理工/), [], "场外修好后不应再有修理工");
          c.has(rowsOf(env)["PA-4A"] ?? "", "补齐收尾里没走完的部分", "PA-4A 行说明");
          const trail = gitOk(env, ["show", `origin/main:${REVIEWS}/PA-4A.md`]);
          c.has(trail, "运行编号 dwfrun-batch0002", "留痕应写明这次运行的编号");
          c.has(trail, "此前运行留下的记录，原样保留", "续跑应把此前运行的留痕接在后面");
          c.has(trail, "- 发行包修理工第 2 轮：", "上一轮记下的修理工记录应还在");
          c.has(read(env, LEDGER) ?? "", "｜PA-4A｜发行包构建没过怎么办｜处置：stop｜构建环境有问题，先停", "上一轮的停等记录应接回来");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：PA-4A 未完成").length, 1, "上一轮留在本地的总账提交随这一轮推上去");
        },
      },
    ],
  },
  {
    id: "batch-wrap-not-run",
    title: "核验发行包的 aapt2 路径失效：按「没跑起来」停下等人，不叫修理工；装好后重试通过",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-4A", { serial: 1 }),
        prepare: landed(WORK_IDS),
        ask: askWith([
          [
            /^文档同步员$/,
            async (context) => {
              await context.env.updateState((state) => void (state.aapt = "missing"));
              return undefined;
            },
          ],
        ]),
        holes: {
          "发行包构建没过怎么办": [
            async ({ env }) => {
              await env.updateState((state) => void (state.aapt = "ok"));
              return { action: "retry", note: "build-tools 装回来了" };
            },
          ],
        },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-4A", { holes: ["发行包构建没过怎么办"] });
          const prompt = env.holeLog[0]?.prompt ?? "";
          c.has(prompt, "发行包构建没跑起来", "停下时应说明是没跑起来，不是构建失败");
          c.has(prompt, "aapt2 没跑起来，核不了包名", "停下时应说明是核验工具起不来");
          c.eq(names(env, /^发行包修理工/), [], "工具起不来不应叫修理工");
          c.has(rowsOf(env)["PA-4A"] ?? "", "发行包已构建并核验", "重试后 PA-4A 行说明");
        },
      },
    ],
  },
  {
    id: "batch-wrap-seal-guard",
    title: "收尾完成标记里混进了密钥样式的内容：提交前守卫拦下，不提交不推送；场外删掉后再开同一批，只补完成标记，留痕接得上",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-4A", { serial: 1 }),
        prepare: landed(WORK_IDS),
        ask: askWith([
          [
            /^验收清单撰写员$/,
            async (context) => {
              const base = await defaultAnswer(context);
              if (context.nth === 1) await context.env.updateState((state) => void (state.fail.build = 1));
              return base;
            },
          ],
          [
            /^发行包修理工·第\d轮$/,
            async ({ env }) => {
              await env.heal();
              // 修理工的总结会被写进评审留痕；这里让它带上一段密钥样式的内容，看完成标记那一笔会不会把它推上去。
              return { summary: `把配置里的 ${env.fakeSecret()} 换成了从本地配置读取（空跑桩）`, changedFiles: [], environmental: false };
            },
          ],
        ]),
        verify: async (c, env) => {
          const why = "PA-4A 收尾完成标记没有提交，也没有推送：提交前守卫没有通过";
          c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
          if (env.result === null) return;
          c.has(env.result.conclusion, `PA-4A（${SPEC["PA-4A"].title}）没有做完——${why}`, "结论");
          c.has(read(env, LEDGER) ?? "", `- 状态：已停止——${why}`, "总账状态行");
          c.eq(holeNames(env), [], "守卫拦下是脚本自己判断后停，不停下等人");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith(WRAP_SEAL_SUBJECT)), "完成标记不应在远端");
          c.lacks(gitOk(env, ["show", `origin/main:${REVIEWS}/PA-4A.md`]), "sk-", "远端留痕里不应有密钥");
          c.lacks(gitOk(env, ["show", `origin/main:${LEDGER}`]), "sk-", "远端总账里不应有密钥");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
          c.has(read(env, `${REVIEWS}/PA-4A.md`) ?? "", "sk-", "留痕里的密钥只在磁盘上，没有进提交");
          c.ok((env.result.notCovered ?? []).some((one) => one.startsWith("总账的最后状态没能提交进 git（提交前守卫没有通过")), "未覆盖清单应说明总账的最后状态也被守卫拦下");
          c.has(rowsOf(env)["PA-4A"] ?? "", "收尾完成标记未提交", "PA-4A 行说明");
          expectVisible(c, env);
        },
        after: async (env) => {
          // 场外处理：把留痕里的密钥删掉，连同总账一起提交，让工作区回到干净状态。
          const path = `${REVIEWS}/PA-4A.md`;
          const text = await env.read(path);
          await env.write(path, text.replace(/\bsk-[A-Za-z0-9_-]{32,}/g, "〈已删〉"));
          const added = env.git(["add", "-A", "--", PA_DIR]);
          const committed = env.git(["commit", "-m", "场外：删掉留痕里的密钥"]);
          if (added.status !== 0 || committed.status !== 0) throw new Error(`场外提交没成功：${committed.stderr}`);
        },
      },
      {
        ...run("PA-4A", { serial: 2 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-4A");
          const trail = gitOk(env, ["show", `origin/main:${REVIEWS}/PA-4A.md`]);
          c.lacks(trail, "sk-", "重跑后远端留痕里不应有密钥");
          c.has(trail, "〈已删〉", "重跑后远端留痕应是场外删过的版本");
          c.has(trail, "此前运行留下的记录，原样保留", "续跑应把此前运行的留痕接在后面");
          c.has(trail, "## 收尾产出", "此前运行记下的收尾产出应还在");
          c.eq(names(env, /^文档同步员$|^验收清单撰写员$|^发行包修理工/), [], "续跑只补完成标记");
        },
      },
    ],
  },
  {
    id: "batch-census",
    title: "口径对不上：对账员补齐后通过；确认是预期数字算错时按修正量接受、记进总账，下一批的预期跟着平移",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-2A", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 10)),
        ask: askWith([[/^施工员·PA-2A·第1步$/, (context) => stepWith(context, (env) => env.mutate({ backupKeys: -1 }))]]),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-2A");
          c.eq(names(env, /^口径对账员/), ["口径对账员·PA-2A·第1号"], "对账员补齐一次就过，不停下等人");
          c.eq(cardOf(env, "口径对账员·PA-2A·第1号")?.status, "已完成", "对账员在看板上的卡");
          c.has(read(env, `${REVIEWS}/PA-2A.md`) ?? "", "- 口径对账：对账不符：", "留痕应记下对账不符与处理");
          c.has(read(env, `${REVIEWS}/PA-2A.md`) ?? "", "- 口径对账：对账员第 1 轮：fixed——按本批应有的口径补齐了", "留痕应记下对账员做了什么");
        },
      },
      {
        ...run("PA-2B", { serial: 2 }),
        ask: askWith([
          [/^施工员·PA-2B·第1步$/, (context) => stepWith(context, (env) => env.mutate({ backupKeys: -1 }))],
          [/^口径对账员·/, () => ({ resolution: "expectationWrong", summary: "附录三多算了一个备份键（空跑桩）", changedFiles: [], evidence: "对照第四章要求，只需一个键（空跑桩）" })],
        ]),
        holes: {
          "口径对不上怎么办": [() => ({ action: "accept", note: "确认是附录三多算了一个备份键", delta: { ...ZERO_OFFSETS, backupKeys: -1 } })],
        },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-2B", { holes: ["口径对不上怎么办"] });
          c.eq(names(env, /^口径对账员/), ["口径对账员·PA-2B·第1号"], "对账员判断是预期算错：一名之后就停下等人，不再空转");
          c.has(env.holeLog[0]?.prompt ?? "", "口径对账两轮后仍对不上", "停下时应说明对账几轮了");
          c.eq(planOf(env).censusOffsets, { ...ZERO_OFFSETS, backupKeys: -1 }, "计划里记下的预期修正");
          c.has(rowsOf(env)["PA-2B"] ?? "", "预期按实际情况修正：backupKeys-1", "PA-2B 行口径说明");
          const finding = env.result.findings.find((one) => one.what.startsWith("口径预期修正"));
          c.ok(verified(finding), "预期修正应记成已确认的发现");
          c.has(finding?.what ?? "", "之后各批的预期随之平移", "发现应说明影响");
          c.has(read(env, LEDGER) ?? "", "口径预期与实际不一致，已确认是预期数字算错并修正", "总账待定事项");
          c.has(read(env, LEDGER) ?? "", "｜PA-2B｜口径对不上怎么办｜处置：accept｜确认是附录三多算了一个备份键", "总账里的等人记录");
        },
      },
      {
        ...run("PA-3A", { serial: 3 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-3A");
          c.eq(names(env, /^口径对账员/), [], "预期已跟着平移：下一批一次就对上");
          c.eq(planOf(env).censusOffsets.backupKeys, -1, "修正量随计划带到下一批");
          c.eq(await env.census().then((one) => one.counted), { ...FINAL, backupKeys: 23 }, "全部落地后的口径（比原预期少一个备份键）");
        },
      },
    ],
  },
  {
    id: "batch-census-stop",
    title: "口径对不上时停下；再开一直要求重试，超过两次后停止运行；选跳过则改动存进专门分支、之后的预期减掉这一批的增量，跳过记进计划——重做这一批时拿掉，之后的批次自动放行",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1A", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 8)),
        holes: { "口径对不上怎么办": [captureTrail(REMEDY("stop", "先停下来我核对附录三"), censusStopTrail, "PA-1A")] },
        ask: askWith([
          [/^施工员·PA-1A·第1步$/, (context) => stepWith(context, (env) => env.mutate({ backupKeys: -1 }))],
          [/^口径对账员·/, () => ({ resolution: "expectationWrong", summary: "附录三多算了一个备份键（空跑桩）", changedFiles: [], evidence: "对照第四章要求，只需一个键（空跑桩）" })],
        ]),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-1A", "PA-1A 口径对不上：先停下来我核对附录三");
          c.eq(holeNames(env), ["口径对不上怎么办"], "停下等人的顺序");
          c.eq(names(env, /^口径对账员/), ["口径对账员·PA-1A·第1号"], "对账员判断是预期算错：一名之后就停下等人");
          hasAtPause(c, censusStopTrail, env, "- 口径对账：对账员第 1 轮：expectationWrong——附录三多算了一个备份键（空跑桩）", "停下那一刻留痕里应有口径对账各轮");
          c.ok(!subjects(env, "HEAD").some((one) => one.startsWith("[PA-1A] ")), "口径没对的批次不应有提交");
          c.has(read(env, LEDGER) ?? "", "｜PA-1A｜口径对不上怎么办｜处置：stop｜先停下来我核对附录三", "总账里的等人记录");
          c.ok(subjects(env, "HEAD").includes("[PA-ledger] 总账：PA-1A 未完成"), "总账的最后状态应提交");
          c.ok(!subjects(env, "origin/main").includes("[PA-ledger] 总账：PA-1A 未完成"), "这一批没落地，总账提交不推送");
        },
      },
      {
        ...run("PA-1A", { serial: 2 }),
        prepare: async (env) => clearWorkspace(env),
        holes: { "口径对不上怎么办": [REMEDY("retry", "再对一轮"), REMEDY("retry", "再对一轮"), REMEDY("retry", "还要再对")] },
        ask: askWith([
          [/^施工员·PA-1A·第1步$/, (context) => stepWith(context, (env) => env.mutate({ backupKeys: -1 }))],
          [/^口径对账员·/, () => ({ resolution: "fixed", summary: "补齐了一个备份键（空跑桩，其实没改）", changedFiles: [], evidence: "空跑桩" })],
        ]),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-1A", "PA-1A 的口径对账停下超过两次仍对不上，停止运行。");
          c.eq(holeNames(env), ["口径对不上怎么办", "口径对不上怎么办", "口径对不上怎么办"], "停下等人的顺序");
          // 对账员嘴上说改好了、实际没动：每次停下之前要满两轮对账才问人。
          c.eq(names(env, /^口径对账员·PA-1A/).length, 6, "三次停下之间各对账两轮");
          c.eq(new Set(agentsOf(env)).size, agentsOf(env).length, "子代理名称不应重复");
          c.ok(!subjects(env, "HEAD").some((one) => one.startsWith("[PA-1A] ")), "口径没对的批次不应有提交");
        },
      },
      {
        ...run("PA-1A", { serial: 3 }),
        prepare: async (env) => clearWorkspace(env),
        holes: { "口径对不上怎么办": [REMEDY("skip", "这一批先放着")] },
        ask: askWith([
          [/^施工员·PA-1A·第1步$/, (context) => stepWith(context, (env) => env.mutate({ backupKeys: -1 }))],
          [/^口径对账员·/, () => ({ resolution: "expectationWrong", summary: "附录三多算了一个备份键（空跑桩）", changedFiles: [], evidence: "对照第四章要求，只需一个键（空跑桩）" })],
        ]),
        verify: async (c, env) => {
          c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
          if (env.result === null) return;
          c.ok(env.result.conclusion.startsWith("PA-1A（实现 P1-B 中文时刻解析、预估时长与时间块冲突检测）没有做完——PA-1A 没有做完：已跳过。未完成改动保存在分支 wip/personal-agent-PA-1A-"), "跳过时结论应写明没做完、已跳过、改动存在哪：" + env.result.conclusion.slice(0, 200));
          c.eq(holeNames(env), ["口径对不上怎么办"], "停下等人的顺序");
          const row = rowsOf(env)["PA-1A"] ?? "";
          c.has(row, "| 已跳过 |", "PA-1A 行状态");
          c.has(row, "未完成改动保存在分支 wip/personal-agent-PA-1A-", "PA-1A 行应写明改动存在哪个分支");
          const saved = gitOk(env, ["branch", "--list", "wip/personal-agent-PA-1A-*"]).trim();
          c.ok(saved !== "", "跳过时应有保存未完成改动的分支");
          c.ok(subjects(env, saved.trim()).some((one) => one.startsWith("[PA-1A] 跳过时保存的未完成改动（未过门禁，勿直接合入）：这一批先放着")), "保存分支上应有一笔说明来历的提交");
          c.eq(await branchOf(env), BRANCH, "跳过后应回到工作分支");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "跳过后工作区应干净");
          c.ok(!env.result.findings.some((one) => one.what.startsWith("跳过这一批，之后各批的口径预期相应减掉：")), "PA-1A 本身不带来口径增量：跳过它不该冒出一条「预期减掉」的发现");
          c.eq(planOf(env).censusOffsets, ZERO_OFFSETS, "没有增量可减，预期不变");
          c.eq(planOf(env).skipped, ["PA-1A"], "跳过的批次应记进计划");
          c.ok(gitOk(env, ["ls-files", "--", PLAN]).trim() !== "" && gitOk(env, ["show", `HEAD:${PLAN}`]).includes('"skipped"'), "记着跳过名单的计划应随总账提交进 git");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-1A] ")), "跳过的批次不应有落地提交");
          c.ok(!subjects(env, "origin/main").includes("[PA-ledger] 总账：PA-1A 未完成"), "跳过的批次不推送总账");
          expectVisible(c, env);
        },
      },
      {
        // 被跳过的那一批回头重做：不用带任何参数，落地后从跳过名单里拿掉。
        ...run("PA-1A", { serial: 4 }),
        prepare: async (env) => clearWorkspace(env),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-1A");
          c.eq(planOf(env).skipped, [], "重做落地后应从跳过名单里拿掉");
          c.lacks(read(env, LEDGER) ?? "", "PA-1A：之前的运行按用户决定跳过", "重做的那一轮总账里不该再写它被跳过");
          c.eq(names(env, /^口径对账员/), [], "紧跟在跳过之后重做：口径一次就对上");
        },
      },
      {
        ...run("PA-1B", { serial: 5 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-1B");
          c.eq(names(env, /^口径对账员/), [], "这一批一次就对上");
          c.eq(planOf(env).skipped, [], "跳过名单已清空，并随计划带到下一次运行");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：PA-1A 未完成").length, 3, "前三轮留在本地的总账提交随之后的批次推上去");
        },
      },
      run("PA-2A", { serial: 6, verify: (c, env) => expectLanded(c, env, "PA-2A") }),
      {
        ...run("PA-2B", { serial: 7 }),
        holes: { "门禁或检查过不去怎么办": [REMEDY("skip", "门禁修不好，这一批先放着")] },
        ask: askWith([
          [/^施工员·PA-2B·第1步$/, (context) => stepWith(context, setFailure("check", 999))],
          [/^门禁修理工·PA-2B·第\d+号$/, () => STUBBORN],
        ]),
        verify: async (c, env) => {
          c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
          if (env.result === null) return;
          c.ok(env.result.conclusion.startsWith("PA-2B（实现 P1-C 定时任务中心）没有做完——PA-2B 没有做完：已跳过。未完成改动保存在分支 wip/personal-agent-PA-2B-"), "门禁修不好、用户选跳过时的结论：" + env.result.conclusion.slice(0, 200));
          c.eq(holeNames(env), ["门禁或检查过不去怎么办"], "停下等人的顺序");
          c.eq(names(env, /^门禁修理工·PA-2B/).length, 3, "停下之前先修了三轮");
          const dropped = env.result.findings.find((one) => one.what.startsWith("跳过这一批，之后各批的口径预期相应减掉："));
          c.eq(dropped?.what, "跳过这一批，之后各批的口径预期相应减掉：tools-5、backupKeys-1、clearSlots-1、journalVersion-1", "这一批带来口径增量：跳过它要记下之后的预期减掉多少");
          c.ok(verified(dropped), "这条发现应是已确认的");
          c.eq(planOf(env).censusOffsets, { ...ZERO_OFFSETS, tools: -5, backupKeys: -1, clearSlots: -1, journalVersion: -1 }, "计划里记下的修正");
          c.eq(planOf(env).skipped, ["PA-2B"], "跳过的批次应记进计划");
          c.has(rowsOf(env)["PA-2B"] ?? "", "| 已跳过 |", "PA-2B 行状态");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "跳过后工作区应干净");
          expectVisible(c, env);
        },
      },
      {
        // 不带任何参数：上一轮跳过的批次记在计划里，这一次运行自己认得。
        ...run("PA-3A", { serial: 8 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-3A");
          c.eq(names(env, /^口径对账员/), [], "跳过的那一批的增量已减掉：这一批一次就对上");
          c.eq(planOf(env).censusOffsets, { ...ZERO_OFFSETS, tools: -5, backupKeys: -1, clearSlots: -1, journalVersion: -1 }, "修正量随计划带到下一批");
          c.eq(planOf(env).skipped, ["PA-2B"], "跳过名单随计划带到下一批");
          c.has(read(env, LEDGER) ?? "", "- 〔待定〕PA-2B：之前的运行按用户决定跳过，没有落地（记在 plan.json 的 skipped 里，之后的运行照此放行）", "总账待定事项里应有「PA-2B 被跳过」");
        },
      },
    ],
  },
  {
    id: "batch-start-blocked",
    title: "开工条件不满足：别的构建占着本机时停下等人，空下来后重查开工条件再派活；工作区不干净而用户选停止、或重查三次仍不满足，都不开工，总账的最后状态留在本地",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0A", { serial: 1 }),
        prepare: (env) => env.updateState((state) => void (state.busyMode = "forever")),
        holes: { "开工条件不满足怎么办": [HEAL_AND_RETRY("别的会话的构建结束了")] },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0A", { holes: ["开工条件不满足怎么办"] });
          c.has(env.holeLog[0]?.prompt ?? "", "本机有别的构建或测试在跑，等了 30 分钟没结束", "停下时应说明等了多久");
          c.ok(env.logs.filter((line) => line === "本机有其他构建或测试在跑，等 30 秒再看。").length >= 59, "应先等满 60 轮才停下等人");
          c.eq(agentsOf(env)[0], "合并复核员·PA-0A", "空下来之后才派第一个子代理");
          c.has(read(env, LEDGER) ?? "", "｜开工条件不满足怎么办｜处置：retry｜别的会话的构建结束了", "总账里的等人记录");
        },
      },
      {
        ...run("PA-0B", { serial: 2 }),
        prepare: async (env) => {
          await landed(["PA-0A-gap"])(env);
          await env.write("docs/leftover.md", "# 场外留下的没提交文件\n");
        },
        holes: { "开工条件不满足怎么办": [REMEDY("stop", "今天先到这儿")] },
        verify: async (c, env) => {
          const halted = ["盘点开工条件", "更新总账并交付"];
          expectHalt(c, env, "开工条件不满足：今天先到这儿", { holes: ["开工条件不满足怎么办"], phases: halted, leftover: "?? docs/leftover.md" });
          c.has(env.holeLog[0]?.prompt ?? "", "工作区不干净：", "停下时应说明是工作区不干净");
          c.has(env.holeLog[0]?.prompt ?? "", "docs/leftover.md", "停下时应点名挡路的文件");
          c.ok((await env.read("docs/leftover.md")) !== null, "挡路的文件应原样留着");
          c.ok((env.result?.notCovered ?? []).some((one) => one.includes("工作区里留有未完成的改动")), "未覆盖清单应说明工作区留有改动");
          c.has(read(env, LEDGER) ?? "", "- 当前阶段：开工盘点后停止", "总账的当前阶段");
          c.ok(subjects(env, "HEAD").includes("[PA-ledger] 总账：没有开工"), "「没有开工」的总账提交应留在本地");
          c.ok(!subjects(env, "origin/main").includes("[PA-ledger] 总账：没有开工"), "没落地就不推送");
        },
      },
      {
        ...run("PA-0B", { serial: 3 }),
        prepare: async (env) => {
          await env.remove("docs/leftover.md");
          await env.updateState((state) => void (state.busyMode = "forever"));
        },
        holes: { "开工条件不满足怎么办": [REMEDY("retry", "再等等"), REMEDY("retry", "再等等"), REMEDY("retry", "再等等"), REMEDY("retry", "还要等")] },
        verify: async (c, env) => {
          expectHalt(c, env, "开工条件不满足：还要等", {
            holes: ["开工条件不满足怎么办", "开工条件不满足怎么办", "开工条件不满足怎么办", "开工条件不满足怎么办"],
            phases: ["盘点开工条件", "更新总账并交付"],
          });
          c.ok(env.holeLog.length === 4 && env.holeLog.every((one) => one.prompt.includes("本机有别的构建或测试在跑")), "四次停下都应说明是本机被占着");
          c.has(read(env, LEDGER) ?? "", "｜开工条件不满足怎么办｜处置：retry｜再等等", "总账里的等人记录");
          c.has(read(env, LEDGER) ?? "", "｜开工条件不满足怎么办｜处置：retry｜还要等", "最后一次仍要重试的处置也要记下");
        },
      },
      {
        ...run("PA-0B", { serial: 4 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0B");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：没有开工").length, 2, "前两轮留在本地的总账提交随这一批推上去");
        },
      },
    ],
  },
  {
    id: "batch-branch-missing",
    title: "要合并的分支还不在远端：只查本批那一个分支，停下等人；推上来后重查通过，选停止或重查三次仍未就绪都不开工，选「不采用」交回主会话且计划不变；施工批不被别的分支挡住",
    fixture: { missingBranches: ["p1-8-multi-session", "p1-3-ledger-budget"], seed: true },
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0C", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 4)),
        holes: {
          "分支未就绪怎么办": [
            async ({ env }) => {
              // 用户场外把分支推上来。
              gitOk(env, ["push", "-q", "origin", "p1-8-multi-session"]);
              return { action: "retry", note: "分支推上来了" };
            },
          ],
        },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0C", { holes: ["分支未就绪怎么办"] });
          c.has(env.holeLog[0]?.prompt ?? "", "批次 PA-0C 要合并的分支还不在远端", "停下时应说明是哪一批、哪个分支");
          c.has(env.holeLog[0]?.prompt ?? "", "- 缺：p1-8-multi-session", "只应点名本批那一个分支");
          c.lacks(env.holeLog[0]?.prompt ?? "", "p1-3-ledger-budget", "别的批次的分支不在这一次运行的检查范围里");
          c.ok(env.logs.includes("⏸ 停下来等人：分支未就绪怎么办。"), "停下前应记一笔写明洞名的日志");
          c.eq(agentsOf(env)[0], "合并复核员·PA-0C", "分支就绪之后才派第一个子代理");
          c.has(read(env, LEDGER) ?? "", "｜分支未就绪怎么办｜处置：retry｜分支推上来了", "总账里的等人记录");
        },
      },
      {
        // 施工批用不着功能分支：p1-3 仍然不在远端，也不该挡住施工批开工。
        ...run("PA-0C-gap", { serial: 2 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0C-gap");
          c.eq(holeNames(env), [], "施工批不该被别的批次的分支挡住");
        },
      },
      {
        ...run("PA-0D", { serial: 3 }),
        holes: { "分支未就绪怎么办": [REMEDY("stop", "分支还没推")] },
        verify: async (c, env) => {
          expectHalt(c, env, "分支未就绪：分支还没推", { holes: ["分支未就绪怎么办"], phases: ["盘点开工条件", "更新总账并交付"] });
          c.has(read(env, LEDGER) ?? "", "- 当前阶段：开工盘点后停止", "总账的当前阶段");
        },
      },
      {
        ...run("PA-0D", { serial: 4 }),
        holes: { "分支未就绪怎么办": [() => ({ action: "skip", note: "这个分支不要了", skipBranches: ["p1-3-ledger-budget"] })] },
        verify: async (c, env) => {
          const before = JSON.stringify(planOf(env));
          expectHalt(c, env, "分支未就绪，用户决定不采用分支 p1-3-ledger-budget，整章从零实现（这个分支不要了）。整章从零实现要先重写这一章的工单并请用户确认，单批脚本不做这件事，计划（plan.json）没有改动；请回主会话重新规划，再用 workflows/batch-build.dwf.ts 做这一批。", {
            holes: ["分支未就绪怎么办"],
            phases: ["盘点开工条件", "更新总账并交付"],
          });
          c.eq(JSON.stringify(planOf(env)), before, "「不采用」要交回主会话重新规划：单批脚本不改计划");
          c.eq(planOf(env).fromScratch, [], "计划里不应被悄悄写上「不采用」");
          c.has(read(env, LEDGER) ?? "", "｜分支未就绪怎么办｜处置：skip｜这个分支不要了", "总账里的等人记录");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "停下后工作区应干净");
        },
      },
      {
        ...run("PA-0D", { serial: 5 }),
        holes: { "分支未就绪怎么办": [REMEDY("retry", "这就去推"), REMEDY("retry", "这就去推"), REMEDY("retry", "这就去推"), REMEDY("retry", "还在推")] },
        verify: async (c, env) => {
          expectHalt(c, env, "分支重查三次仍未就绪，停止运行。", {
            holes: ["分支未就绪怎么办", "分支未就绪怎么办", "分支未就绪怎么办", "分支未就绪怎么办"],
            phases: ["盘点开工条件", "更新总账并交付"],
          });
        },
      },
    ],
  },
  {
    id: "batch-rebuilt",
    title: "计划里记着某分支不采用：缺口批不开工（已并入上一批），合并脚本不开工并指路施工脚本；用施工脚本做这一批时提交标题写明从零实现",
    fixture: { seed: (base) => ({ ...base, plan: { ...base.plan, fromScratch: ["p1-3-ledger-budget"] } }) },
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0D-gap", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 6)),
        verify: async (c, env) => {
          expectHalt(c, env, "PA-0D-gap 已并入上一批，不单独做（见 plan.json 的 fromScratch）。");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-0D-gap] ")), "已并入上一批的缺口批不应再有提交");
        },
      },
      {
        ...run("PA-0D", { serial: 2 }),
        verify: async (c, env) => {
          expectHalt(c, env, "PA-0D 要合并的分支 p1-3-ledger-budget 已决定不采用、整章按设计文档从零实现。这一批改用 workflows/batch-build.dwf.ts 做。");
        },
      },
      {
        ...run("PA-0D", { serial: 3, kind: "build" }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0D");
          c.has(subjects(env, "origin/main").join("\n"), "[PA-0D] 合并分支 p1-3-ledger-budget（P1-3 账本预算与订阅）（分支不采用，按设计文档从零实现，含已定缺口）", "提交标题应写明分支不采用、从零实现");
          c.eq(env.phases, ["盘点开工条件", "核对这一批能不能开工", "按工单分步实现", "两位评审员分头挑毛病", "按评审意见修订并复核", "请没看过的人确认问题都关了", "跑静态检查、定向测试与完整检查", "口径对账后提交并推送", "更新总账并交付"], "走的是施工流水线");
          c.eq(planOf(env).fromScratch, ["p1-3-ledger-budget"], "计划里的「不采用」原样保留");
          c.eq(names(env, /^合并复核员/), [], "不合并分支，就不该有合并复核员");
        },
      },
    ],
  },
  {
    id: "batch-remote",
    title: "推送前发现远端 main 有新提交：能自动并进来就并进来、重跑门禁与口径对账再推；并进来有冲突时停下等人，提交留在本地——此时再开会如实不开工，场外解完再开报告早已完成",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1A", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 8)),
        ask: askWith([
          [
            /^施工员·PA-1A·第1步$/,
            (context) =>
              stepWith(context, (env) =>
                env.updateState((state) =>
                  void state.hooks.push({
                    stage: "check",
                    after: 1,
                    action: { type: "remoteAdvance", message: "场外提交：别的会话推了 main", writes: [{ path: "docs/remote-1.md", content: "# 场外的改动\n" }] },
                  }),
                ),
              ),
          ],
        ]),
        verify: async (c, env) => {
          // 本批提交一笔，加一笔「推送前并入远端 main」的合并提交（标题带批次标记）。
          expectLanded(c, env, "PA-1A", { commits: 2 });
          c.eq(holeNames(env), [], "能自动并进来就不该停下等人");
          const onRemote = subjects(env, "origin/main");
          c.ok(onRemote.includes("场外提交：别的会话推了 main"), "场外提交应在远端 main 上");
          const outside = hashOf(env, "场外提交：别的会话推了 main");
          const next = hashOf(env, "^\\[PA-1A\\] ");
          c.eq(env.git(["merge-base", "--is-ancestor", outside, next]).status, 0, "场外提交应在 PA-1A 落地之前并进来");
          const merge = hashOf(env, "^\\[PA-1A\\] 推送前并入远端 main 的新提交");
          c.ok(merge !== "", "并进来的那笔合并提交应带批次标记，读历史的人看得出它属于 PA-1A");
          c.eq(gitOk(env, ["rev-parse", "--short", `${merge}^2`]).trim(), outside, "合并提交的第二个父提交应是场外提交");
          c.eq(env.git(["cat-file", "-e", "origin/main:docs/remote-1.md"]).status, 0, "场外的文件应在远端 main 上");
          c.ok(env.logs.includes("PA-1A 推送前并入了远端 main 的新提交（1 个），重跑一遍门禁与口径对账。"), "日志应说明并入了几个提交、要重跑什么");
          c.ok(env.logs.includes("PA-1A 开始推送 main。"), "推送前应记一笔");
          const trail = gitOk(env, ["show", `origin/main:${REVIEWS}/PA-1A.md`]);
          c.has(trail, "- 推送前并入了远端 main 的新提交（1 个），接着重跑门禁与口径对账", "留痕应在远端 main 上，记下并入过远端");
          c.has(trail, "- 并入远端 main 后重跑门禁：通过", "并入后重跑门禁的结果");
          c.has(trail, `- 并入远端 main 后口径对账：通过（${await censusText(env)}）`, "并入后重跑口径对账的结果");
          // 并入远端后重跑的那一遍一次通过，不能把本批门禁记录写成「重试」。
          c.has(rowsOf(env)["PA-1A"] ?? "", "一次通过；口径", "并入后一遍过：门禁记录仍是「一次通过」");
        },
      },
      {
        ...run("PA-1B", { serial: 2 }),
        holes: { "推送不了 main 怎么办": [REMEDY("stop", "冲突要我看过")] },
        ask: askWith([
          [
            /^施工员·PA-1B·第1步$/,
            (context) =>
              stepWith(context, async (env) => {
                await env.append(SHARED, "shared: 本批在末尾追加的一行\n");
                await env.updateState((state) =>
                  void state.hooks.push({
                    stage: "check",
                    after: 1,
                    action: { type: "remoteAdvance", message: "场外提交：别人也改了共享文件", appends: [{ path: SHARED, line: "shared: 场外在末尾追加的一行\n" }] },
                  }),
                );
              }),
          ],
        ]),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-1B", "PA-1B 推送前停下：冲突要我看过", "已提交，未推送");
          c.eq(holeNames(env), ["推送不了 main 怎么办"], "停下等人的顺序");
          c.has(env.holeLog[0]?.prompt ?? "", "自动并进来时出现冲突，已撤销合并", "停下时应说明自动并入冲突、已撤销");
          c.ok(env.logs.some((one) => one.startsWith("⏸ 停下来等人：推送不了 main 怎么办——")), "停下前应记一笔写明洞名的日志");
          c.ok(subjects(env, "HEAD").some((one) => one.startsWith("[PA-1B] ")), "PA-1B 的提交应留在工作分支上");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-1B] ")), "PA-1B 不应在远端 main 上");
          c.has(rowsOf(env)["PA-1B"] ?? "", "已提交，未推送", "PA-1B 行状态");
          c.eq(env.git(["rev-parse", "-q", "--verify", "MERGE_HEAD"]).status === 0, false, "撤销合并后不应还处在合并中");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "停下后工作区应干净");
          c.has(read(env, LEDGER) ?? "", "｜PA-1B｜推送不了 main 怎么办｜处置：stop｜冲突要我看过", "总账里的等人记录");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
        },
      },
      {
        // 场外还没处理就又开了一次：远端 main 多出的那个提交和本批改了同一处，开工盘点对齐工作分支时就并入不了。
        ...run("PA-1B", { serial: 3 }),
        holes: { "推送不了 main 怎么办": [REMEDY("stop", "冲突还没看")] },
        verify: async (c, env) => {
          expectHalt(c, env, "工作分支落后远端 main、自动并入有冲突，停下：冲突还没看", { holes: ["推送不了 main 怎么办"], phases: ["盘点开工条件", "更新总账并交付"] });
          c.has(env.holeLog[0]?.prompt ?? "", "工作分支落后远端 main 1 个提交，自动并进来时出现冲突，已撤销合并", "停下时应说明是工作分支对齐远端时冲突");
          c.has(rowsOf(env)["PA-1B"] ?? "", "| 已提交，未推送（此前运行） |", "PA-1B 行应如实记着上一轮已提交、未推送");
          c.has(rowsOf(env)["PA-1A"] ?? "", "| 已落地（此前运行） |", "停在盘点时批次一览也要画全：PA-1A 已落地");
          c.has(read(env, LEDGER) ?? "", "- 当前阶段：开工盘点后停止", "总账的当前阶段");
          c.eq(hashOf(env, "^\\[PA-1B\\] ", "origin/main"), "", "PA-1B 的提交不该被推上去");
          // 这一轮只多了一笔「没有开工」的总账提交，别的什么都没动。
          c.eq(subjects(env, "HEAD").slice(0, 2), ["[PA-ledger] 总账：没有开工", "[PA-ledger] 总账：PA-1B 未完成"], "没有改动任何东西：这一轮只多一笔总账提交");
        },
        after: async (env) => {
          // 场外处理：把远端 main 并进来，冲突处两边都留，推上去。
          const merged = env.git(["merge", "--no-edit", "origin/main"]);
          if (merged.status === 0) throw new Error("剧本：预期并入远端 main 会冲突");
          const text = await env.read(SHARED);
          if (text === null || !text.includes("<<<<<<< ")) throw new Error("剧本：预期共享文件带冲突标记");
          await env.write(SHARED, resolveText(text));
          for (const args of [["add", SHARED], ["commit", "--no-edit"], ["push", "origin", "HEAD:main"]]) {
            const result = env.git(args);
            if (result.status !== 0) throw new Error(`剧本：场外处理 git ${args.join(" ")} 失败：${String(result.stderr).slice(0, 300)}`);
          }
        },
      },
      {
        ...run("PA-1B", { serial: 4 }),
        verify: async (c, env) => {
          c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
          if (env.result === null) return;
          // 结论里报的是带批次标记的那一笔提交（不是标题里带批次号的总账提交）。
          const mark = markOf(env);
          c.has(env.result.conclusion, `PA-1B 已在之前的运行里落地并推送（提交 ${mark}），这次没有改动任何东西。`, "场外处理之后再开：报告早已完成");
          c.has(read(env, LEDGER) ?? "", "- 状态：本次运行已完成", "总账状态");
          c.has(rowsOf(env)["PA-1B"] ?? "", "| 已落地（此前运行） |", "PA-1B 行记成「已落地（此前运行）」");
          c.eq(holeNames(env), [], "早已完成时不应停下等人");
          c.eq(env.agents, [], "早已完成时不应建子代理");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：PA-1B 早已完成").length, 1, "早已完成也要把总账的最后状态推上去");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：PA-1B 未完成").length, 1, "停下那一轮留在本地的总账提交已随场外推送上去");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：没有开工").length, 1, "不开工那一轮留在本地的总账提交随这一轮推上去");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "结束时工作区应干净");
        },
      },
    ],
  },
  {
    id: "batch-push-refused",
    title: "远端拒收推送：停下等人，提交留在本地分支、总账如实记「已提交，未推送」；场外没处理就再开，脚本不当成没做过而重做；放开并推上去之后再开报告早已完成",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0B", { serial: 1 }),
        prepare: async (env) => {
          await landed(["PA-0A", "PA-0A-gap"])(env);
          remoteRefuses(env, true);
        },
        holes: { "推送不了 main 怎么办": [REMEDY("stop", "远端今天维护")] },
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-0B", "PA-0B 推送前停下：远端今天维护", "已提交，未推送");
          c.eq(holeNames(env), ["推送不了 main 怎么办"], "停下等人的顺序");
          c.has(env.holeLog[0]?.prompt ?? "", "推送到远端 main 没成功", "停下时应说明是推送没成功");
          c.ok(subjects(env, "HEAD").some((one) => one.startsWith("[PA-0B] ")), "PA-0B 的提交应留在工作分支上");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-0B] ")), "PA-0B 不应在远端 main 上");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "停下后工作区应干净");
          c.ok(subjects(env, "HEAD").includes("[PA-ledger] 总账：PA-0B 未完成"), "总账的最后状态应提交");
          c.ok(!subjects(env, "origin/main").includes("[PA-ledger] 总账：PA-0B 未完成"), "没推上去，总账提交也留在本地");
        },
      },
      {
        // 场外没处理就又开了一次：这一批已提交但没推送，脚本不能当成没做过而重做一遍。
        ...run("PA-0B", { serial: 2 }),
        verify: async (c, env) => {
          expectHalt(c, env, `PA-0B 已提交（${markOf(env, "PA-0B")}）但还不在远端 main 上。先弄清上一轮为什么没有推送，处理以后再开下一批。`);
          c.has(rowsOf(env)["PA-0B"] ?? "", "| 已提交，未推送（此前运行） |", "PA-0B 行应如实记着上一轮已提交、未推送");
          c.has(read(env, LEDGER) ?? "", "- 当前阶段：核对后停止，没有改动任何东西", "总账的当前阶段");
          c.eq(subjects(env, "HEAD").slice(0, 2), ["[PA-ledger] 总账：没有开工", "[PA-ledger] 总账：PA-0B 未完成"], "没有重做：这一轮只多一笔总账提交");
        },
        after: async (env) => {
          // 场外处理：远端放开了，把工作分支推上去。
          remoteRefuses(env, false);
          gitOk(env, ["push", "-q", "origin", "HEAD:main"]);
        },
      },
      {
        ...run("PA-0B", { serial: 3 }),
        verify: async (c, env) => {
          // 这一批已经在远端上：再开只能报告早已完成。改坏了会照常开工、一路走到推送（远端仍拒收）而抛错——那也要报在这条断言名下。
          c.ok(env.error === null, `场外推上去之后再开：报告早已完成——脚本却抛错了：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
          if (env.result === null) return;
          c.has(env.result.conclusion, `PA-0B 已在之前的运行里落地并推送（提交 ${markOf(env, "PA-0B")}），这次没有改动任何东西。`, "场外推上去之后再开：报告早已完成");
          c.has(rowsOf(env)["PA-0B"] ?? "", "| 已落地（此前运行） |", "PA-0B 行记成「已落地（此前运行）」");
          c.eq(env.agents, [], "早已完成时不应建子代理");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：PA-0B 早已完成").length, 1, "早已完成也要把总账的最后状态推上去");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：PA-0B 未完成").length, 1, "停下那一轮留在本地的总账提交已随场外推送上去");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "结束时工作区应干净");
        },
      },
    ],
  },
  {
    id: "batch-plan-problems",
    title: "已确认的计划不能用：plan.json 缺失或读不出来、设计文档在计划确认之后改过——都不开工并说清原因，不重做计划；恢复之后照常开工",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0A", { serial: 1 }),
        prepare: async (env) => {
          await env.remove(PLAN);
          offsiteCommit(env, "场外：误删了计划文件");
        },
        verify: async (c, env) => {
          expectHalt(c, env, "读不到已确认的计划（plan.json 缺失或读不出来）。施工与合并都按已确认的工单派活，没有计划不能开工。");
          c.has(read(env, LEDGER) ?? "", "- 〔待定〕plan.json 不在磁盘上，已确认的计划没法沿用。", "总账里应记下计划文件不在");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-plan]")), "单批脚本不重做计划，不该有计划提交");
          c.eq(await env.read(PLAN), null, "脚本不应替用户重建一份计划");
        },
        after: async (env) => restoreRecords(env),
      },
      {
        ...run("PA-0A", { serial: 2 }),
        prepare: async (env) => {
          await env.write(PLAN, "{ 这不是一份能读的 JSON\n");
          offsiteCommit(env, "场外：计划文件被改坏了");
        },
        verify: async (c, env) => {
          expectHalt(c, env, "读不到已确认的计划（plan.json 缺失或读不出来）。施工与合并都按已确认的工单派活，没有计划不能开工。");
          c.has(read(env, LEDGER) ?? "", "plan.json 读不出来或形状不对，按没有留存计划处理。单批脚本不重新规划：没有可沿用的已确认计划时，核对批次那一步会停下。", "总账里应记下计划读不出来");
          c.has(read(env, PLAN) ?? "", "这不是一份能读的 JSON", "脚本不应替用户重建一份计划");
        },
        after: async (env) => restoreRecords(env),
      },
      {
        ...run("PA-0A", { serial: 3 }),
        prepare: async (env) => {
          await env.append(DESIGN_DOC, "\n## 场外补写的一节\n");
          offsiteCommit(env, "场外：设计文档在计划确认之后改了");
        },
        verify: async (c, env) => {
          expectHalt(c, env, "设计文档在计划确认之后改过，已确认的工单可能对不上。先请用户决定要不要重新规划。");
          c.ok(planOf(env) !== null && typeof planOf(env).designBlob === "string", "计划文件本身还在，只是对不上设计文档的版本");
        },
        after: async (env) => restoreRecords(env),
      },
      {
        ...run("PA-0A", { serial: 4 }),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0A");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-ledger] 总账：没有开工").length, 3, "前三轮留在本地的总账提交随这一批推上去");
        },
      },
    ],
  },
];

/**
 * 反向对照：把装配出来的单批脚本改坏一处，对应剧本必须报出指定的那条错（expect 是断言的名字）；
 * 报不出就说明剧本没盯住这处逻辑。改的是 workflows/ 里的单批脚本，不是大脚本——实际运行的是单批脚本。
 */
export const MUTATIONS = [
  { id: "运行途中就把运行编号写进总账", expect: "收尾之前的世界步骤不应带运行编号", scenario: "batch-targeted-helpers", script: "build", from: "`- 开始时间：${state.startedAt}；最近更新：${state.updatedAt}`,", to: "`- 开始时间：${state.startedAt}；最近更新：${state.updatedAt}；运行编号 ${run.id}`," },
  { id: "入口再放一道带运行编号的守卫", expect: "收尾之前的世界步骤不应带运行编号", scenario: "batch-targeted-helpers", script: "build", from: "const begunAt = await nowEpoch();", to: 'await world.run("node", ["-e", "0", "--", run.id]);\nconst begunAt = await nowEpoch();' },
  // ── 入口的校验（合并脚本）──
  { id: "不校验批次与脚本类型是否相符", expect: "结论", scenario: "batch-gating", script: "merge", from: "if (found.kind !== KIND && !rebuilt) return halt(", to: "if (false && !rebuilt) return halt(" },
  { id: "不查排在前面的批次有没有落地", expect: "结论", scenario: "batch-gating", script: "merge", from: "if (waiting.length > 0) {", to: "if (waiting.length > 0 && false) {" },
  { id: "启动参数带入的跳过名单不写回计划", expect: "启动参数里跳过的批次应记进计划，之后的运行不必再传", scenario: "batch-gating", script: "build", from: "if (extra.length > 0 || redone >= 0) await savePlan();", to: "if (extra.length > 0 && redone >= 0) await savePlan();" },
  { id: "重做的批次不从跳过名单里拿掉", expect: "重做落地后应从跳过名单里拿掉", scenario: "batch-census-stop", script: "build", from: "if (redone >= 0) skippedBatches.splice(redone, 1);", to: "if (redone >= 99) skippedBatches.splice(redone, 1);" },
  { id: "计划里记着跳过也不放行", expect: "结论", scenario: "batch-census-stop", script: "build", from: "if (droppedBatches.includes(one.id) || skipped.includes(one.id)) continue;", to: "if (droppedBatches.includes(one.id)) continue;" },
  { id: "跳过的批次不记进计划", expect: "跳过的批次应记进计划", scenario: "batch-census-stop", script: "build", from: "    if (!skippedBatches.includes(batch.id)) skippedBatches.push(batch.id);\n    await savePlan();\n", to: "    if (!skippedBatches.includes(batch.id)) skippedBatches.push(batch.id);\n" },
  {
    id: "早已完成也照样开工",
    expect: "场外推上去之后再开：报告早已完成",
    scenario: "batch-push-refused",
    script: "merge",
    // 只改坏「早已完成」那一段：「已提交未推送」的拦截留着，剧本才走得到断言「报告早已完成」的第三轮。
    from: '  if (landedBefore !== "") {\n    const onRemote = await runGit(["merge-base", "--is-ancestor", landedBefore, "origin/main"]);\n    if (onRemote.exitCode !== 0) {\n      return halt(`${found.id} 已提交（${landedBefore}）但还不在远端 main 上。先弄清上一轮为什么没有推送，处理以后再开下一批。`);\n    }\n    alreadyDone = `${found.id} 已在之前的运行里落地并推送（提交 ${landedBefore}），这次没有改动任何东西。`;\n    log(alreadyDone);\n    return null;\n  }\n',
    to: '  if (landedBefore !== "" && (await runGit(["merge-base", "--is-ancestor", landedBefore, "origin/main"])).exitCode !== 0) {\n    return halt(`${found.id} 已提交（${landedBefore}）但还不在远端 main 上。先弄清上一轮为什么没有推送，处理以后再开下一批。`);\n  }\n',
  },
  { id: "已提交没推送当成早已完成", expect: "结论", scenario: "batch-push-refused", script: "merge", from: '    if (onRemote.exitCode !== 0) {\n      return halt(', to: '    if (onRemote.exitCode !== 0 && false) {\n      return halt(' },
  { id: "已提交未推送的批次显示成已落地", expect: "PA-0B 行应如实记着上一轮已提交、未推送", scenario: "batch-push-refused", script: "merge", from: 'if (onRemote.exitCode !== 0) return "已提交，未推送（此前运行）";', to: 'if (onRemote.exitCode !== 0) return "已落地（此前运行）";' },
  { id: "完成后不推总账的最后状态", expect: "这一批的总账完成提交应在远端 main 上", scenario: "batch-merge-conflict", script: "merge", from: "if (sealedCommit.ok && state.done && batchOnRemote) {", to: "if (sealedCommit.ok && state.done && batchOnRemote && false) {" },
  { id: "不把进行中的批次改成未完成", expect: "PA-1A 在总账里的状态", scenario: "batch-gate-stuck", script: "build", from: 'if (noteOf(batch).status !== "进行中") continue;', to: 'if (noteOf(batch).status !== "【改坏】") continue;' },
  { id: "plan.json 不在磁盘上不记待定事项", expect: "总账里应记下计划文件不在", scenario: "batch-plan-problems", script: "merge", from: 'if ((await readBack(PLAN_PATH)) === null) state.pending.push("plan.json 不在磁盘上，已确认的计划没法沿用。");', to: "" },
  { id: "设计文档改过也照常开工", expect: "结论", scenario: "batch-plan-problems", script: "merge", from: "if (planStale) return halt(", to: "if (planStale && false) return halt(" },
  { id: "收尾批按落地提交判断早已完成", expect: "结论", scenario: "batch-wrap-resume", script: "wrap", from: "if (await wrapFinished()) {", to: 'if ((await landedCommit(found)) !== "") {' },
  // ── 开工盘点 ──
  { id: "停在盘点时不画批次一览", expect: "停在盘点时批次一览也要画全：PA-1A 已落地", scenario: "batch-remote", script: "build", from: "const haltHere = async (): Promise<StageOutcome> => {\n    await paintAllRows();\n", to: "const haltHere = async (): Promise<StageOutcome> => {\n" },
  { id: "停在盘点时总账写成核对后停止", expect: "总账的当前阶段", scenario: "batch-remote", script: "build", from: 'ready.stopped ? "开工盘点后停止" : "核对后停止，没有改动任何东西"', to: 'ready.stopped ? "核对后停止，没有改动任何东西" : "开工盘点后停止"' },
  { id: "要合并的分支不在远端也不停下", expect: "意外到达洞「合并本身失败怎么办」", scenario: "batch-branch-missing", script: "merge", from: 'return remote.exitCode === 0 && remote.stdout.trim() !== "" ? [] : [wanted.branch];', to: "return [];" },
  // ── 推送 ──
  { id: "工作分支对齐冲突时停下原因写成推送前停下", expect: "结论", scenario: "batch-remote", script: "build", from: 'state.stopped = label === "工作分支" ? ', to: 'state.stopped = label === "【改坏】" ? ' },
  { id: "推送不了、停下等人之前不记日志", expect: "停下前应记一笔写明洞名的日志", scenario: "batch-remote", script: "build", from: "log(`⏸ 停下来等人：推送不了 main 怎么办——${headline}`);", to: "" },
  // ── 评审 ──
  { id: "第一次停下等人之前不落盘留痕", expect: "第一次停下那一刻留痕里应有两轮第三方确认的结论", scenario: "batch-review-deadlock", script: "build", from: "await writeTrail(batch, batch.title);\n  const remedy = await askReviewDeadlock(batch, open, label, false);", to: "  const remedy = await askReviewDeadlock(batch, open, label, false);" },
  { id: "再修后仍没关不回来再问", expect: "第二次停下时应说明已经再修过一轮", scenario: "batch-review-deadlock", script: "build", from: "const again = await askReviewDeadlock(batch, left, label, true);", to: 'const again = { action: "stop", note: "改坏：没有回来再问" } as ReviewRemedy;' },
  { id: "再修后停下等人之前不落盘留痕", expect: "第二次停下那一刻留痕里应有再修一轮的修订与确认", scenario: "batch-review-deadlock", script: "build", from: "await writeTrail(batch, batch.title);\n  const again = await askReviewDeadlock(batch, left, label, true);", to: "  const again = await askReviewDeadlock(batch, left, label, true);" },
  // 两次停下必须是两个等人点：共用一个洞的话，第一次填的「再修一轮」会在再修之后没再问人又执行一遍。
  { id: "再修后仍没关又回到同一个等人点", expect: "剧本只准备了 1 次答案", scenario: "batch-review-deadlock", script: "build", from: '"再修一轮后意见仍没关怎么办",', to: '"评审意见关不掉怎么办",' },
  { id: "第二次停下等人之前不记日志", expect: "之前应紧挨着一行写明洞名的「⏸」日志", scenario: "batch-review-deadlock", script: "build", from: 'log(`⏸ 停下来等人决定：${batch.id} 再修一轮后意见仍没关怎么办（仍有 ${open.length} 条）。`);', to: "" },
  { id: "第二次停下的等人记录记到第一个等人点名下", expect: "总账里的等人记录：第二次停下记在它自己的等人点上", scenario: "batch-review-deadlock", script: "build", from: '｜${batch.id}｜再修一轮后意见仍没关怎么办｜处置：', to: '｜${batch.id}｜评审意见关不掉怎么办｜处置：' },
  // 合并批的修订轮：修订之后、确认之前先暂存。把这两处的暂存拿掉，确认员被问到时修订员的改动就还在工作区、没进暂存区。
  {
    id: "合并复核的修订轮：确认员看完才暂存",
    expect: "合并确认员被问到时，修订员的改动应已在暂存区",
    scenario: "batch-merge-conflict",
    script: "merge",
    from: '    if (!(await stageAllOrFail(batch))) return { ok: false, skipped: false, stopped: true };\n    const confirmer = spawn(`合并确认员·${batch.id}${round === 0 ? "" : "·二"}`',
    to: '    const confirmer = spawn(`合并确认员·${batch.id}${round === 0 ? "" : "·二"}`',
  },
  {
    id: "再修一轮：确认员看完才暂存",
    expect: "合并确认员被问到时，修订员的改动应已在暂存区",
    scenario: "batch-merge-deadlock",
    script: "merge",
    from: '  if (forMerge && !(await stageAllOrFail(batch))) return null;\n  const confirmer = spawn(forMerge ? `合并确认员·${batch.id}·三`',
    to: "  const confirmer = spawn(forMerge ? `合并确认员·${batch.id}·三`",
  },
  // ── 定点再修、收尾核对、停等记录补回（PA-1A 启动副本上的补丁并回共用脚本）──
  { id: "第一次停下答「再修一轮」之后不关回放缓存", expect: "第一个等人点答「再修一轮」之后、派人之前应先关回放缓存", scenario: "batch-review-tail", script: "build", from: '    if (remedy.action === "retry") await closeReplayCache(`review:${batch.id}:${fingerprint(remedy.note)}`);', to: "" },
  { id: "第二次停下答「再修一轮」之后不关回放缓存", expect: "第二个等人点答「再修一轮」之后、派人之前应先关回放缓存", scenario: "batch-review-tail", script: "build", from: '  if (remedy.action === "retry") await closeReplayCache(`again:${batch.id}:${fingerprint(remedy.note)}`);', to: "" },
  { id: "定点再修不带处置说明", expect: "定点再修的修订员应拿到停下时写进处置说明的每条怎么处理", scenario: "batch-review-tail", script: "build", from: '      directives.trim() === "" ? "处置说明：没有，按意见逐条处理。" : `处置说明：\\n${clip(directives, 3000)}`,', to: '      "处置说明：（改坏：不带）",' },
  { id: "定点再修之后不再停下问人", expect: "停下等人的顺序：再修一轮、定点再修之后又停一次", scenario: "batch-review-deadlock", script: "build", from: "  await writeTrail(batch, batch.title);\n  const last = await askResidualDeadlock(batch, tail, label);", to: '  const last = { action: "accept", note: "改坏：没有再问人" } as ResidualRemedy;' },
  { id: "第三次停下等人之前不落盘留痕", expect: "第三次停下那一刻留痕里应有定点再修的修订与确认", scenario: "batch-review-deadlock", script: "build", from: "await writeTrail(batch, batch.title);\n  const last = await askResidualDeadlock(batch, tail, label);", to: "  const last = await askResidualDeadlock(batch, tail, label);" },
  { id: "第三次停下等人之前不记日志", expect: "之前应紧挨着一行写明洞名的「⏸」日志", scenario: "batch-review-deadlock", script: "build", from: 'log(`⏸ 停下来等人决定：${batch.id} 定点再修后意见仍没关怎么办（仍有 ${open.length} 条）。`);', to: "" },
  { id: "第三次的等人记录记到第二个等人点名下", expect: "总账里的等人记录：第三次停下记在它自己的等人点上", scenario: "batch-review-deadlock", script: "build", from: "｜${batch.id}｜定点再修后意见仍没关怎么办｜处置：", to: "｜${batch.id}｜再修一轮后意见仍没关怎么办｜处置：" },
  { id: "第三个等人点答「主会话已处理」之后不关回放缓存", expect: "第三个等人点答「主会话已处理」之后、派人之前应先关回放缓存", scenario: "batch-review-handled", script: "build", from: '  if (remedy.action === "handled") await closeReplayCache(`residual:${batch.id}:${fingerprint(remedy.note)}`);', to: "" },
  { id: "收尾核对员拿不到主会话的处理说明", expect: "收尾核对员应拿到主会话写下的处理说明", scenario: "batch-review-handled", script: "build", from: "      `处理说明（主会话直接处理，逐条对应意见编号）：${clip(handled, 3000)}`,", to: '      "处理说明：（改坏：不带）",' },
  { id: "主会话在场外处理过这件事不进总账", expect: "主会话在场外处理过剩余意见这件事要进总账待定项", scenario: "batch-review-handled", script: "build", from: "停下时由主会话直接处理——${clip(handled, 600)}；", to: "停下时（改坏）；" },
  { id: "收尾核对没关也往下走", expect: "收尾核对仍说没关：不应进门禁，也不应再问第四次", scenario: "batch-review-handled", script: "build", from: "  if (rest.length > 0) {", to: "  if (rest.length > 0 && false) {" },
  { id: "收尾不补回已提交的停等记录", expect: "收尾应补回已提交版本里有、这次运行没读到的停等记录", scenario: "batch-resume-stops", script: "build", from: "const committedStops = await restoreStopRecords();", to: "const committedStops: string[] = [];" },
  // 补回的记录读了却没放进内存：总账里丢了它，收尾的回读核对必须把它报进未覆盖清单（上面那条只盯总账文件本身，这条盯报告）。
  { id: "补回的记录只读不进内存", expect: "收尾回读核对不应报停等记录丢失", scenario: "batch-resume-stops", script: "build", from: "    if (at === -1) state.holeLog.push(line);\n    else state.holeLog.splice(at, 0, line);", to: "" },
  { id: "补回之后不按时间插、一律接在最后", expect: "补回的记录应按时间插在该在的位置", scenario: "batch-resume-stops", script: "build", from: "    const at = stamp === \"\" ? -1 : state.holeLog.findIndex((one) => stopStampOf(one) > stamp);", to: "    const at = -1;" },
  { id: "补回的记录只取首行、续行丢掉", expect: "收尾应补回已提交版本里有、这次运行没读到的停等记录", scenario: "batch-resume-stops", script: "build", from: "      out[out.length - 1] = `${out[out.length - 1]}\\n${line}`;", to: "" },
  { id: "接续运行收尾不清回放阶段的回读不一致", expect: "接续运行收尾后不应带着回放阶段留下的回读不一致", scenario: "batch-resume-stops", script: "build", from: 'if (state.runNote.includes("接续自")) ledgerProblem = "";', to: "" },
  { id: "从头开始的运行也清回读不一致", expect: "从头开始的运行里，回读不一致应照常进未覆盖清单", scenario: "batch-resume-stops", script: "build", from: 'if (state.runNote.includes("接续自")) ledgerProblem = "";', to: 'ledgerProblem = "";' },
  { id: "收尾重写之前不关回放缓存", expect: "收尾整份重写之前应先关回放缓存", scenario: "batch-resume-stops", script: "build", from: "await closeReplayCache(`wrap:${state.runNote}`);", to: "" },
  { id: "收尾不从已提交的版本读停等记录", expect: "收尾应从已提交的版本读停等记录", scenario: "batch-resume-stops", script: "build", from: '  const committed = await runGit(["show", `HEAD:${LEDGER_PATH}`]);', to: "  const committed = { exitCode: 1, stdout: \"\", stderr: \"改坏\" };" },
  {
    id: "定点再修：确认员看完才暂存",
    expect: "合并确认员被问到时，修订员的改动应已在暂存区",
    scenario: "batch-merge-tail",
    script: "merge",
    from: '  if (forMerge && !(await stageAllOrFail(batch))) return null;\n  const confirmer = spawn(forMerge ? `合并确认员·${batch.id}·四`',
    to: '  const confirmer = spawn(forMerge ? `合并确认员·${batch.id}·四`',
  },
  { id: "启动时读停等记录只留首行", expect: "启动时读回来的停等记录应带着续行", scenario: "batch-stop-continuation", script: "build", from: "  for (const line of stopRecordsOf(old)) {", to: '  for (const line of stopRecordsOf(old).map((one) => one.split("\\n")[0])) {' },
  { id: "收尾补回时把内存里已有的记录再补一条", expect: "收尾补回之后，总账里这条停等记录应恰好一条", scenario: "batch-stop-continuation", script: "build", from: "    if (state.holeLog.some((one) => one.startsWith(line))) continue;", to: "" },
  // ── 可见性 ──
  { id: "派子代理不记日志", expect: "看板上的卡应与「▶」日志一样多（每次派工一张卡）", scenario: "batch-merge-conflict", script: "merge", from: "log(`▶ ${role} 开始：${task}`);", to: "" },
  { id: "检查命令不记起止日志", expect: "看板上的卡应与「▶」日志一样多（每次派工一张卡）", scenario: "batch-merge-conflict", script: "merge", from: "log(`▶ ${label}`);", to: "" },
  // ── 停下等人之前，各轮记录先落盘 ──
  { id: "门禁停下等人之前不落盘", expect: "停下那一刻留痕里应有门禁各轮", scenario: "batch-gate-stuck", script: "build", from: "      await rounds.flush();\n      const handled = await gatePause(", to: "      const handled = await gatePause(" },
  { id: "口径停下等人之前不落盘", expect: "停下那一刻留痕里应有口径对账各轮", scenario: "batch-census-stop", script: "build", from: '      await rounds.flush();\n      log("⏸ 停下来等人：口径对不上怎么办。");\n      const remedy = await hole<CensusRemedy>(\n        "口径对不上怎么办",', to: '      log("⏸ 停下来等人：口径对不上怎么办。");\n      const remedy = await hole<CensusRemedy>(\n        "口径对不上怎么办",' },
  { id: "守卫停下等人之前不落盘", expect: "停下那一刻留痕里应有守卫拦下了什么", scenario: "batch-guard-stuck", script: "build", from: "      await rounds.flush();\n      const remedy = await askGateHole(\n        batch,\n        `批次 ${batch.id}：提交前守卫不通过，且有脚本不能自动处理的问题。`", to: "      const remedy = await askGateHole(\n        batch,\n        `批次 ${batch.id}：提交前守卫不通过，且有脚本不能自动处理的问题。`" },
  // 盯的是结果那一行（它原本在收尾处又记了一遍，两行文字相同，删掉哪一行留痕里都还有——对照因此检不出，重复的那一行已去掉）。
  { id: "并入远端后复查没过不留痕", expect: "留痕应写明并入远端后重跑没过", scenario: "batch-remote-recheck", script: "build", from: '      trail(batch).push(`- 并入远端 main 后重跑门禁：${gates.passed ? "通过" : "没有通过"}`);\n      if (!gates.passed) return recheckGaveUp(batch);', to: "      if (!gates.passed) return recheckGaveUp(batch);" },
  // ── 只含记录目录的提交：守卫只看这一笔会提交的路径 ──
  { id: "记录目录的提交被别处的暂存文件连累", expect: "停下时总账的最后状态应提交", scenario: "batch-guard-stuck", script: "build", from: 'precommit_guard.mjs`, "--", PA_DIR, ...excluded], 180_000);', to: 'precommit_guard.mjs`], 180_000);' },
  { id: "守卫不理会路径限定", expect: "停下时总账的最后状态应提交", scenario: "batch-guard-stuck", tool: "precommit_guard.mjs", from: 'const limit = limitAt === -1 ? [] : ["--", ...process.argv.slice(limitAt + 1)];', to: "const limit = [];" },
  // ── PA-0D 真实运行查出的几处（2026-12-12）──
  { id: "定向测试清单带上辅助文件", expect: "定向测试只点名 *_test.dart", scenario: "batch-targeted-helpers", script: "build", from: 'if (path.endsWith("_test.dart")) merged.push(path);', to: 'if (path.endsWith(".dart")) merged.push(path);' },
  { id: "门禁修满轮数不重跑就停", expect: "修满三轮后应重跑一遍门禁", scenario: "batch-gate-last-fix", script: "build", from: "      if (!environmental) continue;\n", to: "" },
  {
    id: "清理员清完之后暂存失败不看结果",
    expect: "暂存失败就停下，不再派第二轮清理员",
    scenario: "batch-stage-lock",
    script: "build",
    from: "    if (!(await stageAllOrFail(batch))) {\n      await rounds.flush();\n      return { ok: false, stopped: true, skipped: false, edited };\n    }\n",
    to: "    await stageAll();\n",
  },
  {
    id: "合并复核的修订轮暂存失败不看结果",
    expect: "暂存没成功就不派合并确认员",
    scenario: "batch-merge-stage-lock",
    script: "merge",
    from: '    if (!(await stageAllOrFail(batch))) return { ok: false, skipped: false, stopped: true };\n    const confirmer = spawn(`合并确认员·${batch.id}${round === 0 ? "" : "·二"}`',
    to: '    await stageAll();\n    const confirmer = spawn(`合并确认员·${batch.id}${round === 0 ? "" : "·二"}`',
  },
  {
    id: "启动副本不留批次号",
    expect: "修订不带启动参数时启动副本应认得批次",
    scenario: "batch-launch-default",
    script: "build",
    from: 'const LAUNCH_BATCH = "PA-0D-gap";',
    to: 'const LAUNCH_BATCH = "";',
  },
  {
    id: "分支检查不认启动副本里的批次号",
    expect: "不带启动参数时分支检查也要认得批次",
    scenario: "batch-launch-default-merge",
    script: "merge",
    from: 'one.id === (String(args.batch ?? "").trim() || LAUNCH_BATCH));',
    to: 'one.id === String(args.batch ?? "").trim());',
  },
];

/** 并入远端 main 之后重跑门禁停下等人那一刻，磁盘上的 PA-1A 留痕（见 captureTrail）。 */
const recheckTrail = new WeakMap();
/** 提交前守卫停下等人那一刻，磁盘上的 PA-1A 留痕（见 captureTrail）。 */
const guardTrail = new WeakMap();

SCENARIOS.push(
  {
    id: "batch-remote-recheck",
    title: "推送前并入远端 main 的新提交之后重跑门禁没过：停下等人（停下那一刻各轮已在留痕里）；选停止则这一批已提交未推送、留痕写明没过；场外推上去之后再开报告早已完成",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1A", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 8)),
        ask: askWith([
          [
            /^施工员·PA-1A·第1步$/,
            (context) =>
              stepWith(context, (env) =>
                env.updateState((state) => {
                  // 第一遍完整检查通过的同时，别的会话推了 main；并入之后重跑的那一遍完整检查一直过不了。
                  state.hooks.push({
                    stage: "check",
                    after: 1,
                    action: { type: "remoteAdvance", message: "场外提交：别的会话推了 main", writes: [{ path: "docs/remote-2.md", content: "# 场外的改动\n" }] },
                  });
                  state.hooks.push({ stage: "check", after: 1, action: { type: "failNext", stage: "check", times: 99 } });
                }),
              ),
          ],
          [/^门禁修理工·PA-1A·第\d+号$/, () => STUBBORN],
        ]),
        holes: { "门禁或检查过不去怎么办": [captureTrail(REMEDY("stop", "并进来的改动与本批撞了，先停"), recheckTrail, "PA-1A")] },
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-1A", "PA-1A 并入远端 main 后重跑门禁没过，停下：并进来的改动与本批撞了，先停", "已提交，未推送");
          // 修满三轮后流程又重跑了一遍门禁（那一遍也没过），所以没过的轮数是 4：三次在修之前，一次在第三轮修完之后。
          c.has(env.holeLog[0]?.prompt ?? "", "门禁「完整检查」已修 3 轮仍未通过，本批已重试 4 次；这是第 1 次为此停下", "停下时应说明是并入远端之后重跑的门禁没过（重试次数按没过的轮数算，不混进修理工的小结行）");
          hasAtPause(c, recheckTrail, env, "- 推送前并入了远端 main 的新提交（1 个），接着重跑门禁与口径对账", "停下那一刻留痕里应记着并入过远端");
          hasAtPause(c, recheckTrail, env, "- 并入远端 main 后重跑门禁：完整检查：未通过（第 1 轮）", "停下那一刻留痕里应有重跑门禁各轮");
          hasAtPause(c, recheckTrail, env, "- 并入远端 main 后重跑门禁：  修理工第 3 轮：没修好（空跑桩）", "停下那一刻留痕里应有修理工做过什么");
          const trail = read(env, `${REVIEWS}/PA-1A.md`) ?? "";
          c.has(trail, "- 并入远端 main 后重跑门禁：没有通过", "留痕应写明并入远端后重跑没过");
          c.eq(trail.split("- 并入远端 main 后重跑门禁：没有通过").length - 1, 1, "「没有通过」只记一行（收尾处不再重复记一遍）");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-1A] ")), "重跑没过就不推送：PA-1A 不应在远端 main 上");
          c.ok(subjects(env, "origin/main").includes("场外提交：别的会话推了 main"), "场外提交仍在远端 main 上");
        },
        after: async (env) => {
          // 场外处理：故障是剧本注入的，撤掉；把工作分支上这一批的提交推上去。
          await env.heal();
          gitOk(env, ["push", "-q", "origin", "HEAD:main"]);
        },
      },
      {
        ...run("PA-1A", { serial: 2 }),
        verify: async (c, env) => {
          c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
          if (env.result === null) return;
          c.has(env.result.conclusion, `PA-1A 已在之前的运行里落地并推送（提交 ${markOf(env, "PA-1A")}），这次没有改动任何东西。`, "场外推上去之后再开：报告早已完成");
          // 停下那一轮写进留痕的「重跑没过」随提交一起在远端：接续的人看得出这一批当时为什么停下。
          const trail = gitOk(env, ["show", `origin/main:${REVIEWS}/PA-1A.md`]);
          c.has(trail, "- 并入远端 main 后重跑门禁：没有通过", "远端留痕应保留「重跑没过」的记录");
          c.has(trail, "- 并入远端 main 后重跑门禁：  修理工第 3 轮：没修好（空跑桩）", "远端留痕应保留重跑门禁各轮");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "结束时工作区应干净");
        },
      },
    ],
  },
  {
    id: "batch-guard-stuck",
    title: "提交前守卫拦下明文密钥、清理员两轮都没清掉：停下等人（停下那一刻守卫拦下了什么已在留痕里）；场外收走之后再开同一批，带上此前的记录重做并落地",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1A", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 8)),
        ask: askWith([
          [
            /^施工员·PA-1A·第1步$/,
            (context) => stepWith(context, (env) => env.write(`${APP}/lib/dry_secret.dart`, `// 空跑桩：带一眼假密钥的文件\nconst dryKey = "${env.fakeSecret()}";\n`)),
          ],
          [/^提交前清理员·PA-1A·第\d+号$/, () => ({ summary: "没清掉（空跑桩）", changedFiles: [], environmental: false })],
        ]),
        holes: { "门禁或检查过不去怎么办": [captureTrail(REMEDY("stop", "先停下来我看一眼"), guardTrail, "PA-1A")] },
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-1A", "PA-1A 提交前守卫清不掉，停下：先停下来我看一眼");
          c.has(env.holeLog[0]?.prompt ?? "", "提交前守卫不通过，且有脚本不能自动处理的问题", "停下时应说明是守卫拦下了脚本清不掉的东西");
          hasAtPause(c, guardTrail, env, "- 内容级违规：R5 ", "停下那一刻留痕里应有守卫拦下了什么");
          hasAtPause(c, guardTrail, env, "没清掉（空跑桩）", "停下那一刻留痕里应有清理员做过什么");
          c.eq(names(env, /^提交前清理员·PA-1A·第\d+号$/).length, 2, "清理两轮仍不过才停下等人");
          c.ok(!subjects(env, "HEAD").some((one) => one.startsWith("[PA-1A] ")), "被守卫拦下的批次不应有提交");
          // 暂存区里还留着那个带密钥的文件（正是它让守卫停下的）：只含记录目录的总账提交不该被它连累——
          // 那一笔记着这一批为什么停下，不提交的话场外清场时会一起丢掉。它也不会把那个文件带进提交。
          const sealed = subjects(env, "HEAD").includes("[PA-ledger] 总账：PA-1A 未完成");
          c.ok(sealed, "停下时总账的最后状态应提交");
          c.ok(sealed && !gitOk(env, ["show", "--stat", "--format=", "HEAD"]).includes("dry_secret.dart"), "总账提交里不应带上那个带密钥的文件");
        },
      },
      {
        ...run("PA-1A", { serial: 2 }),
        holes: {
          "开工条件不满足怎么办": [
            async ({ env }) => {
              clearWorkspace(env);
              return { action: "retry", note: "带密钥的改动已经场外收走" };
            },
          ],
        },
        verify: async (c, env) => {
          expectLanded(c, env, "PA-1A", { holes: ["开工条件不满足怎么办"] });
          c.eq(names(env, /^提交前清理员/), [], "重做时不再带密钥，不该再叫清理员");
          // 默认演技的施工员这次不写那个带密钥的文件：守卫一次过，带密钥的文件不进远端。
          c.eq(env.git(["cat-file", "-e", `origin/main:${APP}/lib/dry_secret.dart`]).status !== 0, true, "带密钥的文件不应进远端");
          c.has(read(env, LEDGER) ?? "", "｜PA-1A｜门禁或检查过不去怎么办｜处置：stop｜先停下来我看一眼", "上一轮的停等记录应接回来");
        },
      },
    ],
  },
);

// ── PA-0D 真实运行查出的几处（2026-12-12）：定向测试清单、修满轮数后的重跑、暂存失败、启动副本的批次号兜底 ──
SCENARIOS.push(
  {
    id: "batch-targeted-helpers",
    title: "定向测试清单只点名 *_test.dart：本批新增了一个测试辅助文件（自己没有 main），施工员又把它连同用例一起报成测试文件；清单不带上它，记一行日志点名它，辅助文件本身照常进提交",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1A", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 8)),
        ask: askWith([
          [
            /^施工员·PA-1A·第1步$/,
            (context) =>
              stepWith(context, async (env, base) => {
                await env.write(`${APP}/test/l1_golden/dryrun_helper.dart`, "// 空跑桩：被用例导入的辅助文件，自己没有 main。\n");
                await env.write(`${APP}/test/l1_golden/dryrun_helper_test.dart`, "// 空跑桩：真正的用例文件。\n");
                // 施工员把两个都当成「新增或修改的测试文件」报了上来。
                base.testFiles = ["test/l1_golden/dryrun_helper.dart", "test/l1_golden/dryrun_helper_test.dart"];
              }),
          ],
        ]),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-1A");
          c.eq(targetedNames(env), ["test/l1_golden/dryrun_helper_test.dart"], "定向测试只点名 *_test.dart");
          const line = env.logs.find((one) => one.includes("定向测试清单不点名")) ?? "";
          c.has(line, "不点名 1 个不是 *_test.dart 的文件", "去掉辅助文件时记一行日志，写明去掉几个");
          c.has(line, "test/l1_golden/dryrun_helper.dart", "那一行日志应点名被去掉的辅助文件");
          c.eq(env.git(["cat-file", "-e", `origin/main:${APP}/test/l1_golden/dryrun_helper.dart`]).status, 0, "辅助文件本身照常随这一批提交");
        },
      },
    ],
  },
  {
    id: "batch-gate-last-fix",
    title: "门禁第三轮之后才过：修满三轮之后流程重跑了一遍门禁，通过了就接着落地，不停下来等人",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1A", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 8)),
        // 前三遍完整检查都没过，第四遍过了。真实运行里常见的情形是修理工改了测试钉子，要重跑一遍才看得出成效；
        // 修满轮数就不重跑直接停的话，停下时给的还是修复之前的旧摘要，修好了也停（PA-0D 真实运行）。
        ask: askWith([
          [/^施工员·PA-1A·第1步$/, (context) => stepWith(context, setFailure("check", 3))],
          [/^门禁修理工·PA-1A·第\d+号$/, () => STUBBORN],
        ]),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-1A");
          c.eq(checkRuns(env), 4, "修满三轮后应重跑一遍门禁");
          c.eq(names(env, /^门禁修理工·PA-1A·第\d+号$/).length, 3, "修理工恰好派三轮");
          c.ok(env.logs.includes("PA-1A 门禁通过（重试 3 次后）。"), "日志应写明重试三次后通过");
        },
      },
    ],
  },
  {
    id: "batch-stage-lock",
    title: "提交前清理员清完之后暂存失败（.git/index.lock 残留）：运行停下并写明原因，不再派第二轮清理员，也不走去等人那一步",
    fixture: seeded,
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-1A", { serial: 1 }),
        prepare: landed(ORDER.slice(0, 8)),
        ask: askWith([
          [/^施工员·PA-1A·第1步$/, (context) => stepWith(context, (env) => env.write(`${APP}/lib/dry_secret.dart`, `// 空跑桩：带一眼假密钥的文件\nconst dryKey = "${env.fakeSecret()}";\n`))],
          [
            /^提交前清理员·PA-1A·第\d+号$/,
            // 清理员真把密钥清掉了。可在这之前，别的 git 进程在仓库里留下了一个删不掉的 index.lock（0 字节），之后要写索引的 git 命令都失败。
            async ({ env }) => {
              await env.write(`${APP}/lib/dry_secret.dart`, "// 空跑桩：密钥已改成从环境读取\nconst dryKey = String.fromEnvironment('DRY_KEY');\n");
              staleLock(env);
              return { summary: "已把明文密钥改成从环境读取（空跑桩）", changedFiles: [`${APP}/lib/dry_secret.dart`], environmental: false };
            },
          ],
        ]),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-1A", "PA-1A 暂存失败：");
          c.has(env.result?.conclusion ?? "", "index.lock", "停下原因里应带着 git 的报错原文，看得出是 index.lock");
          c.eq(names(env, /^提交前清理员·PA-1A·第\d+号$/).length, 1, "暂存失败就停下，不再派第二轮清理员");
          c.eq(holeNames(env), [], "暂存失败是运行停下，不是停下等人");
          c.ok(!subjects(env, "HEAD").some((one) => one.startsWith("[PA-1A] ")), "不应有这一批的提交");
        },
        after: clearLock,
      },
    ],
  },
  {
    id: "batch-merge-stage-lock",
    title: "合并复核的修订轮：修订员改完之后暂存失败（.git/index.lock 残留）——运行停下并写明原因，不派合并确认员去对着修订前的文本核对",
    fixture: { conflict: true, seed: true },
    prepareEvery: withClock(),
    runs: [
      {
        ...run("PA-0A", { serial: 1 }),
        ask: askWith([
          [
            /^冲突解决员·PA-0A$/,
            async (context) => {
              if (context.nth === 1) return { resolutions: [], counts: "还没解（空跑桩）", deviations: [], changedFiles: [] };
              if (context.nth !== 3) return undefined;
              // 处理复核意见 M1：往冲突文件里补了一行。紧接着别的 git 进程留下了删不掉的 index.lock，这一行还没进暂存区。
              const answer = await fixWithMark(context, MERGE_FIX_MARK);
              staleLock(context.env);
              return answer;
            },
          ],
          [/^合并复核员·PA-0A$/, () => ({ findings: [FINDING("M1")], checkedFiles: [SHARED], countsVerified: true, countsNote: "空跑桩", benignSuspects: [], notChecked: [] })],
        ]),
        verify: async (c, env) => {
          expectNotDone(c, env, "PA-0A", "PA-0A 暂存失败：");
          c.has(env.result?.conclusion ?? "", "index.lock", "停下原因里应带着 git 的报错原文，看得出是 index.lock");
          c.eq(asks(env, /^合并确认员/), [], "暂存没成功就不派合并确认员");
          c.eq(holeNames(env), [], "暂存失败是运行停下，不是停下等人");
        },
        after: clearLock,
      },
    ],
  },
  {
    id: "batch-launch-default",
    title: "启动副本自带批次号：不带启动参数的运行（修订新开的运行就是这样）照样认得要做哪一批并落地；之后再开一次不带参数的，报告早已完成",
    fixture: seeded,
    prepareEvery: withClock(),
    overrides: { build: LAUNCH_BUILD },
    runs: [
      {
        ...run(null, { serial: 1, kind: "build" }),
        prepare: landed(ORDER.slice(0, 7)),
        verify: async (c, env) => {
          expectLanded(c, env, "PA-0D-gap");
          c.ok(env.result !== null && env.result.conclusion.startsWith("PA-0D-gap（"), "修订不带启动参数时启动副本应认得批次");
          c.ok(env.logs.some((one) => one.startsWith("这次运行只做一批：PA-0D-gap。")), "日志里的批次号应来自启动副本");
        },
      },
      {
        ...run(null, { serial: 2, kind: "build" }),
        verify: async (c, env) => {
          c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 900)}`);
          c.has(env.result?.conclusion ?? "", "PA-0D-gap 已在之前的运行里落地并推送", "再开一次不带参数的：报告早已完成");
          c.eq(holeNames(env), [], "早已完成时不应停下等人");
        },
      },
    ],
  },
  {
    id: "batch-launch-default-merge",
    title: "合并批的启动副本不带启动参数：开工盘点里查功能分支时也认得是哪一批，分支不在远端照样停下等人",
    fixture: { missingBranches: ["p1-8-multi-session"], seed: true },
    prepareEvery: withClock(),
    overrides: { merge: LAUNCH_MERGE },
    runs: [
      {
        ...run(null, { serial: 1, kind: "merge" }),
        prepare: landed(ORDER.slice(0, 4)),
        holes: { "分支未就绪怎么办": [REMEDY("stop", "分支还没推")] },
        verify: async (c, env) => {
          c.eq(holeNames(env), ["分支未就绪怎么办"], "不带启动参数时分支检查也要认得批次");
          expectHalt(c, env, "分支未就绪：分支还没推", { holes: ["分支未就绪怎么办"], phases: ["盘点开工条件", "更新总账并交付"] });
          c.has(env.holeLog[0]?.prompt ?? "", "批次 PA-0C 要合并的分支还不在远端", "停下时应说明是启动副本里的那一批");
        },
      },
    ],
  },
);
