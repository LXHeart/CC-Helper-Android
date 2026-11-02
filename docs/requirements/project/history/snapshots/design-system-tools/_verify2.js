/* ⚠️ 归档快照（2026-11-01 迁自 docs/requirements/optimize/_tools/）：仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效，勿直接运行，勿当现行闸门。 */
/* 验证文档中的关键论断真伪 */
const fs = require("fs");
const lum = function(h){ const c=[1,3,5].map(i=>parseInt(h.substr(i,2),16)/255).map(x=>x<=0.03928?x/12.92:Math.pow((x+0.055)/1.055,2.4)); return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2]; };
const ratio = (a,b)=>{const l1=lum(a),l2=lum(b);return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05);};
const ROOT = "/Users/LXH/claude/CC Helper";

// ① app.wxss page{} 里 #FFFFFF 的持有者 —— 验证"唯一持有"论断
const wxss = fs.readFileSync(ROOT+"/miniprogram/app.wxss","utf8");
const pageBlock = wxss.match(/page\{([\s\S]*?)\n\}/)[1];
const tokMap = {};
for (const m of pageBlock.matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g)) tokMap[m[1]] = m[2].trim();
const holders = Object.entries(tokMap).filter(([k,v])=>v.toUpperCase()==="#FFFFFF");
console.log("① 持有 #FFFFFF 的令牌 =", holders.length ? holders.map(h=>h[0]).join(", ") : "无");
console.log("   令牌总数 =", Object.keys(tokMap).length);

