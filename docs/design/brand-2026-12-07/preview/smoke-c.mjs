// 方向 C 原型冒烟检查：没有浏览器时，用 Node 把 index.html 的真实内联脚本与四个镜头脚本跑一遍，
// 确认每个镜头在浅 / 深两套主题下都能构建（不抛错、id 不重复）。
// 用法：node smoke-c.mjs
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const dir = dirname(fileURLToPath(import.meta.url));

function makeNode(tag) {
  return {
    tag: tag,
    className: '',
    textContent: '',
    innerHTML: '',
    style: {},
    attrs: {},
    children: [],
    classList: { contains() { return false; } },
    addEventListener() {},
    setAttribute(k, v) { this.attrs[k] = String(v); },
    getAttribute(k) { return Object.prototype.hasOwnProperty.call(this.attrs, k) ? this.attrs[k] : null; },
    appendChild(child) { this.children.push(child); return child; },
    querySelectorAll(sel) {
      const want = sel.replace(/^\./, '');
      const out = [];
      const walk = (n) => {
        for (const c of n.children) {
          if (c && typeof c.className === 'string' && c.className.split(/\s+/).indexOf(want) >= 0) out.push(c);
          if (c && c.children) walk(c);
        }
      };
      walk(this);
      return out;
    }
  };
}

const document = {
  createElement: (tag) => makeNode(tag),
  createTextNode: (t) => ({ tag: '#text', text: String(t), children: [] }),
  addEventListener() {},
  getElementById() { return null; },
  body: makeNode('body')
};

const ctx = { document: document, location: { hash: '' }, console: console };
ctx.window = ctx;
ctx.window.addEventListener = () => {};
vm.createContext(ctx);

const html = readFileSync(join(dir, 'index.html'), 'utf8');
const inline = html.match(/<script>([\s\S]*?)<\/script>/);
if (!inline) {
  console.error('找不到 index.html 的内联脚本');
  process.exit(1);
}
vm.runInContext(inline[1], ctx, { filename: 'index.html#inline' });

const FILES = ['shots-chat.js', 'shots-data.js', 'shots-settings.js', 'shots-compare.js', 'shots-widgets.js'];
for (const f of FILES) {
  vm.runInContext(readFileSync(join(dir, f), 'utf8'), ctx, { filename: f });
}

const shots = ctx.SHOTS;
const ids = shots.map((s) => s.id);
const dup = ids.filter((id, i) => ids.indexOf(id) !== i);
let fail = 0;
for (const s of shots) {
  for (const theme of ['light', 'dark']) {
    try {
      ctx.frameFor(s, theme);
    } catch (e) {
      fail++;
      console.log('FAIL ' + s.id + '-' + theme + '  ' + (e && e.message ? e.message : e));
    }
  }
}
console.log('镜头数 ' + shots.length + '（每个镜头浅 / 深各构建一次）');
if (dup.length) {
  console.log('重复 id：' + dup.join(', '));
  fail++;
}
console.log(fail ? '有 ' + fail + ' 项失败' : '全部构建通过');
process.exit(fail ? 1 : 0);
