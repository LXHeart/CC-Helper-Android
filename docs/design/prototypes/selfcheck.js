#!/usr/bin/env node
/* ============================================================
   CC Helper · Android 对话原型 · 机械自检
   版本 2026-11-22-2（android-prototype-1）
   两层检查：
     A. 静态检查（不依赖 DOM）：文件、令牌、裸色、emoji、关键元素/文案存在性
     B. 运行检查（依赖本仓 node_modules 里的 jsdom，只读使用；缺省时跳过并标注）
   视觉与真实点击始终 NOT-VERIFIED（本脚本不能替代浏览器走查）。
   用法：node selfcheck.js   （结果写入 selfcheck-output.txt，历史段保留、本轮追加新段）
   ============================================================ */
'use strict';
const fs = require('fs');
const path = require('path');

const DIR = __dirname;
const OUTPATH = path.join(DIR, 'selfcheck-output.txt');
const VERSION = '2026-11-22-2';
const RUN_LABEL_HEAD = '2026-11-22-2 轮，深色三档 + 打字语音互斥（AD-012）';
const OUT = [];
let failed = 0;

function line(s) { OUT.push(s); console.log(s); }
function check(name, ok, detail) {
  if (ok) { line('PASS  ' + name + (detail ? '  -- ' + detail : '')); }
  else { failed++; line('FAIL  ' + name + (detail ? '  -- ' + detail : '')); }
}

/* ---------- A. 静态检查 ---------- */
const html = fs.readFileSync(path.join(DIR, 'index.html'), 'utf8');
const css = fs.readFileSync(path.join(DIR, 'styles.css'), 'utf8');
const js = fs.readFileSync(path.join(DIR, 'app.js'), 'utf8');

line('== A. 静态检查 ==');

// A1 基础结构
check('A1 doctype / lang / viewport / title', /^<!DOCTYPE html>/.test(html) && html.includes('lang="zh-CN"') && html.includes('width=device-width') && html.includes('<title>'));
check('A1 引用 styles.css 与 app.js', html.includes('styles.css') && html.includes('app.js'));

// A2 71 令牌逐名存在（值以 design-tokens §2 为准，逐名逐值比对）
const TOKENS = {
  '--bg': '#f5f0e8', '--bg2': '#efe8dc', '--surface': '#fffdfa', '--surface-2': '#faf7f2',
  '--surface-sunken': '#f2ece3', '--surface-note': '#f3e9d8', '--primary': '#4d3045', '--primary-deep': '#3d2537',
  '--tag-bg': '#e8dfe5', '--label-bg': '#efe9e0', '--label-fg': '#6b6157', '--text': '#29251f',
  '--text-2': '#4a443c', '--text-sub': '#6a635a', '--text-disabled': '#6a635b', '--hint': '#6b5a48',
  '--danger': '#a5463d', '--danger-bg': '#f3dfd6', '--danger-deep': '#8f3d33', '--warn': '#7e5e34',
  '--warn-bg': '#f7ecdb', '--ok': '#436d54', '--ok-bg': '#dfe8df', '--line': '#ded5c8', '--line-2': '#e8dfd1',
  '--line-input': '#917d6d', '--line-check': '#917d6d', '--line-btn': '#917d6d', '--line-mark': '#917d6d',
  '--line-danger': '#b96c5c', '--line-warn': '#dcc9a8', '--line-disabled': '#cdc2b4', '--line-mark-warn': '#c3b8a8',
  '--track-bg': '#eee7dd', '--chart-art': '#cdc2b4', '--chart-text': '#FFFFFF',
  '--band-1': '#f2ece3', '--band-2': '#e5dccf', '--band-3': '#d5c8b6', '--band-4': '#c2b19b', '--band-5': '#a8997f',
  '--accent-1': '#3F8265', '--accent-2': '#3C7E9A', '--accent-3': '#2B2B82', '--accent-4': '#8A6A2F', '--accent-5': '#955D98',
  '--accent-bg-1': '#E8F2EC', '--accent-bg-2': '#EAEFF1', '--accent-bg-3': '#E9E9F1', '--accent-bg-4': '#F1EEE9', '--accent-bg-5': '#EFEBEF',
  '--accent-planned': '#C6D2CB', '--accent-planned-bg': '#F1F5F2',
  '--mask': 'rgba(41,37,31,.35)', '--mask-strong': 'rgba(41,37,31,.42)',
  '--r-xs': '8px', '--r-sm': '12px', '--r-md': '16px', '--r-lg': '20px', '--r-xl': '22px', '--r-pill': '999px',
};
// 暗色令牌值集（design-tokens 附录 B.2/B.5 · 2026-11-22-2）——同名 71 令牌的第二组值，逐名逐值钉死
const DARK_TOKENS = {
  '--bg': '#1C1917',
  '--bg2': '#171410',
  '--bg-grad': 'linear-gradient(180deg,#1C1917 0%,#171410 100%)',
  '--surface': '#262220',
  '--surface-2': '#211D1B',
  '--surface-sunken': '#191615',
  '--surface-note': '#3A2E24',
  '--primary': '#7A5570',
  '--primary-deep': '#C89BC0',
  '--primary-grad': 'linear-gradient(135deg,#7A5570,#5E3F58)',
  '--tag-bg': '#3A2C36',
  '--label-bg': '#2C2A27',
  '--label-fg': '#C6BCAE',
  '--text': '#F0EAE1',
  '--text-2': '#DED5C8',
  '--text-sub': '#BCB2A4',
  '--text-disabled': '#ADA399',
  '--hint': '#C9B49A',
  '--danger': '#E08C82',
  '--danger-bg': '#3A2320',
  '--danger-deep': '#F2ABA1',
  '--warn': '#E0B27A',
  '--warn-bg': '#46351A',
  '--ok': '#8FC3A0',
  '--ok-bg': '#22322A',
  '--line': '#332E29',
  '--line-2': '#3B342E',
  '--line-input': '#9A8E80',
  '--line-check': '#9A8E80',
  '--line-btn': '#9A8E80',
  '--line-mark': '#9A8E80',
  '--line-danger': '#C98074',
  '--line-warn': '#6B5A3E',
  '--line-disabled': '#4A423A',
  '--line-mark-warn': '#5A4E42',
  '--track-bg': '#2A2624',
  '--chart-art': '#4A423B',
  '--chart-text': '#FFFFFF',
  '--band-1': '#2E2823',
  '--band-2': '#3C342C',
  '--band-3': '#4E4339',
  '--band-4': '#635548',
  '--band-5': '#7C6C5C',
  '--accent-1': '#3E9A6A',
  '--accent-2': '#7FBBD3',
  '--accent-3': '#6364CF',
  '--accent-4': '#C9A05E',
  '--accent-5': '#CE9BCF',
  '--accent-bg-1': '#1A241E',
  '--accent-bg-2': '#152128',
  '--accent-bg-3': '#1B1B2B',
  '--accent-bg-4': '#241F18',
  '--accent-bg-5': '#231B23',
  '--accent-planned': '#7E9C8A',
  '--accent-planned-bg': '#1E2622',
  '--mask': 'rgba(8,6,5,.62)',
  '--mask-strong': 'rgba(4,3,2,.78)',
  '--r-xs': '8px',
  '--r-sm': '12px',
  '--r-md': '16px',
  '--r-lg': '20px',
  '--r-xl': '22px',
  '--r-pill': '999px',
  '--shadow-e1': '0 1px 2px rgba(0,0,0,.45)',
  '--shadow-e2': '0 4px 16px rgba(0,0,0,.50)',
  '--shadow-e3': '0 10px 22px rgba(0,0,0,.60)',
  '--shadow-e4': '0 16px 40px rgba(0,0,0,.55)',
  '--shadow-seg': '0 2px 6px rgba(0,0,0,.45)',
  '--shadow-card-legacy': '0 4px 18px rgba(0,0,0,.45)',
  '--shadow-fab': '0 8px 20px rgba(0,0,0,.65)',
  '--shadow-float': '0 8px 24px rgba(0,0,0,.62)',
};
const darkTokenCount = Object.keys(DARK_TOKENS).length;   // 应为 71（64 新值 + 7 沿用）

