/* ⚠️ 归档快照（2026-11-01 迁自 docs/requirements/optimize/_tools/）：仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效，勿直接运行，勿当现行闸门。 */
/* 图表色板求解器（OKLab 口径，与文档 §6.2 一致）
 * 目标：
 *  1) 修正文档 §6.2 16 色板中违反「与状态色 ΔE≥0.085」的 3 个色
 *  2) 求 10 类语义化有序序列（餐饮/交通/日用/购物/居住/娱乐/医疗/学习/人情/工资）
 *  3) 求备选序列（同语义，L+0.06）
 */
const fs = require("fs");

// ---------- 色彩工具 ----------
const s2l = c => c<=0.04045 ? c/12.92 : Math.pow((c+0.055)/1.055,2.4);
const l2s = c => c<=0.0031308 ? 12.92*c : 1.055*Math.pow(c,1/2.4)-0.055;
function hex2rgb(h){ return [parseInt(h.substr(1,2),16),parseInt(h.substr(3,2),16),parseInt(h.substr(5,2),16)]; }
function rgb2hex(r,g,b){ return "#"+[r,g,b].map(v=>Math.max(0,Math.min(255,Math.round(v))).toString(16).padStart(2,"0")).join(""); }
function hex2oklab(h){
  const [R,G,B]=hex2rgb(h);
  const r=s2l(R/255), g=s2l(G/255), b=s2l(B/255);
  const l=Math.cbrt(0.4122214708*r+0.5363325363*g+0.0514459929*b);
  const m=Math.cbrt(0.2119034982*r+0.6806995451*g+0.1073969566*b);
  const s=Math.cbrt(0.0883024619*r+0.2817188376*g+0.6299787005*b);
  return [0.2104542553*l+0.7936177850*m-0.0040720468*s,
          1.9779984951*l-2.4285922050*m+0.4505937099*s,
          0.0259040371*l+0.7827717662*m-0.8086757660*s];
}
function oklab2hex(L,a,b){
  const l_=L+0.3963377774*a+0.2158037573*b, m_=L-0.1055613458*a-0.0638541728*b, s_=L-0.0894841775*a-1.2914855480*b;
  const l=l_*l_*l_, m=m_*m_*m_, s=s_*s_*s_;
  const r= 4.0767416621*l-3.3077115913*m+0.2309699292*s;
  const g=-1.2684380046*l+2.6097574011*m-0.3413193965*s;
  const bb=-0.0041960863*l-0.7034186147*m+1.7076147010*s;
  const R=Math.round(l2s(r)*255), G=Math.round(l2s(g)*255), B=Math.round(l2s(bb)*255);
  if(R<0||R>255||G<0||G>255||B<0||B>255) return null;
  return rgb2hex(R,G,B);
}
const dE=(a,b)=>{const A=hex2oklab(a),B=hex2oklab(b);return Math.hypot(A[0]-B[0],A[1]-B[1],A[2]-B[2]);};
const Lof=h=>hex2oklab(h)[0];
const Cof=h=>{const A=hex2oklab(h);return Math.hypot(A[1],A[2]);};
// HSV 色相/饱和/明度（文档 §6.2 表格用的就是这个空间）
function hsv(h){
  const [R,G,B]=hex2rgb(h).map(v=>v/255);
  const mx=Math.max(R,G,B), mn=Math.min(R,G,B), d=mx-mn;
  let H=0;
  if(d!==0){ if(mx===R)H=60*(((G-B)/d)%6); else if(mx===G)H=60*(((B-R)/d)+2); else H=60*(((R-G)/d)+4); }
  if(H<0)H+=360;
  return {H, S: mx===0?0:d/mx, V:mx};
}
// WCAG 对比度（与 minicheck 同口径）
const lum=h=>{const c=[1,3,5].map(i=>parseInt(h.substr(i,2),16)/255).map(x=>x<=0.03928?x/12.92:Math.pow((x+0.055)/1.055,2.4));return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2];};
const ratio=(a,b)=>{const l1=lum(a),l2=lum(b);return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05);};

