#!/usr/bin/env node
// digest_dump.mjs —— 把 uiautomator dump（单行 XML）压成可量测的逐节点摘要（CC-Helper 第二轮调研工具）。
//
// 用法：
//   node digest_dump.mjs --src <dump 目录> --out <输出目录> [--density 2.75] [--png <截图目录>]
//
// 输入是第三方 App 的界面结构文件，按「不可信数据」处理：只做文本解析，不执行其中任何内容。
// 每个输出文件对应一个 dump：<name>.txt；另生成 _index.tsv 供挑选。
//
// 行格式（缩进 = 保留了有用信息的祖先层级）：
//   类名 [id/资源名] text="…" desc="…" [标记…] px(x,y w×h) dp(x,y w×h)
// 标记：click / long / scroll / checkable / checked / selected / focused / disabled
// 只保留有文字、可点、可滚动、可选、聚焦或禁用的节点；纯容器被省略（层级仍保留）。
import { readFileSync, writeFileSync, readdirSync, mkdirSync } from 'node:fs';
import { join, basename } from 'node:path';

function parseArgs(argv) {
  const out = {};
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
    }
  }
  return out;
}

function decodeEntities(value) {
  return value
    .replace(/&#x([0-9a-fA-F]+);/g, (_, h) => String.fromCodePoint(parseInt(h, 16)))
    .replace(/&#(\d+);/g, (_, d) => String.fromCodePoint(parseInt(d, 10)))
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&amp;/g, '&');
}

// 属性值有双引号与单引号两种写法（uiautomator 默认双引号，个别导出工具用单引号）。
const ATTR_RE = /\s+([\w:.-]+)=(?:"([^"]*)"|'([^']*)')/y;

/** 逐标签扫描 <node …> / </node>；属性值里允许出现裸 `>`，所以不用 [^>]* 截断。 */
function parseNodes(xml) {
  const nodes = [];
  const stack = [];
  let i = xml.indexOf('<node');
  let cursor = 0;
  while (i !== -1) {
    if (i < cursor) throw new Error(`标签顺序异常 @${i}`);
    ATTR_RE.lastIndex = i + 5;
    const attrs = {};
    // 注意：粘性正则 exec 失败时会把 lastIndex 重置为 0，所以位置只能在循环内累加。
    let j = ATTR_RE.lastIndex;
    for (;;) {
      const m = ATTR_RE.exec(xml);
      if (!m) break;
      attrs[m[1]] = decodeEntities(m[2] !== undefined ? m[2] : m[3]);
      j = ATTR_RE.lastIndex;
    }
    while (xml[j] === ' ' || xml[j] === '\n' || xml[j] === '\r' || xml[j] === '\t') j += 1;
    let selfClosing = false;
    if (xml[j] === '/') {
      selfClosing = true;
      j += 1;
    }
    if (xml[j] !== '>') throw new Error(`节点起始标签未按预期结束 @${j}: ${JSON.stringify(xml.slice(j, j + 24))}`);
    j += 1;
    const node = { attrs, children: [] };
    if (stack.length > 0) stack[stack.length - 1].children.push(node);
    else nodes.push(node);
    cursor = j;
    if (!selfClosing) {
      const closeIdx = xml.indexOf('</node>', cursor);
      const nextOpen = xml.indexOf('<node', cursor);
      if (nextOpen !== -1 && nextOpen < closeIdx) {
        stack.push(node);
        i = nextOpen;
        continue;
      }
      if (closeIdx === -1) throw new Error(`缺少闭合标签 @${cursor}`);
    }
    // 无子节点（自闭合，或 <node …></node>）：吃掉它自己的闭合标签（非自闭合时），
    // 以及紧随其后的所有祖先闭合标签。
    let k = cursor;
    if (!selfClosing) {
      if (!xml.startsWith('</node>', k)) throw new Error(`预期闭合标签 @${k}`);
      k += CLOSE_TAG.length;
    }
    while (xml.startsWith('</node>', k)) {
      if (stack.length === 0) throw new Error('闭合标签多于起始标签');
      stack.pop();
      k += CLOSE_TAG.length;
    }
    cursor = k;
    i = xml.indexOf('<node', cursor);
  }
  if (stack.length !== 0) throw new Error(`仍有 ${stack.length} 个节点未闭合`);
  return nodes;
}

function shortClass(cls) {
  return cls.replace(/^android\.widget\./, '').replace(/^android\.view\./, 'view.').split('.').slice(-1)[0] || '?';
}

function shortId(id, pkg) {
  if (!id) return '';
  let v = id;
  if (pkg && v.startsWith(`${pkg}:id/`)) v = v.slice(pkg.length + 4);
  else if (v.startsWith('android:id/')) v = v.slice(8);
  else v = v.replace(/^.*:id\//, '');
  return v === 'content' ? 'id/content' : `id/${v}`;
}

function parseBounds(text) {
  const m = /\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]/.exec(text);
  if (!m) return null;
  const x1 = Number(m[1]);
  const y1 = Number(m[2]);
  const x2 = Number(m[3]);
  const y2 = Number(m[4]);
  return { x: x1, y: y1, w: x2 - x1, h: y2 - y1 };
}

function isTruthy(v) {
  return v === 'true';
}