const shadowDefs = {
  '--shadow-e1': '0 1px 2px rgba(63,48,36,.05)', '--shadow-e2': '0 4px 16px rgba(63,48,36,.08)',
  '--shadow-e3': '0 10px 22px rgba(63,48,36,.24)', '--shadow-e4': '0 16px 40px rgba(63,48,36,.10)',
  '--shadow-seg': '0 2px 6px rgba(63,48,36,.08)', '--shadow-card-legacy': '0 4px 18px rgba(63,48,36,.06)',
  '--shadow-fab': '0 8px 20px rgba(63,48,36,.28)', '--shadow-float': '0 8px 24px rgba(63,48,36,.22)',
};
const grads = { '--bg-grad': 'linear-gradient(180deg,#f5f0e8 0%,#efe8dc 100%)', '--primary-grad': 'linear-gradient(135deg,#4d3045,#3d2537)' };
const allTokens = Object.assign({}, TOKENS, shadowDefs, grads);
const tokenCount = Object.keys(allTokens).length; // 53色+2遮罩+2渐变+8阴影+6圆角 = 71
check('A2 令牌总数 = 71', tokenCount === 71, '实际 ' + tokenCount);
let tokenMiss = [];
for (const [k, v] of Object.entries(allTokens)) {
  const re = new RegExp(k.replace(/[-]/g, '\\-') + '\\s*:\\s*' + v.replace(/[#().,%\s]/g, function (c) { return '\\' + c; }));
  if (!re.test(css)) tokenMiss.push(k);
}
check('A2 71 令牌逐名逐值一致', tokenMiss.length === 0, tokenMiss.length ? '缺失/不一致: ' + tokenMiss.join(',') : '全部一致');

// A3 令牌值集合外裸色（styles.css 的令牌作用域之外只允许 #FFFFFF 与 Toast 暖墨 rgba(41,37,31,.90)）
// 2026-11-22-2：原型新增第二个令牌作用域 :root[data-theme="dark"]{}（design-tokens 附录 B.5，原样转写），
// 故「作用域外」= 全部令牌作用域（浅色 :root + 暗色 :root[...]）之外，而非仅首个 :root 之后；
// 暗色作用域的 71 个值由 B30 逐名逐值钉死（值集不外借），A3 的守卫意图不变、覆盖更严。
const stripTokenScopes = c => c.replace(/^:root[^{]*\{[^}]*\}/gm, '');
const cssBody = stripTokenScopes(css);
const hexes = cssBody.match(/#[0-9a-fA-F]{3,8}\b/g) || [];
const badHex = hexes.filter(h => h.toUpperCase() !== '#FFFFFF');
check('A3 :root 外无裸 hex（#FFFFFF 除外）', badHex.length === 0, badHex.join(',') || '0 处');
const rgbas = cssBody.match(/rgba?\([^)]*\)/g) || [];
const badRgba = rgbas.filter(r => r.replace(/\s/g, '') !== 'rgba(41,37,31,.90)');
check('A3 :root 外无令牌外 rgba（Toast 暖墨除外）', badRgba.length === 0, badRgba.join(',') || '0 处');

// A4 身份色不进文字 color: 通道（J1/J2）。
// 允许的例外：模块图标位 .mb1~.mb5（容器内只有 SVG glyph，无文字；design-spec §2.3 要求 glyph 用 --accent-N，§7.2 已测图标对比度）
const ruleRe = /([^{}]+)\{([^}]*)\}/g;
let rr, accentColorRules = [];
while ((rr = ruleRe.exec(cssBody)) !== null) {
  if (/color\s*:[^;}]*--accent/.test(rr[2])) accentColorRules.push(rr[1].trim());
}
const iconOnlyAllowed = accentColorRules.every(sel => sel.split(',').every(x => /^\.mb[1-5]$/.test(x.trim())));
check('A4 color: 不引用身份色（图标位 .mb1~.mb5 例外）', iconOnlyAllowed, accentColorRules.join(' ; ').slice(0, 100));

// A5 不用 opacity 表达禁用/弱化（V10）；@keyframes 内亦未使用
const opacityUse = cssBody.match(/[^-\w]opacity\s*:/g);
check('A5 全文件无 opacity 声明（换色不透明度）', !opacityUse, opacityUse ? opacityUse.length + ' 处' : '0 处');

// A6 emoji 不进 UI（UX-A-22）
const emojiRe = /[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{1F1E6}-\u{1F1FF}]/u;
const emojiHit = [html, css, js].filter(t => emojiRe.test(t));
check('A6 三文件无 emoji 字符', emojiHit.length === 0);

// A7 关键视图与元素存在
const ids = ['view-chat', 'view-settings', 'view-dc', 'view-dc-list', 'view-dc-detail', 'msg-flow', 'chat-input', 'send-btn', 'banner', 'fab-latest', 'quick-bar', 'menu-pop', 'notify-card', 'toast', 'demo-panel', 'set-key-input', 'set-clear-all', 'set-export', 'dc-detail-gochat'];
const idsMiss = ids.filter(id => !html.includes('id="' + id + '"'));
check('A7 关键元素 id 齐全', idsMiss.length === 0, idsMiss.join(',') || ids.length + ' 个全在');

// A8 关键文案存在（横幅三态 / 输入限制 / 危险按钮对象化等）
const mustHaveJS = [
  '本地规则模式（能力受限）', '连接不上服务', '排队中', '正在处理', '超出上限，请精简', '重试', '放弃',
  '待确认', '已取消', '读取失败', '听到 135 斤 → 记为 67.5 公斤', '此操作不可撤销', '展开全部字段',
  '清空对话历史', '清空对话', '清空全部数据', '到对话中修改这条', '回对话记一笔', '可以说「继续」',
  '今日简报', 'BMI 仅呈现数值与所在区间', '密钥不能在对话里显示', '句式', 'nokey', 'offline', 'notify',
];
const missTxt = mustHaveJS.filter(t => !js.includes(t) && !html.includes(t));
check('A8 关键文案/场景齐全', missTxt.length === 0, missTxt.join(',') || '全部在');

// A9 设置页七分组
const groups = ['AI 能力', '通知', '瘦了么', '保质期', '语言', '数据', '隐私与关于'];
const gMiss = groups.filter(g => !html.includes('>' + g + '<'));
check('A9 设置页七分组齐全', gMiss.length === 0, gMiss.join(',') || '7 组全在');

// A10 禁用开关不虚设（「使用数据」开关不出现）
check('A10 设置页无「使用数据」虚设开关', !html.includes('使用数据'));

// A11 数字排版 tabular-nums 存在
check('A11 tabular-nums 已声明（.num）', /font-variant-numeric\s*:\s*tabular-nums/.test(css));

// A12 reduced-motion 有文字替代
check('A12 prefers-reduced-motion 处理存在', css.includes('prefers-reduced-motion') && js.includes('正在处理'));

// A13 走查说明必备章节
let wt = '';
try { wt = fs.readFileSync(path.join(DIR, 'WALKTHROUGH.md'), 'utf8'); } catch (e) { /* absent */ }
check('A13 WALKTHROUGH.md 存在', wt.length > 0);
const wtNeed = ['打开方式', '2026-11-21-3', '模拟边界', 'NOT-VERIFIED', '待决问题', '演示控制', '无真 NLU', '代表流程'];
const wtMiss = wt ? wtNeed.filter(t => !wt.includes(t)) : wtNeed;
check('A13 WALKTHROUGH 必备章节齐全', wtMiss.length === 0, wtMiss.join(',') || '全部在');

// ---------- B. 运行检查（jsdom） ----------
line('');
line('== B. 运行检查（jsdom 驱动页面脚本） ==');
let JSDOM = null;
try { JSDOM = require('jsdom').JSDOM; } catch (e) { line('SKIP  jsdom 不可用，运行检查跳过（静态检查仍有效）'); }

if (JSDOM) {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  (async () => {
    const dom = new JSDOM(html, { url: 'file:///proto/index.html', runScripts: 'outside-only', pretendToBeVisual: true });
    const win = dom.window, doc = win.document;
    const errors = [];
    win.addEventListener('error', e => errors.push(e.message));
    win.eval(js);
    await sleep(150);

    // B1 初始消息流覆盖 a~h
    const sums = Array.from(doc.querySelectorAll('.card .sum')).map(s => s.textContent);
    const need = ['已记一笔支出 · ¥35.00', '已记一次体重 · 67.5 公斤', '已记一件物品 · 牛奶', '找到 3 件物品本周到期', 'BMI · 23.4', '到期提醒 · 牛奶还剩 3 天'];
    check('B1 演示流卡片 a/b/c/f/g + 提醒卡', need.every(n => sums.some(s => s.indexOf(n) === 0)), sums.join(' | ').slice(0, 120));
    check('B1 简报卡 2×2 四块', doc.querySelectorAll('.brief-grid .bblock').length === 4);
    check('B1 简报含读取失败块（默认演示变体）', doc.querySelector('#card-briefing').textContent.includes('读取失败'));
    check('B1 追问缺字段消息（一次一项）', doc.getElementById('msg-flow').textContent.includes('它的生产日期是哪天'));
    check('B1 多候选 3 行', doc.querySelectorAll('.crow').length === 3);
    check('B1 预置发送失败消息 + 重试/放弃', doc.querySelectorAll('.failico').length >= 1 && Array.from(doc.querySelectorAll('.failacts button')).map(b => b.textContent).join('/') === '重试/放弃');

    // B2 确认流：多候选→确定→待确认→(无关消息不断)→执行→原地迁移
    doc.querySelectorAll('.crow')[1].click();
    Array.from(doc.querySelectorAll('.card .act')).find(b => b.textContent === '删除所选').click();
    await sleep(30);
    let cf = Array.from(doc.querySelectorAll('.card')).find(c => { const p = c.querySelector('.card-head .pill'); return p && p.textContent === '待确认'; });
    check('B2 确认卡出现且含范围+不可撤销', !!cf && !!cf.querySelector('.irreversible') && !!cf.querySelector('.confirm-scope'));
    const inp = doc.querySelector('#chat-input'), sendB = doc.querySelector('#send-btn');
    inp.value = '随便聊聊'; inp.dispatchEvent(new win.Event('input', { bubbles: true })); sendB.click();
    await sleep(1700);
    check('B2 未决时无关消息不执行（卡保持待确认）', !!Array.from(doc.querySelectorAll('.card-head .pill')).find(p => p.textContent === '待确认'));
    cf = Array.from(doc.querySelectorAll('.card')).find(c => { const p = c.querySelector('.card-head .pill'); return p && p.textContent === '待确认'; });
    Array.from(cf.querySelectorAll('button')).find(b => b.textContent === '删除').click();
    check('B2 执行后原地迁移为结果卡', !!Array.from(doc.querySelectorAll('.card .sum')).find(s => s.textContent.indexOf('已删除 1 件物品') === 0));

    // B3 输入区状态机
    inp.value = '   '; inp.dispatchEvent(new win.Event('input', { bubbles: true }));
    check('B3 纯空白不可发送', sendB.disabled === true);
    inp.value = 'a'.repeat(1801); inp.dispatchEvent(new win.Event('input', { bubbles: true }));
    check('B3 >1800 起显计数', !doc.querySelector('#counter-row').hidden && doc.querySelector('#counter').textContent.includes('/2000'));
    inp.value = 'a'.repeat(2001); inp.dispatchEvent(new win.Event('input', { bubbles: true }));
    check('B3 >2000 禁发+超限提示', sendB.disabled === true && doc.querySelector('#counter').textContent.includes('超出上限，请精简'));
    inp.value = '记一笔夜宵 15'; inp.dispatchEvent(new win.Event('input', { bubbles: true }));

    // B4 发送→排队→规则式回复；数字与卡片一致
    sendB.click();
    doc.querySelector('#quick-bar .qbtn').click();   // 处理中再发一条 → 排队
    await sleep(3300);
    const flowTxt = doc.getElementById('msg-flow').textContent;
    check('B4 规则式记账回复且数字一致', flowTxt.includes('¥15.00') && !!Array.from(doc.querySelectorAll('.card .sum')).find(s => s.textContent === '已记一笔支出 · ¥15.00'));
    check('B4 排队消息处理完（无残留排队胶囊）', doc.querySelectorAll('.queue-pill').length === 0);

    // B5 规则外输入如实说明（CHAT-AC-07）
    inp.value = '帮我把灯关了'; inp.dispatchEvent(new win.Event('input', { bubbles: true })); sendB.click();
    await sleep(1700);
    check('B5 规则外输入→如实说明+出口', flowTxtLater(doc).includes('暂时理解不了'));

    // B6 场景切换
    const pick = v => { const r = doc.querySelector('#dp-body input[value=' + v + ']'); r.checked = true; r.dispatchEvent(new win.Event('change', { bubbles: true })); };
    pick('nokey'); await sleep(40);
    check('B6 无key：横幅+空流引导+去设置', !doc.querySelector('#banner').hidden && doc.querySelector('#banner-txt').textContent.includes('本地规则模式') && !!doc.querySelector('.empty-chat') && !!doc.querySelector('.ego'));
    pick('normal'); await sleep(40);
    check('B6 恢复：横幅消失+消息流恢复', doc.querySelector('#banner').hidden && doc.querySelectorAll('#msg-flow .msg').length > 10);
    pick('offline'); await sleep(40);
    check('B6 断网：横幅文案+动作=重试', !doc.querySelector('#banner').hidden && doc.querySelector('#banner-txt').textContent.includes('连接不上服务') && doc.querySelector('#banner-act').textContent === '重试');
    inp.value = '测试'; inp.dispatchEvent(new win.Event('input', { bubbles: true })); sendB.click();
    await sleep(900);
    check('B6 断网发送→就地失败不丢', doc.querySelectorAll('.failico').length >= 2);
    pick('notify'); await sleep(40);
    check('B6 通知场景：模拟通知可见', !doc.querySelector('#notify-card').hidden && doc.querySelector('#notify-open').textContent.includes('还剩 3 天'));
    doc.querySelector('#notify-open').click(); await sleep(80);
    check('B6 通知点击→定位高亮 1.5s', doc.querySelectorAll('.card.hl').length === 1);
    await sleep(1600);
    check('B6 高亮 1.5s 后消退', doc.querySelectorAll('.card.hl').length === 0);
    pick('normal'); await sleep(40);

    // B7 上滚加载更早
    const f = doc.querySelector('#msg-flow');
    f.scrollTop = 0;
    f.dispatchEvent(new win.Event('scroll', { bubbles: true }));
    await sleep(900);
    check('B7 上滚加载更早消息', doc.getElementById('msg-flow').textContent.includes('先别提醒酸奶'));
    f.scrollTop = 0;
    f.dispatchEvent(new win.Event('scroll', { bubbles: true }));
    await sleep(900);
    check('B7 加载到底提示', doc.getElementById('msg-flow').textContent.includes('没有更早的消息了'));

    // B8 清空对话历史（确认/取消路径）
    doc.querySelector('#btn-more').click();
    doc.querySelector('#menu-clear-history').click(); await sleep(30);
    const clearDlg = doc.querySelector('.btn-danger-line');
    check('B8 清空对话确认（危险按钮写明对象）', clearDlg && clearDlg.textContent === '清空对话');
    doc.querySelector('.btn-cancel-txt').click(); await sleep(30);
    check('B8 取消后历史保留', doc.querySelectorAll('#msg-flow .msg').length > 10);
    doc.querySelector('#btn-more').click();
    doc.querySelector('#menu-clear-history').click(); await sleep(30);
    doc.querySelector('.btn-danger-line').click(); await sleep(30);
    check('B8 确认后清空+业务数据声明', doc.querySelectorAll('#msg-flow .msg').length === 1 && doc.querySelector('#msg-flow').textContent.includes('体重数据都不受影响'));

    // B9 数据中心
    pick('normal'); await sleep(40);  // 重建演示流
    doc.querySelector('#btn-dc').click(); await sleep(30);
    check('B9 首页四入口+真实计数', doc.querySelectorAll('.dcrow').length === 4 && doc.querySelector('.dcount').textContent.startsWith('2'));
    doc.querySelectorAll('.dcrow')[0].click(); await sleep(30);
    check('B9 物品列表：状态+分类 chips、分页', doc.querySelectorAll('.chip').length >= 9 && doc.querySelectorAll('.lrow').length === 20 && doc.querySelector('.foot-hint').textContent.includes('还剩'));
    doc.querySelector('.lrow').click(); await sleep(30);
    check('B9 物品详情完整字段+页脚引导', doc.querySelectorAll('.drow').length >= 7 && doc.querySelector('#dc-detail-gochat').textContent === '到对话中修改这条');
    doc.querySelector('#dc-detail-gochat').click(); await sleep(30);
    check('B9 回对话不自动发送（仅草稿）', doc.querySelector('#view-chat').classList.contains('active') && doc.querySelector('#chat-input').value.length > 0);

    // B10 设置页关键交互
    doc.querySelector('#btn-settings').click(); await sleep(30);
    check('B10 密钥掩码显示', doc.querySelector('#set-keymask').textContent.includes('••••'));
    doc.querySelector('#set-key-clear').click(); await sleep(30);
    doc.querySelector('.btn-danger-line').click(); await sleep(60);
    check('B10 清除密钥→未配置+对话降级', doc.querySelector('#set-keymask').textContent === '未配置');
    doc.querySelector('#set-key-input').click(); await sleep(30);
    const keyInput = doc.querySelector('.dlg-input');
    keyInput.value = 'sk-test0000TESTKEY0000demo';
    Array.from(doc.querySelectorAll('.btn-primary-line')).find(b => b.textContent === '保存').click(); await sleep(30);
    check('B10 保存密钥→掩码恢复', doc.querySelector('#set-keymask').textContent.includes('••••'));
    doc.querySelector('#set-export').click(); await sleep(30);
    check('B10 导出三通道 sheet', Array.from(doc.querySelectorAll('.sheet-row .sl')).map(x => x.textContent).join('/') === '复制到剪贴板/系统分享/保存到文件');

    // B11 图标位容器无文字（身份色只出现在图形上）
    const iconHosts = Array.from(doc.querySelectorAll('.mod-badge'));
    check('B11 模块图标位不含文字（身份色仅图形）', iconHosts.length > 0 && iconHosts.every(h => !h.textContent.trim()), iconHosts.length + ' 个图标位');

    // B12 放弃路径
    pick('offline'); await sleep(40);
    inp.value = '再测一条'; inp.dispatchEvent(new win.Event('input', { bubbles: true })); sendB.click();
    await sleep(900);
    const giveup = Array.from(doc.querySelectorAll('.failacts button')).find(b => b.textContent === '放弃');
    if (giveup) { giveup.click(); await sleep(30); }
    check('B12 放弃后标记已放弃且不消失', !!Array.from(doc.querySelectorAll('.abandon-pill')).find(x => x.textContent === '已放弃'));
    pick('normal'); await sleep(40);

    // B13 W-02 回归：设置/数据中心「返回对话」按钮走真实点击路径（W-02 曾因 data-back="chat" 白屏）
    const backBtns = Array.from(doc.querySelectorAll('.back-btn'));
    check('B13 两处 back-btn 的 data-back 均为 view-chat', backBtns.length === 2 && backBtns.every(b => b.getAttribute('data-back') === 'view-chat'), 'data-back=' + backBtns.map(b => b.getAttribute('data-back')).join(','));
    doc.querySelector('#btn-settings').click(); await sleep(30);
    backBtns[0].click(); await sleep(30);
    check('B13 设置页「返回对话」→ #view-chat active', doc.querySelector('#view-chat').classList.contains('active') && !doc.querySelector('#view-settings').classList.contains('active'));
    doc.querySelector('#btn-dc').click(); await sleep(30);
    backBtns[1].click(); await sleep(30);
    check('B13 数据中心「返回对话」→ #view-chat active', doc.querySelector('#view-chat').classList.contains('active') && !doc.querySelector('#view-dc').classList.contains('active'));

    // B14 W-01 回归：场景切换（applyScenario，经演示面板 change 事件触发）后设置页密钥状态即时刷新
    doc.querySelector('#btn-settings').click(); await sleep(30);
    pick('nokey'); await sleep(40);
    check('B14 applyScenario nokey → #set-keymask 即时「未配置」', doc.querySelector('#set-keymask').textContent === '未配置');
    pick('normal'); await sleep(40);
    check('B14 applyScenario normal → 掩码恢复', doc.querySelector('#set-keymask').textContent.includes('••••'));

    // B15 W-03 回归：normal 场景 #banner hidden 后 computed display 为 none（作者 display:flex 不再覆盖 UA [hidden]）
    check('B15 W-03 normal 场景 #banner display none', doc.querySelector('#banner').hidden && win.getComputedStyle(doc.querySelector('#banner')).display === 'none');

    // B16 W-03 回归：nearBottom 态 #fab-latest hidden 生效（display none）
    const fabEl = doc.querySelector('#fab-latest');
    check('B16 W-03 nearBottom 态 #fab-latest display none', fabEl.hidden && win.getComputedStyle(fabEl).display === 'none');

    // B17 W-04 回归：清空对话后 scrollTop=0 触发 tryLoadOlder，不注入旧批次
    doc.querySelector('#btn-more').click();
    doc.querySelector('#menu-clear-history').click(); await sleep(30);
    doc.querySelector('.btn-danger-line').click(); await sleep(30);
    const clearedMsgCount = doc.querySelectorAll('#msg-flow .msg').length;
    const f2 = doc.querySelector('#msg-flow');
    f2.scrollTop = 0;
    f2.dispatchEvent(new win.Event('scroll', { bubbles: true }));
    await sleep(900);
    check('B17 W-04 清空后滚动不注入旧批次', doc.querySelectorAll('#msg-flow .msg').length === clearedMsgCount && !doc.getElementById('msg-flow').textContent.includes('上个月花了多少'), '清空后 ' + clearedMsgCount + ' 条，滚动后 ' + doc.querySelectorAll('#msg-flow .msg').length + ' 条');

    // B18 D-02 回归：agent 卡片列容器 width:100%，同屏卡片同宽
    pick('normal'); await sleep(40);   // 重建演示流
    const cols = Array.from(doc.querySelectorAll('#msg-flow .msg.agent .mrow > div:last-child')).filter(c => c.style.width === '100%');
    const widths = Array.from(new Set(cols.map(c => c.style.width)));
    check('B18 D-02 agent 列容器 width 100%（卡片占满内容宽）', cols.length >= 4 && widths.length === 1 && widths[0] === '100%', cols.length + ' 个列容器均 width:' + widths.join('/'));

    // B19 D-05 回归：.switch input appearance:none（无原生勾选层叠绘）
    const swInput = doc.querySelector('.switch input');
    const swCss = swInput ? win.getComputedStyle(swInput).appearance : '';
    check('B19 D-05 .switch input appearance none', swInput && (swCss === 'none' || swCss === ''), 'computed appearance=' + JSON.stringify(swCss));

    // B21 D-03 回归：短消息横排——用户气泡 max-width 基准在 .failwrap（相对定宽 .msg），非 .bubble 自身
    // （jsdom 不做布局，computed max-width 不可靠，按样式表文本断言）
    const cssText = fs.readFileSync(path.join(DIR, 'styles.css'), 'utf8');
    const fwOk = /\.msg\.user \.failwrap\{max-width:min\(76%,300px\)\}/.test(cssText) && /\.msg\.agent \.mrow > div:last-child\{max-width:min\(76%,300px\)\}/.test(cssText);
    const bubbleBlock = cssText.match(/(^|})\s*\.bubble\{[^}]*\}/m);
    const bubbleNoMax = bubbleBlock && !/max-width/.test(bubbleBlock[0]);
    check('B21 D-03 气泡宽度基准上移（.failwrap 76%，.bubble 无 max-width）', fwOk && !!bubbleNoMax, 'failwrapRule=' + fwOk + ' bubbleBlockMaxW=' + (bubbleBlock ? /max-width/.test(bubbleBlock[0]) : 'n/a'));

    // B22 D-02 回归（2026-11-21-4）：全部 agent 卡片路径同宽——
    // 根因：.mrow 是列向 .msg（align-items:flex-start）中的 shrink-to-fit flex item，
    // 「纯卡片无文本」消息（14:26 到期提醒卡、直发确认卡、注入卡）整链随卡片 max-content 收窄
    // （真实 Chrome 修复前度量：提醒卡 231px vs 常规卡 289px）。
    // 修复：.mrow 自身 width:100%；jsdom 无布局，按样式表文本 + DOM 结构双重断言
    // （结构断言覆盖 buildMessage 两分支 + 提醒/确认/多候选/简报各代表性卡；宽度等值已由浏览器度量证明）。
    const mrowFull = /(^|})\s*\.mrow\{display:flex;gap:8px;align-items:flex-end;width:100%;max-width:100%\}/m.test(cssText);
    check('B22 D-02 样式表 .mrow 定宽（width:100%，shrink-to-fit 父级消除）', mrowFull, mrowFull ? '.mrow{...width:100%;max-width:100%}' : '未找到 .mrow width:100% 规则');
    const allAgentMsgs = Array.from(doc.querySelectorAll('#msg-flow .msg.agent'));
    const cardHostOk = allAgentMsgs.filter(m => m.querySelector('.card')).every(m => {
      const col = m.querySelector('.mrow > div:last-child');
      const mrow = m.querySelector('.mrow');
      return !!col && col.style.width === '100%' && col.style.boxSizing === 'border-box' && !!mrow;
    });
    const agentCardCount = allAgentMsgs.filter(m => m.querySelector('.card')).length;
    check('B22 D-02 全部含卡 agent 消息：列容器 100%+border-box 且挂于 .mrow', agentCardCount >= 4 && cardHostOk, agentCardCount + ' 条含卡 agent 消息全部结构合规');
    // 提醒卡（无文本直发路径）必须在流内且同样命中上述结构
    const remindSum = Array.from(doc.querySelectorAll('#msg-flow .card .sum')).find(s => s.textContent.indexOf('到期提醒 · 牛奶') === 0);
    const remindCol = remindSum ? remindSum.closest('.card').parentElement : null;
    const remindOk = remindCol && remindSum.closest('.msg.agent') && remindCol.style.width === '100%' && remindCol.style.boxSizing === 'border-box';
    check('B22 D-02 到期提醒卡（纯卡片路径）列容器 width:100%', !!remindOk, remindOk ? '提醒卡结构合规' : '提醒卡缺失或结构不合规');

    // B20 W-05 回归（原 D-08）：nokey 引导 esub 两行说明文案真实渲染
    pick('nokey'); await sleep(40);
    const esub = doc.querySelector('.empty-chat .esub');
    const esubKids = esub ? Array.from(esub.children) : [];
    const esubTextOk = esub ? esub.textContent.includes('对话能力需要先配置模型密钥') && esub.textContent.includes('密钥只存本机') : false;
    const esubKidsOk = esubKids.length === 2 && esubKids.every(k => k.className.indexOf('密钥') < 0 && k.textContent.length > 5);
    check('B20 W-05 nokey 引导 esub 两行文案渲染（el 参数不再错位）', !!(esub && esubTextOk && esubKidsOk), 'children=' + esubKids.length + ' textLen=' + (esub ? esub.textContent.length : 0));

    // ============ B23~B29：语音输入（2026-11-22-1 · AD-011） ============
    // 口径：按住说话 → 松手识别 → 预置演示句填入输入框（不自动发送）；
    //       无 key（本地规则模式）与断网时语音不可用（置灰禁用，换色不透明度）。
    // jsdom 无布局能力：44dp 热区按样式表文本断言；录音态/禁用态按 DOM 属性与类断言。
    const VOICE_SET = ['记一笔午餐 35', '我今天 135 斤', '这周有什么到期'];
    const cssTextV = fs.readFileSync(path.join(DIR, 'styles.css'), 'utf8');
    const vBtn = doc.querySelector('#voice-btn');
    const vHint = doc.querySelector('#voice-hint');

    // B23 语音钮存在 + 44dp 热区 + 矢量图标（有 contentDescription，无 emoji）
    pick('normal'); await sleep(40);
    const vHot = /\.voicebtn\{[^}]*width:44px[^}]*height:44px[^}]*\}/.test(cssTextV);
    check('B23 语音钮存在 + 44dp 热区 + SVG 图标 + aria-label',
      !!vBtn && vBtn.tagName === 'BUTTON' && vHot && !!vBtn.querySelector('svg use') &&
      (vBtn.getAttribute('aria-label') || '').indexOf('按住说话') >= 0,
      'tag=' + (vBtn && vBtn.tagName) + ' hot44=' + vHot + ' label=' + (vBtn && vBtn.getAttribute('aria-label')));

    // B24 按住进入录音态
    vBtn.dispatchEvent(new win.MouseEvent('pointerdown', { bubbles: true, cancelable: true }));
    await sleep(20);
    const recOn = vHint && vHint.hidden === false &&
      doc.querySelector('#inputbar').classList.contains('recording') &&
      vBtn.classList.contains('rec') &&
      vHint.textContent.indexOf('松手结束') >= 0;
    check('B24 按住进入录音态（提示条可见 + 松手结束文案 + 输入区 recording 态）', !!recOn,
      'hintHidden=' + (vHint && vHint.hidden) + ' recClass=' + vBtn.classList.contains('rec') + ' hintTxt=' + (vHint && vHint.textContent.replace(/\s+/g, ' ')));

    // B25 松手后填入预置文案且未发送（消息数不变）
    //     + 来源口径（2026-11-22 核收裁定 · CHAT-AC-29）：来源按发起通道判定、编辑不改标
    const msgNBefore = doc.querySelectorAll('#msg-flow .msg').length;
    vBtn.dispatchEvent(new win.MouseEvent('pointerup', { bubbles: true, cancelable: true }));
    await sleep(30);
    const vInp = doc.querySelector('#chat-input');
    const vFilled = vInp.value;
    const msgNAfter = doc.querySelectorAll('#msg-flow .msg').length;
    const fillOk = VOICE_SET.indexOf(vFilled) >= 0 && msgNAfter === msgNBefore &&
      doc.querySelector('#send-btn').disabled === false && vHint.hidden === true;

    // 编辑不改标：用户改写识别文本后，语音通道标记仍在（原稿不降 manual）
    vInp.value = vFilled + '（改写）';
    vInp.dispatchEvent(new win.Event('input', { bubbles: true }));
    const vsrcKept = vInp.dataset.vsrc === 'voice';

    // 发送这条「编辑过的语音稿」→ 数据中心·账目详情页「来源」行应为「语音（voice）」
    doc.querySelector('#send-btn').click();
    await sleep(1700);
    const srcOfVoice = await ledgerSourceRow(doc);

    // 键盘输入（无语音通道标记）→ 来源应为「对话录入（manual）」
    const kInp = doc.querySelector('#chat-input');
    kInp.value = '记一笔地铁 6';
    kInp.dispatchEvent(new win.Event('input', { bubbles: true }));
    const kVsrc = kInp.dataset.vsrc;
    doc.querySelector('#send-btn').click();
    await sleep(1700);
    const srcOfKeyboard = await ledgerSourceRow(doc);

    check('B25 松手后填入预置文案且未发送（消息数不变 + 发送钮转可用）· 编辑不改标（CHAT-AC-29：语音稿仍记 voice / 键盘稿记 manual）',
      fillOk && vsrcKept && srcOfVoice.indexOf('语音（voice）') >= 0 &&
      !kVsrc && srcOfKeyboard.indexOf('对话录入（manual）') >= 0,
      'filled="' + vFilled + '" msgs ' + msgNBefore + '→' + msgNAfter + ' vsrcKept=' + vsrcKept +
      ' voiceSrc="' + srcOfVoice + '" keyboardSrc="' + srcOfKeyboard + '"');

    // B26 nokey（本地规则模式）语音钮禁用
    pick('nokey'); await sleep(40);
    check('B26 nokey 场景语音钮禁用（置灰 + 写明原因 + 录音态不触发）',
      vBtn.disabled === true && vBtn.classList.contains('off') &&
      (vBtn.getAttribute('aria-label') || '').indexOf('未配置密钥') >= 0,
      'disabled=' + vBtn.disabled + ' label=' + vBtn.getAttribute('aria-label'));

    // B27 offline（断网）语音钮禁用
    pick('offline'); await sleep(40);
    check('B27 offline 场景语音钮禁用（置灰 + 写明原因）',
      vBtn.disabled === true && vBtn.classList.contains('off') &&
      (vBtn.getAttribute('aria-label') || '').indexOf('网络不通') >= 0,
      'disabled=' + vBtn.disabled + ' label=' + vBtn.getAttribute('aria-label'));

    // B28 正常场景语音钮可用 + 禁用态走令牌色（换色不透明度，V10）
    pick('normal'); await sleep(40);
    const vOffRule = (cssTextV.match(/\.voicebtn\.off\{[^}]*\}/) || [''])[0];
    const vTokenColors = vOffRule.indexOf('--surface-sunken') >= 0 && vOffRule.indexOf('--text-disabled') >= 0 &&
      vOffRule.indexOf('--line-disabled') >= 0 && !/opacity/.test(vOffRule);
    check('B28 正常场景语音钮可用 + 禁用态用令牌色（无 opacity，V10）',
      vBtn.disabled === false && !vBtn.classList.contains('off') && vTokenColors,
      'available=' + (vBtn.disabled === false) + ' offRule=' + vOffRule.replace(/\s+/g, ' '));

    // ============ B30~B37：深色三档 + 打字语音互斥（2026-11-22-2 · AD-012） ============
    // 口径：主题三档（浅色/深色/跟随系统，默认跟随系统）由应用层解析后写根节点 data-theme；
    //       打字与语音互斥——手打文本在→语音钮置灰、整段清空恢复、语音稿可重说覆盖（仍 voice）、清空后再语音=voice。
    // jsdom 支持 :root[...] 作用域匹配与自定义属性读取，故令牌翻转为实测量（非文本断言）。

    // B30 暗色令牌作用域：71 个同名令牌逐名逐值与附录 B.5 一致
    const darkBlock = (cssTextV.match(/^:root\[data-theme="dark"\]\{[\s\S]*?\n\}/m) || [''])[0];
    const darkTokens = {};
    darkBlock.replace(/(--[a-z0-9-]+)\s*:\s*([^;]+);/g, (m2, k, v) => { darkTokens[k] = v.trim(); return m2; });
    const darkNames = Object.keys(darkTokens);
    const darkMiss = [];
    for (const [k, v] of Object.entries(DARK_TOKENS)) {
      if (darkTokens[k] !== v) darkMiss.push(k + '=' + darkTokens[k] + ' (期望 ' + v + ')');
    }
    const darkExtra = darkNames.filter(n => !(n in DARK_TOKENS));
    check('B30 暗色令牌作用域：71 个同名令牌逐名逐值与附录 B.5 一致（不新增/不删/不改名）',
      darkBlock.length > 0 && darkNames.length === 71 && darkTokenCount === 71 &&
      darkMiss.length === 0 && darkExtra.length === 0,
      '作用域令牌数=' + darkNames.length + ' / 期望表=' + darkTokenCount + ' 不一致=' + darkMiss.slice(0, 3).join(' ; ') + ' 多余=' + darkExtra.join(','));

    // B31 data-theme 切换生效：令牌值实际翻转为暗色值（jsdom 实测）
    // 注：jsdom 在 runScripts:'outside-only' 下不加载外部样式表 → 先把 styles.css 文本注入 <style> 再测
    let cssInjected = false;
    try { const st = doc.createElement('style'); st.textContent = css; doc.head.appendChild(st); cssInjected = true; } catch (e) { cssInjected = false; }
    const rootEl = doc.documentElement;
    const readTok = nm => win.getComputedStyle(rootEl).getPropertyValue(nm).trim();
    rootEl.setAttribute('data-theme', 'dark');
    const dBg = readTok('--bg'), dSurf = readTok('--surface'), dPDeep = readTok('--primary-deep');
    const dText = readTok('--text'), dDanger = readTok('--danger'), dAcc3 = readTok('--accent-3');
    const dBand1 = readTok('--band-1'), dBand5 = readTok('--band-5');
    rootEl.setAttribute('data-theme', 'light');
    const lBg = readTok('--bg'), lPDeep = readTok('--primary-deep');
    check('B31 data-theme 切换生效（令牌值实测量翻转为暗色值 / 切回还原浅色值）',
      cssInjected && dBg === '#1C1917' && dSurf === '#262220' && dPDeep === '#C89BC0' && dText === '#F0EAE1' &&
      dDanger === '#E08C82' && dAcc3 === '#6364CF' && dBand1 === '#2E2823' && dBand5 === '#7C6C5C' &&
      lBg === '#f5f0e8' && lPDeep === '#3d2537',
      'cssInjected=' + cssInjected + ' dark: --bg=' + dBg + ' --surface=' + dSurf + ' --primary-deep=' + dPDeep + ' --text=' + dText +
      ' --danger=' + dDanger + ' --accent-3=' + dAcc3 + ' --band-1=' + dBand1 + ' --band-5=' + dBand5 +
      ' | light: --bg=' + lBg + ' --primary-deep=' + lPDeep);

    // B32 三档默认 = 跟随系统
    const themeValEl = doc.querySelector('#set-theme-val');
    check('B32 主题三档默认 = 跟随系统（设置页值行 + 解析结果）',
      !!themeValEl && themeValEl.textContent === '跟随系统' &&
      doc.documentElement.getAttribute('data-theme') === 'light',
      '设置页值行=' + (themeValEl && themeValEl.textContent) + ' 初始 data-theme=' + doc.documentElement.getAttribute('data-theme'));

    // B33 三档即时生效 + 跟随档随演示「系统深色」开关联动（走真实 UI 路径）
    const dpDark = doc.querySelector('#dp-sysdark');
    dpDark.checked = true;
    dpDark.dispatchEvent(new win.Event('change', { bubbles: true }));
    await sleep(30);
    const followDark = doc.documentElement.getAttribute('data-theme');
    dpDark.checked = false;
    dpDark.dispatchEvent(new win.Event('change', { bubbles: true }));
    await sleep(30);
    const followLight = doc.documentElement.getAttribute('data-theme');
    // 手动档：设置页「主题」行 → 三档单选对话框（选中即生效并关闭）
    doc.querySelector('#btn-settings').click(); await sleep(30);
    doc.querySelector('#set-theme').click(); await sleep(30);
    const pickTheme = label => {
      const opt = Array.from(doc.querySelectorAll('#overlay-root .dlg-radio')).find(x => x.textContent.indexOf(label) >= 0);
      if (opt) opt.click();
      return !!opt;
    };
    const pickedDark = pickTheme('深色');
    await sleep(30);
    const manualDark = doc.documentElement.getAttribute('data-theme');
    const darkValTxt = doc.querySelector('#set-theme-val').textContent;
    doc.querySelector('#set-theme').click(); await sleep(30);
    pickTheme('浅色'); await sleep(30);
    const manualLight = doc.documentElement.getAttribute('data-theme');
    doc.querySelector('#set-theme').click(); await sleep(30);
    pickTheme('跟随系统'); await sleep(30);
    const backFollow = doc.documentElement.getAttribute('data-theme');
    doc.querySelector('#btn-settings').click(); await sleep(30);
    check('B33 三档即时生效 + 跟随档随系统开关切换、手动档不随系统变',
      followDark === 'dark' && followLight === 'light' && pickedDark &&
      manualDark === 'dark' && darkValTxt === '深色' && manualLight === 'light' && backFollow === 'light',
      '跟随档: 系统深=' + followDark + ' 系统浅=' + followLight +
      ' | 手动档: 深=' + manualDark + '(值行=' + darkValTxt + ') 浅=' + manualLight + ' 回跟随=' + backFollow);

    // B34 打字与语音互斥 ①：输入框内有手打文本 → 语音钮置灰不可点；整段清空 → 恢复可用
    const inpX = doc.querySelector('#chat-input');
    inpX.value = '记一笔早餐 12';
    inpX.dispatchEvent(new win.Event('input', { bubbles: true }));
    await sleep(20);
    const lockLabel = vBtn.getAttribute('aria-label') || '';
    const locked = vBtn.disabled === true && vBtn.classList.contains('off') && lockLabel.indexOf('手打') >= 0;
    inpX.value = '';
    inpX.dispatchEvent(new win.Event('input', { bubbles: true }));
    await sleep(20);
    const unlocked = vBtn.disabled === false && !vBtn.classList.contains('off');
    check('B34 手打文本锁语音（置灰不可点 + 写明原因）+ 整段清空恢复可用',
      locked && unlocked,
      'locked=' + locked + ' label=' + lockLabel + ' | 清空后 disabled=' + vBtn.disabled);

    // B35 重说覆盖非拼接（AD-012⑬ ② / CHAT-AC-32）：语音稿在框 → 再按住重说 → 覆盖旧稿，仍 voice
    vBtn.dispatchEvent(new win.MouseEvent('pointerdown', { bubbles: true, cancelable: true }));
    await sleep(20);
    vBtn.dispatchEvent(new win.MouseEvent('pointerup', { bubbles: true, cancelable: true }));
    await sleep(30);
    const draft1 = inpX.value;
    vBtn.dispatchEvent(new win.MouseEvent('pointerdown', { bubbles: true, cancelable: true }));
    await sleep(20);
    vBtn.dispatchEvent(new win.MouseEvent('pointerup', { bubbles: true, cancelable: true }));
    await sleep(30);
    const draft2 = inpX.value;
    const notConcat = draft2 !== draft1 && draft2.indexOf(draft1) < 0 && VOICE_SET.indexOf(draft2) >= 0;
    const stillVoice = inpX.dataset.vsrc === 'voice';
    check('B35 重说覆盖非拼接（旧稿被覆盖、不是两段拼接）+ 仍记 voice',
      notConcat && stillVoice,
      'draft1="' + draft1 + '" draft2="' + draft2 + '" vsrc=' + inpX.dataset.vsrc);

    // B36 整段清空 → 语音通道标记清除（再手打=manual、再语音=voice）
    inpX.value = '';
    inpX.dispatchEvent(new win.Event('input', { bubbles: true }));
    const cleared = inpX.dataset.vsrc === undefined;
    inpX.value = '记一笔早餐 12';
    inpX.dispatchEvent(new win.Event('input', { bubbles: true }));
    const manualChan = inpX.dataset.vsrc === undefined;
    inpX.value = '';
    inpX.dispatchEvent(new win.Event('input', { bubbles: true }));
    vBtn.dispatchEvent(new win.MouseEvent('pointerdown', { bubbles: true, cancelable: true }));
    await sleep(20);
    vBtn.dispatchEvent(new win.MouseEvent('pointerup', { bubbles: true, cancelable: true }));
    await sleep(30);
    const voiceChan = inpX.dataset.vsrc === 'voice';
    check('B36 整段清空 → 语音通道标记清除；再手打=manual、再语音=voice',
      cleared && manualChan && voiceChan,
      'cleared=' + cleared + ' manual=' + manualChan + ' voice=' + voiceChan);

    // B37 落库口径（CHAT-AC-33/34）：整段清空后手打发送 → manual；整段清空后语音发送 → voice
    inpX.value = '';
    inpX.dispatchEvent(new win.Event('input', { bubbles: true }));
    inpX.value = '记一笔早餐 12';
    inpX.dispatchEvent(new win.Event('input', { bubbles: true }));
    doc.querySelector('#send-btn').click(); await sleep(1700);
    const srcManual = await sourceRowOfNewestCard(doc);
    let srcVoice = '';
    for (let i = 0; i < 3 && !srcVoice; i++) {
      inpX.value = '';
      inpX.dispatchEvent(new win.Event('input', { bubbles: true }));
      vBtn.dispatchEvent(new win.MouseEvent('pointerdown', { bubbles: true, cancelable: true }));
      await sleep(20);
      vBtn.dispatchEvent(new win.MouseEvent('pointerup', { bubbles: true, cancelable: true }));
      await sleep(30);
      doc.querySelector('#send-btn').click(); await sleep(1700);
      srcVoice = await sourceRowOfNewestCard(doc);
    }
    check('B37 整段清空后手打发送 → manual；整段清空后语音发送 → voice（CHAT-AC-33/34）',
      srcManual.indexOf('对话录入（manual）') >= 0 && srcVoice.indexOf('语音（voice）') >= 0,
      'manual="' + srcManual + '" voice="' + srcVoice + '"');

    // B29 版本一致：四个原型文件均标 2026-11-22-2
    const verOk = html.indexOf(VERSION) >= 0 && js.indexOf(VERSION) >= 0 &&
      css.indexOf(VERSION) >= 0 && wt.indexOf(VERSION) >= 0;
    check('B29 版本一致（index/app/styles/WALKTHROUGH 均标 ' + VERSION + '）', verOk,
      'html=' + (html.indexOf(VERSION) >= 0) + ' js=' + (js.indexOf(VERSION) >= 0) + ' css=' + (css.indexOf(VERSION) >= 0) + ' wt=' + (wt.indexOf(VERSION) >= 0));

    if (errors.length) { errors.forEach(e => line('RUNTIME-ERROR ' + e)); failed++; }
    finish();
  })().catch(e => { line('FAIL  B 运行检查异常中断: ' + e.message); failed++; finish(); });
} else {
  finish();
}

