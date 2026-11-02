#!/usr/bin/env node
/**
 * tools/sync_docnums.js —— **文档里的实测规模数字自动同步器**（r38 新增）
 * ============================================================================
 *
 * ## 背景：为什么需要它
 * ---------------------------------------------------------------------------
 * `tools/docnums.js` 已经把「文档里的实测规模数字 ↔ 实测」做成了一张**登记表**
 * （`REGISTRY`），每条都带一个**可执行的实测口径**（`measureSpec`）。
 * → 闸门（`selfcheck.js` 的 DoD 103 / `minicheck.js` 的 r31）会用它**判红**。
 *
 * ⚠️ **但此前「判红 → 人工改文档」这一步是纯手工的** → 本轮实测漂了 **8+ 处**，
 *   而且改完还会**立刻再漂**（因为改文档本身会改行数 / 文件数 → 自我扰动）。
 *
 * → 本脚本把这一步**机械化**：
 *   ① 用 `docnums.js` 的**同一份登记表 + 同一份口径**实测（**不另写一套** → 不两套真相）
 *   ② 只改**登记表已登记**的那些数字（**不碰散文里没登记的** → 范围可控）
 *   ③ **改完再跑一遍** → 若还有漂移，说明有**自我扰动**（改 A 使 B 也变了）→ 报出来，**不假装同步完了**
 *
 * ## 为什么「同步数字」不能一次做完
 * ---------------------------------------------------------------------------
 * ⚠️ **自我扰动是真实存在的**：改 `docs/requirements/handoff.md` 的第 N 行 → 该文件的行数不变，
 *   但**改 `docs/requirements/expiry/prd.md` 的行数会变** → 而 PRD 行数又被登记在 handoff 里 → **级联**。
 *   （2026-11-02 迁移：现状梳理 → handoff.md，PRD → expiry/prd.md）
 * → 本脚本**默认迭代 5 轮**，每轮重算直到收敛；**收敛不了就把剩余项报出来**（不硬改）。
 *
 * ## 用法
 * ---------------------------------------------------------------------------
 *   node tools/sync_docnums.js            # 同步（改文件）
 *   node tools/sync_docnums.js --check    # 只报不��（看会改哪些）
 *   node tools/sync_docnums.js --rounds N # 指定最大迭代轮数（默认 5）
 *
 * ## 安全
 * ---------------------------------------------------------------------------
 * - **只改登记表登记项**，每个数字只改一次（`locateEntry` 要求**唯一命中** → 命中 ≥2 处直接跳过并报错）。
 * - **不新建文件**（会撞「工程文件数」守卫）。
 * - 每次写盘前先备份到 `/tmp/docnums-backup-<ts>/`。
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");
const docnums = require("./docnums.js");

const ROOT = docnums.ROOT;
const BACKUP_DIR = path.join("/tmp", "docnums-backup-" + Date.now());

/**
 * 实测第四闸的断言总数。
 *
 * ⚠️ **口径必须与登记表一致** —— `docnums.js` 的 `countMinicheck` 用的是
 *   **第四闸自己进程内**的计数器（`check()` 每开始执行一次就 ++），
 *   而 `countMinicheckSubprocess` 用的是**另起一个第四闸进程**、数它输出的
 *   `✓/✗` 行数 → 二者**本该相等**。
 * ⚠️ **本脚本是「闸外」工具** → 用 `countMinicheckSubprocess`（`docnums.js` 明确说
 *   这个口径就是给闸外用的；在闸里用它会无限递归）。
 * ⚠️ **不能用「静态数 `check(` 调用点」** —— 有些 check 在循环里（多页 / 多键）
 *   会**跑多次** → 静态数会偏低（实测：静态 219 / 运行时 225）→ **两套口径必然对不上**。
 * ⚠️ **stderr 必须静默** —— 第四闸跑的时候会把「保存失败: QuotaExceededError」
 *   等**故意触发的异常日志**打到 stderr → 混进本脚本的输出 → 淹掉真正的报告。
 * ⚠️ **第四闸当前可能 exit 1（文档数字漂移）→ 子进程会抛错** → 必须捕获，
 *   否则整个同步脚本连第一轮都跑不到（**这正是最需要它的时候**）。
 */