const SURFACE="#fffdfa", SURFACE2="#faf7f2", BG="#f5f0e8";
const STATUS={"--danger":"#a5463d","--warn":"#7e5e34","--ok":"#436d54","--primary":"#4d3045"};
// 两两可比底（环图可能落在卡片/浅底上）
const CHART_BGS=[SURFACE,SURFACE2,BG];

// ================= 任务 A：修正文档 §6.2 的 16 色板 =================
console.log("=== 任务 A：修正 §6.2 16 色板违反「与状态色 ΔE≥0.085」的色 ===");
const DOC16=["#7c9c9c","#474a6b","#8d5e8d","#5e7c8d","#9b7a6f","#5d5341","#5e5e8d","#828d5e",
"#765664","#8b7c9c","#5e8d82","#9c9c7c","#68476b","#726f9b","#555b6d","#836775"];
const offenders=[];
for(const c of DOC16){
  for(const [sn,sv] of Object.entries(STATUS)){
    const d=dE(c,sv);
    if(d<0.085) offenders.push({c,sn,d});
  }
}
offenders.sort((a,b)=>a.d-b.d);
console.log("  违规项（ΔE<0.085）：");
for(const o of offenders) console.log(`    ${o.c} vs ${o.sn}(${STATUS[o.sn]}) ΔE=${o.d.toFixed(4)}`);

// 对违规色，在同色相族内微调 L（变深/变浅）直到达标
function fixColor(c){
  let best=null;
  const base=hsv(c);
  for(let dl=-0.30; dl<=0.30001; dl+=0.005){
    const cand=oklab2hex(Lof(c)+dl, hex2oklab(c)[1], hex2oklab(c)[2]);
    if(!cand) continue;
    const ch=hsv(cand);
    if(ch.S>0.35) continue;                       // 饱和度上限
    if(ch.H<0||ch.H>360) continue;
    if(ratio(cand,SURFACE)<2.5) continue;          // on surface 可见
    // 与状态色最小 ΔE
    let ms=99; for(const [sn,sv] of Object.entries(STATUS)){ const d=dE(cand,sv); if(d<ms)ms=d; }
    // 与其它 15 色最小 ΔE
    const others=DOC16.filter(x=>x!==c);
    let mp=99; for(const o of others){ const d=dE(cand,o); if(d<mp)mp=d; }
    // 与合并桶色
    const mb=dE(cand,"#d8cfc2");
    const score=Math.min(ms/0.085, mp/0.048, mb/0.12);
    if(ms>=0.085 && mp>=0.048 && (!best||score>best.score))
      best={cand,score,ms,mp,mb,dl};
  }
  return best;
}
const FIXED=DOC16.slice();
const BAD=[...new Set(offenders.map(x=>x.c))];
for(const o of BAD){
  const f=fixColor(o);
  if(f){ FIXED[FIXED.indexOf(o)]=f.cand;
    console.log(`  ✅ ${o} → ${f.cand} (ΔL=${f.dl.toFixed(3)})  与状态色最小ΔE=${f.ms.toFixed(4)}  与他色最小ΔE=${f.mp.toFixed(4)}`);
  } else console.log(`  ❌ ${o} 无法在同族内修正`);
}
// 复核修正后
let ok=true;
console.log("  —— 修正后复核 ——");
for(const c of FIXED){
  for(const [sn,sv] of Object.entries(STATUS)){ const d=dE(c,sv); if(d<0.085){ok=false;console.log(`    ❌ ${c} vs ${sn} ΔE=${d.toFixed(4)}`);} }
}
let mp16=99,mpp="";
for(let i=0;i<FIXED.length;i++)for(let j=i+1;j<FIXED.length;j++){const d=dE(FIXED[i],FIXED[j]);if(d<mp16){mp16=d;mpp=FIXED[i]+"/"+FIXED[j];}}
console.log(`  与状态色全部 ≥0.085 → ${ok?"✅":"❌"}   最小两两ΔE=${mp16.toFixed(4)} (${mpp}) → ${mp16>=0.048?"✅":"❌"}`);
let mb16=99; for(const c of FIXED) { const d=dE("#d8cfc2",c); if(d<mb16)mb16=d; }
console.log(`  与合并桶 #d8cfc2 最小ΔE=${mb16.toFixed(4)} → ${mb16>=0.12?"✅":"❌"}`);
console.log("  最终 16 色板：", FIXED.join(" "));

