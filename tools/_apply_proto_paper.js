/* 临时脚本：把 prototype/index.html 的 CSS 里的旧色值字面量换成暖纸调性值。
 * 用法：node tools/_apply_proto_paper.js   （一次性脚本，跑完即可删）
 *
 * ⚠️ 原则（对齐设计系统 §8.2 / §8.8）：
 *   - 令牌表（:root{}）**不动**（脚本只处理 :root{} 之外的 CSS）。
 *   - 语义等价替换：每个旧值映射到它在暖纸体系里的对应令牌值。
 *   - `#fff` → `#fffdfa`（卡片面）；深底上的 `#fff` 保留。
 *   - 设备外壳（#0d1512 / 手机边框）**属于演示外壳，不是产品界面** → 保留深色。
 */
const fs = require("fs");
const path = require("path");

const FILE = path.join(__dirname, "..", "prototype", "index.html");
let src = fs.readFileSync(FILE, "utf8");

const cs = src.indexOf("<style>") + "<style>".length;
const ce = src.indexOf("</style>");
const head = src.slice(0, cs);
let css = src.slice(cs, ce);
const tail = src.slice(ce);

/* —— 定位并隔离 :root{} 块（令牌表不动） —— */
const ri = css.indexOf(":root{");
let d = 0, rend = -1;
for (let k = css.indexOf("{", ri); k < css.length; k++) {
  if (css[k] === "{") d++;
  else if (css[k] === "}") { d--; if (!d) { rend = k; break; } }
}
const rootBlock = css.slice(ri, rend + 1);
let body = css.slice(0, ri) + "/*__ROOT__*/" + css.slice(rend + 1);

/* —— 通用 hex 映射 —— */
const HEX = {
  "#5E6E65": "#6a635a",   // --text-sub
  "#1F2D26": "#29251f",   // --text
  "#2F7350": "#3d2537",   // --primary-deep
  "#3E5148": "#4a443c",   // --text-2
  "#789686": "#917d6d",   // --line-input / --line-check / --line-mark
  "#7D9B8B": "#917d6d",   // --line-btn
  "#EEF2EF": "#ded5c8",   // --line
  "#E6ECE8": "#e8dfd1",   // --line-2
  "#C0392B": "#a5463d",   // --danger
  "#96601C": "#7e5e34",   // --warn
  "#2E6B4E": "#436d54",   // --ok
  "#FDEBE8": "#f3dfd6",   // --danger-bg
  "#FDF2E2": "#f7ecdb",   // --warn-bg
  "#E8F3EC": "#dfe8df",   // --ok-bg
  "#F7FAF8": "#f2ece3",   // --surface-sunken
  "#FAFCFB": "#faf7f2",   // --surface-2
  "#F4F8F5": "#f5f0e8",   // --bg
  "#EDF3EF": "#efe8dc",   // --bg2
  "#EFF3F0": "#efe9e0",   // --label-bg
  "#4E5F57": "#6b6157",   // --label-fg
  "#627167": "#6a635b",   // --text-disabled
  "#4C7561": "#6b5a48",   // --hint
  "#D4786B": "#b96c5c",   // --line-danger
  "#F3CFCA": "#f3dfd6",   // 危险按钮旧浅底
  "#DCE3DE": "#cdc2b4",   // 开关关闭态
  "#EDF1EE": "#ded5c8",   // 分段控件底
  "#B4C2BA": "#6a635b",   // 日历禁用格字色
  "#67756D": "#6a635a",   // placeholder
  "#F1F3F2": "#f2ece3",   // handled 胶囊底
  "#E8F2EC": "#e8dfe5",   // 旧 --tag-bg 残留
  "#F1F5F2": "#eee7dd",   // 旧 --accent-planned-bg 残留
  "#EFE9DF": "#e8dfd1",   // legend 分隔线
  "#EDE9E2": "#f2ece3",   // 演示台底
  "#7A6F60": "#6b5a48",   // --hint
  "#6B6255": "#6a635a",   // --text-sub
  "#3A342B": "#29251f",   // --text
  "#9A9184": "#6a635b",   // --text-disabled
  "#3F8265": "#4d3045",   // --primary（旧主色 → plum）
  "#A7473E": "#a5463d",   // --danger
  "#846337": "#7e5e34",   // --warn
  "#457056": "#436d54",   // --ok"
};

/* —— rgba 映射（整串语义等价） —— */
const RGBA = {
  "rgba(31,58,45,.05)": "rgba(63,48,36,.05)",
  "rgba(31,58,45,.08)": "rgba(63,48,36,.08)",
  "rgba(31,58,45,.12)": "rgba(63,48,36,.12)",
  "rgba(46,107,78,.07)": "rgba(67,109,84,.07)",
  "rgba(46,107,78,.14)": "rgba(67,109,84,.14)",
  "rgba(79,154,118,.28)": "rgba(77,48,69,.28)",
  "rgba(79,154,118,.42)": "rgba(77,48,69,.42)",
  "rgba(20,35,28,.35)": "rgba(41,37,31,.35)",
  "rgba(20,35,28,.42)": "rgba(41,37,31,.42)",
  "rgba(24,40,32,.9)": "rgba(41,37,31,.90)",
  "rgba(232,242,236,.45)": "rgba(232,223,229,.45)",
  "rgba(244,248,245,0)": "rgba(245,240,232,0)",
  "rgba(60,50,30,.07)": "rgba(63,48,36,.07)"
};

for (const [from, to] of Object.entries(RGBA)) {
  body = body.split(from).join(to);
}

/* —— hex 替换（大小写不敏感） —— */
for (const [from, to] of Object.entries(HEX)) {
  body = body.replace(new RegExp(from.replace("#", "#"), "gi"), to);
}

/* —— `#fff` / `#FFF` 三位缩写 → 纸白 `#fffdfa`（卡片面） —— */
body = body.replace(/#fff\b/gi, "#fffdfa");

/* —— 恢复深底上的纯白（这些规则里白字必须在深底上） —— */
/*  · `.chip.on` / `.cd-cell.on` / `.m-ok` / `.pill-cnt.on` 等是主色实底 → 白字保持 #FFFFFF
 *  · 设备外壳 / 玻璃层 / 遮罩里的白保持
 */
body = body.replace(/color:#fffdfa;/gi, "color:#FFFFFF;");   // 文字通道的白 → 纯白
body = body.replace(/border:2px solid #fffdfa;/gi, "border:2px solid #FFFFFF;");
body = body.replace(/background:rgba\(255,255,255,\.75\)/gi, "background:rgba(255,255,255,.75)");
body = body.replace(/background:rgba\(255,255,255,\.94\)/gi, "background:rgba(255,255,255,.94)");

/* —— 把 :root 块放回 —— */
body = body.replace("/*__ROOT__*/", rootBlock);

fs.writeFileSync(FILE, head + body + tail);
console.log("prototype/index.html 已更新");
