// scenarios.mjs —— 空跑剧本：每条剧本是一次或两次完整运行，途中安排几处「出状况」，事后核对脚本记下的事实。
// 断言只认三样东西：脚本返回的结论与发现；磁盘上的总账、计划、评审留痕；夹具仓库里真实的 git 历史。
// 剧本里的故障都是往假命令的状态文件里写计数或往夹具里放文件，不碰真实仓库。
// 文件末尾是反向对照用的变异清单：把脚本改坏一处，对应剧本必须报错，否则说明这条剧本没盯住那处逻辑。
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { defaultAnswer, resolveText } from "./behaviors.mjs";
import { APP, CJK_PATH, PA_DIR, SHARED, censusOf } from "./fixture.mjs";

export const LEDGER = `${PA_DIR}/LEDGER.md`;
const PLAN = `${PA_DIR}/plan.json`;
const REVIEWS = `${PA_DIR}/reviews`;
const ORDERS = `${PA_DIR}/workorders`;
export const BRANCH = "feat/personal-agent-2026-12";
/** 十三个施工或合并批次（收尾批 PA-4A 另算）。 */
export const WORK_BATCHES = ["PA-0A", "PA-0A-gap", "PA-0B", "PA-0B-gap", "PA-0C", "PA-0C-gap", "PA-0D", "PA-0D-gap", "PA-1A", "PA-1B", "PA-2A", "PA-2B", "PA-3A"];
const ALL_BATCHES = [...WORK_BATCHES, "PA-4A"];
const ORDER_PATH = /docs\/development\/personal-agent-2026-12-10\/workorders\/(PA-[0-9A-Za-z-]+)\.md/g;

// ── 洞的答案 ────────────────────────────────────────────────────────────────
const APPROVE =
  ({ land = true, clear = "slot", note = "" } = {}) =>
  () => ({ go: true, landEachBatch: land, dailyPlanClear: clear, note });
const RESUME =
  ({ replan = false } = {}) =>
  () => ({ go: true, landEachBatch: true, replan, note: "" });
export const REMEDY =
  (action, note = "空跑剧本") =>
  () => ({ action, note });
/** 「本机空下来了」：撤掉剧本注入的全部故障后让流程重试。 */
export const HEAL_AND_RETRY =
  (note = "场外处理好了") =>
  async ({ env }) => {
    await env.heal();
    return { action: "retry", note };
  };
/** 「这一批先跳过」：注入的故障是跟着这一批的改动来的，改动存走之后故障也不在了，所以先撤掉再跳。 */
export const SKIP_AFTER_CLEAR =
  (note = "先跳过这一批") =>
  async ({ env }) => {
    await env.heal();
    return { action: "skip", note };
  };
/** 只把「格式化工具不出声」这一项修好，不动文件：重试后该由脚本自己把文件格式化掉。 */
export const UNSILENCE_FORMAT =
  () =>
  async ({ env }) => {
    await env.updateState((state) => void (state.formatSilent = false));
    return { action: "retry", note: "格式化工具修好了" };
  };
/** 报告里的一条发现：脚本返回的是 where / what / evidence / status / severity。 */
export const verified = (one) => one?.status === "verified";
export const FINDING = (id, severity = "medium") => ({ id, where: "lib/dry_stub.dart:1", problem: `空跑桩意见 ${id}`, severity, suggestion: "空跑桩建议" });
export const REVIEW = (...findings) => ({ findings, disciplineChecks: ["逐条核对（空跑桩）"], notChecked: [] });
export const STUBBORN = { summary: "没修好（空跑桩）", changedFiles: [], environmental: false };

/** 没单独安排的两个用户决定点用默认答案：开工、沿用计划。 */
export function withDefaultHoles(holes = {}) {
  return { "开工前确认施工计划": [APPROVE()], "沿用上次确认的计划吗": [RESUME()], ...holes };
}

// ── 剧本里安排故障的小工具 ──────────────────────────────────────────────────
/** 把几条「角色 → 怎么答」的规则合成一个 ask 覆盖；规则没接住的交给默认演技。 */
export function askWith(rules) {
  return async (context) => {
    for (const [pattern, handler] of rules) {
      if (!pattern.test(context.name)) continue;
      const answer = await handler(context);
      if (answer !== undefined) return answer;
    }
    return undefined;
  };
}

/** 施工员第 1 步：先按默认演技做（改口径、写占位文件），再多做一点剧本安排的事；第 2 步走默认。 */
export async function stepWith(context, extra) {
  if (!/本次只做第 1 步，共/.test(context.prompt)) return undefined;
  const base = await defaultAnswer(context);
  await extra(context.env, base);
  return base;
}

export const setFailure = (stage, times) => (env) => env.updateState((state) => void (state.fail[stage] = times));

// ── 断言与取证的小工具 ──────────────────────────────────────────────────────
export function checker() {
  const fails = [];
  const show = (value) => {
    const text = typeof value === "string" ? value : JSON.stringify(value);
    return text === undefined ? String(value) : text.length > 420 ? `${text.slice(0, 420)}…[截断，原长 ${text.length}]` : text;
  };
  return {
    fails,
    ok(condition, message) {
      if (!condition) fails.push(message);
    },
    eq(actual, expected, message) {
      if (JSON.stringify(actual) !== JSON.stringify(expected)) fails.push(`${message}：实际 ${show(actual)}，应为 ${show(expected)}`);
    },
    has(text, part, message) {
      if (typeof text !== "string" || !text.includes(part)) fails.push(`${message}：没找到「${part}」；实际 ${show(text ?? String(text))}`);
    },
    lacks(text, part, message) {
      if (typeof text === "string" && text.includes(part)) fails.push(`${message}：不该出现「${part}」`);
    },
  };
}

function gitOk(env, args) {
  const result = env.git(args);
  if (result.status !== 0) throw new Error(`剧本核对：git ${args.join(" ")} 失败（${result.status}）：${String(result.stderr).slice(0, 300)}`);
  return result.stdout;
}
const subjects = (env, ref) => gitOk(env, ["log", "--format=%s", ref]).split("\n").filter(Boolean);
const branchOf = async (env) => gitOk(env, ["branch", "--show-current"]).trim();
const read = (env, rel) => {
  const path = join(env.repo, rel);
  return existsSync(path) ? readFileSync(path, "utf8") : null;
};
const asks = (env, pattern) => env.askLog.filter((one) => pattern.test(one.name));
const names = (env, pattern) => asks(env, pattern).map((one) => one.name);
const holeNames = (env) => env.holeLog.map((one) => one.name);
function rowsOf(env) {
  const rows = {};
  for (const line of (read(env, LEDGER) ?? "").split("\n")) {
    const found = /^\| (PA-[0-9A-Za-z-]+) \|/.exec(line);
    if (found !== null) rows[found[1]] = line;
  }
  return rows;
}
const planOf = (env) => JSON.parse(read(env, PLAN) ?? "null");
const censusLine = (counted) =>
  `工具 ${counted.tools} / 备份键 ${counted.backupKeys} / 清空槽 ${counted.clearSlots} / journal v${counted.journalVersion} / ModuleKey ${counted.moduleKeys} / 数据中心模块 ${counted.dataCenterModules}`;
const FINAL = { tools: 77, backupKeys: 24, clearSlots: 15, journalVersion: 9, moduleKeys: 9, dataCenterModules: 8 };
const EXPIRE_FINAL = { ...FINAL, clearSlots: 14, journalVersion: 8 };
const ZERO_OFFSETS = { tools: 0, backupKeys: 0, clearSlots: 0, journalVersion: 0, moduleKeys: 0, dataCenterModules: 0 };
const FIXED_NOT_COVERED = ["真机走查与装机：按用户决定暂缓，本次只产出验收清单。", "设计文档附录一的方向级功能与附录二的暂缓项：不在范围。"];
/** 十八个阶段第一次出现的先后；批次数不同时总标记数会变，所以只在 happy-push 里核总数（顺利跑完是 85 个）。 */
const PHASE_ORDER = [
  "等本机空闲并盘点开工条件",
  "逐章核对设计文档与代码并逐章独立复核",
  "写出每章工单并排定批次顺序",
  "请没参与的人审一遍工单与计划",
  "请用户确认计划后开工",
  "取回分支并开始合并",
  "解决冲突并对齐口径",
  "独立复核合并结果",
  "跑静态检查、定向测试与完整检查",
  "口径对账后提交并推送",
  "按工单分步实现",
  "两位评审员分头挑毛病",
  "按评审意见修订并复核",
  "请没看过的人确认问题都关了",
  "同步文档并整理真机验收清单",
  "构建发行包并核验",
  "本地 main 对齐远端并切回",
  "更新总账并交付",
];
function firstOccurrences(list) {
  const seen = [];
  for (const one of list) if (!seen.includes(one)) seen.push(one);
  return seen;
}
/** 远端 main 被更新过几次（夹具建好时算一次）：核「全程落本地」时确实只在收尾推了几次。 */
const pushesToMain = (env) => readFileSync(join(env.origin, "logs", "refs", "heads", "main"), "utf8").split("\n").filter(Boolean).length;

