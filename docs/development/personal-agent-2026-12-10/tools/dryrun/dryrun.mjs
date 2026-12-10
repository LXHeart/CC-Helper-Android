#!/usr/bin/env node
// dryrun.mjs —— 带桩空跑入口：把 workflow.dwf.ts 按剧本完整执行若干遍，再做哨兵自检与反向对照。
//
// 用法（在仓库根目录）：
//   node docs/development/personal-agent-2026-12-10/tools/dryrun/dryrun.mjs              全部
//   node …/dryrun.mjs --only happy-push,bumpy                                             只跑指定剧本（及其反向对照）
//   node …/dryrun.mjs --list                                                               列出剧本与反向对照
//   node …/dryrun.mjs --no-mutations                                                       不做反向对照
//   node …/dryrun.mjs --jobs 1                                                             同时跑几条剧本（默认 2；本机 8 核）
//   node …/dryrun.mjs --keep                                                               保留临时目录
//   node …/dryrun.mjs --dump                                                               把每次运行的现场写进系统临时目录下的 pa-dryrun-dump/（写剧本时对措辞用）
//
// 三部分：
//   1. 剧本：每条是一次或两次完整运行，途中安排「出状况」，事后核对脚本的结论、总账、留痕和夹具仓库里真实的 git 历史。
//   2. 哨兵：执行器的每一条「不认就报错」各试一次，确认它们真的拦，而不是悄悄放行。
//   3. 反向对照：把脚本（或工具）改坏一处，对应剧本必须报出指定的那条错，证明剧本盯住了那处逻辑。
// 另外核对各剧本的「指纹」互不相同——指纹取自结论、停下等人的顺序、被问到的角色、结束时的口径。
//
// 只在系统临时目录下建夹具仓库；不编译、不测试、不联网，不碰真实仓库的工作区。
import { createHash } from "node:crypto";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { runHook } from "./actions.mjs";
import { defaultAnswer } from "./behaviors.mjs";
import { buildFixture, censusOf, PA_DIR } from "./fixture.mjs";
import { AAPT2, execute, makeEnv, makeFacade, makeWorld, toJavaScript } from "./harness.mjs";
import { MUTATIONS, SCENARIOS, checker, withDefaultHoles } from "./scenarios.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const TOOLS_SOURCE = join(HERE, "..");
const SCRIPT = join(HERE, "..", "..", "workflow.dwf.ts");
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
  const options = { only: null, jobs: 2, mutations: true, keep: false, list: false, dump: false };
  for (let index = 0; index < argv.length; index += 1) {
    const one = argv[index];
    if (one === "--list") options.list = true;
    else if (one === "--no-mutations") options.mutations = false;
    else if (one === "--keep") options.keep = true;
    else if (one === "--dump") options.dump = true;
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

/** 一次剧本演出：建夹具，逐轮运行、核对；某一轮核对不过就不再往下演。 */
async function play(scenario, { source, toolEdits = {}, dump = false, base }) {
  const c = checker();
  const work = mkdtempSync(join(base, `${scenario.id}-`));
  const envs = [];
  const started = Date.now();
  try {
    const fixture = buildFixture(join(work, "fx"), { ...scenario.fixture, toolsSource: TOOLS_SOURCE, toolEdits });
    const scriptJs = toJavaScript(source);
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
        });
      }
      try {
        if (run.prepare) await run.prepare(env);
        env.result = await execute(scriptJs, env, { holes: withDefaultHoles(run.holes), ask: run.ask });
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
    roles: [...new Set(env.askLog.map((one) => one.name.replace(/PA-[0-9A-Za-z-]+/g, "PA-X").replace(/第\d+/g, "第N").replace(/第[一二三四五六七八九十]+章/g, "第N章").replace(/·[一二三]$/, "·N")))].sort(),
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
        const toolEdits = {};
        let anchorProblem = null;
        try {
          if (mutation.tool === undefined) script = replaceOnce(source, mutation.from, mutation.to, mutation.id);
          else toolEdits[mutation.tool] = (text) => replaceOnce(text, mutation.from, mutation.to, mutation.id);
        } catch (error) {
          anchorProblem = brief(error);
        }
        if (anchorProblem !== null) {
          console.log(`  [失败] ${pad(mutation.scenario, 16)} ${mutation.id}：锚点对不上`);
          console.error(`      · ${anchorProblem.replace(/\n/g, " ⏎ ")}`);
          return { id: mutation.id, ok: false };
        }
        const scenario = SCENARIOS.find((one) => one.id === mutation.scenario);
        const outcome = await play(scenario, { source: script, toolEdits, base });
        const hit = outcome.fails.filter((one) => one.includes(mutation.expect));
        const ok = hit.length > 0;
        console.log(`  [${ok ? "检出" : "失败"}] ${pad(mutation.scenario, 16)} ${mutation.id}${mutation.tool ? `（改工具 ${mutation.tool}）` : ""}`);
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
