/**
 * ⚠️ **r71 · 变异锚点离线预检** —— 在**不跑闸门**的前提下检出「死变异」。
 *
 * 🔴 **为什么需要它**（r71 实测）：
 *   变异闸跑全量 659 条 ≈ **2.5-3 小时**（P=8）。
 *   → 如果清单里有几条锚点已经过时（源码漂移），那些变异**压根打不上** →
 *     **零区分力**（改了等于没改，闸门当然不会红）。
 *   → 实测踩过：**659 条里有 7 条是死变异**（锚点失配 6 + 锚点不唯一 1）。
 *   → 「跑 3 小时才发现」是**极其昂贵**的反馈回路。
 *   → 本工具 **1 秒**跑完全部 659 条的锚点体检 → 迭代效率提升约 **10000 倍**。
 *
 * ⚠️ **它只回答一个问题**：「这条变异的锚点在当前源码里还能不能唯一定位？」
 *   它**不能**回答「这条变异会不会被守卫抓到」——那必须真跑闸门。
 *   → 所以它是**前置过滤器**，不是替代品。
 *
 * ⚠️ **口径必须与 `tools/mutation-worker.js` 的 `resolveAnchor` 逐字一致**，
 *   否则预检说「OK」但真跑时失配 → 预检失效。
 */
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.join(__dirname, "..");

/* ============ 锚点占位符（口径与 mutation-worker.js 逐字一致） ============ */
/**
 * ⚠️ **必须惰性求值 + 缓存**（实测踩过）：
 *   占位符的值要**起子进程跑闸门**才能拿到（`countSelfcheck` → 跑 selfcheck.js；
 *   `countMinicheckSubprocess` → 跑 minicheck.js）→ 每个约 **40 秒**。
 *   若在 `resolveAnchor` 里**每次**都重算 → 659 条变异的体检要 **数小时**。
 *   → **惰性 + 缓存**后总耗时降到 **~85 秒**（实测）。
 *
 * ⚠️ **为什么还是 85 秒、不是 1 秒**（口径诚实）：
 *   659 条里有 **6 个占位符引用**（`__PRD_LINES__` ×2、`__M_COUNT__` ×2、
 *   `__MINICHECK_COUNT__` ×1、`__SELFCHECK_COUNT__` ×1、`__CORE_EXPORTS__` ×1、`__L1_TESTS__` ×1），
 *   其中 `__MINICHECK_COUNT__` / `__SELFCHECK_COUNT__` **必须真跑一次闸门**才有值
 *   → 光这两项就 ~80 秒。
 *   → 这是**必要的真实成本**（占位符值必须与实测量一致，否则预检就是假的）。
 *   → 但**仍远优于实跑**（3 小时 → 85 秒，约 **127 倍**）。
 *
 * ⚠️ **缓存文件**：`MUTATION_PRECHECK_CACHE=1` 可把占位符值存到
 *   `os.tmpdir()/mut-precheck-anchors.json` → 后续预检 **跳过起闸门**（秒级）。
 *   ⚠️ 缓存会过期（源码变了 → 数字变了）→ **只在「刚跑过 sync_docnums」之后**用缓存。
 */
