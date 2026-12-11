// fixture.mjs —— 空跑夹具：一个最小的临时仓库，口径数字与真实仓库的起点一致
// （工具 63、备份键 20、清空槽 12、journal v6、ModuleKey 8、数据中心模块 8），
// 源码是照着 tools/census.mjs 的识别规则写的占位文件，口径工具、合并审计、提交前守卫都用真实的那一份。
//
// 夹具里刻意放了两类真实仓库里有的东西：中文加空格的文件名（审计与冲突文件清单不能被路径转义绊倒），
// 以及与 main 侧重叠的文件（合并审计要核对两边新增的行都还在）。
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";

export const PA_DIR = "docs/development/personal-agent-2026-12-10";
export const TOOL_DIR = `${PA_DIR}/tools`;
export const DESIGN_DOC = "docs/android/requirements/personal-agent-design-2026-12-10.md";
export const APP = "cc_helper_app";
/** 中文名加空格的路径：真实仓库里有 91 个非 ASCII 路径，git 默认会把它们转义成带八进制的假路径。 */
export const CJK_PATH = "docs/features/工具箱收敛 设计说明.md";
export const SHARED = "docs/shared.txt";

const LEDGER_TOOLS = [
  "ledger.budget.envelope",
  "ledger.budget.subscription",
  "ledger.budget.period",
  "ledger.budget.anchor",
  "ledger.budget.report",
  "ledger.budget.confirm",
  "ledger.budget.pause",
];
/** 四个待合入分支各自带来什么（按设计文档附录三：p1-6 多 1 个工具；p1-3 多 7 个工具、1 个备份键、1 个清空槽、journal 升 1、1 个 ModuleKey）。 */
export const BRANCHES = [
  { name: "p1-7-toolbox-converge", chapter: "P1-7", delta: {} },
  { name: "p1-6-notes-search", chapter: "P1-6", delta: { tools: { file: "notes_search_tools.dart", ids: ["notes.search"] } } },
  { name: "p1-8-multi-session", chapter: "P1-8", delta: {} },
  {
    name: "p1-3-ledger-budget",
    chapter: "P1-3",
    delta: { tools: { file: "ledger_budget_tools.dart", ids: LEDGER_TOOLS }, backupKeys: 1, clearSlots: 1, journalVersion: 1, moduleKeys: 1 },
  },
];
export { LEDGER_TOOLS };

const range = (count) => Array.from({ length: count }, (_, index) => index + 1);
/** 1 → a，26 → z，27 → aa。备份键与清空槽的名字只认字母加点（口径工具的正则不含数字），所以用字母编号。 */
const letters = (n) => {
  let out = "";
  for (let value = n; value > 0; value = Math.floor((value - 1) / 26)) out = String.fromCharCode(97 + ((value - 1) % 26)) + out;
  return out;
};

export function git(cwd, args) {
  const result = spawnSync("git", args, { cwd, encoding: "utf8" });
  if (result.status !== 0) {
    throw new Error(`夹具：git ${args.join(" ")} 失败（${result.status}）：${result.stderr.slice(0, 400)}`);
  }
  return result.stdout;
}

function put(root, rel, content) {
  mkdirSync(dirname(join(root, rel)), { recursive: true });
  writeFileSync(join(root, rel), content);
}

function read(root, rel) {
  return readFileSync(join(root, rel), "utf8");
}

/** 钉子测试：工具数一处、备份数三处（路径相对应用目录）。 */
export const NAIL_TOOL = "test/agent/tool_registry_test.dart";
export const NAIL_BACKUP = [
  "test/storage/storage_export_clear_queue_test.dart",
  "test/storage/chat_history_backup_test.dart",
  "test/settings/data_group_export_test.dart",
];
export const isNail = (rel) => rel === `${APP}/${NAIL_TOOL}` || NAIL_BACKUP.some((one) => rel === `${APP}/${one}`);
/** 钉子文件的标准内容；数字是占位，由 syncNails 按真实计数回填。 */
export function nailText(rel) {
  if (rel === NAIL_TOOL) return "void main() {\n  test('工具数钉子', () {\n    expect(registry.tools.length, 0);\n  });\n}\n";
  if (NAIL_BACKUP.includes(rel)) return "void main() {\n  test('备份键钉子', () {\n    expect(payload.keys.length, 0);\n  });\n}\n";
  throw new Error(`夹具：不是钉子文件：${rel}`);
}

