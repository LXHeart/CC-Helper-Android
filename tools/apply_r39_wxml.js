#!/usr/bin/env node
/**
 * r39 · 给 7 个页面插入「读盘失败态」的 WXML 分支
 *
 * ⚠️ **插入位置铁律**（判据 D-2 · §2.2 四类状态契约）：
 *   顺序必须是 `loading` → `loadError` → 空态 → 内容。
 *   → 插在 `wx:if="{{loading}}"` 那一行**之后**、`<block wx:else>` **之前**。
 *   ⚠️ **绝不能**插在 `wx:else` 之后 —— 那样 `loadError` 分支永远进不去（假绿）。
 * ⚠️ `detail` 页多一个 `wx:elif="{{notFound}}"` —— 插在它**之后**（仍在 `<block wx:else>` 之前）。
 */
"use strict";
const fs = require("fs");
const path = require("path");
const ROOT = path.join(__dirname, "..");

const BLOCK = [
  "",
  "  <!-- ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 · 判据 D-1/D-4/D-6）：",
  "   *   必须**排在 `loading` 之后、内容之前**，且**不得**复用空态文案",
  "   *   （说「没有」= 谎报 = 用户以为是自己没记过 → 会重记一遍 → 污染真数据）。 -->",
  "  <view wx:elif=\"{{loadError}}\" class=\"card err-card\">",
  "    <view class=\"err-t\">{{L.loadError}}</view>",
  "    <view class=\"err-h\">{{L.loadErrorHint}}</view>",
  "    <button class=\"btn-ghost retry-btn\" bindtap=\"onRetry\">{{L.retry}}</button>",
  "  </view>"
].join("\n");

/** 每页：WXML 里 `loading` 那行的锚点 + 其后需跳过的行数（detail 多一行 notFound） */
const PAGES = [
  { name: "home",     anchor: "  <view class=\"loading\" wx:if=\"{{loading}}\">{{L.title}}</view>", skip: 0 },
  { name: "alert",    anchor: "  <view class=\"loading\" wx:if=\"{{loading}}\">{{L.title}}</view>", skip: 0 },
  { name: "category", anchor: "  <view class=\"loading\" wx:if=\"{{loading}}\">{{L.title}}</view>", skip: 0 },
  { name: "detail",   anchor: "  <view class=\"loading\" wx:if=\"{{loading}}\">{{L.title}}</view>", skip: 1 },
  { name: "settings", anchor: "  <view class=\"loading\" wx:if=\"{{loading}}\">{{L.title}}</view>", skip: 0 },
  { name: "tools",    anchor: "  <view class=\"loading\" wx:if=\"{{loading}}\">{{L.empty}}</view>", skip: 0 },
  { name: "add",      anchor: "  <view class=\"loading\" wx:if=\"{{loading}}\">{{L.title}}</view>", skip: 0 }
];

let errs = 0;
for (const p of PAGES) {
  const file = `miniprogram/pages/${p.name}/index.wxml`;
  const abs = path.join(ROOT, file);
  let src = fs.readFileSync(abs, "utf8");

  if (src.indexOf("loadError") >= 0) { console.log("⏭  " + file + " —— 已有 loadError 分支"); continue; }

  const idx = src.indexOf(p.anchor);
  if (idx < 0) { console.log("❌ " + file + " —— 找不到 loading 锚点"); errs++; continue; }

  // 定位插入点：锚点行结束（换行）之后；detail 要再跳过 notFound 那一行
  let insertAt = idx + p.anchor.length;
  if (p.skip > 0) {
    const nl = src.indexOf("\n", insertAt);
    insertAt = nl + 1;
    const notFoundLine = src.slice(nl + 1, src.indexOf("\n", nl + 1));
    if (notFoundLine.indexOf("notFound") < 0) {
      console.log("❌ " + file + " —— 期望 notFound 行，实际是：" + notFoundLine.trim());
      errs++; continue;
    }
  }

  // 插入点后应是空行 + `<block wx:else>` —— 我们把空行留给 BLOCK 自带
  src = src.slice(0, insertAt) + BLOCK + "\n" + src.slice(insertAt);
  fs.writeFileSync(abs, src, "utf8");
  console.log("✅ " + file);
}
process.exit(errs > 0 ? 1 : 0);
