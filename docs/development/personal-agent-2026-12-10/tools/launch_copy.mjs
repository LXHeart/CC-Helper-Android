// launch_copy.mjs —— 启动副本：装配好的单批脚本，加上写死的批次号。
//
// 每个批次一个工作流。装配到 workflows/ 的三份脚本按批次类型共用，启动时靠启动参数 args.batch 指定要做哪一批；
// 真正交给 CreateWorkflow 的是一份「启动副本」：同一份脚本，批次号写在里面（const LAUNCH_BATCH = "PA-0D-gap"）。
// 修订（AmendWorkflow）新开的运行不带启动参数（运行库里 args_json 是 NULL）。副本里没有这个兜底，修订出来的运行就停在
// 「没有叫「」的批次」——2026-12-12 PA-0D 的接手修订就是这样停在开工盘点的。
// 这里只管「往哪一行填、填成什么」；生成启动副本的入口是 build_batch_workflows.mjs --launch，空跑剧本也用这里的函数。

/** 入口部件（entry.part.ts）里留着的那一行：装配到 workflows/ 的脚本里它是空串。 */
export const LAUNCH_ANCHOR = 'const LAUNCH_BATCH = "";';

/** 把批次号填进装配好的脚本。那一行必须恰好出现一次：入口部件改了写法就来改这里，不许悄悄填不上。 */
export function fillLaunchBatch(text, batchId, label = "启动副本") {
  if (!/^PA-[0-9A-Za-z-]+$/.test(batchId)) throw new Error(`${label}：批次号的样子不对：${batchId}`);
  const count = text.split(LAUNCH_ANCHOR).length - 1;
  if (count !== 1) throw new Error(`${label}：兜底的那一行出现了 ${count} 次（应恰好 1 次）：${LAUNCH_ANCHOR}`);
  return text.replace(LAUNCH_ANCHOR, () => `const LAUNCH_BATCH = ${JSON.stringify(batchId)};`);
}

/** 启动副本的文件名。副本放在仓库的 .zcode/workflow-drafts/ 下，这一目录不进版本库。 */
export function launchFileName(batchId, kindName) {
  return `个人代理-${batchId}-${kindName}.dwf.ts`;
}
