// ═══════════════════════════════ 15. 谁在做什么：派工看板 ═══════════════════════════════
// 所有子代理都经 spawn 创建、经第 8 节的提问封装派出，耗时的检查命令经 timedGate 跑：
// 派出前后各记一笔日志、各报一张看板卡。看运行的人不必翻子代理会话，就知道此刻谁在做什么、做了多久、结果如何。

/** 看板上的一张卡：一个子代理的一次任务，或一条耗时的检查命令。 */
interface TaskCard {
  /** 卡的编号：按派出先后递增并补零，看板上按先后排。 */
  key: string;
  /** 子代理的名字，或检查命令的名字。 */
  role: string;
  /** 领到的任务，一句话。 */
  task: string;
  /** 进行中 / 已完成 / 没做成。 */
  status: string;
  /** 用了多久；还没做完时为空。 */
  minutes: string;
  /** 结果摘要；还没做完时为空。 */
  result: string;
}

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
