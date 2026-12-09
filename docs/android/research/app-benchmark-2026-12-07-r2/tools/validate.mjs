#!/usr/bin/env node
// validate.mjs —— 第二轮调研文档的结构校验（CC-Helper 第二轮调研工具，只读）。
//
// 查的是「长文档写坏」的常见形态：表格列数不齐、占位词残留、引用了候选池里不存在的编号、
// 候选在提案或路线图里被漏掉、引用的仓库路径或行号不存在、相对链接断掉。
//
// 用法：
//   node validate.mjs <r2 目录> [--repo <仓库根>] [--round1 <上一轮目录>] [--areas a1-habit,a2-ledger,…]
//
// 输出一份 JSON：{ errors: [...], warnings: [...], stats: {...} }；有 error 时退出码为 1。
// 文档里的内容对不对（事实、证据是否支持结论）不在本工具范围内，由评审员负责。
import { readFileSync, readdirSync, existsSync, statSync } from 'node:fs';
import { join, resolve, dirname, extname } from 'node:path';

function parseArgs(argv) {
  const out = { _: [] };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a.startsWith('--')) {
      const key = a.slice(2);
      const next = argv[i + 1];
      if (next === undefined || next.startsWith('--')) out[key] = true;
      else {
        out[key] = next;
        i += 1;
      }
    } else out._.push(a);
  }
  return out;
}

const ID_RE = /\bR2-(\d{2,3})\b/g;
const PLACEHOLDER_RES = [
  [/\bTODO\b/, 'TODO'],
  [/\bTBD\b/, 'TBD'],
  [/\bFIXME\b/, 'FIXME'],
  [/\bXXX\b/, 'XXX'],
  // 不收「待完善」「占位符」：调研文档里会正常出现「待完善清单」「占位符文案」这类说法。
  [/待补充|待填写|待定稿|待展开|此处插入|稍后补/i, '占位词'],
  [/lorem ipsum/i, 'lorem ipsum'],
];
const PATH_PREFIXES = [
  'cc_helper_app/',
  'docs/',
  'package.json',
  'README.md',
  'tools/',
  'evidence/',
  'apps/',
  'cc-state/',
  'proposals/',
  'widgets/',
  'ui-patterns.md',
  'registry.md',
  'corrections.md',
  'OPTIMIZATION-ROADMAP.md',
];

function walkFiles(dir, out = [], skip = []) {
  for (const f of readdirSync(dir).sort()) {
    const p = join(dir, f);
    if (skip.some((s) => p === s || p.startsWith(`${s}/`))) continue;
    const s = statSync(p);
    if (s.isDirectory()) walkFiles(p, out, skip);
    else out.push(p);
  }
  return out;
}

/** 去掉行内代码与围栏代码后仍含占位词才算；行内代码里的 `TODO` 可能是在引用源码注释。 */
function stripCodeSpans(text) {
  return text.replace(/(`+)[\s\S]*?\1/g, '');
}

function cellsOf(line) {
  let s = line.trim();
  if (s.startsWith('>')) s = s.replace(/^>+\s?/, '');
  let inCode = false;
  let run = 0;
  let pipes = 0;
  const chars = [];
  for (let i = 0; i < s.length; i += 1) {
    const c = s[i];
    if (c === '\\' && s[i + 1] === '|') {
      chars.push('|');
      i += 1;
      continue;
    }
    if (c === '`') {
      run += 1;
      continue;
    }
    if (run > 0) {
      if (run === 1) inCode = !inCode;
      run = 0;
    }
    if (c === '|' && !inCode) {
      pipes += 1;
      chars.push('\u0000');
      continue;
    }
    chars.push(c);
  }
  return { pipes, text: chars.join('') };
}

function countCells(line) {
  const { pipes, text } = cellsOf(line);
  if (pipes === 0) return 0;
  const starts = text.startsWith('\u0000');
  const ends = text.endsWith('\u0000');
  return pipes - (starts ? 1 : 0) - (ends ? 1 : 0) + 1;
}

