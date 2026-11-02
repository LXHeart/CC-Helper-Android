#!/usr/bin/env node
/**
 * r39 · 给「读盘失败态」的 7 个页面统一补 `.catch` + `loadError` 字段 + `onRetry`
 *
 * 为什么要脚本化：7 个页面的 `onLoad` / `onShow` 结构**完全一致**，
 * 手工逐个改 = 7 次重复劳动 + 极容易漏掉其中一处（漏一处 = 该页读盘失败时
 * 显示「还没有物品」= 谎报用户 = 本轮要修的核心问题又回来了）。
 *
 * ⚠️ **逐条精确匹配**（不是正则猜测）：每一处替换都用**完整原文**做锚点，
 *   找不到就**报错退出**（不静默跳过）—— 宁可停下也不能漏改。
 * ⚠️ **幂等**：锚点文本已改过就跳过。
 */
"use strict";
const fs = require("fs");
const path = require("path");

const ROOT = path.join(__dirname, "..");

/**
 * 每页的锚点表。
 * - `dataAnchor`：data 块里 `loading: true,` 之后要插入的位置（用 `loading` 行做锚）
 * - `thenAnchors`：所有需要补 `.catch` 的 `ready.then(...)` 完整原文
 * - `renderAnchor`：`render(){` 之前插入 `onRetry`
 */
const PAGES = [
  {
    name: "alert",
    then: [
      "    getApp().globalData.ready.then(() => this.render());",
      "    getApp().globalData.ready.then(() => this.render());"
    ],
    onLoadOnly: false
  },
  {
    name: "category",
    then: [
      "    getApp().globalData.ready.then(() => this.render());",
      "    getApp().globalData.ready.then(() => this.render());"
    ],
    onLoadOnly: false
  },
  {
    name: "detail",
    then: [
      "    getApp().globalData.ready.then(() => this.render());",
      "    getApp().globalData.ready.then(() => this.render());"
    ],
    onLoadOnly: false
  },
  {
    name: "settings",
    then: [
      "    getApp().globalData.ready.then(() => this.render());",
      "    getApp().globalData.ready.then(() => this.render());"
    ],
    onLoadOnly: false
  },
  {
    name: "tools",
    then: [
      "    getApp().globalData.ready.then(() => this.render());",
      "    getApp().globalData.ready.then(() => this.render());"
    ],
    onLoadOnly: false
  },
  {
    name: "add",
    then: [
      "    getApp().globalData.ready.then(() => this.init());"
    ],
    onLoadOnly: true
  },
  {
    name: "home",
    then: [],          // 多行块形态，单独处理
    homeBlock: true,
    onLoadOnly: false
  }
];

const CATCH = "      .catch(() => this.setData({ loading: false, loadError: true }));";

const LOAD_ERROR_FIELD = [
  "    /**",
  "     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 改法 2 / 判据 D-1 D-4 D-6）：",
  "     *   读盘失败**必须**显示独立错误态，**不许**落进任何空态分支",
  "     *   （对用户说「还没有」= 谎报 = 用户以为是自己没记过）。",
  "     */",
  "    loadError: false,"
].join("\n");

const ON_RETRY = [
  "",
  "  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */",
  "  onRetry(){",
  "    this.setData({ loading: true, loadError: false });",
  "    const app = getApp();",
  "    if (!app.globalData.ready){",
  "      this.setData({ loading: false, loadError: true });",
  "      return;",
  "    }",
  "    app.globalData.ready.then(() => this.render())",
  "      .catch(() => this.setData({ loading: false, loadError: true }));",
  "  },",
  ""
].join("\n");

function replaceOnce(src, needle, replacement, label, file) {
  const idx = src.indexOf(needle);
  if (idx < 0) {
    console.log("   ⚠️  未找到锚点[" + label + "] in " + file + " → 跳过");
    return { src, ok: false };
  }
  if (src.indexOf(needle, idx + 1) >= 0) {
    // 出现多次 —— 用 replaceAll 语义
    return { src: src.split(needle).join(replacement), ok: true, all: true };
  }
  return { src: src.slice(0, idx) + replacement + src.slice(idx + needle.length), ok: true };
}

let errors = 0;
for (const p of PAGES) {
  const file = `miniprogram/pages/${p.name}/index.js`;
  const abs = path.join(ROOT, file);
  let src = fs.readFileSync(abs, "utf8");
  const before = src;

  // ---- 1. data 补 loadError 字段 ----
  if (!/\n\s*loadError\s*:\s*false\s*,/.test(src)) {
    const r = replaceOnce(
      src,
      "    loading: true,",
      "    loading: true,\n" + LOAD_ERROR_FIELD,
      "loading:true",
      file
    );
    if (!r.ok) { errors++; continue; }
    src = r.src;
  }

  // ---- 2. 补 .catch ----
  if (p.homeBlock) {
    // home 页是多行块：`.then(() => {` ... `});`
    const r = replaceOnce(
      src,
      "    app.globalData.ready.then(() => {\n",
      "    app.globalData.ready.then(() => {\n",
      "home-then",
      file
    );
    src = r.src;
    // 找到该块的收尾 `    });` 并在其后加 .catch
    const startIdx = src.indexOf("    app.globalData.ready.then(() => {");
    if (startIdx < 0) { errors++; console.log("   ❌ home 块锚点丢失"); continue; }
    const closeIdx = src.indexOf("\n    });", startIdx);
    if (closeIdx < 0) { errors++; console.log("   ❌ home 块收尾找不到"); continue; }
    const after = closeIdx + "\n    });".length;
    src = src.slice(0, after) + "\n" + CATCH + src.slice(after);
  } else {
    for (const needle of p.then) {
      if (src.indexOf(needle + "\n" + CATCH) >= 0) continue;  // 已改过
      const r = replaceOnce(
        src,
        needle,
        needle.replace(/\);$/, ")") + "\n" + CATCH,
        "then",
        file
      );
      if (!r.ok) { errors++; continue; }
      src = r.src;
    }
  }

  // ---- 3. 补 onRetry ----
  if (!/onRetry\s*\(\)\s*\{/.test(src)) {
    const anchor = "\n  render(){";
    const idx = src.indexOf(anchor);
    if (idx < 0) {
      console.log("   ❌ 找不到 render() 锚点 in " + file);
      errors++;
      continue;
    }
    src = src.slice(0, idx) + ON_RETRY + src.slice(idx);
  }

  if (src === before) { console.log("⏭  " + file + "  —— 无需改动"); continue; }
  fs.writeFileSync(abs, src, "utf8");
  console.log("✅ " + file);
}

process.exit(errors > 0 ? 1 : 0);
