#!/usr/bin/env node
// dryrun.mjs —— 带桩空跑入口：把 workflow.dwf.ts（或单批脚本 workflows/batch-*.dwf.ts）按剧本完整执行若干遍，再做哨兵自检与反向对照。
//
// 用法（在仓库根目录）：
//   node docs/development/personal-agent-2026-12-10/tools/dryrun/dryrun.mjs              全部
//   node …/dryrun.mjs --only happy-push,bumpy                                             只跑指定剧本（及其反向对照）
//   node …/dryrun.mjs --list                                                               列出剧本与反向对照
//   node …/dryrun.mjs --no-mutations                                                       不做反向对照
//   node …/dryrun.mjs --jobs 1                                                             同时跑几条剧本（默认 2；本机 8 核）
//   node …/dryrun.mjs --keep                                                               保留临时目录
//   node …/dryrun.mjs --dump                                                               把每次运行的现场写进系统临时目录下的 pa-dryrun-dump/（写剧本时对措辞用）
//   node …/dryrun.mjs --verbose                                                            反向对照检出时，把剧本报的错也打出来（核对是不是靠预期的那条断言检出的）
//
// 三部分：
//   1. 剧本：每条是一次或两次完整运行，途中安排「出状况」，事后核对脚本的结论、总账、留痕和夹具仓库里真实的 git 历史。
//   2. 哨兵：执行器的每一条「不认就报错」各试一次，确认它们真的拦，而不是悄悄放行。
//   3. 反向对照：把脚本（或工具）改坏一处，对应剧本必须报出指定的那条错，证明剧本盯住了那处逻辑。
// 另外核对各剧本的「指纹」互不相同——指纹取自结论、停下等人的顺序、被问到的角色、结束时的口径。
//
// 只在系统临时目录下建夹具仓库；不编译、不测试、不联网，不碰真实仓库的工作区。
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { runHook } from "./actions.mjs";
import { defaultAnswer } from "./behaviors.mjs";
import { buildFixture, censusOf, PA_DIR, seedFrom } from "./fixture.mjs";
import { AAPT2, execute, makeEnv, makeFacade, makeWorld, toJavaScript } from "./harness.mjs";
import { checker, withDefaultHoles } from "./scenarios.mjs";
import { fillLaunchBatch, launchFileName } from "../launch_copy.mjs";
import { MUTATIONS as PLAN_MUTATIONS, SCENARIOS as PLAN_SCENARIOS } from "./scenarios.mjs";
import { MUTATIONS as BATCH_MUTATIONS, SCENARIOS as BATCH_SCENARIOS } from "./batch_scenarios.mjs";

const SCENARIOS = [...PLAN_SCENARIOS, ...BATCH_SCENARIOS];
const MUTATIONS = [...PLAN_MUTATIONS, ...BATCH_MUTATIONS];

const HERE = dirname(fileURLToPath(import.meta.url));
const TOOLS_SOURCE = join(HERE, "..");
const SCRIPT = join(HERE, "..", "..", "workflow.dwf.ts");
/** 单批脚本：workflows/batch-<类型>.dwf.ts，类型是 merge / build / wrap。 */
const SCRIPTS = join(HERE, "..", "..", "workflows");
const RECORDS = join(HERE, "..", "..");
const LEDGER = `${PA_DIR}/LEDGER.md`;

// 去类型用的是 Node 的实验特性，每次启动都会打一行警告。这里只静音这一类，别的警告照常打到标准错误。
for (const listener of process.listeners("warning")) {
  if (listener.name === "onWarning") process.removeListener("warning", listener);
}
process.on("warning", (warning) => {
  if (warning.name !== "ExperimentalWarning") console.error(String(warning));
});

const brief = (error) => String(error?.stack ?? error).slice(0, 900);
const pad = (text, width) => String(text).padEnd(width);

function parseArgs(argv) {
  const options = { only: null, jobs: 2, mutations: true, keep: false, list: false, dump: false, verbose: false };
  for (let index = 0; index < argv.length; index += 1) {
    const one = argv[index];
    if (one === "--list") options.list = true;
    else if (one === "--no-mutations") options.mutations = false;
    else if (one === "--keep") options.keep = true;
    else if (one === "--dump") options.dump = true;
    else if (one === "--verbose") options.verbose = true;
    else if (one === "--only") options.only = String(argv[++index] ?? "").split(",").map((text) => text.trim()).filter(Boolean);
    else if (one === "--jobs") options.jobs = Math.max(1, Math.min(4, Number(argv[++index]) || 2));
    else throw new Error(`不认识的参数：${one}`);
  }
  return options;
}

