#!/usr/bin/env node
// precommit_guard.mjs 的自测：在系统临时目录里搭一个小仓库，逐条规则造样本，核对「该拦的拦、该放的放」。
// 不碰当前仓库；退出码 0 = 全部通过。
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";

const here = dirname(fileURLToPath(import.meta.url));
const guard = join(here, "precommit_guard.mjs");

function gitIn(dir, args) {
  const result = spawnSync("git", args, { cwd: dir, encoding: "utf8" });
  if (result.status !== 0) throw new Error(`git ${args.join(" ")} 失败：${result.stderr}`);
  return result.stdout;
}
function put(dir, rel, content) {
  mkdirSync(dirname(join(dir, rel)), { recursive: true });
  writeFileSync(join(dir, rel), content);
  gitIn(dir, ["add", "--", rel]);
}
function run(dir, args = []) {
  const result = spawnSync("node", [guard, ...args], { cwd: dir, encoding: "utf8" });
  const lines = result.stdout.trim().split("\n");
  return { code: result.status, json: JSON.parse(lines[lines.length - 1] ?? "{}"), raw: result.stdout };
}
function rulesOf(json) {
  return [...new Set(json.violations.map((v) => `${v.rule}:${v.path}`))].sort();
}

let failed = 0;
function check(name, condition, detail = "") {
  console.log(`${condition ? "PASS" : "FAIL"}  ${name}${condition ? "" : `  ${detail}`}`);
  if (!condition) failed += 1;
}

