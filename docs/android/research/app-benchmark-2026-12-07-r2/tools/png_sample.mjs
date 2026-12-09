#!/usr/bin/env node
// png_sample.mjs —— 对真机截图做确定性的像素量测（取色 / 扫描线分段 / 文字墨迹带），CC-Helper 第二轮调研工具。
//
// 为什么需要它：结构文件（digest）只有控件外框，没有颜色与字号；肉眼看图读不出精确色值。
// 本工具给出 L2 级「像素证据」：颜色取自实际像素，宽度来自扫描线上的颜色分段，字号来自墨迹高度。
//
// 用法（坐标一律是截图像素，1080×2340，density 2.75；矩形写成 x,y,w,h）：
//   node png_sample.mjs info   <png>
//   node png_sample.mjs sample <png> --rect x,y,w,h [--rect …] [--top 5] [--q 4] [--thr 48]
//   node png_sample.mjs line   <png> --row Y | --col X [--from N --to M] [--tol 8] [--min 3] [--max 80]
//   node png_sample.mjs bands  <png> --rect x,y,w,h [--thr 48]
//
// 读法：
//   sample → 矩形内占比最高的颜色（底色 / 文字色 / 强调色）及其与底色的对比度；
//   line   → 一条扫描线上的颜色分段（卡片左右边、列宽、间距）；
//   bands  → 矩形内逐行墨迹带（文字行位置与高度）。汉字墨迹高≈0.9×字号，拉丁小写与数字偏矮，
//            估字号时以含汉字的行为准；dp = px ÷ density。
import { readFileSync } from 'node:fs';
import { inflateSync } from 'node:zlib';

function parseArgs(argv) {
  const out = { rect: [] };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a.startsWith('--')) {
      const key = a.slice(2);
      const next = argv[i + 1];
      if (next === undefined || next.startsWith('--')) out[key] = true;
      else {
        if (key === 'rect') out.rect.push(next);
        else out[key] = next;
        i += 1;
      }
    } else {
      out._ = out._ || [];
      out._.push(a);
    }
  }
  return out;
}

const CHANNELS = { 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 };

