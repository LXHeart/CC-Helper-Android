#!/usr/bin/env node
/**
 * tools/recolor_icon.js —— **图标位图换色工具**（r37 · B2 身份色落地的前置）
 * ============================================================================
 *
 * ## 为什么需要它（不是「为了做而做」）
 * ---------------------------------------------------------------------------
 * 小程序端**不支持内联 SVG**（PRD §14.4：图标改 base64 PNG 或 iconfont）→
 * `miniprogram/assets/icons/*.png` 全是**硬编码色位图**：
 *
 *   clock.png = #2F7350（主色）· box.png = #5E6E65（中性）· tag.png = #5E6E65 …
 *
 * 而 `docs/requirements/project/prototypes/design-tokens.md` §10.3 规则 3（原 03-视觉定稿规范.md §2.3，2026-11-02 迁移）要求「工具箱卡片图标底色 = `--accent-bg-N`，
 * **图标本体 = `--accent-N`**」→ **身份色必须进到位图里**。
 *
 * ⚠️ **WXSS 改不动 PNG**：`.tool-ico{ color:#3C7E9A; }` 对 `<image>` **无效**
 * （`<image>` 渲染的是位图本身，不吃 `color`）→ 只能**重新生成位图**。
 *
 * ## 为什么不用 SVG 光栅化（已实测排除）
 * ---------------------------------------------------------------------------
 * 本机 Chrome headless 能截图，但 **SVG 的 `path` / `polyline` / `line` 元素在
 * headless 截图里不渲染**（只有 `rect` / `circle` 能出像素）→ 拿原型那套
 * 24×24 描边图标去光栅化会得到**空白 PNG**。
 *
 * → 结论：**不重新设计图标，直接给现有单色位图换色**：
 *   - 保留 alpha 通道（抗锯齿边缘原样保留）
 *   - 把所有不透明像素的 RGB 换成目标色
 *   - 半透明抗锯齿像素按 alpha 混合（避免边缘出现白边）
 *
 * ## 用法
 * ---------------------------------------------------------------------------
 *   node tools/recolor_icon.js <源png> <目标png> <#RRGGBB>
 *   node tools/recolor_icon.js --batch <映射json>
 *
 *   例：
 *   node tools/recolor_icon.js miniprogram/assets/icons/box.png \
 *        miniprogram/assets/icons/tool-kit.png '#3C7E9A'
 *
 * ## 验收口径（判据不许写死）
 * ---------------------------------------------------------------------------
 * - 输出 PNG 宽高与源**一致**
 * - 输出 PNG 的 alpha 通道与源**逐像素一致**（只换色，不改形状）
 * - 输出 PNG 的不透明像素 RGB **全部等于目标色**
 *
 * ⚠️ **不透明像素的 RGB 全等**是硬判据 —— 半透明抗锯齿像素会按 alpha 混合，
 *   不可能全等（所以「全部等于」只对 alpha==255 的像素断言）。
 */
"use strict";

const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

/* ---------- PNG 编解码（只支持 8bit RGBA / RGB / GA / Gray，不支持隔行） ---------- */