// ================= 任务 B：10 类语义化有序序列 =================
console.log("\n=== 任务 B：10 类语义化有序序列 ===");
const SEM=[
  {id:"food",        n:"餐饮", hsv:[16,30]},
  {id:"transport",   n:"交通", hsv:[193,216]},
  {id:"daily",       n:"日用", hsv:[318,338]},
  {id:"shopping",    n:"购物", hsv:[344,358]},
  {id:"housing",     n:"居住", hsv:[262,288]},
  {id:"fun",         n:"娱乐", hsv:[44,66]},
  {id:"medical",     n:"医疗", hsv:[168,192]},
  {id:"study",       n:"学习", hsv:[224,250]},
  {id:"social",      n:"人情", hsv:[350,12]},
  {id:"salary",      n:"工资", hsv:[292,314]},
];
// 候选池：OKLab (L,C,Hok) → hex，再按 HSV 色相带过滤
function pool(sem){
  const out=[];
  for(let L=0.34; L<=0.80001; L+=0.01){
    for(let C=0.0; C<=0.155; C+=0.005){
      for(let H=0; H<360; H+=2){
        const a=C*Math.cos(H*Math.PI/180), b=C*Math.sin(H*Math.PI/180);
        const hex=oklab2hex(L,a,b);
        if(!hex) continue;
        const ch=hsv(hex);
        if(ch.S>0.35) continue;
        if(ratio(hex,SURFACE)<2.5) continue;
        let inBand=false;
        for(let h=0;h<360;h+=1){ if(Math.abs(((ch.H-h+540)%360)-180)<=180){ } }
        // 色相带判定（含环绕）
        const [h0,h1]=sem.hsv;
        const inb = h0<=h1 ? (ch.H>=h0&&ch.H<=h1) : (ch.H>=h0||ch.H<=h1);
        if(!inb) continue;
        // 与状态色分离
        let ms=99; for(const [sn,sv] of Object.entries(STATUS)){const d=dE(hex,sv); if(d<ms)ms=d;}
        if(ms<0.085) continue;
        out.push({hex,ms,L:C?L:L,C});
      }
    }
  }
  return out;
}
const POOL={};
for(const s of SEM){
  let p=pool(s);
  // 均匀采样到 <=900
  if(p.length>900){ const st=p.length/900; p=Array.from({length:900},(_,i)=>p[Math.floor(i*st)]); }
  POOL[s.id]=p;
  console.log(`  ${s.n}(${s.id}) HSV色相带 ${s.hsv[0]}–${s.hsv[1]}° → 候选 ${p.length}`);
}
// 贪心构造 + 爬山
function scoreSel(sel){
  let s=0;
  for(let i=0;i<sel.length;i++){
    for(const [sn,sv] of Object.entries(STATUS)) s+=Math.min(dE(sel[i],sv),0.20)*10;
    for(let j=i+1;j<sel.length;j++) s+=Math.min(dE(sel[i],sel[j]),0.15)*20;
    // 顺序语义惩罚：相邻类别色相过近
    if(i>0){ let dh=Math.abs(hsv(sel[i]).H-hsv(sel[i-1]).H); if(dh>180)dh=360-dh; s-=Math.min(dh,60)*0.01; }
  }
  return s;
}
let bestSel=null,bestScore=-1e9;
for(let restart=0; restart<6; restart++){
  let sel=[];
  const order=SEM.map(s=>s.id);
  for(const id of order){
    const p=POOL[id];
    let bb=null,bs=-1e9;
    for(const cand of p){
      let ms=99; for(const [sn,sv] of Object.entries(STATUS)){const d=dE(cand.hex,sv);if(d<ms)ms=d;}
      let mp=99; for(const prev of sel){const d=dE(cand.hex,prev);if(d<mp)mp=d;}
      const sc = Math.min(ms/0.085,1)*40 + Math.min(mp/0.048,1)*40 + (cand.C)*30 + hsv(cand.hex).S*20;
      if(sc>bs){bs=sc;bb=cand;}
    }
    sel.push(bb.hex);
  }
  // 爬山
  let cur=scoreSel(sel), improved=true, iter=0;
  while(improved && iter<60){
    improved=false; iter++;
    for(let i=0;i<sel.length;i++){
      const p=POOL[SEM[i].id];
      for(const cand of p){
        if(sel.includes(cand.hex)) continue;
        const old=sel[i]; sel[i]=cand.hex;
        const ns=scoreSel(sel);
        if(ns>cur+1e-6){ cur=ns; improved=true; break; }
        sel[i]=old;
      }
    }
  }
  if(cur>bestScore){ bestScore=cur; bestSel=sel.slice(); }
}
const SEM10=bestSel;
console.log("\n  —— 最终 10 类语义序列 ——");
SEM.forEach((s,i)=>{
  const c=SEM10[i]; const ch=hsv(c);
  let ms=99,mn=""; for(const [sn,sv] of Object.entries(STATUS)){const d=dE(c,sv);if(d<ms){ms=d;mn=sn;}}
  console.log(`  ${String(i+1).padStart(2)}. ${s.n.padEnd(4)} ${c}  HSV H=${ch.H.toFixed(1)}° S=${ch.S.toFixed(3)} V=${ch.V.toFixed(3)}  OKLab L=${Lof(c).toFixed(3)} C=${Cof(c).toFixed(3)}  ΔE最近状态色(${mn})=${ms.toFixed(4)}  onSurface=${ratio(c,SURFACE).toFixed(2)}`);
});
let mp10=99,mpp10="";
for(let i=0;i<10;i++)for(let j=i+1;j<10;j++){const d=dE(SEM10[i],SEM10[j]);if(d<mp10){mp10=d;mpp10=SEM[i].n+"/"+SEM[j].n;}}
let ms10=99,msn10="";
for(const c of SEM10)for(const[sn,sv]of Object.entries(STATUS)){const d=dE(c,sv);if(d<ms10){ms10=d;msn10=c+" vs "+sn;}}
let minCon10=99;
for(const c of SEM10)for(const b of CHART_BGS){const r=ratio(c,b);if(r<minCon10)minCon10=r;}
console.log(`  最小两两ΔE=${mp10.toFixed(4)} (${mpp10}) → ${mp10>=0.048?"✅":"❌"}`);
console.log(`  与状态色最小ΔE=${ms10.toFixed(4)} (${msn10}) → ${ms10>=0.085?"✅":"❌"}`);
console.log(`  三个可比底上的最低对比度=${minCon10.toFixed(2)} → ${minCon10>=2.5?"✅":"❌"}`);

