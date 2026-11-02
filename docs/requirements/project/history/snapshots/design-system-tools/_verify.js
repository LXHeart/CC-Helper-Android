/* ⚠️ 归档快照（2026-11-01 迁自 docs/requirements/optimize/_tools/）：仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效，勿直接运行，勿当现行闸门。 */
/* 与 tools/minicheck.js 第 1822-1830 行完全同口径的 WCAG 2.1 对比度真算 */
const fs = require("fs");
const lum = function(h){
  const c = [1,3,5].map(i => parseInt(h.substr(i,2),16)/255)
    .map(x => x <= 0.03928 ? x/12.92 : Math.pow((x+0.055)/1.055, 2.4));
  return 0.2126*c[0] + 0.7152*c[1] + 0.0722*c[2];
};
const ratio = function(a,b){ const l1=lum(a), l2=lum(b); return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05); };

// —— 从当前工作区 prototype/index.html 的 :root 解析令牌 ——
const html = fs.readFileSync(__dirname + "/../../../prototype/index.html","utf8");
const rootBlock = html.match(/:root\{([\s\S]*?)\n\}/)[1];
const TOK = {};
for (const m of rootBlock.matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g)) TOK[m[1]] = m[2].trim();

const names = Object.keys(TOK);
console.log("令牌总数 =", names.length);

// ——— 候选对比：文档现值 vs team-lead 建议值 ———
const TL = {  // team-lead 建议
  "--text-disabled":"#7b7369", "--danger":"#a7473e", "--warn":"#806035", "--ok":"#457056",
  "--line-input":"#9f9083", "--line-check":"#9f9083", "--line-btn":"#9f9083", "--line-mark":"#9f9083",
  "--line-danger":"#c08578", "--line-warn":"#a0927a"
};
const BG = { // 所有"底"
  "--surface":"#fffdfa", "--bg":"#f5f0e8", "--surface-2":"#faf7f2", "--surface-sunken":"#f2ece3",
  "--surface-note":"#f3e9d8", "--tag-bg":"#e8dfe5", "--label-bg":"#efe9e0",
  "--danger-bg":"#f3dfd6", "--warn-bg":"#f7ecdb", "--ok-bg":"#dfe8df",
  "--track-bg":"#eee7dd", "--surface-note2":"#f3e9d8"
};
const TEXT = ["--text","--text-2","--text-sub","--text-disabled","--hint","--label-fg","--danger","--warn","--ok","--primary","--primary-deep","--danger-deep"];
const LINE = ["--line-input","--line-check","--line-btn","--line-mark","--line-danger"];

function evalSet(tok){
  const fails = [];
  // 正文 4.5
  for (const t of TEXT){
    for (const [bn,bv] of Object.entries(BG)){
      // 语义配对：文字色对"中性底"全测；状态色对"同语义底"测；状态色对中性底也测
      const r = ratio(tok[t], bv);
      if (r < 4.5) fails.push([`${t} on ${bn}`, r]);
    }
  }
  // 描边 3.0
  for (const l of LINE){
    for (const [bn,bv] of Object.entries(BG)){
      const r = ratio(tok[l], bv);
      if (r < 3.0) fails.push([`${l} on ${bn}`, r]);
    }
  }
  return fails;
}

console.log("\n=== A. 文档现值（工作区实况）===");
const cur = evalSet(TOK);
console.log("不达标项数 =", cur.length);
for (const [k,v] of cur) console.log("  ❌", k, "=", v.toFixed(2));

console.log("\n=== B. 套用 team-lead 建议值后 ===");
const T2 = Object.assign({}, TOK);
for (const [k,v] of Object.entries(TL)) T2[k] = v;
const f2 = evalSet(T2);
console.log("不达标项数 =", f2.length);
for (const [k,v] of f2) console.log("  ❌", k, "=", v.toFixed(2));

console.log("\n=== C. 逐项：A 现值 vs B 建议值 关键对比 ===");
const probe = [
  ["--text-disabled","--surface"],["--text-disabled","--bg"],
  ["--danger","--danger-bg"],["--danger","--tag-bg"],["--danger","--surface"],
  ["--warn","--warn-bg"],["--warn","--tag-bg"],["--warn","--danger-bg"],["--warn","--ok-bg"],["--warn","--track-bg"],
  ["--ok","--ok-bg"],["--ok","--tag-bg"],["--ok","--danger-bg"],
  ["--line-input","--surface"],["--line-input","--bg"],["--line-input","--surface-sunken"],["--line-input","--track-bg"],
  ["--line-danger","--surface"],["--line-danger","--bg"],["--line-danger","--surface-sunken"],
  ["--line-warn","--surface"],["--line-warn","--bg"]
];
for (const [t,b] of probe){
  const a = ratio(TOK[t], BG[b]), c = ratio(T2[t], BG[b]);
  const th = LINE.includes(t) ? 3.0 : 4.5;
  console.log(`  ${t.padEnd(18)} on ${b.padEnd(18)} A=${a.toFixed(2)}${a>=th?"✅":"❌"}  B=${c.toFixed(2)}${c>=th?"✅":"❌"}  ${(Math.abs(a-c)>0.02)?"← 差异":"(同)"}`);
}

console.log("\n=== D. 白字实底（四个身份色 + 状态色实底）===");
for (const [label,v] of [["--primary",TOK["--primary"]],["--primary-deep",TOK["--primary-deep"]],
  ["--danger",TOK["--danger"]],["--warn",TOK["--warn"]],["--ok",TOK["--ok"]],
  ["摘要 warn #a57c45","#a57c45"],["TL warn #806035","#806035"],["TL warn #8a6a3c","#8a6a3c"],["文档 warn #7e5e34",TOK["--warn"]]]){
  console.log(`  #FFFFFF on ${label.padEnd(22)} ${v} = ${ratio("#FFFFFF",v).toFixed(2)} ${ratio("#FFFFFF",v)>=4.5?"✅":"❌"}`);
}
console.log("\n  --text #29251f on 摘要 warn #a57c45 =", ratio("#29251f","#a57c45").toFixed(2));
console.log("  --text #29251f on #8a6a3c =", ratio("#29251f","#8a6a3c").toFixed(2));

console.log("\n=== E. 闸门 PAIRS 8 项（minicheck 第 1833-1841 行对账值）===");
const PAIRS = [
  ["主文字 on 卡片","--text","--surface",14.37],["次文字 on 卡片","--text-sub","--surface",5.39],
  ["提示 on 卡片","--hint","--surface",5.22],["分类标签 字/底","--label-fg","--label-bg",6.05],
  ["统计卡 已到期","--danger","--danger-bg",4.72],["统计卡 即将到期","--warn","--warn-bg",4.76],
  ["统计卡 时间充足","--ok","--ok-bg",5.55],["白字 on 主色按钮","#FFFFFF","--primary",4.57]
];
for (const [lb,f,b,prd] of PAIRS){
  const r = ratio(TOK[f], TOK[b]);
  console.log(`  ${lb.padEnd(20)} ${r.toFixed(2)} (PRD旧值 ${prd}) ${Math.abs(r-prd)>0.02?"← 需同步 PRD":"OK"}`);
}
