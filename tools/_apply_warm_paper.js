/* 临时脚本：按设计系统 §8.2 把小程序 WXSS 的旧色值字面量批量换成暖纸调性值。
 * 用法：node tools/_apply_warm_paper.js   （一次性脚本，跑完即可删）
 *
 * ⚠️ 三类特殊处理：
 *   ① #FFFFFF 只改 background 通道（72 处卡片面 → #fffdfa）；color / border 保持（深底白字 + 对勾描边）。
 *   ② 身份色浅底（#E8F2EC / #F1F5F2）在 .accent-* 修饰类里**保持不变**（那是身份色的原始用途），
 *      其它语义位置换成新的暖纸等价色。
 *   ③ rgba() 按设计系统 §8.2 的 6 个映射整串替换。
 */
const fs = require("fs");
const path = require("path");

const ROOT = path.join(__dirname, "..");

function walk(dir, out) {
  out = out || [];
  for (const f of fs.readdirSync(dir)) {
    const p = path.join(dir, f);
    const st = fs.statSync(p);
    if (st.isDirectory()) walk(p, out);
    else if (/\.wxss$/.test(p)) out.push(p);
  }
  return out;
}

/* —— 通用 hex 映射（设计系统 §8.2「必须替换的 31 个 hex」） —— */
const HEX = {
  "#5E6E65": "#6a635a", // --text-sub
  "#1F2D26": "#29251f", // --text
  "#2F7350": "#3d2537", // --primary-deep
  "#3E5148": "#4a443c", // --text-2
  "#789686": "#917d6d", // --line-input / --line-check / --line-mark
  "#EEF2EF": "#ded5c8", // --line
  "#E6ECE8": "#e8dfd1", // --line-2
  "#C0392B": "#a5463d", // --danger
  "#627167": "#6a635b", // --text-disabled
  "#96601C": "#7e5e34", // --warn
  "#EFF3F0": "#efe9e0", // --label-bg
  "#4E5F57": "#6b6157", // --label-fg
  "#2E6B4E": "#436d54", // --ok
  "#7D9B8B": "#917d6d", // --line-btn
  "#FDEBE8": "#f3dfd6", // --danger-bg
  "#F7FAF8": "#f2ece3", // --surface-sunken
  "#E8F3EC": "#dfe8df", // --ok-bg
  "#FDF2E2": "#f7ecdb", // --warn-bg
  "#F4F8F5": "#f5f0e8", // --bg
  "#FAFCFB": "#faf7f2", // --surface-2
  "#DCE5E0": "#d5c8b6", // --band-3
  "#C7BFB2": "#c3b8a8", // --line-mark-warn
  "#FAF8F4": "#f3e9d8", // --surface-note
  "#EFDCBE": "#dcc9a8", // --line-warn
  "#E8EEEA": "#e5dccf", // --band-2
  "#CBD8D1": "#c2b19b", // --band-4
  "#B7C8BF": "#a8997f", // --band-5
  "#F2F6F3": "#f2ece3", // --surface-sunken
  "#4C7561": "#6b5a48", // --hint
  "#D4786B": "#b96c5c", // --line-danger
  "#8A2B20": "#8f3d33", // --danger-deep
  "#C6D2CB": "#cdc2b4", // --line-disabled（旧 --accent-planned 已随占位工具另行处理）
  "#C6D3CB": "#cdc2b4"  // --chart-art（旧 --chart-text 同值）
};

/* —— rgba 映射（设计系统 §8.2「必须替换的 6 个 rgba()」） —— */
const RGBA = {
  "rgba(0,0,0,.35)": "rgba(41,37,31,.35)",
  "rgba(31,58,45,.06)": "rgba(63,48,36,.06)",
  "rgba(31,58,45,.08)": "rgba(63,48,36,.08)",
  "rgba(47,115,80,.28)": "rgba(77,48,69,.28)",
  "rgba(24,48,38,.42)": "rgba(41,37,31,.42)",
  "rgba(24,48,38,.22)": "rgba(63,48,36,.22)"
};

/* —— 需要按语境处理的值 —— */
const CONTEXTUAL = {
  /* 身份色浅底：在 .accent-* 修饰类里保留原值（身份色的原始用途，硬约束不许改） */
  "#E8F2EC": { keepIn: /^\.accent-(expiry|kit|weight|ledger|todo|countdown|neutral)\b/, else: "#e8dfe5" },
  "#F1F5F2": { keepIn: /^\.accent-countdown\b/, else: "#eee7dd" },
  /* 旧 --chart-text 的深底气泡次文字 → 新 --chart-text = #FFFFFF（设计系统 §3.3.1） */
  "#C6D3CB": { keepIn: null, else: "#cdc2b4" }
};

let total = 0;
const perFile = [];

for (const file of walk(path.join(ROOT, "miniprogram"))) {
  const rel = path.relative(ROOT, file);
  let src = fs.readFileSync(file, "utf8");
  const before = src;

  // ① rgba 整串替换
  for (const [from, to] of Object.entries(RGBA)) {
    src = src.split(from).join(to);
  }

  // ② 通用 hex 替换（大小写不敏感，保留新值的小写风格）
  for (const [from, to] of Object.entries(HEX)) {
    src = src.replace(new RegExp(from.replace(/[#]/g, "#"), "gi"), to);
  }

  // ③ #FFFFFF：只改 background 通道
  src = src.replace(/(background\s*:\s*)#FFFFFF\b/gi, "$1#fffdfa");

  // ④ 语境相关值：按所在规则的选择器判断
  src = src.replace(/([^{}]+)\{([^{}]*)\}/g, function (all, sel, body) {
    let nb = body;
    for (const [val, rule] of Object.entries(CONTEXTUAL)) {
      if (!rule.keepIn) continue;
      const re = new RegExp(val, "gi");
      if (!re.test(nb)) continue;
      if (rule.keepIn.test(sel.trim())) continue;   // 身份色修饰类 → 保留
      nb = nb.replace(re, rule.else);
    }
    return sel + "{" + nb + "}";
  });

  // ⑤ .chart-bubble-s 是深底气泡的**次文字** → 新 --chart-text = #FFFFFF（设计系统 §3.3.1）
  src = src.replace(/(\.chart-bubble-s\s*\{[^}]*?color\s*:\s*)#cdc2b4/gi, "$1#FFFFFF");

  if (src !== before) {
    fs.writeFileSync(file, src);
    const n = 1;
    perFile.push(rel);
    total += n;
  }
}

console.log("改写文件数：" + perFile.length);
perFile.forEach(function (f) { console.log("  " + f); });
