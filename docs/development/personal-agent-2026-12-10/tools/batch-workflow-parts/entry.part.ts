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
const KIND: BatchSpec["kind"] = "@KIND@";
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
  //#only merge
  if (fromScratch.includes(found.branch)) {
    return halt(`${found.id} 要合并的分支 ${found.branch} 已决定不采用、整章按设计文档从零实现。这一批改用 ${KIND_SCRIPT.build} 做。`);
  }
  //#end
  //#only wrap
  if (await wrapFinished()) {
    alreadyDone = "收尾已经在之前的运行里完成（完成标记已在远端 main 上），这次没有改动任何东西。";
    log(alreadyDone);
    return null;
  }
  //#end
  //#only merge build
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
  //#end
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
const LAUNCH_BATCH = "";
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
    //#only merge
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
    //#end
    //#only build
    phase("按工单分步实现");
    await announceBatch(context, false);
    await publishLedger(`按工单分步实现（共 ${context.steps.length} 步，每一步换一名施工员）`);
    const work = await buildSteps(context);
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
    //#end
    //#only wrap
    const resumeOnly = (await landedCommit(picked)) !== "";
    if (!resumeOnly) {
      phase("同步文档并整理真机验收清单");
      await announceBatch(context, false);
      await publishLedger("同步文档，写落地报告与真机验收清单");
      await wrapDocs(context);
      phase("跑静态检查、定向测试与完整检查");
      await publishLedger("跑静态检查、定向测试与完整检查（完整检查通常七分钟上下）");
      stage = await gateStage(context, "这是收尾批次：改动来自文档同步与落地报告。");
      if (stage.ok) {
        phase("口径对账后提交并推送");
        await publishLedger("口径对账，然后提交并推送 main");
        stage = await censusCommitLand(
          picked,
          `[${picked.id}] 同步文档、落地报告与真机验收清单`,
          "最终口径见「门禁与口径」一栏。",
          "这是收尾批次：改动来自文档同步与落地报告。",
          context.testFiles,
        );
      }
    } else {
      log("收尾的文档提交已经在之前的运行里落地，从构建发行包接着做。");
    }
    if (stage.ok) {
      phase("构建发行包并核验");
      // 首次走到这里时这一批上面已经宣告过；续跑才需要补一次，否则总账里的父提交会被冲掉。
      if (resumeOnly) await announceBatch(context, true);
      await publishLedger("构建正式发行包，并核验包名与通知图标资源");
      stage = await buildStage(context);
    }
    if (stage.ok) {
      phase("本地 main 对齐远端并切回");
      await publishLedger("落完成标记并推送，本地 main 对齐远端后切回");
      stage = await syncStage(context);
    }
    //#end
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
    //#only merge build
    /已落地/.test(note.status);
  //#end
  //#only wrap
    (await wrapFinished());
  //#end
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
//#only wrap
try {
  await artifact.file("device-checklist", `${PA_DIR}/DEVICE-CHECKLIST.md`, { title: "真机验收清单" });
} catch (error) {
  log(`真机验收清单没能发布成卡片（可能还没写出来）：${String(error).slice(0, 200)}`);
}
//#end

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
          //#only merge build
          "评审意见由没参与过的第三方确认员从代码独立确认后才算关闭；未关闭的逐条列在发现里。",
          //#end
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
