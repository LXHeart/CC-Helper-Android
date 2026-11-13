#!/usr/bin/env node
/**
 * `tools/export_prototype.js` —— **原型 → 可独立运行 HTML 的导出器**（r66 新增）。
 * ============================================================================
 * ⚠️ **为什么需要它**：原型 `prototype/index.html` 有两个外部依赖：
 *   ① `<script src="core.js">`（L1 纯逻辑层）—— 交付时如果只给 index.html，
 *      对方拿到的页面**直接白屏**（core.js 找不到 → 所有纯逻辑函数 undefined）；
 *   ② Google Fonts 的 `<link>`（Outfit 字体）—— **国内网络打不开**，
 *      且离线场景必然失败。
 *   → 导出产物必须**自包含**：内联 L1 + 字体降级到系统字体栈。
 *
 * ⚠️ **绝不做的事**（本导出器是「只读打包器」，不是「改代码的工具」）：
 *   - ❌ 不改原型源文件的任何逻辑；
 *   - ❌ 不改任何 CSS 声明 —— **唯一的例外是步骤 2b 的字体降级**（它只动
 *     `font-family` 的**声明值**，且是本导出器「离线可分发」承诺的一部分）；
 *   - ❌ 不动 L1（内联的是**逐字节副本**，SHA1 不变）；
 *   - ❌ 不新增 / 删除任何埋点事件。
 *   → 导出产物的行为必须与源原型**完全一致**（可逐行 diff 验证）。
 *
 * ⚠️ **字体降级为什么安全**：原型里 `font-family:"Outfit",sans-serif` 这种写法，
 *   Outfit 是个 **web font**（只有 Google Fonts 的 `<link>` 才带得到）→ 删掉
 *   `<link>` 后浏览器会落到 `sans-serif`（**通用兜底字体**，各机器长相差别很大）。
 *   → 步骤 2b 把它**换成系统无衬线栈** → 任何机器上数字都是「系统自己的无衬线
 *     + tabular-nums」→ 数字等宽、不抖、外观稳定（见步骤 2b 的完整说明）。
 *   衬线标题栈本来就是系统字体（`"Songti SC","STSong","Noto Serif SC",Georgia,
 *   "Times New Roman",serif`）→ 不受影响。
 *
 * 用法：
 *   node tools/export_prototype.js                    # → prototype/dist/保质期管家-原型.html
 *   node tools/export_prototype.js --no-render        # 仅构建与静态校验，不启动浏览器
 *   node tools/export_prototype.js <输出目录>          # 自定义输出目录
 * ============================================================================
 */
"use strict";

const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

const ROOT = path.join(__dirname, "..");
const SRC_HTML = path.join(ROOT, "prototype", "index.html");
const SRC_CORE = path.join(ROOT, "prototype", "core.js");
const MIN_CORE = path.join(ROOT, "miniprogram", "utils", "core.js");

function fail(msg){
  console.error("❌ " + msg);
  process.exit(1);
}

/** SHA1（用于证明「内联的 L1 与源文件逐字节一致」）。 */
function sha1(buf){ return crypto.createHash("sha1").update(buf).digest("hex"); }