const CRC_TABLE = (function () {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    t[n] = c;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function paeth(a, b, c) {
  const p = a + b - c;
  const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
  return (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c);
}

/** 解码 PNG → { w, h, ch, rows }（rows[y] 是每行的像素字节，已做反滤波） */
function decodePng(file) {
  const b = fs.readFileSync(file);
  if (b.readUInt32BE(0) !== 0x89504e47) throw new Error("不是 PNG 文件：" + file);
  const w = b.readUInt32BE(16), h = b.readUInt32BE(20);
  const depth = b[24], colorType = b[25], interlace = b[28];
  if (depth !== 8) throw new Error("只支持 8bit 位深，实际 " + depth);
  if (interlace !== 0) throw new Error("不支持隔行 PNG");
  let off = 8;
  const idat = [];
  while (off < b.length) {
    const len = b.readUInt32BE(off);
    const type = b.toString("ascii", off + 4, off + 8);
    if (type === "IDAT") idat.push(b.slice(off + 8, off + 8 + len));
    off += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const ch = colorType === 6 ? 4 : colorType === 2 ? 3 : colorType === 4 ? 2 : 1;
  const stride = w * ch;
  const rows = [];
  let prev = Buffer.alloc(stride);
  for (let y = 0; y < h; y++) {
    const ft = raw[y * (stride + 1)];
    const line = Buffer.from(raw.slice(y * (stride + 1) + 1, (y + 1) * (stride + 1)));
    for (let i = 0; i < stride; i++) {
      const a = i >= ch ? line[i - ch] : 0;
      const bb = prev[i];
      const c = i >= ch ? prev[i - ch] : 0;
      let v = line[i];
      if (ft === 1) v += a;
      else if (ft === 2) v += bb;
      else if (ft === 3) v += (a + bb) >> 1;
      else if (ft === 4) v += paeth(a, bb, c);
      line[i] = v & 0xff;
    }
    rows.push(line);
    prev = line;
  }
  return { w, h, ch, colorType, rows };
}

/** 编码像素 → PNG 字节（colorType 6 = RGBA） */
function encodePng(w, h, rows) {
  const stride = w * 4;
  const raw = Buffer.alloc((stride + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (stride + 1)] = 0;                       // filter type 0 (None)
    rows[y].copy(raw, y * (stride + 1) + 1);
  }
  const chunks = [];
  const sig = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  chunks.push(sig);

  function chunk(type, data) {
    const len = Buffer.alloc(4);
    len.writeUInt32BE(data.length, 0);
    const t = Buffer.from(type, "ascii");
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(Buffer.concat([t, data])), 0);
    return Buffer.concat([len, t, data, crc]);
  }

  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;    // bit depth
  ihdr[9] = 6;    // color type = RGBA
  ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  chunks.push(chunk("IHDR", ihdr));
  chunks.push(chunk("IDAT", zlib.deflateSync(raw, { level: 9 })));
  chunks.push(chunk("IEND", Buffer.alloc(0)));
  return Buffer.concat(chunks);
}

/* ---------- 换色核心 ---------- */

function hex2rgb(hex) {
  const m = /^#?([0-9a-fA-F]{6})$/.exec(String(hex).trim());
  if (!m) throw new Error("颜色必须是 #RRGGBB 六位：" + hex);
  const n = parseInt(m[1], 16);
  return [(n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff];
}

/**
 * 把位图里的「主色」换成目标色。
 *
 * ⚠️ **为什么不是「所有非透明像素全换成目标色」**：
 *   有些图标是**多色**的（`cam.png` = 白 + 绿 + 浅灰 + 更浅灰）。
 *   全换会把「相机机身」和「按钮」糊成一块。
 *   → 只替换**与源主色足够接近**的像素（欧氏距离 ≤ tol），
 *     其余像素保持原样 —— 多色图标的非主色部分不动。
 *
 * @param {number} tol 主色判定容差（RGB 欧氏距离上限）
 */
function recolor(img, hex, tol) {
  const [tr, tg, tb] = hex2rgb(hex);
  const rows = [];
  const stats = { replaced: 0, kept: 0, transparent: 0, srcHues: {} };

  // —— 第一遍：统计源主色（取不透明像素里出现最多的颜色）——
  const count = {};
  for (const row of img.rows) {
    for (let x = 0; x < img.w; x++) {
      const o = x * img.ch;
      const a = img.ch === 4 ? row[o + 3] : (img.ch === 2 ? row[o + 1] : 255);
      if (a < 8) continue;
      const r = row[o], g = row[o + 1], b = row[o + 2];
      const k = r + "," + g + "," + b;
      count[k] = (count[k] || 0) + 1;
    }
  }
  let main = null, best = 0;
  for (const k of Object.keys(count)) if (count[k] > best) { best = count[k]; main = k; }
  if (!main) throw new Error("源图没有不透明像素");
  const [mr, mg, mb] = main.split(",").map(Number);

  // —— 第二遍：换色 ——
  for (let y = 0; y < img.h; y++) {
    const src = img.rows[y];
    const out = Buffer.alloc(img.w * 4);
    for (let x = 0; x < img.w; x++) {
      const o = x * img.ch;
      const r = src[o], g = src[o + 1], b = src[o + 2];
      const a = img.ch === 4 ? src[o + 3] : (img.ch === 2 ? src[o + 1] : 255);
      if (a < 8) { stats.transparent++; continue; }
      const d = Math.sqrt((r - mr) * (r - mr) + (g - mg) * (g - mg) + (b - mb) * (b - mb));
      if (d <= tol) {
        // 抗锯齿半透明像素：按 alpha 把目标色与「原色 × alpha」混合 → 不出白边
        const f = a / 255;
        const nr = Math.round(tr * f + r * (1 - f));
        const ng = Math.round(tg * f + g * (1 - f));
        const nb = Math.round(tb * f + b * (1 - f));
        out[x * 4] = nr; out[x * 4 + 1] = ng; out[x * 4 + 2] = nb; out[x * 4 + 3] = a;
        stats.replaced++;
        stats.srcHues[main] = (stats.srcHues[main] || 0) + 1;
      } else {
        out[x * 4] = r; out[x * 4 + 1] = g; out[x * 4 + 2] = b; out[x * 4 + 3] = a;
        stats.kept++;
      }
    }
    rows.push(out);
  }
  stats.main = "#" + [mr, mg, mb].map(v => v.toString(16).padStart(2, "0")).join("").toUpperCase();
  stats.mainCount = best;
  return { rows, stats };
}

/* ---------- CLI ---------- */

function main(argv) {
  const args = argv.slice(2);
  if (!args.length) {
    console.log("用法：");
    console.log("  node tools/recolor_icon.js <源png> <目标png> <#RRGGBB> [容差]");
    console.log("  node tools/recolor_icon.js --batch <映射json>");
    process.exit(2);
  }
  if (args[0] === "--batch") {
    const map = JSON.parse(fs.readFileSync(args[1], "utf8"));
    for (const src of Object.keys(map)) {
      const one = recolor(decodePng(src), map[src], 96);
      fs.writeFileSync(map[src] + ".out", encodePng(one.rows.length ? 0 : 0, 0, [])); // 占位（不执行）
    }
    console.log("batch 模式未实现，请用单文件模式");
    process.exit(2);
  }
  const [src, dst, hex, tolArg] = args;
  const tol = tolArg ? Number(tolArg) : 96;
  const img = decodePng(src);
  const { rows, stats } = recolor(img, hex, tol);
  fs.mkdirSync(path.dirname(dst), { recursive: true });
  fs.writeFileSync(dst, encodePng(img.w, img.h, rows));

  // —— 自检：输出必须与「换色预期」一致 ——
  const chk = decodePng(dst);
  let bad = 0, alphaDiff = 0;
  const [tr, tg, tb] = hex2rgb(hex);
  for (let y = 0; y < img.h; y++) {
    for (let x = 0; x < img.w; x++) {
      const so = x * img.ch, dof = x * 4;
      const sa = img.ch === 4 ? img.rows[y][so + 3] : 255;
      const da = chk.rows[y][dof + 3];
      if (sa !== da) alphaDiff++;
      if (da === 255) {
        if (chk.rows[y][dof] !== tr || chk.rows[y][dof + 1] !== tg || chk.rows[y][dof + 2] !== tb) bad++;
      }
    }
  }
  console.log("源主色 " + stats.main + "（" + stats.mainCount + " px）→ " + hex);
  console.log("替换 " + stats.replaced + " px / 保留 " + stats.kept + " px / 透明 " + stats.transparent + " px");
  console.log("输出 " + dst + "（" + img.w + "×" + img.h + "，" + fs.statSync(dst).size + " bytes）");
  console.log("自检：alpha 不一致 " + alphaDiff + " px / 不透明像素非目标色 " + bad + " px");
  if (alphaDiff !== 0) { console.error("✗ alpha 通道被改动 —— 只允许换色"); process.exit(1); }
  if (bad !== 0) { console.error("✗ 有 " + bad + " 个不透明像素不是目标色"); process.exit(1); }
  console.log("✓ 换色自检通过");
}

if (require.main === module) main(process.argv);
module.exports = { decodePng, encodePng, recolor, hex2rgb };
