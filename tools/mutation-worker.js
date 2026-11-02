/**
 * ⚠️ **r70 · 变异闸 worker** —— 把「单条变异」的执行逻辑抽出来，供主进程并行派发。
 *
 * 🔴 **为什么需要这个文件**（实测数据，2026-10-31）：
 *   - 单条变异的成本 = **拷贝 1.7s**（`cp -Rc` 克隆后）+ **minicheck 214s** + selfcheck 27s
 *   - 变异清单 **659 条** → 串行 ≈ **40 小时**（旧实现拷贝 77s 时 ≈ 53 小时）
 *   - 本机 **8 核** → 并行 6 路 ≈ **6.7 小时**，并行 8 路 ≈ **5 小时**
 *   - → **并行是唯一可行的路径**。
 *
 * ⚠️ **为什么 worker 必须是独立文件（而不是子进程跑同一个脚本）**：
 *   主进程 `tools/mutation-check.js` 的顶层会**立即执行**基线自检 + 建临时目录 →
 *   子进程里 require 它会**重复跑一遍基线**（浪费 4 分钟 × N 个 worker），
 *   而且会和主进程抢 `pruneStaleTmp`（删掉对方的临时目录）。
 *   → 所以 worker 走 `MUTATION_WORKER=1` 环境变量：**跳过基线与临时目录管理**，
 *     只做「跑我这一片、把结果 JSON 吐出来」。
 *
 * ⚠️ **结果必须用 JSON 走 stdout 传输**（不能靠 console.log 的自由文本）：
 *   并行时各 worker 的输出会交错 → 必须有**结构化的边界**才能合并。
 *   → 约定：worker 把结果 JSON 写到 stdout 的**最后一行**（单行 JSON），
 *     主进程按「最后一个以 `__MUTATION_RESULT__` 开头的行」取。
 */
const fs = require("fs");
const os = require("os");
const path = require("path");
const { execFileSync, spawnSync } = require("child_process");
const docnums = require("./docnums.js");

const ROOT = path.join(__dirname, "..");
const RESULT_MARK = "__MUTATION_RESULT__";

/* ============ 拷贝 ============ */
/**
 * ⚠️ **r70 · 性能改造：拷贝从「逐文件复制」换成「APFS 写时复制克隆」**
 *
 * 🔴 **实测数据**：
 *   - 逐文件 `fs.copyFileSync`：**单次整仓拷贝 77 秒**
 *   - `cp -Rc` 克隆：**单次 1.7 秒** → **快 45 倍**
 *   - 659 条变异 × 77s = **14 小时纯拷贝** → 克隆后 ≈ **19 分钟**
 *
 * ⚠️ **为什么 `cp -Rc` 安全**（APFS 写时复制 = clonefile）：
 *   副本与源**逻辑独立** → 副本里写文件**不回写源目录**；
 *   变异只写在副本里 → 与原实现语义完全一致。
 * ⚠️ **必须有回退**：`cp -Rc` 在非 APFS 卷上会失败 → 回退逐文件复制。
 */