/** 字符串替换，锚点必须恰好出现一次：出现零次说明脚本已经改了样子，这条对照得跟着改；多次说明会改到别处。 */
function replaceOnce(text, from, to, label) {
  const count = text.split(from).length - 1;
  if (count !== 1) throw new Error(`${label}：锚点出现了 ${count} 次（应恰好 1 次）：${from.slice(0, 80)}`);
  return text.replace(from, () => to);
}

function dumpEnv(env) {
  const dir = join(tmpdir(), "pa-dryrun-dump");
  mkdirSync(dir, { recursive: true });
  let ledger = null;
  try {
    ledger = readFileSync(join(env.repo, LEDGER), "utf8");
  } catch {
    ledger = null;
  }
  const bundle = {
    conclusion: env.result?.conclusion ?? null,
    error: env.error === null ? null : String(env.error?.stack ?? env.error),
    notCovered: env.result?.notCovered ?? null,
    findings: env.result?.findings ?? null,
    holes: env.holeLog.map((one) => ({ name: one.name, visit: one.visit, prompt: one.prompt })),
    asks: env.askLog.map((one) => ({ name: one.name, nth: one.nth, prompt: one.prompt.slice(0, 1500) })),
    phases: env.phases,
    logs: env.logs,
    artifacts: env.artifacts.map((one) => ({ kind: one.kind, id: one.id, path: one.path })),
    ledger,
    commands: env.commands.length,
  };
  const name = `${env.runId}.json`.replace(/[^A-Za-z0-9.-]/g, "_");
  writeFileSync(join(dir, name), JSON.stringify(bundle, null, 1));
}

/** 一次剧本演出：建夹具，逐轮运行、核对；某一轮核对不过就不再往下演。
 *  剧本各轮没指定脚本时用大脚本；指定了 run.script（merge / build / wrap）就用那一份单批脚本。
 *  脚本文本的来源有两层：剧本自己用 overrides 指定的（例如「这一条演的是启动副本」）在最下，调用方传入的 override 在其上
 *  （反向对照改坏的那一份）——改坏的是剧本正在演的那一份，而不是仓库里装配出来的那一份。 */
async function play(scenario, { source, overrides = {}, toolEdits = {}, dump = false, base }) {
  const c = checker();
  const work = mkdtempSync(join(base, `${scenario.id}-`));
  const envs = [];
  const started = Date.now();
  const scripts = new Map();
  const texts = { ...scenario.overrides, ...overrides };
  const javascriptFor = (kind) => {
    if (kind === undefined) return toJavaScript(source);
    if (!scripts.has(kind)) scripts.set(kind, toJavaScript(texts[kind] ?? readFileSync(join(SCRIPTS, `batch-${kind}.dwf.ts`), "utf8")));
    return scripts.get(kind);
  };
  const { seed, ...fixtureOptions } = scenario.fixture ?? {};
  // seed：true = 带上记录目录里现成的计划与工单；函数 = 在那一份的基础上改（演「计划里记着某分支不采用」等情形）。
  const seeded = seed ? seedFrom(RECORDS) : undefined;
  try {
    const fixture = buildFixture(join(work, "fx"), { ...fixtureOptions, toolsSource: TOOLS_SOURCE, toolEdits, seed: typeof seed === "function" ? seed(seeded) : seeded });
    for (const [index, run] of scenario.runs.entries()) {
      const env = makeEnv({ root: join(work, `run${index + 1}`), fixture, runId: run.id, scenarioId: scenario.id });
      envs.push(env);
      // 上一轮注入的失败不带进下一轮（状态文件是跨轮共用的）；要跨轮保留的故障由剧本在 prepare / after 里明确设置。
      if (index > 0) {
        env.updateState((state) => {
          state.fail = { analyze: 0, test: 0, check: 0, build: 0 };
          state.busyMode = "idle";
          state.formatSilent = false;
          state.aapt = "ok";
          state.mergeRefuse = 0;
        });
      }
      try {
        // 剧本级的准备对每一次运行都做（比如给每次运行各一份状态文件上假时钟）；单次运行的准备在其后。
        if (scenario.prepareEvery) await scenario.prepareEvery(env);
        if (run.prepare) await run.prepare(env);
        env.result = await execute(javascriptFor(run.script), env, { holes: withDefaultHoles(run.holes), ask: run.ask, args: run.args, resumedFrom: run.resumedFrom });
      } catch (error) {
        env.error = error;
      }
      try {
        if (run.verify) await run.verify(c, env);
      } catch (error) {
        c.fails.push(`剧本核对时自己出错了：${brief(error)}`);
      }
      if (dump) dumpEnv(env);
      if (c.fails.length > 0) break;
      if (run.after) await run.after(env);
    }
  } catch (error) {
    c.fails.push(`剧本自己出错了：${brief(error)}`);
  }
  return { scenario, fails: c.fails, envs, seconds: (Date.now() - started) / 1000, work };
}

