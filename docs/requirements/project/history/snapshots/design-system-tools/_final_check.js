/* ⚠️ 归档快照（2026-11-01 迁自 docs/requirements/optimize/_tools/）：仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效，勿直接运行，勿当现行闸门。 */
/* 最终交付验证：文档 §2 令牌表 ↔ 工作区两端 ↔ 对比度矩阵 全链路核对 */
const fs=require("fs");
const ROOT="/Users/LXH/claude/CC Helper";
const lum=h=>{const c=[1,3,5].map(i=>parseInt(h.substr(i,2),16)/255).map(x=>x<=0.03928?x/12.92:Math.pow((x+0.055)/1.055,2.4));return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2];};
const ratio=(a,b)=>{const l1=lum(a),l2=lum(b);return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05);};

// ① 解析文档 §2.1 原型 :root
const doc=fs.readFileSync(ROOT+"/docs/requirements/optimize/设计系统-暖纸调性.md","utf8");
const sec21=doc.split("### 2.1 原型端")[1].split("### 2.2")[0];
const sec22=doc.split("### 2.2 小程序端")[1].split("### 2.3")[0];
function parseTok(block){const o={};for(const m of block.matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g))o[m[1]]=m[2].trim();return o;}
const T_DOC=parseTok(sec21), T_DOC2=parseTok(sec22);
// ② 工作区两端
const html=fs.readFileSync(ROOT+"/prototype/index.html","utf8");
const T_HTML=parseTok(html.match(/:root\{([\s\S]*?)\n\}/)[1]);
const wxss=fs.readFileSync(ROOT+"/miniprogram/app.wxss","utf8");
const T_WXSS=parseTok(wxss.match(/page\{([\s\S]*?)\n\}/)[1]);

console.log("=== ① 令牌个数 ===");
console.log(`  文档 §2.1 = ${Object.keys(T_DOC).length}  文档 §2.2 = ${Object.keys(T_DOC2).length}  原型 = ${Object.keys(T_HTML).length}  小程序 = ${Object.keys(T_WXSS).length}`);
const N=71;
let cntOK=Object.keys(T_DOC).length===N&&Object.keys(T_DOC2).length===N&&Object.keys(T_HTML).length===N&&Object.keys(T_WXSS).length===N;
console.log(`  全部 = 71? ${cntOK?"✅":"❌"}`);

console.log("\n=== ② 文档 §2.1 ↔ §2.2 逐名逐值 ===");
let d12=0;
for(const k of Object.keys(T_DOC)){
  if(T_DOC[k]!==T_DOC2[k]){console.log(`  ❌ ${k}: ${T_DOC[k]} vs ${T_DOC2[k]}`);d12++;}
}
console.log(d12?`  ${d12} 处不一致 ❌`:"  完全一致 ✅");

console.log("\n=== ③ 文档 §2.1 ↔ 工作区两端 ===");
let d13=0;
for(const k of Object.keys(T_DOC)){
  if(T_DOC[k]!==T_HTML[k]){console.log(`  ❌ 原型 ${k}: 文档 ${T_DOC[k]} vs 代码 ${T_HTML[k]}`);d13++;}
  if(T_DOC[k]!==T_WXSS[k]){console.log(`  ❌ 小程序 ${k}: 文档 ${T_DOC[k]} vs 代码 ${T_WXSS[k]}`);d13++;}
}
console.log(d13?`  ${d13} 处不一致 ❌`:"  完全一致 ✅");

console.log("\n=== ④ 身份色 12 个是否未改（冷绿原值）===");
const ORIG={"--accent-1":"#3F8265","--accent-2":"#3C7E9A","--accent-3":"#2B2B82","--accent-4":"#8A6A2F","--accent-5":"#955D98",
"--accent-bg-1":"#E8F2EC","--accent-bg-2":"#EAEFF1","--accent-bg-3":"#E9E9F1","--accent-bg-4":"#F1EEE9","--accent-bg-5":"#EFEBEF",
"--accent-planned":"#C6D2CB","--accent-planned-bg":"#F1F5F2"};
let accOK=true;
for(const[k,v] of Object.entries(ORIG)){
  const a=T_DOC[k], b=T_HTML[k], c=T_WXSS[k];
  if(a!==v||b!==v||c!==v){console.log(`  ❌ ${k}: 文档${a} 原型${b} 小程序${c}（应 ${v}）`);accOK=false;}
}
console.log(accOK?"  12 个身份色三处全部保持原值 ✅":"  ❌ 有改动");

console.log("\n=== ⑤ 圆角 ===");
const R={"--r-xs":"8px","--r-sm":"12px","--r-md":"16px","--r-lg":"20px","--r-xl":"22px","--r-pill":"999px"};
for(const[k,v] of Object.entries(R)) console.log(`  ${k} = ${T_DOC[k]} ${T_DOC[k]===v?"✅":"❌ 应 "+v}`);

