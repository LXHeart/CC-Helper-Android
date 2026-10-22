// 一次性排查：剥掉 CSS 注释后，DoD 39 全集扫描还剩多少盲区
const fs = require('fs');
const raw = fs.readFileSync(__dirname + '/../prototype/index.html', 'utf8');
const css = raw.replace(/\/\*[\s\S]*?\*\//g, '');
const rules = (css.match(/[^{}]+\{[^{}]*\}/g) || [])
  .filter(r => /cursor\s*:\s*pointer/.test(r))
  .map(r => ({ sel: r.split("{")[0].trim(), body: r.split("{")[1] || "" }));
console.log('剥注释后 cursor:pointer CSS 规则 = ' + rules.length);
const blind = rules.filter(r => !/^[.#][A-Za-z][\w\-. ]*$/.test(r.sel.split(/\s*,\s*/)[0]));
console.log('仍不可分类 = ' + blind.length);
blind.forEach(r => console.log('  ' + JSON.stringify(r.sel)));
console.log('\n各规则的第一个选择器：');
rules.forEach(r => console.log('  ' + JSON.stringify(r.sel.split(/\s*,\s*/)[0])));
console.log('\n.kv 规则（含 min-height?）:');
const kv = css.match(/\.kv\{[^}]*\}/);
console.log('  ' + (kv ? kv[0] : '（未找到）'));
console.log('\n内联 cursor:pointer 出现次数 = ' + (raw.match(/style="[^"]*cursor\s*:\s*pointer/g) || []).length);
