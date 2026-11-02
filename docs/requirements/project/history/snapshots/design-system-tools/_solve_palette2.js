/* ⚠️ 归档快照（2026-11-01 迁自 docs/requirements/optimize/_tools/）：仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效，勿直接运行，勿当现行闸门。 */
/* 图表色板求解器 v2
 * 口径统一：
 *   - 色相/饱和度 = HSV（H/S 同一空间）
 *   - 明度 = OKLab L（不用 HSL L，避免 §6.2 那种 H/S 与 L 混空间）
 *   - 色差 = OKLab ΔE
 *   - 对比度 = WCAG（与 minicheck 同口径）
 * 差异化约束（比「与全部状态色一刀切 ΔE≥0.085」更贴合产品语义）：
 *   - 与 --ok(sage绿) / --primary(plum紫)  硬分离 ΔE ≥ 0.120   ← 这两个最容易被误读成「状态」
 *   - 与 --danger(terra红) / --warn(sand黄) 软分离 ΔE ≥ 0.075   ← 允许语义相近，但必须肉眼可分
 *   - 两两 ΔE ≥ 0.055
 *   - on 三种可比底（surface / surface-2 / bg）≥ 2.5:1
 */
const fs=require("fs");
const s2l=c=>c<=0.04045?c/12.92:Math.pow((c+0.055)/1.055,2.4);
const l2s=c=>c<=0.0031308?12.92*c:1.055*Math.pow(c,1/2.4)-0.055;
function hex2rgb(h){return [parseInt(h.substr(1,2),16),parseInt(h.substr(3,2),16),parseInt(h.substr(5,2),16)];}
function rgb2hex(r,g,b){return "#"+[r,g,b].map(v=>Math.max(0,Math.min(255,Math.round(v))).toString(16).padStart(2,"0")).join("");}
function hex2oklab(h){const [R,G,B]=hex2rgb(h);const r=s2l(R/255),g=s2l(G/255),b=s2l(B/255);
 const l=Math.cbrt(0.4122214708*r+0.5363325363*g+0.0514459929*b),m=Math.cbrt(0.2119034982*r+0.6806995451*g+0.1073969566*b),s=Math.cbrt(0.0883024619*r+0.2817188376*g+0.6299787005*b);
 return [0.2104542553*l+0.7936177850*m-0.0040720468*s,1.9779984951*l-2.4285922050*m+0.4505937099*s,0.0259040371*l+0.7827717662*m-0.8086757660*s];}
function oklab2hex(L,a,b){const l_=L+0.3963377774*a+0.2158037573*b,m_=L-0.1055613458*a-0.0638541728*b,s_=L-0.0894841775*a-1.2914855480*b;
 const l=l_*l_*l_,m=m_*m_*m_,s=s_*s_*s_;
 const r=4.0767416621*l-3.3077115913*m+0.2309699292*s,g=-1.2684380046*l+2.6097574011*m-0.3413193965*s,bb=-0.0041960863*l-0.7034186147*m+1.7076147010*s;
 const R=Math.round(l2s(r)*255),G=Math.round(l2s(g)*255),B=Math.round(l2s(bb)*255);
 if(R<0||R>255||G<0||G>255||B<0||B>255)return null;return rgb2hex(R,G,B);}
const dE=(a,b)=>{const A=hex2oklab(a),B=hex2oklab(b);return Math.hypot(A[0]-B[0],A[1]-B[1],A[2]-B[2]);};
const Lof=h=>hex2oklab(h)[0];
function hsv(h){const [R,G,B]=hex2rgb(h).map(v=>v/255);const mx=Math.max(R,G,B),mn=Math.min(R,G,B),d=mx-mn;let H=0;
 if(d!==0){if(mx===R)H=60*(((G-B)/d)%6);else if(mx===G)H=60*(((B-R)/d)+2);else H=60*(((R-G)/d)+4);}
 if(H<0)H+=360;return {H,S:mx===0?0:d/mx,V:mx};}
const lum=h=>{const c=[1,3,5].map(i=>parseInt(h.substr(i,2),16)/255).map(x=>x<=0.03928?x/12.92:Math.pow((x+0.055)/1.055,2.4));return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2];};
const ratio=(a,b)=>{const l1=lum(a),l2=lum(b);return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05);};

const SURFACE="#fffdfa",SURFACE2="#faf7f2",BG="#f5f0e8";
const CHART_BGS=[SURFACE,SURFACE2,BG];
const HARD={"--ok":"#436d54","--primary":"#4d3045"};   // 硬分离
const SOFT={"--danger":"#a5463d","--warn":"#7e5e34"};  // 软分离
const D_HARD=0.120, D_SOFT=0.075, D_PAIR=0.062;

