// behaviors.mjs —— 空跑里每个角色的「默认演技」：剧本没有特别安排时，子代理按这里的规则作答。
// 规则只做两件事：返回形状正确的结论；把该落到磁盘的东西落下去（工单文件、口径变化、冲突解法）。
// 没有规则的角色直接报错——宁可空跑失败，也不让一个没登记的角色悄悄混过去。
import { APP, LEDGER_TOOLS, PA_DIR, isNail, nailText } from "./fixture.mjs";

const ORDER_PATH = /docs\/development\/personal-agent-2026-12-10\/workorders\/(PA-[0-9A-Za-z-]+)\.md/g;

/**
 * 施工员按批应带来的口径增量。这里是照设计文档附录三的逐批数字另算的一遍，
 * 与工作流脚本里的预期表互不相干：两边对不上，这一批的口径对账就会失败。
 */
export function builderDelta(batch, prompt) {
  if (batch === "PA-0D") {
    // 分支不采用、整章从零实现：分支带来的 7 个工具 + 缺口批的 1 个，连同键、槽、journal、ModuleKey。
    return {
      tools: { file: "ledger_budget_tools.dart", ids: [...LEDGER_TOOLS, "ledger.budget.toggle"] },
      backupKeys: 1,
      clearSlots: 1,
      journalVersion: 1,
      moduleKeys: 1,
    };
  }
  if (batch === "PA-0D-gap") return { tools: 1 };
  if (batch === "PA-0B") return { tools: { file: "notes_search_tools.dart", ids: ["notes.search"] } };
  if (batch === "PA-2A") return /expire 口径/.test(prompt) ? {} : { clearSlots: 1, journalVersion: 1 };
  if (batch === "PA-2B") return { tools: 5, backupKeys: 1, clearSlots: 1, journalVersion: 1 };
  if (batch === "PA-3A") return { backupKeys: 2 };
  return {};
}

const own = (batch) => `${APP}/lib/dryrun_feature_${batch}.dart`;

async function build({ batch, nth, prompt, env }) {
  const step = /本次只做第 (\d+) 步，共 \d+ 步：「(.+?)」。/.exec(prompt);
  if (step === null) throw new Error(`dryrun: 施工员的提问里找不到步骤说明：${prompt.slice(0, 200)}`);
  // 每一步是一个新的子代理，所以按提问里的步骤号判断，不能按「这个子代理第几次被提问」。
  if (Number(step[1]) > 1) {
    return { summary: `第 ${step[1]} 步「${step[2]}」：补上对应测试（空跑桩）`, changedFiles: [], testFiles: [], deviations: [], notes: "" };
  }
  const changed = await env.mutate(builderDelta(batch, prompt));
  await env.write(own(batch), `// 空跑桩：${batch} 的实现占位。\nclass ${batch.replace(/-/g, "_")}Feature {}\n`);
  return {
    summary: `第 ${step[1]} 步「${step[2]}」完成（空跑桩）`,
    changedFiles: [...changed, own(batch)],
    testFiles: [],
    deviations: [],
    notes: "",
  };
}

function workOrder({ prompt, env }) {
  const targets = [];
  for (const found of prompt.matchAll(ORDER_PATH)) {
    if (!targets.some((one) => one.path === found[0])) targets.push({ path: found[0], batch: found[1] });
  }
  if (targets.length === 0) throw new Error(`dryrun: 撰写员的提问里找不到工单路径：${prompt.slice(0, 200)}`);
  const revising = /对工单提了意见/.test(prompt.slice(0, 40));
  if (!revising) {
    for (const one of targets) {
      env.write(one.path, `# ${one.batch} 工单（空跑桩）\n\n## 分步清单\n\n- 第一步：实现本批内容\n- 第二步：补上对应测试\n`);
    }
  }
  return {
    orders: targets.map((one) => ({ batch: one.batch, path: one.path, steps: ["实现本批内容", "补上对应测试"], testFiles: [] })),
    flags: [],
  };
}

/** 冲突块两边都要：我方在前、对方在后，标记行去掉；不在冲突块里的（例如 markdown 的下划线标题）原样保留。 */
export function resolveText(text) {
  const out = [];
  let state = "normal";
  for (const line of text.split("\n")) {
    if (state === "normal" && /^<<<<<<< /.test(line)) {
      state = "ours";
      continue;
    }
    if (state === "ours" && /^=======$/.test(line)) {
      state = "theirs";
      continue;
    }
    if (state === "theirs" && /^>>>>>>> /.test(line)) {
      state = "normal";
      continue;
    }
    out.push(line);
  }
  if (state !== "normal") throw new Error("dryrun: 冲突块不完整，没法解");
  return out.join("\n");
}