/**
 * ⚠️ **r71 · 克隆排除清单** —— 哪些目录**不拷进副本**。
 *
 * 🔴 **为什么必须有**（实测踩过）：
 *   上一轮我在工作区里留了探针目录 `.probe-mini`（97M，含 `.git` pack + `node_modules/jsdom`），
 *   → 变异闸克隆工作区时把它**又克隆进去**（还套了一层 `.probe-hang/.probe-mini/`）→
 *   → 工作区文件数 **20670**（真实只有 833）→ 基线从 **1 分 20 秒** 劣化到 **10 分钟+**，
 *   → 副本里 minicheck 卡死（只跑出 14 条断言）→ **所有测量数据全部失真**。
 *   → **教训：任何在仓库里跑的探针/临时产物，必须排除，否则它会把自己复制成 N 份。**
 *
 * ⚠️ **排除标准只有一条：不被任何闸门判据引用**。
 *   - ✅ `node_modules`（52M）—— 变异闸零外部依赖
 *   - ✅ `.git`（18M）—— 不需要版本信息
 *   - ✅ `.zcode` / `.workbuddy` —— 全部闸门脚本里 **grep 零命中** → 不被引用
 *   - ✅ `.e2e` —— **目录已迁 `docs/testing/`（2026-11-02 迁移），键保留防回归**
 *     （防将来 fullstack-e2e 重建 `.e2e/` 时漏排除；两文件逐字一致约束下不单侧删除）
 *   - ✅ `docs/testing/cycles`（多段路径）—— 2026-11-02 迁移新增：884K PNG+fixtures 的测试周期资产，
 *     全部闸门判据只引用 `docs/testing/L3真机验收清单.md` 一份（minicheck 四文件对账 + M305 变异），
 *     它在 `docs/testing/` 根下 → **只能排除 cycles/，不能排除整个 docs/testing**
 *     （2026-11-02 实测：整目录排除让副本缺 L3 清单 → 基线自检红在 DoD 96/103）
 *   - ✅ `.probe-*` / `.mut*` / `expiry-mutation-*` —— 探针与变异闸自己的残留
 *   - ❌ **快照目录必须保留**（15M）—— 2026-11-02 迁移后位置：
 *     `docs/requirements/expiry/history/snapshots/`（r8–r24）+ `docs/development/project/history/snapshots/`（r61/r62）。
 *     `tools/selfcheck.js` 的 DoD 91 判据是
 *     `fs.existsSync(ROOT + "/docs/requirements/expiry/history/snapshots")`
 *     → 副本里没有它 → 被判为「快照或副本」→ **仓库级指标全部跳过**（降级作用域）
 *     → 变异闸在副本里跑的**不是同一套判据** → 覆盖度静默下降 = **假绿**。
 *     ⚠️ 这是「排除清单」最容易造成假绿的地方：**排除之前必须 grep 判据引用**。
 */
const CLONE_EXCLUDE = [
  "node_modules", ".git", ".e2e", ".zcode", ".workbuddy",
  "docs/testing/cycles",
  ".probe-mini", ".probe-hang", ".mutwork", ".mutbase"
];
// 2026-11-02 迁移（S3）：CLONE_EXCLUDE 出现多段路径（"docs/testing/cycles"）后，
// 原单段目录名匹配在 copyTree 慢路径永不命中（快路径 rmSync(path.join(dst, junk)) 不受影响）
// → isExcluded 接受第二参数 rel（相对仓库根的完整路径，copyTree 递归传入），
//   先整段精确匹配，再做「排除项是当前路径的祖先目录」的前缀匹配（x + "/"）。
// ⚠️ 与 mutation-check.js 的同名函数逐字一致（见顶部清单一致性约束）。
function isExcluded(name, rel){
  const p = rel || name;
  for (const x of CLONE_EXCLUDE){
    if (p === x || p.startsWith(x + "/")) return true;
  }
  return /^\.(probe|mut)[-.]/.test(name) || /^expiry-mutation-/.test(name);
}
function copyTree(src, dst, rel){
  fs.mkdirSync(dst, { recursive: true });
  for (const e of fs.readdirSync(src, { withFileTypes: true })){
    const r = rel ? rel + "/" + e.name : e.name;
    const s = path.join(src, e.name), d = path.join(dst, e.name);
    if (e.isDirectory()){
      if (isExcluded(e.name, r)) continue;
      copyTree(s, d, r);
    } else {
      fs.copyFileSync(s, d);
    }
  }
}
function cloneTree(src, dst){
  // ⚠️ **`cp -Rc src dst` 在 dst 已存在时会把 src 拷成 `dst/src`**（嵌套！）→
  //   → 现象是「闸门报 MODULE_NOT_FOUND」而不是「报出目标断言失败」（实测踩过，很难一眼看出）。
  //   → **必须先把 dst 删干净**；删不掉就**换一个新目录名**，绝不能让它嵌套。
  try{
    if (fs.existsSync(dst)) fs.rmSync(dst, { recursive: true, force: true });
  }catch(e){
    // ⚠️ **删不掉就用「带随机后缀」的新目录** → 绝不复用可能已存在的路径。
    const alt = dst + "-" + Date.now() + "-" + Math.floor(Math.random()*1e6);
    return cloneTree(src, alt);
  }
  // ⚠️ **`src + "/."`** —— 拷贝「src 的内容」而不是「src 这个目录」→ 不会多出一层同名目录。
  const r = spawnSync("cp", ["-Rc", src + "/.", dst], { stdio: "pipe" });
  if (r.status === 0 && fs.existsSync(dst)){
    // ⚠️ 克隆成功后删掉用不上的目录（**只删副本里的，不碰源**）
    // ⚠️ `node_modules`（52MB）+ `.git`（18MB）占整仓 70% → 变异闸零外部依赖，纯拷贝浪费
    // ⚠️ **排除清单必须与 `copyTree` 一致**（见上方 CLONE_EXCLUDE 的说明）→
    //   漏一个 → 副本里少一份判据依赖的东西 → 副本判据与工作区判据**不是同一套** → 假绿。
    for (const junk of CLONE_EXCLUDE){
      try{ fs.rmSync(path.join(dst, junk), { recursive: true, force: true }); }catch(e){}
    }
    return dst;
  }
  try{ copyTree(src, dst); return dst; }
  catch(e){ return null; }
}

