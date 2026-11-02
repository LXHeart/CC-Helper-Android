#!/usr/bin/env node
/**
 * B4 · 热区单位换算（rpx → px）—— 修 UX-A-05（禁 rpx）与 UX-A-06（320pt 窄屏仍需 ≥44pt）
 *
 * ## 口径（与第四闸 UX-A-05 完全一致）
 * 目标集合 = **可点类的尺寸声明**：
 *   - 可点类 = 某页 WXML 里带 `bindtap` / `catchtap` 的元素，或 `<input>`/`<textarea>`/`<switch>`/`<picker>`，
 *     它们**所有 class 的并集**；
 *   - `app.wxss` 用**全工程**可点类并集（它是全局基座）；页面 `.wxss` 只用**本页**的可点类；
 *   - 命中判定 = 选择器里**任一 class** 可点（与闸门 `r.cls.some(...)` 同）。
 *
 * ⚠️ **为什么不改图标/装饰的尺寸**：`.tick{width:36rpx}` 是**图标**不是热区 → 折成 px 或抬到 44px
 *   都是视觉回归。闸门的「可点类」口径天然把这类排除掉了。
 *
 * ## 换算基准
 * `750rpx = 375px`（设计稿基准屏）→ `1px = 2rpx`。
 * → `88rpx = 44px`、`100rpx = 50px`、`112rpx = 56px`、`116rpx = 58px`。
 * ⚠️ **与原型侧逐值吻合**：原型本来就是 px（`.chip{min-height:44px}` / `.btn-primary{56px}`
 *   / `.fab{58px}` / 危险按钮 `50px`）→ 折半后**两端一致**，不产生跨端视觉漂移。
 *
 * ## 低于下限的值
 * 折半后 < 44px 的（如 `72rpx = 36px`）→ **抬到 44px**（不是折半，否则仍不达标）。
 *
 * ## `line-height` 联动
 * 同块内 `line-height` 的 rpx 值 == 被改的 `height`/`min-height` 值 → 一并改，
 * 否则按钮文字会垂直偏移。
 *
 * 用法：`node tools/fix_hotzone_units.js [--dry]`
 */
const fs = require("fs");
const path = require("path");

const ROOT = path.resolve(__dirname, "..");
const DRY = process.argv.includes("--dry");
const MINI = path.join(ROOT, "miniprogram");

/** 折半后的热区下限（PRD §11 / DoD 39「热区 ≥ 44×44」）。 */
const MIN_HOTZONE = 44;

/* ---------------------------------------------------------------- 工具 */

function walk(dir, out) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p, out);
    else out.push(p);
  }
  return out;
}

/**
 * **带注释感知的 WXSS 块扫描** → 直接在**原文**上给出每个规则块的
 * `{ selStart, selEnd, bodyStart, bodyEnd, sel, body }`（注释内的内容不会被当成规则）。
 * ⚠️ **必须在原文上定位**（而不是「剥注释后再按序号对齐」）→ 注释里出现的 `{}` 会让序号错位。
 */
function scanBlocks(src) {
  const blocks = [];
  let i = 0;
  const n = src.length;
  let selStart = -1;       // 当前选择器的起始位置
  while (i < n) {
    const c = src[i], c2 = src.substr(i, 2);
    // ——— 注释 ———
    if (c2 === "/*") {
      const e = src.indexOf("*/", i + 2);
      i = (e < 0) ? n : e + 2;
      continue;
    }
    if (c2 === "//") {
      const e = src.indexOf("\n", i);
      i = (e < 0) ? n : e;
      continue;
    }
    if (c2 === "<!" && src.substr(i, 4) === "<!--") {
      const e = src.indexOf("-->", i);
      i = (e < 0) ? n : e + 3;
      continue;
    }
    // ——— 选择器 / 块 ———
    if (c === "{") {
      // 找配对的 `}`
      let depth = 1, j = i + 1;
      while (j < n && depth > 0) {
        const d = src[j], d2 = src.substr(j, 2);
        if (d2 === "/*") { const e = src.indexOf("*/", j + 2); j = (e < 0) ? n : e + 2; continue; }
        if (d2 === "//") { const e = src.indexOf("\n", j); j = (e < 0) ? n : e; continue; }
        if (d2 === "<!" && src.substr(j, 4) === "<!--") { const e = src.indexOf("-->", j); j = (e < 0) ? n : e + 3; continue; }
        if (d === "{") depth++;
        else if (d === "}") depth--;
        j++;
      }
      const bodyEnd = j - 1;                 // `}` 的位置
      // ⚠️ **选择器文本必须先剥注释** —— 否则注释里出现的 `.chip` / `.btn-ghost` 会被
      //   `selectorClasses` 当成真选择器 → 误命中可点类 → 改了不该改的块（假阳性）。
      const sel = stripComments(src.slice(selStart, i)).trim();
      const body = src.slice(i + 1, bodyEnd);
      blocks.push({ selStart, selEnd: i, bodyStart: i + 1, bodyEnd, sel, body });
      i = bodyEnd + 1;
      selStart = -1;
      continue;
    }
    if (c === "}") { i++; continue; }
    if (c === ";") { i++; selStart = -1; continue; }   // at-rule（如 `@media ...;`）
    // ⚠️ **只��非空白字符才能起选择器** —— 否则前一个块后面的换行/空格会先占住 `selStart`，
    //   导致下一个选择器的文本里**混进前置注释** → 注释里的 `.chip` 被当成真选择器（假阳性）。
    if (selStart < 0 && !/\s/.test(c)) selStart = i;
    i++;
  }
  return blocks;
}

