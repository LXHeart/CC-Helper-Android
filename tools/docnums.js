/**
 * 「文档里的实测规模数字 ↔ 实测」的**唯一登记表 + 口径执行器**（r31 新增）。
 * ============================================================================
 * ⚠️ **为什么要有这个模块**（r29 审计出的已知缺口，本轮兑现）：
 *   `tools/selfcheck.js` 的 **DoD 91** 只守 `docs/requirements/handoff.md` §3.3 那张
 *   「| 指标 | 实测值 | 口径 |」**基线表**（2026-11-02 迁移：原 `docs/现状梳理.md`；
 *   11 行 → 快照行拆 expiry / 开发档案两行，共 12 行）+ §16.2 归属。
 *   → **散文里的数字无人守**（README 的目录树注释 / 命令说明 / 术语表 / handoff §3.1-§3.2）：
 *     实测（r29）同一份 README 里漂了 9 处；实测（r30）又手工回填了十几处 —— **全靠人工，下一轮还会漂**。
 *   → 本模块把这些「会随代码变化的规模数字」**逐个登记**，每条都带一个**可执行的实测口径**。
 *
 * ⚠️ **登记表在哪一侧**（关键设计）：
 *   - 登记表在**代码侧**（这里），文档侧写的是「声称值」→ 断言做「声称 vs 实测」的双向比对。
 *   - ⚠️ **两份真相的风险**：有人改了文档数字**又**改了登记表 → 断言拿新声称值去实测 → 实测值没变 → **仍然红** ✓
 *     （实测值来自代码，声称值改了不等于事实改了）。
 *   - ⚠️ 反过来：**只改代码不动文档** → 文档声称 ≠ 实测 → 红 ✓（这正是要抓的漂移）。
 *
 * ⚠️ **定位必须唯一**：
 *   每条登记项的 `re` 必须**只命中 1 处** → 命中 0 处 = 「那句被删了/改了写法」（漏登记的漂移）；
 *   命中 ≥2 处 = 「那句被复制到了别处」→ 两处都会漂，登记表得管两处 → 判红。
 *
 * ⚠️ **口径必须与既有断言同源**（否则就造出「两套口径互相比」的假绿）：
 *   本模块的口径实现**照抄** `tools/selfcheck.js` / `tools/minicheck.js` 里对应断言的算法，
 *   并在每条上注明同源出处。两份实现若漂移 → 守卫会红（文档声称的是既有断言认可的值）→ **漂移被发现**。
 *
 * ⚠️ **不要登记「规格值」**（如热区 44px / 失败线 15% / 种子 45 件 / 根对象 12 键）：
 *   那些是**规格**不是实测规模 → 由对应 DoD 守着，登记进来只会制造噪声。
 *
 * ⚠️ **断言数为什么能登记，而 §3.3 基线表明确不收**（这两件事不矛盾）：
 *   §3.3 拒收的是「**静态 `check(` 调用点数**」——它与运行时 ✓ 行数**结构性不等**
 *   （有一处 `check()` 写在 `PAGES.forEach` 里 → 一次调用产出 6 行）→ 绑进去必然假红。
 *   本模块量的是**运行时断言行数**（数输出行），**与 README 声称的口径是同一个量** → 可比 ✓。
 * ============================================================================
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.join(__dirname, "..");

/* ============================================================
 * 一、实测口径（每个口径只实测一次，多条登记项共用 → 不重复跑子进程）
 * ============================================================ */

/** 口径的缓存（同一进程内同一口径只算一次）。 */
const _cache = {};

/**
 * 跑一个 Node 脚本。
 * @returns {{out: string, ok: boolean}} `ok` = 退出码是否为 0
 * ⚠️ **失败时也要把 stdout 带回来** —— 「断言**总数**」这个口径在有失败时仍然是**对的**
 *   （总数 ≠ 通过数）→ 早先返回 null 会让「自检有别的断言红了」被误报成「文档数字对不上」，
 *   更糟的是它会**抢占**那条变异的归属（变异本该被别的断言抓，却先撞上这条）。
 */
function runNode(script, args, env){
  try{
    const out = execFileSync(process.execPath, [path.join(ROOT, "tools", script)].concat(args || []),
      // ⚠️ **timeout 必须 ≥ 第四闸的实测耗时**（r70 实测）——
      //   `tools/minicheck.js` 实测要 **214 秒**（本机 IO 慢）→ 原来的 **120 秒**必然超时
      //   → `countMinicheckSubprocess()` **永远返回 null** → 文档里那 4 个「第四闸断言数 / 自检断言数」
      //   **永远无法自动同步**（`sync_docnums` 会一直报「口径不可用」→ 数字只能手工回填 → 迟早漂）。
      //   → timeout 提到 **600 秒**（给慢机器留足余量；超时是失败，不该把「慢」当成「没有」）。
      { cwd: ROOT, encoding: "utf8", timeout: 600000, maxBuffer: 64 * 1024 * 1024,
        env: Object.assign({}, process.env, env || {}) });
    return { out: out, ok: true };
  }catch(e){
    return { out: e.stdout || "", ok: false };
  }
}

/**
 * ⚠️ **微信开发者工具的本地产物**（r35）—— 这些**不是源码**，必须从「文件数」口径里排除。
 *   - `project.private.config.json` = 每台机器各自的私有设置（含本机 libVersion）
 *   - `project.config.json`         = 工具在 `miniprogram/` 被当作工程根打开时重写的一份（含真 AppID）
 * ⚠️ **为什么必须排除（而不是把数字改成 68）**：
 *   这两个文件**只要有人打开开发者工具就会再生** → 若计入，「小程序源码文件数」就变成
 *   **「取决于本机开没开过 IDE」的不稳定量** → 文档数字会**假红**（漂移守卫会误报）。
 *   排除它们 → 口径恒定 = 66（真源码数），**与本机状态无关**。
 * ⚠️ **两处实现必须同源**：`tools/selfcheck.js` 的 `countFiles:` 分支用的是**同一份名单**
 *   （它 `require("./docnums.js")` 取 `TOOL_ARTIFACTS`）→ 不会出现「两套口径互相比」的假绿。
 */
const TOOL_ARTIFACTS = new Set([
  "project.config.json",
  "project.private.config.json",
]);

/** 数文件（排除 `.` 开头隐藏项与**工具产物**，与 `ls` 同口径）。 */
function countFiles(dir){
  if (!fs.existsSync(dir)) return null;
  let n = 0;
  (function walk(d){
    for (const e of fs.readdirSync(d, { withFileTypes: true })){
      if (e.name.startsWith(".")) continue;
      const q = path.join(d, e.name);
      if (e.isDirectory()) walk(q);
      else if (!TOOL_ARTIFACTS.has(e.name)) n++;
    }
  })(dir);
  return n;
}

