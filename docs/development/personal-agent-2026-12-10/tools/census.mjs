#!/usr/bin/env node
// 口径计数器（只读、纯文本解析，不改任何文件）。
//
// 用途：设计文档总则「口径重算规则（每次合入必做）」的命令化实现。
//   不照抄任何文档或分支里的旧数字，每次都从当前工作区重新数。
//
// 两路取证，缺一不可：
//   1. 源码侧：直接数源码里的工具 id / 备份键 / 清空槽 / journal 版本 / 枚举值。
//   2. 钉子侧：解析测试里「钉住」这些数字的断言（npm run check 全绿时，钉子 = 运行时真值）。
// 两路不一致 => ok=false，必须先查清再继续（通常是有人改了代码忘了改钉子，或反过来）。
//
// 用法：node docs/development/personal-agent-2026-12-10/tools/census.mjs [--expect <json>] [--app <dir>]
//   输出：单行 JSON。--expect 传 {"tools":[72,73],"backupKeys":[21]} 这样的区间时逐项比对，
//   超出区间退出码为 2；解析不出源码或 --expect 不是合法 JSON 时退出码为 1。
//   路径默认相对本文件定位（与当前工作目录无关）；--app 可改指别的应用目录，仅供自测使用。
//
// 工具数的数法：逐个 *_tools.dart 取形如 id: '域.名' 的字面量，按「第一个点之前的命名空间」分组，
//   只数该文件里占多数的那个命名空间。这样工具 id 的前缀与文件名不一致时也数得对
//   （例如 ledger_budget_tools.dart 里的工具 id 是 ledger.budget.*），空 id 与不带点的卡片动作 id 不算工具。
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
// tools → personal-agent-… → development → docs → 仓库根
const defaultRoot = join(here, "..", "..", "..", "..");
const stripLineComments = (line) => line.replace(/\/\/.*$/, "");

function flagValue(name) {
  const index = process.argv.indexOf(name);
  return index >= 0 ? process.argv[index + 1] : undefined;
}
const appOverride = flagValue("--app");
const app = appOverride === undefined ? join(defaultRoot, "cc_helper_app") : resolve(process.cwd(), appOverride);
const missingFiles = [];
// 读不到的文件记下来并返回空串，最后统一报错；不让一个缺文件变成一段堆栈。
const read = (rel) => {
  try {
    return readFileSync(join(app, rel), "utf8");
  } catch {
    missingFiles.push(rel);
    return "";
  }
};

/** 从 anchor 之后第一个 openCh 起，按括号配对截到对应的 closeCh（用于 clearSlots 这种列表字面量）。 */
function bracketBody(text, anchor, openCh, closeCh) {
  const start = text.indexOf(anchor);
  if (start < 0) return "";
  const open = text.indexOf(openCh, start);
  if (open < 0) return "";
  let depth = 0;
  for (let i = open; i < text.length; i += 1) {
    if (text[i] === openCh) depth += 1;
    if (text[i] === closeCh) {
      depth -= 1;
      if (depth === 0) return text.slice(open + 1, i);
    }
  }
  return "";
}

/**
 * 取函数体：先按「行首（可带缩进）的函数签名」定位声明行（注释里的同名调用不算），
 * 跳过成对的小括号参数表，再取其后第一个 `{` 到配对的 `}`。
 * 不能直接取「第一个 `{`」：函数带具名参数（`({required bool x})`）时会把参数表误当成函数体。
 */
function functionBody(text, declaration) {
  const match = new RegExp(`^[ \\t]*${declaration}\\b`, "m").exec(text);
  if (match === null) return "";
  const openParen = text.indexOf("(", match.index);
  if (openParen < 0) return "";
  let depth = 0;
  let closeParen = -1;
  for (let i = openParen; i < text.length; i += 1) {
    if (text[i] === "(") depth += 1;
    if (text[i] === ")") {
      depth -= 1;
      if (depth === 0) {
        closeParen = i;
        break;
      }
    }
  }
  if (closeParen < 0) return "";
  const open = text.indexOf("{", closeParen);
  if (open < 0) return "";
  let braceDepth = 0;
  for (let i = open; i < text.length; i += 1) {
    if (text[i] === "{") braceDepth += 1;
    if (text[i] === "}") {
      braceDepth -= 1;
      if (braceDepth === 0) return text.slice(open + 1, i);
    }
  }
  return "";
}

