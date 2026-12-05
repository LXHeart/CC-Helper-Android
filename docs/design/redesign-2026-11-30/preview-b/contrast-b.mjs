#!/usr/bin/env node
// ============================================================================
// contrast-b.mjs —— 方向 B《清透钴蓝》令牌表的对比度 / 色差实算
// ----------------------------------------------------------------------------
// 用法：node docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs [--md]
//   默认：人读报告 + 失败项汇总（任一「必须达标」组合不达标 → 退出码 1）
//   --md ：输出可直接贴进 proposal-b.md 的 Markdown 表
//
// 口径：
//   · WCAG 2.x 相对亮度与对比度（WCAG 2.1 §7.3 / 1.4.3 公式，逐项实算，不估）
//   · 正文类文字 ≥ 4.5:1；图形 / 受管描边 / 焦点环 ≥ 3:1（design-spec.md:407）
//   · 色差：CIEDE2000（与令牌真源附录 A 同口径）+ OKLab 欧氏距离（参考）
//   · 色值表与 proposal-b.md §3.1「完整令牌表」逐值一致；改值必须同步改这里
//     （index.html 内嵌的 TOKENS 对象也用同一份值；三者任一改动都要重跑并回填）
// ============================================================================

const HEX = /^#[0-9A-Fa-f]{6}$/;

function parseHex(hex) {
  if (!HEX.test(hex)) throw new Error(`非 6 位 hex：${hex}`);
  const n = parseInt(hex.slice(1), 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}

function lin(c8) {
  const c = c8 / 255;
  return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
}

/** WCAG 相对亮度。 */
function luminance(hex) {
  const [r, g, b] = parseHex(hex);
  return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
}

/** WCAG 对比度（≥1）。 */
function contrast(fg, bg) {
  const a = luminance(fg);
  const b = luminance(bg);
  const [hi, lo] = a >= b ? [a, b] : [b, a];
  return (hi + 0.05) / (lo + 0.05);
}

// ── 颜色空间：sRGB → XYZ(D65) → Lab → LCh / OKLab ─────────────────────────
function toXyz([r, g, b]) {
  const R = lin(r), G = lin(g), B = lin(b);
  return [
    0.4124564 * R + 0.3575761 * G + 0.1804375 * B,
    0.2126729 * R + 0.7151522 * G + 0.072175 * B,
    0.0193339 * R + 0.119192 * G + 0.9503041 * B,
  ];
}
const WHITE = [0.95047, 1.0, 1.08883];
const DELTA = 6 / 29;
function labF(t) {
  return t > DELTA ** 3 ? Math.cbrt(t) : t / (3 * DELTA * DELTA) + 4 / 29;
}
function toLab(rgb) {
  const [x, y, z] = toXyz(rgb).map((v, i) => labF(v / WHITE[i]));
  return [116 * y - 16, 500 * (x - y), 200 * (y - z)];
}
function toLCh([L, a, b]) {
  return [L, Math.hypot(a, b), (Math.atan2(b, a) * 180) / Math.PI];
}
function hsl(hex) {
  const [r, g, b] = parseHex(hex).map((v) => v / 255);
  const max = Math.max(r, g, b), min = Math.min(r, g, b);
  const l = (max + min) / 2;
  const d = max - min;
  if (d === 0) return [0, 0, l * 100];
  const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
  let h;
  if (max === r) h = ((g - b) / d + (g < b ? 6 : 0)) * 60;
  else if (max === g) h = ((b - r) / d + 2) * 60;
  else h = ((r - g) / d + 4) * 60;
  return [h, s * 100, l * 100];
}

/** CIEDE2000（Sharma 2005 实现）。 */
function ciede2000(hex1, hex2) {
  const [L1, a1, b1] = toLab(parseHex(hex1));
  const [L2, a2, b2] = toLab(parseHex(hex2));
  const rad = Math.PI / 180;
  const C1 = Math.hypot(a1, b1), C2 = Math.hypot(a2, b2);
  const Cbar = (C1 + C2) / 2;
  const G = 0.5 * (1 - Math.sqrt(Cbar ** 7 / (Cbar ** 7 + 25 ** 7)));
  const a1p = (1 + G) * a1, a2p = (1 + G) * a2;
  const C1p = Math.hypot(a1p, b1), C2p = Math.hypot(a2p, b2);
  const hp = (a, b) => {
    if (a === 0 && b === 0) return 0;
    let h = Math.atan2(b, a) / rad;
    return h < 0 ? h + 360 : h;
  };
  const h1p = hp(a1p, b1), h2p = hp(a2p, b2);
  const dLp = L2 - L1;
  const dCp = C2p - C1p;
  let dhp = 0;
  if (C1p * C2p !== 0) {
    dhp = h2p - h1p;
    if (dhp > 180) dhp -= 360;
    else if (dhp < -180) dhp += 360;
  }
  const dHp = 2 * Math.sqrt(C1p * C2p) * Math.sin((dhp / 2) * rad);
  const Lbarp = (L1 + L2) / 2;
  const Cbarp = (C1p + C2p) / 2;
  let hbarp = h1p + h2p;
  if (C1p * C2p !== 0) {
    if (Math.abs(h1p - h2p) <= 180) hbarp /= 2;
    else hbarp = hbarp < 360 ? (hbarp + 360) / 2 : (hbarp - 360) / 2;
  }
  const T =
    1 -
    0.17 * Math.cos((hbarp - 30) * rad) +
    0.24 * Math.cos(2 * hbarp * rad) +
    0.32 * Math.cos((3 * hbarp + 6) * rad) -
    0.2 * Math.cos((4 * hbarp - 63) * rad);
  const dTheta = 30 * Math.exp(-(((hbarp - 275) / 25) ** 2));
  const RC = 2 * Math.sqrt(Cbarp ** 7 / (Cbarp ** 7 + 25 ** 7));
  const SL = 1 + (0.015 * (Lbarp - 50) ** 2) / Math.sqrt(20 + (Lbarp - 50) ** 2);
  const SC = 1 + 0.045 * Cbarp;
  const SH = 1 + 0.015 * Cbarp * T;
  const RT = -Math.sin(2 * dTheta * rad) * RC;
  const term = (x) => x ** 2;
  return Math.sqrt(
    term(dLp / SL) + term(dCp / SC) + term(dHp / SH) + RT * (dCp / SC) * (dHp / SH),
  );
}

/** OKLab 欧氏距离（×100 便于阅读）。 */
function dEok(hex1, hex2) {
  const m1 = [
    [0.8189330101, 0.3618667424, -0.1288597137],
    [0.0329845436, 0.9293118715, 0.0361456387],
    [0.0482003018, 0.2643662691, 0.633851707],
  ];
  const m2 = [
    [0.2104542553, 0.793617785, -0.0040720468],
    [1.9779984951, -2.428592205, 0.4505937099],
    [0.0259040371, 0.7827717662, -0.808675766],
  ];
  const mul = (m, v) => m.map((row) => row[0] * v[0] + row[1] * v[1] + row[2] * v[2]);
  const lab = (hex) => {
    const lms = mul(m1, parseHex(hex).map(lin));
    return mul(m2, lms.map((x) => Math.cbrt(x)));
  };
  const a = lab(hex1), b = lab(hex2);
  return Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]) * 100;
}