function sourceFiles() {
  const tools = range(63)
    .map((n) => `final dry_t${n}_tool = AgentTool(id: 'dry.t${n}', description: '夹具');`)
    .join("\n");
  const coreKeys = range(19)
    .map((n) => `    'dry.key${letters(n)}': 1,`)
    .join("\n");
  const slots = range(12)
    .map((n) => `  ClearSlot('dry.slot${letters(n)}'),`)
    .join("\n");
  const enums = (prefix) =>
    range(8)
      .map((n) => `  ${prefix}${n},`)
      .join("\n");
  return {
    [`${APP}/lib/agent/tools/dry_tools.dart`]: `// 空跑夹具：口径计数用的工具表。\n${tools}\n`,
    [`${APP}/lib/core_logic/core/core.dart`]: [
      "// 空跑夹具：coreExportPayload 的顶层键 19 个，加上 exportBackup 追加的 exportedAt 共 20 个备份键。",
      "String coreExportPayload() {",
      "  final payload = <String, Object?>{",
      coreKeys,
      "    // DRYRUN_MORE_KEYS",
      "  };",
      "  return payload.toString();",
      "}",
      "",
    ].join("\n"),
    [`${APP}/lib/storage/storage_service.dart`]: [
      "// 空跑夹具：导出备份与清空槽。",
      "class StorageService {",
      "  Future<StorageBackupResult> exportBackup() async {",
      "    final payload = <String, Object?>{};",
      "    payload['exportedAt'] = DateTime.now().toIso8601String();",
      "    return StorageBackupResult.ok();",
      "  }",
      "}",
      "",
      "const List<ClearSlot> clearSlots = <ClearSlot>[",
      slots,
      "  // DRYRUN_MORE_SLOTS",
      "];",
      "",
      "const int kClearJournalVersion = 6;",
      "",
    ].join("\n"),
    [`${APP}/lib/storage/backup.dart`]: `enum ModuleKey {\n${enums("mod")}\n  // DRYRUN_MORE\n}\n`,
    [`${APP}/lib/data_center/data_center_models.dart`]: `enum DataCenterModule {\n${enums("center")}\n}\n`,
    [`${APP}/${NAIL_TOOL}`]: nailText(NAIL_TOOL),
    ...Object.fromEntries(NAIL_BACKUP.map((rel) => [`${APP}/${rel}`, nailText(rel)])),
    "README.md": "# 空跑夹具\n",
    "package-lock.json": '{\n  "name": "pa-dryrun-fixture",\n  "lockfileVersion": 3,\n  "requires": true,\n  "packages": {\n    "": {\n      "name": "pa-dryrun-fixture"\n    }\n  }\n}\n',
    "package.json": `${JSON.stringify(
      {
        name: "pa-dryrun-fixture",
        scripts: {
          "analyze:android": "cd cc_helper_app && flutter analyze",
          "test:android": "cd cc_helper_app && flutter test --concurrency=1",
          check: "npm run analyze:android && npm run test:android",
          "build:android:release": "cd cc_helper_app && flutter build apk --release",
        },
      },
      null,
      2,
    )}\n`,
    [DESIGN_DOC]: "# 设计文档（空跑夹具占位）\n\n真实内容见 docs/android/requirements/，空跑里的子代理是桩，不读它。\n",
    "docs/README.md": "# 文档入口\n",
    "docs/android/WORKING-CONTEXT.md": "# 工作上下文\n",
    "docs/android/requirements/overview.md": "# PRD 总览\n",
    [SHARED]: range(10)
      .map((n) => `shared: line${n}`)
      .join("\n")
      .concat("\n"),
  };
}

