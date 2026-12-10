#!/usr/bin/env node
// 合并审计（只读）：合并进行中或冲突已暂存时，逐文件核对「两边都要」有没有做到。
//
// 做法：
//   base = git merge-base HEAD <branch>
//   对每个「分支相对 base 改过的文件」：取分支新增的行，看这些行还在不在暂存结果里；
//   对其中「main 相对 base 也改过的文件」：再取 main 新增的行，同样核对。
//   找不到的行列出来交给人判断——解冲突时改掉的数字、合并后的 import 会正常出现在这里，
//   但「整段 main 侧的新键 / 新槽 / 新工具没了」也会出现在这里，后者正是要抓的。
//   另外数暂存结果里残留的冲突标记，以及分支新增却在暂存区里找不到的文件。
//
// 用法：node docs/development/personal-agent-2026-12-10/tools/merge_audit.mjs --branch <ref> [--base <sha>]
//   输出：单行 JSON。退出码 0 = 没有硬伤（丢失嫌疑仍可能列出，需评审员判断）；
//   2 = 有硬伤（残留冲突标记 / 未合并条目 / 分支新增的文件没进暂存区 / 单文件实质行丢失达到阈值）；
//   1 = git 命令失败或参数不对。
//   在工作区根目录运行；不改任何文件、不动暂存区。
import { spawnSync } from "node:child_process";

function flagValue(name) {
  const index = process.argv.indexOf(name);
  return index >= 0 ? process.argv[index + 1] : undefined;
}
const branch = flagValue("--branch");
if (branch === undefined) {
  console.log(JSON.stringify({ ok: false, error: "用法：merge_audit.mjs --branch <ref> [--base <sha>]" }));
  process.exit(1);
}

/** 短行与纯括号行在哪个文件里都找得到，核对它们没有意义。 */
const SUBSTANTIVE_MIN_LENGTH = 8;
/** 单文件实质行丢失达到这个数，就算硬伤。 */
const SUBSTANTIVE_MISSING_LIMIT = 10;
const SAMPLE_LIMIT = 6;

// 仓库里有中文文件名：关掉路径转义。否则 git 列出来的是带八进制转义的假路径，
// git show :<路径> 必然失败，分支新增的文件会被误判成「不在暂存区」。
function git(args) {
  const result = spawnSync("git", ["-c", "core.quotepath=false", ...args], { encoding: "utf8", maxBuffer: 256 * 1024 * 1024 });
  if (result.error !== undefined) throw result.error;
  return { code: result.status ?? -1, out: result.stdout ?? "", err: result.stderr ?? "" };
}
function linesOf(text) {
  return text.split(/\r\n|\r|\n/);
}
function addedLinesOf(diffText) {
  return linesOf(diffText)
    .filter((line) => line.startsWith("+") && !line.startsWith("+++"))
    .map((line) => line.slice(1));
}
function trimmedSet(text) {
  return new Set(linesOf(text).map((line) => line.trim()));
}
function missingOf(added, haystack) {
  const missing = [];
  for (const line of added) {
    const trimmed = line.trim();
    if (trimmed === "" || haystack.has(trimmed)) continue;
    missing.push(trimmed);
  }
  return missing;
}
function substantive(lines) {
  return lines.filter((line) => line.length >= SUBSTANTIVE_MIN_LENGTH && !/^[{}()[\],;]*$/.test(line));
}

