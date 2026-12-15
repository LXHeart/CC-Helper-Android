#!/usr/bin/env node
// census.mjs 的自测：在临时目录里搭最小夹具，核对「数得对」与「对不上时报得出来」。
// 只读仓库、只写系统临时目录；退出码 0 = 全部通过，1 = 有断言不成立。
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";

const here = dirname(fileURLToPath(import.meta.url));
const repo = join(here, "..", "..", "..", "..");
const app = join(repo, "cc_helper_app");
const census = join(here, "census.mjs");

const COPIED = [
  "lib/core_logic/core/core.dart",
  "lib/storage/storage_service.dart",
  "lib/storage/backup.dart",
  "lib/data_center/data_center_models.dart",
  "test/agent/tool_registry_test.dart",
  "test/storage/chat_history_backup_test.dart",
  "test/storage/storage_export_clear_queue_test.dart",
  "test/settings/data_group_export_test.dart",
];
const toolsDir = "lib/agent/tools";

function buildFixture() {
  const dir = mkdtempSync(join(tmpdir(), "pa-census-"));
  for (const rel of COPIED) {
    mkdirSync(dirname(join(dir, rel)), { recursive: true });
    copyFileSync(join(app, rel), join(dir, rel));
  }
  mkdirSync(join(dir, toolsDir), { recursive: true });
  for (const name of readdirTools()) {
    copyFileSync(join(app, toolsDir, name), join(dir, toolsDir, name));
  }
  return dir;
}
function readdirTools() {
  return spawnSync("ls", [join(app, toolsDir)], { encoding: "utf8" })
    .stdout.split("\n")
    .filter((f) => f.endsWith("_tools.dart"));
}
function insertAtBodyStart(text, declaration, line) {
  const match = new RegExp(`^[ \\t]*${declaration}\\b`, "m").exec(text);
  if (match === null) throw new Error(`夹具里找不到 ${declaration}`);
  const openParen = text.indexOf("(", match.index);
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
  const open = text.indexOf("{", closeParen);
  return `${text.slice(0, open + 1)}\n      ${line}\n${text.slice(open + 1)}`;
}
function run(fixture, extra = []) {
  const result = spawnSync("node", [census, "--app", fixture, ...extra], { encoding: "utf8" });
  return { code: result.status, json: JSON.parse(result.stdout.trim().split("\n").pop()) };
}

let failed = 0;
function check(name, condition, detail = "") {
  console.log(`${condition ? "PASS" : "FAIL"}  ${name}${condition ? "" : `  ${detail}`}`);
  if (!condition) failed += 1;
}

// 场景 1：与仓库 main 逐字节相同的夹具，应与「直接数仓库」得到同一组数字，且钉子一致。
const live = spawnSync("node", [census], { encoding: "utf8" });
const liveJson = JSON.parse(live.stdout.trim());
const same = buildFixture();
const scene1 = run(same, ["--expect", JSON.stringify(liveJson.counted)]);
check("场景1 仓库直数：钉子与源码一致", live.status === 0 && liveJson.nailsConsistent === true, String(live.status));
check("场景1 夹具与仓库直数结果相同", JSON.stringify(scene1.json.counted) === JSON.stringify(liveJson.counted));
check("场景1 --expect 命中时退出码为 0", scene1.code === 0, String(scene1.code));