function checkMarkdown(file, rel, ctx) {
  const raw = readFileSync(file, 'utf8');
  const lines = raw.split('\n');
  ctx.stats.files[rel] = { lines: lines.length, bytes: Buffer.byteLength(raw), h2: 0, tables: 0, r2Ids: new Set() };
  const stat = ctx.stats.files[rel];
  let inFence = false;
  let prevHeading = 0;
  let table = null;
  const closeTable = () => {
    if (table) {
      stat.tables += 1;
      table = null;
    }
  };
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    if (/^\s*(```|~~~)/.test(line)) {
      inFence = !inFence;
      closeTable();
      continue;
    }
    if (inFence) continue;
    const h = /^(#{1,6})\s+(.*)$/.exec(line);
    if (h) {
      closeTable();
      const level = h[1].length;
      if (level === 2) stat.h2 += 1;
      if (prevHeading > 0 && level > prevHeading + 1) {
        ctx.warnings.push(`${rel}:${i + 1} 标题从 H${prevHeading} 直接跳到 H${level}`);
      }
      prevHeading = level;
    }
    const isRow = /^\s*>?\s*\|/.test(line);
    if (isRow) {
      const n = countCells(line);
      if (!table) table = { start: i + 1, cols: n, separator: false };
      else if (/^\s*>?\s*\|?\s*:?-{3,}/.test(line) && !table.separator) {
        table.separator = true;
        if (n !== table.cols) ctx.errors.push(`${rel}:${i + 1} 表格分隔行列数 ${n} 与表头 ${table.cols} 不一致`);
      } else if (n !== table.cols) ctx.errors.push(`${rel}:${i + 1} 表格行有 ${n} 列，表头（第 ${table.start} 行）为 ${table.cols} 列`);
    } else if (table) closeTable();
    if (!isRow && !h) {
      const bare = stripCodeSpans(line);
      for (const [re, label] of PLACEHOLDER_RES) {
        if (re.test(bare)) {
          ctx.errors.push(`${rel}:${i + 1} 疑似占位内容（${label}）`);
          break;
        }
      }
    }
    for (const m of line.matchAll(ID_RE)) stat.r2Ids.add(`R2-${m[1]}`);
    // 反引号里的仓库路径引用。
    for (const m of line.matchAll(/`([^`\n]+)`/g)) {
      const tok = m[1].trim();
      if (tok.includes(' ') || tok.includes('…')) continue;
      if (!PATH_PREFIXES.some((p) => tok === p || tok.startsWith(p))) continue;
      if (/[{*<>]/.test(tok)) continue;
      ctx.pathRefs.push({ tok, at: `${rel}:${i + 1}` });
    }
    // 相对链接。
    for (const m of line.matchAll(/\]\(([^)\s]+)\)/g)) {
      const target = m[1];
      if (/^(https?:|mailto:|#)/.test(target)) continue;
      ctx.linkRefs.push({ target: target.split('#')[0], from: file, at: `${rel}:${i + 1}` });
    }
  }
  closeTable();
}

function lineCount(file) {
  try {
    return readFileSync(file, 'utf8').split('\n').length;
  } catch {
    return null;
  }
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  const r2 = args._[0] ? resolve(args._[0]) : null;
  if (!r2 || !existsSync(r2)) {
    console.error('用法: node validate.mjs <r2 目录> [--repo <仓库根>] [--round1 <上一轮目录>] [--areas a1-habit,…]');
    process.exit(2);
  }
  const repo = args.repo ? resolve(args.repo) : join(r2, '../../../..');
  const round1 = args.round1 ? resolve(args.round1) : join(r2, '../app-benchmark-2026-12-07');
  const areas = String(args.areas || '').split(',').map((s) => s.trim()).filter(Boolean);
  const ctx = { errors: [], warnings: [], stats: { files: {}, areas }, pathRefs: [], linkRefs: [] };
  const add = (list) => {
    for (const e of list) ctx.errors.push(e);
  };

  // A. 必需文件。
  const required = ['README.md', 'OPTIMIZATION-ROADMAP.md', 'registry.md', 'corrections.md', 'ui-patterns.md', 'widgets/matrix.md', 'apps/qianji.md', 'apps/wooden-letter.md', 'apps/habit.md', 'apps/ticktick.md'];
  for (const a of areas) required.push(`cc-state/${a}.md`, `proposals/${a}.md`);
  add(required.filter((f) => !existsSync(join(r2, f))).map((f) => `缺少必需文件 ${f}`));

  const files = walkFiles(r2, [], [join(r2, 'tools'), join(r2, 'evidence'), join(r2, 'node_modules')]).filter((f) => extname(f) === '.md');
  for (const f of files) checkMarkdown(f, f.slice(r2.length + 1), ctx);

  // 空文件或过短的文件。
  for (const [rel, stat] of Object.entries(ctx.stats.files)) {
    if (stat.lines < 20) ctx.errors.push(`${rel} 只有 ${stat.lines} 行，疑似没写完`);
    if (!stat.h2 && !rel.endsWith('registry.md')) ctx.warnings.push(`${rel} 没有二级标题`);
  }

  // B. 应用报告与路线图必须写明未覆盖 / 证据边界。
  for (const rel of ['apps/qianji.md', 'apps/wooden-letter.md', 'apps/habit.md', 'apps/ticktick.md', 'OPTIMIZATION-ROADMAP.md', 'README.md']) {
    if (!existsSync(join(r2, rel))) continue;
    if (!/^#{1,4}\s+.*(未覆盖|证据边界|边界)/m.test(readFileSync(join(r2, rel), 'utf8'))) ctx.errors.push(`${rel} 缺少「未覆盖 / 证据边界」小节`);
  }

  // C. 候选池编号：每个 R2-NN 只能在一行表格里定义一次。
  const registryFile = join(r2, 'registry.md');
  const defined = new Map();
  if (existsSync(registryFile)) {
    const lines = readFileSync(registryFile, 'utf8').split('\n');
    lines.forEach((line, i) => {
      for (const m of line.matchAll(/^\s*\|?\s*\**?(R2-\d{2,3})\b/g)) {
        if (defined.has(m[1])) ctx.errors.push(`registry.md:${i + 1} 编号 ${m[1]} 重复定义（首次在第 ${defined.get(m[1])} 行）`);
        else defined.set(m[1], i + 1);
      }
    });
    const nums = [...defined.keys()].map((k) => Number(k.slice(3))).sort((a, b) => a - b);
    for (let i = 1; i < nums.length; i += 1) {
      if (nums[i] !== nums[i - 1] + 1) ctx.warnings.push(`registry.md 编号不连续：R2-${nums[i - 1]} 之后是 R2-${nums[i]}`);
    }
    if (defined.size < 30) ctx.warnings.push(`registry.md 只定义了 ${defined.size} 个候选，少于上一轮的 41 条借鉴项，请确认是否有遗漏`);
    ctx.stats.registryCount = defined.size;
  }

  // D. 所有被引用的 R2-NN 必须在候选池里；E. 每个候选至少被一份提案和路线图覆盖。
  if (defined.size > 0) {
    const inProposals = new Set();
    const inRoadmap = ctx.stats.files['OPTIMIZATION-ROADMAP.md'] ? ctx.stats.files['OPTIMIZATION-ROADMAP.md'].r2Ids : new Set();
    for (const [rel, stat] of Object.entries(ctx.stats.files)) {
      for (const id of stat.r2Ids) {
        if (!defined.has(id)) ctx.errors.push(`${rel} 引用了候选池里没有的编号 ${id}`);
        if (rel.startsWith('proposals/')) inProposals.add(id);
      }
    }
    const noProposal = [...defined.keys()].filter((id) => !inProposals.has(id));
    const noRoadmap = [...defined.keys()].filter((id) => !inRoadmap.has(id));
    if (noProposal.length > 0) ctx.errors.push(`有 ${noProposal.length} 个候选没有任何提案覆盖：${noProposal.join('、')}`);
    if (noRoadmap.length > 0) ctx.errors.push(`有 ${noRoadmap.length} 个候选没有出现在路线图里：${noRoadmap.join('、')}`);
    ctx.stats.coveredByProposals = defined.size - noProposal.length;
    ctx.stats.coveredByRoadmap = defined.size - noRoadmap.length;
  }

  // F. 反引号里的路径引用必须存在；带行号的不能超过文件长度。
  const checked = new Map();
  for (const ref of ctx.pathRefs) {
    const key = ref.tok;
    if (checked.has(key)) continue;
    checked.set(key, true);
    let path = key.replace(/^<|>$/g, '');
    // 行范围的分隔符兼容半角短横线、全角短横线、长破折号与波浪线（120-145、120–145、120~145）。
    const lineMatch = /:(\d+)(?:[-–—~](\d+))?$/.exec(path);
    if (lineMatch) path = path.slice(0, lineMatch.index);
    path = path.replace(/[#§].*$/, '');
    const candidates = [join(r2, path), join(round1, path), join(repo, path)];
    const hit = candidates.find((c) => existsSync(c));
    if (!hit) {
      ctx.errors.push(`${ref.at} 引用的路径不存在：${key}`);
      continue;
    }
    if (lineMatch && statSync(hit).isFile()) {
      const n = lineCount(hit);
      const max = Math.max(Number(lineMatch[1]), Number(lineMatch[2] || 0));
      if (n !== null && max > n) ctx.errors.push(`${ref.at} 引用的行号 ${lineMatch[0].slice(1)} 超过 ${key} 的长度（${n} 行）`);
    }
  }
  ctx.stats.pathRefs = ctx.pathRefs.length;

  // H. 相对链接必须能打开。
  for (const link of ctx.linkRefs) {
    if (link.target === '') continue;
    if (!existsSync(resolve(dirname(link.from), link.target)) && !existsSync(join(r2, link.target))) {
      ctx.errors.push(`${link.at} 链接目标不存在：${link.target}`);
    }
  }

  ctx.stats.markdownFiles = files.length;
  ctx.stats.totalLines = Object.values(ctx.stats.files).reduce((s, x) => s + x.lines, 0);
  ctx.errors = [...new Set(ctx.errors)];
  ctx.warnings = [...new Set(ctx.warnings)];
  delete ctx.pathRefs;
  delete ctx.linkRefs;
  console.log(JSON.stringify({ ok: ctx.errors.length === 0, errorCount: ctx.errors.length, warningCount: ctx.warnings.length, errors: ctx.errors, warnings: ctx.warnings, stats: ctx.stats }, null, 1));
  process.exit(ctx.errors.length > 0 ? 1 : 0);
}

try {
  main();
} catch (error) {
  console.error(`validate 失败: ${error && error.message ? error.message : error}`);
  process.exit(2);
}
