#!/usr/bin/env node
/**
 * tools/apply_r40_err_t.js —— r40 · 错误态标题/说明类的「值」统一到全局
 * ============================================================================
 * **为什么做这件事**（UX-A-13 的第二层）：
 *   UX-A-13 要求「错误态必须用 .err-card / .err-t / .err-h / .retry-btn」。
 *   r39 已把**类名**统一（22 处私有名 → 0 处）。
 *   但实测发现：全工程 **14 个 WXSS** 各自定义了一份 `.err-t`，
 *   共 **7 套不同的声明值**；`.err-h` 也有 **6 套**。
 *   → **类名统一了但值没统一** = 同一个语义、14 套真相 = 换个地方继续漂。
 *
 * **处置原则（按语义分三层，不按页面分）**：
 *   ① `.err-t`        → **错误标题**（真错误）→ 危险红 #C0392B（唯一语义）
 *   ② `.err-t-muted`  → **非错误的标题**（识别成功但没抽到字段 / 条目已不存在）
 *      → 深灰 #1F2D26（刻意不报红：没发生错误却报红 = 惊吓用户）
 *   ③ `.err-t-sub`    → **次级说明** → 浅灰 #5E6E65
 *
 * **⚠️ 关键区分（本次发现的一处真缺陷）**：
 *   `ledger/capture` / `todo/capture` / `weight/voice` 三页里，
 *   **失败态与空结果态共用同一个 `.err-t` 类**，靠页级改色区分：
 *     - 失败态（stage==='error'）的标题被染成了 **#1F2D26 深灰** ← **这是缺陷**
 *       （真错误却显示成中性灰 = 用户以为没出错）
 *     - 空结果态（stage==='empty'）的标题是深灰 ← 合理（没发生错误）
 *   → 修法：失败态改用 `.err-t`（红），空结果态改用 `.err-t-muted`（深灰）。
 *
 * **对比度**（祖先底色链 = `.err-card` 底 #FDEBE8）：
 *   - `.err-t` #C0392B on #FDEBE8 → 4.72:1 ✅
 *   - `.err-t-muted` #1F2D26 on #FDEBE8 → 12.47:1 ✅
 *   - `.err-h` #8A2B20 on #FDEBE8 → 7.45:1 ✅（比标题更深，说明文字更易读）
 *   - 迁移前 3 处 `.err-h` 用 #5E6E65 → 4.68:1（勉强合格，但与全局口径不一致）
 *
 * **用法**：`node tools/apply_r40_err_t.js [--dry]`
 * ============================================================================ */

const fs = require("fs");
const path = require("path");
const ROOT = path.join(__dirname, "..");
const DRY = process.argv.includes("--dry");

/** 改一个文件；找不到锚点就报错退出（绝不静默跳过）。 */
function edit(rel, fn){
  const p = path.join(ROOT, rel);
  const src = fs.readFileSync(p, "utf8");
  const out = fn(src);
  if (out === src){ console.error("✗ 未改动：" + rel + "（锚点没匹配上 → 已中止）"); process.exit(1); }
  if (!DRY){ fs.writeFileSync(p, out, "utf8"); }
  console.log((DRY ? "[dry] " : "✓ ") + rel);
  return out;
}

/** 精确删除一行（整行匹配，trim 后完全相同）。 */
function dropLine(src, exact){
  const lines = src.split("\n");
  const idx = lines.findIndex(function(l){ return l.trim() === exact; });
  if (idx < 0) return src;
  lines.splice(idx, 1);
  return lines.join("\n");
}

/** 把一行替换成另一行（整行匹配）。 */
function swapLine(src, from, to){
  const lines = src.split("\n");
  const idx = lines.findIndex(function(l){ return l.trim() === from; });
  if (idx < 0) return src;
  lines[idx] = to;
  return lines.join("\n");
}

// ──────────────────────────────────────────────────────────────────────────
// ① WXSS：删掉页级 `.err-t` / `.err-h` 定义（改由全局 app.wxss 统一提供）
//    ⚠️ **`.err-card` 的页级定义保留** —— 它们管的是**布局**（居中 / 内边距），
//       不是**颜色** → 属于「同一语义下的合理差异」，不收口。
// ──────────────────────────────────────────────────────────────────────────