try {
  const base = flagValue("--base") ?? git(["merge-base", "HEAD", branch]).out.trim();
  if (base === "") {
    console.log(JSON.stringify({ ok: false, error: `算不出 merge-base（HEAD 与 ${branch} 没有共同祖先？）` }));
    process.exit(1);
  }
  const branchFiles = linesOf(git(["diff", "--name-only", base, branch]).out).filter((line) => line !== "");
  const mainFiles = new Set(linesOf(git(["diff", "--name-only", base, "HEAD"]).out).filter((line) => line !== ""));
  const files = [];
  let unmerged = 0;
  let missingFiles = 0;
  let conflictMarkers = 0;

  for (const file of branchFiles) {
    const status = git(["diff", "--name-status", base, branch, "--", file]).out.trim().split(/\s+/)[0] ?? "";
    // 未合并条目用 ls-files -u 判定（有 1/2/3 阶段就会列出来），比看 show 的报错文案可靠。
    const isUnmerged = git(["ls-files", "-u", "--", file]).out.trim() !== "";
    const staged = git(["show", `:${file}`]);
    const entry = {
      file,
      branchStatus: status,
      branchAdded: 0,
      branchMissingSubstantive: 0,
      mainAdded: 0,
      mainMissingSubstantive: 0,
      unmerged: false,
      absent: false,
      conflictMarkers: 0,
      samples: [],
    };
    const branchAdded = addedLinesOf(git(["diff", base, branch, "--", file]).out);
    entry.branchAdded = branchAdded.length;

    if (staged.code !== 0) {
      if (isUnmerged) {
        entry.unmerged = true;
        unmerged += 1;
      } else if (!status.startsWith("D")) {
        entry.absent = true;
        missingFiles += 1;
      }
      files.push(entry);
      continue;
    }
    const content = staged.out;
    const binary = content.includes("\0");
    if (!binary) {
      const haystack = trimmedSet(content);
      const branchMissing = substantive(missingOf(branchAdded, haystack));
      entry.branchMissingSubstantive = branchMissing.length;
      entry.samples.push(...branchMissing.slice(0, SAMPLE_LIMIT).map((line) => `分支新增行不在暂存结果里：${line.slice(0, 200)}`));
      if (mainFiles.has(file)) {
        const mainAdded = addedLinesOf(git(["diff", base, "HEAD", "--", file]).out);
        entry.mainAdded = mainAdded.length;
        const mainMissing = substantive(missingOf(mainAdded, haystack));
        entry.mainMissingSubstantive = mainMissing.length;
        entry.samples.push(...mainMissing.slice(0, SAMPLE_LIMIT).map((line) => `main 新增行不在暂存结果里：${line.slice(0, 200)}`));
      }
      const markers = linesOf(content).filter((line) => /^(?:<{7}|>{7})(?: |$)/.test(line)).length;
      entry.conflictMarkers = markers;
      conflictMarkers += markers;
    }
    files.push(entry);
  }

  const worstMissing = files.reduce((worst, f) => Math.max(worst, f.branchMissingSubstantive, f.mainMissingSubstantive), 0);
  const hardFailure =
    unmerged > 0 || missingFiles > 0 || conflictMarkers > 0 || worstMissing >= SUBSTANTIVE_MISSING_LIMIT;
  const suspicious = files.filter(
    (f) => f.branchMissingSubstantive > 0 || f.mainMissingSubstantive > 0 || f.unmerged || f.absent || f.conflictMarkers > 0,
  );
  console.log(
    JSON.stringify({
      ok: !hardFailure,
      base,
      branch,
      totals: {
        branchFiles: branchFiles.length,
        overlapFiles: branchFiles.filter((f) => mainFiles.has(f)).length,
        unmerged,
        missingFiles,
        conflictMarkers,
        worstSubstantiveMissing: worstMissing,
      },
      suspicious,
      // 逐文件计数总是输出（不含样本），让评审员看得到分支改了哪些文件、哪些与 main 重叠。
      files: files.map((f) => ({
        file: f.file,
        branchStatus: f.branchStatus,
        branchAdded: f.branchAdded,
        branchMissingSubstantive: f.branchMissingSubstantive,
        mainAdded: f.mainAdded,
        mainMissingSubstantive: f.mainMissingSubstantive,
        unmerged: f.unmerged,
        absent: f.absent,
        conflictMarkers: f.conflictMarkers,
      })),
    }),
  );
  process.exit(hardFailure ? 2 : 0);
} catch (error) {
  console.log(JSON.stringify({ ok: false, error: `审计没跑完：${String(error).slice(0, 400)}` }));
  process.exit(1);
}
