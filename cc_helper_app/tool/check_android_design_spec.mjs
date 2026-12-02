#!/usr/bin/env node
// ============================================================================
// tool/check_android_design_spec.mjs —— 「只引用、不重复色值」守卫
// ----------------------------------------------------------------------------
// 依据：docs/android/design/android-design-tokens.md §0.1-3（引用关系）
//       + AD-042（docs/android/history/decisions.md）
//
// 【证明什么】
//   docs/design/design-spec.md（Android 视觉与交互规范）对 Android 令牌
//   **只有引用、没有第二份规范性色值**：
//     R1 正文（「## 变更记录」之前）不得出现任何色值字面量：
//        #RGB / #RGBA / #RRGGBB / #RRGGBBAA、rgb()/rgba()、hsl()/hsla()、H337° 这类色相写法；
//     R2 正文必须引用 Android 唯一真源 `docs/android/design/android-design-tokens.md`；
//     R3 正文不得再把原型侧 `prototypes/design-tokens.md` 称为「唯一真源 / 唯一权威」，
//        也不得自称「以该节 / 本节为准」来登记取值；
//     R4 §1.5 必须存在，列出 accent-6 / accent-bg-6 / accent-7 / accent-bg-7 四个令牌名，
//        并指向真源；
//     R5 被引用的真源必须真实存在，且 §3 里确有这四个令牌行（引用不是空指针）。
//   「## 变更记录」及之后是历史，保留当时的色值登记，不判定。
//
// 【为什么用 node】
//   这是对 Markdown 文档的文本检查，与 Dart 侧三条守卫（check_tokens /
//   check_contrast / scan_bare_colors）互不依赖；纯 node、零依赖、秒级。
//
// 【用法】
//   node cc_helper_app/tool/check_android_design_spec.mjs          # 人读输出
//   node cc_helper_app/tool/check_android_design_spec.mjs --json   # 机器可读输出
//
// 退出码：0 = 全部通过；1 = 存在违规；2 = 执行错误（文件缺失 / 结构不符）。
// ============================================================================

