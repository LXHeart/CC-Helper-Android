/* ⚠️ 归档快照（2026-11-01 迁自 docs/requirements/optimize/_tools/）：仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效，勿直接运行，勿当现行闸门。 */
/* OKLab 色差验算（与文档 §6.2 自述口径一致） */
const lum=h=>{const c=[1,3,5].map(i=>parseInt(h.substr(i,2),16)/255).map(x=>x<=0.03928?x/12.92:Math.pow((x+0.055)/1.055,2.4));return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2];};
const ratio=(a,b)=>{const l1=lum(a),l2=lum(b);return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05);};

// sRGB → OKLab
function srgb2lin(c){return c<=0.04045?c/12.92:Math.pow((c+0.055)/1.055,2.4);}
function hex2oklab(h){
  const r=srgb2lin(parseInt(h.substr(1,2),16)/255),
        g=srgb2lin(parseInt(h.substr(3,2),16)/255),
        b=srgb2lin(parseInt(h.substr(5,2),16)/255);
  const l=Math.cbrt(0.4122214708*r+0.5363325363*g+0.0514459929*b);
  const m=Math.cbrt(0.2119034982*r+0.6806995451*g+0.1073969566*b);
  const s=Math.cbrt(0.0883024619*r+0.2817188376*g+0.6299787005*b);
  return [0.2104542553*l+0.7936177850*m-0.0040720468*s,
          1.9779984951*l-2.4285922050*m+0.4505937099*s,
          0.0259040371*l+0.7827717662*m-0.8086757660*s];
}
const dE=(a,b)=>{const A=hex2oklab(a),B=hex2oklab(b);return Math.hypot(A[0]-B[0],A[1]-B[1],A[2]-B[2]);};
const toHexLab=(h)=>{const A=hex2oklab(h);return (A[1]>=0?"H "+A[1].toFixed(3):"H "+(A[1]+1).toFixed(3));};
const hueDeg=(h)=>{const A=hex2oklab(h);let H=Math.atan2(A[2],A[1])*180/Math.PI;if(H<0)H+=360;return H;};
const chroma=(h)=>{const A=hex2oklab(h);return Math.hypot(A[1],A[2]);};
const Lof=(h)=>hex2oklab(h)[0];

// 文档 §6.2 的 16 色板
const DOC16=["#7c9c9c","#474a6b","#8d5e8d","#5e7c8d","#9b7a6f","#5d5341","#5e5e8d","#828d5e",
"#765664","#8b7c9c","#5e8d82","#9c9c7c","#68476b","#726f9b","#555b6d","#836775"];
const STATUS={ "--danger":"#a5463d","--warn":"#7e5e34","--ok":"#436d54","--primary":"#4d3045" };

console.log("=== ① 复核文档 §6.2 的 16 色板（文档自述：两两 ΔE≥0.048、与状态色 ΔE≥0.085、饱和度≤0.35、on surface ≥2.5:1）===");
let minPair=99, minPairPair="", minSt=99, minStPair="", minSat=0, minC=99, minCon=99;
for(let i=0;i<DOC16.length;i++)for(let j=i+1;j<DOC16.length;j++){
  const d=dE(DOC16[i],DOC16[j]); if(d<minPair){minPair=d;minPairPair=`${DOC16[i]}/${DOC16[j]}`;}
}
for(const c of DOC16)for(const[sn,sv] of Object.entries(STATUS)){
  const d=dE(c,sv); if(d<minSt){minSt=d;minStPair=`${c} vs ${sn}`;}
}
for(const c of DOC16){
  const s=chroma(c); if(s>minSat)minSat=s;
  const ct=ratio(c,"#fffdfa"); if(ct<minCon)minCon=ct;
  const h=hueDeg(c);
  const inGreen = (h>=75 && h<=165);
  if(inGreen) console.log("  ⚠️ 落在绿族(75-165°):",c,"H="+h.toFixed(1));
}
console.log(`  最小两两 ΔE = ${minPair.toFixed(4)} (${minPairPair})  阈值0.048 → ${minPair>=0.048?"✅":"❌"}`);
console.log(`  与状态色最小 ΔE = ${minSt.toFixed(4)} (${minStPair})  阈值0.085 → ${minSt>=0.085?"✅":"❌"}`);
console.log(`  最大饱和度 C = ${minSat.toFixed(3)}  阈值0.35 → ${minSat<=0.35?"✅":"❌"}`);
console.log(`  on --surface 最低对比度 = ${minCon.toFixed(2)}  阈值2.5 → ${minCon>=2.5?"✅":"❌"}`);