// ================= 任务 C：备选序列（L+0.06） =================
console.log("\n=== 任务 C：备选序列（主序列 L+0.06，用于深底 plum 卡片） ===");
const ALT10=SEM10.map(c=>{
  const A=hex2oklab(c);
  for(let d=0.06; d>=0.005; d-=0.005){
    const hex=oklab2hex(A[0]+d, A[1], A[2]);
    if(!hex) continue;
    const ch=hsv(hex);
    if(ch.S>0.35) continue;
    let ok=true;
    for(const [sn,sv] of Object.entries(STATUS)) if(dE(hex,sv)<0.085) ok=false;
    if(ok) return hex;
  }
  return c;
});
SEM.forEach((s,i)=>console.log(`  ${String(i+1).padStart(2)}. ${s.n.padEnd(4)} ${SEM10[i]} → ${ALT10[i]}  L ${Lof(SEM10[i]).toFixed(3)}→${Lof(ALT10[i]).toFixed(3)}`));

fs.writeFileSync(__dirname+"/_palette_result.json", JSON.stringify({FIXED, SEM10, ALT10,
  minPair16:mp16, minStatus16:ms16Calc(), minPair10:mp10, minStatus10:ms10}, null, 2));
function ms16Calc(){ let m=99; for(const c of FIXED)for(const[sn,sv]of Object.entries(STATUS)){const d=dE(c,sv);if(d<m)m=d;} return m; }
console.log("\n结果已写入 _palette_result.json");