/** 三个列表型口径的插入点：标记行之前是占位内容，之后是空跑加进来的行。 */
const LISTS = {
  backupKeys: {
    path: "lib/core_logic/core/core.dart",
    marker: "    // DRYRUN_MORE_KEYS",
    added: /'dryrun\.key[a-z]+':/,
    line: (n) => `    'dryrun.key${letters(n)}': 1,`,
  },
  clearSlots: {
    path: "lib/storage/storage_service.dart",
    marker: "  // DRYRUN_MORE_SLOTS",
    added: /ClearSlot\('dryrun\.slot[a-z]+'\)/,
    line: (n) => `  ClearSlot('dryrun.slot${letters(n)}'),`,
  },
  moduleKeys: {
    path: "lib/storage/backup.dart",
    marker: "  // DRYRUN_MORE",
    added: /^\s*dryrunMod\d+,/,
    line: (n) => `  dryrunMod${n},`,
  },
};

function adjustList(text, spec, amount) {
  const lines = text.split("\n");
  const at = lines.indexOf(spec.marker);
  if (at < 0) throw new Error(`夹具里找不到标记行：${spec.marker}`);
  const present = lines.map((line, index) => (spec.added.test(line) ? index : -1)).filter((index) => index >= 0);
  if (amount >= 0) {
    lines.splice(at, 0, ...range(amount).map((offset) => spec.line(present.length + offset + 1)));
  } else {
    if (present.length < -amount) throw new Error(`夹具里没有那么多可删的行：${spec.marker}`);
    for (const index of present.slice(amount).reverse()) lines.splice(index, 1);
  }
  return lines.join("\n");
}

/** 跑真实的口径工具，取计数。退出码原样带回（带 --expect 时 2 = 与预期不符）。 */
export function censusOf(repo) {
  const result = spawnSync(process.execPath, [join(repo, TOOL_DIR, "census.mjs")], { cwd: repo, encoding: "utf8" });
  if (result.status === null) throw new Error(`夹具：口径工具起不来：${String(result.error)}`);
  const json = JSON.parse((result.stdout.trim().split("\n").pop() ?? "{}"));
  if (result.status === 1 || json.counted === undefined) {
    throw new Error(`夹具：口径工具没数出来（退出码 ${result.status}）：${result.stdout.slice(0, 300)}`);
  }
  return { ...json, exitCode: result.status };
}

/** 钉子跟着源码走：四个钉子文件重写成标准内容，数字改成口径工具刚数出来的值。返回改过的文件（相对仓库根）。 */
export function syncNails(repo) {
  const { counted } = censusOf(repo);
  return [NAIL_TOOL, ...NAIL_BACKUP].map((rel) => {
    const value = rel === NAIL_TOOL ? counted.tools : counted.backupKeys;
    writeFileSync(join(repo, APP, rel), nailText(rel).replace(/, 0\);/, `, ${value});`));
    return `${APP}/${rel}`;
  });
}

/**
 * 改变夹具的口径：空跑里的「施工员」与「口径对账员」用它模拟实现带来的增减。
 * delta.tools 是数字时往 dryrun_extra_tools.dart 里加工具；也可以给 { file, ids } 指定文件与 id（模拟分支带来的工具）。
 * 返回改动过的文件（相对仓库根）。
 */
