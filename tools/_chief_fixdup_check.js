// 一次性排查脚本：抽 <script> 语法检查 + 重复行块检测
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..');
const html = fs.readFileSync(path.join(ROOT, 'prototype/index.html'), 'utf8');

const m = html.match(/<script>([\s\S]*?)<\/script>/);
if (!m) { console.log('NO SCRIPT'); process.exit(1); }
const js = m[1];
fs.writeFileSync('/tmp/_proto_extract.js', js);
try {
  new Function(js);
  console.log('SYNTAX OK  (script chars=' + js.length + ')');
} catch (e) {
  console.log('SYNTAX FAIL: ' + e.message);
}

// 重复块检测：找连续重复 3 行以上的块
const lines = js.split('\n');
let dupCount = 0;
for (let i = 0; i < lines.length - 3; i++) {
  const blk = lines.slice(i, i + 3).join('\n').trim();
  if (!blk || blk.length < 30) continue;
  let cnt = 0;
  for (let j = 0; j < lines.length - 3; j++) {
    if (lines.slice(j, j + 3).join('\n').trim() === blk) cnt++;
  }
  if (cnt > 1) {
    console.log('DUP3 at line ' + (i + 1) + ' x' + cnt + ': ' + blk.split('\n')[0].slice(0, 80));
    dupCount++;
    i += 3;
  }
}
console.log('DUP3 total=' + dupCount);

// 关键标识计数
for (const key of ['let EVER_ADDED', 'let prefs = {}', 'everAdded:', 'let DB = null']) {
  const c = (js.match(new RegExp(key.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'g')) || []).length;
  console.log('COUNT "' + key + '" = ' + c);
}
