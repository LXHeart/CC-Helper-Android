// 一次性排查：枚举原型里所有 cursor:pointer 规则，找出被 DoD 39 判据丢弃的选择器
const fs = require('fs');
const src = fs.readFileSync(__dirname + '/../prototype/index.html', 'utf8');
const rules = (src.match(/[^{}]+\{[^{}]*\}/g) || [])
  .filter(r => /cursor\s*:\s*pointer/.test(r))
  .map(r => ({ raw: r, sel: r.split("{")[0].trim(), body: r.split("{")[1] || "" }));
console.log('cursor:pointer 规则总数 = ' + rules.length);
const kept = [], blind = [];
for (const r of rules) {
  const first = r.sel.split(/\s*,\s*/)[0];
  if (/^[.#][A-Za-z][\w\-. ]*$/.test(first)) kept.push(r);
  else blind.push(r);
}
console.log('被现有判据检查 = ' + kept.length + '；被丢弃（盲区）= ' + blind.length);
console.log('\n--- 盲区明细 ---');
blind.forEach(r => {
  const h = (r.body.match(/(?:^|[;{\s])(?:min-height|height)\s*:\s*(\d+(?:\.\d+)?)px/g) || []);
  console.log('  sel=' + JSON.stringify(r.sel) + '  高度声明=' + (h.join('|') || '（无）'));
});
console.log('\n--- 全部规则的选择器一览 ---');
rules.forEach(r => console.log('  ' + JSON.stringify(r.sel.split(/\s*,\s*/)[0])));