export function mutate(repo, delta) {
  const touched = [];
  const edit = (rel, transform) => {
    const path = join(repo, APP, rel);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, transform(existsSync(path) ? readFileSync(path, "utf8") : ""));
    touched.push(`${APP}/${rel}`);
  };
  const toolLine = (id, name) => `final ${name} = AgentTool(id: '${id}', description: '夹具');\n`;
  if (typeof delta.tools === "number") {
    if (delta.tools < 0) throw new Error("夹具不支持删工具");
    edit("lib/agent/tools/dryrun_extra_tools.dart", (text) => {
      const count = (text.match(/id: 'dryrun\.extra\d+'/g) ?? []).length;
      return `${text}${range(delta.tools)
        .map((offset) => toolLine(`dryrun.extra${count + offset + 1}`, `dry_extra_${count + offset + 1}_tool`))
        .join("")}`;
    });
  } else if (delta.tools !== undefined) {
    edit(`lib/agent/tools/${delta.tools.file}`, (text) => `${text}${delta.tools.ids.map((id, index) => toolLine(id, `branch_tool_${index}`)).join("")}`);
  }
  for (const key of ["backupKeys", "clearSlots", "moduleKeys"]) {
    const amount = delta[key] ?? 0;
    if (amount !== 0) edit(LISTS[key].path, (text) => adjustList(text, LISTS[key], amount));
  }
  if (delta.journalVersion) {
    edit(LISTS.clearSlots.path, (text) => {
      const found = /const int kClearJournalVersion = (\d+);/.exec(text);
      if (found === null) throw new Error("夹具里找不到 kClearJournalVersion");
      const next = Number(found[1]) + delta.journalVersion;
      if (next < 0) throw new Error("夹具：journal 版本不能是负数");
      return text.replace(found[0], `const int kClearJournalVersion = ${next};`);
    });
  }
  // nails: "stale" 模拟施工员改了源码却忘了同步钉子（留给流程里的口径对账去发现）。
  if (touched.length > 0 && delta.nails !== "stale") syncNails(repo);
  return touched;
}

/** 夹具仓库与本机其它仓库隔离：不跑全局钩子、不吃全局忽略规则、不记录冲突解法、不签名、不带颜色。 */
const ISOLATION = [
  ["user.name", "pa-dryrun"],
  ["user.email", "pa-dryrun@example.invalid"],
  ["commit.gpgsign", "false"],
  ["tag.gpgsign", "false"],
  ["rerere.enabled", "false"],
  ["color.ui", "never"],
  ["status.showUntrackedFiles", "normal"],
];

/**
 * 建一个完整夹具：工作克隆（repo）、裸远端（origin.git）、另一个克隆（other，代表「别的会话」）。
 * 历史与真实情况一致：main 在分支基点之后又前进了一步；四个功能分支从旧基点分出。
 * conflict 为 true 时，p1-7 分支与 main 两侧新增了同一路径（中文名）且内容不同，合并必冲突。
 */
/**
 * 「此前运行留下的记录」：已确认的计划与各批工单，取自 recordsDir（记录目录）下现成的那一份。
 * 单批脚本不重新规划，开工前磁盘上必须有一份能沿用的计划；设计文档版本号换成夹具里那份占位设计文档的。
 */
export function seedFrom(recordsDir) {
  const plan = JSON.parse(readFileSync(join(recordsDir, "plan.json"), "utf8"));
  const files = readdirSync(join(recordsDir, "workorders"))
    .sort()
    .filter((name) => name.endsWith(".md"))
    .map((name) => [`${PA_DIR}/workorders/${name}`, readFileSync(join(recordsDir, "workorders", name), "utf8")]);
  if (files.length === 0) throw new Error(`夹具：${recordsDir}/workorders 下一份工单都没有`);
  return { plan, files };
}