/* ============ 锚点占位符（口径必须与主进程一致） ============ */
const ANCHOR_PLACEHOLDERS = {
  __PRD_LINES__: function(){
    // 2026-11-02 迁移：docs/PRD.md → docs/requirements/expiry/prd.md（口径与主进程 / selfcheck 的 wc: 一致）
    return String(fs.readFileSync(path.join(ROOT, "docs/requirements/expiry/prd.md"), "utf8").split("\n").length - 1);
  },
  __M_COUNT__:         function(){ return String(docnums.MEASURES.countM()); },
  __SELFCHECK_COUNT__: function(){ return String(docnums.MEASURES.countSelfcheck()); },
  __MINICHECK_COUNT__: function(){ return String(docnums.MEASURES.countMinicheckSubprocess()); },
  __CORE_EXPORTS__:    function(){ return String(docnums.MEASURES.countCoreExports()); },
  __L1_TESTS__:        function(){ return String(docnums.MEASURES.countL1Tests()); }
};
function resolveAnchor(s){
  return String(s).replace(/__[A-Z0-9_]+__/g, function(tok){
    return Object.prototype.hasOwnProperty.call(ANCHOR_PLACEHOLDERS, tok)
      ? ANCHOR_PLACEHOLDERS[tok]()
      : tok;
  });
}

/* ============ 闸门 ============ */
/**
 * 🔴 **r71 · 性能优化：minicheck 的 DoD 103 要数「selfcheck 的断言数」**
 *   → 那个数只能靠**跑一遍 selfcheck** 拿到（要起子进程，实测 35 秒）。
 *   → 但 worker **本来就已经跑过一遍 selfcheck**（闸门判定需要它的成败）→
 *     那次的输出里就含断言数 → **把输出留下来、数出数字、传给 minicheck** →
 *     minicheck 里的 DoD 103 就不用再跑第二遍。
 *   ⚠️ **这不是缓存** —— 传的是**本次同一次运行、同一个副本**里的实际输出，
 *     源码变了这个值当场就变；拿不到就回退到原路径（起子进程）→ 行为不变。
 */