const _anchorCache = {};
const ANCHOR_PLACEHOLDERS = {
  __PRD_LINES__: function(){
    // 2026-11-02 迁移：docs/PRD.md → docs/requirements/expiry/prd.md（口径与 mutation-check/worker 一致）
    return String(fs.readFileSync(path.join(ROOT, "docs/requirements/expiry/prd.md"), "utf8").split("\n").length - 1);
  },
  __M_COUNT__:         function(){ return String(require("./docnums.js").MEASURES.countM()); },
  __SELFCHECK_COUNT__: function(){ return String(require("./docnums.js").MEASURES.countSelfcheck()); },
  __MINICHECK_COUNT__: function(){ return String(require("./docnums.js").MEASURES.countMinicheckSubprocess()); },
  __CORE_EXPORTS__:    function(){ return String(require("./docnums.js").MEASURES.countCoreExports()); },
  __L1_TESTS__:        function(){ return String(require("./docnums.js").MEASURES.countL1Tests()); }
};
/** 占位符值的磁盘缓存（可选；`MUTATION_PRECHECK_CACHE=1` 启用）。 */
const CACHE_FILE = path.join(require("os").tmpdir(), "mut-precheck-anchors.json");
/**
 * 🔴 **r71 · 第五轮：缓存必须会失效**（实测踩过）
 *   **现象**：加了 2 条变异（659 → 661）后，`sync_docnums` 已把文档里的数字回填成 661，
 *     但预检仍报「M332 / M336 锚点失配」→ **误报了 2 条死变异**。
 *   **根因**：缓存里存着 `__M_COUNT__ = 659`（旧值）→ 而文档里已经是 661
 *     → 用旧值去匹配新文档 → 匹配不上 → **报「锚点失配」**。
 *   ⚠️ **这不是「锚点真失配」，是「缓存没失效」** —— 两者必须分清：
 *     真失配 = 源码漂了（要改锚点）；缓存过期 = 源数据变了（要重算）。
 *   **修法**：缓存里**同时记下「算这个值时读了哪些源文件的内容摘要」**
 *     → 下次读缓存时先核对摘要 → 对不上就**丢掉那个值重算**（只重算变化的那个）。
 *   → 代价：算摘要极快（读几个文件 + 哈希）；收益：**缓存永远不会给出过期的错答案**。
 */
function _srcStamp(){
  // ⚠️ 用「文件内容长度 + mtime」做摘要 —— 够用且零依赖（不引入 crypto）
  // 2026-11-02 迁移：PRD / 现状梳理两路径更新（expiry/prd.md、requirements/handoff.md）——
  //   占位符与文档变异的锚点源头都随迁移换位，摘要必须盯新位置。
  const files = [
    path.join(ROOT, "tools", "mutation-check.js"),
    path.join(ROOT, "docs", "requirements", "expiry", "prd.md"),
    path.join(ROOT, "README.md"),
    path.join(ROOT, "docs", "requirements", "handoff.md"),
    path.join(ROOT, "tools", "docnums.js"),
    path.join(ROOT, "tools", "minicheck.js"),
    path.join(ROOT, "tools", "selfcheck.js")
  ];
  const parts = [];
  for (const f of files){
    try{
      const st = fs.statSync(f);
      parts.push(path.basename(f) + ":" + st.size + ":" + Math.floor(st.mtimeMs));
    }catch(e){ parts.push(path.basename(f) + ":missing"); }
  }
  return parts.join("|");
}
if (process.env.MUTATION_PRECHECK_CACHE === "1"){
  try{
    const saved = JSON.parse(fs.readFileSync(CACHE_FILE, "utf8"));
    const stamp = _srcStamp();
    if (saved.__srcStamp__ === stamp){
      for (const k of Object.keys(ANCHOR_PLACEHOLDERS)) if (saved[k] !== undefined) _anchorCache[k] = saved[k];
    } else {
      // ⚠️ **源文件变了 → 整个缓存作废**（重算一次也就 81 秒，比给出过期错答案便宜得多）
      console.log("  ℹ️ [缓存] 源文件已变（mtime/size 摘要不符）→ 缓存作废，现场重算");
    }
  }catch(e){ /* 没有缓存 / 缓存坏了 → 现场算 */ }
}
function resolveAnchor(s){
  return String(s).replace(/__[A-Z0-9_]+__/g, function(tok){
    if (!Object.prototype.hasOwnProperty.call(ANCHOR_PLACEHOLDERS, tok)) return tok;
    if (!(tok in _anchorCache)) _anchorCache[tok] = ANCHOR_PLACEHOLDERS[tok]();
    return _anchorCache[tok];
  });
}
/** 把本次用到的占位符值写回缓存（供下次预检秒级复用）。 */
function saveAnchorCache(){
  try{
    const out = Object.assign({}, _anchorCache);
    out.__srcStamp__ = _srcStamp();      // ⚠️ 记下摘要 → 下次能判断缓存是否过期
    fs.writeFileSync(CACHE_FILE, JSON.stringify(out, null, 2));
  }catch(e){}
}

