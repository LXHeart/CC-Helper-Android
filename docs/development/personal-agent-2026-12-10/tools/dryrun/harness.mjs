// harness.mjs —— 空跑执行器：把工作流脚本（workflow.dwf.ts 或 workflows/batch-*.dwf.ts）去掉类型后真的执行一遍，只把「门面」换成桩。
// 真的：git、node、口径 / 审计 / 守卫三个工具、脚本内嵌的 node -e 小脚本、写盘与读回。
// 假的：npm（不编译不测试）、dart（只认 format）、sleep 与 pgrep（不等待）、aapt2（看剧本给答案）、
//       git merge --no-ff（剧本说要它开始不了就开始不了，见 refusedMerge）；
//       子代理与洞按剧本作答。任何没登记的命令、角色、洞、钩子动作都直接报错。
import { spawnSync } from "node:child_process";
import { chmodSync, copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { stripTypeScriptTypes } from "node:module";
import { fileURLToPath } from "node:url";
import { tmpdir } from "node:os";
import { defaultAnswer } from "./behaviors.mjs";
import { APP, PA_DIR, censusOf, mutate, syncNails } from "./fixture.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
/** 与 workflow.dwf.ts 里 buildRelease() 用的是同一个绝对路径。 */
export const AAPT2 = "/Users/LXH/Library/Android/sdk/build-tools/37.0.0/aapt2";
const COMMANDS = new Set(["git", "node", "npm", "dart", "sleep", "pgrep", "date", "which"]);

const WORKFLOW = "__dryrun_workflow__";
/** 与运行环境一样：脚本整体包在一个异步函数里执行，门面的名字是函数参数，所以脚本里可以有顶层 await 与顶层 return。 */
const HEAD = `async function ${WORKFLOW}(world, agent, model, log, report, artifact, phase, hole, run, args) {\n"use strict";\n`;

/** TypeScript 源码 → 可执行的 JavaScript（一个函数定义）。运行环境怎么转译这里管不到，但去类型后的语义是一样的。 */
export function toJavaScript(source) {
  if (typeof stripTypeScriptTypes !== "function") {
    throw new Error("空跑需要 Node 22.13 及以上（node:module 的 stripTypeScriptTypes）");
  }
  return stripTypeScriptTypes(`${HEAD}${source}\n}`, { mode: "strip" });
}

/** 假 npm / 假 dart / 假 pgrep / 假 sleep 放进夹具自己的 bin 目录，排在 PATH 最前。 */
function installShims(root) {
  const bin = join(root, "bin");
  mkdirSync(bin, { recursive: true });
  for (const name of ["npm", "dart", "date"]) {
    const path = join(bin, name);
    writeFileSync(path, `#!/bin/sh\nexec "${process.execPath}" "${join(HERE, "fakebin", `${name}.mjs`)}" "$@"\n`);
    chmodSync(path, 0o755);
  }
  for (const name of ["sleep", "pgrep"]) {
    copyFileSync(join(HERE, "fakebin", `${name}.sh`), join(bin, name));
    chmodSync(join(bin, name), 0o755);
  }
}

function initialState(other) {
  return { fail: { analyze: 0, test: 0, check: 0, build: 0 }, events: [], hooks: [], busyMode: "idle", formatSilent: false, aapt: "ok", mergeRefuse: 0, other };
}

/** 一次运行的现场：日志、剧本状态、给桩用的改文件 / 改口径 / 跑 git 的小工具。只在系统临时目录下建，绝不碰真实仓库。 */
export function makeEnv({ root, fixture, runId, scenarioId }) {
  if (!root.startsWith(join(tmpdir(), "pa-dryrun-"))) throw new Error(`空跑只允许在系统临时目录下进行：${root}`);
  installShims(root);
  const statePath = join(root, "state.json");
  if (!existsSync(statePath)) writeFileSync(statePath, JSON.stringify(initialState(fixture.other)));
  const childEnv = {
    ...process.env,
    PATH: `${join(root, "bin")}:${process.env.PATH ?? ""}`,
    TZ: "Asia/Shanghai",
    DRYRUN_STATE: statePath,
    GIT_TERMINAL_PROMPT: "0",
  };
  const repo = fixture.repo;
  return {
    root,
    repo,
    origin: fixture.origin,
    other: fixture.other,
    statePath,
    childEnv,
    runId,
    scenarioId,
    commands: [],
    agents: [],
    askLog: [],
    holeLog: [],
    phases: [],
    /** 时间线：日志、阶段、停下等人、子代理派出与返回，按先后记在一起；剧本据此核对「谁先谁后」。 */
    timeline: [],
    logs: [],
    reports: [],
    artifacts: [],
    models: [],
    result: null,
    error: null,
    readState: () => JSON.parse(readFileSync(statePath, "utf8")),
    updateState(change) {
      const state = this.readState();
      change(state);
      writeFileSync(statePath, JSON.stringify(state));
    },
    async mutate(delta) {
      return mutate(repo, delta);
    },
    async census() {
      return censusOf(repo);
    },
    /** 钉子跟着源码走（施工员与冲突解决员改完口径后用）。 */
    syncNails: () => syncNails(repo),
    async write(rel, content) {
      const path = join(repo, rel);
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, content);
    },
    async append(rel, text) {
      const path = join(repo, rel);
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, `${existsSync(path) ? readFileSync(path, "utf8") : ""}${text}`);
    },
    async read(rel) {
      const path = join(repo, rel);
      return existsSync(path) ? readFileSync(path, "utf8") : null;
    },
    async remove(rel) {
      const path = join(repo, rel);
      if (existsSync(path)) spawnSync("/bin/rm", ["-rf", "--", path]);
    },
    git: (args) => spawnSync("git", args, { cwd: repo, env: childEnv, encoding: "utf8" }),
    /** 「修好了」：撤掉剧本注入的全部失败，并把桩写进去的没格式化标记行去掉。 */
    heal() {
      this.updateState((state) => {
        state.fail = { analyze: 0, test: 0, check: 0, build: 0 };
        state.busyMode = "idle";
        state.formatSilent = false;
        state.aapt = "ok";
        state.mergeRefuse = 0;
      });
      const lib = join(repo, APP, "lib");
      for (const rel of readdirSync(lib, { recursive: true })) {
        if (typeof rel !== "string" || !rel.endsWith(".dart")) continue;
        const path = join(lib, rel);
        const text = readFileSync(path, "utf8");
        if (!text.includes("UNFORMATTED")) continue;
        writeFileSync(path, text.split("\n").filter((line) => !line.includes("UNFORMATTED")).join("\n"));
      }
    },
    /** 一眼假的密钥（只有形状像），源码里拆开写，免得这份夹具自己被提交前守卫拦下。 */
    fakeSecret: () => `sk-${"A".repeat(40)}`,
    /** 一眼假的手机号（守卫只提醒、不拒绝的那种），同样拆开写，免得这份夹具自己被守卫提醒。 */
    fakePhone: () => ["138", "0000", "0000"].join(""),
  };
}