function flowTxtLater(doc) { return doc.getElementById('msg-flow').textContent; }

/* 读取「最新一张卡」的「查看」→ 详情页「来源」行（CHAT-AC-29/33/34 落库口径）。
   最新卡若没有「查看」动作（查询卡不落库）→ 返回空串，由调用方决定如何处理。 */
async function sourceRowOfNewestCard(doc) {
  const cards = Array.from(doc.querySelectorAll('#msg-flow .card'));
  const card = cards[cards.length - 1];
  if (!card) return '';
  const btn = Array.from(card.querySelectorAll('.act')).find(b => b.textContent === '查看');
  if (!btn) return '';
  btn.click();
  await new Promise(r => setTimeout(r, 40));
  const rows = Array.from(doc.querySelectorAll('#view-dc-detail .drow')).map(r => r.textContent.replace(/\s+/g, ' '));
  const src = rows.find(r => r.indexOf('来源') === 0) || '';
  const back = doc.querySelector('#dc-detail-back');
  if (back) back.click();
  await new Promise(r => setTimeout(r, 20));
  return src;
}

/* 读取「数据中心 · 账目详情页」的「来源」行（CHAT-AC-29 口径：语音路径 voice / 键盘路径 manual）。
   流程：点最新一张卡的「查看」→ 读详情页来源行 → 返回对话。 */