const SEM=[
 {id:"food",n:"餐饮",h:[14,30]},
 {id:"transport",n:"交通",h:[190,215]},
 {id:"daily",n:"日用",h:[318,336]},
 {id:"shopping",n:"购物",h:[336,352]},
 {id:"housing",n:"居住",h:[258,285]},
 {id:"fun",n:"娱乐",h:[42,62]},
 {id:"medical",n:"医疗",h:[166,192]},
 {id:"study",n:"学习",h:[220,250]},
 {id:"social",n:"人情",h:[352,12]},
 {id:"salary",n:"工资",h:[292,315]},
];
const inBand=(H,a,b)=>a<=b?(H>=a&&H<=b):(H>=a||H<=b);

function pool(sem){
 const out=[];
 for(let L=0.42; L<=0.78001; L+=0.012){
  for(let C=0.02; C<=0.15001; C+=0.006){
   for(let H=0; H<360; H+=3){
    const hex=oklab2hex(L,C*Math.cos(H*Math.PI/180),C*Math.sin(H*Math.PI/180));
    if(!hex) continue;
    const ch=hsv(hex);
    if(ch.S>0.34) continue;
    if(!inBand(ch.H,sem.h[0],sem.h[1])) continue;
    if(ratio(hex,SURFACE)<2.5) continue;                // 环图落点=最亮的 --surface，取最严口径
    let mh=99,ms=99;
    for(const[s,v] of Object.entries(HARD)){const d=dE(hex,v);if(d<mh)mh=d;}
    for(const[s,v] of Object.entries(SOFT)){const d=dE(hex,v);if(d<ms)ms=d;}
    if(mh<D_HARD||ms<D_SOFT) continue;
    out.push({hex,mh,ms});
   }
  }
 }
 return out;
}
const POOL={};
for(const s of SEM){
 let p=pool(s);
 if(p.length>1200){const st=p.length/1200;p=Array.from({length:1200},(_,i)=>p[Math.floor(i*st)]);}
 POOL[s.id]=p;
 console.log(`  ${s.n}(${s.id}) HSV H ${s.h[0]}–${s.h[1]}° → 合法候选 ${p.length}`);
}
function evalSel(sel){
 let sc=0;
 for(let i=0;i<sel.length;i++){
  let mh=99,ms=99;
  for(const[s,v] of Object.entries(HARD)){const d=dE(sel[i],v);if(d<mh)mh=d;}
  for(const[s,v] of Object.entries(SOFT)){const d=dE(sel[i],v);if(d<ms)ms=d;}
  sc += Math.min(mh/D_HARD,1.6)*30 + Math.min(ms/D_SOFT,1.6)*22;
  for(let j=i+1;j<sel.length;j++) sc += Math.min(dE(sel[i],sel[j])/D_PAIR,1.8)*26;
  // 相邻语义色相差拉开（有序序列要能快速扫读）
  if(i>0){let dh=Math.abs(hsv(sel[i]).H-hsv(sel[i-1]).H);if(dh>180)dh=360-dh;sc-=Math.min(dh,45)*0.06;}
 }
 return sc;
}
let best=null,bs=-1e9;
for(let r=0;r<8;r++){
 let sel=[];
 for(const s of SEM){
  const p=POOL[s.id]; let bb=null,bv=-1e9;
  for(const c of p){
   let mp=99; for(const prev of sel){const d=dE(c.hex,prev);if(d<mp)mp=d;}
   const sc=Math.min(c.mh/D_HARD,1.4)*45+Math.min(c.ms/D_SOFT,1.4)*30+Math.min(mp/D_PAIR,1.4)*35+hsv(c.hex).S*12;
   if(sc>bv){bv=sc;bb=c;}
  }
  sel.push(bb.hex);
 }
 let cur=evalSel(sel),imp=true,it=0;
 while(imp&&it<80){imp=false;it++;
  for(let i=0;i<sel.length;i++)for(const c of POOL[SEM[i].id]){
   if(sel.includes(c.hex))continue;
   const old=sel[i];sel[i]=c.hex;const ns=evalSel(sel);
   if(ns>cur+1e-6){cur=ns;imp=true;break;}sel[i]=old;
  }}
 if(cur>bs){bs=cur;best=sel.slice();}
}
const M10=best;
console.log("\n  —— 最终 10 类语义化有序序列 ——");
const rows=[];
SEM.forEach((s,i)=>{
 const c=M10[i],ch=hsv(c);
 let mh=99,ms=99,mnH="",mnS="";
 for(const[n,v] of Object.entries(HARD)){const d=dE(c,v);if(d<mh){mh=d;mnH=n;}}
 for(const[n,v] of Object.entries(SOFT)){const d=dE(c,v);if(d<ms){ms=d;mnS=n;}}
 let mc=99;for(const b of CHART_BGS){const r=ratio(c,b);if(r<mc)mc=r;}
 rows.push({n:s.n,hex:c,H:ch.H,S:ch.S,L:Lof(c),mh,ms,mc});
 console.log(`  ${String(i+1).padStart(2)}. ${s.n.padEnd(4)} ${c}  HSV H=${ch.H.toFixed(1)}° S=${ch.S.toFixed(3)}  OKLab L=${Lof(c).toFixed(3)}  ΔE硬分离(最差:${mnH})=${mh.toFixed(4)}  ΔE软分离(最差:${mnS})=${ms.toFixed(4)}  最低对比度=${mc.toFixed(2)}`);
});
let mp=99,mpp="";for(let i=0;i<10;i++)for(let j=i+1;j<10;j++){const d=dE(M10[i],M10[j]);if(d<mp){mp=d;mpp=SEM[i].n+"/"+SEM[j].n;}}
let mhAll=99,msAll=99;for(const c of M10){for(const[s,v]of Object.entries(HARD)){const d=dE(c,v);if(d<mhAll)mhAll=d;}for(const[s,v]of Object.entries(SOFT)){const d=dE(c,v);if(d<msAll)msAll=d;}}
console.log(`  最小两两ΔE=${mp.toFixed(4)} (${mpp}) → ${mp>=D_PAIR?"✅":"❌"}`);
console.log(`  硬分离最小ΔE=${mhAll.toFixed(4)} → ${mhAll>=D_HARD?"✅":"❌"}   软分离最小ΔE=${msAll.toFixed(4)} → ${msAll>=D_SOFT?"✅":"❌"}`);

