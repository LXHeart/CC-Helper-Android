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

/**
 * 评审意见关不掉：停下等人。retried = 按用户决定已经换人再修过一轮，这次还能再选一次「再修一轮」（按处置说明定点再修，
 * 之后还有没关的走 askResidualDeadlock）。大脚本里这个洞同样带着自动填法，单批脚本不沿用。
 * 两次停下是两个等人点：洞填过一次以后，洞体在每次到达时都会执行；两处共用一个洞的话，第一次停下时填的「再修一轮」
 * 会在再修之后没再问人又执行一遍（2026-12-12 PA-0D-gap 第二次运行就是这样停下，结论还写成了「用户仍要求再修」）。
 */
async function askReviewDeadlock(batch: BatchSpec, open: ReviewFinding[], label: string, retried: boolean): Promise<ReviewRemedy> {
  const head = [
    retried
      ? `批次 ${batch.id}：${label}修了多轮，按用户决定换新的修订员与确认员又修了一轮，仍有未关闭的或新发现的问题。`
      : `批次 ${batch.id}：${label}修了多轮，第三方确认后仍有未关闭的或新发现的问题。`,
    ...findingLines(open),
    "",
  ];
  if (!retried) {
    log(`⏸ 停下来等人决定：${batch.id} 的评审意见关不掉怎么办（仍有 ${open.length} 条）。`);
    const remedy = await hole<ReviewRemedy>(
      "评审意见关不掉怎么办",
      [
        ...head,
        "请转告用户后按其决定返回：retry（再修一轮，换新的修订员与确认员；仍没关的会回来再问一次，不会自动算作接受）/ accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。",
      ].join("\n"),
    );
    // 答复之后要往下派人、写盘：先把回放缓存关掉，免得修订运行接缓存时这些步骤被回放跳过。
    if (remedy.action === "retry") await closeReplayCache(`review:${batch.id}:${fingerprint(remedy.note)}`);
    state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜评审意见关不掉怎么办｜处置：${remedy.action}｜${remedy.note}`);
    return remedy;
  }
  log(`⏸ 停下来等人决定：${batch.id} 再修一轮后意见仍没关怎么办（仍有 ${open.length} 条）。`);
  const remedy = await hole<ReviewRemedy>(
    "再修一轮后意见仍没关怎么办",
    [
      ...head,
      "再修的机会还剩最后一次。请转告用户后按其决定返回：retry（定点再修一轮：再换一组没参与过的修订员与确认员，只修点名的意见；每条怎么处理写进处置说明，逐条对应意见编号，说明里没点到的意见照「认同的修掉，不认同的给出证据」；修完仍没关的会再停下问一次，不会自动算作接受）/ accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。",
    ].join("\n"),
  );
  if (remedy.action === "retry") await closeReplayCache(`again:${batch.id}:${fingerprint(remedy.note)}`);
  state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜再修一轮后意见仍没关怎么办｜处置：${remedy.action}｜${remedy.note}`);
  return remedy;
}

/**
 * 定点再修后仍有没关的：第三次停下等人。handled = 主会话已在这次停下时直接处理了剩下的意见（之后由没参与过的收尾核对员
 * 只读复核）；这里不再提供「再修一轮」。和上面两个一样是单独的等人点：洞填过一次以后，洞体在每次到达时都会执行。
 */
async function askResidualDeadlock(batch: BatchSpec, open: ReviewFinding[], label: string): Promise<ResidualRemedy> {
  log(`⏸ 停下来等人决定：${batch.id} 定点再修后意见仍没关怎么办（仍有 ${open.length} 条）。`);
  const remedy = await hole<ResidualRemedy>(
    "定点再修后意见仍没关怎么办",
    [
      `批次 ${batch.id}：${label}换人再修过两轮（第二轮是按处置说明的定点再修），仍有未关闭的或新发现的问题。`,
      ...findingLines(open),
      "",
      "请转告用户后按其决定返回：handled（主会话已在这次停下时直接处理了剩下的意见——不是修订员做的：在处置说明里逐条写明改了什么，流程会派一位没参与过的收尾核对员只读复核，全部关闭才继续，仍有没关的就结束运行）/ accept（接受这些意见暂不关闭，记入总账后继续）/ skip（跳过本批）/ stop（结束运行）。",
      "再修的机会已经用过两次，这一次不再提供「再修一轮」。",
    ].join("\n"),
  );
  if (remedy.action === "handled") await closeReplayCache(`residual:${batch.id}:${fingerprint(remedy.note)}`);
  state.holeLog.push(`- ${await nowStamp()}｜${batch.id}｜定点再修后意见仍没关怎么办｜处置：${remedy.action}｜${remedy.note}`);
  return remedy;
}

/** 还取不到的分支：单批脚本只看这一次运行要合并的那一个分支（别的合并批各走各的运行，到那时再查）。 */
async function missingBranches(): Promise<string[]> {
  // 与运行起点取同一个批次号：启动参数没填时用启动副本里写死的 LAUNCH_BATCH（声明在入口里，调用到这里时早已初始化）。
  const wanted = BATCHES.find((one) => one.id === (String(args.batch ?? "").trim() || LAUNCH_BATCH));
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