/** 顺利跑完的运行共同的事实：结论、分支、工作区、远端标记、口径。total 是脚本写进结论的批次总数（分支不采用时会少一个缺口批）。 */
async function expectFinished(c, env, { landed = 14, skipped = 0, counted = FINAL, total = "十四", untracked = [] } = {}) {
  c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 700)}`);
  if (env.result === null) return;
  c.eq(
    env.result.conclusion,
    `${total}个批次处理完毕：落地 ${landed} 个${skipped > 0 ? `，跳过 ${skipped} 个` : ""}，落地的批次都经过完整检查与口径对账。结束时口径：${censusLine(counted)}。真机验证按决定暂缓，清单已备好。`,
    "结论",
  );
  c.eq(await branchOf(env), "main", "结束时所在分支");
  c.eq(
    gitOk(env, ["status", "--porcelain"]).trim(),
    untracked.map((one) => `?? ${one}`).join("\n"),
    untracked.length === 0 ? "结束时工作区应干净" : "结束时工作区只应剩下被守卫撤出去、没进提交的文件",
  );
  c.eq(gitOk(env, ["rev-parse", "HEAD"]).trim(), gitOk(env, ["rev-parse", "origin/main"]).trim(), "本地 main 应与远端一致");
  const onRemote = subjects(env, "origin/main");
  c.eq(onRemote.filter((one) => one === "[PA-4A] 收尾完成").length, 1, "收尾完成标记");
  c.eq(onRemote.filter((one) => one === "[PA-ledger] 总账：运行结束").length, 1, "总账结束提交");
  c.eq(env.result.notCovered, FIXED_NOT_COVERED, "未覆盖清单应只有两条固定项");
  c.has(read(env, LEDGER) ?? "", "- 状态：已完成", "总账状态");
  const census = await env.census();
  c.eq(census.exitCode, 0, "结束时口径工具应通过（源码与钉子一致）");
  c.eq(census.counted, counted, "结束时口径");
}

function expectStopped(c, env, stopped) {
  c.ok(env.error === null, `脚本抛错：${String(env.error?.stack ?? env.error).slice(0, 700)}`);
  if (env.result === null) return;
  c.has(env.result.conclusion, `运行已停止，尚未全部完成：${stopped}`, "结论");
  c.has(read(env, LEDGER) ?? "", `- 状态：已停止——${stopped}`, "总账状态行");
}

// ═══════════════════════════════ 剧本 ═══════════════════════════════
export const SCENARIOS = [
  {
    id: "happy-push",
    title: "一路顺利：每批落地即推送，规划草稿键新增清空槽",
    runs: [
      {
        holes: { "开工前确认施工计划": [APPROVE({ land: true, clear: "slot" })] },
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["开工前确认施工计划"], "停下等人的顺序");
          const onRemote = subjects(env, "origin/main");
          for (const id of ALL_BATCHES) c.ok(onRemote.some((one) => one.startsWith(`[${id}] `)), `远端 main 上应有 [${id}] 提交`);
          c.ok(onRemote.includes("[PA-plan] 九章工单与计划评审留痕"), "远端 main 上应有计划留痕提交");
          for (const id of ["PA-0A", "PA-0B", "PA-0C", "PA-0D"]) {
            c.ok(onRemote.some((one) => one.startsWith(`[${id}] `) && one.endsWith("保留双方改动并重算口径")), `合并批 ${id} 的提交标题`);
          }
          c.eq(pushesToMain(env), 17, "远端 main 被更新次数（建夹具 1 次 + 计划 1 次 + 十三批 13 次 + 收尾的文档与完成标记 1 次 + 总账 1 次）");
          c.eq(names(env, /^门禁修理工|^口径对账员|^提交前清理员|^发行包修理工/), [], "一路顺利时不应出现修理工、对账员、清理员");
          c.eq(names(env, /^冲突解决员/), ["冲突解决员·PA-0D"], "只有 PA-0D 有文本冲突：p1-6 与 p1-3 两边各改了同一个工具数钉子");
          c.has(rowsOf(env)["PA-0D"], "冲突文件 1 个", "PA-0D 行");
          const nail = gitOk(env, ["show", `origin/main:${APP}/test/agent/tool_registry_test.dart`]);
          c.eq([...nail.matchAll(/expect\(/g)].length, 1, "钉子文件应只有一行断言（两边都留会留下两行）");
          c.has(nail, "expect(registry.tools.length, 77);", "钉子数字应是最终真实数量");
          const previous = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-3A\\] ", "-1", "origin/main"]).trim();
          c.has(rowsOf(env)["PA-4A"], `父提交 ${previous}`, "PA-4A 行的父提交应是上一批的提交，不是它自己");
          c.eq(env.logs.filter((line) => line.startsWith("开始 PA-4A：")).length, 1, "开始 PA-4A 只记一次");
          c.eq(firstOccurrences(env.phases), PHASE_ORDER, "十八个阶段第一次出现的顺序");
          c.eq(env.phases.length, 85, "阶段标记总数（开工 1 + 计划 3 + 确认 1 + 合并批 4×(3+2) + 施工批 9×(4+2) + 收尾 1+1+1+2+1）");
          for (const rel of [
            PLAN,
            `${PA_DIR}/DEVICE-CHECKLIST.md`,
            `${PA_DIR}/REPORT.md`,
            ...WORK_BATCHES.map((id) => `${ORDERS}/${id}.md`),
            ...ALL_BATCHES.map((id) => `${REVIEWS}/${id}.md`),
          ]) {
            c.ok(read(env, rel) !== null, `应有文件 ${rel}`);
          }
          const plan = planOf(env);
          c.eq(plan.fromScratch, [], "没有不采用的分支");
          c.eq(plan.dailyPlanClear, "slot", "计划里记下的草稿键口径");
          c.eq(plan.censusOffsets, ZERO_OFFSETS, "口径预期没有被修正过");
          c.has(read(env, LEDGER) ?? "", "｜开工前确认施工计划｜开工：是｜落地策略：每批推送｜草稿键：slot｜", "总账里的等人记录");
          c.eq(env.models, [], "默认不给子代理单独指定模型");
          c.eq(env.artifacts.map((one) => one.id).sort(), ["census", "device-checklist", "ledger", "progress"], "看板与卡片");
        },
      },
    ],
  },
  {
    id: "happy-local",
    title: "一路顺利：全程落本地、收尾一次推送，规划草稿键不新增槽",
    runs: [
      {
        holes: { "开工前确认施工计划": [APPROVE({ land: false, clear: "expire" })] },
        verify: async (c, env) => {
          await expectFinished(c, env, { counted: EXPIRE_FINAL });
          c.eq(holeNames(env), ["开工前确认施工计划"], "停下等人的顺序");
          const ledger = read(env, LEDGER) ?? "";
          c.has(ledger, "- 落地策略：全程落本地，收尾时一次推送；P1-A 规划草稿键：不新增槽", "总账落地策略行");
          c.eq(pushesToMain(env), 4, "远端 main 被更新次数（建夹具 1 次 + 收尾 3 次：文档提交、完成标记、总账）");
          const rows = rowsOf(env);
          for (const id of WORK_BATCHES) {
            c.has(rows[id], "| 已落地并推送 |", `${id} 行状态`);
            c.has(rows[id], "随收尾一次推送", `${id} 行说明`);
          }
          c.has(rows["PA-4A"], "已落地并推送，发行包已构建，本地已切回 main", "PA-4A 行状态");
          c.has(asks(env, /^施工员·PA-2A·第1步$/)[0].prompt, "用户已决定：规划草稿键不新增清空槽（expire 口径）", "PA-2A 施工员应拿到草稿键决定");
          c.eq(planOf(env).dailyPlanClear, "expire", "计划里记下的草稿键口径");
          c.ok(!subjects(env, "origin/main").some((one) => one.includes("并入远端 main 后的修订")), "不应有并入远端后的修订提交");
          c.eq(names(env, /^门禁修理工|^口径对账员|^提交前清理员|^发行包修理工/), [], "一路顺利时不应出现修理工、对账员、清理员");
        },
      },
    ],
  },
  {
    id: "bumpy",
    title: "磕磕绊绊：合并冲突与审计硬伤、复核意见、门禁与守卫、评审僵局、口径对账、发行包修复",
    fixture: { conflict: true },
    runs: [
      {
        holes: {
          "评审意见关不掉怎么办": [REMEDY("accept", "这两条留到以后处理")],
          "门禁或检查过不去怎么办": [HEAL_AND_RETRY("别的会话的构建结束了")],
        },
        ask: askWith([
          // 第一轮偷懒不解：暂存后冲突标记进了暂存区，审计报硬伤，第二轮才解。
          [/^冲突解决员·PA-0A$/, (context) => (context.nth === 1 ? { resolutions: [], counts: "还没解（空跑桩）", deviations: [], changedFiles: [] } : undefined)],
          [/^合并复核员·PA-0A$/, () => ({ findings: [FINDING("M1")], checkedFiles: [SHARED], countsVerified: true, countsNote: "空跑桩", benignSuspects: [], notChecked: [] })],
          [/^合并复核员·PA-0B$/, () => ({ findings: [FINDING("M2", "high")], checkedFiles: [SHARED], countsVerified: true, countsNote: "空跑桩", benignSuspects: [], notChecked: [] })],
          // 第一次提问模拟网络中断：脚本应原样重试，而不是让整次运行出错。
          [
            /^合并复核员·PA-0C$/,
            (context) => {
              if (context.nth === 1) throw new Error("network_error: 空跑桩模拟的网络中断");
              return undefined;
            },
          ],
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
          // 截图与范围外文件被守卫撤出暂存区后一直留在工作区：下一批开工前由「场外」清掉。
          [
            /^施工员·PA-0B-gap·第1步$/,
            (context) =>
              stepWith(context, async (env) => {
                // 守卫只把它们撤出暂存区：到这里文件应该都还在工作区里。
                env.probe = { shot: await env.read("docs/shot.png"), cjk: await env.read("docs/走查/通知栏 截图.png") };
                await env.remove("docs/shot.png");
                await env.remove("docs/走查/通知栏 截图.png");
                await env.remove("outside/scope.txt");
              }),
          ],
          [/^施工员·PA-1A·第1步$/, (context) => stepWith(context, setFailure("check", 1))],
          [/^正确性评审员·PA-1B$/, () => REVIEW(FINDING("C1"))],
          [/^测试有效性评审员·PA-1B$/, () => REVIEW(FINDING("T1"))],
          // PA-2A：两位评审员咬定 C1 / T1，修订后复核仍成立，两任确认员都说没关。
          [/^正确性评审员·PA-2A/, () => REVIEW(FINDING("C1"))],
          [/^测试有效性评审员·PA-2A/, () => REVIEW(FINDING("T1"))],
          [
            /^确认员·PA-2A/,
            () => ({
              checks: [
                { item: "C1", closed: false, evidence: "空跑桩：确认员认为没关" },
                { item: "T1", closed: false, evidence: "空跑桩：确认员认为没关" },
              ],
              newIssues: [],
            }),
          ],
          // PA-2B：别的会话的构建一直占着本机，门禁命令没跑起来。
          [/^施工员·PA-2B·第1步$/, (context) => stepWith(context, (env) => env.updateState((state) => void (state.busyMode = "forever")))],
          // PA-3A：少做了一个备份键，留给口径对账去发现。
          [/^施工员·PA-3A·第1步$/, (context) => stepWith(context, (env) => env.mutate({ backupKeys: -1 }))],
          [/^独立读者$/, () => ({ findings: [FINDING("D1")], covered: ["两份都读完了（空跑桩）"], notChecked: [] })],
          [/^收尾评审员$/, () => REVIEW(FINDING("D2"))],
          [
            /^验收清单撰写员$/,
            async (context) => {
              const base = await defaultAnswer(context);
              if (context.nth === 1) await context.env.updateState((state) => void (state.fail.build = 1));
              return base;
            },
          ],
        ]),
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["开工前确认施工计划", "评审意见关不掉怎么办", "门禁或检查过不去怎么办"], "停下等人的顺序");
          // 合并：冲突解决两轮，第二轮的提示带着审计结果。
          const solver = asks(env, /^冲突解决员·PA-0A$/);
          // 三次：第一轮偷懒没解；逐行审计报硬伤后第二轮；独立复核提了 M1，修订仍由同一个解决员做。
          c.eq(solver.length, 3, "PA-0A 冲突解决员应被叫三次（没解 → 审计报硬伤 → 处理复核意见）");
          c.has(solver[0]?.prompt ?? "", `冲突文件：${CJK_PATH}。`, "第一轮提示里的冲突文件应是真实中文路径");
          c.ok((solver[1]?.prompt ?? "").startsWith("流程做了逐行审计，结果还有问题"), "第二轮提示应带着审计结果");
          c.ok((solver[2]?.prompt ?? "").startsWith("独立复核对这次合并提了意见"), "第三轮提示应是处理复核意见");
          const trailA = read(env, `${REVIEWS}/PA-0A.md`) ?? "";
          c.has(trailA, "## 合并审计", "PA-0A 留痕应有合并审计");
          c.has(trailA, CJK_PATH, "PA-0A 留痕里的冲突文件应是真实中文路径");
          c.lacks(trailA, "\\345", "冲突文件清单不应是八进制转义的假路径");
          const merged = gitOk(env, ["show", `origin/main:${CJK_PATH}`]);
          c.ok(merged.includes("shared: p1-7") && merged.includes("shared: main"), "中文路径文件两边内容都应保留");
          c.eq(names(env, /^合并确认员/), ["合并确认员·PA-0A", "合并确认员·PA-0B"], "合并复核有意见的批次应各有一名第三方确认员");
          c.eq(asks(env, /^合并复核员·PA-0C$/).length, 2, "网络中断后应原样重试一次");
          c.ok(env.logs.includes("合并复核员第 1 次未给出有效结果，原样重试。"), "重试日志");
          // 门禁：修理工拿到的是有界的失败摘要。
          const analyzeFixer = asks(env, /^门禁修理工·PA-0A-gap·第1号$/);
          c.eq(analyzeFixer.length, 1, "PA-0A-gap 静态检查修理工");
          c.has(analyzeFixer[0]?.prompt ?? "", "没过的是：静态检查。", "修理工应知道没过的是哪一步");
          c.has(analyzeFixer[0]?.prompt ?? "", "flutter analyze 报了 2 条", "静态检查摘要应数出两条诊断");
          c.has(analyzeFixer[0]?.prompt ?? "", "undefined_identifier", "静态检查摘要应带首条诊断");
          const checkFixer = asks(env, /^门禁修理工·PA-1A·第1号$/);
          c.eq(checkFixer.length, 1, "PA-1A 完整检查修理工");
          c.has(checkFixer[0]?.prompt ?? "", "没过的是：完整检查。", "修理工应知道没过的是完整检查");
          c.has(checkFixer[0]?.prompt ?? "", "【测试失败摘要】", "完整检查摘要应是有界的测试失败摘要");
          c.eq(names(env, /^门禁修理工/), ["门禁修理工·PA-0A-gap·第1号", "门禁修理工·PA-1A·第1号"], "门禁修理工清单");
          c.eq(names(env, /^门禁修理工·PA-2B/), [], "命令没跑起来时不应叫修理工");
          const gateHole = env.holeLog.find((one) => one.name === "门禁或检查过不去怎么办");
          c.has(gateHole?.prompt ?? "", "门禁「静态检查」没跑起来", "停下等人时应说明是命令没跑起来");
          c.has(gateHole?.prompt ?? "", "别的会话的构建或测试还没结束", "停下等人时应带上占用情况");
          c.ok(env.logs.includes("已由脚本格式化 1 个文件（提交前本来就干净、本批改乱了）。"), "改乱的文件应由脚本自己格式化");
          // 守卫：文件级的由脚本撤出暂存区，内容级的交清理员。
          const trailA0Gap = read(env, `${REVIEWS}/PA-0A-gap.md`) ?? "";
          const cleaner = asks(env, /^提交前清理员/);
          c.eq(cleaner.length, 1, "清理员只应被叫一次");
          c.ok(cleaner[0] !== undefined && /^提交前清理员·PA-0A-gap·第\d+号$/.test(cleaner[0].name), "清理员的名字应带批次号与序号");
          c.has(cleaner[0]?.prompt ?? "", "R5", "清理员应拿到密钥规则");
          const commit = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-0A-gap\\] ", "-1", "origin/main"]).trim();
          const files = gitOk(env, ["show", "--name-only", "--format=", commit]).split("\n").filter(Boolean);
          c.ok(!files.includes("docs/shot.png"), "截图不应进提交");
          c.ok(!files.includes("outside/scope.txt"), "范围外文件不应进提交");
          const committed = gitOk(env, ["show", `${commit}:${APP}/lib/dry_secret.dart`]);
          c.lacks(committed, "sk-", "提交里的密钥应是清理过的");
          c.has(committed, "__从本地配置读取__", "清理后的写法");
          c.ok(env.probe !== undefined && env.probe.shot !== null && env.probe.cjk !== null, "守卫只撤出暂存区，两个截图文件应都还在工作区里");
          const rowGap = rowsOf(env)["PA-0A-gap"] ?? "";
          c.has(rowGap, "范围外文件未提交：", "总账应记下没提交的范围外文件");
          c.ok(rowGap.includes("docs/shot.png") && rowGap.includes("docs/走查/通知栏 截图.png"), "总账范围外文件清单应含两张截图（含中文文件名的那张）");
          c.eq(rowGap.split("范围外文件未提交：").length - 1, 1, "范围外文件的说明只应出现一次（之后的暂存不再把它们加回来）");
          c.lacks(rowGap, "\\345", "中文文件名不应被转义成八进制");
          c.lacks(rowGap, "outside/scope.txt", "从没进过暂存区的文件不在守卫的清单里");
          c.has(trailA0Gap, "已撤出暂存区（仍在工作区，没有删除）：R3 docs/走查/通知栏 截图.png", "留痕应记下撤出的是哪个文件");
          c.eq(trailA0Gap.split("已撤出暂存区").length - 1, 2, "两张截图各撤出一次，不应反复撤出");
          // 守卫的提醒（不拒绝）：文件照常进提交，提醒要记进留痕与总账的待定事项。
          c.ok(files.includes(`${APP}/lib/dry_phone.dart`), "手机号样式只是提醒：文件应照常进提交");
          c.has(trailA0Gap, "守卫提醒（不拒绝）：手机号样式 cc_helper_app/lib/dry_phone.dart", "守卫的提醒应记进留痕");
          c.eq(trailA0Gap.split("守卫提醒（不拒绝）").length - 1, 1, "守卫的提醒只应记一次");
          c.has(read(env, LEDGER) ?? "", "- 〔待定〕守卫提醒（不拒绝）：手机号样式 cc_helper_app/lib/dry_phone.dart", "守卫的提醒应挂进总账的待定事项");
          // 口径对账：少做的键由对账员补齐。
          const counter = names(env, /^口径对账员/);
          c.eq(counter, ["口径对账员·PA-3A·第1号"], "口径对账员清单");
          c.has(asks(env, /^口径对账员/)[0]?.prompt ?? "", "backupKeys: 实际 23，期望 24", "对账员应拿到差异");
          // 评审：正常关闭的一条路、关不掉的一条路。
          const trail1B = read(env, `${REVIEWS}/PA-1B.md`) ?? "";
          c.has(trail1B, "## 第 1 轮修订", "PA-1B 留痕应有修订轮");
          c.has(trail1B, "## 第三方确认（第 1 次）", "PA-1B 留痕应有第三方确认");
          c.eq(names(env, /^确认员·PA-1B$/), ["确认员·PA-1B"], "评审员复核说都关了，也要有一名第三方确认员逐条确认");
          c.has(asks(env, /^确认员·PA-1B$/)[0]?.prompt ?? "", "无（评审员复核认为都已关闭；请仍逐条独立确认，不要采信）", "第三方确认员应知道评审员的复核结论，并且不被它带着走");
          const open = env.result.findings.filter((one) => one.what.startsWith("评审意见未关闭"));
          c.eq(open.map((one) => one.what), ["评审意见未关闭：空跑桩意见 C1", "评审意见未关闭：空跑桩意见 T1"], "经同意暂不关闭的意见应逐条进发现");
          c.eq(open.map((one) => one.status), ["unconfirmed", "unconfirmed"], "暂不关闭的意见不算已确认");
          c.has(rowsOf(env)["PA-2A"] ?? "", "2 条评审意见经同意暂不关闭", "PA-2A 行说明");
          c.has(read(env, `${REVIEWS}/PA-2A.md`) ?? "", "## 经用户同意暂时不关闭的意见", "PA-2A 留痕");
          c.has(read(env, LEDGER) ?? "", "｜PA-2A｜评审意见关不掉怎么办｜处置：accept｜这两条留到以后处理", "总账里的等人记录");
          // 收尾：独立读者与收尾评审各提一条意见，发行包第一次没过。
          c.eq(asks(env, /^验收清单撰写员$/).length, 2, "独立读者提意见后清单应改一次");
          c.eq(names(env, /^文档修订员$/), ["文档修订员"], "收尾评审提意见后应有人修订");
          c.eq(names(env, /^发行包修理工/), ["发行包修理工·第1轮"], "发行包修理工只应来一轮");
          const trailWrap = read(env, `${REVIEWS}/PA-4A.md`) ?? "";
          for (const part of ["- 发行包修理工第 1 轮", "## 独立读者意见与修订", "## 收尾修订", "## 收尾评审"]) c.has(trailWrap, part, "收尾留痕");
        },
      },
    ],
  },
  {
    id: "missing-branch",
    title: "一个分支不在远端：先重查，再决定不采用，那一章从零实现、缺口批并入",
    fixture: { missingBranches: ["p1-3-ledger-budget"] },
    runs: [
      {
        holes: {
          "分支未就绪怎么办": [
            (context) => {
              const { prompt } = context;
              if (!prompt.includes("缺：p1-3-ledger-budget")) throw new Error("剧本：第一次停下时应只缺 p1-3");
              return { action: "retry", skipBranches: [], note: "还没推送，稍等" };
            },
            () => ({ action: "skip", skipBranches: ["p1-3-ledger-budget"], note: "这个分支不采用了" }),
          ],
        },
        verify: async (c, env) => {
          await expectFinished(c, env, { landed: 13, total: "十三" });
          c.eq(holeNames(env), ["分支未就绪怎么办", "分支未就绪怎么办", "开工前确认施工计划"], "停下等人的顺序");
          const first = env.holeLog[0]?.prompt ?? "";
          c.has(first, "缺：p1-3-ledger-budget", "第一次停下应点名缺的分支");
          c.has(first, "已就绪：p1-7-toolbox-converge、p1-6-notes-search、p1-8-multi-session", "第一次停下应列已就绪的分支");
          const plan = planOf(env);
          c.eq(plan.fromScratch, ["p1-3-ledger-budget"], "计划里记下不采用的分支");
          c.eq(plan.orders.flatMap((one) => one.orders.map((order) => order.batch)).includes("PA-0D-gap"), false, "缺口批应从工单里去掉");
          c.eq(read(env, `${ORDERS}/PA-0D-gap.md`), null, "缺口批不应留下工单文件");
          const writer6 = asks(env, /^撰写员·第6章$/)[0]?.prompt ?? "";
          c.ok(!writer6.includes(`${ORDERS}/PA-0D-gap.md`), "第六章撰写员不应再被要求写缺口批的工单");
          c.has(writer6, "原缺口批 PA-0D-gap 已并入本批", "第六章撰写员应知道缺口内容并进了 PA-0D 的工单");
          c.has(plan.pending.join("\n"), "PA-0D：分支 p1-3-ledger-budget 不采用，整章按设计文档从零实现，其缺口批并入本批", "计划里的待定项");
          const onRemote = subjects(env, "origin/main");
          c.ok(onRemote.some((one) => one.startsWith("[PA-0D] ") && one.endsWith("（分支不采用，按设计文档从零实现，含已定缺口）")), "PA-0D 应按从零实现落地，标题写明分支不采用");
          c.ok(!onRemote.some((one) => one.startsWith("[PA-0D-gap] ")), "缺口批不应再有提交");
          c.has(rowsOf(env)["PA-0D-gap"] ?? "", "已并入上一批", "缺口批行状态");
          c.eq(names(env, /^合并复核员·PA-0D$/), [], "从零实现的批不应有合并复核");
          c.eq(names(env, /^施工员·PA-0D·第1步$/), ["施工员·PA-0D·第1步"], "从零实现的批应由施工员做");
          c.eq(names(env, /^工单评审员·PA-0D-gap$/), [], "缺口批不应再评审工单");
          c.ok(asks(env, /^核对员·第\d+章$/).some((one) => one.prompt.includes("分支 p1-3-ledger-budget 不采用，整章按设计文档从零实现")), "核对员应知道分支不采用");
          c.has(read(env, LEDGER) ?? "", "〔待定〕PA-0D：分支 p1-3-ledger-budget 不采用", "总账待定事项");
          c.has(read(env, LEDGER) ?? "", "｜分支未就绪怎么办｜处置：skip｜这个分支不采用了", "总账里的等人记录");
        },
      },
    ],
  },
  {
    id: "plan-rejected",
    title: "用户不确认开工：计划留痕入库后停；再次启动时沿用已确认的计划",
    runs: [
      {
        holes: { "开工前确认施工计划": [() => ({ go: false, landEachBatch: true, dailyPlanClear: "slot", note: "先别动" })] },
        verify: async (c, env) => {
          expectStopped(c, env, "用户未确认开工：先别动");
          c.has(env.result?.conclusion ?? "", "已落地 0 个批次", "结论里的落地数");
          c.eq(holeNames(env), ["开工前确认施工计划"], "停下等人的顺序");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
          const local = subjects(env, "HEAD");
          c.ok(local.includes("[PA-plan] 九章工单与计划评审留痕"), "计划留痕应在工作分支上");
          c.ok(local.includes("[PA-ledger] 总账：运行停止"), "总账的最后状态应提交");
          c.ok(!local.some((one) => /^\[PA-[0-9]/.test(one)), "不应有任何批次提交");
          c.eq(gitOk(env, ["ls-files", "--", PLAN]).trim(), PLAN, "plan.json 应已入库");
          c.eq(subjects(env, "origin/main").some((one) => one.startsWith("[PA-")), false, "远端 main 不应有任何个人代理提交");
          c.eq(names(env, /^核对员·第\d+章$/).length, 9, "九章各一名核对员");
          c.eq(names(env, /^撰写员·第\d+章$/).length, 9, "九章各一名撰写员");
          c.has(read(env, LEDGER) ?? "", "｜开工前确认施工计划｜开工：否｜", "总账里的等人记录");
        },
      },
      {
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["沿用上次确认的计划吗"], "停下等人的顺序");
          c.eq(names(env, /^核对员|^撰写员|^工单总审|^工单评审员|^跨章评审员/), [], "沿用计划时不应重做计划阶段");
          c.ok(env.logs.includes("沿用上次确认的计划继续施工。"), "日志应说明沿用了计划");
          c.has(read(env, LEDGER) ?? "", "｜沿用上次确认的计划吗｜沿用：是｜重写：否｜", "总账里的等人记录");
        },
      },
    ],
  },
  {
    id: "replan",
    title: "再次启动时作废旧计划：分支重新盘点、九章重新核对、再请用户确认一次",
    runs: [
      {
        holes: { "开工前确认施工计划": [() => ({ go: false, landEachBatch: true, dailyPlanClear: "slot", note: "先别动" })] },
        verify: async (c, env) => {
          expectStopped(c, env, "用户未确认开工：先别动");
          c.eq(holeNames(env), ["开工前确认施工计划"], "第一轮的等人顺序");
        },
      },
      {
        holes: { "沿用上次确认的计划吗": [() => ({ go: true, landEachBatch: true, replan: true, note: "设计文档改过了" })] },
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["沿用上次确认的计划吗", "开工前确认施工计划"], "停下等人的顺序：重写计划后必须再确认一次");
          c.eq(names(env, /^核对员·第\d+章$/).length, 9, "重写计划应重新核对九章");
          c.eq(names(env, /^撰写员·第\d+章$/).length, 9, "重写计划应重新写工单");
          c.has(read(env, LEDGER) ?? "", "｜沿用上次确认的计划吗｜沿用：是｜重写：是｜设计文档改过了", "总账里的等人记录");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-plan] 九章工单与计划评审留痕").length, 2, "计划留痕应有两笔（旧的一次、重写的一次）");
        },
      },
    ],
  },
  {
    id: "gate-stuck",
    title: "门禁修不好：修三轮停一次、连停三次后停止运行，改动留在工作区",
    runs: [
      {
        holes: { "门禁或检查过不去怎么办": [REMEDY("retry", "再试一次"), REMEDY("retry", "再试一次"), REMEDY("retry", "再试一次")] },
        ask: askWith([
          [/^施工员·PA-1A·第1步$/, (context) => stepWith(context, setFailure("check", 999))],
          [/^门禁修理工·PA-1A·第\d+号$/, () => STUBBORN],
        ]),
        verify: async (c, env) => {
          expectStopped(c, env, "PA-1A 的门禁「完整检查」停下超过两次仍要求重试，停止运行。");
          c.has(env.result?.conclusion ?? "", "已落地 8 个批次", "结论里的落地数");
          c.eq(holeNames(env), ["开工前确认施工计划", "门禁或检查过不去怎么办", "门禁或检查过不去怎么办", "门禁或检查过不去怎么办"], "停下等人的顺序");
          c.eq(names(env, /^门禁修理工·PA-1A·第\d+号$/).length, 9, "三次停下之间各修三轮");
          c.ok(!subjects(env, "HEAD").some((one) => one.startsWith("[PA-1A] ")), "没过门禁的批次不应有提交");
          c.has(rowsOf(env)["PA-1A"] ?? "", "未完成（运行在此停下）", "PA-1A 行状态");
          c.has(rowsOf(env)["PA-1B"] ?? "", "| 未开始 |", "后面的批次应是未开始");
          c.has(read(env, LEDGER) ?? "", "｜PA-1A｜门禁或检查过不去怎么办｜处置：retry｜再试一次", "总账里的等人记录");
          c.ok(subjects(env, "HEAD").includes("[PA-ledger] 总账：运行停止"), "总账的最后状态应提交");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
          c.ok((env.result?.notCovered ?? []).some((one) => one.includes("工作区里留有未完成的改动")), "未覆盖清单应说明工作区留有改动");
          c.eq(gitOk(env, ["status", "--porcelain"]).includes("dryrun_feature_PA-1A.dart"), true, "施工员的改动应原样留在工作区");
        },
      },
    ],
  },
  {
    id: "skip-batch",
    title: "门禁修不好，用户决定跳过：改动存进专门分支，之后的口径预期跟着平移",
    runs: [
      {
        holes: { "门禁或检查过不去怎么办": [SKIP_AFTER_CLEAR("完整检查过不去，先跳过")] },
        ask: askWith([
          [/^施工员·PA-2A·第1步$/, (context) => stepWith(context, setFailure("check", 999))],
          [/^门禁修理工·PA-2A·第\d+号$/, () => STUBBORN],
        ]),
        verify: async (c, env) => {
          await expectFinished(c, env, { landed: 13, skipped: 1, counted: EXPIRE_FINAL });
          c.eq(holeNames(env), ["开工前确认施工计划", "门禁或检查过不去怎么办"], "停下等人的顺序");
          c.eq(names(env, /^门禁修理工·PA-2A·第\d+号$/).length, 3, "跳过前先修了三轮");
          c.eq(names(env, /^门禁修理工·(?!PA-2A)/), [], "别的批次不应有修理工");
          const wip = gitOk(env, ["branch", "--list", "wip/personal-agent-PA-2A-*"]).trim();
          c.ok(wip !== "", "应有保存未完成改动的分支");
          if (wip !== "") {
            c.ok(subjects(env, wip)[0].startsWith("[PA-2A] 跳过时保存的未完成改动（未过门禁，勿直接合入）：完整检查过不去，先跳过"), "保存分支上的提交标题");
            c.ok(gitOk(env, ["show", "--name-only", "--format=", wip]).includes("dryrun_feature_PA-2A.dart"), "保存分支上应有施工员的改动");
          }
          c.has(rowsOf(env)["PA-2A"] ?? "", "已跳过", "PA-2A 行状态");
          c.eq(names(env, /^口径对账员/), [], "预期平移后，后面的批次应直接对上账");
          c.eq(planOf(env).censusOffsets, { ...ZERO_OFFSETS, clearSlots: -1, journalVersion: -1 }, "计划里记下的预期修正");
          c.eq(
            env.result.findings.filter((one) => one.what.startsWith("跳过这一批")).map((one) => one.what),
            ["跳过这一批，之后各批的口径预期相应减掉：clearSlots-1、journalVersion-1"],
            "发现里写的应是减掉多少（带负号）",
          );
          c.has(read(env, `${REVIEWS}/PA-4A.md`) ?? "", "- 没落地的批次：PA-2A", "收尾留痕应列出没落地的批次");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-2A] ")), "跳过的批次不应落地");
        },
      },
    ],
  },
  {
    id: "skip-gap",
    title: "跳过预期是区间的缺口批：之后的口径预期两端各减各的，区间收成一个点",
    runs: [
      {
        holes: { "门禁或检查过不去怎么办": [SKIP_AFTER_CLEAR("缺口先不补")] },
        ask: askWith([
          [/^施工员·PA-0D-gap·第1步$/, (context) => stepWith(context, setFailure("check", 999))],
          [/^门禁修理工·PA-0D-gap·第\d+号$/, () => STUBBORN],
        ]),
        verify: async (c, env) => {
          await expectFinished(c, env, { landed: 13, skipped: 1, counted: { ...FINAL, tools: 76 } });
          c.eq(holeNames(env), ["开工前确认施工计划", "门禁或检查过不去怎么办"], "停下等人的顺序");
          c.eq(names(env, /^门禁修理工·PA-0D-gap·第\d+号$/).length, 3, "跳过前先修了三轮");
          c.eq(names(env, /^口径对账员/), [], "预期两端各减之后，后面的批次应直接对上账，不该再停下");
          c.eq(planOf(env).censusOffsets, { ...ZERO_OFFSETS, tools: [-1, -2] }, "计划里记下的预期修正（工具是区间）");
          const finding = env.result.findings.find((one) => one.what.startsWith("跳过这一批，之后各批的口径预期相应减掉"));
          c.has(finding?.what ?? "", "tools-1~-2", "发现应写明区间两端各减多少");
          c.ok(verified(finding), "预期平移应记成已确认的发现");
          c.has(rowsOf(env)["PA-0D-gap"] ?? "", "已跳过", "缺口批行状态");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-0D-gap] ")), "跳过的缺口批不应落地");
        },
      },
    ],
  },
  {
    id: "wrap-resume",
    title: "收尾时发行包构建不过：停下；场外修好后再启动，只补构建与完成标记",
    runs: [
      {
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
          expectStopped(c, env, "发行包构建没过：构建环境有问题，先停");
          c.has(env.result?.conclusion ?? "", "已落地 13 个批次", "结论里的落地数");
          c.eq(holeNames(env), ["开工前确认施工计划", "发行包构建没过怎么办"], "停下等人的顺序");
          c.eq(names(env, /^发行包修理工/), ["发行包修理工·第1轮", "发行包修理工·第2轮"], "停下之前先修了两轮");
          const onRemote = subjects(env, "origin/main");
          c.ok(onRemote.includes("[PA-4A] 同步文档、落地报告与真机验收清单"), "收尾的文档提交应已在远端");
          c.ok(!onRemote.some((one) => one.startsWith("[PA-4A] 收尾完成")), "完成标记不应在远端");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
          const row = rowsOf(env)["PA-4A"] ?? "";
          c.has(row, "未完成（运行在此停下）", "PA-4A 行状态");
          c.has(row, "发行包未构建成功", "PA-4A 行说明");
          c.has(read(env, LEDGER) ?? "", "｜PA-4A｜发行包构建没过怎么办｜处置：stop｜构建环境有问题，先停", "总账里的等人记录");
          c.has(read(env, `${REVIEWS}/PA-4A.md`) ?? "", "- 发行包修理工第 2 轮：", "停下时发行包修理工做过什么的记录也要落盘");
        },
        after: async (env) => {
          await env.heal();
        },
      },
      {
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["沿用上次确认的计划吗"], "停下等人的顺序");
          c.ok(env.logs.includes("收尾的文档提交已经在之前的运行里落地，从构建发行包接着做。"), "日志应说明只补后面的部分");
          c.eq(names(env, /^文档同步员$|^验收清单撰写员$|^独立读者$|^收尾评审员$|^文档修订员$|^施工员/), [], "续跑收尾不应重写文档，已落地的批次不应再施工");
          c.eq(subjects(env, "origin/main").filter((one) => one === "[PA-4A] 同步文档、落地报告与真机验收清单").length, 1, "文档提交只应有一笔");
          c.eq(names(env, /^发行包修理工/), [], "场外修好后不应再有修理工");
          c.has(rowsOf(env)["PA-4A"] ?? "", "补齐收尾里没走完的部分", "PA-4A 行说明");
          c.has(gitOk(env, ["show", `origin/main:${REVIEWS}/PA-4A.md`]), "运行编号 wrap-resume#1", "续跑不应冲掉此前运行的留痕");
        },
      },
    ],
  },
  {
    id: "release-not-run",
    title: "核验发行包的 aapt2 路径失效：按「没跑起来」停下等人，不叫修理工；装好后重试通过",
    runs: [
      {
        holes: {
          "发行包构建没过怎么办": [
            async ({ env }) => {
              await env.updateState((state) => void (state.aapt = "ok"));
              return { action: "retry", note: "build-tools 装回来了" };
            },
          ],
        },
        ask: askWith([
          [
            /^文档同步员$/,
            async (context) => {
              await context.env.updateState((state) => void (state.aapt = "missing"));
              return undefined;
            },
          ],
        ]),
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["开工前确认施工计划", "发行包构建没过怎么办"], "停下等人的顺序");
          const prompt = env.holeLog[1]?.prompt ?? "";
          c.has(prompt, "发行包构建没跑起来", "停下时应说明是没跑起来，不是构建失败");
          c.has(prompt, "aapt2 没跑起来，核不了包名", "停下时应说明是核验工具起不来");
          c.eq(names(env, /^发行包修理工/), [], "工具起不来不应叫修理工");
          c.has(rowsOf(env)["PA-4A"] ?? "", "发行包已构建并核验", "重试后 PA-4A 行说明");
        },
      },
    ],
  },
  {
    id: "release-fix",
    title: "发行包修理工改了代码后构建通过：修好的代码要进提交并推送；记录目录里被守卫撤出去的截图不会被收尾的两笔提交带进去",
    runs: [
      {
        ask: askWith([
          [/^施工员·PA-3A·第1步$/, (context) => stepWith(context, (env) => env.write(`${ORDERS}/PA-3A-sketch.png`, "不是真的图片，只是路径像截图\n"))],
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
          await expectFinished(c, env, { untracked: [`${ORDERS}/PA-3A-sketch.png`] });
          c.eq(holeNames(env), ["开工前确认施工计划"], "停下等人的顺序");
          c.eq(names(env, /^发行包修理工/), ["发行包修理工·第1轮"], "发行包修理工只应来一轮");
          const onRemote = subjects(env, "origin/main");
          c.eq(onRemote.filter((one) => one === "[PA-4A] 发行包构建修复").length, 1, "发行包修理工修好的代码应进提交");
          c.has(gitOk(env, ["show", `origin/main:${APP}/lib/dry_release_fix.dart`]), "DryReleaseFix", "修好的文件应在远端 main 上");
          const fix = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-4A\\] 发行包构建修复", "-1", "origin/main"]).trim();
          const seal = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-4A\\] 收尾完成", "-1", "origin/main"]).trim();
          c.eq(env.git(["merge-base", "--is-ancestor", fix, seal]).status, 0, "修复提交应排在收尾完成标记之前");
          c.lacks(gitOk(env, ["ls-tree", "-r", "--name-only", "origin/main"]), "PA-3A-sketch.png", "被守卫撤出去的截图不应进任何一笔提交");
          c.ok((await env.read(`${ORDERS}/PA-3A-sketch.png`)) !== null, "被守卫撤出去的截图应留在工作区，没有被删掉");
          c.has(rowsOf(env)["PA-3A"] ?? "", "范围外文件未提交：", "PA-3A 行应记下没提交的文件");
          c.has(rowsOf(env)["PA-4A"] ?? "", "发行包已构建并核验", "PA-4A 行说明");
          c.lacks(env.result.conclusion, "收尾完成标记没有提交", "收尾完成标记不应被守卫拦下");
        },
      },
    ],
  },
  {
    id: "seal-guard",
    title: "收尾完成标记里混进了密钥样式的内容：守卫拦下，不提交不推送；场外删掉后重跑，只补构建与完成标记",
    runs: [
      {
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
              // 修理工的总结会被写进评审留痕；这里让它带上一段密钥样式的内容，看收尾的两笔记录提交会不会把它推上去。
              return { summary: `把配置里的 ${env.fakeSecret()} 换成了从本地配置读取（空跑桩）`, changedFiles: [], environmental: false };
            },
          ],
        ]),
        verify: async (c, env) => {
          expectStopped(c, env, "PA-4A 收尾完成标记没有提交，也没有推送：提交前守卫没有通过");
          c.has(env.result?.conclusion ?? "", "收尾完成标记没有提交，也没有推送", "守卫拦下时运行应以「标记没有提交」停下");
          c.eq(holeNames(env), ["开工前确认施工计划"], "停下等人的顺序");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-4A] 收尾完成")), "完成标记不应在远端");
          c.lacks(gitOk(env, ["show", `origin/main:${REVIEWS}/PA-4A.md`]), "sk-", "远端留痕里不应有密钥");
          c.lacks(gitOk(env, ["show", `origin/main:${LEDGER}`]), "sk-", "远端总账里不应有密钥");
          c.eq(await branchOf(env), BRANCH, "应停在工作分支上");
          c.has(read(env, `${REVIEWS}/PA-4A.md`) ?? "", "sk-", "留痕里的密钥只在磁盘上，没有进提交");
          c.ok(
            env.result?.notCovered.some((one) => one.startsWith("总账的最后状态没能提交进 git（提交前守卫没有通过")),
            "未覆盖清单应说明总账的最后状态也被守卫拦下",
          );
          c.has(rowsOf(env)["PA-4A"] ?? "", "收尾完成标记未提交", "PA-4A 行说明");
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
        // 重跑时让构建再失败一次：这样这一轮自己也有留痕要写，脚本会整份重写这个文件——不接回旧记录的话，此前运行的记录就被冲掉了。
        prepare: async (env) => {
          await env.updateState((state) => void (state.fail.build = 1));
        },
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["沿用上次确认的计划吗"], "停下等人的顺序");
          c.eq(names(env, /^发行包修理工/), ["发行包修理工·第1轮"], "重跑时构建又失败过一次，修理工应来一轮");
          const trail = gitOk(env, ["show", `origin/main:${REVIEWS}/PA-4A.md`]);
          c.lacks(trail, "sk-", "重跑后远端留痕里不应有密钥");
          c.has(trail, "〈已删〉", "重跑后远端留痕应是场外删过的版本");
          c.has(trail, "运行编号 seal-guard#1", "续跑不应冲掉此前运行的留痕");
          c.has(trail, "此前运行留下的记录，原样保留", "续跑应把此前运行的留痕接在后面");
          c.has(trail, "## 收尾产出", "此前运行记下的收尾产出应还在");
          c.has(trail, "- 发行包修理工第 1 轮：", "这一轮自己的记录应接在后面");
        },
      },
    ],
  },
  {
    id: "remote-moved",
    title: "别的会话往远端 main 推了新提交：推送前并进来、重跑门禁与口径对账",
    runs: [
      {
        ask: askWith([
          [
            /^施工员·PA-1A·第1步$/,
            (context) =>
              stepWith(context, (env) =>
                env.updateState((state) =>
                  void state.hooks.push({
                    stage: "check",
                    after: 1,
                    action: {
                      type: "remoteAdvance",
                      message: "场外提交：别的会话推了 main",
                      writes: [{ path: "docs/remote-1.md", content: "# 场外的改动\n" }],
                    },
                  }),
                ),
              ),
          ],
        ]),
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["开工前确认施工计划"], "停下等人的顺序：能自动并进来就不该停");
          const onRemote = subjects(env, "origin/main");
          c.ok(onRemote.includes("场外提交：别的会话推了 main"), "场外提交应在远端 main 上");
          const outside = gitOk(env, ["log", "--format=%h", "--fixed-strings", "--grep=场外提交：别的会话推了 main", "-1", "origin/main"]).trim();
          const next = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-1B\\] ", "-1", "origin/main"]).trim();
          c.eq(env.git(["merge-base", "--is-ancestor", outside, next]).status, 0, "场外提交应在 PA-1B 之前并进来（也就是 PA-1A 落地的那一步）");
          const merge = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-1A\\] 推送前并入远端 main 的新提交", "-1", "origin/main"]).trim();
          c.ok(merge !== "", "并进来的那笔合并提交应带批次标记，读历史的人看得出它属于 PA-1A");
          c.eq(gitOk(env, ["rev-parse", "--short", `${merge}^2`]).trim(), outside, "合并提交的第二个父提交应是场外提交");
          c.eq(env.git(["cat-file", "-e", `origin/main:docs/remote-1.md`]).status, 0, "场外的文件应在远端 main 上");
          const trail1A = gitOk(env, ["show", `origin/main:${REVIEWS}/PA-1A.md`]);
          c.has(trail1A, "- 推送前并入了远端 main 的新提交（1 个），接着重跑门禁与口径对账", "PA-1A 留痕（应在远端 main 上，不只是磁盘上）");
          c.has(trail1A, "- 并入远端 main 后重跑门禁：通过", "并入后重跑门禁的结果");
          c.has(trail1A, "- 并入远端 main 后口径对账：通过（工具 72 / 备份键 21 / 清空槽 13 / journal v7 / ModuleKey 9 / 数据中心模块 8）", "并入后重跑口径对账的结果");
          c.ok(onRemote.some((one) => one.startsWith("[PA-1A] 实现 ")), "PA-1A 仍按原标题落地");
        },
      },
    ],
  },
  {
    id: "remote-conflict",
    title: "远端 main 的新提交和本批改了同一处：自动并进来冲突，停下等人；场外解完再启动",
    runs: [
      {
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
                    action: {
                      type: "remoteAdvance",
                      message: "场外提交：别人也改了共享文件",
                      appends: [{ path: SHARED, line: "shared: 场外在末尾追加的一行\n" }],
                    },
                  }),
                );
              }),
          ],
        ]),
        verify: async (c, env) => {
          expectStopped(c, env, "PA-1B 推送前停下：冲突要我看过");
          c.has(env.result?.conclusion ?? "", "已落地 9 个批次", "结论里的落地数");
          c.eq(holeNames(env), ["开工前确认施工计划", "推送不了 main 怎么办"], "停下等人的顺序");
          c.ok(subjects(env, "HEAD").some((one) => one.startsWith("[PA-1B] ")), "PA-1B 的提交应留在工作分支上");
          c.ok(!subjects(env, "origin/main").some((one) => one.startsWith("[PA-1B] ")), "PA-1B 不应在远端 main 上");
          c.has(rowsOf(env)["PA-1B"] ?? "", "已提交，未推送", "PA-1B 行状态");
          c.eq(env.git(["rev-parse", "-q", "--verify", "MERGE_HEAD"]).status === 0, false, "撤销合并后不应还处在合并中");
          c.eq(gitOk(env, ["status", "--porcelain"]).trim(), "", "停下后工作区应干净");
          c.has(read(env, LEDGER) ?? "", "｜PA-1B｜推送不了 main 怎么办｜处置：stop｜冲突要我看过", "总账里的等人记录");
        },
        // 场外处理：把远端 main 并进来，冲突处两边都留，推上去。
        after: async (env) => {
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
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["沿用上次确认的计划吗"], "停下等人的顺序");
          c.eq(names(env, /^施工员·PA-(0|1)/), [], "已落地的批次不应再施工");
          c.has(rowsOf(env)["PA-1B"] ?? "", "| 已落地 |", "此前落地的批次行状态");
          c.eq(subjects(env, "origin/main").filter((one) => one.startsWith("[PA-1B] ")).length, 1, "PA-1B 在远端 main 上只有一笔");
          const shared = gitOk(env, ["show", `origin/main:${SHARED}`]);
          c.ok(shared.includes("shared: 本批在末尾追加的一行") && shared.includes("shared: 场外在末尾追加的一行"), "共享文件两边的内容都应在远端");
        },
      },
    ],
  },
  {
    id: "orders-missing",
    title: "工单文件没落到磁盘：让撰写员重写，仍缺就停，不入库、不评审",
    runs: [
      {
        ask: askWith([
          [
            /^撰写员·第\d+章$/,
            (context) => {
              const batches = [...new Set([...context.prompt.matchAll(ORDER_PATH)].map((one) => one[1]))];
              if (batches.length === 0) throw new Error(`剧本：撰写员的提问里找不到工单路径：${context.prompt.slice(0, 200)}`);
              return {
                orders: batches.map((batch) => ({ batch, path: `${ORDERS}/${batch}.md`, steps: ["实现本批内容", "补上对应测试"], testFiles: [] })),
                flags: [],
              };
            },
          ],
        ]),
        verify: async (c, env) => {
          expectStopped(c, env, "工单文件写不出来：");
          c.eq(holeNames(env), [], "这种情况不该停给人，脚本自己判断后停");
          const writers = asks(env, /^撰写员·第\d+章$/);
          c.eq(writers.length, 18, "九位撰写员各被叫两次");
          c.ok(writers.filter((one) => one.nth === 2).every((one) => one.prompt.startsWith("这些工单文件在磁盘上不存在")), "第二次应是要求重写");
          c.eq(names(env, /^工单总审$|^工单评审员|^跨章评审员/), [], "工单没写出来就不该往下评审");
          c.ok(!subjects(env, "HEAD").includes("[PA-plan] 九章工单与计划评审留痕"), "不应有计划留痕提交");
          c.eq(gitOk(env, ["ls-files", "--", PLAN]).trim(), "", "plan.json 不应入库");
          c.has(env.result?.conclusion ?? "", `${ORDERS}/PA-0A.md`, "结论应点名缺的工单");
        },
      },
    ],
  },
  {
    id: "format-silent",
    title: "脚本自己格式化却没报处理个数：不叫修理工，直接停下等人",
    runs: [
      {
        holes: { "门禁或检查过不去怎么办": [UNSILENCE_FORMAT()] },
        ask: askWith([
          [
            /^施工员·PA-1A·第1步$/,
            (context) =>
              stepWith(context, async (env) => {
                await env.write(`${APP}/lib/dry_messy.dart`, "// 空跑桩：提交前不存在、现在不干净的文件\n// UNFORMATTED\n");
                await env.updateState((state) => void (state.formatSilent = true));
              }),
          ],
        ]),
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["开工前确认施工计划", "门禁或检查过不去怎么办"], "停下等人的顺序");
          const prompt = env.holeLog[1]?.prompt ?? "";
          c.has(prompt, "门禁「格式整理」没过（脚本自己格式化没成，修理工帮不上）", "停下时应说明是格式化没成");
          c.has(prompt, "应处理 1 个，输出显示 -1 个", "停下时应带上处理个数");
          c.eq(names(env, /^门禁修理工·PA-1A·/), [], "格式化没成不该叫修理工");
          c.lacks(read(env, `${APP}/lib/dry_messy.dart`) ?? "", "UNFORMATTED", "重试后文件应被格式化");
          c.ok(env.logs.includes("已由脚本格式化 1 个文件（提交前本来就干净、本批改乱了）。"), "重试后应由脚本格式化");
        },
      },
    ],
  },
  {
    id: "census-accept",
    title: "口径对不上且确认是预期数字算错：按修正量接受并记入总账，之后的预期跟着平移",
    runs: [
      {
        holes: {
          "口径对不上怎么办": [
            () => ({ action: "accept", note: "确认是附录三多算了一个备份键", delta: { ...ZERO_OFFSETS, backupKeys: -1 } }),
          ],
        },
        ask: askWith([
          [/^施工员·PA-3A·第1步$/, (context) => stepWith(context, (env) => env.mutate({ backupKeys: -1 }))],
          [
            /^口径对账员·/,
            () => ({ resolution: "expectationWrong", summary: "附录三多算了一个备份键（空跑桩）", changedFiles: [], evidence: "对照第四章要求，只需一个键（空跑桩）" }),
          ],
        ]),
        verify: async (c, env) => {
          await expectFinished(c, env, { counted: { ...FINAL, backupKeys: 23 } });
          c.eq(holeNames(env), ["开工前确认施工计划", "口径对不上怎么办"], "停下等人的顺序");
          c.eq(names(env, /^口径对账员/), ["口径对账员·PA-3A·第1号"], "对账员说预期算错后就该停下等人，不该再对账");
          c.eq(planOf(env).censusOffsets, { ...ZERO_OFFSETS, backupKeys: -1 }, "计划里记下的预期修正");
          c.has(rowsOf(env)["PA-3A"] ?? "", "预期按实际情况修正：backupKeys-1", "PA-3A 行口径说明");
          const finding = env.result.findings.find((one) => one.what.startsWith("口径预期修正"));
          c.ok(verified(finding), "预期修正应记成已确认的发现");
          c.has(finding?.what ?? "", "之后各批的预期随之平移", "发现应说明影响");
          c.has(read(env, LEDGER) ?? "", "口径预期与实际不一致，已确认是预期数字算错并修正", "总账待定事项");
          c.has(read(env, LEDGER) ?? "", "｜PA-3A｜口径对不上怎么办｜处置：accept｜确认是附录三多算了一个备份键", "总账里的等人记录");
        },
      },
    ],
  },
  {
    id: "environmental",
    title: "门禁没过但修理工判断是环境问题：不再空转修理工，直接停下等人",
    runs: [
      {
        holes: { "门禁或检查过不去怎么办": [HEAL_AND_RETRY("依赖装好了")] },
        ask: askWith([
          [/^施工员·PA-1A·第1步$/, (context) => stepWith(context, setFailure("check", 1))],
          [/^门禁修理工·PA-1A·第1号$/, () => ({ summary: "本机依赖没装好（空跑桩）", changedFiles: [], environmental: true })],
        ]),
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["开工前确认施工计划", "门禁或检查过不去怎么办"], "停下等人的顺序");
          c.has(env.holeLog[1]?.prompt ?? "", "没过，修理工判断是环境问题（代码没错）", "停下时应说明修理工的判断");
          c.eq(names(env, /^门禁修理工/), ["门禁修理工·PA-1A·第1号"], "环境问题只该叫一次修理工");
        },
      },
    ],
  },
  {
    id: "busy-start",
    title: "启动时别的会话的构建一直占着本机：停下等人，空下来后重查开工条件",
    runs: [
      {
        prepare: (env) => env.updateState((state) => void (state.busyMode = "forever")),
        holes: { "开工条件不满足怎么办": [HEAL_AND_RETRY("别的会话的构建结束了")] },
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["开工条件不满足怎么办", "开工前确认施工计划"], "停下等人的顺序");
          c.has(env.holeLog[0]?.prompt ?? "", "本机有别的构建或测试在跑，等了 30 分钟没结束", "停下时应说明等了多久");
          c.ok(env.logs.filter((line) => line === "本机有其他构建或测试在跑，等 30 秒再看。").length >= 59, "应先等满 60 轮");
          c.eq(names(env, /^核对员·第\d+章$/).length, 9, "空下来之后才进入计划阶段");
          c.has(read(env, LEDGER) ?? "", "｜开工条件不满足怎么办｜处置：retry｜别的会话的构建结束了", "总账里的等人记录");
        },
      },
    ],
  },
  {
    id: "scope-missing",
    title: "本批删掉了暂存范围里的一个文件：删除进提交，别的批次不受影响",
    runs: [
      {
        ask: askWith([[/^施工员·PA-0A-gap·第1步$/, (context) => stepWith(context, (env) => env.remove("package-lock.json"))]]),
        verify: async (c, env) => {
          await expectFinished(c, env);
          c.eq(holeNames(env), ["开工前确认施工计划"], "停下等人的顺序");
          const commit = gitOk(env, ["log", "--format=%h", "--grep=^\\[PA-0A-gap\\] ", "-1", "origin/main"]).trim();
          c.eq(env.git(["cat-file", "-e", `${commit}:package-lock.json`]).status === 0, false, "被删的文件应从这一笔提交里消失");
          c.eq(env.git(["cat-file", "-e", `${commit}^:package-lock.json`]).status, 0, "上一笔提交里这个文件还在");
          c.eq(env.git(["cat-file", "-e", "origin/main:package-lock.json"]).status === 0, false, "之后的提交不应把它带回来");
        },
      },
    ],
  },
].map((scenario) => ({
  ...scenario,
  runs: scenario.runs.map((run, index) => ({ ...run, id: `${scenario.id}#${index + 1}` })),
}));