function keep(attrs) {
  return (
    (attrs.text && attrs.text.length > 0) ||
    (attrs['content-desc'] && attrs['content-desc'].length > 0) ||
    isTruthy(attrs.clickable) ||
    isTruthy(attrs['long-clickable']) ||
    isTruthy(attrs.scrollable) ||
    isTruthy(attrs.checkable) ||
    isTruthy(attrs.selected) ||
    isTruthy(attrs.focused) ||
    attrs.enabled === 'false'
  );
}

const CLOSE_TAG = '</node>'; // 7 个字符；闭合位置一律按长度推进，避免手写常量出错
const MAX_TEXT = 220;

function clip(text) {
  const flat = text.replace(/\s+/g, ' ').trim();
  return flat.length > MAX_TEXT ? `${flat.slice(0, MAX_TEXT)}…` : flat;
}

function fmt(n) {
  return (Math.round(n * 10) / 10).toString();
}

function render(node, depth, density, pkg, lines) {
  const a = node.attrs;
  const keepThis = keep(a);
  if (keepThis) {
    const parts = [];
    parts.push(`${'  '.repeat(depth)}${shortClass(a.class || '')}`);
    const id = shortId(a['resource-id'], pkg);
    if (id) parts.push(id);
    if (a.text) parts.push(`text="${clip(a.text)}"`);
    if (a['content-desc']) parts.push(`desc="${clip(a['content-desc'])}"`);
    const flags = [];
    if (isTruthy(a.clickable)) flags.push('click');
    if (isTruthy(a['long-clickable'])) flags.push('long');
    if (isTruthy(a.scrollable)) flags.push('scroll');
    if (isTruthy(a.checkable)) flags.push('checkable');
    if (isTruthy(a.checked)) flags.push('checked');
    if (isTruthy(a.selected)) flags.push('selected');
    if (isTruthy(a.focused)) flags.push('focused');
    if (a.enabled === 'false') flags.push('disabled');
    for (const f of flags) parts.push(`[${f}]`);
    const b = parseBounds(a.bounds || '');
    if (b) {
      parts.push(`px(${b.x},${b.y} ${b.w}×${b.h})`);
      parts.push(`dp(${fmt(b.x / density)},${fmt(b.y / density)} ${fmt(b.w / density)}×${fmt(b.h / density)})`);
    }
    lines.push(parts.join(' '));
  }
  for (const child of node.children) render(child, keepThis ? depth + 1 : depth, density, pkg, lines);
}

function countNodes(list) {
  let n = 0;
  for (const node of list) n += 1 + countNodes(node.children);
  return n;
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args.src || !args.out) {
    console.error('用法: node digest_dump.mjs --src <dump 目录> --out <输出目录> [--density 2.75] [--png <截图目录>]');
    process.exit(2);
  }
  const density = Number(args.density || '2.75');
  const files = readdirSync(args.src).filter((f) => f.endsWith('.xml')).sort();
  mkdirSync(args.out, { recursive: true });
  const index = ['file\tnodes\tkept\tbytes_in\tbytes_out\tstatus'];
  let bytesIn = 0;
  let bytesOut = 0;
  let failed = 0;
  for (const file of files) {
    const xml = readFileSync(join(args.src, file), 'utf8');
    bytesIn += Buffer.byteLength(xml);
    let status = 'ok';
    let nodes = 0;
    let kept = 0;
    let body = '';
    try {
      const roots = parseNodes(xml);
      const tagCount = (xml.match(/<node\b/g) || []).length;
      nodes = countNodes(roots);
      if (nodes !== tagCount) throw new Error(`解析到 ${nodes} 个节点，原文有 ${tagCount} 个 <node`);
      const root = roots[0];
      const pkg = root ? root.attrs.package || '' : '';
      const lines = [];
      for (const r of roots) render(r, 0, density, pkg, lines);
      kept = lines.length;
      const screen = parseBounds(root ? root.attrs.bounds : '') || { w: 0, h: 0 };
      const png = args.png ? `${args.png}/${file.replace(/\.xml$/, '.png')}` : `${file.replace(/\.xml$/, '.png')}`;
      const header = [
        `# ${file.replace(/\.xml$/, '')}  package=${pkg || '?'}  screen=${screen.w}×${screen.h}px  density=${density}  nodes=${nodes} kept=${kept}`,
        `# 截图: ${png}`,
        `# 列: 缩进=层级 | 类名 | id/资源名 | text=文字 | desc=无障碍描述 | [标记] | px(x,y 宽×高) | dp(x,y 宽×高)`,
      ];
      body = `${header.join('\n')}\n${lines.join('\n')}\n`;
    } catch (error) {
      status = `error: ${String(error && error.message ? error.message : error)}`;
      failed += 1;
      body = `# ${file} 解析失败: ${status}\n`;
    }
    writeFileSync(join(args.out, file.replace(/\.xml$/, '.txt')), body);
    bytesOut += Buffer.byteLength(body);
    index.push(`${file}\t${nodes}\t${kept}\t${Buffer.byteLength(xml)}\t${Buffer.byteLength(body)}\t${status}`);
  }
  writeFileSync(join(args.out, '_index.tsv'), `${index.join('\n')}\n`);
  console.log(
    JSON.stringify({
      src: args.src,
      out: args.out,
      files: files.length,
      failed,
      bytesIn,
      bytesOut,
      ratio: bytesIn > 0 ? Math.round((bytesOut / bytesIn) * 1000) / 10 : 0,
    }),
  );
  if (failed > 0) process.exit(1);
}

main();