function decodePng(buf) {
  const SIG = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  for (let k = 0; k < 8; k += 1) {
    if (buf[k] !== SIG[k]) throw new Error('不是 PNG 文件');
  }
  let p = 8;
  let ihdr = null;
  let palette = null;
  let trns = null;
  const idat = [];
  while (p < buf.length) {
    const len = buf.readUInt32BE(p);
    const type = buf.toString('latin1', p + 4, p + 8);
    const data = buf.subarray(p + 8, p + 8 + len);
    if (type === 'IHDR') {
      ihdr = {
        width: data.readUInt32BE(0),
        height: data.readUInt32BE(4),
        bitDepth: data[8],
        colorType: data[9],
        interlace: data[12],
      };
    } else if (type === 'PLTE') palette = data;
    else if (type === 'tRNS') trns = data;
    else if (type === 'IDAT') idat.push(data);
    else if (type === 'IEND') break;
    p += 12 + len;
  }
  if (!ihdr) throw new Error('缺少 IHDR');
  if (ihdr.interlace !== 0) throw new Error('不支持隔行扫描 PNG');
  const channels = CHANNELS[ihdr.colorType];
  if (channels === undefined) throw new Error(`不支持的颜色类型 ${ihdr.colorType}`);
  const bits = ihdr.colorType === 3 && ihdr.bitDepth < 8 ? ihdr.bitDepth : ihdr.bitDepth;
  if (![1, 2, 4, 8, 16].includes(bits)) throw new Error(`不支持的位深 ${ihdr.bitDepth}`);
  if (ihdr.colorType !== 3 && ihdr.bitDepth !== 8 && ihdr.bitDepth !== 16) {
    throw new Error(`颜色类型 ${ihdr.colorType} 不支持位深 ${ihdr.bitDepth}`);
  }
  const raw = inflateSync(Buffer.concat(idat));
  const { width, height } = ihdr;
  const bitsPerPixel = channels * (ihdr.colorType === 3 ? ihdr.bitDepth : ihdr.bitDepth);
  const bytesPerRow = Math.ceil((width * bitsPerPixel) / 8);
  const bpp = Math.max(1, Math.floor(bitsPerPixel / 8));
  const out = Buffer.alloc(width * height * 4);
  let prev = Buffer.alloc(bytesPerRow);
  let cur = Buffer.alloc(bytesPerRow);
  let q = 0;
  for (let y = 0; y < height; y += 1) {
    const filter = raw[q];
    raw.copy(cur, 0, q + 1, q + 1 + bytesPerRow);
    q += 1 + bytesPerRow;
    for (let i = 0; i < bytesPerRow; i += 1) {
      const a = i >= bpp ? cur[i - bpp] : 0;
      const b = prev[i];
      const c = i >= bpp ? prev[i - bpp] : 0;
      let v = cur[i];
      if (filter === 1) v = (v + a) & 0xff;
      else if (filter === 2) v = (v + b) & 0xff;
      else if (filter === 3) v = (v + ((a + b) >> 1)) & 0xff;
      else if (filter === 4) {
        const pp = a + b - c;
        const pa = Math.abs(pp - a);
        const pb = Math.abs(pp - b);
        const pc = Math.abs(pp - c);
        v = (v + (pa <= pb && pa <= pc ? a : pb <= pc ? b : c)) & 0xff;
      } else if (filter !== 0) throw new Error(`未知过滤类型 ${filter}`);
      cur[i] = v;
    }
    // 展开成 RGBA
    for (let x = 0; x < width; x += 1) {
      const o = (y * width + x) * 4;
      if (ihdr.colorType === 3) {
        const perByte = 8 / ihdr.bitDepth;
        const byte = cur[Math.floor(x / perByte)];
        const shift = 8 - ihdr.bitDepth * ((x % perByte) + 1);
        const idx = (byte >> shift) & ((1 << ihdr.bitDepth) - 1);
        out[o] = palette[idx * 3];
        out[o + 1] = palette[idx * 3 + 1];
        out[o + 2] = palette[idx * 3 + 2];
        out[o + 3] = trns && idx < trns.length ? trns[idx] : 255;
      } else if (ihdr.bitDepth === 16) {
        const base = x * channels * 2;
        out[o] = cur[base];
        out[o + 1] = cur[base + 2];
        out[o + 2] = channels >= 3 ? cur[base + 4] : cur[base];
        out[o + 3] = channels === 4 ? cur[base + 6] : channels === 2 ? cur[base + 2] : 255;
      } else {
        const base = x * channels;
        out[o] = cur[base];
        out[o + 1] = channels >= 3 ? cur[base + 1] : cur[base];
        out[o + 2] = channels >= 3 ? cur[base + 2] : cur[base];
        out[o + 3] = channels === 4 ? cur[base + 3] : channels === 2 ? cur[base + 1] : 255;
      }
    }
    const tmp = prev;
    prev = cur;
    cur = tmp;
  }
  return { width, height, ihdr, data: out };
}

function hex(r, g, b) {
  return `#${[r, g, b].map((v) => v.toString(16).padStart(2, '0')).join('').toUpperCase()}`;
}

function luminance(r, g, b) {
  const f = (v) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  };
  return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
}

function contrast(c1, c2) {
  const l1 = luminance(...c1);
  const l2 = luminance(...c2);
  return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
}

function parseRect(text, png) {
  const m = /^(\d+),(\d+),(\d+),(\d+)$/.exec(text);
  if (!m) throw new Error(`矩形格式应为 x,y,w,h：${text}`);
  const x = Number(m[1]);
  const y = Number(m[2]);
  const w = Number(m[3]);
  const h = Number(m[4]);
  if (x + w > png.width || y + h > png.height) {
    throw new Error(`矩形 ${text} 超出截图 ${png.width}×${png.height}`);
  }
  return { x, y, w, h };
}

function maxDiff(a, b) {
  return Math.max(Math.abs(a[0] - b[0]), Math.abs(a[1] - b[1]), Math.abs(a[2] - b[2]));
}

function fmt(n) {
  return (Math.round(n * 10) / 10).toString();
}

function px(png, x, y) {
  const o = (y * png.width + x) * 4;
  return [png.data[o], png.data[o + 1], png.data[o + 2]];
}