// 场景 2：文件名与工具 id 前缀不一致的新工具族（文件叫 selftest_probe_tools.dart，里面的工具 id 却是 ledger.budget.*、
// ledger.subscription.*），外加一个不带点的卡片动作 id 与一个空 id——都不应影响计数。
// 夹具文件名必须是真实仓库里没有的：场景原本往 ledger_budget_tools.dart 上写，那时它只在还没合并的分支上；
// PA-0D 合并之后它本身就在仓库里，夹具等于把真实文件换成另一个同样 7 个工具的文件，工具数不变，
// 下面三条断言一起不成立，而工具其实数得对（2026-12-12 查出来）。重名了就停下报错，不让后面的断言带着误会跑。
const probeFile = "selftest_probe_tools.dart";
if (readdirTools().includes(probeFile)) {
  check(`场景2 夹具文件 ${probeFile} 不与真实文件重名`, false, "重名：夹具会覆盖真实文件，工具数相关的断言都不成立");
  console.log("自测没跑完：先给场景 2 的夹具文件换一个真实仓库里没有的名字。");
  process.exit(1);
}
const scene2Dir = buildFixture();
writeFileSync(
  join(scene2Dir, toolsDir, probeFile),
  [
    "class LedgerBudgetTools {",
    "  List<ToolSpec> specs() => [",
    ...["set", "query"].map((n) => `    ToolSpec(id: 'ledger.budget.${n}', action: (a) => a),`),
    ...["add", "query", "confirm", "dismiss", "delete"].map(
      (n) => `    ToolSpec(id: 'ledger.subscription.${n}', // 注释里的 id: 'x.y' 不算`,
    ),
    "      action: (a) => a),",
    "    ];",
    "}",
    "// 卡片动作的 id 键带引号、值不带点，都不是工具：{'id': 'undo'}、id: ''",
    "const cardAction = <String, String>{'id': 'undo', 'fallback': ''};",
    "const legacyAction = CardAction(id: '', label: '返回');",
    "",
  ].join("\n"),
);
const nailPath = join(scene2Dir, "test/agent/tool_registry_test.dart");
const nailText = readFileSync(nailPath, "utf8");
const bumped = nailText.replace(/registry\.tools\.length,\s*(\d+)/, (m, n) => `registry.tools.length, ${Number(n) + 7}`);
const scene2 = run(scene2Dir);
check(
  "场景2 前缀与文件名不一致的 7 个工具被数进去",
  scene2.json.counted.tools === liveJson.counted.tools + 7,
  `实际 ${scene2.json.counted.tools}`,
);
check(
  "场景2 卡片动作 id（不带点、双引号）没有混进计数",
  Object.keys(scene2.json.detail.otherNamespaces[probeFile] ?? { none: 1 }).length === 0 &&
    scene2.json.detail.ambiguousFiles.length === 0,
  JSON.stringify(scene2.json.detail.otherNamespaces),
);
check("场景2 钉子未同步时判定为不一致（退出码 2）", scene2.code === 2 && scene2.json.nailsConsistent === false, String(scene2.code));
writeFileSync(nailPath, bumped);
const scene2b = run(scene2Dir, ["--expect", JSON.stringify({ tools: [liveJson.counted.tools + 7] })]);
check("场景2 钉子同步后一致且 --expect 命中（退出码 0）", scene2b.code === 0 && scene2b.json.nailsConsistent === true, String(scene2b.code));
const scene2c = run(scene2Dir, ["--expect", '{"tools":[999]}']);
check("场景2 --expect 不命中时退出码 2 并列出差异", scene2c.code === 2 && scene2c.json.mismatches.length === 1, String(scene2c.code));
const scene2d = run(scene2Dir, ["--expect", "{bad json"]);
check("场景2 --expect 不是合法 JSON 时退出码 1", scene2d.code === 1 && scene2d.json.expectError !== "", String(scene2d.code));

// 场景 3：一个文件里两个命名空间并列第一时，无法判断哪个是工具域，必须报出来而不是硬数。
const scene3Dir = buildFixture();
writeFileSync(
  join(scene3Dir, toolsDir, "mixed_tools.dart"),
  "class MixedTools {\n  List<ToolSpec> specs() => [\n    ToolSpec(id: 'alpha.one', action: (a) => a),\n    ToolSpec(id: 'beta.two', action: (a) => a),\n  ];\n}\n",
);
const scene3 = run(scene3Dir);
check(
  "场景3 命名空间并列时报为待核对（不一致）",
  scene3.code === 2 && scene3.json.nailsConsistent === false && scene3.json.detail.ambiguousFiles.includes("mixed_tools.dart"),
  JSON.stringify(scene3.json.detail.ambiguousFiles),
);