console.log("\n=== ② 复核合并桶色 #d8cfc2 与 16 色的最小 ΔE（文档声称 0.176）===");
let m2=99; for(const c of DOC16){const d=dE("#d8cfc2",c); if(d<m2)m2=d;}
console.log(`  实算 = ${m2.toFixed(4)}  文档声称 0.176 → ${Math.abs(m2-0.176)<=0.005?"✅":"❌ 需修正"}`);

console.log("\n=== ③ 复核文档 §6.2 表格里自报的行数据 ===");
const rows=[
 ["#7c9c9c",180.0,0.21,0.549,0.168,2.92],["#474a6b",235.0,0.34,0.349,0.086,8.41],
 ["#8d5e8d",300.0,0.33,0.461,0.119,5.02],["#5e7c8d",201.7,0.33,0.461,0.093,4.36],
 ["#9b7a6f",15.0,0.28,0.522,0.096,3.83],["#5d5341",38.6,0.30,0.310,0.086,7.44],
 ["#5e5e8d",240.0,0.33,0.461,0.123,5.97],["#828d5e",74.0,0.33,0.461,0.114,3.49],
 ["#765664",333.8,0.27,0.400,0.088,6.30],["#8b7c9c",268.1,0.21,0.549,0.142,3.79],
 ["#5e8d82",166.0,0.33,0.461,0.103,3.69],["#9c9c7c",60.0,0.21,0.549,0.167,2.77],
 ["#68476b",295.0,0.34,0.349,0.099,7.65],["#726f9b",244.1,0.28,0.522,0.132,4.63],
 ["#555b6d",225.0,0.22,0.380,0.087,6.66],["#836775",330.0,0.21,0.459,0.085,4.97]];
for(const [c,h,s,l,de,ct] of rows){
  const rh=hueDeg(c), rs=chroma(c), rl=Lof(c);
  let sd=99; for(const[s2,v2] of Object.entries(STATUS)){const d=dE(c,v2); if(d<sd)sd=d;}
  const rct=ratio(c,"#fffdfa");
  const okH=Math.abs(rh-h)<=1.2, okS=Math.abs(rs-s)<=0.012, okL=Math.abs(rl-l)<=0.008, okD=Math.abs(sd-de)<=0.006, okC=Math.abs(rct-ct)<=0.02;
  console.log(`  ${c} H=${rh.toFixed(1)}(声称${h}) ${okH?"✅":"❌"} C=${rs.toFixed(3)}(${s}) ${okS?"✅":"❌"} L=${rl.toFixed(3)}(${l}) ${okL?"✅":"❌"} ΔE状态=${sd.toFixed(3)}(${de}) ${okD?"✅":"❌"} 对比=${rct.toFixed(2)}(${ct}) ${okC?"✅":"❌"}`);
}

console.log("\n=== ④ 我上轮的 10 类语义序列（ΔE76 口径）在 OKLab 口径下的表现 ===");
const SEM=["#eb5b57","#008b8d","#a16eb4","#a13765","#455889","#cb7543","#8b8d44","#007ba1","#b6787f","#83788e"];
const SEMN=["餐饮","交通","日用","购物","居住","娱乐","医疗","学习","人情","工资"];
let mp=99,ms=99;
for(let i=0;i<SEM.length;i++)for(let j=i+1;j<SEM.length;j++){const d=dE(SEM[i],SEM[j]);if(d<mp)mp=d;}
for(const c of SEM)for(const[s2,v2] of Object.entries(STATUS)){const d=dE(c,v2);if(d<ms){ms=d;console.log(`  与 ${s2} 最近 = ${c} ΔE=${d.toFixed(4)}`);}}
console.log(`  最小两两 ΔE = ${mp.toFixed(4)}  与状态色最小 ΔE = ${ms.toFixed(4)}`);
for(let i=0;i<SEM.length;i++)console.log(`  ${SEMN[i]} ${SEM[i]} H=${hueDeg(SEM[i]).toFixed(0)}° C=${chroma(SEM[i]).toFixed(3)} L=${Lof(SEM[i]).toFixed(3)} onSurface=${ratio(SEM[i],"#fffdfa").toFixed(2)}`);
