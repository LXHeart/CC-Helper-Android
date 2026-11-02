/* ⚠️ 归档快照（2026-11-01 迁自 docs/requirements/optimize/_tools/）：仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效，勿直接运行，勿当现行闸门。 */
/* 图表色板求解器 v3 —— 严格 maximin 贪心 + 带状放宽回退
 * 口径：HSV 定色相带；OKLab L 定明度；OKLab ΔE 定色差；WCAG 定对比度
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

const SURFACE="#fffdfa";
const HARD={"--ok":"#436d54","--primary":"#4d3045"};
const SOFT={"--danger":"#a5463d","--warn":"#7e5e34"};
const D_HARD=0.120, D_SOFT=0.075, D_PAIR=0.062;

const SEM=[
 {id:"food",n:"餐饮",h:[13,31]},
 {id:"transport",n:"交通",h:[188,214]},
 {id:"daily",n:"日用",h:[316,336]},
 {id:"shopping",n:"购物",h:[336,354]},
 {id:"housing",n:"居住",h:[256,288]},
 {id:"fun",n:"娱乐",h:[40,64]},
 {id:"medical",n:"医疗",h:[164,190]},
 {id:"study",n:"学习",h:[218,252]},
 {id:"social",n:"人情",h:[352,14]},
 {id:"salary",n:"工资",h:[290,316]},
];
const inBand=(H,a,b)=>a<=b?(H>=a&&H<=b):(H>=a||H<=b);

function genPool(sem, widen){
 const out=[], seen=new Set();
 const h0=sem.h[0]-widen, h1=sem.h[1]+widen;
 for(let L=0.40; L<=0.80001; L+=0.008){
  for(let C=0.02; C<=0.15001; C+=0.005){
   for(let H=0; H<360; H+=2){
    const hex=oklab2hex(L,C*Math.cos(H*Math.PI/180),C*Math.sin(H*Math.PI/180));
    if(!hex)continue;
    if(seen.has(hex))continue; seen.add(hex);
    const ch=hsv(hex);
    if(ch.S>0.34)continue;
    if(!inBand(ch.H,h0,h1))continue;
    if(ratio(hex,SURFACE)<2.5)continue;
    let mh=99,ms=99;
    for(const[s,v] of Object.entries(HARD)){const d=dE(hex,v);if(d<mh)mh=d;}
    for(const[s,v] of Object.entries(SOFT)){const d=dE(hex,v);if(d<ms)ms=d;}
    if(mh<D_HARD||ms<D_SOFT)continue;
    out.push(hex);
   }
  }
 }
 return out;
}
const POOL={},POOL_W={};
for(const s of SEM){
  POOL[s.id]=genPool(s,0);
  POOL_W[s.id]=genPool(s,18);
  console.log(`  ${s.n}(${s.id}) H ${s.h[0]}–${s.h[1]}° → 严格池 ${POOL[s.id].length}，放宽池 ${POOL_W[s.id].length}`);
}
// 严格 maximin 贪心：每次选「与已选全部 ΔE 最小值最大」的候选
function build(useWide){
 let sel=[], selMeta=[];
 for(let i=0;i<SEM.length;i++){
  const s=SEM[i];
  let pool = (useWide&&i>=8) ? POOL_W[s.id] : POOL[s.id];
  if(!pool.length) pool=POOL_W[s.id];
  let best=null,bestScore=-1e9;
  for(const c of pool){
   let mn=99; for(const p of sel){const d=dE(c,p);if(d<mn)mn=d;}
   if(sel.length && mn<D_PAIR) continue;             // 硬性两两下限
   // maximin 主导 + 轻微偏好「色相居中 & 饱和度中等」
   const ch=hsv(c);
   const mid=(s.h[0]+s.h[1])/2;
   let dh=Math.abs(ch.H-mid); if(dh>180)dh=360-dh;
   const score = (sel.length?mn:1) * 1000 - dh*0.4 - Math.abs(ch.S-0.24)*40;
   if(score>bestScore){bestScore=score;best=c;}
  }
  if(!best){ return null; }
  sel.push(best); selMeta.push({sem:s,hex:best});
 }
 return selMeta;
}
let bestMeta=null,bestScore=-1e9;
for(let attempt=0;attempt<12;attempt++){
  const m=build(attempt%4===3);
  if(!m)continue;
  let sc=0;
  for(let i=0;i<m.length;i++){
   let mn=99; for(let j=0;j<m.length;j++) if(i!==j){const d=dE(m[i].hex,m[j].hex); if(d<mn)mn=d;}
   sc+=mn;
  }
  if(sc>bestScore){bestScore=sc;bestMeta=m;}
}
const M10=bestMeta.map(x=>x.hex);
console.log("\n  —— 最终 10 类语义化有序序列 ——");
let mp=99,mpp="";
for(let i=0;i<10;i++)for(let j=i+1;j<10;j++){const d=dE(M10[i],M10[j]);if(d<mp){mp=d;mpp=SEM[i].n+"/"+SEM[j].n;}}
SEM.forEach((s,i)=>{
 const c=M10[i],ch=hsv(c);
 let mh=99,ms=99,nh="",ns="";
 for(const[n,v]of Object.entries(HARD)){const d=dE(c,v);if(d<mh){mh=d;nh=n;}}
 for(const[n,v]of Object.entries(SOFT)){const d=dE(c,v);if(d<ms){ms=d;ns=n;}}
 let mn=99;for(let j=0;j<10;j++)if(j!==i){const d=dE(c,M10[j]);if(d<mn)mn=d;}
 console.log(`  ${String(i+1).padStart(2)}. ${s.n.padEnd(4)} ${c}  HSV H=${ch.H.toFixed(1)}° S=${ch.S.toFixed(3)}  OKLab L=${Lof(c).toFixed(3)}  与他色最近ΔE=${mn.toFixed(4)}  ΔE(${nh})=${mh.toFixed(4)}  ΔE(${ns})=${ms.toFixed(4)}  onSurface=${ratio(c,SURFACE).toFixed(2)}`);
});
let mhAll=99,msAll=99;
for(const c of M10){for(const[s,v]of Object.entries(HARD)){const d=dE(c,v);if(d<mhAll)mhAll=d;}for(const[s,v]of Object.entries(SOFT)){const d=dE(c,v);if(d<msAll)msAll=d;}}
console.log(`  最小两两ΔE=${mp.toFixed(4)} (${mpp}) → ${mp>=D_PAIR?"✅":"❌"}`);
console.log(`  硬分离最小ΔE=${mhAll.toFixed(4)} → ${mhAll>=D_HARD?"✅":"❌"}   软分离最小ΔE=${msAll.toFixed(4)} → ${msAll>=D_SOFT?"✅":"❌"}`);
console.log(`  on --surface 最低对比度=${Math.min(...M10.map(c=>ratio(c,SURFACE))).toFixed(2)} → ${Math.min(...M10.map(c=>ratio(c,SURFACE)))>=2.5?"✅":"❌"}`);

// 备选 A'：L+0.16（plum 深底卡片用，块上文字=--text 深墨）
const ALT=M10.map(c=>{
 const A=hex2oklab(c);
 for(let d=0.18;d>=0.01;d-=0.004){
  const hex=oklab2hex(A[0]+d,A[1],A[2]);
  if(!hex)continue;
  const ch=hsv(hex); if(ch.S>0.34)continue;
  let mh=99,ms=99;
  for(const[s,v]of Object.entries(HARD)){const d2=dE(hex,v);if(d2<mh)mh=d2;}
  for(const[s,v]of Object.entries(SOFT)){const d2=dE(hex,v);if(d2<ms)ms=d2;}
  if(mh>=D_HARD&&ms>=D_SOFT&&ratio("#29251f",hex)>=4.5) return hex;
 }
 return c;
});
console.log("\n  —— 备选序列 A'（L+0.16，plum 深底卡片；块上文字=--text 深墨）——");
SEM.forEach((s,i)=>console.log(`  ${String(i+1).padStart(2)}. ${s.n.padEnd(4)} ${M10[i]} → ${ALT[i]}  L ${Lof(M10[i]).toFixed(3)}→${Lof(ALT[i]).toFixed(3)}  --text on 色块=${ratio("#29251f",ALT[i]).toFixed(2)}`));

// 备选 B：纯冷色族 H190–295（结构上不可能与 terra/sand 混淆）
console.log("\n  —— 备选序列 B（纯冷色族 H190–295，结构上不可能与 terra/sand 混淆）——");
const COLD=[]; const used=[];
for(let i=0;i<SEM.length;i++){
 let best=null,bs=-1e9;
 for(let H=168;H<=302;H+=1.5){
  for(let L=0.38;L<=0.76;L+=0.008){
   for(let C=0.025;C<=0.16;C+=0.004){
    const hex=oklab2hex(L,C*Math.cos(H*Math.PI/180),C*Math.sin(H*Math.PI/180));
    if(!hex)continue;
    const ch=hsv(hex); if(ch.S>0.34)continue;
    if(ratio(hex,SURFACE)<2.5)continue;
    let mh=99,ms=99;
    for(const[s,v]of Object.entries(HARD)){const d=dE(hex,v);if(d<mh)mh=d;}
    for(const[s,v]of Object.entries(SOFT)){const d=dE(hex,v);if(d<ms)ms=d;}
    if(mh<D_HARD||ms<D_SOFT)continue;
    let mn=99;for(const u of used){const d=dE(hex,u);if(d<mn)mn=d;}
    if(used.length&&mn<0.050)continue;
    const sc=mn*1000+hsv(hex).S*20;
    if(sc>bs){bs=sc;best=hex;}
   }
  }
 }
 const pick=best||"#555b6d";
 COLD.push(pick); used.push(pick);
}
let mpc=99,mpcp="";for(let i=0;i<10;i++)for(let j=i+1;j<10;j++){const d=dE(COLD[i],COLD[j]);if(d<mpc){mpc=d;mpcp=SEM[i].n+"/"+SEM[j].n;}}
SEM.forEach((s,i)=>console.log(`  ${String(i+1).padStart(2)}. ${s.n.padEnd(4)} ${COLD[i]}  HSV H=${hsv(COLD[i]).H.toFixed(1)}°  OKLab L=${Lof(COLD[i]).toFixed(3)}  onSurface=${ratio(COLD[i],SURFACE).toFixed(2)}`));
console.log(`  最小两两ΔE=${mpc.toFixed(4)} (${mpcp}) → ${mpc>=0.050?"✅":"❌"} (备选B 阈值放宽至 0.050)`);
fs.writeFileSync(__dirname+"/_palette_result.json",JSON.stringify({M10,ALT,COLD},null,2));
console.log("\n→ _palette_result.json");