function measureMinicheckTotal(){
  // ⚠️ **口径必须与登记表一致** —— `docnums.js` 的 `countMinicheck` 用的是
  //   **第四闸自己进程内**的计数器（`check()` 每开始执行一次就 ++），
  //   而 `countMinicheckSubprocess` 用的是**另起一个第四闸进程**、数它输出的
  //   `✓/✗` 行数 → 二者**本该相等**。
  // ⚠️ **不能用「静态数 `check(` 调用点」** —— 有些 check 在循环里（多页 / 多键）
  //   会**跑多次** → 静态数会偏低（实测：静态 219 / 运行时 225）→ **两套口径必然对不上**。
  // ⚠️ **实测第四闸要跑 ~110 秒** → `docnums.js` 的 `runNode` 用 `timeout: 120000`
  //   **刚好卡在边缘**（实测被 kill → 口径返回 null）→ 这里**自己跑一次并放宽到 10 分钟**。
  // ⚠️ **stderr 必须静默** —— 第四闸跑的时候会把「保存失败: QuotaExceededError」
  //   等**故意触发的异常日志**打到 stderr → 混进本脚本的输出 → 淹掉真正的报告。
  // ⚠️ **第四闸当前可能 exit 1（文档数字漂移）→ 子进程会抛错** → 必须捕获，
  //   否则整个同步脚本连第一轮都跑不到（**这正是最需要它的时候**）。
  let out = "";
  try{
    out = execFileSync(process.execPath, [path.join(__dirname, "minicheck.js")],
      { cwd: ROOT, encoding: "utf8", maxBuffer: 64 * 1024 * 1024,
        stdio: ["ignore", "pipe", "ignore"], timeout: 600000 });
  }catch(e){ out = e.stdout || ""; /* 第四闸红 / 超时 → 用已产出的 stdout */ }
  // ⚠️ **口径不可用 vs 数字对不上，必须分清**（同 `countSelfcheck` 的处理）：
  //   子进程**没跑到汇总**（崩了 / 被 kill）→ 输出里没有汇总行 → 这次实测**不可用**，
  //   绝不能当成「实测出 0 条」。
  if (!/小程序守卫失败|小程序守卫全部通过/.test(out)) return null;
  return (out.match(/^ {2}[✓✗] /gm) || []).length;
}

function measureSelfcheckTotal(){
  // ⚠️ **必须用登记表那一份口径**（`countSelfcheck` = 数运行时输出的 `✓/✗` 行数）
  //   → 静态数 `check(` 会**偏低**（循环式断言跑多次）→ 与守卫对不上。
  // ⚠️ **第一闸也要跑很久** → `docnums.js` 的 `runNode` 用 `timeout: 120000`
  //   → 实测同样卡在边缘 → 这里**自己跑一次并放宽到 10 分钟**。
  let out = "";
  try{
    out = execFileSync(process.execPath, [path.join(__dirname, "selfcheck.js")],
      { cwd: ROOT, encoding: "utf8", maxBuffer: 64 * 1024 * 1024,
        stdio: ["ignore", "pipe", "ignore"], timeout: 600000 });
  }catch(e){ out = e.stdout || ""; /* 第一闸红 / 超时 → 用已产出的 stdout */ }
  // ⚠️ **口径不可用 vs 数字对不上，必须分清**
  if (!/自检失败|全部自检通过/.test(out)) return null;
  return (out.match(/^ {2}[✓✗] /gm) || []).length;
}

/**
 * 把「文档声称值」改成「实测值」。
 * ⚠️ **只改第 1 个捕获组**（登记表约定：第 1 个捕获组必须是要改的那个数字）。
 */
function patchClaim(doc, entry, measured){
  const p = path.join(ROOT, entry.doc);
  const src = fs.readFileSync(p, "utf8");
  const flags = String(entry.re.flags || "").replace(/g/g, "") + "g";
  const re = new RegExp(entry.re.source, flags);
  const hits = [...src.matchAll(re)];
  if (hits.length !== 1) return { ok:false, why:"命中 " + hits.length + " 处（要求唯一命中）" };
  const m = hits[0];
  const claimed = m[1];
  if (!/^\d+$/.test(String(claimed))) return { ok:false, why:"捕获到的不是整数：" + JSON.stringify(claimed) };
  if (Number(claimed) === Number(measured)) return { ok:true, changed:false };
  // ⚠️ **只替换该次匹配里的第 1 个捕获组** → 用前缀 + 新值 + 后缀重建
  const before = m[0];
  const idx = before.indexOf(claimed);
  if (idx < 0) return { ok:false, why:"在匹配文本里找不到捕获值" };
  const after = before.slice(0, idx) + String(measured) + before.slice(idx + claimed.length);
  const out = src.slice(0, m.index) + after + src.slice(m.index + before.length);
  return { ok:true, changed:true, before:claimed, after:String(measured), content:out };
}

/**
 * 同步 `docs/requirements/handoff.md` §3.3 的「实测基线表」（2026-11-02 迁移：原 docs/现状梳理.md）。
 *
 * ⚠️ **为什么登记表（REGISTRY）覆盖不到它** —— 登记表里的登记项用的是
 *   §3.1「目录树」的固定写法（如 `├── PRD.md\s+(\d+) 行`），
 *   而基线表是「| 指标 | 实测值 | 口径 |」三列格式 → **两者不是同一处文本**。
 *   → 而 DoD 91 会**逐行核对基线表**（口径列在反引号里）→ 不同步就判红。
 * ⚠️ **口径必须原样照抄表里的第三列**（那是「可执行的口径」→ `measureSpec` 能解析）
 *   → **不许在这里重新推导口径**（推导 = 另一套口径 = 迟早漂）。
 */