function fakeAapt(env, args) {
  const mode = env.readState().aapt;
  // missing：路径上没有这个程序，起进程就失败——脚本应按「没跑起来」停下等人，而不是让整次运行出错。
  if (mode === "missing") return Promise.reject(new Error("spawn /Users/LXH/Library/Android/sdk/build-tools/37.0.0/aapt2 ENOENT"));
  if (args[0] === "dump" && args[1] === "badging") {
    const name = mode === "wrongPackage" ? "com.example.wrong" : "com.cchelper.app";
    return Promise.resolve({ exitCode: 0, stdout: `package: name='${name}' versionCode='1' versionName='1.0'\n`, stderr: "" });
  }
  if (args[0] === "dump" && args[1] === "resources") {
    const icon = mode === "missingIcon" ? "" : "resource 0x7f080123 com.cchelper.app:drawable/ic_notification: t=0x03 d=0x0000abcd\n";
    return Promise.resolve({ exitCode: 0, stdout: `Package Group 0 id=0x7f\n${icon}`, stderr: "" });
  }
  throw new Error(`dryrun: 未预期的 aapt2 调用 ${JSON.stringify(args)}`);
}

/**
 * 合并本身没能开始：剧本让接下来 state.mergeRefuse 次 `git merge --no-ff --no-commit …` 像真遇到「会被合并覆盖的未跟踪文件」
 * 那样被 git 拒绝。退出码与输出照实测抄（git 2.54：退出码 2，不是 0 也不是 1，合并没有开始，也不留下「合并进行中」的状态）。
 * 这种情形在夹具里没法自然造出来——未跟踪文件会让开工盘点先报「工作区不干净」——所以只能在命令上拦。
 */
function refusedMerge(env) {
  const left = env.readState().mergeRefuse ?? 0;
  if (left <= 0) return null;
  env.updateState((state) => void (state.mergeRefuse = left - 1));
  return {
    exitCode: 2,
    stdout: "",
    stderr: [
      "error: The following untracked working tree files would be overwritten by merge:",
      "\tdocs/features/会被合并覆盖 设计说明.md",
      "Please move or remove them before you merge.",
      "Aborting",
      "Merge with strategy ort failed.",
    ].join("\n"),
  };
}