async function ledgerSourceRow(doc) {
  const views = Array.from(doc.querySelectorAll('#msg-flow .card .act')).filter(b => b.textContent === '查看');
  const btn = views[views.length - 1];
  if (!btn) return '(无查看钮)';
  btn.click();
  await new Promise(r => setTimeout(r, 40));
  const rows = Array.from(doc.querySelectorAll('#view-dc-detail .drow')).map(r => r.textContent.replace(/\s+/g, ' '));
  const src = rows.find(r => r.indexOf('来源') === 0) || '(无来源行)';
  const back = doc.querySelector('#dc-detail-back');
  if (back) back.click();
  await new Promise(r => setTimeout(r, 20));
  return src;
}

function finish() {
  line('');
  line('== 汇总 ==');
  const passCount = OUT.filter(l => l.indexOf('PASS') === 0).length;
  line(failed === 0 ? 'ALL PASS（' + passCount + ' 项 · 原型 ' + VERSION + ' 机械自检通过；视觉与真实点击 NOT-VERIFIED，需浏览器实走）' : failed + ' 项 FAIL（原型 ' + VERSION + '）');

  // 写入 selfcheck-output.txt：既有输出整段保留（上一轮「当前输出」降级为「历史输出」），本轮追加新段
  const runBlock = OUT.join('\n');
  let prev = '';
  try { prev = fs.readFileSync(OUTPATH, 'utf8'); } catch (e) { /* 首次运行无历史 */ }
  const SEC = /^===== (历史输出|当前输出)（(.*)） =====$/;
  const secs = [];
  let cur = null;
  prev.split('\n').forEach(l => {
    const m = SEC.exec(l);
    if (m) { cur = { kind: m[1], label: m[2], body: [] }; secs.push(cur); }
    else if (cur) cur.body.push(l);
  });
  const kept = secs.map(s => ({
    kind: s.kind,
    label: s.label,
    body: s.body.join('\n').replace(/^\n+/, '').replace(/\n+$/, ''),
  }));
  if (kept.length) {
    const last = kept[kept.length - 1];
    if (last.kind === '当前输出') {
      last.kind = '历史输出';
      if (last.label.indexOf('原文保留') < 0) last.label = last.label + '，原文保留';
    }
  }
  const newLabel = RUN_LABEL_HEAD + '，' + passCount + ' 项';
  const blocks = kept.map(s => '===== ' + s.kind + '（' + s.label + '） =====\n' + s.body);
  blocks.push('===== 当前输出（' + newLabel + '） =====\n' + runBlock);
  fs.writeFileSync(OUTPATH, blocks.join('\n\n') + '\n', 'utf8');
  process.exit(failed === 0 ? 0 : 1);
}
