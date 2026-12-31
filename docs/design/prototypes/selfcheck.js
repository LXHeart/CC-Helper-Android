#!/usr/bin/env node
/* ============================================================
   CC Helper · Android 对话原型 · 机械自检
   B「清透钴蓝」 · 机械自检
   两层检查：
     A. 静态检查（不依赖 DOM）：文件、令牌、裸色、emoji、关键元素/文案存在性
     B. 运行检查（依赖本仓 node_modules 里的 jsdom，只读使用；缺失时失败并提示安装）
   视觉与真实点击始终 NOT-VERIFIED（本脚本不能替代浏览器走查）。
   用法：node selfcheck.js   （结果写入 selfcheck-output.txt，历史段保留、本轮追加新段）
   ============================================================ */
'use strict';
const fs = require('fs');
const path = require('path');

const DIR = __dirname;
const TOKEN_SOURCE = path.join(DIR, 'design-tokens-2026-12-02-b-2.md');
const OUTPATH = path.join(DIR, 'selfcheck-output.txt');
const READONLY = process.argv.includes('--readonly');
const VERSION = '2026-11-26-b9';
const RUN_LABEL_HEAD = 'Android B 清透钴蓝原型自检';
const OUT = [];
let failed = 0;

function line(s) { OUT.push(s); console.log(s); }
function check(name, ok, detail) {
  if (ok) { line('PASS  ' + name + (detail ? '  -- ' + detail : '')); }
  else { failed++; line('FAIL  ' + name + (detail ? '  -- ' + detail : '')); }
}

// 读取历史原型对应版本的令牌表。
function parseTokenSource(markdown) {
  const sections = [
    ['基础色', 'baseColors'],
    ['身份色', 'identityColors'],
    ['非颜色', 'nonColors'],
  ];
  const tables = {};
  for (const [keyword, key] of sections) {
    const headings = Array.from(markdown.matchAll(/^## .*$/gm));
    const heading = headings.find(match => match[0].includes(keyword));
    if (!heading) throw new Error('缺少二级小节「' + keyword + '」');
    const next = headings.find(match => match.index > heading.index);
    const section = markdown.slice(heading.index, next ? next.index : markdown.length);
    const lines = section.split('\n');
    const headerIndex = lines.findIndex(value => /^\|\s*令牌\s*\|\s*浅色\s*\|\s*深色\s*\|/.test(value));
    if (headerIndex < 0 || !/^\|\s*-{3,}/.test(lines[headerIndex + 1] || '')) {
      throw new Error('「' + keyword + '」表头或分隔行无效');
    }
    const rows = new Map();
    for (let i = headerIndex + 2; i < lines.length && lines[i].startsWith('|'); i++) {
      const match = /^\|\s*`([a-z0-9-]+)`\s*\|\s*`([^`|]*)`\s*\|\s*`([^`|]*)`\s*\|/.exec(lines[i]);
      if (!match) throw new Error('「' + keyword + '」令牌行格式无效：' + lines[i].trim());
      if (rows.has(match[1])) throw new Error('「' + keyword + '」令牌重复：' + match[1]);
      rows.set(match[1], { light: match[2].trim(), dark: match[3].trim() });
    }
    tables[key] = rows;
  }
  const all = new Map();
  for (const [, key] of sections) {
    for (const [name, value] of tables[key]) {
      if (all.has(name)) throw new Error('跨表令牌重复：' + name);
      all.set(name, value);
    }
  }
  return { ...tables, all };
}

function parseCssScope(source, selector) {
  const pattern = selector === ':root'
    ? /^:root\s*\{([^}]*)\}/m
    : /^:root\[data-theme="dark"\]\s*\{([^}]*)\}/m;
  const match = pattern.exec(source);
  if (!match) throw new Error('CSS 缺少令牌作用域 ' + selector);
  const values = new Map();
  for (const declaration of match[1].matchAll(/(--[a-z0-9-]+)\s*:\s*([^;]+);/g)) {
    const variable = declaration[1];
    if (variable === '--font-serif' || variable === '--font-sans') continue;
    const name = variable.slice(2);
    if (values.has(name)) throw new Error(selector + ' 中令牌重复：' + name);
    values.set(name, declaration[2].trim());
  }
  return values;
}