// ═══════════════════════════════ 反向对照 ═══════════════════════════════
// 每条：把脚本（或工具）改坏一处 → 对应剧本必须报出 expect 指定的那条错（光「报错了」不算，得是盯这处逻辑的那条）。
// 锚点在文件里必须恰好出现一次，否则这条对照自己算失败。
export const MUTATIONS = [
  {
    id: "格式化后不核对处理个数",
    expect: "停下等人的顺序",
    scenario: "format-silent",
    from: "if (formatted.exitCode !== 0 || handled !== policy.toFormat.length) {",
    to: "if (formatted.exitCode !== 0) {",
  },
  {
    id: "格式整理没成也去叫修理工",
    expect: "停下等人的顺序",
    scenario: "format-silent",
    from: 'const scriptSide = pass.result.notRun || pass.stage === "格式整理";',
    to: "const scriptSide = pass.result.notRun;",
  },
  {
    id: "跳过批次后不平移口径预期",
    expect: "结论",
    scenario: "skip-batch",
    from: "function dropExpectation(batch: BatchSpec): void {",
    to: "function dropExpectation(batch: BatchSpec): void {\n  return;",
  },
  {
    id: "推送前不并入远端 main 的新提交",
    expect: "推送不了 main 怎么办",
    scenario: "remote-moved",
    from: "if (Number(remoteAhead) > 0) {",
    to: "if (Number(remoteAhead) > 999) {",
  },
  {
    id: "静态检查摘要数不出诊断",
    expect: "静态检查摘要应数出两条诊断",
    scenario: "bumpy",
    from: String.raw`/^\s*(?:error|warning|info)\s*•\s/`,
    to: String.raw`/^\s*(error|warning|info)•/`,
  },
  {
    id: "git 不关路径转义（中文文件名变假路径）",
    expect: "第一轮提示里的冲突文件应是真实中文路径",
    scenario: "bumpy",
    from: 'return await world.run("git", ["-c", "core.quotepath=false", ...args], { timeoutMs });',
    to: "return await world.run(\"git\", [...args], { timeoutMs });",
  },
  {
    id: "续跑收尾时当作没做过",
    expect: "续跑收尾不应重写文档",
    scenario: "wrap-resume",
    from: 'const resumeOnly = (await landedCommit(batch)) !== "";',
    to: "const resumeOnly = false;",
  },
  {
    id: "停下的批次仍写着进行中",
    expect: "PA-1A 行状态",
    scenario: "gate-stuck",
    from: 'if (noteOf(batch).status !== "进行中") continue;',
    to: "if (true) continue;",
  },
  {
    id: "门禁停下次数不设上限",
    expect: "剧本只准备了 3 次答案",
    scenario: "gate-stuck",
    from: "if (holeVisits > GATE_HOLE_LIMIT) {\n        state.stopped = `${batch.id} 的门禁「${pass.stage}」停下超过两次仍要求重试，停止运行。`;",
    to: 'if (holeVisits > 99) {\n        state.stopped = `${batch.id} 的门禁「${pass.stage}」停下超过两次仍要求重试，停止运行。`;',
  },
  {
    id: "环境问题也空转修理工",
    expect: "停下等人的顺序",
    scenario: "environmental",
    from: "if (scriptSide || environmental || failedRounds >= GATE_FIX_ROUNDS) {",
    to: "if (scriptSide || failedRounds >= GATE_FIX_ROUNDS) {",
  },
  {
    id: "收尾批宣告两次（父提交被冲掉）",
    expect: "开始 PA-4A 只记一次",
    scenario: "happy-push",
    from: "if (resumeOnly) await announceBatch(context, true);",
    to: "await announceBatch(context, resumeOnly);",
  },
  {
    id: "全程落本地时落地数算错",
    expect: "行状态",
    scenario: "happy-local",
    from: 'if (noteOf(batch).status !== "已提交，未推送") continue;',
    to: "if (true) continue;",
  },
  {
    id: "暂存不按存在性筛范围",
    expect: "暂存失败",
    scenario: "scope-missing",
    from: 'const paths = existing === null || existing.length === 0 ? [...ADD_SCOPE] : existing;',
    to: "const paths = [...ADD_SCOPE];",
  },
  {
    id: "收尾时把输出末尾的空行当成不属于记录目录的改动",
    scenario: "happy-push",
    from: '.filter((raw) => raw.trim() !== "")\n    .every((raw) => raw.slice(3).trim().startsWith(PA_DIR));',
    to: '.every((raw) => raw.slice(3).trim().startsWith(PA_DIR));',
    expect: "未覆盖清单应只有两条固定项",
  },
  {
    id: "分支不采用时仍给缺口批派工单",
    scenario: "missing-branch",
    from: '    .filter((id) => !droppedBatches.includes(id))\n    .map((id) => {\n      const spec = batchOf(id);\n      const folded',
    to: '    .map((id) => {\n      const spec = batchOf(id);\n      const folded',
    expect: "缺口批应从工单里去掉",
  },
  {
    id: "跳过带来区间预期的批次后不修正之后的预期",
    scenario: "skip-gap",
    from: "    shiftExpectation(key, -deltaLow, -deltaHigh);",
    to: "    if (deltaLow === deltaHigh) shiftExpectation(key, -deltaLow, -deltaHigh);",
    expect: "预期两端各减之后，后面的批次应直接对上账，不该再停下",
  },
  {
    id: "守卫撤出的文件在下次暂存时又被加回来",
    scenario: "bumpy",
    from: 'const excluded = keptOutOfIndex.map((one) => `:(exclude,literal)${one}`);\n  const staged = await runGit(["add", "-A", "--", ...paths, ...excluded]);',
    to: 'const excluded: string[] = [];\n  const staged = await runGit(["add", "-A", "--", ...paths, ...excluded]);',
    expect: "范围外文件的说明只应出现一次",
  },
  {
    id: "收尾停在构建这一步时仍记成已落地",
    scenario: "wrap-resume",
    from: '      note.status = "未完成（运行在此停下）";\n      note.note = `${note.note}；发行包未构建成功`.replace(/^；/, "");',
    to: '      note.note = `${note.note}；发行包未构建成功`.replace(/^；/, "");',
    expect: "结论里的落地数",
  },
  {
    id: "推送阶段追加的留痕不落盘",
    scenario: "remote-moved",
    from: "    await writeTrail(batch, batch.title);\n    if (!landed.ok) {",
    to: "    if (!landed.ok) {",
    expect: "PA-1A 留痕",
  },
  {
    id: "合并审计工具不关路径转义",
    expect: "脚本抛错",
    scenario: "happy-push",
    tool: "merge_audit.mjs",
    from: '["-c", "core.quotepath=false", ...args]',
    to: "[...args]",
  },
  {
    id: "评审员自己说关了就不再交第三方确认",
    scenario: "bumpy",
    from: "for (let round = 0; round < 2 && (round === 0 || open.length > 0); round += 1) {",
    to: "for (let round = 0; round < 2 && open.length > 0; round += 1) {",
    expect: "也要有一名第三方确认员逐条确认",
  },
  {
    id: "跳过批次后报告里的减量写成加号",
    scenario: "skip-batch",
    from: 'changed.push(`${key}${signed(-deltaLow)}${deltaHigh === deltaLow ? "" : `~${signed(-deltaHigh)}`}`);',
    to: 'changed.push(`${key}${signed(deltaLow)}${deltaHigh === deltaLow ? "" : `~${signed(deltaHigh)}`}`);',
    expect: "发现里写的应是减掉多少（带负号）",
  },
  {
    id: "并入远端后重跑门禁的结果不留痕",
    scenario: "remote-moved",
    from: 'trail(batch).push(`- 并入远端 main 后重跑门禁：${gates.passed ? "通过" : "没有通过"}`);\n',
    to: "",
    expect: "并入后重跑门禁的结果",
  },
  {
    id: "批次总数写死成十四",
    scenario: "missing-branch",
    from: "`${totalBatchText()}个批次处理完毕：",
    to: "`十四个批次处理完毕：",
    expect: "结论",
  },
  {
    id: "核验工具起不来时当作构建失败去叫修理工",
    scenario: "release-not-run",
    from: "if (badging.exitCode === -1) {",
    to: "if (badging.exitCode === 999) {",
    expect: "工具起不来不应叫修理工",
  },
  {
    id: "守卫的提醒不转记",
    scenario: "bumpy",
    from: "        rounds.push(text);\n        if (!state.pending.includes(text)) state.pending.push(text);\n",
    to: "",
    expect: "守卫的提醒应记进留痕",
  },
  {
    id: "收尾停在构建时修理工的记录不落盘",
    scenario: "wrap-resume",
    // 收尾一段的整份重写是停下时唯一写留痕的地方（2026-12-13 收尾带上运行编号后，构建阶段旧的那次写入变多余、已删）。
    from: "if (activeBatch !== null && merging.exitCode !== 0) await writeTrail(activeBatch, activeBatch.title);",
    to: "",
    expect: "停下时发行包修理工做过什么的记录也要落盘",
  },
  {
    id: "发行包修理工修好的代码不进提交",
    scenario: "release-fix",
    from: "    const fixed = !fixerRan || (await commitReleaseFix(batch));",
    to: "    const fixed = true;",
    expect: "发行包修理工修好的代码应进提交",
  },
  {
    // 被守卫撤出去的文件又被加回暂存区：守卫看的是限定过的路径，看不到它，所以提交范围也必须排除它。
    // 提交范围若还是整个记录目录，这个文件就进了提交（剧本报「不应进任何一笔提交」）；现在它留在暂存区，报在「结束时工作区」那条断言上。
    id: "记录目录的提交把守卫撤出的文件加回来",
    scenario: "release-fix",
    from: '  const staged = await runGit(["add", "-A", "--", PA_DIR, ...excluded]);',
    to: '  const staged = await runGit(["add", "-A", "--", PA_DIR]);',
    expect: "结束时工作区只应剩下被守卫撤出去、没进提交的文件",
  },
  {
    id: "收尾完成标记绕过提交前守卫",
    scenario: "seal-guard",
    from: "  if (json === null || guard.exitCode !== 0) {",
    to: "  if (json === null || guard.exitCode === 99) {",
    expect: "守卫拦下时运行应以「标记没有提交」停下",
  },
  {
    id: "续跑时把此前运行的留痕冲掉",
    scenario: "seal-guard",
    from: "  await loadSavedPlan();\n  await loadTrails();\n",
    to: "  await loadSavedPlan();\n",
    expect: "续跑不应冲掉此前运行的留痕",
  },
];
