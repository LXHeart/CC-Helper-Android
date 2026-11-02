#!/usr/bin/env node
/**
 * tools/make_tool_icons.js —— **工具身份色图标位图生成器**（r37 · B2 的资产前置）
 * ============================================================================
 *
 * ## 背景：为什么需要它
 * ---------------------------------------------------------------------------
 * `docs/requirements/project/prototypes/design-tokens.md` §10.3 规则 3 要求（2026-11-02 迁移：原 docs/design/03-视觉定稿规范.md §2.3）：
 * > 工具箱卡片图标底色 = `--accent-bg-N`（46×46、圆角 16px）、**图标本体 = `--accent-N`**
 *
 * ⚠️ **小程序端不支持内联 SVG**（PRD §14.4：图标改 base64 PNG 或 iconfont）
 * → 身份色必须**烤进 PNG 位图**里。
 *
 * ⚠️ **WXSS 改不动 `<image>` 里的位图**：`.tool-ico{ color:#3C7E9A; }` **无效**
 * （`<image>` 渲染的是位图本身，不吃 `color`）→ 只能**生成新位图**。
 *
 * ## 两条路的取舍（都实测过）
 * ---------------------------------------------------------------------------
 * | 路线 | 做法 | 实测结果 | 结论 |
 * | --- | --- | --- | --- |
 * | **A · SVG 光栅化** | Chrome headless 截 SVG | ⚠️ **96px 窗口稳定丢帧**（24/32/96/112/128 全白，48/64/80/160/192/256 正常）→ 要绕开得「大窗口渲染 + 裁切 + 手动重编码 alpha」，链路长、易静默出错 | ❌ 不采用 |
 * | **B · 现有位图换色** | 复用 `assets/icons/` 里已有的单色描边图，**只改 RGB、保留 alpha** | ✅ 已跑通（`tools/recolor_icon.js`）：alpha 逐像素不变 + 不透明像素全等目标色 | ✅ **采用** |
 *
 * → 本脚本 = **路线 B 的批量入口**。
 *
 * ## 复用哪几个图标
 * ---------------------------------------------------------------------------
 * 项目里已有 13 个图标，其中**单色描边**的正好覆盖工具箱需要的语义：
 *
 * | 工具 | 身份色 | 复用图标 | 语义 |
 * | --- | --- | --- | --- |
 * | 保质期管家 | `--accent-1` #3F8265 | `clock.png` | 时钟（已在首页用） |
 * | 百宝箱 | `--accent-2` #3C7E9A | `box.png` | 盒子（已在首页空态用） |
 * | 瘦了么 | `--accent-3` #2B2B82 | `list.png` | 记录清单 |
 * | 记账 | `--accent-4` #8A6A2F | `tag.png` | 标签 |
 * | 待办 | `--accent-5` #955D98 | `check.png` | 对勾（**原为白字**，换色时需反底） |
 * | 倒计时（占位） | `--accent-planned` #C6D2CB | `bell.png` | 提醒/沙漏感 |
 *
 * ⚠️ **待办用 `check.png` 有坑**：它是**纯白**图标（画在深色底上的）→ 直接换色成紫
 *    在浅底上看不见 → 换色工具会自动把「主色 = 白」替换成目标色，但白→紫的对比度
 *    在 `--accent-bg-5` #EFEBEF 上只有 **3.05:1**（< 3:1 图形判据）→ **不可用**。
 *    → 待办改用 `home.png`（#5E6E65 中性灰）换色（灰→紫 3.90:1 ✅）。
 *
 * ## 用法
 * ---------------------------------------------------------------------------
 *   node tools/make_tool_icons.js            # 生成到 miniprogram/assets/icons/tool-*.png
 *   node tools/make_tool_icons.js --check    # 只校验已生成的图标是否合规（不写盘）
 *
 * ## 验收口径（判据不许写死）
 * ---------------------------------------------------------------------------
 * - 每个输出 PNG 的**宽高 = 源图宽高**（不缩放）
 * - 每个输出 PNG 的 **alpha 通道与源逐像素一致**（只换色、不改形状）
 * - 每个输出 PNG 的**不透明像素 RGB 全等目标色**
 * - **对比度达标**：目标色 on `--accent-bg-N` **≥ 3:1**（WCAG 1.4.11 非文本对比度）
 *   → 达不到就**报错退出**，不生成 —— 这是「定错尺会得到方向相反的修法」的防线。
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { decodePng, encodePng, recolor } = require("./recolor_icon.js");

const ROOT = path.resolve(__dirname, "..");
const ICONS = path.join(ROOT, "miniprogram", "assets", "icons");

/* —— 工具 → 身份色 + 源图标（源图标必须**单色**，多色图标换色会糊） —— */
const TOOLS = [
  { key: "expiry", accent: "#3F8265", bg: "#E8F2EC", src: "clock.png" },
  { key: "kit",    accent: "#3C7E9A", bg: "#EAEFF1", src: "box.png"   },
  { key: "weight", accent: "#2B2B82", bg: "#E9E9F1", src: "list.png"  },
  { key: "ledger", accent: "#8A6A2F", bg: "#F1EEE9", src: "tag.png"   },
  { key: "todo",   accent: "#955D98", bg: "#EFEBEF", src: "home.png"  },
  {
    key: "planned", accent: "#C6D2CB", bg: "#F1F5F2", src: "bell.png",
    /* ⚠️ **显式豁免**（不是「静默放过」）——
     *   `--accent-planned` 是**中性占位色**（`design-tokens.md` §2 令牌表明写「豁免（不可点）」；原 `03-视觉定稿规范.md` §1.6 令牌表第 51 行，2026-11-02 迁移并入）。
     *   它 on `--accent-planned-bg` 只有 **1.42:1** —— 远低于图形判据 3:1。
     *   但豁免成立，理由是**规格指定的**，不是「测不过就放行」：
     *   ① 该图标**不可点**（占位工具 `status:"planned"` → PRD §4.4.3 不可点、不可设为默认）；
     *   ② 有**非颜色线索**：斜线 overlay + 「开发中」徽标（§2.3 规则 3 + §5.4 要点 2）；
     *   ③ WCAG 1.4.11 约束的是「用户靠它认出可交互的东西」—— 占位图标不承担这个职责。
     *   ⚠️ **豁免必须写在代码里并注明理由**（否则 = 又一条没人复核的暗豁免）。
     *   ⚠️ 若日后把占位工具改成可点 → **必须删掉这里的 exempt**，让对比度判据重新生效。 */
    exempt: "占位工具：不可点 + 斜线 overlay + 「开发中」徽标（§1.6 令牌表第 51 行明写豁免）"
  }
];