// ============================================================================
// 方向 B 令牌值表（与 proposal-b.md §2 逐值一致）
// ============================================================================
const T = {
  // ColorScheme defaults read from cc_helper_app/lib/theme/app_theme.dart:
  // onSurface = text; onSurfaceVariant = text-sub; surfaceContainerHigh = surface.
  // Keep the disabled-state contrast cases below tied to these actual role mappings.
  // —— 中性阶梯（页面最亮，容器为同色系色阶面）——
  bg:            ['#FBFCFE', '#12141A', '页面底（最亮一档）'],
  bg2:           ['#F3F5FA', '#0E1015', '背景渐变终点（停用；比 bg 再深一档）'],
  surface:       ['#ECF1FA', '#1C2029', '容器面：卡片 / 气泡 / 对话框 / 底栏'],
  'surface-2':   ['#DFE6F3', '#262B36', '容器内次级面：简报块 / 日历容器 / 次级填充'],
  'surface-sunken': ['#D0D9E8', '#171A21', '凹陷 / 置灰填充（**两套主题都比 surface 暗**；深色不再是全站最亮面）'],
  'surface-note': ['#F5F0E6', '#2C2621', '中性提示块底（降级横幅 / 录音条 / 落点高亮）'],
  // —— 主色 ——
  primary:       ['#2563EB', '#3D6DED', '主色实底（用户气泡 / 发送钮 / 选中 chip / 开关轨）'],
  'primary-deep': ['#1E40AF', '#9FBCFF', '强调：动作文字 / 图标 / 焦点描边（深色不作实底）'],
  'tag-bg':      ['#DCE6FB', '#1E2B4C', '品牌染底：头像 / 选中行 / 空态图标位 / 提示条'],
  // —— 标签 ——
  'label-bg':    ['#D9DEE8', '#2C323E', '分类标签底 / 中性胶囊底'],
  'label-fg':    ['#454D5C', '#C6CCD8', '分类标签字 / 中性胶囊字'],
  // —— 文字 ——
  text:          ['#151922', '#EEF1F6', '主文字'],
  'text-2':      ['#343B48', '#D4D9E2', '强调正文 / 行值 / 图标'],
  'text-sub':    ['#4A5262', '#AFB6C3', '次文字 / 说明 / 标签'],
  'text-disabled': ['#545C6C', '#9EA6B6', '置灰文字 / 置灰图标（换色不换透明度）'],
  hint:          ['#6B5B47', '#D2C0A4', '提示（暖沙墨）：横幅 / 已修改 / 披露行'],
  // —— 状态 ——
  danger:        ['#B3261E', '#FFB4AB', '危险字 / 浅色未读角标实底'],
  'danger-bg':   ['#F9E3E0', '#55201B', '危险底（胶囊 / 失败块 / 危险钮）'],
  'danger-deep': ['#8A1C16', '#FFDAD5', '错误详情字'],
  warn:          ['#855000', '#FFC96B', '警告字（即将到期）；不作实底'],
  'warn-bg':     ['#FBEDCF', '#463712', '警告底'],
  ok:            ['#176A41', '#7FDBA1', '正常字'],
  'ok-bg':       ['#DCF0E3', '#1C3A2A', '正常底'],
  // —— 线 ——
  line:          ['#C5CCDA', '#353B48', '主分隔线（卡片动作行之上 / 容器内）'],
  'line-2':      ['#CFD6E2', '#2E3440', '行间分隔线（装饰；**不再承担输入框 / chip 的控件边界**）'],
  'line-input':  ['#667085', '#98A1B3', '受管描边：输入框 / 勾选框 / 次级钮 / 标记 / 未选 chip'],
  'line-check':  ['#667085', '#98A1B3', '受管勾选框描边（与 line-input 同值）'],
  'line-btn':    ['#667085', '#98A1B3', '受管次级按钮描边（与 line-input 同值）'],
  'line-mark':   ['#667085', '#98A1B3', '受管标记虚线描边（与 line-input 同值）'],
  'line-danger': ['#A85A52', '#F08C82', '危险描边（失败卡 / 深色未读角标）'],
  'line-warn':   ['#E7C78E', '#6E5A36', '警告描边（装饰）'],
  'line-disabled': ['#BFC5D0', '#4A5160', '禁用控件描边（装饰）'],
  'line-mark-warn': ['#D9CDB6', '#5A4E42', '中性提示块虚线描边（装饰）'],
  // —— 图表 / 色阶 ——
  'track-bg':    ['#DCE1EA', '#272D38', '骨架条 / 图表网格轨'],
  'chart-art':   ['#C5CBD7', '#3E4552', '空态装饰图形'],
  'chart-text':  ['#FFFFFF', '#FFFFFF', '深底纯白字（实底之上的唯一文字色）'],
  'band-1':      ['#E4E8F0', '#1A1E27', 'BMI 中性色阶 1（最浅 / 深色最暗）'],
  'band-2':      ['#D4DAE6', '#2A303C', 'BMI 中性色阶 2'],
  'band-3':      ['#C0C8D7', '#3C4452', 'BMI 中性色阶 3'],
  'band-4':      ['#A8B2C3', '#525C6C', 'BMI 中性色阶 4'],
  'band-5':      ['#8A96AA', '#6E7A8C', 'BMI 中性色阶 5（最深 / 深色最亮）'],
  // —— 身份色（冻结资产：值一个不改）——
  'accent-1': ['#3F8265', '#3E9A6A', '身份色·物品（冻结）'],
  'accent-2': ['#3C7E9A', '#7FBBD3', '身份色·小工具（冻结）'],
  'accent-3': ['#2B2B82', '#6364CF', '身份色·体重（冻结）'],
  'accent-4': ['#8A6A2F', '#C9A05E', '身份色·记账（冻结）'],
  'accent-5': ['#955D98', '#CE9BCF', '身份色·待办（冻结）'],
  'accent-6': ['#823553', '#C85F88', '身份色·笔记（冻结·批 9）'],
  'accent-7': ['#597B32', '#7FBC38', '身份色·习惯（冻结·批 9）'],
  'accent-bg-1': ['#E8F2EC', '#1A241E', '身份色底·物品（冻结）'],
  'accent-bg-2': ['#EAEFF1', '#152128', '身份色底·小工具（冻结）'],
  'accent-bg-3': ['#E9E9F1', '#1B1B2B', '身份色底·体重（冻结）'],
  'accent-bg-4': ['#F1EEE9', '#241F18', '身份色底·记账（冻结）'],
  'accent-bg-5': ['#EFEBEF', '#231B23', '身份色底·待办（冻结）'],
  'accent-bg-6': ['#F4EBEF', '#301A22', '身份色底·笔记（冻结·批 9）'],
  'accent-bg-7': ['#ECF1E3', '#1D2313', '身份色底·习惯（冻结·批 9）'],
  'accent-planned': ['#C6D2CB', '#7E9C8A', '预留占位中性色（冻结；B 的简报卡改用品牌徽章，不再使用它）'],
  'accent-planned-bg': ['#F1F5F2', '#1E2622', '预留占位浅底（冻结）'],
};

