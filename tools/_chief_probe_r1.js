// 一次性排查：dod_coverage R1 恒真误报 —— 打印触发匹配的原文片段
const fs = require('fs');
const path = require('path');
const SC = path.join(__dirname, 'selfcheck.js');
const sc = fs.readFileSync(SC, 'utf8');

function maskLiterals(src){
  const out = src.split("");
  let i = 0, prev = "";
  const REGEX_PREV = "(,=:[!&|?{};+-*%~^<>";
  const isRegexStart = (p) => p === "" || REGEX_PREV.indexOf(p) >= 0;
  while (i < src.length){
    const c = src[i];
    if (c === '"' || c === "'" || c === "`"){
      const q = c; let j = i + 1;
      while (j < src.length){
        if (src[j] === "\\"){ j += 2; continue; }
        if (src[j] === q) break;
        j++;
      }
      for (let k = i; k <= Math.min(j, src.length - 1); k++) if (out[k] !== "\n") out[k] = " ";
      i = j + 1; prev = "x"; continue;
    }
    if (c === "/" && isRegexStart(prev)){
      let j = i + 1, inClass = false, ok = false;
      while (j < src.length){
        const d = src[j];
        if (d === "\\"){ j += 2; continue; }
        if (d === "\n") break;
        if (d === "[") inClass = true;
        else if (d === "]") inClass = false;
        else if (d === "/" && !inClass){ ok = true; break; }
        j++;
      }
      if (ok){
        for (let k = i; k <= j; k++) if (out[k] !== "\n") out[k] = " ";
        i = j + 1; prev = "x"; continue;
      }
    }
    if (!/\s/.test(c)) prev = c;
    i++;
  }
  return out.join("");
}
const maskedSc = maskLiterals(sc);
const re = /check\(([\s\S]{0,300}?),\s*(?:\(\s*\)\s*=>\s*\{|function\s*\(\)\s*\{)/g;
let m;
const RE_TAUT = /assert\s*\(\s*\(?\s*(?:true|1)\s*\)?\b/;
while ((m = re.exec(sc))){
  const start = m.index + m[0].length;
  let depth = 1, i = start;
  while (i < maskedSc.length && depth > 0){
    const c = maskedSc[i];
    if (c === "{") depth++;
    else if (c === "}") depth--;
    i++;
  }
  const body = sc.slice(start, i), maskedBody = maskedSc.slice(start, i);
  const lit = m[1].match(/"((?:[^"\\]|\\.)*)"/);
  const name = lit ? lit[1] : m[1].trim();
  if (!RE_TAUT.test(maskedBody)) continue;
  console.log("=== 命中：" + name);
  const mm = maskedBody.match(RE_TAUT);
  const idx = maskedBody.indexOf(mm[0]);
  console.log("  maskedBody 中匹配位置 " + idx + "，片段：");
  console.log("  masked: " + JSON.stringify(maskedBody.slice(Math.max(0,idx-90), idx+50)));
  console.log("  raw   : " + JSON.stringify(body.slice(Math.max(0,idx-90), idx+50)));
}