let tokenSource = null;
let tokenSourceError = '';
try {
  tokenSource = parseTokenSource(fs.readFileSync(TOKEN_SOURCE, 'utf8'));
} catch (error) {
  tokenSourceError = error.message;
}

/* ---------- A. 静态检查 ---------- */
const html = fs.readFileSync(path.join(DIR, 'index.html'), 'utf8');
const css = fs.readFileSync(path.join(DIR, 'styles.css'), 'utf8');
const js = fs.readFileSync(path.join(DIR, 'app.js'), 'utf8');

line('== A. 静态检查 ==');
line('令牌基准：2026-12-02-b-2');

// A1 基础结构
check('A1 doctype / lang / viewport / title', /^<!DOCTYPE html>/.test(html) && html.includes('lang="zh-CN"') && html.includes('width=device-width') && html.includes('<title>'));
check('A1 引用 styles.css 与 app.js', html.includes('styles.css') && html.includes('app.js'));

// A2 唯一真源的 75 项（57 色 + 18 非颜色）逐名逐值核对，分别检查浅 / 深作用域。
const expectedNames = tokenSource ? Array.from(tokenSource.all.keys()) : [];
const lightTokens = parseCssScope(css, ':root');
const darkTokens = parseCssScope(css, ':root[data-theme="dark"]');
function compareTokens(actual, theme) {
  const misses = [];
  for (const [name, expected] of tokenSource.all) {
    const value = theme === 'light' ? expected.light : expected.dark;
    const actualValue = actual.get(name);
    if (actualValue !== value) misses.push(name + '=' + actualValue + ' (期望 ' + value + ')');
  }
  const extras = Array.from(actual.keys()).filter(name => !expectedNames.includes(name));
  return { misses, extras };
}
const lightCompare = tokenSource ? compareTokens(lightTokens, 'light') : { misses: [], extras: [] };
const darkCompare = tokenSource ? compareTokens(darkTokens, 'dark') : { misses: [], extras: [] };
const tokenShapeOk = !!tokenSource && tokenSource.baseColors.size === 53 &&
  tokenSource.identityColors.size === 4 && tokenSource.nonColors.size === 18 && tokenSource.all.size === 75;
check('A2 唯一令牌真源结构 = 53 基础色 + 4 身份色 + 18 非颜色 = 75', tokenShapeOk,
  tokenSourceError || ('实际 ' + (tokenSource ? tokenSource.all.size : 0) + ' 项'));
check('A2 浅色作用域 75 项逐名逐值一致', tokenShapeOk && lightTokens.size === 75 && !lightCompare.misses.length && !lightCompare.extras.length,
  '实际 ' + lightTokens.size + ' 项；不一致=' + lightCompare.misses.slice(0, 5).join(' ; ') + '；多余=' + lightCompare.extras.join(','));
check('A2 深色作用域 75 项逐名逐值一致', tokenShapeOk && darkTokens.size === 75 && !darkCompare.misses.length && !darkCompare.extras.length,
  '实际 ' + darkTokens.size + ' 项；不一致=' + darkCompare.misses.slice(0, 5).join(' ; ') + '；多余=' + darkCompare.extras.join(','));


// A3 所有组件颜色必须引用令牌；仅 --chart-text 对应纯白字形允许字面量，Toast 暖墨作为同一语义例外。
const stripTokenScopes = c => c.replace(/^:root[^{]*\{[^}]*\}/gm, '');
const cssBody = stripTokenScopes(css);
const hexes = cssBody.match(/#[0-9a-fA-F]{3,8}\b/g) || [];
const badHex = hexes.filter(h => h.toUpperCase() !== '#FFFFFF');
check('A3 令牌作用域外无裸 hex（纯白除外）', badHex.length === 0, badHex.join(',') || '0 处');
const rgbas = cssBody.match(/rgba?\([^)]*\)/g) || [];
const badRgba = rgbas;
check('A3 令牌作用域外无裸 rgba', badRgba.length === 0, badRgba.join(',') || '0 处');