const RADII = { 'r-xs': 8, 'r-sm': 12, 'r-md': 16, 'r-lg': 20, 'r-xl': 28, 'r-pill': 999 };
// 阴影：只换色基（暖褐 → 冷墨），α 与现行逐值相同；深色沿用现行黑色基（不改）
const SHADOWS = {
  light: {
    'shadow-e1': '0 1px 2px rgba(24,39,75,.05)',
    'shadow-e2': '0 4px 16px rgba(24,39,75,.08)',
    'shadow-e3': '0 10px 22px rgba(24,39,75,.24)',
    'shadow-e4': '0 16px 40px rgba(24,39,75,.10)',
    'shadow-seg': '0 2px 6px rgba(24,39,75,.08)',
    'shadow-card-legacy': '0 4px 18px rgba(24,39,75,.06)',
    'shadow-fab': '0 8px 20px rgba(24,39,75,.28)',
    'shadow-float': '0 8px 24px rgba(24,39,75,.22)',
  },
  dark: {
    'shadow-e1': '0 1px 2px rgba(0,0,0,.45)',
    'shadow-e2': '0 4px 16px rgba(0,0,0,.50)',
    'shadow-e3': '0 10px 22px rgba(0,0,0,.60)',
    'shadow-e4': '0 16px 40px rgba(0,0,0,.55)',
    'shadow-seg': '0 2px 6px rgba(0,0,0,.45)',
    'shadow-card-legacy': '0 4px 18px rgba(0,0,0,.45)',
    'shadow-fab': '0 8px 20px rgba(0,0,0,.65)',
    'shadow-float': '0 8px 24px rgba(0,0,0,.62)',
  },
};
// 渐变：lib/ 零引用 → 停用；名称保留、值收成两端同色的平涂（任何残留引用都无视觉差）
const GRADIENTS = {
  light: { 'bg-grad': 'linear-gradient(180deg,#FBFCFE 0%,#FBFCFE 100%)', 'primary-grad': 'linear-gradient(135deg,#2563EB,#2563EB)' },
  dark: { 'bg-grad': 'linear-gradient(180deg,#12141A 0%,#12141A 100%)', 'primary-grad': 'linear-gradient(135deg,#3D6DED,#3D6DED)' },
};
// 遮罩：浅色只换色基（暖墨 → 冷墨），α 不变；深色沿用现行值（不改）
const MASKS = {
  light: { mask: 'rgba(16,24,40,.35)', 'mask-strong': 'rgba(16,24,40,.42)' },
  dark: { mask: 'rgba(8,6,5,.62)', 'mask-strong': 'rgba(4,3,2,.78)' },
};