/** 指纹：结论、停下等人的顺序、被问到的角色（去掉批次号与序号）、结束时的口径、执行过的全部命令。
 *  两条剧本指纹相同，说明它们把脚本驱动到了同一条路上——其中一条没有走到新的分支。 */
function fingerprint(envs) {
  const parts = envs.map((env) => ({
    conclusion: env.result?.conclusion ?? `出错：${String(env.error?.message ?? env.error)}`,
    holes: env.holeLog.map((one) => one.name),
    roles: [...new Set(env.askLog.map((one) => one.name.replace(/PA-[0-9A-Za-z-]+/g, "PA-X").replace(/第\d+/g, "第N").replace(/第[一二三四五六七八九十]+章/g, "第N章").replace(/·[一二三四]$/, "·N")))].sort(),
    counted: env.result === null ? null : (() => { try { return censusOf(env.repo).counted; } catch { return null; } })(),
    commands: createHash("sha1").update(JSON.stringify(env.commands)).digest("hex").slice(0, 12),
  }));
  return createHash("sha1").update(JSON.stringify(parts)).digest("hex").slice(0, 10);
}

function reportFails(fails) {
  for (const one of fails.slice(0, 14)) console.error(`      · ${one.replace(/\n/g, " ⏎ ").slice(0, 700)}`);
  if (fails.length > 14) console.error(`      · ……另有 ${fails.length - 14} 条`);
}

async function pool(items, jobs, worker) {
  const results = new Array(items.length);
  let next = 0;
  await Promise.all(
    Array.from({ length: Math.min(jobs, items.length) }, async () => {
      for (;;) {
        const index = next;
        next += 1;
        if (index >= items.length) return undefined;
        results[index] = await worker(items[index], index);
      }
    }),
  );
  return results;
}

