/* ⚠️ 归档快照（2026-11-01 迁自 docs/requirements/optimize/_tools/）：仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效，勿直接运行，勿当现行闸门。 */
/* 验算：文档现 §6.2 的 3 个修正值 vs 我的求解值，谁真正达标 */
const s2l=c=>c<=0.04045?c/12.92:Math.pow((c+0.055)/1.055,2.4);
function hex2rgb(h){return [parseInt(h.substr(1,2),16),parseInt(h.substr(3,2),16),parseInt(h.substr(5,2),16)];}
function hex2oklab(h){const [R,G,B]=hex2rgb(h).map(v=>s2l(v/255));
 const l=Math.cbrt(0.4122214708*R+0.5363325363*G+0.0514459929*B),m=Math.cbrt(0.2119034982*R+0.6806995451*G+0.1073969566*B),s=Math.cbrt(0.0883024619*R+0.2817188376*G+0.6299787005*B);
 return [0.2104542553*l+0.7936177850*m-0.0040720468*s,1.9779984951*l-2.4285922050*m+0.4505937099*s,0.0259040371*l+0.7827717662*m-0.8086757660*s];}
const dE=(a,b)=>{const A=hex2oklab(a),B=hex2oklab(b);return Math.hypot(A[0]-B[0],A[1]-B[1],A[2]-B[2]);};
function hsv(h){const [R,G,B]=hex2rgb(h).map(v=>v/255);const mx=Math.max(R,G,B),mn=Math.min(R,G,B),d=mx-mn;let H=0;
 if(d!==0){if(mx===R)H=60*(((G-B)/d)%6);else if(mx===G)H=60*(((B-R)/d)+2);else H=60*(((R-G)/d)+4);}
 if(H<0)H+=360;return {H,S:mx===0?0:d/mx,V:mx};}
const lum=h=>{const c=[1,3,5].map(i=>parseInt(h.substr(i,2),16)/255).map(x=>x<=0.03928?x/12.92:Math.pow((x+0.055)/1.055,2.4));return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2];};
const ratio=(a,b)=>{const l1=lum(a),l2=lum(b);return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05);};
const ST={"--danger":"#a5463d","--warn":"#7e5e34","--ok":"#436d54","--primary":"#4d3045"};

// 文档当前定稿的 16 色板
const DOC=["#7c9c9c","#474a6b","#8d5e8d","#5e7c8d","#9b7a6f","#494a2c","#5e5e8d","#828d5e",
"#815078","#8b7c9c","#5e8d82","#9c9c7c","#68476b","#726f9b","#59586f","#836775"];
// 我的求解值
const MINE=["#7c9c9c","#474a6b","#8d5e8d","#5e7c8d","#9b7a6f","#554b39","#5e5e8d","#828d5e",
"#af8c9b","#8b7c9c","#5e8d82","#9c9c7c","#68476b","#726f9b","#9ba2b6","#836775"];

function report(name, pal){
 console.log(`\n=== ${name} ===`);
 let minSt=99,msp="",minPair=99,mpp="",greenBad=[];
 for(const c of pal){
  for(const [sn,sv] of Object.entries(ST)){ const d=dE(c,sv); if(d<minSt){minSt=d;msp=c+" vs "+sn;} }
  const h=hsv(c).H;
  if(h>=75&&h<=165) greenBad.push(c+" H="+h.toFixed(1));
 }
 for(let i=0;i<pal.length;i++)for(let j=i+1;j<pal.length;j++){const d=dE(pal[i],pal[j]);if(d<minPair){minPair=d;mpp=pal[i]+"/"+pal[j];}}
 let mb=99; for(const c of pal){const d=dE("#d8cfc2",c); if(d<mb)mb=d;}
 let minCon=99; for(const c of pal){const r=ratio(c,"#fffdfa"); if(r<minCon)minCon=r;}
 console.log(`  与状态色最小ΔE = ${minSt.toFixed(4)} (${msp}) → ${minSt>=0.085?"✅":"❌"}`);
 console.log(`  两两最小ΔE      = ${minPair.toFixed(4)} (${mpp}) → ${minPair>=0.048?"✅":"❌"}`);
 console.log(`  合并桶最近ΔE   = ${mb.toFixed(4)} → ${mb>=0.12?"✅":"❌"}`);
 console.log(`  on surface 最低  = ${minCon.toFixed(2)} → ${minCon>=2.5?"✅":"❌"}`);
 console.log(`  落在绿族        = ${greenBad.length?greenBad.join(", "):"无 ✅"}`);
 // 逐色明细
 pal.forEach((c,i)=>{
  let ms=99,mn="";for(const[sn,sv]of Object.entries(ST)){const d=dE(c,sv);if(d<ms){ms=d;mn=sn;}}
  const h=hsv(c);
  console.log(`   ${String(i+1).padStart(2)}. ${c} H=${h.H.toFixed(1).padStart(5)}° S=${h.S.toFixed(2)} V=${h.V.toFixed(2)} ΔE最近(${mn})=${ms.toFixed(4)}${ms>=0.085?"✅":"❌"} onSurface=${ratio(c,"#fffdfa").toFixed(2)}`);
 });
}
report("文档当前定稿值（含 #494a2c/#815078/#59586f）", DOC);
report("我的求解值（#554b39/#af8c9b/#9ba2b6）", MINE);

// 收入色板
const INC=["#7286ac","#6b71a8","#7c898d","#6c5c9d","#917bb2"];
console.log("\n=== 收入色板 5 色 ===");
let mi=99,mip="";
for(let i=0;i<INC.length;i++)for(let j=i+1;j<INC.length;j++){const d=dE(INC[i],INC[j]);if(d<mi){mi=d;mip=INC[i]+"/"+INC[j];}}
let mis=99,misp="";
for(const c of INC){for(const[sn,sv]of Object.entries(ST)){const d=dE(c,sv);if(d<mis){mis=d;misp=c+" vs "+sn;}}}
console.log(`  两两最小ΔE=${mi.toFixed(4)} (${mip}) → ${mi>=0.048?"✅":"❌"}`);
console.log(`  与状态色最小ΔE=${mis.toFixed(4)} (${misp}) → ${mis>=0.085?"✅":"❌"}`);
INC.forEach(c=>{const h=hsv(c).H;console.log(`   ${c} H=${h.toFixed(1)}° ${h>=75&&h<=165?"⚠️绿族":"ok"} onSurface=${ratio(c,"#fffdfa").toFixed(2)}`);});