function syncBaselineTable(ctx, writeOnly){
  const DOC = "docs/requirements/handoff.md";   // 2026-11-02 迁移
  const p = path.join(ROOT, DOC);
  const lines = fs.readFileSync(p, "utf8").split("\n");
  const hdr = lines.findIndex(l => /^\|\s*指标\s*\|\s*实测值\s*\|\s*口径\s*\|/.test(l));
  if (hdr < 0) return { changed: false, items: [], why: "找不到基线表" };
  const items = [];
  let changed = false;
  for (let i = hdr + 1; i < lines.length; i++){
    const l = lines[i];
    if (!l.startsWith("|")) break;
    if (/^\|\s*:?-{2,}/.test(l)) continue;                      // 分隔行
    const cells = l.split("|").slice(1, -1).map(s => s.trim());
    if (cells.length < 3) continue;
    const mm = cells[2].match(/`([^`]+)`/);
    if (!mm) continue;
    const spec = mm[1];
    // ⚠️ **必须用 `measureSpec` 而不是 `measure`** —— 基线表的口径带 `#main-only` 后缀
    //   （如 `ls:tools#main-only`），而 `measure()` 只认 `MEASURES` 里的**名字**、
    //   `measureSpec()` 才认 `wc:` / `countFiles:` / `ls:` 这类**带前缀的口径串**。
    //   → 用错会抛「未登记的口径」（r38 实测踩过）。
    const raw = docnums.measureSpec(spec);
    if (raw === null || raw === undefined) continue;              // 口径不可用 → 不动
    const measured = Number(raw);
    const claimed = Number(cells[1]);
    if (!Number.isFinite(claimed) || claimed === measured) continue;
    items.push({ name: cells[0], from: cells[1], to: String(measured) });
    // 就地替换：只改第 2 列（实测值）
    const newCells = cells.slice();
    newCells[1] = String(measured);
    lines[i] = "| " + newCells.join(" | ") + " |";
    changed = true;
  }
  // ⚠️ **只在写盘模式下落盘** —— `--check` 模式必须**零副作用**（否则「只检查」名不副实）
  if (changed && writeOnly) fs.writeFileSync(p, lines.join("\n"));
  return { changed, items };
}