import { existsSync, readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(here, '..', '..');
const specPath = 'docs/design/design-spec.md';
const truthPath = 'docs/android/design/android-design-tokens.md';

/** 一处违规。 */
class Finding {
  constructor(rule, line, text, detail) {
    this.rule = rule;
    this.line = line; // 1 起；规则级问题为 0
    this.text = text;
    this.detail = detail;
  }
}

const HEX = /#(?:[0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{4}|[0-9a-fA-F]{3})\b/g;
const FUNC = /\b(?:rgb|rgba|hsl|hsla)\(/gi;
const HUE = /\bH\d{1,3}(?:\.\d+)?°/g;

/** 去掉会误报的 `#`：行首标题井号、页内锚点链接 `](#…)`。 */
function stripNonColorHashes(line) {
  return line.replace(/^\s*#+\s*/, '').replace(/\]\(#[^)]*\)/g, '');
}

/** 切出 §1.5 小节（到下一个三级 / 二级标题或分隔线为止）。 */
function section(body, headingRe) {
  const lines = body.split('\n');
  const start = lines.findIndex((l) => headingRe.test(l));
  if (start < 0) return null;
  let end = lines.length;
  for (let i = start + 1; i < lines.length; i++) {
    if (/^#{2,3}\s/.test(lines[i]) || /^---\s*$/.test(lines[i])) {
      end = i;
      break;
    }
  }
  return { start: start + 1, lines: lines.slice(start, end) };
}

/** 执行全部规则；返回违规数组（不抛异常，结构问题以 R0 返回）。 */
export function checkDesignSpec(markdown, truthMarkdown) {
  const out = [];
  const cut = markdown.search(/^## 变更记录\s*$/m);
  if (cut < 0) {
    out.push(new Finding('R0', 0, '', '找不到「## 变更记录」小节，无法区分正文与历史'));
    return out;
  }
  const body = markdown.slice(0, cut);
  const lines = body.split('\n');

  // R1：正文不得有色值字面量。
  lines.forEach((raw, i) => {
    const line = stripNonColorHashes(raw);
    for (const [re, kind] of [[HEX, 'hex'], [FUNC, 'rgb/hsl 函数'], [HUE, 'H° 色相']]) {
      re.lastIndex = 0;
      let m;
      while ((m = re.exec(line)) !== null) {
        out.push(new Finding('R1', i + 1, m[0], `正文出现${kind}色值字面量`));
      }
    }
  });

  // R2：正文必须引用 Android 唯一真源。
  if (!body.includes('android-design-tokens.md')) {
    out.push(new Finding('R2', 0, '', '正文没有引用 docs/android/design/android-design-tokens.md'));
  }

  // R3：不得再把原型 design-tokens.md 当唯一真源 / 自称取值依据。
  lines.forEach((raw, i) => {
    // 以表格单元格 / 句子为片段判断，避免同一行里「已改为真源」与「原型」并存时误报。
    const segments = raw.split(/\||。/);
    for (const seg of segments) {
      const protoRef = /(?<!android\/)design-tokens\.md/.test(seg) && !seg.includes('android-design-tokens.md');
      if (protoRef && /唯一(令牌|设计)?(真源|权威|来源)/.test(seg)) {
        out.push(new Finding('R3', i + 1, seg.trim().slice(0, 80), '仍把原型侧 design-tokens.md 称为唯一真源 / 唯一权威'));
      }
      if (/以(该节|本节)为准/.test(seg)) {
        out.push(new Finding('R3', i + 1, seg.trim().slice(0, 80), '正文自称取值依据（以该节 / 本节为准）'));
      }
    }
  });

  // R4：§1.5 存在、四令牌齐、指向真源。
  const s15 = section(body, /^###\s+1\.5\b/);
  if (!s15) {
    out.push(new Finding('R4', 0, '', '找不到「### 1.5」小节'));
  } else {
    const text = s15.lines.join('\n');
    for (const name of ['--accent-6', '--accent-bg-6', '--accent-7', '--accent-bg-7']) {
      if (!text.includes(name)) {
        out.push(new Finding('R4', s15.start, name, '§1.5 缺少令牌名'));
      }
    }
    if (!text.includes('android-design-tokens.md')) {
      out.push(new Finding('R4', s15.start, '', '§1.5 没有指向 docs/android/design/android-design-tokens.md'));
    }
  }

  // R5：被引用的真源里确有这四行（表行第一格反引号包住令牌名）。
  if (truthMarkdown !== null) {
    for (const name of ['accent-6', 'accent-bg-6', 'accent-7', 'accent-bg-7']) {
      const re = new RegExp(`^\\|\\s*\`${name}\`\\s*\\|\\s*\`[^\\\`|]+\`\\s*\\|\\s*\`[^\\\`|]+\`\\s*\\|`, 'm');
      if (!re.test(truthMarkdown)) {
        out.push(new Finding('R5', 0, name, `真源 ${truthPath} 缺少「${name}」表行（浅色 / 深色两列）`));
      }
    }
  } else {
    out.push(new Finding('R5', 0, '', `找不到真源 ${truthPath}`));
  }
  return out;
}

/** 只有被直接执行时才跑 CLI（被 import 做自检时不跑）。 */
function main() {
  const asJson = process.argv.includes('--json');
  const specAbs = resolve(repoRoot, specPath);
  const truthAbs = resolve(repoRoot, truthPath);
  if (!existsSync(specAbs)) {
    process.stderr.write(`执行失败：找不到 ${specAbs}\n`);
    process.exit(2);
  }
  const markdown = readFileSync(specAbs, 'utf8');
  const truth = existsSync(truthAbs) ? readFileSync(truthAbs, 'utf8') : null;
  const findings = checkDesignSpec(markdown, truth);
  if (asJson) {
    process.stdout.write(`${JSON.stringify({ spec: specPath, truthSource: truthPath, ok: findings.length === 0, findings })}\n`);
  } else {
    process.stdout.write(`「只引用、不重复色值」守卫 · ${specPath}\n`);
    process.stdout.write(`  真源：${truthPath}；判定范围：正文（「## 变更记录」之前），历史不判定\n`);
    if (findings.length === 0) {
      process.stdout.write('结果：✅ 正文对 Android 令牌只有引用，没有 hex / rgb / hsl / H° 色值；§1.5 四令牌指向真源且真源确有对应行\n');
    } else {
      process.stdout.write(`结果：❌ ${findings.length} 处违规\n`);
      for (const f of findings) {
        process.stdout.write(`  [${f.rule}]${f.line ? ` 第 ${f.line} 行` : ''} ${f.text ? `「${f.text}」` : ''}${f.detail}\n`);
      }
    }
  }
  process.exit(findings.length === 0 ? 0 : 1);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main();
}
