#!/usr/bin/env node
/**
 * UX-A-29 专项扫描器（可复现版）
 *
 * 目的：找出所有 `globalData.ready.then(` 语句中**缺 `.catch`** 的位置。
 *
 * ⚠️ 为什么不能直接用 grep / 单行正则：
 *   1. `ready.then(` 会出现在 **JSDoc 注释**里（`docs/` 注释模板），不是真代码；
 *   2. 多行块形态 `ready.then(function(){ ... }).catch(...)` —— 块内 `self.render();`
 *      的分号会让「按分号截断语句」的朴素做法**提前终止**，把已有 `.catch` 的合规代码
 *      误判成违规（本轮真实踩过：误报 17 处，真实只有 12 处）；
 *   3. `.then(fn, onErr)` 二参写法是**合法**的错误处理，不算违规。
 *
 * 本脚本的做法：
 *   - 先做**词法级剥离**：行注释、块注释与字符串内容替换成空格，保留行列不变；
 *   - 再在剥离后的代码上做**括号配对**，定位 `then(` 的完整实参区间；
 *   - 再看紧跟其后的链式调用是否含 `.catch(`，或实参是否有第二参数（顶层逗号）。
 *
 * 用法：node tools/scan_ready_then.js          → 列出违规
 *       node tools/scan_ready_then.js --json   → 输出 JSON（供闸门复用）
 */
"use strict";
const fs = require("fs");
const path = require("path");

const ROOT = path.join(__dirname, "..");
const SRC = path.join(ROOT, "miniprogram");

/** 递归收集所有 .js 文件 */
function walk(dir, acc) {
  acc = acc || [];
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) {
      if (e.name === "node_modules") continue;
      walk(p, acc);
    } else if (e.name.endsWith(".js")) {
      acc.push(p);
    }
  }
  return acc;
}

/**
 * 词法级剥离：把注释与字符串内容替换为等长空格（保留换行），使行号/列号不变。
 * 这样后续正则匹配只命中真代码。
 */
function stripCommentsAndStrings(src) {
  const out = src.split("");
  const n = src.length;
  let i = 0;
  let state = "code"; // code | lineComment | blockComment | sq | dq | tpl
  while (i < n) {
    const c = src[i];
    const c2 = src[i + 1];
    if (state === "code") {
      if (c === "/" && c2 === "/") { state = "lineComment"; out[i] = " "; out[i + 1] = " "; i += 2; continue; }
      if (c === "/" && c2 === "*") { state = "blockComment"; out[i] = " "; out[i + 1] = " "; i += 2; continue; }
      if (c === '"') { state = "dq"; out[i] = " "; i += 1; continue; }
      if (c === "'") { state = "sq"; out[i] = " "; i += 1; continue; }
      if (c === "`") { state = "tpl"; out[i] = " "; i += 1; continue; }
      i += 1; continue;
    }
    if (state === "lineComment") {
      if (c === "\n") { state = "code"; i += 1; continue; }
      out[i] = " "; i += 1; continue;
    }
    if (state === "blockComment") {
      if (c === "*" && c2 === "/") { out[i] = " "; out[i + 1] = " "; i += 2; state = "code"; continue; }
      if (c !== "\n") out[i] = " ";
      i += 1; continue;
    }
    // 字符串
    if (c === "\\") { out[i] = " "; if (i + 1 < n && src[i + 1] !== "\n") out[i + 1] = " "; i += 2; continue; }
    if ((state === "dq" && c === '"') || (state === "sq" && c === "'") || (state === "tpl" && c === "`")) {
      out[i] = " "; state = "code"; i += 1; continue;
    }
    if (c !== "\n") out[i] = " ";
    i += 1;
  }
  return out.join("");
}

function lineOf(src, idx) {
  let line = 1;
  for (let i = 0; i < idx && i < src.length; i++) if (src[i] === "\n") line++;
  return line;
}

function scan() {
  const files = walk(SRC);
  const violations = [];
  const compliant = [];
  let totalThen = 0;

  for (const f of files) {
    const raw = fs.readFileSync(f, "utf8");
    const code = stripCommentsAndStrings(raw);
    const rel = path.relative(ROOT, f);

    const re = /ready\s*\.\s*then\s*\(/g;
    let m;
    while ((m = re.exec(code)) !== null) {
      totalThen++;
      const openIdx = m.index + m[0].length - 1; // '(' 的位置

      // ---- 括号配对，找到 then(...) 的收尾 ')' ----
      let depth = 0, closeIdx = -1;
      for (let k = openIdx; k < code.length; k++) {
        const ch = code[k];
        if (ch === "(") depth++;
        else if (ch === ")") { depth--; if (depth === 0) { closeIdx = k; break; } }
      }
      if (closeIdx < 0) continue;

      // ---- 实参区顶层逗号 → .then(fn, onErr) 二参写法 ----
      const args = code.slice(openIdx + 1, closeIdx);
      let d2 = 0, topComma = -1;
      for (let k = 0; k < args.length; k++) {
        const ch = args[k];
        if ("([{".includes(ch)) d2++;
        else if (")]}".includes(ch)) d2--;
        else if (ch === "," && d2 === 0) { topComma = k; break; }
      }
      const hasErrArg = topComma >= 0;

      // ---- 链尾是否紧跟 .catch( ----
      const tail = code.slice(closeIdx + 1, closeIdx + 200);
      const hasCatch = /^\s*\.\s*catch\s*\(/.test(tail);

      const rec = {
        file: rel,
        line: lineOf(code, m.index),
        text: raw.split("\n")[lineOf(code, m.index) - 1].trim().slice(0, 120)
      };

      if (hasCatch || hasErrArg) compliant.push(Object.assign({ via: hasCatch ? "catch" : "then2" }, rec));
      else violations.push(rec);
    }
  }
  return { files: files.length, totalThen, violations, compliant };
}

const res = scan();

/** ⚠️ **导出 `scan`**：让 `tools/minicheck.js` 的 UX-A-29 断言**复用同一份口径**
 *   （判据逻辑不重写第二遍 → 两套真相 = 迟早漂）。 */
if (typeof module !== "undefined" && module.exports){
  module.exports = { scan: scan, stripCommentsAndStrings: stripCommentsAndStrings };
}

if (require.main === module){
  if (process.argv.includes("--json")) {
    process.stdout.write(JSON.stringify(res, null, 2) + "\n");
  } else {
    console.log("JS 文件数：" + res.files);
    console.log("ready.then 语句总数：" + res.totalThen);
    console.log("合规（.catch / 二参）：" + res.compliant.length + "  真违规：" + res.violations.length);
    console.log("");
    res.violations.forEach(v => console.log("❌ " + v.file + ":" + v.line + "  " + v.text));
  }
  process.exit(res.violations.length > 0 ? 1 : 0);
}
