#!/usr/bin/env node
/* ============================================================
   CC Helper · Android 对话原型 · 机械自检
   版本 2026-11-21-2（android-prototype-1）
   两层检查：
     A. 静态检查（不依赖 DOM）：文件、令牌、裸色、emoji、关键元素/文案存在性
     B. 运行检查（依赖本仓 node_modules 里的 jsdom，只读使用；缺省时跳过并标注）
   视觉与真实点击始终 NOT-VERIFIED（本脚本不能替代浏览器走查）。
   用法：node selfcheck.js   （结果同时写入 selfcheck-output.txt）
   ============================================================ */
'use strict';
const fs = require('fs');
const path = require('path');

const DIR = __dirname;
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

// A3 令牌值集合外裸色（styles.css 的 :root 之外只允许 #FFFFFF 与 Toast 暖墨 rgba(41,37,31,.90)）
const rootEnd = css.indexOf('}', css.indexOf(':root')) + 1;
const cssBody = css.slice(rootEnd);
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
const wtNeed = ['打开方式', '2026-11-21-2', '模拟边界', 'NOT-VERIFIED', '待决问题', '演示控制', '无真 NLU', '代表流程'];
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

    if (errors.length) { errors.forEach(e => line('RUNTIME-ERROR ' + e)); failed++; }
    finish();
  })().catch(e => { line('FAIL  B 运行检查异常中断: ' + e.message); failed++; finish(); });
} else {
  finish();
}

function flowTxtLater(doc) { return doc.getElementById('msg-flow').textContent; }

function finish() {
  line('');
  line('== 汇总 ==');
  const passCount = OUT.filter(l => l.indexOf('PASS') === 0).length;
  line(failed === 0 ? 'ALL PASS（' + passCount + ' 项 · 原型 2026-11-21-2 机械自检通过；视觉与真实点击 NOT-VERIFIED，需浏览器实走）' : failed + ' 项 FAIL（原型 2026-11-21-2）');
  fs.writeFileSync(path.join(DIR, 'selfcheck-output.txt'), OUT.join('\n') + '\n', 'utf8');
  process.exit(failed === 0 ? 0 : 1);
}