/**
 * 数「某目录**顶层**的**文件**」（不含 `.` 开头的隐藏项，**不把目录算成文件**）。
 * ⚠️ **为什么必须排除目录**（r39 实测）：本机跑过 `tools/_chief_*.py` 会留下 `__pycache__/`
 *   （**已 gitignore，但留在磁盘上**）→ 旧口径 `readdirSync().length` 把**目录也数成文件**
 *   → 同一个仓库在「主工作区」数出 **162**、在「干净检出」数出 **161**
 *   → 文档数字**取决于本机状态**（换个环境就假红）。
 * ⚠️ **本函数是「顶层文件数」的唯一实现** —— 登记表（`countToolsFiles`）与基线表口径
 *   （`measureSpec` 的 `ls:` 分支）都调它 → 两处不会各写一份算法而漂。
 */
function countTopFiles(dir){
  if (!fs.existsSync(dir)) return null;
  return fs.readdirSync(dir, { withFileTypes: true })
             .filter(e => e.isFile() && !e.name.startsWith(".")).length;
}

const MEASURES = {
  /**
   * 自检断言数 —— ⚠️ **必须数运行时输出**，不能数源码里的 `check(` 调用点：
   *   有些 check 在循环里（多页 / 多键）会**跑多次** → 静态数会偏低（实测：静态 219 / 运行时 225）。
   *   同源：`tools/dod_coverage_check.js` 也是用运行时输出的 ✓ 行数。
   * ⚠️ **数「✓ + ✗」而不是只数「✓」** —— 只数通过数的话，**别的断言一红，这个数就跟着变小**
   *   → 守卫会把「别处红了」误报成「文档数字对不上」，还会**抢占**那条变异的归属。
   *   总数与通过数在「全绿时」相等，所以历史标定值（r24 = 213）不受影响。
   *
   * 🔴 **r71 · 性能优化：允许调用方传入「已经跑出来的实测值」**
   *   起因（实测）：第四闸的 DoD 103 断言本身要 **55 秒**（占第四闸 87 秒里的 63%），
   *   因为 `countSelfcheck()` 要**起一个完整 selfcheck 子进程**去数断言数。
   *   → 变异闸里每条变异都会因此多花 ~35 秒 → 659 条要多花 ~6.4 小时。
   *   → 而 `tools/mutation-worker.js` **本来就已经跑过一遍 selfcheck**（闸门判定需要它）
   *     → 那次的输出里就含断言数 → **不必再跑第二遍**。
   *
   * ⚠️ **为什么这不是「缓存」，因此不会造成假绿**：
   *   - 传进来的是**本次同一次运行、同一个副本目录**里 selfcheck 的**实际输出**里数出来的；
   *   - 不是「上一次的结果」→ 源码变了、断言变了 → 这个值**当场就会变**；
   *   - 拿不到（没传 / 传的不是数字）→ **回退到起子进程现场算**（原路径，行为不变）。
   *   → 语义与原实现**完全一致**，只是省掉一次重复计算。
   *
   * ⚠️ **环境变量名要带项目前缀**（避免与别的工具撞名）：`DOCNUMS_SELFCHECK_COUNT`。
   */
  countSelfcheck(){
    // —— ① 调用方已算好（变异闸场景：同一次运行里已经跑过 selfcheck）——
    const passed = process.env.DOCNUMS_SELFCHECK_COUNT;
    if (passed !== undefined && passed !== "" && /^\d+$/.test(passed)){
      return Number(passed);
    }
    // —— ② 现场起子进程（原路径）——
    const r = runNode("selfcheck.js");
    if (!r.out) return null;          // ⚠️ **只看有没有输出** —— 退出码非 0 也算数（详见 runNode 的说明）
    // ⚠️ **口径不可用 vs 数字对不上，必须分清**：
    //   子进程**没跑到汇总**（脚本加载就崩了 / 被 kill）→ 输出里没有汇总行 → 这次实测**不可用**，
    //   绝不能当成「实测出 0 条」→ 否则会把「子进程崩了」误报成「文档数字漂了」。
    if (!/自检失败|全部自检通过/.test(r.out)) return null;
    return (r.out.match(/^ {2}[✓✗] /gm) || []).length;
  },

  /**
   * 第四闸断言数 —— ⚠️ **不能跑 minicheck 子进程**（会递归：子进程又会跑本守卫）。
   *   改用**调用方传入的计数器**（`minicheck.js` 的 `check()` 每**开始执行一次**就 ++）。
   * ⚠️ 计数器数的是**总数**（含失败项）→ 别的断言红了，这个数**不变** → 不误报、不抢归属。
   */
  countMinicheck(ctx){
    return (ctx && typeof ctx.minicheckTotal === "number") ? ctx.minicheckTotal : null;
  },

  /**
   * 第四闸断言数（**子进程口径**）—— 给**闸外**用（如 `tools/mutation-check.js` 解析锚点占位符）。
   * ⚠️ 与 `countMinicheck` 的区别：那个读的是**第四闸自己进程内**的计数器；
   *   这个是**另起一个第四闸进程**、数它的输出行 → 二者**本该相等**；
   *   不等 → 说明第四闸里出现了「一次调用产出多行」的循环式断言 → 口径漂移 → 会被对账抓到。
   * ⚠️ **不能放进任何一闸里用**（会再起一个闸 → 无限递归）→ 见 `OUTSIDE_GATES_ONLY`。
   */
  countMinicheckSubprocess(){
    const r = runNode("minicheck.js");
    if (!r.out) return null;
    if (!/小程序守卫失败|小程序守卫全部通过/.test(r.out)) return null;
    return (r.out.match(/^ {2}[✓✗] /gm) || []).length;
  },

  /** 变异条数（同源：DoD 91 的 `countM:` 口径 —— 数**去重后**的 `id: "M\d+"`）。 */
  countM(){
    const p = path.join(ROOT, "tools", "mutation-check.js");
    if (!fs.existsSync(p)) return null;
    const ids = new Set([...fs.readFileSync(p, "utf8").matchAll(/id:\s*"(M\d+)"/g)].map(x => x[1]));
    return ids.size;
  },

  /**
   * L1 单测**条数** —— 跑 `node --test` 数它自己报的 `# tests N`。
   * （`node --test` 的 glob 由 node 自己展开，不要交给 shell。）
   */
  countL1Tests(){
    let out = "";
    try{
      out = execFileSync(process.execPath, ["--test", "miniprogram/tests/*.test.js"],
        { cwd: ROOT, encoding: "utf8", timeout: 120000, maxBuffer: 64 * 1024 * 1024 });
    }catch(e){ out = e.stdout || ""; }
    const m = out.match(/^# tests (\d+)$/m);
    return m ? Number(m[1]) : null;
  },

  /** L2 页面级冒烟的**检查项数** —— 数 `tools/l2-smoke.js` 里 `await check(` 的调用点。
   *  （L2 真跑要开发者工具，太重；这里只守「项数」这个规模数字。） */
  countL2Checks(){
    const p = path.join(ROOT, "tools", "l2-smoke.js");
    if (!fs.existsSync(p)) return null;
    return (fs.readFileSync(p, "utf8").match(/await check\(/g) || []).length;
  },

  /** 原型侧 L1 断言的**运行时条数**（`kit-assert.js` 输出里的「通过 N 项」）。
   *  ⚠️ **r49 新增**：这个数字此前**只写在 README 里、没人守**（r48 只是把 79 改成实测值，
   *    **没登记** → 下一轮照样会漂）→ 本轮补上登记表。
   *  ⚠️ 量的是**运行时断言条数**（与 README 声称的是同一个量），**不是**静态 `eq(` 调用点数
   *    （后者与运行时不等 → 绑进去必然假红，§3.3 基线表拒收静态 `check(` 点数就是这个原因）。 */
  countKitAsserts(){
    let out = "";
    try{
      out = execFileSync(process.execPath,
        [path.join(ROOT, "docs", "requirements", "kit", "tools", "kit-assert.js")],
        { cwd: ROOT, encoding: "utf8", timeout: 120000, maxBuffer: 64 * 1024 * 1024 });
    }catch(e){ out = e.stdout || ""; }
    const m = out.match(/通过 (\d+) 项/);
    return m ? Number(m[1]) : null;
  },

  /** `prototype/core.js` 的**导出成员数**（= 术语表说的「导出集合共 N 个成员」）。 */
  countCoreExports(){
    try{
      const core = require(path.join(ROOT, "prototype", "core.js"));
      return Object.keys(core).length;
    }catch(e){ return null; }
  },

  /** 小程序源码文件数（同源：DoD 91 的 `countFiles:` 口径）。 */
  countMiniFiles(){
    return countFiles(path.join(ROOT, "miniprogram"));
  },

  /** 小程序页面目录数（同源：DoD 91 的 `lsdir:` 口径）。 */
  countMiniPages(){
    const p = path.join(ROOT, "miniprogram", "pages");
    if (!fs.existsSync(p)) return null;
    return fs.readdirSync(p, { withFileTypes: true })
              .filter(e => e.isDirectory() && !e.name.startsWith(".")).length;
  },

  /* ⚠️ **r48 新增三个口径** —— 起因是「文档里的页数**早就漂了**，却没人发现」：
   *   - README 写「路由 **15** 页」，实测早已 17 页（r47 加了 1 页、r48 又加 1 页）；
   *   - 现状梳理写「百宝箱 **8** 页」，实测 10 页（r47 / r48 各加 1 页）。
   *   → 根因：登记表的正则用的是 `路由 \d+ 页`（**通配**）→ **页数根本没被守**；
   *     守卫只守了同一行的「设计令牌数」→ **同一条断言只守了一半**。
   *   → 修法：**把页数也变成实测口径**（不是放宽断言，是把漏守的另一半补上）。 */

  /** 小程序端的**路由数**（`app.json` 的 `pages` 数组长度 = PRD §4.1 的路由条数）。 */
  countRoutes(){
    const p = path.join(ROOT, "miniprogram", "app.json");
    if (!fs.existsSync(p)) return null;
    try { return JSON.parse(fs.readFileSync(p, "utf8")).pages.length; }
    catch(e){ return null; }
  },

  /** 百宝箱（`pages/kit/`）的**页面数**。
   *  ⚠️ **口径**：百宝箱的每页是**四个平铺文件**（`x.js/.json/.wxml/.wxss`），**不是目录**
   *    → 必须数**去扩展名后的唯一页名**（数目录会得 0 → 守卫变恒真假绿）。 */
  countKitPages(){
    const p = path.join(ROOT, "miniprogram", "pages", "kit");
    if (!fs.existsSync(p)) return null;
    const names = new Set();
    for (const n of fs.readdirSync(p)){
      if (n.startsWith(".")) continue;
      names.add(n.replace(/\.[^.]+$/, ""));
    }
    return names.size;
  },

  /** L2 的 C1 **纳入了几个百宝箱页**（数 `tools/l2-smoke.js` 里 `["/pages/kit/` 的数组字面量）。
   *  ⚠️ 只认**数组字面量**形式 → C9 里那些 `mp.reLaunch("/pages/kit/…")` **不算**（它们不是 C1 的路由表）。 */
  countKitRoutesInC1(){
    const p = path.join(ROOT, "tools", "l2-smoke.js");
    if (!fs.existsSync(p)) return null;
    return (fs.readFileSync(p, "utf8").match(/\["\/pages\/kit\//g) || []).length;
  },

  /** 小程序 L1 单测**文件数**（同源：DoD 91 的 `countTest:` 口径）。 */
  countMiniTestFiles(){
    const p = path.join(ROOT, "miniprogram", "tests");
    if (!fs.existsSync(p)) return null;
    return fs.readdirSync(p).filter(n => n.endsWith(".test.js")).length;
  },

  /** `tools/_chief_*` 的总数 / .py 数 / .js 数（README 目录树里写的是「150 个 = 145 .py + 5 .js」）。 */
  countChief(){
    const p = path.join(ROOT, "tools");
    if (!fs.existsSync(p)) return null;
    const names = fs.readdirSync(p).filter(n => n.startsWith("_chief_"));
    return { total: names.length,
             py: names.filter(n => n.endsWith(".py")).length,
             js: names.filter(n => n.endsWith(".js")).length };
  },

  /** 小程序端的**设计令牌数**（同源：`tools/minicheck.js` 的「27 个 token 全部落地」那条断言）。   *  ⚠️ **口径必须与既有断言逐字一致**（minicheck.js:495）：
   *     ① 先**剥注释**（否则会匹配到文件头注释里写的 `page{}` → 块体取错 → 数出 0 个）；
   *     ② 再 `indexOf("page{")` 定位、`indexOf("}", …)` 截到**第一个**右花括号；
   *     ③ 数块体里**唯一**的 `--xxx:` 名字。
   *  ⚠️ 剥法用 WXSS 专用的「只去块注释」（WXSS 没有 `//` 行注释，也没有字符串/正则字面量）
   *     → 比 minicheck 的通用剥法**更准**；两者一旦不一致 → 守卫会红 → 漂移被发现 ✓ */
  countTokens(){
    const p = path.join(ROOT, "miniprogram", "app.wxss");
    if (!fs.existsSync(p)) return null;
    const app = fs.readFileSync(p, "utf8").replace(/\/\*[\s\S]*?\*\//g, "");
    const at = app.indexOf("page{");
    if (at < 0) return null;
    const end = app.indexOf("}", at);
    if (end < 0) return null;
    const block = app.slice(at, end);
    const uniq = new Set([...block.matchAll(/--[a-z0-9-]+(?=\s*:)/g)].map(m => m[0]));
    return uniq.size;
  },

  /** 官方口径台账的**条目数**（同源：`tools/selfcheck.js` 的 `parseOfficialLedger` —— 数 `### OF-xx` / `### U-xx` 小节）。 */
  countLedger(){
    // 2026-11-02 迁移：docs/官方口径台账.md → docs/requirements/expiry/platform-risks.md
    const p = path.join(ROOT, "docs", "requirements", "expiry", "platform-risks.md");
    if (!fs.existsSync(p)) return null;
    const src = fs.readFileSync(p, "utf8");
    return (src.match(/^###\s+(?:OF|U)-\d+/gm) || []).length;
  },

  /** L3 真机清单的**行数**（同源：DoD 96 那条断言 —— 数清单的数据行）。 */
  countL3Rows(){
    // 2026-11-02 迁移：docs/L3真机验收清单.md → docs/testing/L3真机验收清单.md
    const p = path.join(ROOT, "docs", "testing", "L3真机验收清单.md");
    if (!fs.existsSync(p)) return null;
    const src = fs.readFileSync(p, "utf8");
    const nos = new Set();
    for (const line of src.split("\n")){
      const m = /^\|\s*(\d+)\s*\|/.exec(line);
      if (m) nos.add(Number(m[1]));
    }
    return nos.size;
  },

  /** PRD 的**章数**（`## N.` 标题个数）。 */
  countChapters(){
    // 2026-11-02 迁移：docs/PRD.md → docs/requirements/expiry/prd.md（16 章骨架保留）
    const p = path.join(ROOT, "docs", "requirements", "expiry", "prd.md");
    if (!fs.existsSync(p)) return null;
    const src = fs.readFileSync(p, "utf8");
    return (src.match(/^## \d+\./gm) || []).length;
  },

  /** 埋点白名单里登记的**事件数**（同源：`core.TRACK_ALLOWED` 的键数）。 */
  countTrackEvents(){
    try{
      const core = require(path.join(ROOT, "prototype", "core.js"));
      return core.TRACK_ALLOWED ? Object.keys(core.TRACK_ALLOWED).length : null;
    }catch(e){ return null; }
  },

  /** 小程序端的 **PNG 图标数**。 */
  countIcons(){
    const p = path.join(ROOT, "miniprogram", "assets", "icons");
    if (!fs.existsSync(p)) return null;
    return fs.readdirSync(p).filter(n => n.toLowerCase().endsWith(".png")).length;
  },

  /** PRD §13 的 **DoD 条数**（同源：DoD 91 的 `countDoD:` 口径 —— 取解析出的**最大编号**）。 */
  countDoD(){
    // 2026-11-02 迁移：docs/PRD.md → docs/requirements/expiry/prd.md（§13 逐字保留，编号不变）
    const p = path.join(ROOT, "docs", "requirements", "expiry", "prd.md");
    if (!fs.existsSync(p)) return null;
    const txt = fs.readFileSync(p, "utf8");
    const seg = txt.split(/^## 13\./m)[1] ? txt.split(/^## 13\./m)[1].split(/^## 14\./m)[0] : "";
    // ⚠️ 逐行匹配 `^(\d+)\.\s+(.+)$`（同源 `parseDoDNumbers`）—— 只数「像编号的行」会多算。
    const nos = [];
    seg.split("\n").forEach(function(line){
      const m = line.match(/^(\d+)\.\s+(.+)$/);
      if (m) nos.push(Number(m[1]));
    });
    return nos.length ? Math.max.apply(null, nos) : null;
  },

  /**
   * README「专治假绿的断言」表的**数据行数**（表头 + 分隔行不算）。
   * ⚠️ 口径：找到「专治假绿的断言」那行之后，连续数 `|` 开头的行，再减去表头与分隔行两行。
   * ⚠️ **为什么登记它**：它是一个**实测规模数字**（每加一条机制教训就 +1），
   *   而 r32 实测发现它**早就漂了 2 行**（文档写 40、实测 42）—— 正是 r31 那套守卫要治的病。
   */
  countFalseGreenRows(){
    const p = path.join(ROOT, "README.md");
    if (!fs.existsSync(p)) return null;
    const lines = fs.readFileSync(p, "utf8").split("\n");
    let start = -1;
    for (let i = 0; i < lines.length; i++){
      if (lines[i].indexOf("专治「假绿」的断言") >= 0){ start = i; break; }
    }
    if (start < 0) return null;
    let rows = 0, seen = false;
    for (let i = start; i < lines.length; i++){
      if (lines[i].startsWith("|")){ rows++; seen = true; continue; }
      if (seen) break;
    }
    return rows > 2 ? rows - 2 : null;          // 去掉表头 + 分隔行
  },

  /** `tools/` 下的文件数（同源：DoD 91 的 `ls:tools#main-only` 口径 —— **只数顶层**，不递归）。 */
  countToolsFiles(){
    const p = path.join(ROOT, "tools");
    if (!fs.existsSync(p)) return null;
    return countTopFiles(p);
  },
};

/**
 * 实测某个口径（带缓存）。
 * @param {string} name 口径名（`wc:<相对路径>` = 该文件的行数，见下）
 * @param {Object} ctx  上下文（`countMinicheck` 需要 `ctx.minicheckTotal`）
 */
function measure(name, ctx){
  const key = name + "|" + (ctx && ctx.minicheckTotal !== undefined ? ctx.minicheckTotal : "");
  if (key in _cache) return _cache[key];
  let v;
  if (name.indexOf("wc:") === 0){
    // ⚠️ **行数口径必须与 `tools/selfcheck.js` 的 `wc:` 逐字一致**：`split("\n").length - 1`
    const p = path.join(ROOT, name.slice(3));
    v = fs.existsSync(p) ? String(fs.readFileSync(p, "utf8").split("\n").length - 1) : null;
  } else {
    const fn = MEASURES[name];
    if (!fn) throw new Error("未登记的口径：" + name);
    v = fn(ctx);
  }
  _cache[key] = v;
  return v;
}

/* ============================================================
 * 二、登记表（文档位置 → 声称值 → 实测口径）
 * ------------------------------------------------------------
 * ⚠️ `re` 必须**只命中 1 处**；捕获组 1 = 声称的那个数字。
 * ⚠️ `measure` 若返回一个对象（如 `_chief_*`），则用 `pick` 指定取哪个键。
 * ============================================================ */
const REGISTRY = [
  /* ---------- README：目录树 ---------- */
  { doc:"README.md", label:"自检断言数（目录树）",
    re:/自动化自检脚本（(\d+) 项断言）/, measure:"countSelfcheck" },
  { doc:"README.md", label:"第四闸断言数（目录树）",
    re:/\*\*第四闸\*\*：小程序端结构与合规守卫（(\d+) 项断言）/, measure:"countMinicheck" },
  { doc:"README.md", label:"变异条数（目录树）",
    re:/断言必须变红（(\d+) 条变异）/, measure:"countM" },
  { doc:"README.md", label:"L2 检查项数（目录树）",
    re:/miniprogram-automator · (\d+) 项检查/, measure:"countL2Checks" },
  { doc:"README.md", label:"core.js 导出集合成员数（目录树）",
    re:/导出集合共 (\d+) 个成员/, measure:"countCoreExports" },
  { doc:"README.md", label:"小程序源码文件数（目录树）",
    re:/\*\*小程序工程\*\*（r25 落地 · (\d+) 个源码文件）/, measure:"countMiniFiles" },
  { doc:"README.md", label:"小程序页面目录数（目录树）",
    re:/├── pages\/               (\d+) 个页面目录/, measure:"countMiniPages" },
  { doc:"README.md", label:"小程序 L1 单测文件数（目录树）",
    re:/├── tests\/               (\d+) 个 L1 单测/, measure:"countMiniTestFiles" },
  { doc:"README.md", label:"L1 单测条数（目录树）",
    re:/零依赖 · (\d+) 条断言）/, measure:"countL1Tests" },
  // ⚠️ **r49 新增**：L1 断言条数此前**只写文本、没登记**（r48 只把 79 改成实测值）→ 本轮补登记
  { doc:"README.md", label:"L1 断言条数（目录树）",
    re:/kit-assert\.js · (\d+) 条/, measure:"countKitAsserts" },
  { doc:"README.md", label:"`tools/_chief_*` 总数（目录树）",
    re:/现共 (\d+) 个 = \d+ \.py \+ \d+ \.js/, measure:"countChief", pick:"total" },
  { doc:"README.md", label:"`tools/_chief_*` 的 .py 数（目录树）",
    re:/现共 \d+ 个 = (\d+) \.py \+ \d+ \.js/, measure:"countChief", pick:"py" },
  { doc:"README.md", label:"`tools/_chief_*` 的 .js 数（目录树）",
    re:/现共 \d+ 个 = \d+ \.py \+ (\d+) \.js/, measure:"countChief", pick:"js" },
  { doc:"README.md", label:"官方口径台账条数（目录树）",
    re:/\*\*核实底账\*\*（(\d+) 条：/, measure:"countLedger" },
  { doc:"README.md", label:"L3 真机清单行数（目录树）",
    re:/\*\*真机人工验收清单\*\*（(\d+) 行；/, measure:"countL3Rows" },
  { doc:"README.md", label:"小程序设计令牌数（目录树）",
    re:/路由 \d+ 页 \/ (\d+) 个设计令牌/, measure:"countTokens" },
  { doc:"README.md", label:"小程序路由页数（目录树）",
    re:/路由 (\d+) 页/, measure:"countRoutes" },
  { doc:"README.md", label:"百宝箱页数（目录树）",
    re:/百宝箱 \*\*(\d+) 页\*\*/, measure:"countKitPages" },

  /* ---------- README：命令说明 ---------- */
  { doc:"README.md", label:"自检断言数（命令说明）",
    re:/① 自检：(\d+) 项断言/, measure:"countSelfcheck" },
  { doc:"README.md", label:"第四闸断言数（命令说明）",
    re:/② 第四闸：(\d+) 项小程序端结构与合规守卫/, measure:"countMinicheck" },
  { doc:"README.md", label:"变异条数（命令说明）",
    re:/④ 变异：(\d+) 条改坏/, measure:"countM" },
  { doc:"README.md", label:"L1 单测条数（命令说明）",
    re:/L1 纯逻辑层单测：(\d+) 条/, measure:"countL1Tests" },
  { doc:"README.md", label:"L2 检查项数（命令说明）",
    re:/miniprogram-automator（(\d+) 项）/, measure:"countL2Checks" },
  { doc:"README.md", label:"L3 真机清单行数（正文）",
    re:/\*\*L3 真机验收\*\*（(\d+) 行，/, measure:"countL3Rows" },
  { doc:"README.md", label:"自检断言数（自检描述段）",
    re:/输出 (\d+) 项断言结果。/, measure:"countSelfcheck" },
  { doc:"README.md", label:"变异条数（变异说明段）",
    re:/逐一注入 (\d+) 个已知变异/, measure:"countM" },

  /* ---------- 术语表 ---------- */
  { doc:"docs/requirements/GLOSSARY.md", label:"core.js 导出集合成员数",
    re:/\*\*导出集合共 (\d+) 个成员\*\*/, measure:"countCoreExports" },

  /* ---------- 现状梳理 §3.2 四闸表 ---------- */
  { doc:"docs/requirements/handoff.md", label:"§3.2 自检断言数",
    re:/\| \*\*自检\*\* \| `node tools\/selfcheck\.js` \| ✅ \*\*(\d+) \/ \d+\*\*/, measure:"countSelfcheck" },
  { doc:"docs/requirements/handoff.md", label:"§3.2 第四闸断言数",
    re:/\| \*\*第四闸\*\* \| `node tools\/minicheck\.js` \| ✅ \*\*(\d+) \/ \d+\*\*/, measure:"countMinicheck" },
  { doc:"docs/requirements/handoff.md", label:"§3.2 变异条数",
    re:/\| \*\*变异\*\* \| `node tools\/mutation-check\.js` \| ✅ \*\*(\d+) 条全抓/, measure:"countM" },
  // ⚠️ **r34 新增**：§3.2 四闸表的**第二个数字**此前**没人守** ——
  //   登记表的正则只抓第一个（`(\d+) / \d+`），于是第二个数字从 r29 起一路带着旧值
  //   （实测 r33 时写的是「246 / 241」「109 / 101」，而 CHANGELOG 同轮写的是「246 / 246」「109 / 109」）
  //   → **两处说法不一致，且都没人报错**。现在把第二个数字也登记进来。
  { doc:"docs/requirements/handoff.md", label:"§3.2 自检断言数（第二个数）",
    re:/\| \*\*自检\*\* \| `node tools\/selfcheck\.js` \| ✅ \*\*\d+ \/ (\d+)\*\*/, measure:"countSelfcheck" },
  { doc:"docs/requirements/handoff.md", label:"§3.2 第四闸断言数（第二个数）",
    re:/\| \*\*第四闸\*\* \| `node tools\/minicheck\.js` \| ✅ \*\*\d+ \/ (\d+)\*\*/, measure:"countMinicheck" },
  // ⚠️ **r34 新增**：§3.2 导语里的「README 那张假绿表有 N 行」——
  //   实测 r33 时写「45 行」，真实是 **44** 条数据行（差 1，且无人守）→ 改用登记表的同一口径。
  { doc:"docs/requirements/handoff.md", label:"§3.2 导语「专治假绿的断言」表行数",
    re:/README 里那 \*\*(\d+) 条数据行\*\*的「专治假绿的断言」表/, measure:"countFalseGreenRows" },

  /* ---------- 现状梳理 §3.1 仓库清单（实测规模数字） ----------
   * ⚠️ **为什么 §3.1 也要登记**：它实测发现的漂移最严重
   *   （PRD 行数差 34 行、core.js 差 57 行、「47 函数 + 5 常量」早就过期、PNG 图标 12→13）
   *   —— §3.3 只守那张基线表，§3.1 这棵**清单树**本来完全没人守。
   * ⚠️ **行数为什么也登记**：行数是最容易漂的一类（改一行就变）→ 正是最需要机器守的。
   *   ⚠️ 行数口径与 `tools/selfcheck.js` 的 `wc:` **逐字一致**（`split("\n").length - 1`）。
   * ⚠️ **函数/常量个数不登记**：47 个纯逻辑函数 + 7 个常量 + 2 个 DB 存取器
   *   已由 **DoD 88③**（PRD §14.5.1 成员清单 ↔ 导出集合逐名双向对账）守着 → 再登记就是噪声。
   * ⚠️ **快照数不登记**：§3.3 基线表已有「只读快照数」一行，且它带 `#main-only` 作用域限定。
   */
  { doc:"docs/requirements/handoff.md", label:"§3.1 PRD.md 行数",
    re:/├── requirements\/expiry\/prd\.md\s+(\d+) 行/, measure:"wc:docs/requirements/expiry/prd.md" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 PRD.md 章数",
    re:/├── requirements\/expiry\/prd\.md\s+\d+ 行 \/ (\d+) 章/, measure:"countChapters" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 PRD.md 的 DoD 条数",
    re:/├── requirements\/expiry\/prd\.md\s+\d+ 行 \/ \d+ 章 \/ (\d+) 条 DoD/, measure:"countDoD" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 GLOSSARY.md 行数",
    re:/├── requirements\/GLOSSARY\.md\s+(\d+) 行/, measure:"wc:docs/requirements/GLOSSARY.md" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 官方口径台账行数",
    re:/├── requirements\/expiry\/platform-risks\.md\s+(\d+) 行/, measure:"wc:docs/requirements/expiry/platform-risks.md" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 官方口径台账条数",
    re:/├── requirements\/expiry\/platform-risks\.md\s+\d+ 行 \/ .*核实底账（(\d+) 条）/, measure:"countLedger" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 L3 真机清单行数",
    re:/├── testing\/L3真机验收清单\.md\s+(\d+) 行/, measure:"wc:docs/testing/L3真机验收清单.md" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 L3 真机清单条数",
    re:/├── testing\/L3真机验收清单\.md\s+\d+ 行 \/ 真机人工验收（\*\*(\d+) 条\*\*/, measure:"countL3Rows" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 index.html 行数",
    re:/├── index\.html\s+(\d+) 行/, measure:"wc:prototype/index.html" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 core.js 行数",
    re:/├── core\.js\s+(\d+) 行/, measure:"wc:prototype/core.js" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 小程序源码文件数",
    re:/├── miniprogram\/\s+\*\*小程序工程（r25 起落地 · (\d+) 个源码文件）\*\*/, measure:"countMiniFiles" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 页面目录数",
    re:/├── pages\/\s+(\d+) 个页面目录/, measure:"countMiniPages" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 设计令牌数",
    re:/路由 \d+ 页 \/ (\d+) 个设计令牌/, measure:"countTokens" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 路由页数",
    re:/路由 (\d+) 页/, measure:"countRoutes" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 百宝箱页数",
    re:/百宝箱 \*\*(\d+) 页\*\*/, measure:"countKitPages" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 埋点事件数",
    re:/track\.js（(\d+) 事件/, measure:"countTrackEvents" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 L1 单测文件数",
    re:/├── tests\/\s+(\d+) 个 L1 单测/, measure:"countMiniTestFiles" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 L1 单测条数",
    re:/├── tests\/\s+\d+ 个 L1 单测（[^）]*· (\d+) 条断言）/, measure:"countL1Tests" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 PNG 图标数",
    re:/assets\/icons\/\s+(\d+) 枚真实 PNG 图标/, measure:"countIcons" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 minimax.example.json 行数",
    re:/minimax\.example\.json\s+(\d+) 行/, measure:"wc:config/minimax.example.json" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 tools 文件数",
    re:/└── tools\/\s+(\d+) 个文件/, measure:"countToolsFiles" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 selfcheck.js 行数",
    re:/├── selfcheck\.js\s+(\d+) 行/, measure:"wc:tools/selfcheck.js" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 selfcheck.js 断言数",
    re:/├── selfcheck\.js\s+\d+ 行 \/ (\d+) 项断言/, measure:"countSelfcheck" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 mutation-check.js 行数",
    re:/├── mutation-check\.js\s+(\d+) 行/, measure:"wc:tools/mutation-check.js" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 mutation-check.js 变异条数",
    re:/├── mutation-check\.js\s+\d+ 行 \/ (\d+) 条变异/, measure:"countM" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 minicheck.js 行数",
    re:/├── minicheck\.js\s+(\d+) 行/, measure:"wc:tools/minicheck.js" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 minicheck.js 断言数",
    re:/├── minicheck\.js\s+\d+ 行 \/ \*\*第四闸\*\* \/ (\d+) 项断言/, measure:"countMinicheck" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 prd12.js 行数",
    re:/├── prd12\.js\s+(\d+) 行/, measure:"wc:tools/prd12.js" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 docnums.js 行数",
    re:/├── docnums\.js\s+(\d+) 行/, measure:"wc:tools/docnums.js" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 dod_coverage_check.js 行数",
    re:/├── dod_coverage_check\.js\s+(\d+) 行/, measure:"wc:tools/dod_coverage_check.js" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 asr-proxy.js 行数",
    re:/├── asr-proxy\.js\s+(\d+) 行/, measure:"wc:tools/asr-proxy.js" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 asr-selftest.js 行数",
    re:/├── asr-selftest\.js\s+(\d+) 行/, measure:"wc:tools/asr-selftest.js" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 L2 检查项数",
    re:/miniprogram-automator · (\d+) 项/, measure:"countL2Checks" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 _chief_*.py 数",
    re:/└── _chief_\*\.py (\d+) 个/, measure:"countChief", pick:"py" },
  { doc:"docs/requirements/handoff.md", label:"§3.1 _chief_*.js 数",
    re:/另有 _chief_\*\.js (\d+) 个/, measure:"countChief", pick:"js" },

  /* ---------- 现状梳理 §一 / §七：散文里的同款数字（同一事实出现在多处 → 都要登记） ---------- */
  { doc:"docs/requirements/handoff.md", label:"§一 变异条数",
    re:/(\d+) 条变异 100% 抓/, measure:"countM" },
  { doc:"docs/requirements/handoff.md", label:"§一 DoD 条数",
    re:/(\d+) 条 DoD 零阻塞/, measure:"countDoD" },
  { doc:"docs/requirements/handoff.md", label:"§七 自检断言数",
    re:/自检 (\d+) \/ 第四闸/, measure:"countSelfcheck" },
  { doc:"docs/requirements/handoff.md", label:"§七 第四闸断言数",
    re:/第四闸 (\d+) \/ 变异/, measure:"countMinicheck" },
  { doc:"docs/requirements/handoff.md", label:"§七 变异条数",
    re:/变异 (\d+) 全抓/, measure:"countM" },
  { doc:"docs/requirements/handoff.md", label:"§七 假绿防护机制表的数据行数",
    re:/「专治假绿的断言」表，\*\*(\d+) 条数据行\*\*/, measure:"countFalseGreenRows" },
  // ⚠️ **r33 补**：§七「交接状态清单」那张表里的 4 个数字**原先没人守** →
  //   同一份事实散落在多处时，**每一处都要登记**（否则改了一处、漏了另一处 → 文档自己跟自己矛盾）。
  { doc:"docs/requirements/handoff.md", label:"§七 小程序源码文件数",
    re:/r25 · (\d+) 个源码文件/, measure:"countMiniFiles" },
  { doc:"docs/requirements/handoff.md", label:"§七 第四闸断言数（交接状态清单）",
    re:/第四闸 `tools\/minicheck\.js` (\d+) 项断言/, measure:"countMinicheck" },
  { doc:"docs/requirements/handoff.md", label:"§七 L1 单测条数",
    re:/L1 单测 (\d+) 条全绿/, measure:"countL1Tests" },
  { doc:"docs/requirements/handoff.md", label:"§七 DoD 条数（交接状态清单）",
    re:/DoD (\d+) 条零阻塞/, measure:"countDoD" },
  // ⚠️ **r48 补**：这 6 个数字**原先没人守** → 同一份事实散落在多处时，每一处都要登记。
  //   起因是实测发现它们**早就漂了**：README 写「路由 15 页」（实测 17）、现状梳理写「百宝箱 8 页」（实测 10）。
  { doc:"docs/requirements/handoff.md", label:"§一 百宝箱页数（源码行）",
    re:/含\*\*百宝箱 (\d+) 页\*\*/, measure:"countKitPages" },
  { doc:"docs/requirements/handoff.md", label:"§七 百宝箱页数（L2 行）",
    re:/含百宝箱 (\d+) 页的可达性/, measure:"countKitPages" },
  { doc:"docs/requirements/handoff.md", label:"§七 C1 纳入的百宝箱页数",
    re:/C1 纳入 (\d+) 页/, measure:"countKitRoutesInC1" },
  { doc:"docs/requirements/handoff.md", label:"§一 L2 检查项数（消解行）",
    re:/automator，(\d+) 项检查/, measure:"countL2Checks" },
  { doc:"docs/requirements/handoff.md", label:"§一 L2 检查项数（落地表）",
    re:/跑 \*\*(\d+) 项\*\*页面级检查/, measure:"countL2Checks" },
  { doc:"docs/requirements/handoff.md", label:"§七 L2 检查项数",
    re:/跑 (\d+) 项页面级检查/, measure:"countL2Checks" },
];

/* ============================================================
 * 三、核对逻辑（**自检与第四闸共用同一份** —— 两处各写一份就会漂）
 * ============================================================ */

/**
 * 只能在**第四闸**里实测的口径 —— 放进自检会**递归**或拿不到数：
 *   - `countSelfcheck`：要起 selfcheck 子进程 → 自检里再起自己 = 无限递归；
 *   - `countMinicheck`：要第四闸**自己**的运行时计数器（第四闸的断言总数只有它自己知道）。
 * → 这两条口径对应的登记项，在自检里**只校验「声称唯一可定位」**，数值比对交给第四闸。
 */
const FOURTH_GATE_ONLY = {
  countSelfcheck: "要起 selfcheck 子进程 → 放进自检会无限递归",
  countMinicheck: "要第四闸自己的运行时计数器（第四闸的断言总数只有它自己知道）",
};

/**
 * 只能在**闸外**实测的口径 —— 放进任何一闸都会**无限递归**（它会再起一个闸）。
 *   目前只有 `countMinicheckSubprocess`（给 `tools/mutation-check.js` 解析锚点占位符用）。
 */
const OUTSIDE_GATES_ONLY = {
  countMinicheckSubprocess: "会再起一个第四闸进程 → 放进任何一闸都会无限递归",
};

/** 该登记项是否只能由第四闸实测。 */
function isFourthGateOnly(entry){
  return Object.prototype.hasOwnProperty.call(FOURTH_GATE_ONLY, entry.measure);
}

/** 该登记项是否只能在闸外实测。 */
function isOutsideGatesOnly(entry){
  return Object.prototype.hasOwnProperty.call(OUTSIDE_GATES_ONLY, entry.measure);
}

/** 该登记项能否在**自检**里就地实测（不递归、不起闸）。 */
function isSelfcheckLocal(entry){
  return !isFourthGateOnly(entry) && !isOutsideGatesOnly(entry);
}

/**
 * 在文档里**唯一定位**这条登记项的声称值。
 * @returns {{ok: boolean, hits: number, claimed: ?string, why: string}}
 */
function locateEntry(entry){
  const docPath = path.join(ROOT, entry.doc);
  let src;
  try{ src = fs.readFileSync(docPath, "utf8"); }
  catch(e){ return { ok:false, hits:0, claimed:null, why:"文档读不到（" + entry.doc + "）" }; }
  const flags = String(entry.re.flags || "").replace(/g/g, "") + "g";
  const hits = [...src.matchAll(new RegExp(entry.re.source, flags))];
  if (hits.length === 0)
    return { ok:false, hits:0, claimed:null,
             why:"在 " + entry.doc + " 里**找不到**这句声称（被删了 / 改了写法）→ 文档与登记表已脱节" };
  if (hits.length > 1)
    return { ok:false, hits:hits.length, claimed:null,
             why:"在 " + entry.doc + " 里这句命中 **" + hits.length + " 处** → 登记表得管 N 处" };
  const claimed = hits[0][1];
  if (claimed === undefined)
    return { ok:false, hits:1, claimed:null,
             why:"定位到的文本里**没有捕获组**（正则的第 1 个捕获组必须是那个数字）" };
  if (!/^\d+$/.test(claimed))
    return { ok:false, hits:1, claimed:claimed,
             why:"捕获到的声称值不是整数：" + JSON.stringify(claimed) };
  return { ok:true, hits:1, claimed:claimed, why:"" };
}

/**
 * 比对「文档声称值 ↔ 实测值」。
 * @param {Object} entry 登记项
 * @param {Object} ctx   实测上下文（第四闸传 `{ minicheckTotal: N }`）
 * @returns {{ok: boolean, label: string, why: string, claimed: ?number, measured: ?number}}
 */
function compareEntry(entry, ctx){
  const loc = locateEntry(entry);
  if (!loc.ok) return { ok:false, label:entry.label, why:loc.why, claimed:null, measured:null };
  const raw = measure(entry.measure, ctx);
  if (raw === null || raw === undefined)
    return { ok:false, label:entry.label,
             why:"口径「" + entry.measure + "」**不可用**（既不是「数字对不上」，也不是「文档错了」）",
             claimed:Number(loc.claimed), measured:null };
  const measured = entry.pick ? raw[entry.pick] : raw;
  if (measured === null || measured === undefined)
    return { ok:false, label:entry.label,
             why:"口径「" + entry.measure + "」取不到键「" + entry.pick + "」",
             claimed:Number(loc.claimed), measured:null };
  if (Number(loc.claimed) !== Number(measured))
    return { ok:false, label:entry.label,
             why:"文档写 **" + loc.claimed + "**，实测 **" + measured + "**（口径：" + entry.measure + "）",
             claimed:Number(loc.claimed), measured:Number(measured) };
  return { ok:true, label:entry.label, why:"", claimed:Number(loc.claimed), measured:Number(measured) };
}

/**
 * **基线表口径执行器**（机器可执行的描述）—— r36 从 `tools/selfcheck.js` 搬来。
 *
 * ⚠️ **为什么搬**：交接文档 §3.3 的「实测基线表」与 §3.1/§3.2 的「数字登记表」
 *   原本是**两套口径实现**（这里一份、自检里一份）→ 同一件事两个算法 → 迟早漂
 *   （实测：自检那份认 `countM:<path>`，登记表那份只有 `countM` → 两边的数可能不一样）。
 *   → 搬到这里 = **一份实现**，自检与回填脚本都用它。
 *
 * ⚠️ 支持的描述：
 *   `wc:<path>` 行数 / `countM:<path>` 变异条数 / `countDoD:<path>` DoD 条数 /
 *   `saveCallSites` / `countFiles:<dir>` 递归文件数 / `countTest:<dir>` 测试文件数 /
 *   `ls:<dir>` 目录条目数 / `lsdir:<dir>` 子目录数；
 *   后缀 `#main-only` = 只在**完整仓库**作用域里有意义（快照/副本里不适用）。
 */
function measureSpec(raw){
  const s = String(raw).replace(/#main-only$/, "");
  if (s.startsWith("wc:")){
    const p = path.join(ROOT, s.slice(3));
    if (!fs.existsSync(p)) return null;
    return fs.readFileSync(p, "utf8").split("\n").length - 1;
  }
  if (s.startsWith("countM:")){
    const p = path.join(ROOT, s.slice(7));
    if (!fs.existsSync(p)) return null;
    const ids = new Set([...fs.readFileSync(p, "utf8").matchAll(/id:\s*"(M\d+)"/g)].map(x => x[1]));
    return ids.size;
  }
  if (s.startsWith("countDoD:")){
    // ⚠️ **与登记表的 `countDoD` 同一份实现**（不另数一遍）
    return MEASURES.countDoD();
  }
  if (s === "saveCallSites"){
    const core2 = fs.readFileSync(path.join(ROOT, "prototype", "core.js"), "utf8");
    const html2 = fs.readFileSync(path.join(ROOT, "prototype", "index.html"), "utf8");
    return ((core2 + "\n" + html2).match(/save\(DB[,)]/g) || []).length;
  }
  if (s.startsWith("countFiles:")){
    // ⚠️ **r36：委托给登记表那一份实现**（不另写一遍 → 两处口径必然漂）
    //   排除名单（`TOOL_ARTIFACTS`）也只有那一处 → **单一事实源**。
    return countFiles(path.join(ROOT, s.slice(11)));
  }
  if (s.startsWith("countTest:")){
    const p = path.join(ROOT, s.slice(10));
    if (!fs.existsSync(p)) return null;
    return fs.readdirSync(p).filter(n => n.endsWith(".test.js")).length;
  }
  // ⚠️ **排除以 `.` 开头的隐藏项** —— AppleDouble 垃圾残留随时可能被清掉 → 计数不稳定
  if (s.startsWith("ls:")){
    const p = path.join(ROOT, s.slice(3));
    if (!fs.existsSync(p)) return null;
    // ⚠️ **只数文件、不数目录**（见 `countTopFiles` 的注释）：
    //   本机的 `tools/__pycache__/` 会把数字顶高 1 → 数字取决于本机状态 → 假红。
    return countTopFiles(p);
  }
  if (s.startsWith("lsdir:")){
    const p = path.join(ROOT, s.slice(6));
    if (!fs.existsSync(p)) return null;
    return fs.readdirSync(p, { withFileTypes: true })
               .filter(e => e.isDirectory() && !e.name.startsWith(".")).length;
  }
  return null;
}

module.exports = {
  REGISTRY, MEASURES, measure, measureSpec, ROOT,
  FOURTH_GATE_ONLY, OUTSIDE_GATES_ONLY,
  isFourthGateOnly, isOutsideGatesOnly, isSelfcheckLocal,
  locateEntry, compareEntry,
  // ⚠️ **必须导出**（r35）：`tools/selfcheck.js` 的 `countFiles:` 口径分支要用**同一份**排除名单
  //   → 两处实现同源，不会出现「两套口径互相比」的假绿。
  TOOL_ARTIFACTS,
};