// 场景 4：备份键多了一个而钉子没跟——应判定不一致。
// 插进去的键必须是真实代码里没有的：场景原本插 ledgerBudget，PA-0D 合并之后 exportBackup() 里已经有它，
// 键名去重后数目不变，这条断言就不成立了（2026-12-12 查出来）。重名了就停下报错。
const probeKey = "selftestProbe";
if (liveJson.detail.backupKeyNames.includes(probeKey)) {
  check(`场景4 插进去的备份键 ${probeKey} 不与真实键重名`, false, "重名：去重后备份键数目不变，这条断言不成立");
  console.log("自测没跑完：先给场景 4 换一个真实代码里没有的备份键名。");
  process.exit(1);
}
const scene4Dir = buildFixture();
const storagePath = join(scene4Dir, "lib/storage/storage_service.dart");
const exportDeclaration = "Future<StorageBackupResult> exportBackup";
writeFileSync(
  storagePath,
  insertAtBodyStart(
    readFileSync(storagePath, "utf8"),
    exportDeclaration,
    `payload['${probeKey}'] = <String, dynamic>{};`,
  ),
);
const scene4 = run(scene4Dir);
check(
  "场景4 备份键多一个而钉子没跟：数出多一个、判为不一致（退出码 2）",
  scene4.code === 2 &&
    scene4.json.nailsConsistent === false &&
    scene4.json.counted.backupKeys === liveJson.counted.backupKeys + 1,
  `退出码 ${scene4.code}，backupKeys ${scene4.json.counted.backupKeys}`,
);

// 场景 5：函数签名加了具名参数后，仍应取到函数体而不是参数表。
const scene5Dir = buildFixture();
const corePath = join(scene5Dir, "lib/core_logic/core/core.dart");
const coreSource = readFileSync(corePath, "utf8");
const signature = "String coreExportPayload()";
check("场景5 夹具里找得到 coreExportPayload 签名", coreSource.includes(signature));
writeFileSync(
  corePath,
  coreSource.replace(signature, "String coreExportPayload({bool pretty = false, int indent = 2})"),
);
const scene5 = run(scene5Dir);
check(
  "场景5 带具名参数时仍数出同样的 11 个核心键",
  scene5.json.counted.backupKeys === liveJson.counted.backupKeys && scene5.json.nailsConsistent === true,
  `backupKeys ${scene5.json.counted.backupKeys}`,
);

// 场景 6：备份键名带点（例如 P0-C 的 chat.archives）也能数进去。同样要求这个键在真实代码里没有：
// 场景原本插 chat.archives，PA-3A 落地之后 exportBackup() 里已经有它，键名去重后数目不变，
// 这条断言就不成立了（2026-12-15 查出来）。重名了就停下报错。
const probe6 = "selftest.probe";
if (liveJson.detail.backupKeyNames.includes(probe6)) {
  check(`场景6 插进去的备份键 ${probe6} 不与真实键重名`, false, "重名：去重后备份键数目不变，这条断言不成立");
  console.log("自测没跑完：先给场景 6 换一个真实代码里没有、带点的备份键名。");
  process.exit(1);
}
const scene6Dir = buildFixture();
const storage6 = join(scene6Dir, "lib/storage/storage_service.dart");
writeFileSync(
  storage6,
  insertAtBodyStart(
    readFileSync(storage6, "utf8"),
    "Future<StorageBackupResult> exportBackup",
    `payload['${probe6}'] = <String, dynamic>{};`,
  ),
);
const scene6 = run(scene6Dir);
check(
  "场景6 带点的键名 selftest.probe 被数进去",
  scene6.json.counted.backupKeys === liveJson.counted.backupKeys + 1 &&
    scene6.json.detail.backupKeyNames.includes(probe6),
  JSON.stringify(scene6.json.detail.backupKeyNames.slice(-3)),
);

for (const dir of [same, scene2Dir, scene3Dir, scene4Dir, scene5Dir, scene6Dir]) rmSync(dir, { recursive: true, force: true });
console.log(failed === 0 ? "自测全部通过" : `有 ${failed} 条断言不成立`);
process.exit(failed === 0 ? 0 : 1);