function histogram(png, rect, quant) {
  const map = new Map();
  for (let y = rect.y; y < rect.y + rect.h; y += 1) {
    for (let x = rect.x; x < rect.x + rect.w; x += 1) {
      const c = px(png, x, y);
      const key = quant > 1 ? c.map((v) => Math.min(255, Math.floor(v / quant) * quant + (quant >> 1))).join(',') : c.join(',');
      map.set(key, (map.get(key) || 0) + 1);
    }
  }
  return [...map.entries()].sort((a, b) => b[1] - a[1]);
}

function cmdSample(png, args) {
  const top = Number(args.top || '5');
  const quant = Number(args.q || '1');
  const thr = Number(args.thr || '48');
  for (const r of args.rect) {
    const rect = parseRect(r, png);
    const rows = histogram(png, rect, quant);
    const total = rect.w * rect.h;
    const bg = rows[0][0].split(',').map(Number);
    let sum = [0, 0, 0];
    for (let y = rect.y; y < rect.y + rect.h; y += 1) {
      for (let x = rect.x; x < rect.x + rect.w; x += 1) {
        const c = px(png, x, y);
        sum = [sum[0] + c[0], sum[1] + c[1], sum[2] + c[2]];
      }
    }
    const mean = sum.map((v) => Math.round(v / total));
    const inkRow = rows.find((row) => maxDiff(row[0].split(',').map(Number), bg) >= thr);
    const ink = inkRow ? inkRow[0].split(',').map(Number) : null;
    const lines = [
      `矩形 ${r}（${rect.w}×${rect.h}px = ${fmt(rect.w / DENSITY)}×${fmt(rect.h / DENSITY)}dp）共 ${rows.length} 种颜色${quant > 1 ? `（按 ${quant} 级合并）` : ''}`,
      ...rows.slice(0, top).map(([key, count]) => {
        const c = key.split(',').map(Number);
        return `  ${hex(...c)}  ${((count / total) * 100).toFixed(1).padStart(5)}%  相对亮度 ${luminance(...c).toFixed(3)}`;
      }),
      `  均色 ${hex(...mean)}`,
    ];
    if (ink) lines.push(`  底色 ${hex(...bg)} 与最常见异色 ${hex(...ink)} 的对比度 ${contrast(bg, ink).toFixed(2)}:1`);
    else lines.push('  矩形内没有与底色相差达到阈值的颜色（纯色块）');
    console.log(lines.join('\n'));
  }
}

function cmdLine(png, args) {
  const tol = Number(args.tol || '8');
  const min = Number(args.min || '3');
  const max = Number(args.max || '80');
  const isRow = args.row !== undefined;
  const fixed = Number(isRow ? args.row : args.col);
  const limit = isRow ? png.width : png.height;
  if (!(fixed >= 0 && fixed < (isRow ? png.height : png.width))) throw new Error(`${isRow ? 'row' : 'col'}=${fixed} 超出截图`);
  const from = args.from === undefined ? 0 : Number(args.from);
  const to = args.to === undefined ? limit - 1 : Number(args.to);
  const runs = [];
  for (let t = from; t <= to; t += 1) {
    const c = isRow ? px(png, t, fixed) : px(png, fixed, t);
    const last = runs[runs.length - 1];
    if (last && maxDiff(last.c, c) <= tol) last.end = t;
    else runs.push({ start: t, end: t, c });
  }
  // 过短的分段并入前一段（抗锯齿边缘），避免噪声。
  const merged = [];
  for (const run of runs) {
    const last = merged[merged.length - 1];
    if (last && run.end - run.start + 1 < min) last.end = run.end;
    else merged.push({ ...run });
  }
  console.log(`${isRow ? `行 y=${fixed}` : `列 x=${fixed}`}（${from}..${to}，容差 ${tol}，合并短于 ${min}px 的分段）：${merged.length} 段`);
  const show = merged.length > max ? [...merged.slice(0, Math.floor(max / 2)), null, ...merged.slice(-Math.ceil(max / 2))] : merged;
  let prevEnd = null;
  for (const run of show) {
    if (run === null) {
      if (prevEnd !== null) console.log(`  … 中间省略 …`);
      prevEnd = null;
      continue;
    }
    const len = run.end - run.start + 1;
    const skipped = prevEnd !== null && run.start > prevEnd + 1 ? `（省略 ${run.start - prevEnd - 1}px）` : '';
    console.log(`  ${String(run.start).padStart(4)}..${String(run.end).padStart(4)}  ${String(len).padStart(4)}px ${fmt(len / DENSITY).padStart(6)}dp  ${hex(...run.c)}${skipped}`);
    prevEnd = run.end;
  }
}

