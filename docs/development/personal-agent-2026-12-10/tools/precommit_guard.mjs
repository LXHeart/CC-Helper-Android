#!/usr/bin/env node
// 提交前守卫（只读）：只看暂存区，决定「这一笔提交能不能提」。
//
// 背景：GitHub 仓库是公开的。密钥文件、真机截图与取证、构建产物一旦推上去，删了也可能被缓存或索引。
// 所以凡是工作流自动做的提交，提交前先过这里；命中硬规则退出码 2，调用方必须先处理再提交。
//
// 用法：node docs/development/personal-agent-2026-12-10/tools/precommit_guard.mjs [-- <路径限定…>]
//   在工作区根目录运行；不改任何文件、不动暂存区。
//   只提交一部分路径的调用方（只含记录目录的那几笔）把同样的路径限定写在 -- 后面（git 的 pathspec 写法）：
//   守卫只看这些路径上的暂存改动。别的路径上暂存着什么与那一笔提交无关——例如此前刚被守卫拦下、
//   留在暂存区里等用户处理的文件，不该连累记着「这一批为什么停下」的总账提交不了。
// 硬规则（命中即拒绝）：
//   R1 范围：只允许 cc_helper_app/、docs/、README.md、package.json、package-lock.json
//   R2 敏感文件名：MiniMax-key.md、密钥库与密钥文件（.jks/.keystore/.p12/.pem/.key）、key.properties、local.properties、.env*、安装包（.apk/.aab/.ipa）
//   R3 截图与取证：图片、音视频、*.log、*.trace，以及路径含 .walkthrough / .e2e / dumpsys / logcat / bugreport
//      （docs/design/prototypes/ 下的图片除外）
//   R4 构建产物：build/、.dart_tool/、node_modules/、.idea/ 之下的文件
//   R5 新增行里的密钥特征：sk-…、JWT 三段、PRIVATE KEY、ghp_/github_pat_、xox?-、AKIA…
//   R6 新增行里带冲突标记
//   R7 一笔提交删除超过 30 个文件（多半是误删）
// 只提醒不拒绝（退出码仍为 0，warnings 列在输出里）：新增行里的手机号 / 身份证号样式；
//   以及超过 2MB 或读不出大小、因此新增行没被扫描的文件。每条提醒带 label（是什么提醒）与打码后的样本 detail。
// 退出码：0 = 通过；2 = 拒绝；1 = git 失败。输出：单行 JSON。
import { spawnSync } from "node:child_process";

const ALLOWED_PREFIXES = ["cc_helper_app/", "docs/"];
const ALLOWED_FILES = ["README.md", "package.json", "package-lock.json"];
const SENSITIVE_NAME =
  /(^|\/)MiniMax-key\.md$|\.(?:jks|keystore|p12|pem|key|apk|aab|ipa)$|(^|\/)(?:key\.properties|local\.properties|\.env(?:\..*)?)$/i;
