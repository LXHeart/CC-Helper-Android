#!/usr/bin/env node
// 空跑用的假 npm：只认工作流脚本会调的四个脚本（静态检查 / 定向测试 / 完整检查 / 发行包构建）。
// 通过还是失败由剧本状态文件（DRYRUN_STATE）决定；每次调用记进事件表；可挂一次性钩子，
// 例如「这一刻别的会话往远端 main 推了东西」。不认的参数一律退出码 99，不悄悄放行。
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const STAGES = { "analyze:android": "analyze", "test:android": "test", check: "check", "build:android:release": "build" };
const statePath = process.env.DRYRUN_STATE;
if (statePath === undefined) {
  console.error("dryrun npm: 缺 DRYRUN_STATE");
  process.exit(99);
}
const args = process.argv.slice(2);
if (args[0] !== "run" || !Object.hasOwn(STAGES, args[1] ?? "")) {
  console.error(`dryrun npm: 未预期的调用 ${JSON.stringify(args)}`);
  process.exit(99);
}
const stage = STAGES[args[1]];
const rest = args.slice(2);
const state = JSON.parse(readFileSync(statePath, "utf8"));
state.events.push({ stage, args: rest });
const remaining = state.fail[stage] ?? 0;
const passed = remaining <= 0;
if (!passed) state.fail[stage] = remaining - 1;
const fired = [];
for (const hook of state.hooks) {
  if (hook.done === true || hook.stage !== stage) continue;
  hook.seen = (hook.seen ?? 0) + 1;
  if (hook.seen >= hook.after) {
    hook.done = true;
    fired.push(hook.action);
  }
}
writeFileSync(statePath, JSON.stringify(state));
if (fired.length > 0) {
  const { runHook } = await import(join(dirname(fileURLToPath(import.meta.url)), "..", "actions.mjs"));
  for (const action of fired) await runHook(state, action);
}

const passedOutput = {
  analyze: "No issues found! (ran in 2.3s)\n",
  test: `00:03 +${120 + rest.length}: All tests passed!\n`,
  check: "No issues found! (ran in 2.3s)\n00:41 +2698: All tests passed!\n",
  build: "✓ Built build/app/outputs/flutter-apk/app-release.apk (38.2MB)\n",
};
function failedOutput() {
  if (stage === "analyze") {
    return [
      "Analyzing cc_helper_app...",
      "",
      "   info • Unused import: 'dart:async' • lib/dry_bad.dart:1:8 • unused_import",
      "  error • Undefined name 'dryrunBroken' • lib/dry_bad.dart:9:3 • undefined_identifier",
      "",
      "2 issues found.",
      "",
    ].join("\n");
  }
  if (stage === "build") {
    return [
      "> cd cc_helper_app && flutter build apk --release",
      "Running Gradle task 'assembleRelease'...",
      "FAILURE: Build failed with an exception.",
      "",
      "* Where:",
      "Build file '/dryrun/android/app/build.gradle' line: 42",
      "* What went wrong:",
      "Execution failed for task ':app:processReleaseResources'.",
      "> Android resource linking failed",
      "BUILD FAILED in 21s",
      "",
    ].join("\n");
  }
  // 版式照 flutter test 的紧凑报告：失败用例行、断言行，再是框架的异常块，最后一行汇总。
  const rule = "═".repeat(110);
  const summary = stage === "check" ? "00:41 +2697 -1: Some tests failed." : `00:05 +${120 + rest.length} -1: Some tests failed.`;
  const lines = [
    `00:04 +${120 + rest.length} -1: 干跑桩用例会失败 [E]`,
    "  Expected: 1",
    "    Actual: 2",
    "  package:matcher  expect",
    "  test/dry_test.dart 12:5  main.<anonymous closure>",
    "",
    `═══╡ EXCEPTION CAUGHT BY FLUTTER TEST FRAMEWORK ╞${rule}`,
    "The following TestFailure was thrown running a test:",
    "Expected: 1",
    "  Actual: 2",
    "When the exception was thrown, this was the stack:",
    "#0      expect (package:matcher/expect.dart:138:31)",
    "#1      main.<anonymous closure> (test/dry_test.dart:12:5)",
    "<asynchronous suspension>",
    "(elided one frame from package:stack_trace)",
    "",
    "The test description was: 干跑桩用例会失败",
    rule,
    summary,
  ];
  if (stage === "check") lines.push("npm ERR! Lifecycle script `check` failed with error:", "npm ERR! Error: command failed");
  return `${lines.join("\n")}\n`;
}
process.stdout.write(passed ? passedOutput[stage] : failedOutput());
process.exit(passed ? 0 : 1);