function cmdBands(png, args) {
  const thr = Number(args.thr || '48');
  for (const r of args.rect) {
    const rect = parseRect(r, png);
    const rowsAll = histogram(png, rect, 1);
    const bg = rowsAll[0][0].split(',').map(Number);
    const bands = [];
    for (let y = rect.y; y < rect.y + rect.h; y += 1) {
      let count = 0;
      let xMin = Infinity;
      let xMax = -1;
      const inks = new Map();
      for (let x = rect.x; x < rect.x + rect.w; x += 1) {
        const c = px(png, x, y);
        if (maxDiff(c, bg) >= thr) {
          count += 1;
          if (x < xMin) xMin = x;
          if (x > xMax) xMax = x;
          const key = c.join(',');
          inks.set(key, (inks.get(key) || 0) + 1);
        }
      }
      const last = bands[bands.length - 1];
      if (count > 0) {
        if (last && y - last.y1 <= 1) {
          last.y1 = y;
          if (xMin < last.xMin) last.xMin = xMin;
          if (xMax > last.xMax) last.xMax = xMax;
          for (const [key, n] of inks) last.inks.set(key, (last.inks.get(key) || 0) + n);
        } else {
          bands.push({ y0: y, y1: y, xMin, xMax, inks });
        }
      }
    }
    const out = [
      `矩形 ${r} 底色 ${hex(...bg)}，阈值 ${thr}：${bands.length} 条墨迹带（汉字墨迹高≈0.9×字号；dp = px ÷ ${DENSITY}）`,
    ];
    for (const b of bands) {
      const h = b.y1 - b.y0 + 1;
      // 墨色取整条带里出现最多的颜色（逐行取会被抗锯齿边缘色带偏）。
      const c = [...b.inks.entries()].sort((a, b2) => b2[1] - a[1])[0][0].split(',').map(Number);
      out.push(
        `  y ${String(b.y0).padStart(4)}..${String(b.y1).padStart(4)}  高 ${String(h).padStart(3)}px ${fmt(h / DENSITY).padStart(5)}dp  估字号≈${fmt(h / 0.9 / DENSITY)}dp  x ${b.xMin}..${b.xMax}（宽 ${fmt((b.xMax - b.xMin + 1) / DENSITY)}dp）  墨色 ${hex(...c)}  对比度 ${contrast(bg, c).toFixed(2)}:1`,
      );
    }
    console.log(out.join('\n'));
  }
}

let DENSITY = 2.75;

function main() {
  const args = parseArgs(process.argv.slice(2));
  DENSITY = Number(args.density || '2.75');
  const [mode, file] = args._ || [];
  if (!mode || !file) {
    console.error('用法: node png_sample.mjs <info|sample|line|bands> <png> [--rect x,y,w,h] [--row Y | --col X] […]');
    process.exit(2);
  }
  const png = decodePng(readFileSync(file));
  if (mode === 'info') {
    console.log(
      JSON.stringify({ file, width: png.width, height: png.height, colorType: png.ihdr.colorType, bitDepth: png.ihdr.bitDepth }),
    );
    return;
  }
  if (mode === 'sample') {
    if (args.rect.length === 0) throw new Error('sample 需要至少一个 --rect x,y,w,h');
    cmdSample(png, args);
    return;
  }
  if (mode === 'line') {
    cmdLine(png, args);
    return;
  }
  if (mode === 'bands') {
    if (args.rect.length === 0) throw new Error('bands 需要至少一个 --rect x,y,w,h');
    cmdBands(png, args);
    return;
  }
  throw new Error(`未知模式 ${mode}`);
}

try {
  main();
} catch (error) {
  console.error(`png_sample 失败: ${error && error.message ? error.message : error}`);
  process.exit(1);
}