console.log("\n=== ⑥ 阴影 rgba 基色是否全为暖棕调 ===");
let shOK=true;
for(const[k,v] of Object.entries(T_DOC)){
  if(k.startsWith("--shadow")){
    const m=v.match(/rgba\((\d+),(\d+),(\d+)/);
    if(!m){console.log(`  ❌ ${k} 格式异常: ${v}`);shOK=false;continue;}
    const[r,g,b]=[+m[1],+m[2],+m[3]];
    const warm=(r>g&&g>b);
    console.log(`  ${k} = rgba(${r},${g},${b}) ${warm?"✅ 暖棕(r>g>b)":"❌ 非暖棕"}  ${v}`);
    if(!warm)shOK=false;
  }
}
console.log(shOK?"  阴影基色全部暖棕 ✅":"  ❌ 有非暖棕");

console.log("\n=== ⑦ 对比度：187 项两两交叉矩阵（文档 §2.1 值）===");
const BGS=["--bg","--bg2","--surface","--surface-2","--surface-sunken","--surface-note","--label-bg","--tag-bg","--warn-bg","--danger-bg","--ok-bg","--track-bg"];
const TEXTS=["--text","--text-2","--text-sub","--text-disabled","--hint","--label-fg","--danger","--warn","--ok","--primary","--primary-deep","--danger-deep"];
const LINES=["--line-input","--line-check","--line-btn","--line-mark","--line-danger"];
let fail=0,n=0,minT=99,minL=99;
for(const t of TEXTS)for(const b of BGS){const r=ratio(T_DOC[t],T_DOC[b]);n++;if(r<4.5){fail++;console.log(`  ❌ ${t} on ${b} = ${r.toFixed(2)}`);}if(r<minT)minT=r;}
for(const l of LINES)for(const b of BGS){const r=ratio(T_DOC[l],T_DOC[b]);n++;if(r<3){fail++;console.log(`  ❌ ${l} on ${b} = ${r.toFixed(2)}`);}if(r<minL)minL=r;}
// 白底
for(const l of LINES){const r=ratio(T_DOC[l],"#FFFFFF");n++;if(r<3){fail++;console.log(`  ❌ ${l} on #FFFFFF = ${r.toFixed(2)}`);}}
for(const b of ["--primary","--primary-deep"]){const r=ratio("#FFFFFF",T_DOC[b]);n++;if(r<4.5){fail++;console.log(`  ❌ 白字 on ${b} = ${r.toFixed(2)}`);}}
console.log(`  矩阵 ${n} 项，FAIL = ${fail} → ${fail===0?"✅":"❌"}   正文最差 ${minT.toFixed(2)}  描边最差 ${minL.toFixed(2)}`);

console.log("\n=== ⑧ team-lead 点名的 12 个组合 + 白字实底 4 项 ===");
const P=[["--text","--bg"],["--text","--surface"],["--text-2","--surface"],["--text-sub","--surface"],["--text-sub","--bg"],
["--text-disabled","--surface"],["--label-fg","--label-bg"],["--danger","--danger-bg"],["--warn","--warn-bg"],["--ok","--ok-bg"],
["--primary","--surface"],["--primary","--tag-bg"],["--line-input","--surface"],["--line-check","--surface"],["--line-btn","--surface"]];
for(const[t,b] of P){const r=ratio(T_DOC[t],T_DOC[b]);const th=(t.startsWith("--line"))?3:4.5;
 console.log(`  ${t.padEnd(16)} on ${b.padEnd(14)} = ${r.toFixed(2)} ${r>=th?"✅":"❌"}`);}
console.log("  --- 白字实底 ---");
for(const b of ["--primary","--danger","--warn","--ok"]){const r=ratio("#FFFFFF",T_DOC[b]);
 console.log(`  #FFFFFF on ${b.padEnd(14)} = ${r.toFixed(2)} ${r>=4.5?"✅":"❌"}`);}

console.log("\n=== ⑨ minicheck PAIRS 8 项（新实测值，需同步 PRD §8.1）===");
const PAIRS=[["主文字 on 卡片","--text","--surface",14.37],["次文字 on 卡片","--text-sub","--surface",5.39],
["提示 on 卡片","--hint","--surface",5.22],["分类标签 字/底","--label-fg","--label-bg",6.05],
["统计卡 已到期","--danger","--danger-bg",4.72],["统计卡 即将到期","--warn","--warn-bg",4.76],
["统计卡 时间充足","--ok","--ok-bg",5.55],["白字 on 主色按钮","#FFFFFF","--primary",4.57]];
for(const[lb,f,b,prd] of PAIRS){const a=f[0]==="#"?f:T_DOC[f],bv=T_DOC[b];const r=ratio(a,bv);
 console.log(`  ${lb.padEnd(18)} ${r.toFixed(2)}  (PRD旧 ${prd} → ${Math.abs(r-prd)>0.02?"需同步":"一致"})`);}

console.log("\n=== ⑩ 文档中的关键数字是否与实测一致 ===");
const CHECKS=[
 ["--warn 白字实底 5.94","5.94:1",ratio("#FFFFFF",T_DOC["--warn"]).toFixed(2)+":1"],
 ["--warn on --warn-bg 5.08","5.08:1",ratio(T_DOC["--warn"],T_DOC["--warn-bg"]).toFixed(2)+":1"],
 ["--text-sub on --surface 5.83","5.83:1",ratio(T_DOC["--text-sub"],T_DOC["--surface"]).toFixed(2)+":1"],
 ["--text on --surface 15.00","15.00:1",ratio(T_DOC["--text"],T_DOC["--surface"]).toFixed(2)+":1"],
 ["--line-input on --surface 3.86","3.86:1",ratio(T_DOC["--line-input"],T_DOC["--surface"]).toFixed(2)+":1"],
 ["--line-input on --tag-bg 3.01","3.01:1",ratio(T_DOC["--line-input"],T_DOC["--tag-bg"]).toFixed(2)+":1"],
];
for(const[lb,doc_v,real] of CHECKS){
 const inDoc=doc.includes(doc_v);
 console.log(`  ${lb.padEnd(30)} 文档${inDoc?"有":"无"}该值   实测=${real} ${doc_v===real?"✅":"❌ 不一致"}`);
}