/** 枚举值名：只取第一个 `;` 之前的标识符（增强枚举的成员声明在 `;` 之后，不算值）。 */
function enumNames(text, name) {
  const body = bracketBody(text, `enum ${name}`, "{", "}");
  // 值行形如 `name,` 或 `name('显示名', ...),`。
  const valuesPart = body
    .split(";")[0]
    .split(/\r\n|\r|\n/)
    .map(stripLineComments)
    .join("\n");
  return [...valuesPart.matchAll(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*(?:\(|,)/gm)].map((m) => m[1]);
}

// ── 1. Agent 工具 ────────────────────────────────────────────────────────────
const toolsDir = "lib/agent/tools";
let toolFiles = [];
try {
  toolFiles = readdirSync(join(app, toolsDir)).filter((f) => f.endsWith("_tools.dart")).sort();
} catch {
  toolFiles = [];
}
const byFile = {};
const namespaces = {};
const otherNamespaces = {};
const ambiguousFiles = [];
for (const name of toolFiles) {
  const text = read(`${toolsDir}/${name}`)
    .split(/\r\n|\r|\n/)
    .map(stripLineComments)
    .join("\n");
  const ids = [...text.matchAll(/\bid:\s*'([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z0-9_]+)+)'/g)].map((m) => m[1]);
  const byNamespace = {};
  for (const id of ids) {
    const namespace = id.split(".")[0];
    byNamespace[namespace] = (byNamespace[namespace] ?? 0) + 1;
  }
  const ranked = Object.entries(byNamespace).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  const top = ranked[0];
  if (top === undefined) {
    byFile[name] = 0;
    namespaces[name] = "";
    continue;
  }
  byFile[name] = top[1];
  namespaces[name] = top[0];
  otherNamespaces[name] = Object.fromEntries(ranked.slice(1));
  // 并列第一说明这个文件里有两个命名空间一样多，无法判断哪个是工具域，交给人核对。
  if (ranked.length > 1 && ranked[1][1] === top[1]) ambiguousFiles.push(name);
}
const toolIds = Object.values(byFile).reduce((a, b) => a + b, 0);

// 钉子侧：tool_registry_test.dart 的 `expect(registry.tools.length, N)`。
const nailMatch = /registry\.tools\.length,\s*(\d+)/.exec(read("test/agent/tool_registry_test.dart"));
const toolNail = nailMatch === null ? null : Number(nailMatch[1]);

// ── 2. 备份键 ────────────────────────────────────────────────────────────────
// 源码侧：coreExportPayload() 的顶层键 + exportBackup() 追加的键（exportedAt 两边都有，只算一次）。
const coreText = read("lib/core_logic/core/core.dart");
const coreBody = functionBody(coreText, "String coreExportPayload");
const coreKeys = [...coreBody.matchAll(/^\s{4}'([A-Za-z.]+)':/gm)].map((m) => m[1]);
const storageText = read("lib/storage/storage_service.dart");
const exportBody = functionBody(storageText, "Future<StorageBackupResult> exportBackup");
const exportKeys = [...new Set([...exportBody.matchAll(/payload\['([A-Za-z.]+)'\]\s*=/g)].map((m) => m[1]))];
const backupKeyNames = [...new Set([...coreKeys, ...exportKeys])];

// 钉子侧：三处 `payload.keys.length, N`（三处必须相同）。
const backupNailFiles = [
  "test/storage/storage_export_clear_queue_test.dart",
  "test/storage/chat_history_backup_test.dart",
  "test/settings/data_group_export_test.dart",
];
const backupNails = {};
for (const rel of backupNailFiles) {
  const m = /payload\.keys\.length,\s*(?:\r?\n\s*)?(\d+)/.exec(read(rel));
  backupNails[rel] = m === null ? null : Number(m[1]);
}
const backupNailValues = Object.values(backupNails);
const backupNail = backupNailValues.length === 0 ? null : backupNailValues[0];

// ── 3. 清空槽与 journal 版本 ─────────────────────────────────────────────────
const slotsBody = bracketBody(
  storageText,
  "const List<ClearSlot> clearSlots = <ClearSlot>[",
  "[",
  "]",
);
const slotNames = [...slotsBody.matchAll(/ClearSlot\('([A-Za-z.]+)'/g)].map((m) => m[1]);
const journalMatch = /const int kClearJournalVersion = (\d+);/.exec(storageText);
const journalVersion = journalMatch === null ? null : Number(journalMatch[1]);

// ── 4. 枚举值数 ──────────────────────────────────────────────────────────────
const moduleKeyNames = enumNames(read("lib/storage/backup.dart"), "ModuleKey");
const dataCenterNames = enumNames(read("lib/data_center/data_center_models.dart"), "DataCenterModule");

if (missingFiles.length > 0) {
  console.log(JSON.stringify({ ok: false, error: "有源码文件读不到，无法计数", missingFiles, app }));
  process.exit(1);
}

if (toolFiles.length === 0 || coreBody === "" || exportBody === "" || slotsBody === "") {
  console.log(
    JSON.stringify({
      ok: false,
      error: "没在预期位置找到源码（工具目录 / coreExportPayload / exportBackup / clearSlots），请核对路径",
      app,
    }),
  );
  process.exit(1);
}

const counted = {
  tools: toolIds,
  backupKeys: backupKeyNames.length,
  clearSlots: slotNames.length,
  journalVersion,
  moduleKeys: moduleKeyNames.length,
  dataCenterModules: dataCenterNames.length,
};
const nailsConsistent =
  toolNail !== null &&
  backupNail !== null &&
  backupNailValues.every((v) => v === backupNail) &&
  toolNail === toolIds &&
  backupNail === backupKeyNames.length &&
  ambiguousFiles.length === 0;

// ── --expect 区间比对 ─────────────────────────────────────────────────────────
const expectFlag = process.argv.indexOf("--expect");
const mismatches = [];
let expectError = "";
if (expectFlag >= 0) {
  try {
    const expect = JSON.parse(process.argv[expectFlag + 1] ?? "{}");
    for (const [key, range] of Object.entries(expect)) {
      const allowed = Array.isArray(range) ? range : [range];
      const actual = counted[key];
      if (typeof actual !== "number" || !allowed.includes(actual)) {
        mismatches.push(`${key}: 实际 ${String(actual)}，期望 ${allowed.join(" / ")}`);
      }
    }
  } catch (error) {
    expectError = `--expect 不是合法 JSON：${String(error).slice(0, 200)}`;
  }
}

console.log(
  JSON.stringify({
    ok: nailsConsistent && expectError === "",
    nailsConsistent,
    counted,
    nails: { tools: toolNail, backupKeys: backupNails },
    detail: {
      toolsByFile: byFile,
      toolNamespaces: namespaces,
      otherNamespaces,
      ambiguousFiles,
      backupKeyNames,
      slotNames,
      moduleKeyNames,
      dataCenterNames,
    },
    mismatches,
    expectError,
  }),
);

if (expectError !== "") process.exit(1);
if (mismatches.length > 0 || !nailsConsistent) process.exit(2);