const THEMES = ['light', 'dark'];
const v = (name, theme) => T[name][theme === 'light' ? 0 : 1];

// ============================================================================
// 必须达标的组合（正文 ≥4.5 / 图形·描边 ≥3）
// ============================================================================
/** 底色全集（「全底」口径沿用令牌真源 §3.1：每个文字色在全部底色上取最差）。 */
const BASES = ['bg', 'surface', 'surface-2', 'surface-sunken', 'surface-note', 'tag-bg', 'label-bg', 'warn-bg', 'ok-bg', 'danger-bg', 'track-bg'];
/** 文字色全集：每个都要求在全部底色 ≥4.5（禁用文字不豁免）。 */
const TEXTS = ['text', 'text-2', 'text-sub', 'text-disabled', 'hint', 'label-fg', 'primary-deep', 'danger', 'danger-deep', 'warn', 'ok'];

const failures = [];
const check = (ok, msg) => { if (!ok) failures.push(msg); return ok ? 'PASS' : 'FAIL'; };
const f2 = (n) => n.toFixed(2);

if (process.argv.includes('--md')) {
  // ── Markdown 输出：§2 令牌表的「对比度实算」列（每个令牌都有一格实算值） ──────────
  const worstOnAll = (fg, theme) =>
    BASES.map((b) => [contrast(fg, v(b, theme)), b]).sort((a, b) => a[0] - b[0])[0];
  const cOf = (fg, base, theme) => `${f2(contrast(fg, v(base, theme)))} on ${base}`;
  const cell = (name, theme) => {
    const val = v(name, theme);
    if (TEXTS.includes(name)) {
      const w = worstOnAll(val, theme);
      return `全底最差 ${f2(w[0])}（on ${w[1]}）`;
    }
    if (['line-input', 'line-check', 'line-btn', 'line-mark', 'line-danger'].includes(name)) {
      const w = worstOnAll(val, theme);
      return `全底最差 ${f2(w[0])}（on ${w[1]}）≥3`;
    }
    if (['line', 'line-2', 'line-warn', 'line-disabled', 'line-mark-warn'].includes(name)) {
      return `装饰；on surface ${f2(contrast(val, v('surface', theme)))}`;
    }
    if (name === 'primary') return `白字 ${f2(contrast('#FFFFFF', val))}`;
    if (name === 'chart-text') return theme === 'light' ? `on primary ${f2(contrast(val, v('primary', theme)))}；on danger ${f2(contrast(val, v('danger', theme)))}` : `on primary ${f2(contrast(val, v('primary', theme)))}（深色 danger / warn 不作实底）`;
    if (name === 'danger') return `浅色：白字角标 ${f2(contrast('#FFFFFF', val))}；全底最差 ${f2(worstOnAll(val, theme)[0])}`;
    if (name === 'warn') return `全底最差 ${f2(worstOnAll(val, theme)[0])}（不作实底；白字 on 它 ${f2(contrast('#FFFFFF', val))}）`;
    if (name === 'accent-planned') {
      // 浅色 1.42:1 是既有缺陷（简报卡图标位几乎看不见，B 改用品牌徽章）；深色 5.17 不构成缺陷
      const c = f2(contrast(val, v('accent-planned-bg', theme)));
      return theme === 'light' ? `on accent-planned-bg ${c}（既有缺陷，见 §7.2 / §12.4）` : `on accent-planned-bg ${c}（深色不构成缺陷；冻结）`;
    }
    if (/^accent-bg-/.test(name)) return `${name.replace('accent-bg-', 'accent-')} glyph on 它 ${f2(contrast(v(name.replace('accent-bg-', 'accent-'), theme), val))}`;
    if (/^accent-\d$/.test(name)) return `glyph on 自身底 ${f2(contrast(val, v(name.replace('accent-', 'accent-bg-'), theme)))}；on surface ${f2(contrast(val, v('surface', theme)))}`;
    if (name === 'accent-planned-bg') return `—（底色；glyph 见 accent-planned 行）`;
    if (/^band-\d$/.test(name)) return `中性色阶（不作文字 / 图形）；vs surface ${f2(contrast(val, v('surface', theme)))}`;
    if (name === 'chart-art') return `装饰图形；on surface ${f2(contrast(val, v('surface', theme)))}`;
    // 其余均为底色：给主文字与次文字在其上的对比度
    return `text ${f2(contrast(v('text', theme), val))} / text-sub ${f2(contrast(v('text-sub', theme), val))}`;
  };
  const rows = [];
  for (const name of Object.keys(T)) {
    rows.push(`| \`${name}\` | \`${v(name, 'light')}\` | \`${v(name, 'dark')}\` | ${T[name][2]} | ${cell(name, 'light')} | ${cell(name, 'dark')} |`);
  }
  console.log(rows.join('\n'));
  process.exit(0);
}