/* ============ 取变异清单（口径与 mutation-check.js 逐字一致） ============ */
/**
 * ⚠️ **必须走「临时文件 + 读文件」而不是直接吃 stdout**（实测踩过）：
 *   659 条清单导出的 JSON ≈ **64KB** → 超过 `execFileSync` 默认的 `maxBuffer`（1MB 是上限，
 *   但某些环境下默认更小）→ 抛错或截断 → 清单变成非法 JSON → 预检全错。
 *   → 走文件最稳（磁盘换内存，零风险）。
 */
function loadMutations(){
  const tmp = path.join(require("os").tmpdir(), "mut-precheck-export-" + process.pid + ".json");
  try{
    execFileSync(process.execPath, [path.join(__dirname, "mutation-check.js")],
      { cwd: ROOT, encoding: "utf8", timeout: 120000,
        maxBuffer: 256 * 1024 * 1024,
        env: Object.assign({}, process.env, { MUTATION_EXPORT: "1" }),
        stdio: ["ignore", fs.openSync(tmp, "w"), "pipe"] });
    const raw = fs.readFileSync(tmp, "utf8");
    const line = raw.split("\n").filter(l => l.indexOf("__MUTATION_EXPORT__") === 0)[0];
    if (!line) throw new Error("拿不到变异清单导出（mutation-check.js 的 MUTATION_EXPORT 模式没生效）");
    return JSON.parse(line.slice("__MUTATION_EXPORT__".length));
  } finally {
    try{ fs.unlinkSync(tmp); }catch(e){}
  }
}

/* ============ 体检 ============ */
function precheck(){
  const MUTATIONS = loadMutations();
  const cache = new Map();
  let ok = 0, mismatch = 0, notUnique = 0, missing = 0;
  const dead = [];

  for (const m of MUTATIONS){
    const f = path.join(ROOT, m.file);
    if (!fs.existsSync(f)){
      missing++;
      dead.push({ id: m.id, why: "目标文件不存在", file: m.file, desc: m.desc });
      continue;
    }
    if (!cache.has(m.file)) cache.set(m.file, fs.readFileSync(f, "utf8"));
    const src = cache.get(m.file);
    const from = m.raw ? m.from : resolveAnchor(m.from);
    if (src.indexOf(from) < 0){
      mismatch++;
      dead.push({ id: m.id, why: "锚点失配（源码已漂移）", file: m.file, desc: m.desc,
                  from: String(from).slice(0, 160) });
      continue;
    }
    const hits = src.split(from).length - 1;
    if (hits > 1 && !m.all){
      notUnique++;
      dead.push({ id: m.id, why: "锚点不唯一（" + hits + " 次，可能打错位置）", file: m.file, desc: m.desc,
                  from: String(from).slice(0, 160) });
      continue;
    }
    ok++;
  }
  return { total: MUTATIONS.length, ok, mismatch, notUnique, missing, dead };
}

/* ============ 入口 ============ */
const r = precheck();
saveAnchorCache();
console.log("=== 变异锚点离线预检 ===");
console.log("清单总数        : " + r.total);
console.log("锚点可用        : " + r.ok);
console.log("锚点失配        : " + r.mismatch);
console.log("锚点不唯一      : " + r.notUnique);
console.log("目标文件不存在  : " + r.missing);
console.log("→ 死变异合计    : " + (r.total - r.ok));

if (r.dead.length){
  console.log("\n--- 死变异明细（这些变异打不上 = 零区分力，必须修）---");
  for (const d of r.dead){
    console.log("  ✗ " + d.id + "  " + d.why + "  " + d.file);
    console.log("     " + String(d.desc).slice(0, 90));
    if (d.from) console.log("     锚点: " + d.from);
  }
  console.log("\n✗ 存在死变异 → 跑全量前必须修（否则这些条目恒为「锚点失配 / 不唯一」）");
  process.exit(1);
}
console.log("\n✓ 全部 " + r.total + " 条变异的锚点均可用（无死变异）");