// 纯红色系（4 套值）→ 直接删，用全局
const DROP_PURE_RED = [
  ["miniprogram/pages/kit/devtool.wxss",   ".err-t{ font-size:26rpx; color:#C0392B; }"],
  ["miniprogram/pages/kit/kinship.wxss",   ".err-t{ font-size:26rpx; color:#C0392B; }"],
  ["miniprogram/pages/kit/qrcode.wxss",    ".err-t{ font-size:26rpx; color:#C0392B; }"],
  ["miniprogram/pages/ledger/add.wxss",    ".err-t{ font-size:30rpx; color:#C0392B; }"],
  ["miniprogram/pages/ledger/index.wxss",  ".err-t{ font-size:30rpx; color:#C0392B; }"],
  ["miniprogram/pages/weight/add.wxss",    ".err-t{ font-size:30rpx; color:#C0392B; }"],
  ["miniprogram/pages/weight/detail.wxss", ".err-t{ font-size:30rpx; color:#C0392B; }"],
  ["miniprogram/pages/weight/index.wxss",  ".err-t{ font-size:30rpx; color:#C0392B; }"],
  ["miniprogram/pages/todo/export.wxss",   ".err-t{ font-size:30rpx; color:#C0392B; font-weight:600; }"],
  ["miniprogram/pages/todo/index.wxss",    ".err-t{ font-size:30rpx; color:#C0392B; font-weight:600; }"],
];

for (const [f, line] of DROP_PURE_RED){
  edit(f, function(s){ return dropLine(s, line); });
}

// 灰色系 → 换成修饰类（保留页级，因为语义不同）
const REPLACE_MODIFIER = [
  // todo/detail：「条目已不存在」= 非错误 → 浅灰次级说明
  ["miniprogram/pages/todo/detail.wxss",
   ".err-t{ font-size:30rpx; color:#5E6E65; }",
   ".err-t-sub{ font-size:30rpx; color:#5E6E65; }"],
];

for (const [f, from, to] of REPLACE_MODIFIER){
  edit(f, function(s){ return swapLine(s, from, to); });
}

// ⚠️ **深灰版 `.err-t` 的 3 页（capture ×2 + voice）必须删掉** ——
//    它们把全局的**红色** `.err-t` 覆盖成深灰 → 真错误的标题显示成中性灰。
//    失败态已在 WXML 段改成 `.err-t`（红），空态改成 `.err-t-muted`（深灰）。
//    只把 `line-height:1.6` 保留到 `.err-t-muted`。
const DROP_MUTED_ERR_T = [
  ["miniprogram/pages/ledger/capture.wxss",
   ".err-t{ font-size:32rpx; font-weight:700; color:#1F2D26; }",
   ".err-t-muted{ line-height:1.6; }"],
  ["miniprogram/pages/weight/voice.wxss",
   ".err-t{ font-size:32rpx; font-weight:700; color:#1F2D26; }",
   ".err-t-muted{ line-height:1.6; }"],
];

for (const [f, from, to] of DROP_MUTED_ERR_T){
  edit(f, function(s){ return swapLine(s, from, to); });
}

// ──────────────────────────────────────────────────────────────────────────
// ② WXSS：`.err-h` 的页级定义 → 删（全局已给 #8A2B20）
//    ⚠️ 但要**保留行高差异**（capture/voice 的 line-height:1.6 是长说明文本）
//    → 改成只覆盖 line-height / margin-top 的修饰规则，不覆盖颜色。
// ──────────────────────────────────────────────────────────────────────────

const ERR_H = [
  // [文件, 原行, 替换为(null=删除)]
  ["miniprogram/pages/todo/index.wxss",
   ".err-h{ font-size:26rpx; color:#5E6E65; margin-top:14rpx; }", null],
  ["miniprogram/pages/todo/export.wxss",
   ".err-h{ font-size:26rpx; color:#5E6E65; margin-top:14rpx; }", null],
  ["miniprogram/pages/ledger/capture.wxss",
   ".err-h{ font-size:26rpx; color:#5E6E65; line-height:1.6; margin-top:14rpx; }",
   ".err-h{ margin-top:14rpx; line-height:1.6; }"],
  ["miniprogram/pages/weight/voice.wxss",
   ".err-h{ font-size:26rpx; color:#5E6E65; line-height:1.6; margin-top:14rpx; }",
   ".err-h{ margin-top:14rpx; line-height:1.6; }"],
  // todo/capture：`.err-t` 原本是**深灰**版（失败态+空态共用）→ 失败态已在 WXML 改成
  //   红色的 `.err-t`（走全局），空态改成 `.err-t-muted`（深灰，走全局）
  //   → 页级这条**必须删**（否则它会把全局的红 `.err-t` 覆盖成深灰 = 假绿）
  //   → 只保留 `line-height:1.6` 到 `.err-t-muted`（长说明文本的行高差异）
  ["miniprogram/pages/todo/capture.wxss",
   ".err-t{ font-size:32rpx; font-weight:700; color:#1F2D26; line-height:1.6; }",
   ".err-t-muted{ line-height:1.6; }"],
];

