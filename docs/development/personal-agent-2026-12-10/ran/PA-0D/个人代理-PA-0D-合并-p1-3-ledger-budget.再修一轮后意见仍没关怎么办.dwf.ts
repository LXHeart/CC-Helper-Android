// 主会话的决定（2026-12-12；已当场转告用户，没等到答复，这里如实记着是谁定的）。
// M10 说的现象是真的——修订员的修复只在工作区、没进暂存区——但原因不在修订员：仓库里残留着一个空的
// .git/index.lock，从那以后流程每一次 git add 都是退出码 128（index.lock: File exists）；
// 审计循环、评审修订轮、再修一轮三处的 stageAll() 都没有看返回值，确认员于是每轮都对着旧的暂存内容判「没关」。
// 锁的来历（系统日志）：2026-12-12 12:54:16 一个在沙盒里跑的 git 进程建了它，回滚时要删被沙盒拒绝
// （Sandbox: git deny file-write-unlink .git/index.lock），留下了这个 0 字节的文件。
// 主会话已经把它挪走。放行之前做两件事：把修复暂存好；逐条核对修好的文本确实进了暂存内容、
// 被改掉的旧文本确实不在了。有一项不成立就不放行，带着明细转到新的等人点。
const stagedBeforeRelease = await stageAll();
if (stagedBeforeRelease.exitCode !== 0) {
  return await hole<ReviewRemedy>(
    "意见没关且暂存又失败怎么办",
    [
      `批次 ${batch.id}：合并复核剩下的 ${open.length} 条意见没关；主会话放行前先把修订员的修复暂存，git add 退出码 ${stagedBeforeRelease.exitCode}。`,
      clip(stagedBeforeRelease.stderr, 600),
      "",
      "先查 .git/index.lock 是不是又有残留、有没有 git 进程在跑，再转告用户后按其决定返回：accept / skip / stop。",
      ...findingLines(open),
    ].join("\n"),
  );
}
// [路径, 文本]：修好的文本——暂存内容里的命中数要等于工作区里的，且不少于 1。
const fixedTexts: Array<[string, string]> = [
  ["cc_helper_app/lib/settings/settings_page.dart", "日程已进备份（九类业务数据）"],
  ["cc_helper_app/lib/settings/settings_page.dart", "不属于九模块"],
  ["cc_helper_app/lib/settings/settings_page.dart", "含九模块数据、密钥与临时态"],
  ["cc_helper_app/lib/storage/envelope.dart", "备份 19 键 → **20 键**"],
  ["cc_helper_app/lib/storage/storage_service.dart", "20 键 → **21 键**"],
  ["cc_helper_app/lib/storage/storage_service.dart", "21 键备份"],
  ["cc_helper_app/test/agent/agent_loop_test.dart", "设计见 docs/android/requirements/ledger/p1-3-budget-subscription.md"],
  ["cc_helper_app/test/storage/clear_journal_test.dart", "不含密钥）'"],
];
// [路径, 文本]：被改掉的旧文本——暂存内容里必须一处都不剩。
const staleTexts: Array<[string, string]> = [
  ["cc_helper_app/lib/settings/settings_page.dart", "不属于八模块"],
  ["cc_helper_app/lib/settings/settings_page.dart", "含八模块数据"],
  ["cc_helper_app/lib/storage/envelope.dart", "备份 = **16 键**（15 键 + sleep）"],
  ["cc_helper_app/lib/storage/storage_service.dart", "15 键 → **16 键**"],
  ["cc_helper_app/lib/storage/storage_service.dart", "16 键备份"],
  ["cc_helper_app/test/storage/clear_journal_test.dart", "不含密钥 · 不含对话）"],
];
const countHits = async (inIndex: boolean, path: string, text: string): Promise<number> => {
  const hit = await runGit(
    inIndex ? ["grep", "--cached", "-n", "-F", "-e", text, "--", path] : ["grep", "-n", "-F", "-e", text, "--", path],
  );
  // 退出码 0 = 有命中，1 = 没有；别的（含 -1 没跑起来）记成 -1，下面会当成对不上报出来。
  return hit.exitCode === 0 || hit.exitCode === 1
    ? hit.stdout.split(/\r\n|\r|\n/).filter((one) => one.trim() !== "").length
    : -1;
};
const unmatched: string[] = [];
for (const [path, text] of fixedTexts) {
  const inIndex = await countHits(true, path, text);
  const inTree = await countHits(false, path, text);
  if (inIndex < 1 || inIndex !== inTree) unmatched.push(`「${text}」（${path}）：暂存内容命中 ${inIndex} 处，工作区 ${inTree} 处`);
}
for (const [path, text] of staleTexts) {
  const inIndex = await countHits(true, path, text);
  if (inIndex !== 0) unmatched.push(`旧文本「${text}」（${path}）：暂存内容里还有 ${inIndex} 处`);
}
if (unmatched.length > 0) {
  return await hole<ReviewRemedy>(
    "意见没关且暂存后仍对不上怎么办",
    [
      `批次 ${batch.id}：合并复核剩下的 ${open.length} 条意见没关。主会话放行前已把修订员的修复暂存（git add 退出码 0），但逐条核对有 ${unmatched.length} 项对不上：`,
      ...unmatched.map((one) => `- ${one}`),
      ...findingLines(open),
      "",
      "请转告用户后按其决定返回：accept / skip / stop。",
    ].join("\n"),
  );
}
// 都对上了：剩下的意见是暂存区没刷新造成的，不是没修好。open 与 reviewDeadlock 里的 left 是同一个数组，
// 清空之后 acceptOpen 不会把它记成「未关闭」——那是留给真的没修好的意见的。
const leftIds = open.map((one) => one.id).join("、");
trail(batch).push(
  "## 主会话核实：剩下的意见是暂存区没刷新",
  `- 确认员报的 ${open.length} 条（${leftIds}）说的现象属实：修复只在工作区。原因是仓库里残留了一个空的 .git/index.lock（2026-12-12 12:54:16 一个在沙盒里跑的 git 进程建的，回滚时删除被沙盒拒绝），此后流程每一次 git add 都是退出码 128，而三处 stageAll() 的调用点不看返回值。`,
  `- 主会话把残留的锁文件挪走后重新暂存（git add 退出码 0），逐条核对：${fixedTexts.length} 处修好的文本在暂存内容里的命中数与工作区一致，${staleTexts.length} 处被改掉的旧文本在暂存内容里都不剩。`,
  "- 处置：不作为「未关闭」记入总账，继续走门禁。这是主会话的决定（已当场转告用户，没等到答复），不是用户的决定。",
  "",
);
log(`${batch.id} 主会话放行前已把修订员的修复暂存好，并逐条核对都在暂存内容里。`);
open.length = 0;
return {
  action: "accept",
  note: "主会话的决定（已转告用户，未等答复）：没有意见被实际接受，也没有意见被留下不关。剩下的意见说的是修复没进暂存区——原因是残留的 .git/index.lock 让流程的 git add 连续失败；主会话挪走锁文件、重新暂存并逐条核对修好的文本都在暂存内容里之后放行，所以清空未关闭清单，不作为「经用户同意暂时不关闭」记入总账。",
};
