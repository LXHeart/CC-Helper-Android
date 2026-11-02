#!/usr/bin/env node
/**
 * wxml_balance.js —— WXML 标签配平校验（r35 · B5 配套工具）
 *
 * ⚠️ **为什么需要它**：小程序里 WXML 标签不配平**不报错、不红屏**，
 *   表现是「某个区块静默不渲染」→ 排查成本极高（本轮 SA-01 改造时手滑写坏过一次）。
 *   → 每次改 WXML 结构后跑一遍，30 秒内发现问题。
 *
 * 口径：
 *   ① 注释 `<!-- ... -->` 内的一切不参与配平
 *   ② 自闭合标签（`<image ... />`、`<input ... />`）不参与配平
 *   ③ `<block>` 参与配平（它是真标签）
 *   ④ 大小写不敏感（WXSS 类名不敏感，但标签名按小写归一）
 *   ⑤ 只校验「标签栈」层面，不校验属性与数据绑定
 *
 * 用法：node tools/wxml_balance.js [文件...]   （不传参数 = 全量扫 miniprogram 下所有 .wxml）
 */
"use strict";
const fs = require("fs");
const path = require("path");

const ROOT = path.resolve(__dirname, "..");
const VOID_TAGS = new Set(["image", "input", "br", "hr", "meta", "link", "import", "include", "wxs"]);

/** 去掉注释，返回「非注释部分」与「注释区间」的映射 */
function stripComments(src) {
  const keep = new Array(src.length).fill(true);
  let i = 0;
  while (i < src.length) {
    if (src.startsWith("<!--", i)) {
      const end = src.indexOf("-->", i + 4);
      const stop = end === -1 ? src.length : end + 3;
      for (let k = i; k < stop; k++) keep[k] = false;
      i = stop;
      continue;
    }
    i++;
  }
  return keep;
}

/** 校验单个文件，返回错误数组 */
function checkFile(file, abs) {
  const src = fs.readFileSync(abs, "utf8");
  const keep = stripComments(src);
  const stack = [];
  const errors = [];
  const re = /<\/?([a-zA-Z][a-zA-Z0-9-]*)([^>]*?)(\/?)>/g;
  let m;
  let line = 1;
  let lastIdx = 0;

  const lineAt = (idx) => {
    let n = 1;
    for (let k = 0; k < idx && k < src.length; k++) if (src[k] === "\n") n++;
    return n;
  };

  while ((m = re.exec(src)) !== null) {
    // 注释内的标签一律跳过
    if (!keep[m.index]) continue;

    const raw = m[0];
    const tag = m[1].toLowerCase();
    const selfClose = m[3] === "/";
    const isClose = raw.startsWith("</");

    if (isClose) {
      const top = stack.pop();
      if (!top) {
        errors.push(lineAt(m.index) + ": 多余的结束标签 </" + tag + ">");
      } else if (top.tag !== tag) {
        errors.push(lineAt(m.index) + ": 结束标签 </" + tag + "> 与未闭合的 <" + top.tag +
          ">（第 " + top.line + " 行）不匹配");
        // 栈已弹出，继续往下走让后续错误也报出来
      }
    } else if (!selfClose) {
      // ⚠️ **`image` / `input` 等标签在 WXML 里两种写法都合法**：
      //    自闭合 `<image ... />`（不推栈）· 显式闭合 `<image ...></image>`（**必须配平**）
      //    → 统一规则：**只有自闭合形式才跳过**，显式写了结束标签就必须成对。
      stack.push({ tag, line: lineAt(m.index) });
    }
    lastIdx = m.index;
  }

  for (const s of stack) {
    errors.push(s.line + ": <" + s.tag + "> 未闭合");
  }
  return errors;
}

function walk(dir, out) {
  for (const name of fs.readdirSync(dir)) {
    const abs = path.join(dir, name);
    const st = fs.statSync(abs);
    if (st.isDirectory()) walk(abs, out);
    else if (name.endsWith(".wxml")) out.push(abs);
  }
  return out;
}

const args = process.argv.slice(2);
let files;
if (args.length) {
  files = args.map((a) => (path.isAbsolute(a) ? a : path.resolve(ROOT, a)));
} else {
  files = walk(path.join(ROOT, "miniprogram"), []);
}

let bad = 0;
for (const abs of files) {
  if (!fs.existsSync(abs)) {
    console.log("❌ 文件不存在：" + abs);
    bad++;
    continue;
  }
  const errs = checkFile(abs, abs);
  const rel = path.relative(ROOT, abs);
  if (errs.length) {
    bad++;
    console.log("❌ " + rel);
    for (const e of errs) console.log("   " + e);
  }
}
if (bad) {
  console.log("\n🔴 " + bad + " 个 WXML 标签不配平（小程序里不报错 = 静默不渲染，必须修）");
  process.exit(1);
}
console.log("✅ WXML 标签配平检查通过（" + files.length + " 个文件）");