// ── 人读报告 ───────────────────────────────────────────────────────────────
console.log('==== 方向 B 令牌对比度实算（WCAG 2.x）====');
for (const theme of THEMES) {
  console.log(`\n── ${theme.toUpperCase()} ──`);
  // 1) 文字 × 全部底色
  console.log('\n[1] 文字色 × 全部底色（要求 ≥4.5:1；列出最差三项）');
  for (const t of TEXTS) {
    const all = BASES.map((b) => [contrast(v(t, theme), v(b, theme)), b]).sort((a, b) => a[0] - b[0]);
    const worst = all[0];
    const ok = worst[0] >= 4.5;
    console.log(
      `  ${check(ok, `${theme} ${t} on ${worst[1]} = ${f2(worst[0])} < 4.5`)}  ${t.padEnd(14)} 最差 ${f2(worst[0])} on ${worst[1]} ｜ 次差 ${f2(all[1][0])} on ${all[1][1]}，${f2(all[2][0])} on ${all[2][1]}`,
    );
  }
  // 2) 实底 + 纯白
  console.log('\n[2] 实底 + 纯白字（要求 ≥4.5:1）');
  const solids = theme === 'light' ? ['primary', 'danger', 'warn'] : ['primary'];
  for (const s of solids) {
    const c = contrast('#FFFFFF', v(s, theme));
    console.log(`  ${check(c >= 4.5, `${theme} 白字 on ${s} = ${f2(c)} < 4.5`)}  #FFFFFF on ${s} = ${f2(c)}`);
  }
  // 3) 受管描边 × 全部底色
  console.log('\n[3] 受管描边 × 全部底色（要求 ≥3:1）');
  for (const l of ['line-input', 'line-check', 'line-btn', 'line-mark', 'line-danger']) {
    const all = BASES.map((b) => [contrast(v(l, theme), v(b, theme)), b]).sort((a, b) => a[0] - b[0]);
    console.log(`  ${check(all[0][0] >= 3, `${theme} ${l} on ${all[0][1]} = ${f2(all[0][0])} < 3`)}  ${l.padEnd(12)} 全底最差 ${f2(all[0][0])} on ${all[0][1]} ｜ on surface ${f2(contrast(v(l, theme), v('surface', theme)))}`);
  }
  // 4) 图形 ≥3:1
  console.log('\n[4] 图形 / 图标（要求 ≥3:1）');
  const graphics = [
    ['text-2', 'bg', '顶栏图标钮（数据中心 / 设置 / 溢出）on 页面底'],
    ['text-2', 'surface', '顶栏图标钮 / 动作图标 on 卡片'],
    ['text-2', 'surface-sunken', '图标钮 on 置灰面（报告不判定）'],
    ['primary-deep', 'bg', '动作文字 / 动作图标（查看 · 发送态）on 页面底'],
    ['primary-deep', 'surface', '动作文字 / 动作图标 on 卡片'],
    ['primary-deep', 'tag-bg', '头像 glyph / 选中行图标 on 品牌染底'],
    ['primary-deep', 'bg', '键盘焦点环 on 页面底'],
    ['primary-deep', 'surface', '键盘焦点环 on 卡片'],
    ['text-disabled', 'surface-sunken', '置灰发送 / 语音图标 on 置灰底'],
    ['text-sub', 'surface', 'chevron / 时间戳 on 卡片'],
    ['hint', 'surface-note', '横幅图标 / 波形 on 提示底'],
    ['danger', 'surface', '失败图标 on 卡片'],
    ['danger', 'danger-bg', '空态失败 glyph on 危险底'],
    ['ok', 'ok-bg', '日历勾 on 正常底'],
    ['line', 'surface', '卡片内分隔线（装饰，报告不判定）'],
    ['line-2', 'bg', '列表行分隔线（装饰，报告不判定）'],
  ];
  for (const n of ['1', '2', '3', '4', '5', '6', '7']) {
    graphics.push([`accent-${n}`, `accent-bg-${n}`, `身份色 glyph on 自身底（${n}）`]);
    graphics.push([`accent-${n}`, 'surface', `身份色 glyph on 卡片（${n}）`]);
  }
  graphics.push(['accent-planned', 'accent-planned-bg', '简报图标位 glyph on 自身底（冻结，报告不判定）']);
  for (const [g, b, why] of graphics) {
    const c = contrast(v(g, theme), v(b, theme));
    const judged = !why.includes('报告不判定');
    console.log(`  ${judged ? check(c >= 3, `${theme} ${g} on ${b} = ${f2(c)} < 3`) : 'INFO'}  ${g.padEnd(15)} on ${b.padEnd(19)} = ${f2(c).padStart(6)}  ${why}`);
  }
  // 5) 色差
  //   判据来源：
  //   · V11（design-tokens.md:452）—— surface-note / label-bg / warn-bg 两两 OKLab ΔE ≥ 0.028
  //   · 身份色（design-tokens.md:899-900）—— 与 primary / danger / warn / ok 的 OKLab ΔE ≥ 0.085；两两 ≥ 0.048
  //     （身份色值一个不改，但主色 / 状态色换了 → 必须按新值重算）
  //   · 中性阶梯（方向 B 自定）—— 无描边卡片只靠色阶分层：bg↔surface CIEDE2000 ≥ 3；
  //     容器阶梯 bg→surface→surface-2 相邻 ≥2.5；
  //     surface-sunken 是「凹陷面」：两套主题都比 surface 暗（亮度更低）且 ΔE00 ≥2（语义不变量见 [7]）
  console.log('\n[5] 色差：CIEDE2000（ΔE00）/ OKLab（ΔEok ÷100 = 真源口径）');
  const pairs = [
    ['surface-note', 'warn-bg', 'V11', 'okLab', 0.028],
    ['surface-note', 'label-bg', 'V11', 'okLab', 0.028],
    ['warn-bg', 'label-bg', 'V11', 'okLab', 0.028],
    ['bg', 'surface', '阶梯·卡片对页面', 'de00', 3],
    ['surface', 'surface-2', '阶梯·容器内相邻档', 'de00', 2.5],
    ['surface', 'surface-sunken', '凹陷面 vs 容器面', 'de00', 2],
    ['tag-bg', 'label-bg', '品牌染底 vs 中性标签底（B 自定）', 'de00', 3],
    ['tag-bg', 'surface', '品牌染底 vs 卡片面（B 自定）', 'de00', 3],
    ['tag-bg', 'bg', '品牌染底 vs 页面底（B 自定）', 'de00', 0],
    ['primary', 'primary-deep', '主色 vs 强调色（B 自定）', 'de00', 3],
    ['danger-bg', 'ok-bg', '危险底 vs 正常底（B 自定）', 'de00', 3],
    ['label-bg', 'surface', '标签底 vs 卡片面（B 自定）', 'de00', 3],
    ['track-bg', 'surface', '骨架 / 轨 vs 卡片面（B 自定）', 'de00', 3],
    ['surface-note', 'surface', '提示块 vs 卡片面（B 自定）', 'de00', 3],
    ['danger-bg', 'surface', '危险底 vs 卡片面（B 自定）', 'de00', 3],
    ['ok-bg', 'surface', '正常底 vs 卡片面（B 自定）', 'de00', 3],
    ['text-2', 'text-sub', '强调正文 vs 次文字（B 自定）', 'de00', 3],
    ['text-sub', 'text-disabled', '次文字 vs 置灰（报告不判定）', 'de00', 0],
  ];
  for (const n of ['1', '2', '3', '4', '5', '6', '7']) {
    for (const s of ['primary', 'danger', 'warn', 'ok']) {
      pairs.push([`accent-${n}`, s, `身份色 vs 状态色/主色（${n}·${s}）`, 'okLab', 0.085]);
    }
  }
  // 身份色两两（真源 §6：≥ 0.048）—— 值未改，按新表重算留痕
  const acc = ['1', '2', '3', '4', '5', '6', '7'];
  for (let i = 0; i < acc.length; i++) {
    for (let j = i + 1; j < acc.length; j++) {
      pairs.push([`accent-${acc[i]}`, `accent-${acc[j]}`, `身份色两两（${acc[i]}·${acc[j]}）`, 'okLab', 0.048]);
    }
  }
  for (const n of ['1', '2', '3', '4', '5', '6', '7']) {
    pairs.push(['primary', `accent-${n}`, `主色 vs 身份色（${n}）参考值`, 'de00', 0]);
  }
  for (const b of ['band-1', 'band-2', 'band-3', 'band-4', 'band-5']) {
    for (const s of ['danger', 'ok', 'primary']) {
      pairs.push([b, s, `BMI 色阶不得读成状态色（${b}·${s}）`, 'okLab', 0.048]);
    }
  }
  for (const [a, b, why, kind, th] of pairs) {
    const d00 = ciede2000(v(a, theme), v(b, theme));
    const dok = dEok(v(a, theme), v(b, theme)) / 100;
    const val = kind === 'okLab' ? dok : d00;
    const ok = val >= th;
    const judged = th > 0;
    console.log(
      `  ${judged ? check(ok, `${theme} ${why}: ${a} vs ${b} ${kind === 'okLab' ? 'ΔEok' : 'ΔE00'} = ${kind === 'okLab' ? dok.toFixed(4) : f2(d00)} < ${th}`) : 'INFO'}  ${why.padEnd(22)} ${a.padEnd(13)} vs ${b.padEnd(18)} ΔE00 ${f2(d00).padStart(6)}  ΔEok ${dok.toFixed(4)}  ≥${th}`,
    );
  }
  // 6) 色相 / 明度概览
  console.log('\n[6] HSL 概览');
  for (const name of ['primary', 'primary-deep', 'danger', 'warn', 'ok', 'hint', 'text', 'text-sub', 'bg', 'surface', 'surface-2', 'surface-sunken']) {
    const [h, s, l] = hsl(v(name, theme));
    console.log(`  ${name.padEnd(15)} ${v(name, theme)}  H${f2(h).padStart(6)}° S${f2(s).padStart(5)}% L${f2(l).padStart(5)}%  Y=${luminance(v(name, theme)).toFixed(4)}`);
  }
}