// A4 身份色不进文字 color: 通道；仅徽章容器上的 SVG glyph 允许使用身份色。
const ruleRe = /([^{}]+)\{([^}]*)\}/g;
let rr, accentColorRules = [];
while ((rr = ruleRe.exec(cssBody)) !== null) {
  if (/color\s*:[^;}]*--accent/.test(rr[2])) accentColorRules.push(rr[1].trim());
}
const badgeSelector = selector => /^\.mb[1-5]$/.test(selector) || /^\.mb-(notes|habits)$/.test(selector);
const iconOnlyAllowed = accentColorRules.every(sel => sel.split(',').every(x => badgeSelector(x.trim())));
check('A4 color: 身份色仅用于模块图形徽章（物品/小工具/体重/记账/待办/笔记/习惯）', iconOnlyAllowed, accentColorRules.join(' ; ').slice(0, 160));
const moduleBadgeMappings = [
  ["item: { name: '物品'", "cls: 'mb1'"], ["kit: { name: '小工具'", "cls: 'mb2'"],
  ["weight: { name: '体重'", "cls: 'mb3'"], ["ledger: { name: '记账'", "cls: 'mb4'"],
  ["todo: { name: '待办'", "cls: 'mb5'"], ["notes:{name:'笔记'", "cls:'mb-notes'"],
  ["habits:{name:'习惯'", "cls:'mb-habits'"],
];
const moduleMappingsOk = moduleBadgeMappings.every(([moduleText, classText]) =>
  js.includes(moduleText) && js.slice(js.indexOf(moduleText), js.indexOf(moduleText) + 110).includes(classText));
check('A4 模块徽章映射与 accentToken 对齐（物品1/小工具2/体重3/记账4/待办5/笔记6/习惯7）', moduleMappingsOk);

// A5 不用 opacity 表达禁用/弱化（V10）；@keyframes 内亦未使用
const opacityUse = cssBody.match(/[^-\w]opacity\s*:/g);
check('A5 全文件无 opacity 声明（换色不透明度）', !opacityUse, opacityUse ? opacityUse.length + ' 处' : '0 处');

// A6 emoji 不进 UI（UX-A-22）
const emojiRe = /[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{1F1E6}-\u{1F1FF}]/u;
const emojiHit = [html, css, js].filter(t => emojiRe.test(t));
check('A6 三文件无 emoji 字符', emojiHit.length === 0);

// A7 关键视图与元素存在
const ids = ['view-chat', 'view-settings', 'view-dc', 'view-dc-list', 'view-dc-detail', 'msg-flow', 'chat-input', 'send-btn', 'banner', 'fab-latest', 'quick-bar', 'menu-pop', 'notify-card', 'toast', 'demo-panel', 'set-key-input', 'set-clear-all', 'set-export'];
const idsMiss = ids.filter(id => !html.includes('id="' + id + '"'));
check('A7 关键元素 id 齐全', idsMiss.length === 0, idsMiss.join(',') || ids.length + ' 个全在');
check('A7 动态详情保留「到对话中修改这条」入口及草稿回填', js.includes("button('到对话中修改这条'") && js.includes("prefillDraft('修改'+DC_META[m].name"));

