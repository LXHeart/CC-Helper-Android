/**
 * L1 单测 · WXML 事件冒泡语义模拟器（2026-10-25 审查批次 3 回归的公共设施）
 * ============================================================================
 * 给 CR-004 / CR-011 / CR-012 的回归测试共用：按**微信小程序的事件语义**在 WXML 节点树上
 * 模拟一次 tap ——
 *   - `bindtap`：执行处理函数后**继续冒泡**到父节点；
 *   - `catchtap`：执行处理函数后**阻止冒泡**；
 *   - 节点上没绑任何 tap → 直接向上冒泡；
 *   - WXML 绑了页面上**不存在**的方法 → 抛错（真机只会静默忽略 → 这里必须显式失败，
 *     否则「容器 catchtap 绑了个拼错的名字」也能让断言假绿）。
 *
 * ⚠️ 文件名**不带 `.test.js`** → 不被 `node --test` 的 glob 收集，也不计入
 *   `tools/docnums.js` 的测试文件数（约定见 `_page-helpers.js`）。
 * ⚠️ 这只是**冒泡路径**的证明，**不是真实点击**：真实点击级验证由开发者工具
 *   （miniprogram-automator）走查，见 CR-004 的处理记录。
 */
"use strict";

const fs = require("node:fs");
const path = require("node:path");

const ROOT = path.resolve(__dirname, "..");

/** 解析 WXML 为节点树（只认标签 / 属性 / 嵌套；注释先剥掉；属性值里的 `>` 由引号包住不会误切）。 */
function parseWxml(src){
  const text = String(src).replace(/<!--[\s\S]*?-->/g, "");
  const root = { tag: "#root", attrs: {}, children: [], parent: null };
  let cur = root;
  const re = /<(\/?)([a-zA-Z][\w:-]*)((?:\s+[^\s=>/]+(?:="[^"]*")?)*)\s*(\/?)>/g;
  let m;
  let last = 0;
  while ((m = re.exec(text)) !== null){
    // 标签之间的文本 → `#text` 节点（模板表达式 `{{item.val}}` 等靠它才能被断言「确实渲染了」）
    const gap = text.slice(last, m.index).trim();
    if (gap) cur.children.push({ tag: "#text", attrs: {}, children: [], text: gap, parent: cur });
    last = m.index + m[0].length;
    const closing = m[1] === "/";
    const tag = m[2];
    if (closing){
      if (cur.tag !== tag) throw new Error("WXML 标签不匹配：期望 </" + cur.tag + ">，实得 </" + tag + ">");
      cur = cur.parent || root;
      continue;
    }
    const attrs = {};
    for (const am of (m[3] || "").matchAll(/([^\s=]+)(?:="([^"]*)")?/g)){
      attrs[am[1]] = am[2] === undefined ? "" : am[2];
    }
    const node = { tag: tag, attrs: attrs, children: [], parent: cur };
    cur.children.push(node);
    if (!m[4]) cur = node;                      // 非自闭合 → 进入
  }
  return root;
}

function loadWxml(rel){
  return parseWxml(fs.readFileSync(path.join(ROOT, rel), "utf8"));
}

/** 静态 class token（`{{...}}` 片段忽略）。 */
function classTokens(node){
  const raw = (node.attrs && node.attrs["class"]) || "";
  return raw.replace(/\{\{[^}]*\}\}/g, " ").split(/\s+/).filter(Boolean);
}
function hasClass(node, cls){ return classTokens(node).indexOf(cls) >= 0; }

function findAll(root, pred){
  const out = [];
  (function walk(n){
    for (const c of n.children){ if (pred(c)) out.push(c); walk(c); }
  })(root);
  return out;
}
function find(root, pred){ return findAll(root, pred)[0] || null; }

/** `data-xxx` → dataset（键转小驼峰；值含 `{{` 时用 override 里的同名值，否则保留模板原文）。 */
function datasetOf(node, override){
  const ds = {};
  for (const k in node.attrs){
    if (k.indexOf("data-") !== 0) continue;
    const key = k.slice(5).replace(/-([a-z])/g, (_, c) => c.toUpperCase());
    const v = node.attrs[k];
    ds[key] = (/\{\{/.test(v) && override && key in override) ? override[key] : v;
  }
  return ds;
}

/**
 * 在 `node` 上模拟一次 tap，按微信语义冒泡；返回实际触发的处理函数名序列（自下而上）。
 * @param {Object} page   页面实例（处理函数在它上面）
 * @param {Object} node   目标节点
 * @param {Object} [override] 目标节点模板化 dataset 的实值（如 `{ iso: "2026-01-01" }`）
 */
function tap(page, node, override){
  const fired = [];
  let n = node;
  let isTarget = true;
  while (n && n.tag !== "#root"){
    const catchH = n.attrs.catchtap;
    const bindH = n.attrs.bindtap;
    const name = catchH || bindH;
    if (name){
      if (typeof page[name] !== "function"){
        throw new Error("WXML 绑定了页面上不存在的方法：" + name + "（真机会静默忽略 → 这里必须显式失败）");
      }
      const ev = { type: "tap", currentTarget: { dataset: datasetOf(n, isTarget ? override : null) },
                   target: { dataset: datasetOf(node, override) } };
      page[name](ev);
      fired.push(name);
      if (catchH) break;                         // catch → 阻止冒泡
    }
    isTarget = false;
    n = n.parent;
  }
  return fired;
}

module.exports = { parseWxml: parseWxml, loadWxml: loadWxml, classTokens: classTokens, hasClass: hasClass,
                   find: find, findAll: findAll, datasetOf: datasetOf, tap: tap };
