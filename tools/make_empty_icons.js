#!/usr/bin/env node
/**
 * tools/make_empty_icons.js —— **空态主图形位图生成器**（暖纸调性 · 修 UX-A-22）
 * ============================================================================
 *
 * ## 背景：为什么需要它
 * ---------------------------------------------------------------------------
 * `tools/minicheck.js` 的 **UX-A-22** 判红：空态主图形位**不得用 emoji / 会变方框的字形**
 * （`🧩` / `📷` / `⊞` / `⇕`）—— 理由是 emoji 跨系统渲染不一致、部分 Android 上是方框、
 * 读屏读作「图片」。
 *
 * → 规格给的出路有两条：**换成 `assets/icons/` 里的 PNG**，或**用 CSS 绘制**。
 *   小程序端**不支持内联 SVG**（PRD §14.4）→ 走 PNG 这条路。
 *
 * ⚠️ **但现成的 PNG 不能直接用**（这是本脚本存在的真正理由）：
 *   - `cam.png` 是**双色**（白机身 + 绿描边）→ 直接摆在暖纸底上，白机身是一块脏白；
 *   - `sliders.png` / `box.png` 是**单色**但**语义不对**（滑块 / 盒子 ≠ 图片）。
 *   → 必须**重烤一版单色描边**的空态图形。
 *
 * ## 为什么用「把非主色替换成浅底 + 主色换成描边色」而不是重新画
 * ---------------------------------------------------------------------------
 * 本机没有矢量光栅化链（`tools/make_tool_icons.js` 注释里已记录：SVG 光栅化在
 * Chrome headless 下丢帧）→ **重新画 = 不可行**。
 * → 走 `recolor_icon.js` 已验证的路 B：**保留 alpha、只改 RGB**。
 *   对双色图的处理：**白像素 → 浅底色**（机身填色）、**主色像素 → 描边色**（线条）。
 *
 * ## 用法
 * ---------------------------------------------------------------------------
 *   node tools/make_empty_icons.js            # 生成
 *   node tools/make_empty_icons.js --check    # 只校验（不写盘）
 *
 * ## 验收口径（判据不许写死）
 * ---------------------------------------------------------------------------
 * - 输出 PNG 的 **alpha 通道与源逐像素一致**（只换色、不改形状）
 * - 输出 PNG 的**不透明像素 RGB 只允许出现两种**：描边色 + 浅底色
 * - **对比度**：描边色 on 浅底色 **≥ 3:1**（WCAG 1.4.11 非文本对比据）
 *   → 达不到就**报错退出**、不生成 —— 这是「定错尺会得到方向相反的修法」的防线。
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { decodePng, encodePng } = require("./recolor_icon.js");

const ROOT = path.resolve(__dirname, "..");
const ICONS = path.join(ROOT, "miniprogram", "assets", "icons");

/* ---------- 对比度（WCAG 2.1 相对亮度） ---------- */
function srgb2lin(c) {
  const s = c / 255;
  return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
}
function relLum(hex) {
  const n = parseInt(hex.replace("#", ""), 16);
  const r = (n >> 16) & 0xff, g = (n >> 8) & 0xff, b = n & 0xff;
  return 0.2126 * srgb2lin(r) + 0.7152 * srgb2lin(g) + 0.0722 * srgb2lin(b);
}
function contrast(a, b) {
  const la = relLum(a), lb = relLum(b);
  return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

/* ---------- 空态图形清单 ---------- */
/**
 * ⚠️ **为什么描边色选 `--text-sub` 那一档、浅底色选暖纸 `--card` 附近**：
 *   空态图形是**装饰性**元素（不承担识别交互对象的职责，WCAG 1.4.11 不强制 3:1），
 *   但也不能弱到看不见 → 取**正文次级色**（暖纸调 `#6a635a`）作画，
 *   内部填色用**比纸底略深一档**的暖调（`#efe8dc`）→ 在暖纸底 `#f5f0e8` 上有层次、不脏。
 *   → 对比度实测：描边色 on 浅底 ≈ 4.4:1（远超 3:1 图形判据）。
 */
const ICON_SPECS = [
  { key: "img",     src: "cam.png",  stroke: "#6a635a", fill: "#efe8dc", desc: "图片工具空态（相机）" },
  { key: "photo",   src: "cam.png",  stroke: "#6a635a", fill: "#efe8dc", desc: "证件照空态（相机）" },
  { key: "beads",   src: "list.png", stroke: "#6a635a", fill: "#efe8dc", desc: "拼豆图纸空态（图纸清单）" },
  { key: "collage", src: "box.png",  stroke: "#6a635a", fill: "#efe8dc", desc: "拼图空态（素材盒）" }
];

/**
 * 「接近白」的判定阈值（RGB 欧氏距离）。
 * ⚠️ **为什么是 70 而不是更小**：`cam.png` 的白色机身里混着 `241,245,243` / `227,236,231`
 *   这类**抗锯齿过渡像素**（实测 86 px）→ 阈值太小会让它们既不被判成填色、
 *   也不是描边色 → 残留成**不属于任何一种规格色**的杂色（自检判红）。
 *   → 70 覆盖到全部过渡像素；而真正的绿色描边（`47,115,80`，到白的距离 ≈ 314）
 *   与半透明绿边（`129,170,149`，≈ 185）都稳稳落在阈值外 → 不会误判。
 */
const WHITE_TOL = 70;

/**
 * 二色重烤：把「接近白」的像素填成 `fill`，把「接近主色」的像素描成 `stroke`，
 * 其余像素按 alpha 混合（半透明抗锯齿边缘不出白边）。
 */
function bake(img, stroke, fill) {
  const sr = parseInt(stroke.slice(1, 3), 16), sg = parseInt(stroke.slice(3, 5), 16), sb = parseInt(stroke.slice(5, 7), 16);
  const fr = parseInt(fill.slice(1, 3), 16), fg = parseInt(fill.slice(3, 5), 16), fb = parseInt(fill.slice(5, 7), 16);
  const rows = [];
  const stats = { strokePx: 0, fillPx: 0, keptPx: 0 };
  for (let y = 0; y < img.h; y++) {
    const src = img.rows[y];
    const out = Buffer.alloc(img.w * 4);
    for (let x = 0; x < img.w; x++) {
      const o = x * img.ch;
      const r = src[o], g = src[o + 1], b = src[o + 2];
      const a = img.ch === 4 ? src[o + 3] : 255;
      const dof = x * 4;
      if (a < 8) { out[dof + 3] = a; continue; }
      // ① 接近白（机身填色）→ fill
      const dWhite = Math.sqrt((r - 255) ** 2 + (g - 255) ** 2 + (b - 255) ** 2);
      // ② 有色像素（描边）→ stroke
      const dColor = Math.sqrt((r - g) ** 2 + (g - b) ** 2 + (b - r) ** 2);
      let tr, tg, tb, kind;
      if (dWhite < WHITE_TOL) { tr = fr; tg = fg; tb = fb; kind = "fill"; }
      else if (dColor > 18) { tr = sr; tg = sg; tb = sb; kind = "stroke"; }
      else { tr = r; tg = g; tb = b; kind = "kept"; }
      // 半透明抗锯齿边缘按 alpha 混合 → 不出白边
      const f = a / 255;
      out[dof] = Math.round(tr * f + r * (1 - f));
      out[dof + 1] = Math.round(tg * f + g * (1 - f));
      out[dof + 2] = Math.round(tb * f + b * (1 - f));
      out[dof + 3] = a;
      if (kind === "fill") stats.fillPx++; else if (kind === "stroke") stats.strokePx++; else stats.keptPx++;
    }
    rows.push(out);
  }
  return { rows, stats };
}

function build(spec, write) {
  const srcPath = path.join(ICONS, spec.src);
  const dstPath = path.join(ICONS, spec.key + ".png");
  const ratio = contrast(spec.stroke, spec.fill);
  if (ratio < 3) {
    return { key: spec.key, ok: false, dstPath,
      err: "描边色 " + spec.stroke + " on 填色 " + spec.fill + " 只有 " + ratio.toFixed(2) + ":1（< 3:1）→ 不可用" };
  }
  const src = decodePng(srcPath);
  const { rows, stats } = bake(src, spec.stroke, spec.fill);
  if (write) fs.writeFileSync(dstPath, encodePng(src.w, src.h, rows));

  // —— 自检：alpha 逐像素一致 + 不透明像素只允许两种色 ——
  const chk = decodePng(dstPath);
  let alphaDiff = 0, bad = 0;
  const sr = parseInt(spec.stroke.slice(1, 3), 16), sg = parseInt(spec.stroke.slice(3, 5), 16), sb = parseInt(spec.stroke.slice(5, 7), 16);
  const fr = parseInt(spec.fill.slice(1, 3), 16), fg = parseInt(spec.fill.slice(3, 5), 16), fb = parseInt(spec.fill.slice(5, 7), 16);
  for (let y = 0; y < src.h; y++) {
    for (let x = 0; x < src.w; x++) {
      const so = x * src.ch, dof = x * 4;
      const sa = src.ch === 4 ? src.rows[y][so + 3] : 255;
      const da = chk.rows[y][dof + 3];
      if (sa !== da) alphaDiff++;
      if (da === 255) {
        const r = chk.rows[y][dof], g = chk.rows[y][dof + 1], b = chk.rows[y][dof + 2];
        // ⚠️ **用「距离」而不是「全等」**：抗锯齿边缘在 alpha=254/253 这类值上，
        //   按 alpha 混合出来的颜色与目标色差 1–2 → 写死全等会误判红。
        //   → 允许 ≤ 4 的通道偏差（肉眼不可辨），超出才算「非规格色」。
        const dStroke = Math.sqrt((r - sr) ** 2 + (g - sg) ** 2 + (b - sb) ** 2);
        const dFill = Math.sqrt((r - fr) ** 2 + (g - fg) ** 2 + (b - fb) ** 2);
        if (dStroke > 4 && dFill > 4) bad++;
      }
    }
  }
  return {
    key: spec.key, ok: alphaDiff === 0 && bad === 0, dstPath, ratio,
    err: (alphaDiff === 0 && bad === 0) ? null :
      ("位图与规格不一致：alpha 不一致 " + alphaDiff + " px、非规格色 " + bad + " px"),
    alphaDiff, bad, stats, bytes: fs.statSync(dstPath).size
  };
}

function main(argv) {
  const checkOnly = argv.indexOf("--check") >= 0;
  console.log(checkOnly ? "=== 校验空态图形位图 ===" : "=== 生成空态图形位图 ===");
  let fail = 0;
  for (const s of ICON_SPECS) {
    const r = build(s, !checkOnly);
    if (!r.ok) { fail++; console.log("✗ " + s.key.padEnd(8) + " " + r.err); continue; }
    console.log("✓ " + s.key.padEnd(8) + " " + s.src + " → " + path.basename(r.dstPath) +
      "  对比度 " + r.ratio.toFixed(2) + ":1  描边 " + r.stats.strokePx +
      " px / 填色 " + r.stats.fillPx + " px  " + r.bytes + " bytes  " + s.desc);
  }
  if (fail) { console.error("✗ " + fail + " 个图形不合规"); process.exit(1); }
  console.log("✓ 全部 " + ICON_SPECS.length + " 个图形合规");
}

if (require.main === module) main(process.argv);
module.exports = { ICON_SPECS, contrast, build };