/** 与单批脚本里的 LEDGER_PATH 相同（相对仓库根）。 */
const LEDGER_PATH = `${PA_DIR}/LEDGER.md`;
const STOP_TITLE = "## 停下来等人的记录";

/** 把几行停等记录接进一份总账的「停下来等人的记录」一节（去掉占位的「还没有」）；一节的形状照脚本渲染的样子：标题、空行、记录。 */
function withStopRecords(ledger, lines) {
  const added = lines.join("\n");
  if (ledger === "") return `${STOP_TITLE}\n\n${added}\n`;
  const at = ledger.indexOf(STOP_TITLE);
  if (at < 0) return `${ledger.replace(/\n*$/, "\n")}\n${STOP_TITLE}\n\n${added}\n`;
  const head = ledger.slice(0, at);
  let rest = ledger.slice(at + STOP_TITLE.length);
  const next = rest.search(/\n## /);
  const tail = next >= 0 ? rest.slice(next) : "";
  if (next >= 0) rest = rest.slice(0, next);
  const kept = rest.replace(/\n- 还没有(?=\n|$)/, "").trim();
  return `${head}${STOP_TITLE}\n\n${kept === "" ? "" : `${kept}\n`}${added}\n${tail}`;
}

/**
 * 接续运行的两种现场在夹具里造不出来，只能在命令上拦（剧本 batch-resume-stops）。
 * committedStops：已提交的总账（git show HEAD:<总账>）的停等记录一节里多出这几行——前身后来记下、已提交，
 *   而这次运行启动时读的是回放来的旧版本，内存里没有它们。
 * corruptLedgerReads：总账写过之后，接下来这么多次「回读总账」（node -e <读文件的小脚本> <总账路径>）读回的内容和写进去的不一样，
 *   相当于接上前身缓存的运行在回放阶段读回前身日志里的旧内容。
 */
function resumedRunFacts(env, cmd, args) {
  const state = env.readState();
  if (cmd === "git" && Array.isArray(state.committedStops) && state.committedStops.length > 0 && args.at(-2) === "show" && args.at(-1) === `HEAD:${LEDGER_PATH}`) {
    const real = spawnSync(cmd, args, { cwd: env.repo, env: env.childEnv, encoding: "utf8", maxBuffer: 256 * 1024 * 1024 });
    if (real.error !== undefined) throw real.error;
    if ((real.status ?? -1) !== 0) return { exitCode: real.status ?? -1, stdout: "", stderr: real.stderr ?? "" };
    return { exitCode: 0, stdout: withStopRecords(real.stdout, state.committedStops), stderr: "" };
  }
  // 写总账是 5 个参数（脚本、路径、内容、"w" 或 "a"），回读是 3 个（脚本、路径）。
  if (cmd === "node" && args[0] === "-e" && args[2] === LEDGER_PATH) {
    if (args.length === 5) {
      if (state.ledgerWritten !== true) env.updateState((current) => void (current.ledgerWritten = true));
      return null;
    }
    if (args.length === 3 && state.ledgerWritten === true && (state.corruptLedgerReads ?? 0) > 0) {
      env.updateState((current) => void (current.corruptLedgerReads = current.corruptLedgerReads - 1));
      return { exitCode: 0, stdout: "（空跑桩：回放来的旧内容，和这一次写进去的不一样）\n", stderr: "" };
    }
  }
  return null;
}

export function makeWorld(env) {
  return {
    async run(cmd, args) {
      // at：这条命令执行时时间线已有几笔。剧本据此分「收尾之前」与「收尾之后」。
      env.commands.push({ cmd, args, at: env.timeline.length });
      const faked = resumedRunFacts(env, cmd, args);
      if (faked !== null) return faked;
      if (cmd === AAPT2) return fakeAapt(env, args);
      if (!COMMANDS.has(cmd)) throw new Error(`dryrun: 工作流用了没登记的命令「${cmd}」`);
      if (cmd === "git") {
        // 脚本跑 git 时先带 -c core.quotepath=false，所以 merge 不一定在第一个位置。
        const at = args.indexOf("merge");
        if (at >= 0 && args[at + 1] === "--no-ff") {
          const refused = refusedMerge(env);
          if (refused !== null) return refused;
        }
      }
      const result = spawnSync(cmd, args, { cwd: env.repo, env: env.childEnv, encoding: "utf8", maxBuffer: 256 * 1024 * 1024 });
      if (result.error !== undefined) throw result.error;
      return { exitCode: result.status ?? -1, stdout: result.stdout ?? "", stderr: result.stderr ?? "" };
    },
  };
}

/** 门面桩：world / agent / model / log / report / artifact / phase / hole / run，签名与运行环境一致。 */
export function makeFacade(env, runDef) {
  const names = new Set();
  const askCounts = new Map();
  const holeVisits = new Map();
  const declared = new Set();
  return {
    world: makeWorld(env),
    model: (id) => {
      env.models.push(String(id));
      return { id: String(id) };
    },
    agent(name, persona) {
      // 运行环境要求子代理名字非空且一次运行内不重复，这里照样把关。
      if (typeof name !== "string" || name === "") throw new Error("dryrun: 建子代理时没给名字");
      if (names.has(name)) throw new Error(`dryrun: 子代理名称在一次运行里重复出现：${name}`);
      names.add(name);
      env.agents.push({ name, persona });
      return {
        name,
        ask: async (prompt) => {
          const nth = (askCounts.get(name) ?? 0) + 1;
          askCounts.set(name, nth);
          env.askLog.push({ name, nth, prompt });
          env.timeline.push({ kind: "ask", name, nth });
          const context = { name, nth, prompt, env };
          try {
            const override = runDef.ask === undefined ? undefined : await runDef.ask(context);
            const answer = override !== undefined ? override : await defaultAnswer(context);
            env.timeline.push({ kind: "answered", name, nth });
            return answer;
          } catch (error) {
            env.timeline.push({ kind: "failed", name, nth, error: String(error?.message ?? error).slice(0, 200) });
            throw error;
          }
        },
      };
    },
    log: (message) => {
      env.logs.push(String(message));
      env.timeline.push({ kind: "log", text: String(message) });
    },
    report: (item, artifactId) => {
      // 运行环境里第二个参数可省略（不进任何看板，只进报告）；只有指名了看板才要求它事先登记过。
      if (artifactId !== undefined && !declared.has(artifactId)) throw new Error(`dryrun: 往没登记过的看板「${artifactId}」里报数据`);
      env.reports.push({ artifactId: artifactId ?? null, item });
    },
    artifact: {
      table(id, definition) {
        declared.add(id);
        env.artifacts.push({ kind: "table", id, definition });
      },
      metrics(id, definition) {
        declared.add(id);
        env.artifacts.push({ kind: "metrics", id, definition });
      },
      async file(id, path) {
        if (!existsSync(join(env.repo, path))) throw new Error(`ENOENT: ${path}`);
        env.artifacts.push({ kind: "file", id, path });
        return { id };
      },
      board(id, definition) {
        declared.add(id);
        env.artifacts.push({ kind: "board", id, definition });
        env.timeline.push({ kind: "board", id });
      },
    },
    phase: (name) => {
      // 运行环境要求阶段名是字面量；同名的两次标记算同一个阶段，剧本核阶段顺序时看第一次出现的位置。
      env.phases.push(name);
      env.timeline.push({ kind: "phase", name });
    },
    async hole(name, prompt) {
      const visit = (holeVisits.get(name) ?? 0) + 1;
      holeVisits.set(name, visit);
      env.holeLog.push({ name, visit, prompt });
      env.timeline.push({ kind: "hole", name, visit });
      const context = { name, visit, prompt, env };
      const rule = runDef.holes?.[name];
      let answer;
      if (typeof rule === "function") {
        answer = await rule(context);
      } else if (Array.isArray(rule)) {
        if (visit > rule.length) throw new Error(`dryrun: 洞「${name}」第 ${visit} 次到达，剧本只准备了 ${rule.length} 次答案`);
        answer = await rule[visit - 1](context);
      }
      if (answer === undefined) {
        throw new Error(`dryrun: 意外到达洞「${name}」（第 ${visit} 次）。洞的说明开头：${prompt.slice(0, 300)}`);
      }
      return answer;
    },
    // resumedFrom：剧本要演「接上前身缓存的续跑运行」时给（脚本只在收尾时读它）。
    run: { id: env.runId, resumedFrom: runDef.resumedFrom },
  };
}

/** 执行整份脚本（toJavaScript 的产物）；脚本抛出的错原样交给调用方（剧本据此判断「预期内的停」还是「出错了」）。 */
export async function execute(wrappedJs, env, runDef) {
  const facade = makeFacade(env, runDef);
  const workflow = new Function(`${wrappedJs}\nreturn ${WORKFLOW};`)();
  return await workflow(
    facade.world,
    facade.agent,
    facade.model,
    facade.log,
    facade.report,
    facade.artifact,
    facade.phase,
    facade.hole,
    facade.run,
    runDef.args ?? {},
  );
}