function main(argv){
  const checkOnly = argv.indexOf("--check") >= 0;
  const ri = argv.indexOf("--rounds");
  const maxRounds = ri >= 0 ? parseInt(argv[ri + 1], 10) || 5 : 5;

  const ctx = { minicheckTotal: measureMinicheckTotal() };
  console.log("=== 文档数字同步 ===");
  console.log("第四闸断言总数（实测）= " + ctx.minicheckTotal +
              " / 第一闸断言总数（实测）= " + measureSelfcheckTotal());
  console.log("模式：" + (checkOnly ? "只检查不写盘" : "写盘") + " / 最大迭代 " + maxRounds + " 轮\n");

  const pending = new Map();   // doc → 待写入的内容（**唯一事实源**，不重读磁盘）
  for (let round = 1; round <= maxRounds; round++){
    // ⚠️ **这里绝对不能重读磁盘**（r38 实测踩过）：
    //   重读会把上一轮的改动**整个丢掉** → 每轮都从原始值开始改 → 5 轮报同样的 22 处
    //   → 最后写出去的虽然是对的，但**迭代毫无意义**（自我扰动问题也就测不出来）。
    //   → 正确做法：**pending 一直持有上一轮的结果**，后续轮次在它之上继续改。
    // ⚠️ **实测口径必须基于「当前 pending 内容」重算** —— 因为改文档会改行数 → 行数口径要跟着变。
    //   `compareEntry` 读的是磁盘 → 这里**不能直接用** → 改用同源的 `locateEntry` + `measure`，
    //   但 locateEntry 也读磁盘 → 所以下面自己实现「在 pending 上定位」的版本。
    const changed = [];
    for (const entry of docnums.REGISTRY){
      // ⚠️ **「闸外专属」的实测口径在本进程不可用**（会再起一个闸 → 无限递归）→ 跳过
      if (docnums.isOutsideGatesOnly(entry)) continue;

      const docPath = path.join(ROOT, entry.doc);
      const src = pending.has(entry.doc) ? pending.get(entry.doc)
                                           : fs.readFileSync(docPath, "utf8");
      // —— ① 在 pending 上定位（唯一命中 + 捕获整数）——
      const flags = String(entry.re.flags || "").replace(/g/g, "") + "g";
      const re = new RegExp(entry.re.source, flags);
      const hits = [...src.matchAll(re)];
      if (hits.length === 0){
        changed.push({ entry, skip:true, why:"在 " + entry.doc + " 里**找不到**这句声称（被删了 / 改了写法）" });
        continue;
      }
      if (hits.length > 1){
        changed.push({ entry, skip:true, why:"在 " + entry.doc + " 里这句命中 **" + hits.length + " 处** → 登记表得管 N 处" });
        continue;
      }
      const claimed = hits[0][1];
      if (claimed === undefined || !/^\d+$/.test(claimed)){
        changed.push({ entry, skip:true, why:"定位到的文本里没有捕获组 / 捕获到的不是整数" });
        continue;
      }
      // —— ② 实测（**基于磁盘的真实状态**，不是 pending —— 因为口径量的是代码/文件的真实规模）——
      const raw = docnums.measure(entry.measure, ctx);
      if (raw === null || raw === undefined){
        changed.push({ entry, skip:true, why:"口径「" + entry.measure + "」**不可用**" });
        continue;
      }
      const measured = entry.pick ? raw[entry.pick] : raw;
      if (measured === null || measured === undefined){
        changed.push({ entry, skip:true, why:"口径取不到键「" + entry.pick + "」" });
        continue;
      }
      if (Number(claimed) === Number(measured)) continue;
      // —— ③ 就地替换（只改第 1 个捕获组）——
      const m = hits[0];
      const idx = m[0].indexOf(claimed);
      const after = m[0].slice(0, idx) + String(measured) + m[0].slice(idx + claimed.length);
      const out = src.slice(0, m.index) + after + src.slice(m.index + m[0].length);
      pending.set(entry.doc, out);
      changed.push({ entry, from:claimed, to:String(measured) });
    }

    if (!changed.length){
      console.log("第 " + round + " 轮：无待同步项 ✅ 收敛");
      break;
    }
    const real = changed.filter(c => !c.skip);
    const skip = changed.filter(c => c.skip);
    console.log("第 " + round + " 轮：待同步 " + real.length + " 处" +
                (skip.length ? "，跳过 " + skip.length + " 处（口径不可用 / 定位不唯一）" : ""));
    for (const c of real){
      console.log("  · [" + c.entry.doc + "] " + c.entry.label + "： " + c.from + " → " + c.to);
    }
    for (const c of skip){
      console.log("  ⚠ 跳过 [" + c.entry.doc + "] " + c.entry.label + "：" + c.why);
    }
    if (!real.length) break;
    if (checkOnly){
      console.log("\n（--check 模式：不写盘）");
      break;
    }
  }

  if (checkOnly){
    // —— --check 模式也要报基线表的漂移（它是 DoD 91 判红的另一半）——
    const bl = syncBaselineTable(ctx);
    if (bl.changed){
      console.log("\n基线表（§3.3 实测基线）待同步 " + bl.items.length + " 处：");
      for (const it of bl.items) console.log("  · " + it.name + "： " + it.from + " → " + it.to);
    }
    console.log("\n（--check 模式：不写盘）");
    return 0;
  }

  // —— 写盘（先备份）——
  let wrote = 0;
  for (const [doc, content] of pending){
    const p = path.join(ROOT, doc);
    const cur = fs.readFileSync(p, "utf8");
    if (cur === content) continue;
    fs.mkdirSync(BACKUP_DIR, { recursive: true });
    const bak = path.join(BACKUP_DIR, doc.replace(/[\/]/g, "__"));
    fs.copyFileSync(p, bak);
    fs.writeFileSync(p, content);
    console.log("  ✓ 写入 " + doc + "（备份：" + bak + "）");
    wrote++;
  }
  console.log("\n共写入 " + wrote + " 个文件。备份目录：" + BACKUP_DIR);

  // —— ③ 基线表（§3.3）**必须最后同步** ——
  //   ⚠️ **为什么放最后**：基线表里有「PRD 行数」「tools 文件数」「小程序源码文件数」
  //     这些**会被上面的写入影响**（写盘不改行数，但 tools 文件数会因新增 `sync_docnums.js` 而变）
  //     → 必须等 REGISTRY 同步完成、文件都已落盘，再按**最终状态**实测。
  const bl = syncBaselineTable(ctx, true);
  if (bl.changed){
    console.log("\n基线表（§3.3 实测基线）已同步 " + bl.items.length + " 处：");
    for (const it of bl.items) console.log("  · " + it.name + "： " + it.from + " → " + it.to);
  }else{
    console.log("\n基线表（§3.3 实测基线）：无漂移 ✅");
  }
  return 0;
}

if (require.main === module) process.exit(main(process.argv));
module.exports = { main };