/** 哨兵自检：执行器每一条「不认就报错」各试一次，另确认钩子机制真的动了远端。 */
async function canaries() {
  const c = checker();
  const base = mkdtempSync(join(tmpdir(), "pa-dryrun-canary-"));
  let total = 0;
  try {
    const fixture = buildFixture(join(base, "fx"), { toolsSource: TOOLS_SOURCE });
    const env = makeEnv({ root: join(base, "run"), fixture, runId: "canary", scenarioId: "canary" });
    const world = makeWorld(env);
    const mustThrow = async (label, action, expected) => {
      total += 1;
      try {
        await action();
        c.fails.push(`没拦住：${label}`);
      } catch (error) {
        if (!String(error?.message ?? error).includes(expected)) c.fails.push(`拦的位置不对：${label} → ${brief(error)}`);
      }
    };
    const mustRefuse = (label, outcome, expected) => {
      total += 1;
      if (outcome.exitCode !== 99 || !String(outcome.stderr).includes(expected)) {
        c.fails.push(`没拦住：${label} → 退出码 ${outcome.exitCode}，输出 ${String(outcome.stderr).slice(0, 200)}`);
      }
    };
    const facade = makeFacade(env, {});
    await mustThrow("工作流用了没登记的命令", () => world.run("bash", ["-c", "echo 空跑"]), "没登记的命令");
    await mustThrow("没登记的子代理角色", () => defaultAnswer({ name: "没登记的角色", nth: 1, prompt: "", env }), "没有匹配的子代理规则");
    await mustThrow("子代理名称重复", () => facade.agent("哨兵甲", "空跑") && facade.agent("哨兵甲", "空跑"), "名称在一次运行里重复出现");
    await mustThrow("到达没准备答案的洞", () => facade.hole("分支未就绪怎么办", "空跑哨兵"), "意外到达洞");
    const limited = makeFacade(env, { holes: { 分支未就绪怎么办: [() => ({ action: "retry", skipBranches: [], note: "空跑哨兵" })] } });
    await limited.hole("分支未就绪怎么办", "空跑哨兵");
    await mustThrow("洞的答案用完了", () => limited.hole("分支未就绪怎么办", "空跑哨兵"), "剧本只准备了 1 次答案");
    await mustThrow("没登记的钩子动作", () => runHook(env.readState(), { type: "rm" }), "未登记的钩子动作");
    await mustThrow("没预期的 aapt2 调用", () => world.run(AAPT2, ["dump", "xmltree", "空跑"]), "未预期的 aapt2 调用");
    mustRefuse("假 npm 不认 build:ios", await world.run("npm", ["run", "build:ios"]), "未预期的调用");
    mustRefuse("假 npm 不认 install", await world.run("npm", ["install"]), "未预期的调用");
    mustRefuse("假 dart 不认 analyze", await world.run("dart", ["analyze"]), "未预期的调用");
    mustRefuse("假 pgrep 参数不对", await world.run("pgrep", ["-f", "空跑"]), "未预期的调用");
    await mustThrow("往没登记的看板报数据", () => facade.report({}, "没登记的看板"), "往没登记过的看板");
    total += 1;
    const which = await world.run("which", ["npm"]);
    c.eq(which.stdout.trim(), join(env.root, "bin", "npm"), "子进程 PATH 上排第一的 npm 应是空跑的假 npm");
    total += 1;
    env.updateState((state) =>
      void state.hooks.push({ stage: "check", after: 1, action: { type: "remoteAdvance", message: "哨兵：场外提交", writes: [{ path: "docs/canary.txt", content: "哨兵\n" }] } }),
    );
    const check = await world.run("npm", ["run", "check"]);
    // 场外提交推到的是裸远端；工作克隆里的远端跟踪分支要取回一次才会更新。
    env.git(["fetch", "-q", "origin"]);
    const head = env.git(["log", "--format=%s", "-1", "origin/main"]);
    c.ok(check.exitCode === 0 && head.status === 0 && head.stdout.trim() === "哨兵：场外提交", `钩子 remoteAdvance 应真的把场外提交推上远端 main：退出码 ${check.exitCode}，远端顶端「${head.stdout.trim()}」`);
    // 合并被拒的拦截只拦 mergeRefuse 次 git merge --no-ff（退出码与输出照实测抄），用完以后真正的 git 照常执行。
    total += 1;
    env.updateState((state) => void (state.mergeRefuse = 1));
    const refused = await world.run("git", ["-c", "core.quotepath=false", "merge", "--no-ff", "--no-commit", "origin/哨兵不存在的分支"]);
    const live = await world.run("git", ["-c", "core.quotepath=false", "merge", "--no-ff", "--no-commit", "origin/哨兵不存在的分支"]);
    c.ok(
      refused.exitCode === 2 && String(refused.stderr).includes("would be overwritten by merge") && live.exitCode !== 2 && env.readState().mergeRefuse === 0,
      `钩子 mergeRefuse 应只拦一次 git merge --no-ff（第一次退出码 ${refused.exitCode}，第二次 ${live.exitCode}，还剩 ${env.readState().mergeRefuse} 次）`,
    );
    // 装在夹具远端上的 pre-receive 钩子应真的拒收推送：本机全局 git 配置把 core.hooksPath 指到了别处，仓库自己的 hooks 目录会被忽略，
    // 所以这里要像剧本那样给夹具的裸远端单独指回去；指了还不生效，说明拒收推送的剧本演的是空壳。
    total += 1;
    const hooks = join(env.origin, "hooks");
    env.git(["--git-dir", env.origin, "config", "core.hooksPath", hooks]);
    const hook = join(hooks, "pre-receive");
    writeFileSync(hook, "#!/bin/sh\necho 哨兵：拒收 >&2\nexit 1\n");
    chmodSync(hook, 0o755);
    const denied = env.git(["push", "-q", "origin", "HEAD:refs/heads/canary-refused"]);
    rmSync(hook, { force: true });
    c.ok(denied.status !== 0, `装在夹具远端上的 pre-receive 钩子应真的拒收推送（退出码 ${denied.status}，输出 ${String(denied.stderr).slice(0, 120)}）`);
    // 钩子 failNext：被触发之后，只让它点名的检查命令下一次失败（没点名的照常，用完以后照常）。
    total += 1;
    env.updateState((state) => void state.hooks.push({ stage: "test", after: 1, action: { type: "failNext", stage: "analyze" } }));
    const armed = await world.run("npm", ["run", "test:android"]);
    const broken = await world.run("npm", ["run", "analyze:android"]);
    const mended = await world.run("npm", ["run", "analyze:android"]);
    c.ok(
      armed.exitCode === 0 && broken.exitCode !== 0 && mended.exitCode === 0,
      `钩子 failNext 应只让点名的检查命令下一次失败（定向测试退出码 ${armed.exitCode}，静态检查两次：${broken.exitCode}、${mended.exitCode}）`,
    );
    // 装配出来的三类脚本各自带着哪几处等人点：分支检查只进合并脚本，发行包那处只进收尾脚本，合并本身失败那处只进合并脚本。
    // 装配器的「只进某类脚本」补丁一旦失效（锚点没对上时装配会失败，但锚点对上了却删错、漏删不会），剧本未必走到，这里直接对名单。
    total += 1;
    const expectedHoles = {
      merge: ["开工条件不满足怎么办", "门禁或检查过不去怎么办", "推送不了 main 怎么办", "评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办", "定点再修后意见仍没关怎么办", "分支未就绪怎么办", "口径对不上怎么办", "合并本身失败怎么办"],
      build: ["开工条件不满足怎么办", "门禁或检查过不去怎么办", "推送不了 main 怎么办", "评审意见关不掉怎么办", "再修一轮后意见仍没关怎么办", "定点再修后意见仍没关怎么办", "口径对不上怎么办"],
      wrap: ["开工条件不满足怎么办", "门禁或检查过不去怎么办", "推送不了 main 怎么办", "口径对不上怎么办", "发行包构建没过怎么办"],
    };
    for (const kind of Object.keys(expectedHoles)) {
      const script = readFileSync(join(SCRIPTS, `batch-${kind}.dwf.ts`), "utf8");
      const holes = [...script.matchAll(/await hole<\w+>\(\s*"([^"]+)"/g)].map((one) => one[1]);
      c.eq(holes, expectedHoles[kind], `${kind} 脚本的等人点名单`);
    }
    // 仓库里的三个单批脚本必须与装配结果逐字一致，洞都不带函数体。带函数体的洞是运行时填过、被写回脚本文件的样子：
    // 空跑的洞桩只认名字与提示、照剧本作答，发现不了它；真跑起来那一处却不再停下等人，照旧答案执行。装配自检（--check）两样都查。
    total += 1;
    const assembled = spawnSync(process.execPath, [join(TOOLS_SOURCE, "build_batch_workflows.mjs"), "--check"], { encoding: "utf8" });
    // 自检没过时抛的是 Error，Node 打印的末尾两行是堆栈与版本号：报错原因取「Error: 」那一行。
    const reason = /^Error: (.*)$/m.exec(`${assembled.stdout}${assembled.stderr}`)?.[1] ?? `退出后没有任何说明（stdout ${assembled.stdout.length} 字符，stderr ${assembled.stderr.length} 字符）`;
    c.ok(assembled.status === 0, `装配自检应通过：仓库里的单批脚本与装配结果逐字一致、没有带着洞体（退出码 ${assembled.status}；${reason.slice(0, 300)}）`);
    // 装配器的 --launch：生成的启动副本与 workflows/ 里那一类脚本只差兜底的那一行；同名副本已有时拒绝覆盖；没有的批次、与 --check 同用都报错。
    // 修订新开的运行不带启动参数，启动副本靠那一行认得要做哪一批（2026-12-12 PA-0D）。
    const launchDir = join(base, "launch");
    const launchOf = (batchId, extra = []) =>
      spawnSync(process.execPath, [join(TOOLS_SOURCE, "build_batch_workflows.mjs"), "--launch", batchId, "--launch-dir", launchDir, ...extra], { encoding: "utf8" });
    const why = (result) => `${result.status}；${`${result.stdout}${result.stderr}`.split("\n").find((one) => one.startsWith("Error: ")) ?? ""}`.slice(0, 260);
    const made = launchOf("PA-0D-gap");
    const copy = join(launchDir, launchFileName("PA-0D-gap", "施工批"));
    total += 1;
    c.ok(
      made.status === 0 && existsSync(copy) && readFileSync(copy, "utf8") === fillLaunchBatch(readFileSync(join(SCRIPTS, "batch-build.dwf.ts"), "utf8"), "PA-0D-gap"),
      `装配器 --launch 应生成启动副本，且与装配结果只差兜底的那一行（退出码 ${why(made)}）`,
    );
    total += 1;
    const again = launchOf("PA-0D-gap");
    c.ok(again.status !== 0 && `${again.stderr}`.includes("不覆盖"), `同名启动副本已有时应拒绝覆盖（退出码 ${why(again)}）`);
    total += 1;
    const unknown = launchOf("PA-9Z");
    c.ok(unknown.status !== 0 && `${unknown.stderr}`.includes("没有叫"), `没有的批次号应报错（退出码 ${why(unknown)}）`);
    total += 1;
    const mixed = launchOf("PA-0D-gap", ["--check"]);
    c.ok(mixed.status !== 0 && `${mixed.stderr}`.includes("不与 --check 同用"), `--launch 与 --check 同用应报错（退出码 ${why(mixed)}）`);
    total += 1;
    const stillSame = spawnSync(process.execPath, [join(TOOLS_SOURCE, "build_batch_workflows.mjs"), "--check"], { encoding: "utf8" });
    c.ok(stillSame.status === 0, `生成启动副本不应改动 workflows/ 里的三份脚本（--check 退出码 ${stillSame.status}）`);
  } catch (error) {
    c.fails.push(`哨兵自检自己出错了：${brief(error)}`);
  } finally {
    rmSync(base, { recursive: true, force: true });
  }
  return { fails: c.fails, total };
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  if (options.list) {
    console.log("剧本：");
    for (const one of SCENARIOS) console.log(`  ${pad(one.id, 16)} ${one.runs.length} 次运行  ${one.title}`);
    console.log("反向对照：");
    for (const one of MUTATIONS) console.log(`  ${pad(one.scenario, 16)} ${one.id}${one.tool ? `（改工具 ${one.tool}）` : ""}`);
    return 0;
  }
  const known = new Set(SCENARIOS.map((one) => one.id));
  if (options.only !== null) {
    for (const one of options.only) {
      if (!known.has(one)) throw new Error(`没有这条剧本：${one}（可用 --list 查看）`);
    }
  }
  const source = readFileSync(SCRIPT, "utf8");
  const scenarios = SCENARIOS.filter((one) => options.only === null || options.only.includes(one.id));
  const mutations = MUTATIONS.filter((one) => options.mutations && scenarios.some((scenario) => scenario.id === one.scenario));
  const base = mkdtempSync(join(tmpdir(), "pa-dryrun-"));
  const started = Date.now();
  let failed = 0;
  try {
    console.log(`空跑：${scenarios.length} 条剧本，默认 ${options.jobs} 条同时跑。`);
    const outcomes = await pool(scenarios, options.jobs, async (scenario) => {
      const outcome = await play(scenario, { source, dump: options.dump, base });
      const mark = outcome.fails.length === 0 ? "通过" : "失败";
      console.log(`  [${mark}] ${pad(scenario.id, 16)} ${outcome.envs.length} 次运行  ${outcome.seconds.toFixed(1)} 秒  ${scenario.title}`);
      if (outcome.fails.length > 0) reportFails(outcome.fails);
      return outcome;
    });
    failed += outcomes.filter((one) => one.fails.length > 0).length;

    if (options.mutations) {
      console.log(`反向对照：${mutations.length} 条。`);
      const detected = await pool(mutations, options.jobs, async (mutation) => {
        let script = source;
        const scenario = SCENARIOS.find((one) => one.id === mutation.scenario);
        const overrides = {};
        const toolEdits = {};
        let anchorProblem = null;
        try {
          if (mutation.tool !== undefined) toolEdits[mutation.tool] = (text) => replaceOnce(text, mutation.from, mutation.to, mutation.id);
          // 改的是剧本正在演的那一份：剧本自己指定了脚本文本（启动副本）就从它改起，没有才读仓库里装配出来的。
          else if (mutation.script !== undefined) {
            overrides[mutation.script] = replaceOnce(
              scenario?.overrides?.[mutation.script] ?? readFileSync(join(SCRIPTS, `batch-${mutation.script}.dwf.ts`), "utf8"),
              mutation.from,
              mutation.to,
              mutation.id,
            );
          } else script = replaceOnce(source, mutation.from, mutation.to, mutation.id);
        } catch (error) {
          anchorProblem = brief(error);
        }
        if (anchorProblem !== null) {
          console.log(`  [失败] ${pad(mutation.scenario, 16)} ${mutation.id}：锚点对不上`);
          console.error(`      · ${anchorProblem.replace(/\n/g, " ⏎ ")}`);
          return { id: mutation.id, ok: false };
        }
        const outcome = await play(scenario, { source: script, overrides, toolEdits, base });
        const hit = outcome.fails.filter((one) => one.includes(mutation.expect));
        const ok = hit.length > 0;
        console.log(`  [${ok ? "检出" : "失败"}] ${pad(mutation.scenario, 16)} ${mutation.id}${mutation.tool ? `（改工具 ${mutation.tool}）` : mutation.script ? `（改单批脚本 ${mutation.script}）` : ""}`);
        // 检出只说明「剧本报的错里有一条带着指定的断言名」。报的别的错一并列出来，才看得出是靠哪条断言检出的、脚本被改坏之后实际走到了哪一步。
        if (ok && options.verbose) {
          for (const one of outcome.fails) console.error(`      · ${one.replace(/\n/g, " ⏎ ").slice(0, 400)}`);
        }
        if (!ok) {
          if (outcome.fails.length === 0) console.error("      · 把这处改坏以后剧本仍然全过：剧本没盯住这处逻辑");
          else {
            console.error(`      · 报了 ${outcome.fails.length} 条错，但没有一条提到「${mutation.expect}」：`);
            reportFails(outcome.fails.slice(0, 4));
          }
        }
        return { id: mutation.id, ok };
      });
      failed += detected.filter((one) => !one.ok).length;
    }

    const seen = new Map();
    for (const outcome of outcomes) {
      const print = fingerprint(outcome.envs);
      if (seen.has(print)) {
        failed += 1;
        console.log(`  [失败] 指纹相同：${seen.get(print)} 与 ${outcome.scenario.id}（${print}）——两条剧本走到了同一条路上`);
      } else {
        seen.set(print, outcome.scenario.id);
        console.log(`  指纹 ${print}  ${outcome.scenario.id}`);
      }
    }

    console.log("哨兵自检：");
    const guard = await canaries();
    for (const one of guard.fails.slice(0, 10)) console.error(`      · ${one.replace(/\n/g, " ⏎ ").slice(0, 700)}`);
    failed += guard.fails.length;
    console.log(`  ${guard.fails.length === 0 ? "通过" : "失败"}：${guard.total} 项，${guard.fails.length} 项不对。`);

    const minutes = (Date.now() - started) / 60000;
    console.log(
      failed === 0
        ? `空跑全部通过：${scenarios.length} 条剧本、${mutations.length} 条反向对照、${guard.total} 项哨兵，指纹互不相同，用时 ${minutes.toFixed(1)} 分钟。`
        : `空跑有 ${failed} 处不对，用时 ${minutes.toFixed(1)} 分钟。${options.keep ? `现场保留在 ${base}` : ""}`,
    );
    return failed === 0 ? 0 : 1;
  } finally {
    if (options.keep) console.log(`临时目录保留：${base}`);
    else rmSync(base, { recursive: true, force: true });
  }
}

process.exitCode = await main();