const EVIDENCE_NAME = /\.(?:png|jpe?g|gif|webp|bmp|mp4|mov|webm|log|trace)$/i;
const EVIDENCE_PATH = /\.walkthrough|\/\.e2e\/|dumpsys|logcat|bugreport/i;
const EVIDENCE_EXCEPTION = /^docs\/design\/prototypes\//;
const BUILD_PATH = /(^|\/)(?:build|\.dart_tool|node_modules|\.idea)\//;
const TEXT_EXTENSIONS = new Set([
  ".dart", ".md", ".json", ".yaml", ".yml", ".xml", ".kt", ".kts", ".java", ".gradle", ".properties",
  ".ts", ".js", ".mjs", ".cjs", ".txt", ".arb", ".plist", ".swift", ".html", ".css", ".sql", ".toml", ".gitignore",
]);
const SECRET_PATTERNS = [
  ["sk- 开头的密钥", /\bsk-[A-Za-z0-9_-]{32,}/],
  ["JWT / 三段式令牌", /\beyJ[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{8,}/],
  ["私钥", /-----BEGIN (?:RSA |EC |DSA |OPENSSH |PGP )?PRIVATE KEY(?: BLOCK)?-----/],
  ["GitHub 令牌", /\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{36,}\b|\bgithub_pat_[A-Za-z0-9_]{40,}\b/],
  ["Slack 令牌", /\bxox[abprs]-[A-Za-z0-9-]{20,}\b/],
  ["AWS Access Key", /\b(?:AKIA|ASIA)[0-9A-Z]{16}\b/],
];
const WARNING_PATTERNS = [
  ["手机号样式", /(?<!\d)1[3-9]\d{9}(?!\d)/],
  ["身份证号样式", /(?<!\d)[1-9]\d{5}(?:18|19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\d{3}[\dXx](?!\d)/],
];
const MAX_TEXT_BYTES = 2 * 1024 * 1024;
const MAX_DELETIONS = 30;
const MAX_LINE_SAMPLE = 160;

function git(args, encoding = "utf8") {
  const result = spawnSync("git", args, { encoding, maxBuffer: 256 * 1024 * 1024 });
  if (result.error !== undefined) throw result.error;
  return { code: result.status ?? -1, out: result.stdout ?? "", err: result.stderr ?? "" };
}
function extensionOf(path) {
  const dot = path.lastIndexOf(".");
  const slash = path.lastIndexOf("/");
  return dot > slash ? path.slice(dot).toLowerCase() : "";
}

try {
  // -- 后面是路径限定：只看这些路径上的暂存改动；不带就是整个暂存区。
  const limitAt = process.argv.indexOf("--");
  const limit = limitAt === -1 ? [] : ["--", ...process.argv.slice(limitAt + 1)];
  const status = git(["diff", "--cached", "--name-status", "-z", "--no-renames", ...limit]);
  if (status.code !== 0) throw new Error(`git diff --cached 失败：${status.err.slice(0, 200)}`);
  const fields = status.out.split("\0").filter((field) => field !== "");
  const entries = [];
  for (let index = 0; index + 1 < fields.length; index += 2) {
    entries.push({ status: fields[index], path: fields[index + 1] });
  }
  const violations = [];
  const warnings = [];
  const reject = (rule, path, detail) => violations.push({ rule, path, detail });
  const warn = (rule, path, detail, label = rule) => {
    if (warnings.length < 40) warnings.push({ rule, label, path, detail });
  };

  for (const entry of entries) {
    const path = entry.path;
    const inScope = ALLOWED_FILES.includes(path) || ALLOWED_PREFIXES.some((prefix) => path.startsWith(prefix));
    if (!inScope) {
      reject("R1", path, "不在本次工作允许提交的范围内（cc_helper_app/、docs/、README.md、package*.json）");
      continue;
    }
    if (SENSITIVE_NAME.test(path)) {
      reject("R2", path, "敏感文件或安装包，不得入库");
      continue;
    }
    if (BUILD_PATH.test(path)) {
      reject("R4", path, "构建产物或工具缓存，不得入库");
      continue;
    }
    if (!EVIDENCE_EXCEPTION.test(path) && (EVIDENCE_NAME.test(path) || EVIDENCE_PATH.test(path))) {
      reject("R3", path, "截图 / 取证 / 日志类文件，公开仓库不得入库");
      continue;
    }
  }

  const deletions = entries.filter((entry) => entry.status === "D").length;
  if (deletions > MAX_DELETIONS) {
    reject("R7", "*", `这一笔删除了 ${deletions} 个文件，超过 ${MAX_DELETIONS} 个，多半是误删`);
  }

  const scanable = entries.filter(
    (entry) =>
      entry.status !== "D" &&
      violations.every((violation) => violation.path !== entry.path) &&
      TEXT_EXTENSIONS.has(extensionOf(entry.path)),
  );
  for (const entry of scanable) {
    const size = git(["cat-file", "-s", `:${entry.path}`]);
    if (size.code !== 0 || Number(size.out.trim()) > MAX_TEXT_BYTES) {
      warn("未扫描", entry.path, "文件超过 2MB 或读不出大小，没有扫描新增行", "新增行没被扫描");
      continue;
    }
    const diff = git(["diff", "--cached", "--unified=0", "--no-color", "--", entry.path]);
    if (diff.code !== 0) continue;
    const added = diff.out
      .split(/\r\n|\r|\n/)
      .filter((line) => line.startsWith("+") && !line.startsWith("+++"))
      .map((line) => line.slice(1));
    for (const line of added) {
      const sample = line.trim().slice(0, MAX_LINE_SAMPLE);
      if (/^(?:<{7}|>{7})(?: |$)/.test(line)) {
        reject("R6", entry.path, `新增行里有冲突标记：${sample}`);
        continue;
      }
      for (const [label, pattern] of SECRET_PATTERNS) {
        if (pattern.test(line)) {
          // 样本里把疑似密钥本身打码，守卫的输出也会进日志。
          reject("R5", entry.path, `新增行疑似含${label}（已打码）：${sample.replace(pattern, "〈已打码〉")}`);
        }
      }
      for (const [label, pattern] of WARNING_PATTERNS) {
        if (pattern.test(line)) warn("提醒", entry.path, `新增行里有${label}，请确认是示例数据：${sample.replace(pattern, "〈已打码〉")}`, label);
      }
    }
  }

  const ok = violations.length === 0;
  console.log(
    JSON.stringify({
      ok,
      staged: entries.length,
      added: entries.filter((entry) => entry.status === "A").length,
      modified: entries.filter((entry) => entry.status === "M").length,
      deletions,
      scannedTextFiles: scanable.length,
      violations,
      warnings,
    }),
  );
  process.exit(ok ? 0 : 2);
} catch (error) {
  console.log(JSON.stringify({ ok: false, error: `守卫没跑完：${String(error).slice(0, 400)}` }));
  process.exit(1);
}