// 备选序列：用于 plum 深底卡片 → 色块提亮(L+0.12)，块上文字改用 --text 深墨（白字在浅色块上不可用）
const ALT=M10.map(c=>{
 const A=hex2oklab(c);
 for(let d=0.16;d>=0.01;d-=0.004){
  const hex=oklab2hex(A[0]+d,A[1],A[2]);
  if(!hex)continue;
  const ch=hsv(hex); if(ch.S>0.34)continue;
  let mh=99,ms=99;
  for(const[s,v]of Object.entries(HARD)){const d2=dE(hex,v);if(d2<mh)mh=d2;}
  for(const[s,v]of Object.entries(SOFT)){const d2=dE(hex,v);if(d2<ms)ms=d2;}
  if(mh>=D_HARD&&ms>=D_SOFT && ratio("#29251f",hex)>=4.5) return hex;
 }
 return c;
});
console.log("\n  —— 备选序列 A'（L+0.16，plum 深底卡片用；块上文字=--text 深墨）——");
SEM.forEach((s,i)=>console.log(`  ${String(i+1).padStart(2)}. ${s.n.padEnd(4)} ${M10[i]} → ${ALT[i]}  L ${Lof(M10[i]).toFixed(3)}→${Lof(ALT[i]).toFixed(3)}  --text on 色块=${ratio("#29251f",ALT[i]).toFixed(2)}  白字 on 色块=${ratio("#FFFFFF",ALT[i]).toFixed(2)}`));

// 备选序列 B：纯冷色族（H200–290，结构上不可能与 terra/sand 混淆）—— 两两去重
console.log("\n  —— 备选序列 B（纯冷色族 H200–290，结构上不可能与 terra/sand 混淆）——");
const COLD=[]; const usedC=[];
for(let i=0;i<SEM.length;i++){
  const cands=[];
  for(let H=195;H<=292;H+=3){
   for(let L=0.40;L<=0.70;L+=0.015){
    for(let C=0.03;C<=0.14;C+=0.008){
     const hex=oklab2hex(L,C*Math.cos(H*Math.PI/180),C*Math.sin(H*Math.PI/180));
     if(!hex)continue;
     const ch=hsv(hex); if(ch.S>0.34)continue;
     if(ratio(hex,SURFACE)<2.5)continue;
     let mh=99,ms=99;
     for(const[s,v]of Object.entries(HARD)){const d=dE(hex,v);if(d<mh)mh=d;}
     for(const[s,v]of Object.entries(SOFT)){const d=dE(hex,v);if(d<ms)ms=d;}
     if(mh<D_HARD||ms<D_SOFT)continue;
     let mp3=99; for(const u of usedC){const d=dE(hex,u);if(d<mp3)mp3=d;}
     if(mp3<D_PAIR)continue;
     cands.push({hex,H,L,C,mp3});
    }
   }
  }
  cands.sort((a,b)=>b.mp3-a.mp3);
  const pick=cands.length?cands[0].hex:"#555b6d";
  COLD.push(pick); usedC.push(pick);
  console.log(`  ${String(i+1).padStart(2)}. ${SEM[i].n.padEnd(4)} ${pick}  HSV H=${hsv(pick).H.toFixed(1)}°  OKLab L=${Lof(pick).toFixed(3)}`);
}
let mpc=99,mpcp="";for(let i=0;i<10;i++)for(let j=i+1;j<10;j++){const d=dE(COLD[i],COLD[j]);if(d<mpc){mpc=d;mpcp=SEM[i].n+"/"+SEM[j].n;}}
console.log(`  最小两两ΔE=${mpc.toFixed(4)} (${mpcp}) → ${mpc>=D_PAIR?"✅":"❌"}`);

fs.writeFileSync(__dirname+"/_palette_result.json",JSON.stringify({M10,ALT,COLD,rows},null,2));
console.log("\n→ _palette_result.json");