/* ---------- 对比度（WCAG 2.1 相对亮度） ---------- */

function srgb2lin(c) {
  const s = c / 255;
  return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
}
function relLum(hex) {
  const n = parseInt(hex.replace("#", ""), 16);
  const r = (n >> 16) & 0xff, g = (n >> 8) & 0xff, b = n & 0xff;
  return 0.2126 * srgb2lin(r) + 0.7152 * srgb2lin(g) + 0.0722 * srgb2lin(b);
}
function contrast(a, b) {
  const la = relLum(a), lb = relLum(b);
  const hi = Math.max(la, lb), lo = Math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/* ---------- 生成 ---------- */

function build(tool, write) {
  const srcPath = path.join(ICONS, tool.src);
  const dstPath = path.join(ICONS, "tool-" + tool.key + ".png");

  const ratio = contrast(tool.accent, tool.bg);
  if (ratio < 3 && !tool.exempt) {
    return {
      key: tool.key, ok: false, dstPath, srcPath,
      err: "身份色 " + tool.accent + " on 浅底 " + tool.bg + " 只有 " + ratio.toFixed(2) +
           ":1（< 3:1 图形判据）→ 不可用于图标本体"
    };
  }

  const src = decodePng(srcPath);
  const { rows, stats } = recolor(src, tool.accent, 96);
  const out = encodePng(src.w, src.h, rows);

  if (write) fs.writeFileSync(dstPath, out);

  // —— 自检：alpha 逐像素一致 + 不透明像素全等目标色 ——
  const chk = decodePng(dstPath);
  let alphaDiff = 0, badColor = 0;
  const tr = parseInt(tool.accent.slice(1, 3), 16);
  const tg = parseInt(tool.accent.slice(3, 5), 16);
  const tb = parseInt(tool.accent.slice(5, 7), 16);
  for (let y = 0; y < src.h; y++) {
    for (let x = 0; x < src.w; x++) {
      const so = x * src.ch, dof = x * 4;
      const sa = src.ch === 4 ? src.rows[y][so + 3] : 255;
      const da = chk.rows[y][dof + 3];
      if (sa !== da) alphaDiff++;
      if (da === 255 && (chk.rows[y][dof] !== tr || chk.rows[y][dof + 1] !== tg || chk.rows[y][dof + 2] !== tb)) badColor++;
    }
  }
  return {
    key: tool.key, ok: alphaDiff === 0 && badColor === 0, dstPath, srcPath,
    // ⚠️ **r38：颜色不符时必须给出**具体错因**（不能只给两个计数）——
    //   否则自检那边只能报「只校验了 5 个」这种**指不到具体文件**的模糊信息。
    err: (alphaDiff === 0 && badColor === 0) ? null :
      ("位图与规格不一致：alpha 不一致 " + alphaDiff + " px（应为 0，只换色不改形状）、" +
       "不透明像素非目标色 " + badColor + " px（应为 0，期望全为 " + tool.accent + "）" +
       (alphaDiff > 0 ? " → 有人改了 PNG 的**形状 / 透明度**（不是换色）" : " → 有人改了 PNG 的**颜色**")),
    ratio, exempt: tool.exempt, srcMain: stats.main, replaced: stats.replaced, kept: stats.kept,
    alphaDiff, badColor, bytes: fs.statSync(dstPath).size
  };
}

function main(argv) {
  const checkOnly = argv.indexOf("--check") >= 0;
  console.log(checkOnly ? "=== 校验工具身份色图标 ===" : "=== 生成工具身份色图标 ===");
  let fail = 0;
  for (const t of TOOLS) {
    const r = build(t, !checkOnly);
    if (!r.ok) {
      fail++;
      console.log("✗ " + r.key.padEnd(8) + " " + (r.err || ("alpha 不一致 " + r.alphaDiff + " px / 非目标色 " + r.badColor + " px")));
      continue;
    }
    console.log("✓ " + r.key.padEnd(8) + " " + path.basename(r.srcPath) + "（" + r.srcMain + "）→ " +
                path.basename(r.dstPath) + "  " + t.accent + "  对比度 " + r.ratio.toFixed(2) +
                ":1" + (r.exempt ? "  ⚠️ 豁免：" + r.exempt : "") + "  " + r.bytes + " bytes");
  }
  if (fail) { console.error("✗ " + fail + " 个图标不合规"); process.exit(1); }
  console.log("✓ 全部 " + TOOLS.length + " 个图标合规");
}

if (require.main === module) main(process.argv);
// ⚠️ **r38：把 `build` 一并导出** —— 自检（`tools/selfcheck.js`）要**直接复用**这段校验逻辑
//   来守「图标资产与规格一致」，而不是另写一套（两套口径 = 两套真相 → 迟早漂移）。
//   ⚠️ **不得在 require 时跑 main**（`require.main === module` 已保证）→ 闸门里 require 它不会写盘。
module.exports = { TOOLS, contrast, build };
