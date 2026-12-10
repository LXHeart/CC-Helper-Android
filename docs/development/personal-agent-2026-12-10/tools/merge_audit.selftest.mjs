#!/usr/bin/env node
// merge_audit.mjs 的自测：在系统临时目录里搭一个小仓库，造一次真合并，核对三种结局报得不一样。
// 不碰当前仓库；退出码 0 = 全部通过。
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";

const here = dirname(fileURLToPath(import.meta.url));
const audit = join(here, "merge_audit.mjs");

function gitIn(dir, args) {
  const result = spawnSync("git", args, { cwd: dir, encoding: "utf8" });
  if (result.status !== 0) throw new Error(`git ${args.join(" ")} 失败：${result.stderr}`);
  return result.stdout;
}
function commitAll(dir, message) {
  gitIn(dir, ["add", "-A"]);
  gitIn(dir, ["-c", "user.name=selftest", "-c", "user.email=selftest@example.invalid", "commit", "-m", message]);
}
function auditIn(dir) {
  const result = spawnSync("node", [audit, "--branch", "feature"], { cwd: dir, encoding: "utf8" });
  const lines = result.stdout.trim().split("\n");
  return { code: result.status, json: JSON.parse(lines[lines.length - 1] ?? "{}") };
}

let failed = 0;
function check(name, condition, detail = "") {
  console.log(`${condition ? "PASS" : "FAIL"}  ${name}${condition ? "" : `  ${detail}`}`);
  if (!condition) failed += 1;
}

const dir = mkdtempSync(join(tmpdir(), "pa-merge-audit-"));
try {
  gitIn(dir, ["init", "-q", "-b", "main"]);
  writeFileSync(join(dir, "registry.dart"), "const tools = <String>[\n  'todo.add',\n];\n");
  writeFileSync(join(dir, "storage.dart"), "const slots = <String>[\n  'main',\n  'prefs',\n];\n");
  writeFileSync(join(dir, "only_branch.txt"), "base\n");
  commitAll(dir, "base");
  gitIn(dir, ["switch", "-q", "-c", "feature"]);
  // 分支：把 registry.dart 的第 2 行换成自己的工具，改 only_branch.txt，新增 branch_new.dart
  writeFileSync(join(dir, "registry.dart"), "const tools = <String>[\n  'ledger.budget.set',\n];\n");
  writeFileSync(join(dir, "only_branch.txt"), "branch changed this line entirely\n");
  writeFileSync(join(dir, "branch_new.dart"), "class BranchNew {\n  final String ledgerBudgetKey = 'shelf-life-manager-v1_ledger_budget';\n}\n");
  commitAll(dir, "feature work");
  gitIn(dir, ["switch", "-q", "main"]);
  // main：把 registry.dart 的同一行换成自己的新增 => 真冲突；storage.dart 新增一个槽
  writeFileSync(join(dir, "registry.dart"), "const tools = <String>[\n  'sleep.log',\n];\n");
  writeFileSync(join(dir, "storage.dart"), "const slots = <String>[\n  'main',\n  'prefs',\n  'sleep',\n];\n");
  commitAll(dir, "main moved on");
  const merge = spawnSync("git", ["merge", "--no-ff", "--no-commit", "feature"], { cwd: dir, encoding: "utf8" });

  check("夹具：合并产生冲突（退出码 1）", merge.status === 1, String(merge.status));

  const during = auditIn(dir);
  check(
    "冲突未解时报硬伤（未合并条目），退出码 2",
    during.code === 2 && during.json.totals.unmerged >= 1,
    `退出码 ${during.code}，${JSON.stringify(during.json.totals)}`,
  );
  check(
    "冲突未解时也列得出分支新增的文件（已在暂存区，不算丢失）",
    Array.isArray(during.json.files) &&
      during.json.files.some((f) => f.file === "branch_new.dart" && f.absent === false && f.branchStatus === "A"),
    JSON.stringify(during.json.files),
  );

  // 结局 A：正确解决——两边都要
  writeFileSync(
    join(dir, "registry.dart"),
    "const tools = <String>[\n  'ledger.budget.set',\n  'sleep.log',\n];\n",
  );
  gitIn(dir, ["add", "registry.dart"]);
  const good = auditIn(dir);
  check("两边都保留时没有硬伤，退出码 0", good.code === 0 && good.json.ok === true, `退出码 ${good.code}`);
  check(
    "两边都保留时没有丢失嫌疑",
    good.json.suspicious.every(
      (f) => f.branchMissingSubstantive === 0 && f.mainMissingSubstantive === 0 && f.conflictMarkers === 0 && !f.unmerged,
    ),
    JSON.stringify(good.json.suspicious),
  );
  check(
    "重叠文件被识别出来（registry.dart）",
    good.json.totals.overlapFiles === 1 && good.json.totals.branchFiles === 3,
    JSON.stringify(good.json.totals),
  );

  // 结局 B：错误解决——只保留分支，把 main 新增的 sleep.log 丢了
  writeFileSync(
    join(dir, "registry.dart"),
    "const tools = <String>[\n  'ledger.budget.set',\n];\n",
  );
  gitIn(dir, ["add", "registry.dart"]);
  const loss = auditIn(dir);
  const registry = loss.json.suspicious.find((f) => f.file === "registry.dart");
  check(
    "丢了 main 的新增行时，把 main 侧丢失列出来",
    registry !== undefined && registry.mainMissingSubstantive >= 1 && registry.samples.some((s) => s.includes("sleep.log")),
    JSON.stringify(loss.json.suspicious),
  );

  // 结局 C：错误解决——留下冲突标记
  writeFileSync(
    join(dir, "registry.dart"),
    "const tools = <String>[\n<<<<<<< HEAD\n  'todo.add',\n=======\n  'ledger.budget.set',\n>>>>>>> feature\n];\n",
  );
  gitIn(dir, ["add", "registry.dart"]);
  const markers = auditIn(dir);
  check(
    "残留冲突标记时报硬伤，退出码 2",
    markers.code === 2 && markers.json.totals.conflictMarkers >= 2,
    `退出码 ${markers.code}，${JSON.stringify(markers.json.totals)}`,
  );
  check(
    "用 --base 指定基线也能跑",
    (() => {
      const result = spawnSync("node", [audit, "--branch", "feature", "--base", "main"], { cwd: dir, encoding: "utf8" });
      return result.status === 2;
    })(),
  );
} finally {
  rmSync(dir, { recursive: true, force: true });
}

const noArg = spawnSync("node", [audit], { encoding: "utf8" });
check("不带 --branch 时给出用法并退出码 1", noArg.status === 1 && JSON.parse(noArg.stdout.trim()).ok === false);
console.log(failed === 0 ? "自测全部通过" : `有 ${failed} 条断言不成立`);
process.exit(failed === 0 ? 0 : 1);