// ② WXSS 全域 #FFFFFF 出现次数（A7 风险面）
const wxssAll = fs.readFileSync(ROOT+"/miniprogram/app.wxss","utf8");
console.log("   app.wxss 中 #FFFFFF 出现次数 =", (wxssAll.match(/#FFFFFF/gi)||[]).length);

// ③ 文档 §3.3 声称的摘要值实测 —— 逐条复核
console.log("\n② 复核文档 §3.3「摘要 D-1 建议值实测」：");
const AB = {
  "--surface":"#fffdfa","--surface-sunken":"#f2ece3","--tag-bg":"#e8dfe5","--label-bg":"#efe9e0",
  "--surface-note":"#f3e9d8","--danger-bg":"#f3dfd6","--warn-bg":"#f7ecdb","--ok-bg":"#dfe8df","--bg":"#f5f0e8"
};
const claims = [
  ["--text-sub","#746d63","--surface-sunken",4.35],["--text-sub","#746d63","--tag-bg",3.92],
  ["--text-disabled","#7d756b","--label-bg",3.54],["--text-disabled","#7d756b","--surface",4.47],
  ["--text-disabled","#7d756b","--bg",4.00],
  ["--danger","#b44d43","--danger-bg",4.00],["--warn","#a57c45","--warn-bg",2.95],
  ["--warn","#a57c45","--surface",3.71],["--warn","#a57c45","--surface-note",2.95],
  ["--ok","#477358","--ok-bg",4.34],
  ["--line-input","#a8988a","#FFFFFF",2.79],["--line-input","#a8988a","--bg",2.46],
  ["--line-btn","#a8988a","#FFFFFF",2.79],["--line-mark","#a8988a","#FFFFFF",2.79],
  ["--line-danger","#c88b7e","#FFFFFF",2.82]
];
let bad=0;
for (const [t,v,b,claim] of claims){
  const bv = b[0]==="#"?b:AB[b];
  const r = ratio(v,bv);
  const ok = Math.abs(r-claim)<=0.02;
  if(!ok) bad++;
  console.log(`  ${ok?"✅":"❌"} ${t} ${v} on ${b} 实算=${r.toFixed(2)} 文档声称=${claim}`);
}
console.log("  不符条数 =", bad);

// ④ §3.5 二轮修正后矩阵 —— 完整跑 182 项
console.log("\n③ 完整跑 182 项两两交叉矩阵（文档 §2.1 最终值）：");
const html = fs.readFileSync(ROOT+"/prototype/index.html","utf8");
const TOK = {};
for (const m of html.match(/:root\{([\s\S]*?)\n\}/)[1].matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g)) TOK[m[1]]=m[2].trim();
const BGS = ["--bg","--bg2","--surface","--surface-2","--surface-sunken","--surface-note","--label-bg","--tag-bg","--warn-bg","--danger-bg","--ok-bg","--track-bg"];
const TEXTS = ["--text","--text-2","--text-sub","--text-disabled","--hint","--label-fg","--danger","--warn","--ok","--primary","--primary-deep","--danger-deep"];
const LINES = ["--line-input","--line-check","--line-btn","--line-mark","--line-danger"];
let fail=0, n=0, minT=99, minL=99, minWhere="";
for (const t of TEXTS) for (const b of BGS){
  const r = ratio(TOK[t], TOK[b]); n++;
  if (r<4.5){fail++;console.log("  ❌ TEXT",t,"on",b,"=",r.toFixed(2));}
  if (r<minT){minT=r;minWhere=t+" on "+b;}
}
for (const l of LINES) for (const b of BGS){
  const r = ratio(TOK[l], TOK[b]); n++;
  if (r<3.0){fail++;console.log("  ❌ LINE",l,"on",b,"=",r.toFixed(2));}
  if (r<minL){minL=r;minWhere=l+" on "+b;}
}
console.log(`  矩阵项数 = ${n}  FAIL = ${fail}  ${fail===0?"✅":""}`);
console.log(`  正文最差 = ${minT.toFixed(2)} (${minWhere})`);
let minL2=99, mw2="";
for (const l of LINES) for (const b of BGS){ const r=ratio(TOK[l],TOK[b]); if(r<minL2){minL2=r;mw2=l+" on "+b;} }
console.log(`  描边最差 = ${minL2.toFixed(2)} (${mw2})`);

// ⑤ team-lead 建议值 vs 文档值：单一配对 vs 交叉矩阵
console.log("\n④ team-lead 建议值在交叉矩阵下的表现：");
const TL={"--text-disabled":"#7b7369","--danger":"#a7473e","--warn":"#806035","--ok":"#457056",
"--line-input":"#9f9083","--line-check":"#9f9083","--line-btn":"#9f9083","--line-mark":"#9f9083",
"--line-danger":"#c08578","--line-warn":"#a0927a"};
const T2=Object.assign({},TOK); for(const[k,v] of Object.entries(TL)) T2[k]=v;
let f2=0,n2=0;
for (const t of TEXTS) for (const b of BGS){ const r=ratio(T2[t],T2[b]); n2++; if(r<4.5)f2++; }
for (const l of LINES) for (const b of BGS){ const r=ratio(T2[l],T2[b]); n2++; if(r<3.0)f2++; }
console.log(`  team-lead 值：矩阵 ${n2} 项，FAIL = ${f2}  ${f2===0?"✅":"❌ 交叉矩阵下大面积失败"}`);
console.log(`  文档现值：  矩阵 ${n} 项，FAIL = ${fail}  ${fail===0?"✅":""}`);

// ⑥ team-lead 声称的单一配对值是否达标
console.log("\n⑤ 复核 team-lead 的单一配对修正值：");
const TLP=[["--text-disabled","#7b7369","--surface",4.60],["--danger","#a7473e","--danger-bg",4.52],
["--warn","#806035","--warn-bg",4.50],["--ok","#457056","--ok-bg",4.52],
["--line-input","#9f9083","--surface",3.05],["--line-danger","#c08578","--surface",3.01],["--line-warn","#a0927a","--surface",3.00]];
for(const[t,v,b,claim] of TLP){ const bv=b[0]==="#"?b:TOK[b]; const r=ratio(v,bv);
  console.log(`  ${Math.abs(r-claim)<=0.02?"✅":"❌"} ${t} ${v} on ${b} 实算=${r.toFixed(2)} 声称=${claim}`); }

// ⑦ sand 决策：白字 on 各 sand 候选
console.log("\n⑥ sand 实底方案实测：");
for(const [lb,v] of [["摘要 #a57c45","#a57c45"],["TL 文字色 #806035","#806035"],["TL 实底 #8a6a3c","#8a6a3c"],["文档 #7e5e34","#7e5e34"]]){
  const w=ratio("#FFFFFF",v), ink=ratio("#29251f",v);
  console.log(`  ${lb.padEnd(22)} 白字=${w.toFixed(2)}${w>=4.5?"✅":"❌"}  ink字=${ink.toFixed(2)}${ink>=4.5?"✅":"❌"}`);
}
