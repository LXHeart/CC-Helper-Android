#!/usr/bin/env node
// 三件只读工具的自测总入口：口径计数器、合并审计、提交前守卫。只写系统临时目录；退出码 0 = 全部通过。
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";

const here = dirname(fileURLToPath(import.meta.url));
const suites = ["census.selftest.mjs", "merge_audit.selftest.mjs", "precommit_guard.selftest.mjs"];
let failed = 0;
for (const suite of suites) {
  console.log(`── ${suite} ──`);
  const result = spawnSync("node", [join(here, suite)], { stdio: "inherit" });
  if (result.status !== 0) failed += 1;
}
console.log(failed === 0 ? "三件工具自测全部通过" : `有 ${failed} 个套件没过`);
process.exit(failed === 0 ? 0 : 1);