/** 选择器 → class 列表（与闸门 `selectorClasses` 同）。 */
function selectorClasses(sel) {
  const out = [];
  for (const m of sel.matchAll(/\.([A-Za-z][\w-]*)/g)) out.push(m[1]);
  return out;
}

/** 剥注释（用于 WXML 扫描；与闸门同口径）。 */
function stripComments(src) {
  return src
    .replace(/\/\*[\s\S]*?\*\//g, " ")
    .replace(/<!--[\s\S]*?-->/g, " ")
    .replace(/(^|[^:"'\\])\/\/[^\n]*/g, "$1 ");
}

/**
 * 某页的可点 class 集合。
 * ⚠️ **表单控件本身也是热区**（`<input>` / `<textarea>` / `<switch>` / `<picker>` 点它聚焦）→ 必须算进去。
 */
function pageTapClasses(wxmlSrc) {
  const src = stripComments(wxmlSrc);
  const set = new Set();
  const re = /<([a-zA-Z][\w-]*)((?:[^<>"']|"[^"]*"|'[^']*')*)>/g;
  let m;
  while ((m = re.exec(src))) {
    const tag = m[1].toLowerCase();
    const attrs = m[2] || "";
    const tappable = /\b(bindtap|catchtap)\s*=/.test(attrs)
      || ["input", "textarea", "switch", "picker"].indexOf(tag) >= 0;
    if (!tappable) continue;
    const cm = /\bclass\s*=\s*"([^"]*)"/g;
    let c;
    while ((c = cm.exec(attrs))) {
      for (const k of c[1].split(/\s+/)) if (k) set.add(k);
    }
    const dm = /\{\{([\s\S]*?)\}\}/g;
    let d;
    while ((d = dm.exec(attrs))) {
      const lm = /'([^']*)'|"([^"]*)"/g;
      let l;
      while ((l = lm.exec(d[1]))) {
        const v = (l[1] !== undefined) ? l[1] : l[2];
        if (/^[A-Za-z][\w-]*$/.test(v)) set.add(v);
      }
    }
  }
  return set;
}

/* -------------------------------------------------- 1. 收集可点类并集 */

const allFiles = walk(MINI, []);
const wxssFiles = allFiles.filter(f => /\.wxss$/.test(f));
const wxmlFiles = allFiles.filter(f => /\.wxml$/.test(f));

const perPage = new Map();
const allTap = new Set();
for (const f of wxmlFiles) {
  const s = pageTapClasses(fs.readFileSync(f, "utf8"));
  perPage.set(f, s);
  for (const c of s) allTap.add(c);
}

if (allTap.size < 30) {
  console.error("只识别出 " + allTap.size + " 个可点 class（应 ≥30）→ WXML 解析失效，中止");
  process.exit(2);
}

/* ------------------------------------------- 2. 逐文件做 px 化（在原文本上做） */

/**
 * 把块体切成「代码段 / 注释段」交替的序列（保留每段在原文里的偏移）。
 * ⚠️ **为什么必须切分**：注释里常写着 `` `height:88rpx` ``（说明性文字）。
 *   直接在整块上用 `(?<=^|[;{])` 匹配 → 注释里的声明**匹配不上**（前面是 `*` 而不是 `;`/`{`）
 *   → **真声明被漏改**（实测 `.chip` / `.cselect` 都漏了）；
 *   而如果去掉 lookbehind → 注释里的**假声明**会被真改（把注释改坏）。
 *   → 只能「先切分、再只在代码段上匹配」。
 */
function splitCodeAndComments(body) {
  const segs = [];
  let i = 0;
  const n = body.length;
  let codeStart = 0;
  while (i < n) {
    const c2 = body.substr(i, 2);
    let end = -1;
    if (c2 === "/*") { const e = body.indexOf("*/", i + 2); end = (e < 0) ? n : e + 2; }
    else if (c2 === "//") { const e = body.indexOf("\n", i); end = (e < 0) ? n : e; }
    else if (c2 === "<!" && body.substr(i, 4) === "<!--") { const e = body.indexOf("-->", i); end = (e < 0) ? n : e + 3; }
    if (end < 0) { i++; continue; }
    if (i > codeStart) segs.push({ code: true, start: codeStart, end: i });
    segs.push({ code: false, start: i, end });
    i = end;
    codeStart = i;
  }
  if (codeStart < n) segs.push({ code: true, start: codeStart, end: n });
  return segs;
}

/** 一个选择器块里要改的声明 → [{prop, oldRpx, newPx}]（只在**代码段**上找） */
function planFor(body) {
  const hits = [];
  for (const seg of splitCodeAndComments(body)){
    if (!seg.code) continue;
    const chunk = body.slice(seg.start, seg.end);
    // ⚠️ 段首可能不是声明边界 → 用「前一个字符是 `;` / `{` / 段首」判定
    const dre = /(?<=^|[;{])(\s*)(min-height|height|min-width|width)\s*:\s*([0-9.]+)rpx/g;
    let d;
    while ((d = dre.exec(chunk))){
      const val = Number(d[3]);
      const half = val / 2;
      hits.push({ prop: d[2], oldRpx: val, newPx: half >= MIN_HOTZONE ? half : MIN_HOTZONE });
    }
  }
  return hits;
}

/**
 * 替换（**只改代码段**）。
 * ⚠️ 必须保留 `line-height` 联动，但**不能**把注释里的 `` `line-height:88rpx` `` 改了。
 */
function rewriteBody(body, hits) {
  const segs = splitCodeAndComments(body);
  const byVal = new Map();
  for (const h of hits) {
    const k = h.oldRpx;
    if (!byVal.has(k)) byVal.set(k, new Set());
    byVal.get(k).add(h.prop);
  }
  // 需要联动的 height 值集合
  const heightVals = new Set(hits.filter(h => h.prop === "height" || h.prop === "min-height").map(h => h.oldRpx));

  let out = "";
  for (const seg of segs) {
    const chunk = body.slice(seg.start, seg.end);
    if (!seg.code) { out += chunk; continue; }
    let nc = chunk;
    for (const h of hits) {
      const re = new RegExp("(?<![-\\w])" + h.prop + "\\s*:\\s*" + h.oldRpx + "rpx\\b", "g");
      nc = nc.replace(re, h.prop + ":" + h.newPx + "px");
    }
    for (const v of heightVals) {
      const newPx = v / 2 >= MIN_HOTZONE ? v / 2 : MIN_HOTZONE;
      const re = new RegExp("(?<![-\\w])line-height\\s*:\\s*" + v + "rpx\\b", "g");
      nc = nc.replace(re, "line-height:" + newPx + "px");
    }
    out += nc;
  }
  return out;
}

let total = 0;
const report = [];
const touchedFiles = new Set();

for (const f of wxssFiles) {
  const rel = path.relative(ROOT, f);
  const isApp = (rel === path.join("miniprogram", "app.wxss"));
  const ownWxml = f.replace(/\.wxss$/, ".wxml");
  const tcs = isApp ? allTap : (perPage.get(ownWxml) || new Set());
  if (!tcs.size) continue;

  const src = fs.readFileSync(f, "utf8");
  const blocks = scanBlocks(src);
  // 从后往前替换（避免偏移失效）
  const edits = [];
  for (const b of blocks) {
    if (!b.sel || b.sel.charAt(0) === "@") continue;
    const cls = selectorClasses(b.sel);
    if (!cls.some(c => tcs.has(c))) continue;
    const hits = planFor(b.body);
    if (!hits.length) continue;
    const nb = rewriteBody(b.body, hits);
    if (nb === b.body) continue;
    edits.push({ b, hits, nb });
  }
  if (!edits.length) continue;

  let out = src;
  for (const ed of edits.slice().reverse()) {
    out = out.slice(0, ed.b.bodyStart) + ed.nb + out.slice(ed.b.bodyEnd);
    total += ed.hits.length;
    touchedFiles.add(rel);
    report.push("  " + rel + "  " + ed.b.sel.replace(/\s+/g, " ") + "  " +
      ed.hits.map(h => h.prop + ":" + h.oldRpx + "rpx → " + h.newPx + "px").join("  "));
  }
  if (!DRY) fs.writeFileSync(f, out, "utf8");
}

console.log((DRY ? "【DRY】" : "【已写盘】") + "换算 " + total + " 处热区尺寸声明，覆盖 " + touchedFiles.size + " 个文件");
console.log(report.join("\n"));