// ── [7] 组件专项与语义不变量（评审 B3 / B4 的守卫）─────────────────────────
console.log('\n[7] 组件专项与语义不变量');
for (const theme of THEMES) {
  // ① 凹陷/置灰面必须比容器面暗（两套主题语义一致）：相对亮度更低 + ΔE00 ≥2
  const lumSunken = luminance(v('surface-sunken', theme));
  const lumSurface = luminance(v('surface', theme));
  const dSunken = ciede2000(v('surface-sunken', theme), v('surface', theme));
  console.log(
    `  ${check(lumSunken < lumSurface && dSunken >= 2, `${theme} 凹陷面必须比容器面暗且 ΔE00≥2`)}  ${theme} surface-sunken vs surface：亮度 ${lumSunken.toFixed(4)} < ${lumSurface.toFixed(4)}，ΔE00 ${f2(dSunken)} ≥2`,
  );
  // ② 选中 chip：勾与字都用纯白（否则 primary-deep 在 primary 底上仅 1.69 / 2.41）
  const whiteOnPrimary = contrast('#FFFFFF', v('primary', theme));
  console.log(
    `  ${check(whiteOnPrimary >= 4.5, `${theme} 选中 chip 的勾/字需 ≥4.5`)}  ${theme} chart-text on primary = ${f2(whiteOnPrimary)} ≥4.5`,
  );
  // ③ 危险执行钮：danger 字在 danger-bg 底上 ≥4.5
  const dangerOnBg = contrast(v('danger', theme), v('danger-bg', theme));
  console.log(
    `  ${check(dangerOnBg >= 4.5, `${theme} 危险执行钮需 ≥4.5`)}  ${theme} danger on danger-bg = ${f2(dangerOnBg)} ≥4.5`,
  );
  // ④ 禁用态：text-disabled 在 surface-sunken 底上 ≥4.5（禁用不豁免）
  const disOnSunken = contrast(v('text-disabled', theme), v('surface-sunken', theme));
  console.log(
    `  ${check(disOnSunken >= 4.5, `${theme} 禁用文字需 ≥4.5`)}  ${theme} text-disabled on surface-sunken = ${f2(disOnSunken)} ≥4.5`,
  );
  // ⑤ 次文字与禁用文字要能互相分辨（ΔE00 ≥2，否则禁用态看不出差别）
  const dSubDis = ciede2000(v('text-sub', theme), v('text-disabled', theme));
  console.log(
    `  ${check(dSubDis >= 2, `${theme} 次文字与禁用文字需可分辨`)}  ${theme} text-sub vs text-disabled：ΔE00 ${f2(dSubDis)} ≥2`,
  );
}