const dir = mkdtempSync(join(tmpdir(), "pa-guard-"));
try {
  gitIn(dir, ["init", "-q", "-b", "main"]);
  put(dir, "README.md", "# demo\n");
  put(dir, "cc_helper_app/lib/base.dart", "const base = 1;\n");
  gitIn(dir, ["-c", "user.name=selftest", "-c", "user.email=selftest@example.invalid", "commit", "-q", "-m", "base"]);

  const clean = run(dir);
  check("空暂存区：通过，退出码 0", clean.code === 0 && clean.json.ok === true && clean.json.staged === 0);

  put(dir, "cc_helper_app/lib/feature.dart", "const feature = '正常代码';\n");
  // 样本在运行时拼接：自测文件里不出现原样的手机号 / 密钥，否则这个文件本身就过不了守卫。
  const samplePhone = ["138", "0000", "0000"].join("");
  put(dir, "docs/development/notes.md", `# 记录\n\n示例客服号 ${samplePhone}。\n`);
  const normal = run(dir);
  check(
    "正常代码与文档：通过，退出码 0",
    normal.code === 0 && normal.json.staged === 2 && normal.json.scannedTextFiles === 2,
    JSON.stringify(normal.json),
  );
  check("手机号样式只提醒不拒绝，且样本打码", normal.json.warnings.length === 1 && normal.json.warnings[0].label === "手机号样式" && !normal.raw.includes(samplePhone), normal.raw);
  gitIn(dir, ["reset", "-q"]);

  // 超过 2MB 的文本文件扫不了新增行：只提醒（label 说明是哪种提醒），不拒绝。
  put(dir, "docs/development/big.json", `{"pad":"${"x".repeat(2 * 1024 * 1024 + 16)}"}\n`);
  const big = run(dir);
  check(
    "超过 2MB 的文本文件：提醒新增行没被扫描，不拒绝",
    big.code === 0 && big.json.warnings.length === 1 && big.json.warnings[0].rule === "未扫描" && big.json.warnings[0].label === "新增行没被扫描",
    JSON.stringify(big.json),
  );
  gitIn(dir, ["reset", "-q"]);

  put(dir, "miniprogram/page.js", "App({});\n");
  const scope = run(dir);
  check("范围外的文件被拒（R1）", scope.code === 2 && rulesOf(scope.json).includes("R1:miniprogram/page.js"));
  gitIn(dir, ["reset", "-q"]);

  put(dir, "MiniMax-key.md", "key\n");
  put(dir, "docs/release.keystore", "binary");
  put(dir, "cc_helper_app/app-release.apk", "binary");
  const sensitive = run(dir);
  check(
    "密钥文件、密钥库、安装包被拒",
    sensitive.code === 2 &&
      rulesOf(sensitive.json).includes("R1:MiniMax-key.md") &&
      rulesOf(sensitive.json).includes("R2:docs/release.keystore") &&
      rulesOf(sensitive.json).includes("R2:cc_helper_app/app-release.apk"),
    JSON.stringify(rulesOf(sensitive.json)),
  );
  gitIn(dir, ["reset", "-q"]);

  put(dir, "cc_helper_app/test/walkthrough.png", "binary");
  put(dir, "docs/development/dumpsys.txt", "log");
  put(dir, "docs/design/prototypes/screen.png", "binary");
  const evidence = run(dir);
  check(
    "截图与取证被拒（R3），原型目录下的图片放行",
    evidence.code === 2 &&
      rulesOf(evidence.json).includes("R3:cc_helper_app/test/walkthrough.png") &&
      rulesOf(evidence.json).includes("R3:docs/development/dumpsys.txt") &&
      !rulesOf(evidence.json).some((r) => r.endsWith("docs/design/prototypes/screen.png")),
    JSON.stringify(rulesOf(evidence.json)),
  );
  gitIn(dir, ["reset", "-q"]);

  put(dir, "cc_helper_app/build/app/outputs/file.json", "{}");
  const build = run(dir);
  check("构建产物被拒（R4）", build.code === 2 && rulesOf(build.json).includes("R4:cc_helper_app/build/app/outputs/file.json"));
  gitIn(dir, ["reset", "-q"]);

  const secret = ["sk-", "abcdefghijklmnopqrstuvwxyz0123456789"].join("");
  const token = ["eyJ", "abcdefghijklmnop", ".", "abcdefghijklmnop", ".", "qrsTUVwxyz12"].join("");
  put(dir, "cc_helper_app/lib/client.dart", `const key = '${secret}';\nconst token = '${token}';\n`);
  const leaked = run(dir);
  check("新增行里的密钥被拒（R5）且输出里已打码", leaked.code === 2 && !leaked.raw.includes(secret) && rulesOf(leaked.json).includes("R5:cc_helper_app/lib/client.dart"));
  // 路径限定：密钥还暂存在别处（等用户处理），只提交记录目录的那一笔不该被它连累；不带限定时照旧被拒。
  put(dir, "docs/development/personal-agent-2026-12-10/LEDGER.md", "# 总账\n\n- 停下：先看一眼\n");
  const whole = run(dir);
  const limited = run(dir, ["--", "docs/development/personal-agent-2026-12-10"]);
  check(
    "带路径限定时只看这些路径：别处暂存着密钥，记录目录的这一笔照常通过；不带限定照旧被拒",
    whole.code === 2 && limited.code === 0 && limited.json.ok === true && limited.json.staged === 1 && limited.json.scannedTextFiles === 1,
    JSON.stringify([rulesOf(whole.json), limited.json]),
  );
  const limitedToo = run(dir, ["--", "docs/development/personal-agent-2026-12-10", "cc_helper_app/lib/client.dart"]);
  check("路径限定里有那个带密钥的文件时照旧被拒", limitedToo.code === 2 && rulesOf(limitedToo.json).includes("R5:cc_helper_app/lib/client.dart"));
  gitIn(dir, ["reset", "-q"]);

  put(dir, "cc_helper_app/lib/merged.dart", "const a = 1;\n<<<<<<< HEAD\nconst b = 2;\n>>>>>>> feature\n");
  const marker = run(dir);
  check("新增行里的冲突标记被拒（R6）", marker.code === 2 && rulesOf(marker.json).includes("R6:cc_helper_app/lib/merged.dart"));
  gitIn(dir, ["reset", "-q"]);

  for (let index = 0; index < 31; index += 1) {
    mkdirSync(dirname(join(dir, `cc_helper_app/tool/del${index}.txt`)), { recursive: true });
    put(dir, `cc_helper_app/tool/del${index}.txt`, "x");
  }
  gitIn(dir, ["-c", "user.name=selftest", "-c", "user.email=selftest@example.invalid", "commit", "-q", "-m", "many"]);
  for (let index = 0; index < 31; index += 1) gitIn(dir, ["rm", "-q", "--", `cc_helper_app/tool/del${index}.txt`]);
  const mass = run(dir);
  check("一次删除 31 个文件被拒（R7）", mass.code === 2 && rulesOf(mass.json).includes("R7:*"), JSON.stringify(mass.json.violations));
  gitIn(dir, ["reset", "-q", "--hard"]);
} finally {
  rmSync(dir, { recursive: true, force: true });
}

const outside = spawnSync("node", [guard], { cwd: tmpdir(), encoding: "utf8" });
check("不在 git 仓库里时退出码 1 并说明原因", outside.status === 1 && JSON.parse(outside.stdout.trim()).ok === false, outside.stdout);
console.log(failed === 0 ? "自测全部通过" : `有 ${failed} 条断言不成立`);
process.exit(failed === 0 ? 0 : 1);