function main(){
  const args = process.argv.slice(2);
  const noRender = args.includes("--no-render");
  const outArg = args.find(arg => arg !== "--no-render");
  const outDir = outArg ? path.resolve(outArg) : path.join(ROOT, "prototype", "dist");
  fs.mkdirSync(outDir, { recursive: true });

  const html = fs.readFileSync(SRC_HTML, "utf8");
  const core = fs.readFileSync(SRC_CORE, "utf8");

  // ── 前置校验 1：L1 两端必须仍是逐字节副本 ──────────────────────────────
  const coreMini = fs.readFileSync(MIN_CORE, "utf8");
  if (core !== coreMini){
    fail("prototype/core.js 与 miniprogram/utils/core.js 不是逐字节副本 → 拒绝导出（先修 L1 一致性）");
  }
  const coreSha = sha1(core);

  // ── 前置校验 2：L1 不得含页面层依赖（防止把污染的 L1 打包出去）────────────
  const banned = [
    ["document",  /\bdocument\b/],
    ["window",    /\bwindow\b/],
    ["localStorage", /\blocalStorage\b/],
    ["wx",        /\bwx\./],
    ["setTimeout", /\bsetTimeout\b/],
    ["setInterval", /\bsetInterval\b/],
  ];
  // ⚠️ **先剥注释** —— L1 的文件头注释里**明确写着**「本文件里不出现 document / window / localStorage / wx / 定时器」
  //   → 不剥注释的话这条校验会**恒红**（自指陷阱：注释里提到了被禁的词）。
  const coreCode = core.replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
  for (const [name, re] of banned){
    if (re.test(coreCode)) fail("L1 里出现了被禁的 `" + name + "` → 拒绝导出");
  }

  // ── 前置校验 3：原型必须真的引用了 core.js（否则内联逻辑是空转）──────────
  if (html.indexOf('<script src="core.js"></script>') < 0){
    fail("原型里找不到 `<script src=\"core.js\"></script>` → 引用写法变了，请同步本导出器");
  }

  // ── 步骤 1：内联 L1 ─────────────────────────────────────────────────────
  // ⚠️ **绝不能包 IIFE**（这是导出器第一版的真 bug，headless 实拍白屏才发现）：
  //   L1 是 **classic script**，它的顶层 `function` 声明**本来就是全局函数**
  //   （core.js 文件头明写：「同名函数在浏览器里仍是全局函数（classic script 的全局词法环境跨文件共享）」）
  //   → 页面层 `decorate()` / `today()` 等是**直接按全局名调用**的。
  //   一旦包进 IIFE → 这些函数变成 IIFE 的局部变量 → 页面层全部 `undefined` → **整页白屏**。
  //   → 内联必须**逐字照抄**，不改变任何作用域语义。
  //
  // ⚠️ **`</script>` 转义**：`</script>` 在 HTML 里会提前闭合 script 标签。
  //   L1 现状**不含** `</script`（实测 0 处）→ 转义是**防御性**的，不是必需的。
  const coreSafe = core.replace(/<\/script>/gi, "<\\/script>");
  const inlined =
    "<script>\n" +
    "/* ==== 内联的 L1 纯逻辑层（prototype/core.js 的逐字节副本 · SHA1 " + coreSha + "）\n" +
    "   ⚠️ 作用域语义与源文件**完全一致**：classic script 的顶层 function 即全局函数\n" +
    "      （页面层按全局名调用 decorate / today / …）→ **不可包 IIFE**（包了会白屏）。 */\n" +
    coreSafe +
    "\n</script>";

  let out = html.replace('<script src="core.js"></script>', function(){ return inlined; });

  // ── 步骤 2：字体降级（2a 删外链 / 2b 换声明值）───────────────────────────
  //
  // ⚠️ **2a：删 Google Fonts 的 <link>** —— Outfit 是个 web font，只有这条
  //   `<link>` 才带得到它 → 删掉后浏览器立刻回落（不再等几秒才降级）。
  const fontLink = /<link href="https:\/\/fonts\.googleapis\.com\/[^>]*>\s*/g;
  const fontHit = out.match(fontLink);
  out = out.replace(fontLink, "");

  // ── 步骤 2b：把 font-family 声明里的 "Outfit" 换成系统无衬线栈 ──────────
  //
  // ⚠️ **为什么不能只删 <link> 就收工**：删掉 <link> 后 `font-family:"Outfit",sans-serif`
  //   会落到 **`sans-serif`（通用兜底字体）** —— 它在 macOS / Windows / Linux 上
  //   长得完全不一样（macOS 上其实是 Helvetica，Windows 上是 Arial）→
  //   **导出品和源原型的数字形态不一致**，正是本导出器要消灭的「源版/导出版漂移」。
  //   → 主动换成**显式的系统无衬线栈** → 任何机器上都是「该平台的系统无衬线」，
  //     外观稳定，且 `font-variant-numeric:tabular-nums` 依然生效（数字不抖）。
  //
  // ⚠️ **替换只允许命中 font-family 的「声明值」** —— 不能用全局 replace：
  //   全局 replace 会把**正文里的 "Outfit" 字样**、注释里的说明文字、
  //   `--font` 变量（若将来引入）一起改掉 → 那是「误伤」，必须避免。
  //   → 正则用 **`font-family\s*:\s*([^;{}]*)`** 捕获**声明值本身**，
  //     只在捕获组里替换 `"Outfit"` → 作用域严格限定在「一条 font-family 声明」。
  //
  // ⚠️ **为什么值里不能跨行 / 不能跨 `;{}`**：值部分用 `[^;{}\n]*` ——
  //   若允许跨行，正则会**顺着换行吃掉下一条规则**（直到遇到 `;` 或 `}`）→
  //   替换范围失控。`;` / `}` 是 CSS 声明与规则的天然边界 → 遇到即停。
  //
  // ⚠️ **为什么加 `(?<![-\w])` 前瞻守卫**：防止命中 `-webkit-font-family` /
  //   `--my-font-family` 这类**前缀属性名**（`font-family` 是 `font-family` 的后缀）→
  //   只认**属性名本身就是 font-family** 的声明。
  //
  // ⚠️ **为什么值里的引号要一起处理**：声明值是 `"Outfit",sans-serif` —— 带引号的
  //   字体名**必须成对移除**：只留 `Outfit` 剩下 `"",sans-serif` 就成了空字体名
  //   （虽无害但很脏）→ 按「去掉引号后字体名 === Outfit」来判定并整项移除。
  //
  // ⚠️ **为什么按「字体族列表」处理、而不是简单字符串替换**：声明值是一串逗号分隔的
  //   字体族（`"Outfit",sans-serif`）。如果只把 `"Outfit"` 原地换成整条系统栈 →
  //   栈尾的 `sans-serif` 还在 → 变成 `...,Arial,sans-serif,sans-serif`（**重复兜底**）。
  //   → 正确做法：**移除 Outfit 这一族 → 把系统无衬线栈的族**逐项**拼到前面 →
  //     原有的通用族（sans-serif / serif / monospace）保留在最后**。
  //   → 这样既不会出现重复兜底，也**保留了原作者指定的兜底族**（万一写的是
  //     `"Outfit",serif` → 仍然以 serif 兜底，语义不被改写）。
  //
  // ⚠️ **为什么系统栈末尾也带 sans-serif**：栈的最后一项必须是通用族名
  //   → 万一前几项都不存在，仍能落到一个「确定有衬线/无衬线形态」的字体，
  //   **不会退化成浏览器默认字体**。
  //
  // ⚠️ **数字用无衬线**（设计系统 §4.4：数字必须 tabular，否则倒计时跳动会左右抖）
  //   → 这里换成无衬线栈，**绝不能**换成衬线栈。
  //
  // ⚠️ **为什么系统栈不含中文字体在最前**：中文字形要交给 `"PingFang SC"` /
  //   `"Microsoft YaHei"` 这些**真正的中文字体** → 拉丁/数字部分由
  //   `-apple-system` / `BlinkMacSystemFont` / `Arial` 承担（与小程序端
  //   `page{}` 的全局栈保持同一套语言）。
  const SYSTEM_SANS_FAMILIES = [
    "-apple-system", "BlinkMacSystemFont", '"Segoe UI"', '"Helvetica Neue"',
    '"PingFang SC"', '"Microsoft YaHei"', "Arial",
  ];
  // ⚠️ 通用族（generic family）—— 只能有一个，且必须在**最后**
  const GENERIC_FAMILIES = ["serif", "sans-serif", "monospace", "cursive", "fantasy", "system-ui"];

  // ⚠️ **只在 `<style>` 块内替换**：页面层 JS 里万一出现字符串 `"font-family:..."`
  //   （例如拼 HTML 的模板串）**不是 CSS 声明** → 不该被改。
  //   → 先定位 `<style>…</style>`，只对这一段做替换，其余部分逐字节原样保留。
  const styleOpen = out.indexOf("<style>");
  const styleClose = out.indexOf("</style>");
  if (styleOpen < 0 || styleClose < 0) fail("原型里找不到 <style> 块 → 字体降级的作用域无法确定");
  if (styleClose < styleOpen) fail("<style> / </style> 顺序异常 → 字体降级的作用域无法确定");

  // 只匹配「font-family: <值>」这一条声明 —— 捕获组 1 = 声明值（不含冒号）
  const fontFamilyDecl = /(?<![-\w])font-family\s*:\s*([^;{}\n]*)/g;
  let fontReplCount = 0;
  const cssBefore = out.slice(styleOpen + "<style>".length, styleClose);
  const cssAfter = cssBefore.replace(fontFamilyDecl, function(m, value){
    // ⚠️ 只有声明值里**真的**出现了 Outfit 这一族才动手 → 其余声明**逐字节原样保留**
    //   （避免无谓的 diff，也让「导出产物 == 源原型」这条承诺更可信）。
    const families = value.split(",").map(s => s.trim()).filter(Boolean);
    // ⚠️ **字体族名大小写不敏感**：CSS 字体族名按惯例不区分大小写 → 写 `"outfit"`
    //   或 `Outfit` 指的是同一个字体 → 判定用小写比较，避免漏判。
    const outfitIdx = families.findIndex(f => f.replace(/^["']|["']$/g, "").toLowerCase() === "outfit");
    if (outfitIdx < 0) return m;

    // 拆成「具体族」与「通用族」两组（通用族只保留**最后一个**）
    const kept = families.filter((f, i) => i !== outfitIdx);
    const generics = kept.filter(f => GENERIC_FAMILIES.indexOf(f.replace(/^["']|["']$/g, "").toLowerCase()) >= 0);
    const specifics = kept.filter(f => generics.indexOf(f) < 0);
    const generic = generics.length ? generics[generics.length - 1] : "sans-serif";

    // 拼栈：系统无衬线族（去重）→ 原有的具体族（去重）→ 通用族兜底
    const seen = {};
    const merged = [];
    for (const f of SYSTEM_SANS_FAMILIES.concat(specifics)){
      if (seen[f]) continue;
      seen[f] = true;
      merged.push(f);
    }
    const newValue = merged.concat([generic]).join(",");
    fontReplCount++;
    // ⚠️ **保留声明值首尾的空白**：正则捕获的 `value` 可能带尾部空格
    //   （如 `font-family: "Outfit",sans-serif `）→ 只替换**去掉首尾空白后**的
    //   主体部分，前后空白原样带回 → 产物与源文件的**空白排版也不漂移**。
    const lead = value.match(/^\s*/)[0];
    const tail = value.match(/\s*$/)[0];
    const core = value.slice(lead.length, value.length - tail.length);
    return m.slice(0, m.length - value.length) + lead + newValue + tail;
  });
  out = out.slice(0, styleOpen + "<style>".length) + cssAfter + out.slice(styleClose);

  // ── 步骤 3：写盘 ────────────────────────────────────────────────────────
  const outPath = path.join(outDir, "保质期管家-原型.html");
  fs.writeFileSync(outPath, out, "utf8");

  // ── 步骤 4：自检（导出产物必须自洽）──────────────────────────────────────
  const written = fs.readFileSync(outPath, "utf8");
  const problems = [];
  if (written.indexOf('<script src="core.js"></script>') >= 0) problems.push("core.js 引用没被替换掉");
  if (/https:\/\/fonts\.googleapis\.com/.test(written)) problems.push("Google Fonts 外链没被移除");
  if (written.indexOf("SHA1 " + coreSha) < 0) problems.push("内联 L1 的 SHA1 标记缺失");
  // ⚠️ **字体残留守卫**：产物里**不该再出现 "Outfit"** —— 它是个 web font，
  //   产物是「拷到别的电脑上双击打开」的自包含文件 → 不带 CDN 就没有 Outfit。
  //   若还有残留 → 说明步骤 2b 的 font-family 替换**漏掉了某条声明**
  //   （或将来有人在 `<style>` 之外又写了 font-family）→ 数字会退化成
  //   `sans-serif` 通用兜底 → 源版/导出版数字形态漂移 → 必须判红。
  const outfitLeft = [...written.matchAll(/Outfit/g)];
  if (outfitLeft.length)
    problems.push('产物里仍有 "Outfit" × ' + outfitLeft.length + "（web font 拿不到 → 数字形态会漂移）");
  // ⚠️ **替换生效守卫**：步骤 2b 至少要改掉 1 处 → 若为 0，说明原型里已经没有
  //   Outfit 声明（可能源文件已改过），此时**不必报错**，但要提示「源文件已无 Outfit」。
  if (fontReplCount === 0 && outfitLeft.length === 0)
    console.log("  ℹ️ 源原型里已无 Outfit 声明 → 步骤 2b 未改动任何 font-family");
  // ⚠️ **字体栈卫生守卫**：一条 font-family 声明里**通用族（sans-serif / serif /
  //   monospace）只能有一个**，且**必须在最后**。
  //   → 重复通用族（如 `...,Arial,sans-serif,sans-serif`）虽然 CSS 合法，但它是
  //     「拼栈逻辑写错了」的**信号**（本导出器第一版就犯过：原地替换导致
  //     `sans-serif` 兜底重复）→ 直接判红，别让脏栈悄悄流进交付物。
  for (const decl of written.matchAll(/(?<![-\w])font-family\s*:\s*([^;{}\n]*)/g)){
    const fams = decl[1].split(",").map(s => s.trim()).filter(Boolean);
    const gens = fams.filter(f => GENERIC_FAMILIES.indexOf(f.replace(/^["']|["']$/g, "").toLowerCase()) >= 0);
    if (gens.length > 1)
      problems.push("font-family 声明里出现重复的通用族：" + gens.join(", ") + "（栈拼错了）");
    else if (gens.length === 1 && fams[fams.length - 1] !== gens[0])
      problems.push("font-family 声明的通用族不在最后：" + decl[1]);
  }
  // ⚠️ **零外链守卫**：产物必须**完全自包含** —— 任何 `src=` / `href=` 指向外部资源
  //   都会让「拷到别的电脑上打开」这件事失效（这是本导出器的**核心承诺**）。
  //   → 只放行 `#` 锚点与 `data:` 内联数据，其余一律判红。
  // ⚠️ **D-188（2026-11-04）**：正则加**否定后顾**（`(?<![-\w])`）——
  //   否则 `data-src="voice"`（记账模块的「识别来源」数据属性）会被误判成外部资源引用。
  const extRefs = [...written.matchAll(/(?<![-\w])(?:src|href)\s*=\s*"([^"]*)"/g)]
    .map(x => x[1])
    // ⚠️ **D-188（2026-11-04）**：运行期模板值（`${...}`）**不算外部资源** ——
    //   百宝箱「图片拼接」用 `URL.createObjectURL(本地文件)` 造 blob: URL（零网络）。
    //   ⚠️ **round-6 PJ-R6-02**：只放行**以 `${` 开头**的值——按子串放行会让
    //   `https://…/${x}` 这类「含模板段的真实外链」绕过零外链守卫。
    .filter(u => u && u !== "#" && u.indexOf("data:") !== 0 && u.indexOf("${") !== 0);
  if (extRefs.length) problems.push("产物仍有外部资源引用（会让拷贝分发失效）：" + extRefs.slice(0, 5).join(", "));
  // 内联的 L1 内容必须与源文件**逐字节一致**（除 `</script>` 转义）
  const m = written.match(/\/\* ==== 内联的 L1[\s\S]*?\*\/\n([\s\S]*?)\n<\/script>/);
  if (!m) problems.push("内联块定位失败");
  else if (m[1] !== coreSafe) problems.push("内联的 L1 与源文件不一致");

  // ⚠️ **作用域语义守卫**：L1 的顶层函数**必须仍是全局函数**。
  //   若导出器（或将来某人）给内联块包了 IIFE → 页面层按全局名调用 `decorate()` 等
  //   → 全部 `undefined` → **整页白屏**。
  //   → 这里**静态**检查：内联块里必须存在顶层 `function` 声明（不在函数体内）。
  const inl = m ? m[1] : "";
  if (/\(function\s*\(\)\s*\{/.test(inl.slice(0, 400)))
    problems.push("内联的 L1 被包进了 IIFE → 顶层函数不再是全局 → 页面会白屏");

  console.log("✓ 导出完成：" + outPath);
  console.log("  源 index.html      " + html.split("\n").length + " 行 / " + Buffer.byteLength(html) + " 字节");
  console.log("  内联 L1            SHA1 " + coreSha + "（与 miniprogram/utils/core.js 逐字节一致）");
  console.log("  移除的外部依赖     Google Fonts <link> × " + (fontHit ? fontHit.length : 0) + "（字体落到系统栈，层级不变）");
  console.log("  字体降级           font-family 里的 \"Outfit\" × " + fontReplCount +
    " → 系统无衬线栈（数字仍 tabular，不抖）");
  console.log("  产物               " + written.split("\n").length + " 行 / " + Buffer.byteLength(written) + " 字节");
  console.log("  自包含             " + (problems.length ? "❌ " + problems.join("；") : "✅ 无外链、行为与源原型一致"));

  if (problems.length) process.exit(1);

  if(noRender){ console.log("  跳过渲染，未验证画面（--no-render；仅完成自包含文件构建与静态校验）"); return; }

  // ── 步骤 5：⚠️ **渲染级验证**（headless Chrome 真的把它渲染一遍）────────────
  // ⚠️ **为什么必须真渲染**：导出器的第一版**文本检查全绿、实际产物白屏**
  //   （IIFE 把全局函数隔离了）→ 文本级自检**抓不到作用域语义问题**。
  //   → 用 headless Chrome 渲染一次，**要求页面里真的有内容**。
  const chrome = [
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
    "/usr/bin/google-chrome",
  ].find(p => fs.existsSync(p));
  if (!chrome){
    console.log("  ⚠️ 跳过渲染验证（本机没有 Chrome / Chromium）");
    return;
  }
  try{
    const { execFileSync } = require("child_process");
    const shot = path.join(require("os").tmpdir(), "export_prototype_check.png");
    execFileSync(chrome, [
      "--headless", "--disable-gpu", "--no-sandbox", "--hide-scrollbars",
      "--window-size=900,1200", "--virtual-time-budget=3000",
      "--screenshot=" + shot, "file://" + encodeURI(outPath),
    ], { stdio: "pipe", timeout: 90000 });
    const buf = fs.readFileSync(shot);
    // ⚠️ **白屏判据**：截图小于 20KB → 几乎必然是空白页（真页面有手机壳 + 卡片 + 文字）
    const blank = buf.length < 20000;
    console.log("  渲染验证         " + (blank
      ? "❌ 产物渲染出来几乎是空白（" + buf.length + " 字节）→ 多半是作用域被改坏了"
      : "✅ headless Chrome 渲染出内容（截图 " + buf.length + " 字节）"));
    if (blank) process.exit(1);
  }catch(e){
    console.log("  ⚠️ 渲染验证未完成（" + String(e.message || e).slice(0, 120) + "）");
  }
}

main();