for (const [f, from, to] of ERR_H){
  edit(f, function(s){
    const out = to === null ? dropLine(s, from) : swapLine(s, from, to);
    if (out === s) return s;
    return out;
  });
}

// ──────────────────────────────────────────────────────────────────────────
// ③ WXML：capture / voice 三页的「失败态 vs 空结果态」区分类名
//    失败态 → `.err-t`（红）；空结果态 → `.err-t-muted`（深灰）
// ──────────────────────────────────────────────────────────────────────────

const WXML_SPLIT = [
  // [文件, 失败态锚点(唯一), 空态锚点(唯一)]
  ["miniprogram/pages/ledger/capture.wxml",
   '<view class="err-t">{{errTitle}}</view>',
   '<view class="err-t">{{emptyTitle}}</view>'],
  ["miniprogram/pages/todo/capture.wxml",
   '<view class="err-t">{{errHint}}</view>',
   '<view class="err-t">{{L.capture.empty}}</view>'],
  ["miniprogram/pages/weight/voice.wxml",
   '<view class="err-t">{{L.voice.errorTitle}}</view>',
   '<view class="err-t">{{L.voice.emptyHint}}</view>'],
];

for (const [f, errAnchor, emptyAnchor] of WXML_SPLIT){
  edit(f, function(s){
    let out = s;
    // 先改空态（避免 errHint/errTitle 误伤）
    out = out.split(emptyAnchor).join(emptyAnchor.replace('class="err-t"', 'class="err-t-muted"'));
    // 再改失败态
    out = out.split(errAnchor).join(errAnchor.replace('class="err-t"', 'class="err-t"'));
    return out;
  });
}

// ──────────────────────────────────────────────────────────────────────────
// ④ todo/detail 的 WXML：`.err-t` → `.err-t-sub`
// ──────────────────────────────────────────────────────────────────────────
edit("miniprogram/pages/todo/detail.wxml", function(s){
  const from = '<view class="err-t">{{L.detail.notFound}}</view>';
  const to = '<view class="err-t-sub">{{L.detail.notFound}}</view>';
  if (s.indexOf(from) < 0) return s;
  return s.split(from).join(to);
});

// ──────────────────────────────────────────────────────────────────────────
// ⑤ todo/add 的 `.td-err` → 规范类（独立容器 → `.err-box`）
//    ⚠️ 语义：这是**行内成块**提示（不是整页卡片）→ `.err-box`（成块，无描边）
//    ⚠️ 现状是**琥珀色警告块**（#FDF2E2 底 + #EFDCBE 描边 + #96601C 字）
//       但它承载的是**校验失败文案**（L.err[...] = 标题为空 / 日期无效…）
//       → 琥珀色 = 「警告」语义，与红色「错误」语义混用 → 统一为红色的 `.err-box`
// ──────────────────────────────────────────────────────────────────────────
edit("miniprogram/pages/todo/add.wxml", function(s){
  const from = '<view wx:if="{{formErr}}" class="td-err">{{formErr}}</view>';
  const to = '<view wx:if="{{formErr}}" class="err-box err-box-inline">{{formErr}}</view>';
  if (s.indexOf(from) < 0) return s;
  return s.split(from).join(to);
});

// 删掉 todo/add.wxss 的 `.td-err` 定义（改由全局 .err-box 提供）
edit("miniprogram/pages/todo/add.wxss", function(s){
  const from = [
    "/* —— 就地报错（**中性琥珀色**，不用危险红） —— */",
    ".td-err{",
    "  min-height:72rpx; line-height:1.5; padding:16rpx 24rpx; margin-bottom:24rpx;",
    "  background:#FDF2E2; border:2rpx solid #EFDCBE; border-radius:20rpx;",
    "  font-size:26rpx; color:#96601C;",
    "}"
  ].join("\n");
  if (s.indexOf(from) < 0) return s;
  return s.split(from).join(
    [
      "/* —— 就地报错（**就地报错，不静默过滤**）——",
      " *   ⚠️ **r40**：原 `.td-err` 是**中性琥珀色**警告块（#FDF2E2 底 + #96601C 字），",
      " *   但它承载的是**校验失败文案**（标题为空 / 日期无效…）→ 属于**错误**语义",
      " *   → 统一改用全局 `.err-box`（红色错误语义），删掉本页的私有名定义。",
      " *   ⚠️ 琥珀色保留给**真正的警告**（逾期提醒 / 数值取整提示 / 语音回退）——",
      " *     那三处仍用 `--warn` / `--warn-bg`，语义不与错误混。",
      " */",
      ".err-box-inline{ margin-bottom:24rpx; }"
    ].join("\n")
  );
});

console.log("\n" + (DRY ? "[dry] " : "") + "r40 · 错误态类的值统一 完成");