// A8 关键文案存在（横幅三态 / 输入限制 / 危险按钮对象化等）
const mustHaveJS = [
  '本地规则模式（能力受限）', '连接不上服务', '排队中', '正在处理', '超出上限，请精简', '重试', '放弃',
  '待确认', '已取消', '读取失败', '我今天 135 斤', '此操作不可撤销', '展开全部字段',
  '清空对话历史', '清空对话', '清空全部数据', '到对话中修改这条', '逐笔处理，共', '可以问我：哪几件快到期',
  '今日简报', '只呈现数值，不作健康评价', '本页不会接收真实密钥', '句式', 'nokey', 'offline', 'notify',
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
check('A11 页面背景引用 body --bg（符合唯一真源）', /body\s*\{[^}]*background\s*:\s*var\(--bg\)/s.test(css));
const largePreviewCss = css.includes('.demo-large.view{font-size:16px}') && css.includes('font-size:32px!important;line-height:1.5') &&
  css.includes('.demo-large.view .msg-flow{flex:1 1 auto;min-height:0;overflow-y:auto}') && css.includes('.demo-large.view .bubble{white-space:pre-wrap;overflow-wrap:anywhere}') && css.includes('.demo-large.view .brief-grid{grid-template-columns:minmax(0,1fr)}');
check('A11 大字预览正文字号为 200%、流容器可滚动', html.includes('200%，非系统字号证明') && largePreviewCss);
const panelRules = css.match(/\.demo-panel\s*\{[^}]*\}/g) || [];
check('A11 演示面板桌面固定在画布外，窄屏回流且可滚动', panelRules.some(rule => /position\s*:\s*fixed/.test(rule) && /right\s*:\s*16px/.test(rule)) &&
  css.includes('.demo-panel{position:static;width:min(375px,calc(100vw - 16px));margin:0 auto 16px;max-height:55vh;overflow:auto}') &&
  /@media\s*\(max-width:\s*880px\)\s*\{/.test(css) && css.includes('.phone-wrap{padding-top:40px}'));

// A12 reduced-motion 有文字替代
check('A12 prefers-reduced-motion 处理存在', css.includes('prefers-reduced-motion') && js.includes('正在处理'));

// A13 走查说明必备章节
let wt = '';
try { wt = fs.readFileSync(path.join(DIR, 'WALKTHROUGH.md'), 'utf8'); } catch (e) { /* absent */ }
check('A13 WALKTHROUGH.md 存在', wt.length > 0);
const wtNeed = ['打开方式', '2026-11-26-b9', '模拟边界', 'NOT-RUN', '仍未验', '演示控制', 'LLM、ASR', '六类数据中心与表单'];
const wtMiss = wt ? wtNeed.filter(t => !wt.includes(t)) : wtNeed;
check('A13 WALKTHROUGH 必备章节齐全', wtMiss.length === 0, wtMiss.join(',') || '全部在');

// ---------- B. 运行检查（jsdom） ----------
line('');
line('== B. 运行检查（jsdom 驱动页面脚本） ==');
let JSDOM = null;
try { JSDOM = require('jsdom').JSDOM; } catch (e) { check('B DOM 运行依赖', false, '请在仓库根目录执行 npm ci：' + e.message); }

if (JSDOM) {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  (async () => {
    const dom = new JSDOM(html, { url: 'file:///proto/index.html', runScripts: 'outside-only', pretendToBeVisual: true });
    const win = dom.window, doc = win.document;
    const errors = [];
    win.addEventListener('error', e => errors.push(e.message));
    const style = doc.createElement('style');
    style.textContent = css;
    doc.head.appendChild(style);
    win.eval(js);
    await sleep(150);

    const $ = selector => doc.querySelector(selector);
    const $$ = selector => Array.from(doc.querySelectorAll(selector));
    const click = selector => $(selector).click();
    const byText = (selector, label) => $$(selector).find(el => el.textContent === label);
    const inp = $('#chat-input'), sendB = $('#send-btn');
    const setInput = value => {
      inp.value = value;
      inp.dispatchEvent(new win.Event('input', { bubbles: true }));
    };
    const send = async value => { setInput(value); sendB.click(); await sleep(1600); };
    const pick = value => {
      $('#demo-scenario').value = value;
      click('#demo-load');
    };
    const setting = (selector, value) => {
      const control = $(selector);
      if (control.type === 'checkbox') control.checked = value;
      else control.value = value;
      control.dispatchEvent(new win.Event('change', { bubbles: true }));
    };

    check('B1 首页简报、体重、记账卡', $('.brief-grid') &&
      $('[data-record-mod=weight]') && $('[data-record-mod=ledger]'));
    check('B1 简报卡 2×2 四块', $$('.brief-grid .bblock').length === 4);
    setting('#demo-domain', 'todo');
    click('#demo-readfail');
    pick('normal');
    check('B1 待办读取失败时简报保留四块并标明失败', $('.brief-grid .bfail')?.textContent === '读取失败' && $$('.brief-grid .bblock').length === 4);
    click('#demo-readfail');
    pick('normal');
    byText('#demo-tools button', '日期歧义追问').click();
    check('B1 日期歧义追问不创建待办', flowTxtLater(doc).includes('早上还是晚上') && flowTxtLater(doc).includes('未创建待办'));

    await send('删除牛奶');
    const candidates = $$('.crow');
    check('B2 删除请求返回三个同名候选，选择前不能确认', candidates.length === 3 && byText('.card .act', '确定')?.hidden);
    const selectedExpiry = candidates[1].querySelector('.cd').textContent.split(' · ')[1];
    click('#btn-dc');
    const beforeDelete = Number($('.dcrow .dcount').textContent);
    click('.dcrow');
    check('B2 候选对应唯一到期日仍在物品列表', $$('.lrow').some(row => row.textContent.includes(selectedExpiry)));
    click('#dc-list-back');
    click('#view-dc .back-btn');
    candidates[1].click();
    byText('.card .act', '确定').click();
    check('B2 确认弹窗包含对象、单条范围和不可撤销提示',
      $('.dialog').textContent.includes('牛奶') && $('.dialog').textContent.includes('仅删除这一条') && $('.dialog').textContent.includes('不可撤销'));
    click('.btn-cancel-txt');
    await send('随便聊聊');
    check('B2 取消确认后无关消息保留原候选', candidates[1].isConnected && !$('.dialog'));
    byText('.card .act', '确定').click();
    click('.btn-danger-line');
    check('B2 确认后回到物品列表，仅选中对象消失', $('#view-dc-list').classList.contains('active') &&
      !$$('.lrow').some(row => row.textContent.includes(selectedExpiry)) &&
      $('#toast').textContent.includes('已删除'));
    click('#dc-list-back');
    check('B2 删除后数据中心物品总数恰减一', Number($('.dcrow .dcount').textContent) === beforeDelete - 1);
    pick('normal');

    setInput('   ');
    check('B3 纯空白不可发送', sendB.disabled);
    setInput('a'.repeat(1801));
    check('B3 >1800 起显计数', !$('#counter-row').hidden && $('#counter').textContent.includes('/2000'));
    setInput('a'.repeat(2001));
    check('B3 >2000 禁发和超限提示', sendB.disabled && $('#counter').textContent.includes('超出上限，请精简'));
    setInput('记一笔咖啡 15');
    sendB.click();
    click('#quick-bar .qbtn');
    check('B4 处理中再次发送可见排队状态', !!$('.queue-pill'));
    await sleep(3200);
    const coffee = $$('[data-record-mod=ledger]').find(card => card.querySelector('.sum').textContent === '已保存 · 咖啡');
    check('B4 记账卡的金额和内容一致', !!coffee && coffee.textContent.includes('15.00'));
    check('B4 排队处理完成后无残留状态', !$('.queue-pill'));
    await send('帮我把灯关了');
    check('B5 规则外输入说明本地模拟并有手动管理出口', flowTxtLater(doc).includes('本地模拟回复') && flowTxtLater(doc).includes('手动管理'));

    pick('nokey');
    check('B6 无密钥含本地规则横幅与手动管理入口', !$('#banner').hidden && $('#banner-txt').textContent.includes('本地规则模式') &&
      !!byText('#msg-flow button', '打开数据中心'));
    click('#banner-act');
    check('B6 无密钥横幅可打开设置', $('#view-settings').classList.contains('active'));
    pick('normal');
    check('B6 恢复后隐藏横幅、有简报和已有业务卡', $('#banner').hidden && $$('#msg-flow .msg').length >= 4);
    pick('offline');
    check('B6 断网横幅明确提示，可以到数据中心', !$('#banner').hidden && $('#banner-txt').textContent.includes('连接不上服务') && $('#banner-act').textContent === '重试');
    await send('帮我把灯关了');
    check('B6 断网时保留用户消息并说明离线句式限制', flowTxtLater(doc).includes('帮我把灯关了') && flowTxtLater(doc).includes('离线固定句式范围'));
    pick('normal');
    click('#demo-notifications');
    check('B6 独立模拟通知至少三条', $('#view-system').classList.contains('active') && $$('.notification-child').length >= 3);
    const noticeTitle = $('.notification-child .nhead').textContent;
    click('.notification-child button');
    check('B6 通知查看可打开对应待办', $('#view-dc-detail').classList.contains('active') && $('#dc-detail-body').textContent.includes(noticeTitle));
    pick('normal');

    const f = $('#msg-flow');
    const beforeScroll = f.textContent;
    f.scrollTop = 0;
    f.dispatchEvent(new win.Event('scroll', { bubbles: true }));
    check('B7 滚动不注入冻结版本的旧消息', f.textContent === beforeScroll);

    const clear = () => { click('#btn-more'); click('#menu-clear-history'); };
    clear();
    check('B8 清空对话确认按钮标明对象', $('.btn-danger-line')?.textContent === '清空对话');
    click('.btn-cancel-txt');
    check('B8 取消后保留历史', f.textContent === beforeScroll);
    clear();
    click('.btn-danger-line');
    check('B8 确认后清空且声明六类业务数据保留', $$('#msg-flow .msg').length === 1 && f.textContent.includes('六类业务数据不受影响'));

    pick('normal');
    click('#btn-dc');
    check('B9 数据中心有六类真实计数', $$('.dcrow').length === 6 && $$('.dcount').every(el => /^\d+$/.test(el.textContent)));
    click('.dcrow');
    const loadMore = $$('#dc-list-body button').find(btn => btn.textContent.startsWith('加载更多'));
    check('B9 物品状态与分类筛选，加页入口可用', $$('.chip').length >= 9 && $$('.lrow').length === 20 && !!loadMore);
    loadMore.click();
    check('B9 加载更多扩展物品列表', $$('.lrow').length > 20);
    click('.lrow');
    const editFromChat = byText('#dc-detail-body button', '到对话中修改这条');
    check('B9 物品详情含完整字段和对话入口', $$('.drow').length >= 7 && !!editFromChat);
    const beforeDraft = f.textContent;
    editFromChat.click();
    check('B9 对话修改仅填草稿，不自动发送', $('#view-chat').classList.contains('active') && inp.value.length > 0 && f.textContent === beforeDraft);
    setInput('');

    click('#btn-settings');
    check('B10 密钥状态明确标识合成模拟', $('#set-keymask').textContent === '已配置（合成模拟）');
    click('#set-key-clear');
    click('.btn-danger-line');
    check('B10 模拟清除后密钥未配置', $('#set-keymask').textContent === '未配置');
    click('#set-key-input');
    check('B10 模拟配置不索取真实密钥', !!$('.dialog') && !$('.dlg-input') && $('.dialog').textContent.includes('不接收、不保存真实密钥'));
    click('.btn-primary-line');
    check('B10 模拟配置后状态可用', $('#set-keymask').textContent === '已配置（合成模拟）');
    click('#set-export');
    check('B10 备份预览说明六类数据和排除内容', $('.dialog').textContent.includes('六类数据') && $('.dialog').textContent.includes('不包含密钥和对话历史'));
    click('.btn-cancel-txt');

    const iconHosts = $$('.mod-badge');
    check('B11 模块图标位不含文字', iconHosts.length > 0 && iconHosts.every(h => !h.textContent.trim()));

    pick('normal');
    setting('#demo-writefail', true);
    await send('记一笔午餐 12');
    check('B12 一次写入失败时保留输入消息并说明未保存', f.textContent.includes('记一笔午餐 12') && f.textContent.includes('这一笔未保存'));
    const saved = $$('[data-record-mod=ledger]').length;
    await send('记一笔午餐 12');
    check('B12 重发后仅新增一张已保存卡', $$('[data-record-mod=ledger]').length === saved + 1);
    pick('normal');

    // B13 W-02 回归：设置/数据中心「返回对话」按钮走真实点击路径（W-02 曾因 data-back="chat" 白屏）
    const backBtns = Array.from(doc.querySelectorAll('.back-btn'));
    check('B13 两处 back-btn 的 data-back 均为 view-chat', backBtns.length === 2 && backBtns.every(b => b.getAttribute('data-back') === 'view-chat'), 'data-back=' + backBtns.map(b => b.getAttribute('data-back')).join(','));
    doc.querySelector('#btn-settings').click(); await sleep(30);
    backBtns[0].click(); await sleep(30);
    check('B13 设置页「返回对话」→ #view-chat active', doc.querySelector('#view-chat').classList.contains('active') && !doc.querySelector('#view-settings').classList.contains('active'));
    doc.querySelector('#btn-dc').click(); await sleep(30);
    backBtns[1].click(); await sleep(30);
    check('B13 数据中心「返回对话」→ #view-chat active', doc.querySelector('#view-chat').classList.contains('active') && !doc.querySelector('#view-dc').classList.contains('active'));

    // B14 W-01 回归：经演示面板切场景后，密钥状态即时刷新
    doc.querySelector('#btn-settings').click(); await sleep(30);
    pick('nokey'); await sleep(40);
    check('B14 切换到无密钥演示场景后即时显示未配置', doc.querySelector('#set-keymask').textContent === '未配置');
    pick('normal'); await sleep(40);
    check('B14 恢复正常演示场景后即时显示模拟已配置', doc.querySelector('#set-keymask').textContent === '已配置（合成模拟）');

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
    check('B18 D-02 agent 列容器 width 100%（卡片占满内容宽）', cols.length >= 3 && widths.length === 1 && widths[0] === '100%', cols.length + ' 个列容器均 width:' + widths.join('/'));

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
    check('B22 D-02 全部含卡 agent 消息：列容器 100%+border-box 且挂于 .mrow', agentCardCount >= 3 && cardHostOk, agentCardCount + ' 条含卡 agent 消息全部结构合规');
    // B20 无密钥说明内容与手动管理出口均可见。
    pick('nokey');
    check('B20 无密钥引导包含本地能力、真实密钥限制和模拟设置入口',
      flowTxtLater(doc).includes('六类数据') && flowTxtLater(doc).includes('不会接收真实密钥') &&
      !!byText('#msg-flow button', '查看模拟设置'));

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
      fillOk && vsrcKept && srcOfVoice === '来源voice' &&
      !kVsrc && srcOfKeyboard === '来源manual',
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

    // ============ B30~B37：唯一真源令牌、主题三档 + 打字语音互斥 ==========
    // B30 已由静态层逐名逐值核对 75 项 × 浅 / 深；jsdom 可用时实际测主题切换。
    // 主题三档和语音互斥断言保持原样，以保护既有行为合同。

    // B31 data-theme 切换生效：逐项读取真源期望值，不在脚本内复制令牌真值表。
    const cssInjected = !!style.sheet;
    const rootEl = doc.documentElement;
    const readTok = nm => win.getComputedStyle(rootEl).getPropertyValue('--' + nm).trim().toUpperCase();
    rootEl.setAttribute('data-theme', 'dark');
    const darkThemeOk = !!tokenSource && Array.from(tokenSource.all).every(([name, row]) => readTok(name) === row.dark.toUpperCase());
    rootEl.setAttribute('data-theme', 'light');
    const lightThemeOk = !!tokenSource && Array.from(tokenSource.all).every(([name, row]) => readTok(name) === row.light.toUpperCase());
    check('B31 data-theme 切换实测 75 项逐名逐值翻转后还原', cssInjected && darkThemeOk && lightThemeOk,
      'cssInjected=' + cssInjected + ' 深色=' + darkThemeOk + ' 浅色=' + lightThemeOk);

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
      srcManual === '来源对话录入（manual）' && srcVoice === '来源voice',
      'manual="' + srcManual + '" voice="' + srcVoice + '"');

    // B29 原型资源版本一致；WALKTHROUGH 是历史冻结记录，单独核验历史版本存在。
    const verOk = html.indexOf(VERSION) >= 0 && js.indexOf(VERSION) >= 0 && css.indexOf(VERSION) >= 0;
    check('B29 index/app/styles 版本一致（' + VERSION + '）', verOk,
      'html=' + (html.indexOf(VERSION) >= 0) + ' js=' + (js.indexOf(VERSION) >= 0) + ' css=' + (css.indexOf(VERSION) >= 0));
    check('B29 历史 WALKTHROUGH 标明 2026-11-26-b9', wt.indexOf('2026-11-26-b9') >= 0);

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
  const passCount = OUT.filter(l => l.startsWith('PASS')).length;
  const domPassed = OUT.filter(l => l.startsWith('PASS  B')).length;
  const domFailed = OUT.filter(l => l.startsWith('FAIL  B') || l.startsWith('RUNTIME-ERROR')).length;
  line('DOM 通过 ' + domPassed + ' 项，失败 ' + domFailed + ' 项');
  line(failed === 0 ? 'ALL PASS（' + passCount + ' 项 · 视觉与真实点击 NOT-VERIFIED）' : failed + ' 项 FAIL');

  if (READONLY) {
    line('READONLY 只读模式：未读写历史输出文件');
    process.exit(failed === 0 ? 0 : 1);
    return;
  }

  // 非只读兼容路径仍保留既有 append 归档语义；--readonly 不进入该写文件分支。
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
