/* ⚠️ 归档快照（2026-11-01 迁自 docs/requirements/optimize/_tools/）：仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效，勿直接运行，勿当现行闸门。 */
/* A7 判红实算 —— 与 tools/minicheck.js 的 parseTokenBlock / tokenAllowedColors 完全同口径 */
const fs=require("fs"), path=require("path");
const ROOT="/Users/LXH/claude/CC Helper";
function stripComments(s){ return s.replace(/\/\*[\s\S]*?\*\//g,""); }
function read(p){ return fs.readFileSync(path.join(ROOT,p),"utf8"); }
function walk(dir, out){ for(const e of fs.readdirSync(dir,{withFileTypes:true})){ const p=path.join(dir,e.name);
  if(e.isDirectory()) walk(p,out); else if(e.name.endsWith(".wxss")) out.push(p); } return out; }

function parseTokenBlock(wxss){
  const s=stripComments(wxss); const i=s.indexOf("page{"); if(i<0)return null;
  let depth=0,j=i+"page{".length-1;
  for(;j<s.length;j++){ if(s[j]==="{")depth++; else if(s[j]==="}"){depth--; if(!depth)break;} }
  const block=s.slice(i,j+1); const map={};
  const re=/(--[\w-]+)\s*:\s*([^;]+);/g; let m;
  while((m=re.exec(block))){ const raw=m[2].trim();
    const hex=/^#([0-9A-Fa-f]{3,8})$/.exec(raw);
    const fns=raw.match(/\b(rgba?|hsla?)\([^)]*\)/gi)||[];
    map[m[1]]={raw, hex:hex?hex[0].toUpperCase():null, fns:fns.map(x=>x.toUpperCase())};
  }
  return map;
}
const tokens=parseTokenBlock(read("miniprogram/app.wxss"));
const hexes=new Set(), fns=new Set();
for(const t of Object.values(tokens)){ if(t.hex)hexes.add(t.hex); for(const f of t.fns)fns.add(f); }
console.log("令牌总数 =",Object.keys(tokens).length);
console.log("合法 hex =",hexes.size,"  合法 fn =",fns.size);
console.log("含 #FFFFFF ?", hexes.has("#FFFFFF"));

const files=walk(path.join(ROOT,"miniprogram"),[]);
let bad=[], badNoWhite=[];
for(const f of files){
  if(f.endsWith("app.wxss"))continue;
  const src=stripComments(fs.readFileSync(f,"utf8"));
  const rel=f.replace(ROOT+"/","");
  const hexRe=/#(?:[0-9A-Fa-f]{8}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})\b/g; let m;
  while((m=hexRe.exec(src))){
    const raw=m[0];
    const norm=raw.length===4?"#"+raw[1]+raw[1]+raw[2]+raw[2]+raw[3]+raw[3]:raw.toUpperCase();
    if(hexes.has(norm))continue;
    bad.push([rel,raw]);
    if(norm!=="#FFFFFF")badNoWhite.push([rel,raw]);
  }
  const fnRe=/\b(?:rgba?|hsla?)\([^)]*\)/gi;
  while((m=fnRe.exec(src))){
    if(fns.has(m[0].toUpperCase()))continue;
    bad.push([rel,m[0]]); badNoWhite.push([rel,m[0]]);
  }
}
console.log("\n=== A7 当前（--chart-text:#FFFFFF 在令牌表里）===");
console.log("  判红总数 =",bad.length);
console.log("=== A7 反事实（若 --chart-text 改回 #cdc2b4）===");
console.log("  判红总数 =",badNoWhite.length,"  ← 差值 =",badNoWhite.length-bad.length);
const whiteHits=bad.filter(b=>b[1].toUpperCase()==="#FFFFFF");
console.log("\n  因 #FFFFFF 不在令牌表而额外判红的处数 =",whiteHits.length);
for(const [f,v] of whiteHits) console.log("    ",v,f);

// 按文件聚合 badNoWhite（真正要改的）
console.log("\n=== 真正要改的裸色值 按文件聚合（前 20）===");
const byFile={};
for(const [f,v] of badNoWhite){ (byFile[f]=byFile[f]||[]).push(v); }
const rows=Object.entries(byFile).map(([f,vs])=>[f,vs.length]).sort((a,b)=>b[1]-a[1]);
console.log("  涉及文件数 =",rows.length,"  总处数 =",badNoWhite.length);
for(const [f,n] of rows.slice(0,20)) console.log(`    ${String(n).padStart(4)}  ${f}`);