// ── [8] DatePicker disabled 状态映射（锁定 material_ui 1.11.1）──────────────
// 默认 M3 前景：day=onSurface α.38、year=onSurfaceVariant α.38、today=primary α.38。
// App ColorScheme：onSurface=text、onSurfaceVariant=upv3um5y；picker surfaceContainerHigh=surface。
// 这些默认值预期不达正文 4.5:1；规格要求三个 disabled 状态均显式返回不透明 h6nmr535。
function alphaBlend(fg, bg, alpha) {
  const f = parseHex(fg), b = parseHex(bg);
  const out = f.map((channel, i) => Math.round(channel * alpha + b[i] * (1 - alpha)));
  return `#${out.map((channel) => channel.toString(16).padStart(2, '0')).join('')}`;
}
console.log('\n[8] DatePicker 禁用态专项（默认透明映射诊断 + B 不透明覆盖）');
for (const theme of THEMES) {
  const surface = v('surface', theme);
  const cases = [
    ['day', v('text', theme)],
    ['year', v('text-sub', theme)],
    ['today', v('primary', theme)],
  ];
  for (const [kind, source] of cases) {
    const defaultColor = alphaBlend(source, surface, 0.38);
    const defaultRatio = contrast(defaultColor, surface);
    console.log(`  ${check(defaultRatio < 4.5, `${theme} DatePicker 默认 disabled ${kind} 应被专项标记为低于 4.5（实得 ${f2(defaultRatio)}）`)}  ${theme} 默认 disabled ${kind} ${defaultColor} on surface = ${f2(defaultRatio)}（未覆盖默认值，不符合正文阈值）`);
  }
  const explicitRatio = contrast(v('text-disabled', theme), surface);
  console.log(`  ${check(explicitRatio >= 4.5, `${theme} DatePicker disabled 覆盖需 ≥4.5`)}  ${theme} 三种 disabled 前景统一 text-disabled on surface = ${f2(explicitRatio)} ≥4.5`);
}

// 跨主题一致性：同一令牌名在两套里都存在
for (const name of Object.keys(T)) {
  if (T[name].length !== 3) failures.push(`令牌 ${name} 行数异常`);
}
const colorCount = Object.keys(T).length;
const total = colorCount + 2 /*mask*/ + 2 /*grad*/ + Object.keys(RADII).length + 8 /*shadow*/;
console.log(`\n令牌计数：颜色 ${colorCount} + 遮罩 2 + 渐变 2 + 圆角 ${Object.keys(RADII).length} + 阴影 8 = ${total}（现行：颜色 53 基表 + 批 9 增量 4 = 57；57 + 2 + 2 + 6 + 8 = 75，与 app_tokens.dart 的 71 + 4 一致）`);
if (colorCount !== 57) failures.push(`颜色令牌数 ${colorCount} ≠ 57（53 基表 + 批 9 增量 4）`);
if (total !== 75) failures.push(`令牌总数 ${total} ≠ 75`);

console.log(failures.length ? `\n失败 ${failures.length} 项：\n - ${failures.join('\n - ')}` : '\n全部必须达标组合通过。');
process.exit(failures.length ? 1 : 0);