function countSelfcheckAsserts(out){
  // ⚠️ **口径必须与 `tools/docnums.js` 的 countSelfcheck 逐字一致**：
  //   数 `^ {2}[✓✗] ` 开头的行（两空格缩进），且**必须先确认子进程跑到了汇总**
  //   （没跑到汇总 = 这次实测不可用 → 不能当成「实测出 0 条」）。
  if (!/自检失败|全部自检通过/.test(out)) return null;
  return (out.match(/^ {2}[✓✗] /gm) || []).length;
}
function runMinicheck(dir, selfcheckCount){
  try{
    execFileSync(process.execPath, [path.join(dir, "tools", "minicheck.js")],
                 { cwd: dir, stdio: "pipe", timeout: 600000, encoding: "utf8",
                   env: Object.assign({}, process.env, {
                     MINICHECK_NO_SUBGATES: "1",
                     // ⚠️ **只在拿到实测值时才传** —— 传 undefined 会被当成字符串 "undefined"
                     //   → `docnums.js` 里的正则校验会拒掉它 → 自动回退到起子进程（安全）。
                     DOCNUMS_SELFCHECK_COUNT: (selfcheckCount === null || selfcheckCount === undefined)
                       ? "" : String(selfcheckCount)
                   }) });
    return { ok: true, out: "" };
  }catch(e){
    // ⚠️ **必须显式 `encoding:"utf8"`** —— 否则 `e.stdout` 是 **Buffer** →
    //   `(e.stdout || "") + (e.stderr || "")` 会变成 **Buffer + Buffer = 字符串 "[object Object][object Object]"**
    //   → 失败原因**全丢**（只看到「闸门变红」但不知道红在哪条断言）。
    return { ok: false, out: String(e.stdout || "") + String(e.stderr || "") };
  }
}
function runSelfcheck(dir){
  try{
    const out = execFileSync(process.execPath, [path.join(dir, "tools", "selfcheck.js")],
                 { cwd: dir, stdio: "pipe", timeout: 300000, encoding: "utf8" });
    // ⚠️ **成功时也要保留输出** —— 断言数要从里面数（见 countSelfcheckAsserts）。
    return { ok: true, out: out };
  }catch(e){
    return { ok: false, out: String(e.stdout || "") + String(e.stderr || "") };
  }
}
function runGates(dir, m){
  let ok = true, out = [];
  const sc = runSelfcheck(dir);
  if (!sc.ok) ok = false;
  out.push(sc.out);
  // ⚠️ 2026-11-02 迁移（T11）：与 mutation-check.js 的 runGates / costOf 同步改
  //   （三文件六处逐字一致；漏改 = 该文件上的变异静默漏跑第四闸，t11-check.js 收口）。
  const MINI_READS = ["project.config.json", ".gitignore", "docs/requirements/handoff.md",
                      "README.md", "docs/requirements/GLOSSARY.md", "tools/docnums.js",
                      "docs/requirements/expiry/prd.md", "docs/requirements/project/prd.md",
                      "docs/requirements/project/prototypes/ux-spec.md",
                      "docs/requirements/expiry/platform-risks.md", "docs/testing/L3真机验收清单.md",
                      "docs/requirements/expiry/requirements/F-01-首页.md",
                      "docs/requirements/expiry/requirements/F-02-添加与识别.md",
                      "docs/requirements/expiry/requirements/F-03-详情.md",
                      "docs/requirements/expiry/requirements/F-04-分类.md",
                      "docs/requirements/expiry/requirements/F-05-设置.md",
                      "docs/requirements/expiry/requirements/F-06-提醒.md",
                      "docs/requirements/expiry/requirements/F-07-数据持久化.md"];
  const needMini = m && (m.file === "*"
    || String(m.file).indexOf("miniprogram/") === 0
    || m.file === "tools/minicheck.js"
    || m.file === "docs/requirements/expiry/prd.md"
    || MINI_READS.indexOf(m.file) >= 0);
  if (needMini){
    // ⚠️ **selfcheck 失败时也要把它的输出传进去** —— 失败输出里同样有 ✓/✗ 行，
    //   断言**总数**（含失败项）是与成败无关的（口径见 docnums.js 的说明）。
    const scCount = countSelfcheckAsserts(sc.out);
    const mc = runMinicheck(dir, scCount);
    if (!mc.ok) ok = false;
    out.push(mc.out);
  }
  return { ok: ok, out: out.join("\n") };
}

/* ============ 产物可解析性体检 ============ */
function syntaxBroken(file, code){
  if (/\.json$/.test(file)){
    try { JSON.parse(code); } catch(e){ return "JSON 非法（" + String(e.message).slice(0, 60) + "）"; }
  } else if (/\.js$/.test(file)){
    try { new (require("vm").Script)(code, { filename: file }); }
    catch(e){ return "JS 语法错误（" + String(e.message).slice(0, 60) + "）"; }
  }
  return null;
}