async function mergeResolve({ prompt, env }) {
  // 还没 git add 的冲突文件在未合并清单里；已经加进暂存区但留着标记的文件用 git grep --cached 找。
  const unmerged = env.git(["-c", "core.quotepath=false", "diff", "--name-only", "--diff-filter=U"]).stdout.split("\n").filter(Boolean);
  const marked = env.git(["-c", "core.quotepath=false", "grep", "--cached", "-l", "-e", "^<<<<<<< "]).stdout.split("\n").filter(Boolean);
  const listed = [...new Set([...unmerged, ...marked])];
  if (/合并出现了冲突/.test(prompt.slice(0, 20))) {
    const fromPrompt = (/冲突文件：([^。\n]*)。/.exec(prompt)?.[1] ?? "").split("、").filter(Boolean);
    if (fromPrompt.join("\n") !== listed.join("\n")) {
      throw new Error(`dryrun: 提问里的冲突文件清单与 git 的不一致：「${fromPrompt.join("、")}」≠「${listed.join("、")}」`);
    }
  }
  if (listed.length === 0) throw new Error(`dryrun: 冲突解决员被叫来，却找不到带冲突标记或未合并的文件：${prompt.slice(0, 200)}`);
  for (const file of listed) {
    const text = await env.read(file);
    if (text === null) throw new Error(`dryrun: 冲突文件读不到：${file}`);
    // 钉子文件两边各改了同一个数字：不能两边都留，重写成一份干净断言，数字随后按真实计数回填。
    if (isNail(file)) await env.write(file, nailText(file.replace(/^cc_helper_app\//, "")));
    else await env.write(file, resolveText(text));
  }
  env.syncNails();
  return {
    resolutions: listed.map((file) => ({ file, how: "两边都保留（空跑桩）" })),
    counts: "按合并后的真实数量重算（空跑桩）",
    deviations: [],
    changedFiles: listed,
  };
}

async function gateFix({ name, prompt, env }) {
  if (name.startsWith("提交前清理员·")) {
    // 明文密钥从被点名的文件里删掉；只动暂存区里有的文件。
    const staged = env.git(["diff", "--cached", "--name-only"]).stdout.split("\n").filter(Boolean);
    const pattern = /\bsk-[A-Za-z0-9_-]{32,}/;
    const touched = [];
    for (const file of staged) {
      const text = await env.read(file);
      if (text === null || !pattern.test(text)) continue;
      await env.write(file, text.replace(pattern, "__从本地配置读取__"));
      touched.push(file);
    }
    if (touched.length === 0) throw new Error(`dryrun: 清理员没找到要清理的明文密钥。拦下的内容：${prompt.slice(0, 300)}`);
    return { summary: "明文密钥已改成从本地配置读取（空跑桩）", changedFiles: touched, environmental: false };
  }
  // 门禁修理工与发行包修理工：把剧本注入的失败全部撤掉，相当于把问题修好了。
  await env.heal();
  const stage = /没过的是：(.+?)。/.exec(prompt)?.[1] ?? "发行包构建";
  return { summary: `${stage}暴露的问题已修（空跑桩）`, changedFiles: [], environmental: false };
}

async function censusFix({ prompt, env }) {
  const expect = /本批应有：(\{[^\n]+\})。/.exec(prompt);
  if (expect === null) throw new Error(`dryrun: 对账员的提问里找不到「本批应有」：${prompt.slice(0, 300)}`);
  const counted = (await env.census()).counted;
  const delta = {};
  for (const [key, want] of Object.entries(JSON.parse(expect[1]))) {
    const options = (Array.isArray(want) ? want : [want]).sort((a, b) => a - b);
    const reachable = options.find((value) => value >= counted[key]);
    if (reachable === undefined) {
      return { resolution: "expectationWrong", summary: `实际 ${counted[key]} 已经超过预期 ${options.join("/")}`, changedFiles: [], evidence: "空跑桩" };
    }
    if (reachable !== counted[key]) delta[key] = reachable - counted[key];
  }
  if (Object.keys(delta).length > 0) await env.mutate(delta);
  return {
    resolution: "fixed",
    summary: `按本批应有的口径补齐了 ${JSON.stringify(delta)}`,
    changedFiles: [],
    evidence: "对照本批应有的口径补齐源码并同步钉子（空跑桩）",
  };
}

/** 确认员：提问里出现的意见编号逐条确认关闭（剧本要它说「没关」时另行覆盖）。 */
function confirm({ prompt }) {
  const items = [...new Set([...prompt.matchAll(/"id":"([A-Z]+\d+)"/g)].map((one) => one[1]))];
  if (items.length === 0) throw new Error(`dryrun: 确认员的提问里找不到意见编号：${prompt.slice(0, 200)}`);
  return { checks: items.map((item) => ({ item, closed: true, evidence: "打开文件核对过，已关闭（空跑桩）" })), newIssues: [] };
}

async function docSync({ env }) {
  await env.write(`${PA_DIR}/REPORT.md`, "# 落地报告（空跑桩）\n\n只写总账里有记录的事实。\n");
  await env.append("docs/README.md", "- 个人代理功能入口（空跑桩）\n");
  return { summary: "同步了文档入口与落地报告（空跑桩）", changedFiles: [`${PA_DIR}/REPORT.md`, "docs/README.md"], testFiles: [], deviations: [], notes: "" };
}

async function checklist({ env }) {
  await env.write(`${PA_DIR}/DEVICE-CHECKLIST.md`, "# 真机验收清单（空跑桩）\n\n- 前置条件 / 操作步骤 / 预期现象 / 对应章节\n");
  return { summary: "写了真机验收清单（空跑桩）", changedFiles: [`${PA_DIR}/DEVICE-CHECKLIST.md`], testFiles: [], deviations: [], notes: "" };
}

const planReview = { findings: [], covered: ["逐份读完（空跑桩）"], notChecked: [] };
const review = { findings: [], disciplineChecks: ["逐条核对行为与边界纪律：均通过（空跑桩）"], notChecked: [] };
const fix = { responses: ["逐条处理完毕（空跑桩）"], changedFiles: [], uncertain: [] };

export async function defaultAnswer(context) {
  const { name, nth, prompt } = context;
  if (/^核对员·第\d+章$/.test(name)) {
    return { chapter: name.replace("核对员", ""), anchors: [], workItems: [], alreadyInBranch: [], gaps: [], contradictions: [], overlapFiles: [], staleCounts: [] };
  }
  if (/^复核员·第\d+章$/.test(name)) return { checked: [], notChecked: [] };
  if (/^撰写员·第\d+章$/.test(name)) return workOrder(context);
  if (/^(工单总审|工单评审员·PA-[0-9A-Za-z-]+|跨章评审员|独立读者)$/.test(name)) return planReview;
  if (/^施工员·PA-[0-9A-Za-z-]+·第\d+步$/.test(name)) {
    return build({ ...context, batch: /^施工员·(PA-[0-9A-Za-z-]+)·/.exec(name)[1] });
  }
  if (/^(正确性评审员|测试有效性评审员)·PA-[0-9A-Za-z-]+(·复核)?$/.test(name) || name === "收尾评审员") return review;
  if (/^修订员·PA-[0-9A-Za-z-]+(·二|·三)?$/.test(name)) return fix;
  if (name === "文档修订员") return { ...fix, changedFiles: [] };
  if (/^(确认员|合并确认员|收尾核对员|合并收尾核对员)·PA-[0-9A-Za-z-]+(·[一二三四])?$/.test(name)) return confirm(context);
  if (/^冲突解决员·PA-[0-9A-Za-z-]+(·续|·二|·三)?$/.test(name)) {
    return /^(合并出现了冲突|流程做了逐行审计)/.test(prompt) ? mergeResolve(context) : fix;
  }
  if (/^合并复核员·PA-[0-9A-Za-z-]+$/.test(name)) {
    return { findings: [], checkedFiles: ["docs/shared.txt"], countsVerified: true, countsNote: "与重算表一致（空跑桩）", benignSuspects: [], notChecked: [] };
  }
  if (/^(门禁修理工|提交前清理员|发行包修理工)·/.test(name)) return gateFix(context);
  if (/^口径对账员·/.test(name)) return censusFix(context);
  if (name === "文档同步员") return docSync(context);
  if (name === "验收清单撰写员") {
    if (nth === 1) return checklist(context);
    await context.env.append(`${PA_DIR}/DEVICE-CHECKLIST.md`, "- 已按独立读者意见改清楚（空跑桩）\n");
    return { summary: "把清单改清楚了（空跑桩）", changedFiles: [`${PA_DIR}/DEVICE-CHECKLIST.md`], testFiles: [], deviations: [], notes: "" };
  }
  throw new Error(`dryrun: 没有匹配的子代理规则：${name}`);
}