export function buildFixture(root, { conflict = false, missingBranches = [], toolsSource, toolEdits = {}, seed }) {
  const repo = join(root, "repo");
  const origin = join(root, "origin.git");
  const other = join(root, "other");
  const noHooks = join(root, "no-hooks");
  const noExcludes = join(root, "no-excludes");
  mkdirSync(noHooks, { recursive: true });
  writeFileSync(noExcludes, "");
  git(root, ["init", "--bare", "-q", "-b", "main", origin]);
  git(origin, ["config", "core.logAllRefUpdates", "true"]);
  git(root, ["init", "-q", "-b", "main", repo]);
  for (const [key, value] of [...ISOLATION, ["core.hooksPath", noHooks], ["core.excludesFile", noExcludes]]) {
    git(repo, ["config", key, value]);
  }

  for (const [rel, content] of Object.entries(sourceFiles())) put(repo, rel, content);
  for (const name of readdirSync(toolsSource)) {
    if (!name.endsWith(".mjs")) continue;
    let text = readFileSync(join(toolsSource, name), "utf8");
    if (toolEdits[name] !== undefined) text = toolEdits[name](text);
    put(repo, `${TOOL_DIR}/${name}`, text);
  }
  for (const required of ["census.mjs", "merge_audit.mjs", "precommit_guard.mjs"]) {
    if (!existsSync(join(repo, TOOL_DIR, required))) throw new Error(`夹具缺工具：${required}`);
  }
  syncNails(repo);
  if (seed !== undefined) {
    // 版本号用 git hash-object 算：它算的就是提交以后记在版本库里的那个编号。
    const blob = git(repo, ["hash-object", DESIGN_DOC]).trim();
    put(repo, `${PA_DIR}/plan.json`, `${JSON.stringify({ ...seed.plan, designBlob: blob }, null, 2)}\n`);
    for (const [rel, content] of seed.files) put(repo, rel, content);
  }
  git(repo, ["add", "-A"]);
  git(repo, ["commit", "-q", "-m", "夹具基线"]);

  const replaceLine = (rel, lineNumber, text) => {
    const lines = read(repo, rel).split("\n");
    lines[lineNumber - 1] = text;
    put(repo, rel, lines.join("\n"));
  };
  for (const branch of BRANCHES) {
    git(repo, ["switch", "-q", "-c", branch.name]);
    mutate(repo, branch.delta);
    put(repo, `docs/features/${branch.chapter}.md`, `# ${branch.chapter} 的分支说明\n`);
    if (branch.name === "p1-7-toolbox-converge") {
      if (conflict) put(repo, CJK_PATH, "shared: p1-7\n");
      else replaceLine(SHARED, 10, "shared: line10 (p1-7)");
    }
    if (branch.name === "p1-6-notes-search") {
      const lines = read(repo, SHARED).split("\n");
      lines.splice(5, 0, "notes: search (p1-6)");
      put(repo, SHARED, lines.join("\n"));
    }
    if (branch.name === "p1-8-multi-session") put(repo, "docs/features/多会话 设计说明.md", "shared: p1-8\n");
    git(repo, ["add", "-A"]);
    git(repo, ["commit", "-q", "-m", `feat(${branch.chapter}): 分支提交`]);
    git(repo, ["switch", "-q", "main"]);
  }
  // main 侧在分支基点之后的新提交：改了共享文件的第一行、多了一个文件；冲突模式下还新增了与 p1-7 同名的中文路径。
  replaceLine(SHARED, 1, "shared: line1 (main)");
  put(repo, "docs/main-only.txt", "main 侧新增的文件\n");
  if (conflict) put(repo, CJK_PATH, "shared: main\n");
  git(repo, ["add", "-A"]);
  git(repo, ["commit", "-q", "-m", "main: 分支基点之后的提交"]);

  git(repo, ["remote", "add", "origin", origin]);
  git(repo, ["push", "-q", "origin", "main"]);
  for (const branch of BRANCHES) {
    if (!missingBranches.includes(branch.name)) git(repo, ["push", "-q", "origin", branch.name]);
  }
  git(repo, ["fetch", "-q", "origin"]);
  git(root, ["clone", "-q", origin, other]);
  for (const [key, value] of ISOLATION) git(other, ["config", key, value]);
  git(other, ["config", "core.hooksPath", noHooks]);
  git(other, ["config", "core.excludesFile", noExcludes]);
  return { repo, origin, other };
}