/**
 * ⚠️ **跑单条变异** —— 返回结构化结果。
 * ⚠️ **不打印任何东西到 stdout**（并行时各 worker 输出会交错）→ 全部走返回值。
 */
function runOne(m, workRoot){
  const dir = path.join(path.resolve(workRoot), m.id);
  const r = { id: m.id, desc: m.desc, state: "missed", detail: "", brokenWhy: null };
  // ⚠️ **realDir 必须在 try 外声明** —— cloneTree 可能因「目标目录删不掉」而改用备用目录名，
  //   而 `finally` 里要清理的必须是**实际用的那个目录**（声明在 try 内 → finally 访问不到）。
  let realDir = dir;
  try{
    realDir = cloneTree(path.resolve(ROOT), dir) || dir;
    const f = path.join(realDir, m.file);
    const src = fs.readFileSync(f, "utf8");
    const from = m.raw ? m.from : resolveAnchor(m.from);
    const to = m.raw ? m.to : resolveAnchor(m.to);
    if (src.indexOf(from) < 0){
      r.state = "mismatch"; r.detail = "锚点失配"; return r;
    }
    const hits = src.split(from).length - 1;
    if (hits > 1 && !m.all){
      r.state = "mismatch"; r.detail = "锚点不唯一（" + hits + " 次）"; return r;
    }
    fs.writeFileSync(f, m.all ? src.split(from).join(to) : src.replace(from, to));
    r.brokenWhy = syntaxBroken(m.file, fs.readFileSync(f, "utf8"));
    const g = runGates(realDir, m);
      // 🔍 DEBUG: 输出捕获长度
      // 🔍 DEBUG: 输出捕获长度
    if (!g.ok){
      r.state = r.brokenWhy ? "caught-broken" : "caught";
      // ⚠️ **失败行可能带 ANSI 颜色码或缩进** → 先剥 ANSI 再取首条失败行
      // ⚠️ **失败行有三种格式，必须都认**（实测踩坑，2026-10-31）：
      //   ① `  ✗ <断言名> → <消息>`   —— 逐条断言时打印（selfcheck / minicheck 的 check()）
      //   ② `   - <断言名> → <消息>`  —— **汇总段**打印（selfcheck 末尾的 failures.forEach）
      //   ③ `❌ 自检失败 N 项：`       —— 汇总段的抬头
      //   ⚠️ **只认 ① 会漏掉真正有用的信息** —— 失败明细在 **②** 里，
      //   而 ① 那行有时被输出流截断 → 结果 detail 永远是「没解析到」。
      const stripAnsi = t => String(t).replace(/\u001b\[[0-9;]*m/g, "");
      const raw = stripAnsi(g.out).split("\n");
      const failA = raw.filter(l => l.trim().startsWith("✗"));
      const failB = raw.filter(l => /^\s+-\s+/.test(l));
      const picks = failA.length ? failA : failB;
      const line = (picks[0] || "").trim();
      r.detail = line.replace(/^✗\s*/, "").replace(/^-\s+/, "").slice(0, 140);
      // ⚠️ **没抓到失败行时不要留空** —— 空 detail 会让汇总行看着像「抓到了但没信息」
      if (!r.detail) r.detail = "(闸门变红，但未解析到失败行摘要)";
      if (!r.detail) r.detail = "(闸门变红，但未解析到失败行摘要)";
    } else {
      r.state = "missed"; r.detail = "目标守卫没红";
    }
    return r;
  }catch(e){
    r.state = "error"; r.detail = String(e && e.message ? e.message : e).slice(0, 160);
    return r;
  }finally{
    // ⚠️ **每个变体目录用完即删**（N 个变体全留着 = 峰值 N×97MB → ENOSPC）
    try{ fs.rmSync(realDir, { recursive: true, force: true }); }catch(e){}
  }
}

/* ============ worker 入口 ============ */
if (process.env.MUTATION_WORKER === "1"){
  /**
   * 🔴 **r71 · 第七轮：结果 JSON 必须用「同步写」** —— 否则**整轮变异的结果全丢**。
   * ---------------------------------------------------------------------------
   * **症状（实测，2026-10-31）**：并行跑时
   *   - ✅ 逐条进度（worker 的 **stderr**）全部到达
   *   - ❌ 主进程的 `✓ Mxxx 变异被抓到` 一条都没有
   *   - ❌ 四本账汇总段整段缺失
   *   - ⚠️ 退出码却是 **0**（看起来「跑完了」）
   * → 主进程**卡在** `await new Promise(resolve => w.child.on("close", resolve))`
   *   → 事件循环耗尽 → **自然退出（码 0）** → 6113 行的结果合并循环**从未执行**。
   *
   * **根因（一步步实测出来的，不是猜的）**：
   *   1. worker 用 `process.stdout.write(...)` 写结果 JSON → stdout 在 pipe 上是**异步写**；
   *   2. 写完后 `process.stdin` 的 `end` 回调返回 → **事件循环里没有活跃 handle** →
   *      Node **自然退出** → **未 flush 的 stdout 缓冲被丢弃** → **结果 JSON 一个字节都没到**；
   *   3. 更致命的是：**stdout 流因为没 flush 而不关闭** → worker 的 stdout pipe 一直开着 →
   *      **`close` 事件永不触发**（`close` 要求**所有** stdio 流都关闭）→
   *      主进程那个 `await` **永远挂起**。
   *   4. 主进程事件循环耗尽 → 自然退出 → **退出码 0**（不是 1）→ 「看起来跑完了」。
   *
   * ⚠️ **决定性实验**（`spawn` + 监听 `close`）：
   *   ```
   *   [3s 后] close 事件来过没有: false | 已收字节: 0
   *   ```
   *   → 同一份 worker 用 `spawnSync` 跑就能收到 → 差别只在**异步等 vs 同步等**。
   *
   * ✅ **修法**：结果 JSON 改用 `fs.writeSync(1, ...)` **同步写**（fd 1）。
   *   - 同步写返回前数据已交给操作系统 → **绝不丢**；
   *   - stdout pipe 随即关闭 → **`close` 事件正常触发** → 主进程的 `await` 正常返回。
   *
   * ⚠️ **不要改回 `process.stdout.write`** —— 进度行（stderr）保持 `process.stderr.write` 即可
   *   （stderr 在 Node 里是**同步写**，本来就安全）。
   */
  const outResult = function(s){
    try{ fs.writeSync(1, s); }
    catch(e){ try{ process.stdout.write(s); }catch(e2){} }
  };
  // ⚠️ **worker 从 stdin 读「变异清单 JSON」**（避免命令行长度限制 + 避免 shell 转义）
  let raw = "";
  process.stdin.setEncoding("utf8");
  process.stdin.on("data", d => { raw += d; });
  process.stdin.on("end", function(){
    let payload = null;
    try{ payload = JSON.parse(raw); }catch(e){}
    if (!payload || !Array.isArray(payload.mutations)){
      outResult(RESULT_MARK + JSON.stringify({ error: "worker 收到非法载荷" }) + "\n");
      process.exit(2);
    }
    const workRoot = payload.workRoot;
    // ⚠️ **沙箱 broker 会拒绝「对已存在目录再 mkdir」**（即使 recursive:true）→
    //   → **先试再建，失败不致命**（目录已存在 = 正是我们要的状态）。
    try{ fs.mkdirSync(workRoot, { recursive: true }); }catch(e){}
    const results = [];
    for (const m of payload.mutations){
      const r = runOne(m, workRoot);
      results.push(r);
      // ⚠️ **进度打到 stderr**（stdout 留给结果 JSON → 不交错）
      process.stderr.write("[" + results.length + "/" + payload.mutations.length + "] " +
        r.id + " " + r.state + "\n");
    }
    // 🔴 **同步写**（不是 `process.stdout.write`）—— 见上方 outResult 的注释：
    //   异步写会在 worker 自然退出时被丢弃 → 结果全丢 + `close` 事件永不触发。
    outResult(RESULT_MARK + JSON.stringify({ results: results }) + "\n");
  });
}
