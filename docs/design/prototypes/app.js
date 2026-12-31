/* ============================================================
   CC Helper · Android 对话原型 · 交互逻辑（模拟数据，无真实后端）
   版本 2026-11-26-b9（完整候选，非系统证明）
   模拟边界：无真 NLU / 无真 LLM / 通知为模拟 / 数据为本地 mock /
             无真 ASR、无真录音、无真权限弹窗（语音输入为模拟识别），
   详见 WALKTHROUGH.md。
   ============================================================ */
'use strict';

/* ==================== 工具 ==================== */
const $ = (s, p) => (p || document).querySelector(s);
const $$ = (s, p) => Array.from((p || document).querySelectorAll(s));

function el(tag, cls, text) {
  const n = document.createElement(tag);
  if (cls) n.className = cls;
  if (text !== undefined && text !== null && text !== '') n.textContent = text;
  return n;
}
function svgIcon(id, cls) {
  const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  s.setAttribute('class', 'ic' + (cls ? ' ' + cls : ''));
  const u = document.createElementNS('http://www.w3.org/2000/svg', 'use');
  u.setAttribute('href', '#' + id);
  s.appendChild(u);
  return s;
}
function money(n) { return '¥' + n.toFixed(2); }
function esc(s) { return String(s); }

let toastTimer = null;
function toast(msg) {
  const t = $('#toast');
  t.textContent = msg;
  t.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.remove('show'), 1900);
}

/* ==================== 演示状态 ==================== */
let TODAY = '2026-11-26';
const state = {
  scenario: 'normal',        // normal | nokey | offline | notify
  briefingFail: false,        // 简报「待办」块读取失败演示（PRO-AC-10）
  todoReadFail: false,       // 数据中心·待办读取失败（AUX-AC-10）
  weightEmpty: false,        // 数据中心·体重空态演示
  unit: 'kg',
  threshold: 7,
  heightCm: 170,
  unread: 0,
  olderLoaded: 0,            // 已加载的更早消息批次
  processing: false,
  queue: [],
  dcPrev: 'chat',            // 详情页返回目标
  navFrom: { list: 'dc', detail: 'list' },
  recording: false,          // 语音输入：按住中
  theme: 'system',           // 主题三档：light | dark | system（默认跟随系统，AD-012⑥）
  systemDark: false,         // 演示件：模拟系统深浅色（演示面板「系统深色」开关）
  inputVia: '',              // 输入框内容来源：'' 空 | manual 手打 | voice 语音稿
};

/* ==================== 模拟数据（mock） ==================== */
const DAY = 86400000;
function daysTo(expiry) { return Math.round((Date.parse(expiry) - Date.parse(TODAY)) / DAY); }

const DB = {
  items: [
    { id: 'it1', name: '牛奶', cat: '冷藏', prod: '2026-11-15', shelf: '6 个月', expiry: '2027-05-15', src: '对话录入（manual）' },
    { id: 'it2', name: '牛奶', cat: '常温', prod: '2026-08-24', shelf: '3 个月', expiry: '2026-11-24', src: '手填（manual）' },
    { id: 'it3', name: '牛奶', cat: '冷藏', prod: '2026-10-30', shelf: '20 天', expiry: '2026-11-19', ack: true, src: '手填（manual）' },
    { id: 'it4', name: '面包', cat: '烘焙', prod: '2026-11-20', shelf: '2 天', expiry: '2026-11-21', src: '手填（manual）' },
    { id: 'it5', name: '豆腐', cat: '冷藏', prod: '2026-11-18', shelf: '9 天', expiry: '2026-11-27', src: '手填（manual）' },
    { id: 'it6', name: '酸奶', cat: '冷藏', prod: '2026-11-02', shelf: '17 天', expiry: '2026-11-19', ack: true, src: '语音（voice）' },
    { id: 'it7', name: '酱油', cat: '调味', prod: '2026-05-15', shelf: '12 个月', expiry: '2027-05-15', src: '手填（manual）' },
    { id: 'it8', name: '鸡蛋', cat: '冷藏', prod: '2026-11-13', shelf: '22 天', expiry: '2026-12-05', src: '手填（manual）' },
    { id: 'it9', name: '大米', cat: '常温', prod: '2026-06-01', shelf: '10 个月', expiry: '2027-03-01', src: '手填（manual）' },
    { id: 'it10', name: '面粉', cat: '常温', prod: '2026-06-11', shelf: '12 个月', expiry: '2027-06-11', src: '手填（manual）' },
    { id: 'it11', name: '牙膏', cat: '美妆', prod: '2026-07-20', shelf: '6 个月', expiry: '2027-01-20', src: '手填（manual）' },
    { id: 'it12', name: '创可贴', cat: '药品', prod: '2026-05-01', shelf: '24 个月', expiry: '2028-05-01', src: '手填（manual）' },
    { id: 'it13', name: '番茄酱', cat: '调味', prod: '2026-04-12', shelf: '18 个月', expiry: '2027-10-12', src: '手填（manual）' },
    { id: 'it14', name: '黄油', cat: '冷藏', prod: '2026-09-15', shelf: '3 个月', expiry: '2026-12-15', src: '手填（manual）' },
    { id: 'it15', name: '燕麦片', cat: '常温', prod: '2026-08-30', shelf: '12 个月', expiry: '2027-08-30', src: '手填（manual）' },
    { id: 'it16', name: '洗发水', cat: '美妆', prod: '2026-06-18', shelf: '9 个月', expiry: '2027-03-18', src: '手填（manual）' },
    { id: 'it17', name: '维生素 C', cat: '药品', prod: '2026-07-07', shelf: '12 个月', expiry: '2027-07-07', src: '手填（manual）' },
    { id: 'it18', name: '芝麻油', cat: '调味', prod: '2026-09-19', shelf: '12 个月', expiry: '2027-09-19', src: '手填（manual）' },
    { id: 'it19', name: '冷冻水饺', cat: '冷藏', prod: '2026-10-05', shelf: '3 个月', expiry: '2027-01-05', src: '手填（manual）' },
    { id: 'it20', name: '蜂蜜', cat: '常温', prod: '2025-11-21', shelf: '24 个月', expiry: '2027-11-21', src: '手填（manual）' },
    { id: 'it21', name: '咖啡豆', cat: '常温', prod: '2026-03-02', shelf: '6 个月', expiry: '2026-09-02', handled: true, src: '手填（manual）' },
    { id: 'it22', name: '卫生纸', cat: '常温', prod: '2026-05-30', shelf: '18 个月', expiry: '2027-05-30', src: '手填（manual）' },
    { id: 'it23', name: '奶酪', cat: '冷藏', prod: '2026-10-20', shelf: '2 个月', expiry: '2026-12-20', src: '手填（manual）' },
    { id: 'it24', name: '苹果', cat: '冷藏', prod: '2026-11-14', shelf: '15 天', expiry: '2026-11-29', src: '手填（manual）' },
    { id: 'it25', name: '午餐肉', cat: '常温', prod: '2026-10-10', shelf: '12 个月', expiry: '2027-10-10', src: '手填（manual）' },
    { id: 'it26', name: '绿茶', cat: '常温', prod: '2026-05-28', shelf: '9 个月', expiry: '2027-02-28', src: '手填（manual）' },
  ],
  ledger: [
    { id: 'lg1', date: '2026-11-21', cat: '餐饮', title: '午餐', amt: 35.0, dir: 'out', src: '对话录入（manual）' },
    { id: 'lg2', date: '2026-11-20', cat: '餐饮', title: '晚餐', amt: 58.0, dir: 'out', src: '手填（manual）' },
    { id: 'lg3', date: '2026-11-20', cat: '生鲜', title: '水果', amt: 32.5, dir: 'out', src: '语音（voice）' },
    { id: 'lg4', date: '2026-11-19', cat: '交通', title: '地铁', amt: 6.0, dir: 'out', src: '对话录入（manual）' },
    { id: 'lg5', date: '2026-11-19', cat: '餐饮', title: '咖啡', amt: 18.0, dir: 'out', src: '手填（manual）' },
    { id: 'lg6', date: '2026-11-19', cat: '日用', title: '电商日用', amt: 89.9, dir: 'out', edited: true, src: '手填（manual）' },
    { id: 'lg7', date: '2026-11-18', cat: '居住', title: '房租', amt: 2600.0, dir: 'out', src: '手填（manual）' },
    { id: 'lg8', date: '2026-11-17', cat: '交通', title: '打车', amt: 23.7, dir: 'out', src: '语音（voice）' },
    { id: 'lg9', date: '2026-11-16', cat: '通讯', title: '话费', amt: 50.0, dir: 'out', src: '手填（manual）' },
    { id: 'lg10', date: '2026-11-15', cat: '工资', title: '工资', amt: 8500.0, dir: 'in', src: '手填（manual）' },
    { id: 'lg11', date: '2026-11-14', cat: '餐饮', title: '面包', amt: 12.0, dir: 'out', src: '手填（manual）' },
    { id: 'lg12', date: '2026-11-13', cat: '文教', title: '书店', amt: 45.8, dir: 'out', src: '手填（manual）' },
    { id: 'lg13', date: '2026-10-30', cat: '餐饮', title: '聚餐', amt: 132.5, dir: 'out', src: '手填（manual）' },
    { id: 'lg14', date: '2026-10-28', cat: '餐饮', title: '外卖', amt: 88.8, dir: 'out', src: '手填（manual）' },
    { id: 'lg15', date: '2026-10-26', cat: '交通', title: '加油', amt: 45.0, dir: 'out', src: '手填（manual）' },
    { id: 'lg16', date: '2026-10-24', cat: '生鲜', title: '买菜', amt: 156.2, dir: 'out', src: '手填（manual）' },
    { id: 'lg17', date: '2026-10-20', cat: '日用', title: '日用品', amt: 203.4, dir: 'out', src: '手填（manual）' },
    { id: 'lg18', date: '2026-10-16', cat: '文教', title: '书本', amt: 89.9, dir: 'out', src: '手填（manual）' },
    { id: 'lg19', date: '2026-10-12', cat: '通讯', title: '流量包', amt: 50.0, dir: 'out', src: '手填（manual）' },
    { id: 'lg20', date: '2026-10-08', cat: '居住', title: '合租分摊', amt: 1076.5, dir: 'out', src: '手填（manual）' },
  ],
  todos: [
    { id: 'td1', title: '交周报', seg: 'today', due: '2026-11-21', repeat: '每周', src: '对话录入（manual）' },
    { id: 'td2', title: '续签房租合同', seg: 'today', due: '2026-11-18', overdue: true, repeat: '不重复', src: '手填（manual）' },
    { id: 'td3', title: '买生日礼物', seg: 'later', due: '2026-11-28', repeat: '不重复', src: '手填（manual）' },
    { id: 'td4', title: '体检预约', seg: 'later', due: '2026-12-05', repeat: '不重复', src: '手填（manual）' },
    { id: 'td5', title: '还信用卡', seg: 'later', due: '2026-11-25', repeat: '每月', src: '手填（manual）' },
    { id: 'td6', title: '交物业费', seg: 'done', due: '2026-11-20', repeat: '不重复', doneAt: '2026-11-20', src: '手填（manual）' },
    { id: 'td7', title: '预约牙医', seg: 'done', due: '2026-11-19', repeat: '不重复', doneAt: '2026-11-19', src: '对话录入（manual）' },
    { id: 'td8', title: '寄快递', seg: 'done', due: '2026-11-21', repeat: '不重复', doneAt: '2026-11-21', src: '手填（manual）' },
  ],
  weight: [
    { id: 'w1', date: '2026-11-21', time: '12:40', kg: 67.5, src: '对话录入（manual）' },
    { id: 'w2', date: '2026-11-19', time: '08:10', kg: 67.2, src: '手填（manual）' },
    { id: 'w3', date: '2026-11-16', time: '07:55', kg: 66.9, src: '语音（voice）' },
    { id: 'w4', date: '2026-11-12', time: '08:02', kg: 67.4, src: '手填（manual）' },
    { id: 'w5', date: '2026-11-05', time: '07:48', kg: 67.6, src: '手填（manual）' },
  ],
};

/* 派生统计（口径沿 project F9.3；agent 不自算，卡片为数字权威） */
function itemStats() {
  const act = DB.items.filter(i => !i.handled);
  const expired = act.filter(i => daysTo(i.expiry) < 0).length;
  const expiring = act.filter(i => daysTo(i.expiry) >= 0 && daysTo(i.expiry) <= state.threshold).length;
  return { expired, expiring, managed: act.length };
}
function todayLedger() {
  const rows = DB.ledger.filter(l => l.date === TODAY);
  const out = rows.filter(l => l.dir === 'out').reduce((s, l) => s + l.amt, 0);
  const inn = rows.filter(l => l.dir === 'in').reduce((s, l) => s + l.amt, 0);
  return { out, inn, n: rows.length };
}
function monthLedger(ym) {
  const rows = DB.ledger.filter(l => l.date.startsWith(ym));
  const out = rows.filter(l => l.dir === 'out').reduce((s, l) => s + l.amt, 0);
  const inn = rows.filter(l => l.dir === 'in').reduce((s, l) => s + l.amt, 0);
  return { out, inn, n: rows.length, nOut: rows.filter(l => l.dir === 'out').length, nIn: rows.filter(l => l.dir === 'in').length };
}
function lastWeight(beforeToday) {
  const rows = DB.weight.filter(w => beforeToday ? w.date < TODAY : true);
  return rows.length ? rows[0] : null;
}
function weightDisp(kg) {
  if (state.unit === 'jin') return (kg * 2).toFixed(1) + ' 斤';
  if (state.unit === 'lb') return (kg * 2.2046).toFixed(1) + ' lb';
  return kg.toFixed(1) + ' kg';
}
function fmtDays(d) {
  if (d < 0) return '已过期 ' + Math.abs(d) + ' 天';
  if (d === 0) return '今天到期';
  return '还剩 ' + d + ' 天';
}
function daysTone(d) { return d < 0 ? 'danger' : (d <= state.threshold ? 'warn' : 'ok'); }
function fmtKeyMask() { return state.scenario === 'nokey' ? null : '已配置（合成模拟）'; }

/* ==================== 主题三档（AD-012⑥ · design-spec §7.3） ====================
   三档：浅色 / 深色 / 跟随系统；默认跟随系统；选中即生效（即时重绘当前界面，不重建导航栈、不丢草稿与滚动位置）。
   三档由应用层解析成一个结果写到根节点 data-theme，组件只感知最终主题（不写 prefers-color-scheme 自动切换）。
   「跟随系统」需要系统深浅色配置 → 原型用演示面板「系统深色」开关模拟（演示件，非产品 UI）。 */
const THEME_LABELS = { light: '浅色', dark: '深色', system: '跟随系统' };
function resolveTheme() {
  if (state.theme === 'dark') return 'dark';
  if (state.theme === 'light') return 'light';
  return state.systemDark ? 'dark' : 'light';   // 跟随系统
}
function applyTheme() {
  document.documentElement.setAttribute('data-theme', resolveTheme());
  refreshSettingsValues();
  if (typeof sim !== 'undefined') { recomputeWidget(); if ($('#view-system')?.classList.contains('active')) renderSystem(); }
}

/* ==================== 视图切换 ==================== */
function showView(id) {
  $$('.view').forEach(v => v.classList.toggle('active', v.id === id));
  if (id === 'view-dc') renderDCHome();
}
function gotoChat(focus) {
  showView('view-chat');
  if (focus) setTimeout(() => $('#chat-input').focus(), 60);
}

/* ==================== 消息渲染 ==================== */
const MODULES = {
  item: { name: '物品', icon: 'i-box', cls: 'mb1' },
  kit: { name: '小工具', icon: 'i-calc', cls: 'mb2' },
  weight: { name: '体重', icon: 'i-scale', cls: 'mb3' },
  ledger: { name: '记账', icon: 'i-wallet', cls: 'mb4' },
  todo: { name: '待办', icon: 'i-cal', cls: 'mb5' },
};

let messages = [];      // 当前渲染的消息对象
let msgSeq = 0;

function modBadge(mod) {
  const m = MODULES[mod];
  const b = el('span', 'mod-badge ' + m.cls);
  b.appendChild(svgIcon(m.icon));
  return b;
}
function statusPill(kind, label) {
  return el('span', 'pill ' + kind, label);
}
function kvRow(k, v, isNum) {
  const r = el('div', 'kv');
  r.appendChild(el('span', 'k', k));
  const val = el('span', 'v' + (isNum ? ' num' : ''), v);
  r.appendChild(val);
  return r;
}

/* 结果卡片（含查询/kit/失败等变体的公共骨架） */
function buildResultCard(c) {
  const card = el('div', 'card' + (c.failed ? ' failed' : ''));
  card.dataset.mid = c.mid || '';

  const head = el('div', 'card-head');
  const mleft = el('div', '');
  mleft.style.display = 'flex';
  mleft.style.alignItems = 'center';
  mleft.style.gap = '8px';
  mleft.appendChild(modBadge(c.mod));
  mleft.appendChild(el('span', 'mod-name', MODULES[c.mod].name));
  head.appendChild(mleft);
  const pr = el('div', '');
  pr.style.display = 'flex';
  pr.style.alignItems = 'center';
  pr.appendChild(statusPill(c.failed ? 'fail' : (c.status || 'ok'), c.failed ? '失败' : (c.statusLabel || '成功')));
  if (c.edited) pr.appendChild(statusPill('mini', '已修改'));
  head.appendChild(pr);
  card.appendChild(head);

  if (c.sum) card.appendChild(el('div', 'sum', c.sum));

  if (c.rows) {
    // 查询类：条目行
    const wrap = el('div', 'qrows');
    c.rows.forEach(r => {
      const row = el('button', 'qrow');
      row.type = 'button';
      row.appendChild(el('span', 'qname', r.name));
      row.appendChild(el('span', 'tag', r.cat));
      const v = el('span', 'qval ' + r.tone + ' num', r.val);
      row.appendChild(v);
      row.addEventListener('click', () => openDetail(c.mod, r.id, 'chat'));
      wrap.appendChild(row);
    });
    card.appendChild(wrap);
    if (c.pageHint) card.appendChild(el('div', 'page-hint', c.pageHint));
  } else if (c.fields) {
    const allFields = c.fields.concat(c.more || []);
    const shown = allFields.slice(0, 3);
    const rest = allFields.slice(3);
    shown.forEach(f => card.appendChild(kvRow(f.k, f.v, f.num)));
    if (rest.length) {
      const more = el('div', '');
      more.hidden = true;
      rest.forEach(f => more.appendChild(kvRow(f.k, f.v, f.num)));
      card.appendChild(more);
      const ex = el('button', 'expand');
      ex.type = 'button';
      ex.appendChild(el('span', '', '展开全部字段'));
      ex.appendChild(svgIcon('i-chevd'));
      ex.addEventListener('click', () => {
        more.hidden = !more.hidden;
        ex.classList.toggle('open', !more.hidden);
        ex.firstChild.textContent = more.hidden ? '展开全部字段' : '收起字段';
      });
      card.appendChild(ex);
    }
  }
  if (c.disclose) card.appendChild(el('div', 'disclose', c.disclose));
  if (c.failed && c.reason) card.appendChild(el('div', 'reason', c.reason));

  if (c.actions && c.actions.length) {
    const acts = el('div', 'actions');
    c.actions.forEach(a => {
      const b = el('button', 'act' + (a.danger ? ' danger' : '') + (a.sub ? ' sub' : ''), a.label);
      b.type = 'button';
      b.addEventListener('click', a.fn);
      acts.appendChild(b);
    });
    card.appendChild(acts);
  }
  return card;
}

/* 今日简报卡（方案 A · 进入播报） */
function buildBriefingCard() {
  const card = el('div', 'card');
  card.id = 'card-briefing';
  const head = el('div', 'brief-head');
  head.appendChild(el('span', 'brief-title', '今日简报'));
  head.appendChild(el('span', 'brief-date num', TODAY));
  card.appendChild(head);

  const grid = el('div', 'brief-grid');
  const st = itemStats();

  const b1 = el('div', 'bblock');
  b1.appendChild(el('div', 'bt', '物品'));
  [['已过期', st.expired, 'danger'], ['即将到期', st.expiring, 'warn'], ['管理中', st.managed, 'ok']].forEach(([lab, n, tone]) => {
    const r = el('div', 'brow');
    r.appendChild(el('span', 'bl', lab));
    const bn = el('span', 'bn num ' + tone, String(n));
    r.appendChild(bn);
    b1.appendChild(r);
  });

  const b2 = el('div', 'bblock');
  b2.appendChild(el('div', 'bt', '今日记账'));
  const tl = todayLedger();
  b2.appendChild(el('div', 'bmain num', '支出 ' + money(tl.out)));
  b2.appendChild(el('div', 'bsub num', '收入 ' + money(tl.inn) + ' · 共 ' + tl.n + ' 笔'));

  const b3 = el('div', 'bblock');
  b3.appendChild(el('div', 'bt', '待办'));
  if (state.briefingFail || sim.readFail.has('todo')) {
    b3.appendChild(el('div', 'bfail', '读取失败'));
    b3.appendChild(el('div', 'bsub', '待办数据暂不可用，其余数据正常'));
  } else {
    const counts = todoCounts();
    const r1 = el('div', 'brow');
    r1.appendChild(el('span', 'bl', '今日到期'));
    r1.appendChild(el('span', 'bn num', String(counts.today)));
    b3.appendChild(r1);
    const r2 = el('div', 'brow');
    r2.appendChild(el('span', 'bl', '已逾期'));
    r2.appendChild(el('span', 'bn num', String(counts.overdue)));
    b3.appendChild(r2);
  }

  const b4 = el('div', 'bblock');
  b4.appendChild(el('div', 'bt', '体重'));
  const lw = lastWeight(true);           // 简报口径：播报时点取「上次」
  if (lw) {
    const prev = DB.weight.filter(w => w.date < TODAY)[1];
    b4.appendChild(el('div', 'bmain num', '上次 ' + lw.kg.toFixed(1) + ' kg（' + lw.date.slice(5) + '）'));
    if (prev) b4.appendChild(el('div', 'bsub num', '较上次 ' + (lw.kg - prev.kg >= 0 ? '+' : '') + (lw.kg - prev.kg).toFixed(1)));
  } else {
    b4.appendChild(el('div', 'bsub', '还没有体重记录'));
  }

  grid.appendChild(b1); grid.appendChild(b2); grid.appendChild(b3); grid.appendChild(b4);
  card.appendChild(grid);
  card.appendChild(el('div', 'brief-foot', '可以问我：哪几件快到期 / 今天花了多少'));
  return card;
}

/* 确认流卡片 */
function buildConfirmCard(c) {
  c.status = c.status || 'pending';
  const card = el('div', 'card');
  card.dataset.mid = c.mid;
  const head = el('div', 'card-head');
  const mleft = el('div', '');
  mleft.style.display = 'flex'; mleft.style.alignItems = 'center'; mleft.style.gap = '8px';
  mleft.appendChild(modBadge(c.mod));
  mleft.appendChild(el('span', 'mod-name', MODULES[c.mod].name));
  head.appendChild(mleft);
  const pillHost = el('div', '');
  pillHost.appendChild(statusPill(c.status === 'pending' ? 'warn' : (c.status === 'done' ? 'ok' : ''), c.status === 'pending' ? '待确认' : (c.status === 'done' ? '成功' : '已取消')));
  head.appendChild(pillHost);
  card.appendChild(head);

  if (c.status === 'pending') {
    card.appendChild(el('div', 'confirm-q', c.q));
    if (c.scope) card.appendChild(el('div', 'confirm-scope', c.scope));
    if (c.irreversible) card.appendChild(el('div', 'irreversible', c.irreversible));
    const acts = el('div', 'confirm-acts');
    const dangerCls = c.destructive ? 'btn-danger-line' : 'btn-primary-line';
    const ok = el('button', dangerCls, c.okLabel || '确认执行');
    ok.type = 'button';
    ok.addEventListener('click', () => c.onOk(card));
    const cancel = el('button', 'btn-cancel-txt', '取消');
    cancel.type = 'button';
    cancel.addEventListener('click', () => c.onCancel(card));
    acts.appendChild(cancel); acts.appendChild(ok);
    card.appendChild(acts);
  } else if (c.status === 'cancel') {
    card.appendChild(el('div', 'confirm-q', c.q));
    card.appendChild(el('div', 'confirm-scope', '未执行，数据保持原样。'));
  }
  return card;
}

/* 多候选选择卡 */
function buildMultiCard(c) {
  const card = el('div', 'card');
  card.dataset.mid = c.mid;
  const head = el('div', 'card-head');
  const mleft = el('div', '');
  mleft.style.display = 'flex'; mleft.style.alignItems = 'center'; mleft.style.gap = '8px';
  mleft.appendChild(modBadge(c.mod));
  mleft.appendChild(el('span', 'mod-name', MODULES[c.mod].name));
  head.appendChild(mleft);
  head.appendChild(el('span', 'pill', '待选择'));
  card.appendChild(head);
  card.appendChild(el('div', 'sum', c.sum));

  const wrap = el('div', 'crows');
  let sel = null;
  c.rows.forEach((r, i) => {
    const row = el('button', 'crow');
    row.type = 'button';
    const ico = el('span', 'cico');
    ico.appendChild(svgIcon('i-check'));
    const main = el('div', 'cmain');
    main.appendChild(el('div', 'ct', r.title));
    main.appendChild(el('div', 'cd num', r.desc));
    row.appendChild(ico); row.appendChild(main);
    row.addEventListener('click', () => {
      sel = i;
      $$('.crow', wrap).forEach(x => x.classList.remove('sel'));
      row.classList.add('sel');
      okBtn.hidden = false;
    });
    wrap.appendChild(row);
  });
  card.appendChild(wrap);
  card.appendChild(el('div', 'cand-hint', c.hint || '选一件再确定，也可以直接用文字回答名称和到期日'));
  const acts = el('div', 'actions');
  const okBtn = el('button', 'act danger', c.okLabel || '确定');
  okBtn.type = 'button';
  okBtn.hidden = true;
  okBtn.addEventListener('click', () => {
    if (sel === null) { toast('先选一件'); return; }
    c.onOk(c.rows[sel]);
  });
  acts.appendChild(okBtn);
  card.appendChild(acts);
  return card;
}

/* 单条消息（气泡 / 卡片） */
function buildMessage(m) {
  const wrap = el('div', 'msg ' + (m.side === 'u' ? 'user' : 'agent'));
  wrap.dataset.mid = m.mid;

  if (m.side === 'a' && m.showAvatar) {
    const mrow = el('div', 'mrow');
    const av = el('span', 'avatar');
    av.appendChild(svgIcon('i-bell'));
    av.setAttribute('aria-label', 'CC Helper');
    mrow.appendChild(av);
    const col = el('div', '');
    col.style.display = 'flex';
    col.style.flexDirection = 'column';
    col.style.gap = '8px';
    col.style.maxWidth = '100%';
    col.style.width = '100%';       // D-02：撑满可用内容宽，卡片不再随内容 shrink-to-fit
    col.style.boxSizing = 'border-box';
    m.contentNodes.forEach(n => col.appendChild(n));
    mrow.appendChild(col);
    wrap.appendChild(mrow);
  } else if (m.side === 'a') {
    const mrow = el('div', 'mrow');
    const sp = el('span', '');
    sp.style.width = '28px';
    sp.style.flex = '0 0 auto';
    mrow.appendChild(sp);
    const col = el('div', '');
    col.style.display = 'flex'; col.style.flexDirection = 'column'; col.style.gap = '8px'; col.style.maxWidth = '100%';
    col.style.width = '100%'; col.style.boxSizing = 'border-box';   // D-02：同上
    m.contentNodes.forEach(n => col.appendChild(n));
    mrow.appendChild(col);
    wrap.appendChild(mrow);
  } else {
    const fw = el('div', 'failwrap');
    const bub = el('div', 'bubble', m.text);
    fw.appendChild(bub);
    if (m.fail) {
      const ico = el('span', 'failico');
      ico.appendChild(svgIcon('i-alert'));
      fw.appendChild(ico);
    }
    m.contentNodes = [fw];
    wrap.appendChild(fw);
    if (m.fail && !m.abandoned) {
      const acts = el('div', 'failacts');
      const retry = el('button', '', '重试');
      retry.type = 'button';
      retry.addEventListener('click', () => retryMessage(m));
      const giveup = el('button', 'giveup', '放弃');
      giveup.type = 'button';
      giveup.addEventListener('click', () => abandonMessage(m));
      acts.appendChild(retry); acts.appendChild(giveup);
      wrap.appendChild(acts);
    }
    if (m.abandoned) {
      wrap.appendChild(el('span', 'abandon-pill', '已放弃'));
    }
    if (m.queued) {
      const q = el('span', 'queue-pill', '排队中');
      q.dataset.qpill = '1';
      wrap.appendChild(q);
    }
  }

  if (m.showTs) wrap.appendChild(el('span', 'ts num', m.t));
  m.el = wrap;
  return wrap;
}

function textNode(text) { return el('div', 'bubble', text); }

/* 消息对象工厂 */
function agentMsg(t, parts, opts) {
  return Object.assign({
    mid: 'm' + (++msgSeq),
    side: 'a',
    t,
    showTs: true,
    showAvatar: true,
    contentNodes: parts,
  }, opts || {});
}
function userMsg(t, opts) {
  return Object.assign({
    mid: 'm' + (++msgSeq),
    side: 'u',
    t,
    showTs: true,
    text: t,
    contentNodes: [],
  }, opts || {});
}

/* ==================== 消息流渲染 ==================== */
const flow = () => $('#msg-flow');

function appendMessage(m) {
  // 时间戳/头像分组：与上一条同侧同分钟则合并
  const prev = messages[messages.length - 1];
  if (prev) {
    if (prev.side === m.side && prev.t === m.t) { m.showTs = false; }
    if (m.side === 'a' && prev.side === 'a') { m.showAvatar = false; }
  }
  messages.push(m);
  const node = buildMessage(m);
  flow().appendChild(node);
  return node;
}

function rebuildFlow() {
  flow().innerHTML = '';
  messages.forEach(m => flow().appendChild(buildMessage(m)));
  scrollToBottom(false);
}

function nearBottom() {
  const f = flow();
  // 修订4·AD-028：停靠条占位时把其高度计回距离，“离底80才出现”的阈值口径不变
  const dock = $('#fab-dock');
  const dockH = dock && !dock.hidden ? dock.offsetHeight : 0;
  return f.scrollHeight - f.scrollTop - f.clientHeight + dockH < 80;
}
function scrollToBottom(smooth) {
  const f = flow();
  if (typeof f.scrollTo === 'function') {
    f.scrollTo({ top: f.scrollHeight, behavior: smooth ? 'smooth' : 'auto' });
  } else {
    f.scrollTop = f.scrollHeight;
  }
  state.unread = 0;
  updateFab();
}
function updateFab() {
  const fab = $('#fab-latest');
  const badge = $('#fab-badge');
  const dock = $('#fab-dock');
  const show = !nearBottom() && messages.length > 0 && $('#view-chat').classList.contains('active');
  fab.hidden = !show;
  if (dock) dock.hidden = !show; // 修订4·AD-028：停靠条与浮钮同显隐，占位即净空带
  if (state.unread > 0) {
    badge.hidden = false;
    badge.textContent = state.unread > 9 ? '9+' : String(state.unread);
  } else {
    badge.hidden = true;
  }
}

/* 进行中指示 */
let procEl = null;
function showProcessing() {
  hideProcessing();
  procEl = el('div', 'msg agent');
  const host = el('div', '');
  host.style.display = 'flex';
  host.style.marginLeft = '36px';
  const p = el('div', 'processing');
  p.setAttribute('aria-label', '正在处理');
  p.appendChild(el('span', 'dot'));
  p.appendChild(el('span', 'dot'));
  p.appendChild(el('span', 'dot'));
  p.appendChild(el('span', 'ptxt', '正在处理…'));
  host.appendChild(p);
  procEl.appendChild(host);
  flow().appendChild(procEl);
}
function hideProcessing() {
  if (procEl && procEl.parentNode) procEl.parentNode.removeChild(procEl);
  procEl = null;
}

/* ==================== 对话引擎（规则模式演示） ==================== */
function nowT() {
  return sim.now.slice(11, 16);
}

function appendAgent(text, cards, t) {
  const nodes = [];
  if (text) nodes.push(textNode(text));
  (cards || []).forEach(c => {
    if (typeof c === 'string') {
      if (c === 'multi-milk') nodes.push(buildMultiMilk());
      else if (c === 'query-week') nodes.push(buildResultCard(cardQueryWeek(false)));
      else if (c === 'query-week-2') nodes.push(buildResultCard(cardQueryWeek(true)));
    } else if (c && c.nodeType) {
      nodes.push(c);                       // 已构建好的 DOM 卡片
    } else {
      nodes.push(buildResultCard(normalizeActions(c)));
    }
  });
  const m = agentMsg(t || nowT(), nodes);
  appendMessage(m);
  if (!nearBottom()) state.unread += 1;
  scrollToBottomIfNeeded();
  return m;
}
function scrollToBottomIfNeeded() {
  const f = flow();
  if (f.scrollHeight - f.scrollTop - f.clientHeight < 400) scrollToBottom(true);
  updateFab();
}
function normalizeActions(c) {
  if (!c.actions) return c;
  const map = {
    'view-weight': { label: '查看', fn: () => openDetail('weight', DB.weight[0] ? DB.weight[0].id : 'w1', 'chat') },
    'edit': { label: '修改', fn: () => prefillDraft('修改这条记录：') },
    'del': { label: '删除', danger: true, fn: () => toast('演示：删除走确认卡流程（参考「把牛奶删了」流程）') },
  };
  c.actions = c.actions.map(a => typeof a === 'string' ? map[a] : a);
  return c;
}

/* ==================== 发送 / 失败 / 排队 ==================== */
function prefillDraft(text) {
  showView('view-chat');
  const input = $('#chat-input');
  input.value = text;
  delete input.dataset.vsrc;   // 手填/详情页回对话的草稿不继承语音来源标记
  state.inputVia = 'manual';    // 新草稿属手打通道 → 语音钮置灰（AD-012⑬ ①）
  updateVoiceState();
  input.focus();
  updateSendState();
  toast('已填入输入框，未自动发送');
}

function sendCurrent() {
  const input = $('#chat-input');
  const text = input.value.trim();
  if (!text) return;
  if (countLen(input.value) > 2000) return;
  const via = input.dataset.vsrc === 'voice' ? 'voice' : 'manual';   // 来源按发起通道判定：编辑不改标（CHAT-AC-29）
  input.value = '';
  delete input.dataset.vsrc;
  state.inputVia = '';         // 发送后回到空态 → 语音钮解锁
  autoGrow();
  updateSendState();
  updateVoiceState();
  sendText(text, { via });
}

function sendText(text, opts) {
  const via = (opts && opts.via) || 'manual';
  const m = userMsg(nowT(), { text });
  m.via = via;
  if (state.processing) m.queued = true;
  appendMessage(m);
  scrollToBottom(true);


  if (m.queued) { state.queue.push(m); return; }
  processMessage(m);
}

function processMessage(m) {
  state.processing = true;
  removeQueuePill(m);
  showProcessing();
  scrollToBottomIfNeeded();
  setTimeout(() => {
    hideProcessing();
    state.processing = false;
    const parts = replyEngine(m.text, m.via);
    let fullText = '';
    const cards = [];
    parts.forEach(p => {
      if (p.text) {
        if (fullText) fullText += '\n';
        fullText += p.text;
      }
      if (p.card) cards.push(p.card);
    });
    // 文本一条 + 卡片逐条
    if (fullText) appendAgent(fullText, [], nowT());
    cards.forEach(c => appendAgent('', [c], nowT()));
    updateFab();
    if (state.queue.length) {
      const next = state.queue.shift();
      processMessage(next);
    }
  }, 1500);
}

function removeQueuePill(m) {
  m.queued = false;
  if (m.el) {
    const pill = m.el.querySelector('[data-qpill]');
    if (pill) pill.remove();
  }
}
function retryMessage(m) {
  if (state.scenario === 'offline') {
    toast('仍连接不上，已保留这条消息');
    return;
  }
  m.fail = false;
  rerenderMessage(m);
  processMessage(m);
}
function abandonMessage(m) {
  m.abandoned = true;
  rerenderMessage(m);
}
function rerenderMessage(m) {
  if (!m.el) return;
  const old = m.el;
  const node = buildMessage(m);   // 注意：buildMessage 会更新 m.el 指向新节点
  old.replaceWith(node);
}

/* ==================== 长按复制（CHAT-AC-18） ==================== */
function copyText(t) {
  if (navigator.clipboard && navigator.clipboard.writeText) {
    navigator.clipboard.writeText(t).then(() => toast('已复制'), () => toast('已复制（演示）'));
  } else {
    toast('已复制（演示）');
  }
}
function messagePlainText(m) {
  if (m.side === 'u') return m.text;
  let out = '';
  if (m.contentNodes) {
    m.contentNodes.forEach(n => {
      if (n.classList && n.classList.contains('bubble') && n.textContent) out += n.textContent + '\n';
      if (n.classList && n.classList.contains('card')) {
        const sum = n.querySelector('.sum');
        if (sum) out += sum.textContent + '\n';
        $$('.kv', n).forEach(kv => { out += kv.querySelector('.k').textContent + '：' + kv.querySelector('.v').textContent + '\n'; });
      }
    });
  }
  return out.trim();
}
function openCopySheet(m) {
  const txt = messagePlainText(m);
  openSheet('复制', [{ icon: 'i-copy', label: '复制文本', desc: txt.slice(0, 40) + (txt.length > 40 ? '…' : ''), fn: () => copyText(txt) }]);
}

/* ==================== 弹层：对话框 / 底部 sheet ==================== */
function closeOverlay() {
  const root = $('#overlay-root');
  root.innerHTML = '';
}
function openDialog(opts) {
  const root = $('#overlay-root');
  root.innerHTML = '';
  const mask = el('div', 'mask');
  const dlg = el('div', 'dialog');
  dlg.setAttribute('role', 'dialog');
  dlg.appendChild(el('div', 'dt', opts.title));
  if (opts.body) {
    const b = el('div', 'db');
    opts.body.forEach(line => {
      const p = el('p');
      p.appendChild(el('span', '', line));
      b.appendChild(p);
    });
    dlg.appendChild(b);
  }
  let inputEl = null;
  if (opts.input) {
    inputEl = el('input', 'dlg-input');
    inputEl.type = 'text';
    inputEl.placeholder = opts.input.placeholder || '';
    inputEl.value = opts.input.value || '';
    dlg.appendChild(inputEl);
  }
  const radioBox = el('div', 'db');
  if (opts.radios) {
    opts.radios.options.forEach(o => {
      const lab = el('div', 'dlg-radio' + (o.value === opts.radios.value ? ' sel' : ''));
      lab.appendChild(el('span', 'rdot'));
      lab.appendChild(el('span', 'rlab', o.label));
      lab.addEventListener('click', () => {
        $$('.dlg-radio', radioBox).forEach(x => x.classList.remove('sel'));
        lab.classList.add('sel');
        // 选中即生效并关闭（无「确定/取消」，design-spec §3.3 显示组）
        if (opts.radios.onPick) { closeOverlay(); opts.radios.onPick(o.value, o.label); }
      });
      radioBox.appendChild(lab);
    });
    dlg.appendChild(radioBox);
  }
  const grabState = () => ({
    radioIdx: $$('.dlg-radio', radioBox).findIndex(x => x.classList.contains('sel')),
    inputValue: inputEl ? inputEl.value : undefined,
  });
  const acts = el('div', 'dlg-acts');
  const immediate = !!(opts.radios && opts.radios.onPick);   // 选中即生效并关闭 → 无动作行
  if (!immediate) {
    const cancel = el('button', 'btn-cancel-txt', opts.cancelLabel || '取消');
    cancel.type = 'button';
    cancel.addEventListener('click', closeOverlay);
    acts.appendChild(cancel);
  }
  if (!immediate && opts.primary) {
    const b = el('button', 'btn-primary-line', opts.primary.label);
    b.type = 'button';
    b.addEventListener('click', () => { const s = grabState(); closeOverlay(); opts.primary.fn(s.radioIdx, s.inputValue); });
    acts.appendChild(b);
  }
  if (!immediate && opts.danger) {
    const b = el('button', 'btn-danger-line', opts.danger.label);
    b.type = 'button';
    b.addEventListener('click', () => { const s = grabState(); closeOverlay(); opts.danger.fn(s.radioIdx, s.inputValue); });
    acts.appendChild(b);
  }
  if (acts.childNodes.length) dlg.appendChild(acts);
  mask.appendChild(dlg);
  mask.addEventListener('click', e => { if (e.target === mask) closeOverlay(); });
  root.appendChild(mask);
  if (inputEl) inputEl.focus();
}
function openSheet(title, rows, foot) {
  const root = $('#overlay-root');
  root.innerHTML = '';
  const mask = el('div', 'mask bottom');
  const sheet = el('div', 'sheet');
  sheet.setAttribute('role', 'dialog');
  sheet.appendChild(el('div', 'grab'));
  sheet.appendChild(el('div', 'st', title || ''));
  rows.forEach(r => {
    const row = el('button', 'sheet-row');
    row.type = 'button';
    row.appendChild(svgIcon(r.icon));
    const main = el('div', '');
    main.style.flex = '1';
    main.style.minWidth = '0';
    main.appendChild(el('div', 'sl', r.label));
    if (r.desc) main.appendChild(el('div', 'sd', r.desc));
    row.appendChild(main);
    row.addEventListener('click', () => { closeOverlay(); r.fn(); });
    sheet.appendChild(row);
  });
  if (foot) sheet.appendChild(el('div', 'sfoot', foot));
  mask.appendChild(sheet);
  mask.addEventListener('click', e => { if (e.target === mask) closeOverlay(); });
  root.appendChild(mask);
}

/* ==================== 顶栏 / 导航 / 输入区 ==================== */
function wireChat() {
  $('#btn-dc').addEventListener('click', () => showView('view-dc'));
  $('#btn-settings').addEventListener('click', () => showView('view-settings'));

  const pop = $('#menu-pop');
  $('#btn-more').addEventListener('click', e => {
    e.stopPropagation();
    pop.hidden = !pop.hidden;
  });
  document.addEventListener('click', e => {
    if (!pop.hidden && !pop.contains(e.target) && e.target.id !== 'btn-more') pop.hidden = true;
  });
  $('#menu-clear-history').addEventListener('click', () => {
    pop.hidden = true;
    openDialog({
      title: '清空对话历史？',
      body: ['受影响：仅本机对话消息。', '不受影响：六类业务数据完全不变。'],
      danger: { label: '清空对话', fn: () => { buildClearedGuide(); toast('对话已清空，业务数据不受影响'); } },
    });
  });

  $('#fab-latest').addEventListener('click', () => scrollToBottom(true));

  const input = $('#chat-input');
  const sendBtn = $('#send-btn');

  input.addEventListener('input', () => {
    syncInputOrigin();          // 打字与语音互斥：手打文本锁语音、整段清空解锁
    autoGrow(); updateSendState(); updateVoiceState();
  });
  sendBtn.addEventListener('click', sendCurrent);
  wireVoice();
  $$('#quick-bar .qbtn').forEach(b => {
    b.addEventListener('click', () => sendText(b.dataset.q));
  });

  // 上滚加载 + 回到最新钮
  flow().addEventListener('scroll', () => {
    updateFab();
    tryLoadOlder();
  });

  // 长按复制（桌面右键 / 触摸长按）
  const armLongPress = (e) => {
    const msgEl = e.target.closest('.msg');
    if (!msgEl) return;
    const m = messages.find(x => x.el === msgEl);
    if (!m || m.guide) return;
    e.preventDefault();
    openCopySheet(m);
  };
  flow().addEventListener('contextmenu', armLongPress);
  let lpTimer = null;
  flow().addEventListener('touchstart', e => {
    const msgEl = e.target.closest('.msg');
    if (!msgEl) return;
    lpTimer = setTimeout(() => armLongPress(e), 500);
  }, { passive: true });
  flow().addEventListener('touchend', () => clearTimeout(lpTimer));
  flow().addEventListener('touchmove', () => clearTimeout(lpTimer));
}

function countLen(v) { return Array.from(v).length; }
function autoGrow() {
  const input = $('#chat-input');
  input.style.height = 'auto';
  input.style.height = Math.min(120, input.scrollHeight) + 'px';
}
function updateSendState() {
  const input = $('#chat-input');
  const sendBtn = $('#send-btn');
  const len = countLen(input.value);
  const trimmed = input.value.trim();
  const counterRow = $('#counter-row');
  const counter = $('#counter');

  if (len > 2000) {
    counterRow.hidden = false;
    counter.className = 'counter over num';
    counter.textContent = '';
    counter.appendChild(el('span', 'num', len + '/2000'));
    counter.appendChild(el('span', 'overmsg', '超出上限，请精简'));
    sendBtn.disabled = true;
    sendBtn.classList.add('off');
  } else if (len > 1800) {
    counterRow.hidden = false;
    counter.className = 'counter num';
    counter.textContent = len + '/2000';
    sendBtn.disabled = !trimmed;
    sendBtn.classList.toggle('off', !trimmed);
  } else {
    counterRow.hidden = true;
    sendBtn.disabled = !trimmed;
    sendBtn.classList.toggle('off', !trimmed);
  }
}

/* ==================== 语音输入（模拟识别 · AD-011 2026-11-22） ====================
   口径（AD-011）：① 按住说话、松手识别；② 识别文本填入输入框、可编辑后确认发送，不直接发送；
   ③ 依赖密钥+网络——无 key（本地规则模式）与断网时语音不可用，文本输入始终兜底；
   ④ 权限与引擎由选型定——本原型不做真权限弹窗、不做真 ASR、不做真录音。
   本模块只做「按住 → 录音态 → 松手 → 预置演示句填入输入框」，识别结果是固定文案。

   来源口径（2026-11-22 核收裁定 · agent-tools §8 / CHAT-AC-29）：
   **来源按发起通道判定，编辑不改标**——凡经语音钮识别填入的草稿，无论用户是否编辑、
   确认发送后一律记「语音（voice）」；键盘直接输入仍记「对话录入（manual）」。
   （编辑即降 manual 的做法已撤除：编辑确认是语音必经流程，编辑即降则 voice 几乎永不触发。） */
const VOICE_SENTENCES = ['记一笔午餐 35', '我今天 135 斤', '这周有什么到期'];
let voiceIdx = 0;

function voiceAvailable() {
  // AD-011 ③ / AD-012⑬：notify 场景属正常（有密钥可联网）；nokey / offline 能力不可用；
  // 输入框内有手打文本时同样置灰——「能力不可用」与「手打锁语音」任一成立即置灰
  return !voiceUnavailableReason();
}
function voiceUnavailableReason() {
  // 优先级：能力不可用（无 key / 断网）> 手打文本锁（AD-012⑬ ①）——任一成立即置灰
  if (state.scenario === 'nokey') return '未配置密钥，语音不可用';
  if (state.scenario === 'offline') return '网络不通，语音不可用';
  if (state.inputVia === 'manual') return '输入框已有手打文本，语音不可用（整段清空后可再说）';
  return '';
}
/* 打字与语音互斥（AD-012⑬ · design-spec §2.6）
   ① 输入框内有手打文本 → 语音钮置灰不可点；整段清空后恢复可用；
   ② 语音稿在框 → 语音钮保持可用，可再按住重说（覆盖重录，仍记 voice）；
   ③ 整段清空 → 清语音通道标记（再手打=manual、再语音=voice）；部分编辑不改标 voice。 */
function syncInputOrigin() {
  const inp = $('#chat-input');
  const has = inp.value.trim() !== '';
  if (!has) {
    state.inputVia = '';                       // 整段清空 → 回到空态
    delete inp.dataset.vsrc;                  // 清语音通道标记（再手打=manual、再语音=voice）
  } else if (state.inputVia !== 'voice') {
    state.inputVia = 'manual';                // 手打文本 → manual 通道
    delete inp.dataset.vsrc;
  }
  // inputVia==='voice'：语音稿的部分编辑不改标（保持 voice）
}
function updateVoiceState() {
  const btn = $('#voice-btn');
  if (!btn) return;
  const ok = voiceAvailable();
  btn.disabled = !ok;
  btn.classList.toggle('off', !ok);
  btn.classList.remove('rec');
  const label = ok ? '按住说话' : '按住说话（不可用：' + voiceUnavailableReason() + '）';
  btn.setAttribute('aria-label', label);
  btn.setAttribute('title', label);
}
function voiceStart(e) {
  if (!voiceAvailable() || state.recording) return;
  const btn = $('#voice-btn');
  if (e && e.pointerId !== undefined && typeof btn.setPointerCapture === 'function') {
    try { btn.setPointerCapture(e.pointerId); } catch (err) { /* 捕获失败不影响演示 */ }
  }
  state.recording = true;
  $('#inputbar').classList.add('recording');
  $('#voice-hint').hidden = false;
  $('#chat-input').hidden = true;   // 录音态：输入框位置让给「松手结束 · 正在听」提示条
  btn.classList.add('rec');
}
function voiceEnd(cancelled) {
  if (!state.recording) return;
  state.recording = false;
  $('#voice-hint').hidden = true;
  $('#inputbar').classList.remove('recording');
  $('#voice-btn').classList.remove('rec');
  const input = $('#chat-input');
  input.hidden = false;
  if (cancelled) {
    toast('未识别到内容，可再按住说一次，或直接打字');
    return;
  }
  // AD-011 ②：识别文本只填入输入框，不自动发送（可编辑后点发送走既有链路）
  const text = VOICE_SENTENCES[voiceIdx % VOICE_SENTENCES.length];
  voiceIdx++;
  input.value = text;                         // 覆盖重录：直接覆盖原语音稿，不拼接（AD-012⑬ ② / CHAT-AC-32）
  input.dataset.vsrc = 'voice';               // 来源按发起通道判定：语音填入即 voice，用户编辑不改标（CHAT-AC-29）
  state.inputVia = 'voice';
  autoGrow();
  updateSendState();
  updateVoiceState();
  input.focus();
  toast('已识别并填入输入框，可编辑后点发送（未自动发送）');
}
function wireVoice() {
  const btn = $('#voice-btn');
  btn.addEventListener('pointerdown', e => { e.preventDefault(); voiceStart(e); });
  btn.addEventListener('pointerup', e => { e.preventDefault(); voiceEnd(false); });
  btn.addEventListener('pointercancel', () => voiceEnd(true));
  btn.addEventListener('contextmenu', e => e.preventDefault());
  // 键盘等效路径（按住空格/回车＝按住说话），保证不依赖指针
  btn.addEventListener('keydown', e => {
    if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); voiceStart(null); }
  });
  btn.addEventListener('keyup', e => {
    if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); voiceEnd(false); }
  });
  // 指针在按钮外抬起（未拿到 pointerup）时兜底结束
  window.addEventListener('pointerup', () => { if (state.recording) voiceEnd(false); });
  updateVoiceState();
}

/* ==================== 批9共享模拟：所有页面同源，内存态 ==================== */
const VERSION = '2026-11-26-b9';
const sim = {
  now:'2026-11-26T10:00:00.000', zone:'Asia/Shanghai', revision:1, epoch:1,
  key:true, online:true, readFail:new Set(), writeFail:false, permission:true, exact:true, background:true, crossDay:false,
  globalMode:'default', globalSound:'silent', todoOn:true, provider:'模型服务商 A（合成目标）', explained:new Set(), noteRequests:0,
  notificationResult:'ok', notifications:[], widget:null, widgetOld:false, scene:'normal', trendVariant:'normal', widgetSize:'standard', id:100,
};
const DOMAIN={item:'items',ledger:'ledger',todo:'todos',weight:'weight',notes:'notes',habits:'habits'};
Object.assign(MODULES,{notes:{name:'笔记',icon:'i-doc',cls:'mb-notes'},habits:{name:'习惯',icon:'i-cal',cls:'mb-habits'}});
const DC_META=Object.fromEntries(Object.keys(DOMAIN).map(m=>[m,MODULES[m]])), MODS=Object.keys(DOMAIN);
const modeLabels={inherit:'跟随全局',default:'产品默认','10m':'提前10分钟','1h':'提前1小时','1d':'提前1天','7d':'提前7天',due:'截止时',custom:'自定义实际提醒时间',off:'关闭提醒'};
const listState={item:{status:'all',cat:'all',page:1},ledger:{ym:'2026-11',dir:'all',cat:'all'},todo:{seg:'today'},notes:{query:''}};
let currentMod='item',currentDetail=null,draft=null,formOrigin=null,formInitial='',systemKind='',systemOrigin='view-chat';
const clone=x=>JSON.parse(JSON.stringify(x)), rowsOf=m=>DB[DOMAIN[m]], findRecord=(m,id)=>rowsOf(m).find(x=>x.id===id),nextId=m=>m+(++sim.id);
const localStamp=()=>sim.now.replace('T',' ').slice(0,19)+' · '+sim.zone;
const addDay=(d,n)=>new Date(Date.parse(d+'T12:00:00Z')+n*DAY).toISOString().slice(0,10);
const monthShift=(ym,n)=>{const d=new Date(ym+'-01T12:00:00Z');d.setUTCMonth(d.getUTCMonth()+n);return d.toISOString().slice(0,7);};
const validDate=d=>/^\d{4}-\d{2}-\d{2}$/.test(d||'')&&!Number.isNaN(Date.parse(d))&&new Date(d+'T12:00:00Z').toISOString().slice(0,10)===d;
const recordTitle=(m,r)=>m==='notes'?(r.title||r.body.split('\n')[0]):m==='weight'?weightDisp(r.kg):(r.name||r.title);
function button(text,fn,cls='act'){const b=el('button',cls,text);b.type='button';b.addEventListener('click',fn);return b;}
function help(text,cls='field-help'){return el('p',cls,text);}
function infoCard(title,text){const b=el('div','card');b.append(el('div','info-title',title),help(text));return b;}
function done(t){return t.seg==='done';}
function todoSegment(t){return done(t)?'done':(!t.due||t.due<=TODAY?'today':'later');}
function todoCounts(){const r=DB.todos.filter(t=>!done(t));return{today:r.filter(t=>t.due===TODAY).length,overdue:r.filter(t=>t.due&&t.due<TODAY).length};}
function habitDays(h){return DB.checkIns.filter(c=>c.habitId===h.id).map(c=>c.dateKey);}
function streak(h,date=TODAY){const keys=new Set(habitDays(h));let day=keys.has(date)?date:addDay(date,-1),n=0;while(day>=h.createdDay&&keys.has(day)){n++;day=addDay(day,-1);}return n;}
function isChecked(h){return habitDays(h).includes(TODAY);}
function seedB9(){
  DB.ledger.forEach(l=>{l.cat=({生鲜:'购物',居住:'居家',通讯:'通信',文教:'学习'})[l.cat]||l.cat;});
  DB.ledger.push(...['04','05','07','08','09'].map((m,i)=>({id:'trend'+m,date:'2026-'+m+'-12',cat:'餐饮',title:'合成月度记录',amt:[1200,285.5,1800,12,950][i],dir:'out',src:'manual'})));
  DB.todos.forEach((t,i)=>Object.assign(t,{revision:1,generation:1,mode:'inherit',sound:'inherit',consumed:false,established:false,time:i===0?'15:00':'',note:''}));
  Object.assign(DB.todos[0],{due:TODAY,seg:'today',mode:'due',established:true});Object.assign(DB.todos[2],{due:TODAY,seg:'today',time:'19:00',mode:'1h',sound:'sound',established:true});
  DB.notes=[{id:'n1',title:'',body:'下周三体检\n体检时带上证件与充电器。',updatedAt:'2026-11-26T09:40',createdAt:'2026-11-20T10:00',src:'manual'},{id:'n2',title:'出差清单',body:'带上充电器、转换插头与合同。',updatedAt:'2026-11-25T17:00',createdAt:'2026-11-20T10:00',src:'manual'},{id:'n3',title:'阅读摘记',body:'先把问题写清楚，再决定下一步。\n这里只是纯文本，不渲染 **Markdown**。',updatedAt:'2026-11-24T11:00',createdAt:'2026-11-20T10:00',src:'manual'}];
  DB.habits=[{id:'h1',name:'读书',createdDay:'2026-10-20',src:'manual'},{id:'h2',name:'散步',createdDay:'2026-11-01',src:'manual'}];
  DB.checkIns=[-5,-4,-3,-2,-1].map(n=>({habitId:'h1',dateKey:addDay(TODAY,n)})).concat([{habitId:'h1',dateKey:'2026-10-28'},{habitId:'h2',dateKey:TODAY}]);DB.categories=[...new Set(DB.items.map(i=>i.cat))];
}
seedB9();const INITIAL_DB=clone(DB);
function diagnostics(text){$('#demo-status').textContent=text;}
function writeOK(){if(!sim.writeFail)return true;sim.writeFail=false;$('#demo-writefail').checked=false;return false;}
function changed(){sim.revision++;recomputeWidget();const brief=$('#card-briefing');if(brief)brief.replaceWith(buildBriefingCard());$$('#msg-flow [data-record-id]').forEach(card=>{const m=card.dataset.recordMod,id=card.dataset.recordId;card.replaceWith(findRecord(m,id)?recordCard(m,id):buildResultCard({mod:m,sum:'这条记录已删除',statusLabel:'已失效',status:''}));});refreshSettingsValues();}
function refreshVisible(){if($('#view-dc').classList.contains('active'))renderDCHome();if($('#view-dc-list').classList.contains('active'))renderList(currentMod);if($('#view-dc-detail').classList.contains('active')&&currentDetail)renderDetail();if($('#view-system').classList.contains('active'))renderSystem();}
function renderDCHome(){const host=$('#dc-home');host.replaceChildren();host.append(help('六类数据均可本地管理。无密钥、断网仍可新增与修改。'));MODS.forEach(m=>{const meta=DC_META[m],b=button('',()=>openList(m),'dcrow'),ico=modBadge(m),main=el('div','dmain');ico.classList.add('dcico');main.append(el('div','dname',meta.name),el('div','dsub',m==='notes'?'单一纯文本列表':m==='habits'?'今日打卡 · 只读历史':'新增、查看与本地管理'));b.append(ico,main,el('span','dcount num'+(sim.readFail.has(m)?' fail':''),sim.readFail.has(m)?'读取失败':String(rowsOf(m).length)),svgIcon('i-chevr'));host.append(b);});}
function openList(m,from='dc'){currentMod=m;state.navFrom.list=from;showView('view-dc-list');$('#dc-list-title').textContent=DC_META[m].name;renderList(m);$('#dc-list-body').scrollTop=0;}
function chipBar(host,chips,current,pick){const bar=el('div','chips');chips.forEach(([v,t])=>bar.append(button(t,()=>pick(v),'chip'+(v===current?' on':''))));host.append(bar);}
function buildEmpty(main,sub,cta,fn){const b=el('div','empty'),ico=el('div','eico');ico.append(svgIcon('i-doc'));b.append(ico,el('div','emain',main),el('div','esub',sub));if(cta)b.append(button(cta,fn,'ecta'));return b;}
function buildFail(title,reason,label,fn){const b=el('div','failcard');b.append(el('div','ft',title),el('div','fr',reason),button(label,fn,'fa'));return b;}
function retryRead(m,fn){sim.readFail.delete(m);diagnostics('已恢复合成'+DC_META[m].name+'读取；不代表真实存储修复');fn();}
function renderList(m){
 const body=$('#dc-list-body');body.replaceChildren();currentMod=m;$('#dc-add').disabled=sim.readFail.has(m);
 if(sim.readFail.has(m)){body.append(buildFail(DC_META[m].name+'读取失败','不是空库。恢复读取前不允许基于未知库新增覆盖；其它域可用。','重试读取',()=>retryRead(m,()=>renderList(m))));return;}
 let rows=rowsOf(m).slice();
 if(m==='item'){const s=listState.item;chipBar(body,[['all','管理中'],['expired','已过期'],['expiring','即将到期'],['ok','时间充足'],['handled','已处理']],s.status,v=>{s.status=v;s.page=1;renderList(m);});chipBar(body,[['all','全部分类'],...DB.categories.map(c=>[c,c])],s.cat,v=>{s.cat=v;renderList(m);});body.append(button('管理分类',categoryManager));rows=rows.filter(i=>s.status==='handled'?i.handled:!i.handled&&(s.status==='all'||({expired:'danger',expiring:'warn',ok:'ok'})[s.status]===daysTone(daysTo(i.expiry))));if(s.cat!=='all')rows=rows.filter(i=>i.cat===s.cat);rows.sort((a,b)=>a.expiry.localeCompare(b.expiry)||a.id.localeCompare(b.id));}
 else if(m==='ledger'){const s=listState.ledger,bar=el('div','monthbar');bar.append(button('上一月',()=>{s.ym=monthShift(s.ym,-1);renderList(m);}),el('span','mlab num',s.ym),button('下一月',()=>{s.ym=monthShift(s.ym,1);renderList(m);}));body.append(bar);chipBar(body,[['all','全部'],['out','支出'],['in','收入']],s.dir,v=>{s.dir=v;s.cat='all';renderList(m);});chipBar(body,[['all','全部分类'],...[...new Set(rows.filter(r=>s.dir==='all'||r.dir===s.dir).map(r=>r.cat))].map(c=>[c,c])],s.cat,v=>{s.cat=v;renderList(m);});const totals=monthLedger(s.ym);body.append(help('本月支出 '+money(totals.out)+' · 收入 '+money(totals.inn)));rows=rows.filter(l=>l.date.startsWith(s.ym)&&(s.dir==='all'||l.dir===s.dir)&&(s.cat==='all'||l.cat===s.cat)).sort((a,b)=>b.date.localeCompare(a.date));}
 else if(m==='todo'){chipBar(body,[['today','今天'],['later','以后'],['done','已完成']],listState.todo.seg,v=>{listState.todo.seg=v;renderList(m);});const counts=todoCounts();body.append(help('今日到期 '+counts.today+' · 逾期 '+counts.overdue+'（日期口径）'));rows=rows.filter(t=>todoSegment(t)===listState.todo.seg);if(listState.todo.seg==='done')body.append(button('清除已完成待办',()=>clearModule('todo',true),'act danger'));}
 else if(m==='notes'){const q=el('input','search-input');q.type='search';q.placeholder='本地查找笔记';q.setAttribute('aria-label','本地查找笔记');q.value=listState.notes.query;q.addEventListener('change',()=>{listState.notes.query=q.value;renderList(m);});body.append(q);rows=rows.filter(n=>(n.title+'\n'+n.body).includes(listState.notes.query)).sort((a,b)=>b.updatedAt.localeCompare(a.updatedAt)||a.id.localeCompare(b.id));body.append(help('只在本地检索；保存笔记不授权自动上传。'));}
 else if(m==='weight')rows.sort((a,b)=>b.date.localeCompare(a.date)||b.time.localeCompare(a.time));
 if(!rows.length){body.append(buildEmpty(rowsOf(m).length?'这个条件下没有记录':'还没有'+DC_META[m].name,'可以手动新增；无需密钥或网络。','新增'+DC_META[m].name,()=>openForm(m)));if(rowsOf(m).length)body.append(button('清除筛选',()=>{if(m==='item')Object.assign(listState.item,{status:'all',cat:'all'});if(m==='ledger')Object.assign(listState.ledger,{ym:TODAY.slice(0,7),dir:'all',cat:'all'});if(m==='todo')listState.todo.seg='today';if(m==='notes')listState.notes.query='';renderList(m);}));return;}
 const total=rows.length,shown=m==='item'?rows.slice(0,listState.item.page*20):rows,wrap=el('div','listwrap');shown.forEach(r=>{const b=button('',()=>openDetail(m,r.id),'lrow'),main=el('div','lmain');main.append(el('div','lt'+(m==='notes'?' note-title':''),recordTitle(m,r)));let desc='',value='';if(m==='item'){desc=r.cat+' · '+r.expiry;value=r.handled?'已处理':(r.ack?'先别提醒 · ':'')+fmtDays(daysTo(r.expiry));}if(m==='ledger'){desc=r.date+' · '+r.cat;value=(r.dir==='in'?'+':'−')+money(r.amt);}if(m==='todo'){desc=(r.due||'不设日期')+(r.time?' '+r.time:'')+' · '+r.repeat;value=done(r)?'已完成':r.due&&r.due<TODAY?'已逾期':'未完成';}if(m==='weight'){desc=r.date+' '+r.time;value=weightDisp(r.kg);}if(m==='notes')desc='更新于 '+r.updatedAt.replace('T',' ');if(m==='habits')desc=(isChecked(r)?'今天已打卡':'今天未打卡')+' · 当前连续 '+streak(r)+' 天';main.append(el('div','ls num',desc));b.append(main);if(value)b.append(el('span','lval num',value));wrap.append(b);});body.append(wrap);if(shown.length<total)body.append(button('加载更多（还剩'+(total-shown.length)+'件）',()=>{listState.item.page++;renderList(m);}));body.append(help('共 '+total+' 条 · 本地合成数据'));
}
function openDetail(m,id,from='list'){currentMod=m;currentDetail={m,id,from};state.navFrom.detail=from;showView('view-dc-detail');renderDetail();$('#dc-detail-body').scrollTop=0;}
function drow(k,v,num=false){const r=el('div','drow');r.append(el('span','dk',k),el('span','dv'+(num?' num':''),String(v??'—')));return r;}
function fieldsFor(m,r){
 if(m==='item')return[['名称',r.name],['分类',r.cat],['生产日期',r.prod||'未填'],['保质期',r.shelf||'未填'],['开封日期',r.opened||'未填'],['开封后期限',r.openShelf||'未填'],['直填到期日',r.direct||'未填'],['最终到期日',r.expiry],['剩余天数',fmtDays(daysTo(r.expiry))],['状态',r.handled?'已处理':r.ack?'先别提醒':'管理中'],['来源',r.src]];
 if(m==='ledger')return[['标题',r.title],['金额',(r.dir==='in'?'+':'−')+money(r.amt)],['分类',r.cat],['业务日期',r.date],['备注',r.note||'—'],['来源',r.src],['已修改',r.edited?'是':'否']];
 if(m==='todo'){const p=reminderPlan(r);return[['标题',r.title],['截止',r.due?(r.due+' '+(r.time||'（仅日期）')):'不设日期'],['重复',r.repeat],['备注',r.note||'—'],['状态',done(r)?'已完成':'未完成'],['提醒选择',modeLabels[r.mode||'inherit']],['基础提醒点',p.baseText],['免打扰后目标',p.targetText],['提醒状态',p.status],['声音',soundFor(r)==='sound'?'有声（受系统设置限制）':'静默'],['版本 / 消费',r.revision+' / '+(r.consumed?'已消费':'未消费')],['来源',r.src]];}
 if(m==='weight')return[['显示值',weightDisp(r.kg)],['日期',r.date],['时间',r.time],['存储值',Math.round(r.kg*1000)+' g'],['输入单位',r.inputUnit||'kg'],['备注',r.note||'—'],['来源',r.src]];
 if(m==='notes')return[['标题',r.title||'未填（按正文首行显示）'],['更新时间',r.updatedAt.replace('T',' ')],['来源',r.src]];
 return[['名称',r.name],['今天',isChecked(r)?'今天已打卡':'今天未打卡'],['当前连续',streak(r)+' 天'],['创建本地日',r.createdDay]];
}
function renderDetail(){const {m,id}=currentDetail,body=$('#dc-detail-body'),acts=$('#detail-actions');body.replaceChildren();acts.replaceChildren();$('#dc-detail-title').textContent=DC_META[m].name+'详情';if(sim.readFail.has(m)){body.append(buildFail('读取失败','不能把读取失败判断为对象已删除。','重试',()=>retryRead(m,renderDetail)));return;}const r=findRecord(m,id);if(!r){body.append(buildFail('这条记录已失效','记录已删除或被清空，不会复活或转到另一条记录。','回到'+DC_META[m].name+'列表',()=>openList(m)));return;}const g=el('div','group');fieldsFor(m,r).forEach(f=>g.append(drow(...f)));body.append(g);if(m==='notes')body.append(el('div','note-body group',r.body));if(m==='habits')body.append(habitCalendar(r));if(m==='todo'){if(r.timeNeedsConfirmation)body.append(infoCard('时间需确认','既有提醒已挂起，不消费、不自动换算，其他待办不受影响。'));acts.append(button(done(r)?'取消完成':'完成',()=>done(r)?uncompleteTodo(r,false):completeLocal(r)));if(!done(r))acts.append(button(r.timeNeedsConfirmation?'确认时间':'编辑',()=>openForm(m,r.id)));}else acts.append(button(m==='habits'?'改名':'编辑',()=>openForm(m,r.id)));if(m==='item'){acts.append(button(r.ack?'恢复提醒':'先别提醒',()=>mutateRecord(m,r.id,x=>x.ack=!x.ack)));acts.append(button(r.handled?'恢复管理':'标记已处理',()=>mutateRecord(m,r.id,x=>x.handled=!x.handled)));}if(m==='habits'){acts.prepend(button(isChecked(r)?'撤销今天打卡':'今天打卡',()=>habitAction(r.id,isChecked(r))));body.append(help('今日撤销 / 连续算法为专业候选。历史只读，不补记；不增加提醒、量化或归档。'));}acts.append(button('删除',()=>deleteRecord(m,r.id),'act danger'));if(m!=='todo')body.append(button('到对话中修改这条',()=>prefillDraft('修改'+DC_META[m].name+'「'+recordTitle(m,r)+'」：')));}
function mutateRecord(m,id,fn){const r=findRecord(m,id);if(!r)return;if(!writeOK()){toast('保存失败，原状态保留，请重试');return;}fn(r);changed();renderDetail();toast('已保存（内存模拟）');}
function deleteRecord(m,id){const r=findRecord(m,id);if(!r)return;openDialog({title:'删除「'+recordTitle(m,r)+'」？',body:[m==='habits'?'将删除该习惯及其全部打卡记录。':m==='todo'?'仅删除该待办及其提醒；不顺带删除下一期或历史。':'仅删除这一条，相关统计和小组件将更新。','此操作不可撤销。'],danger:{label:'删除这条'+DC_META[m].name,fn:()=>{if(!writeOK()){toast('删除失败，记录仍保留，可重试');return;}DB[DOMAIN[m]]=rowsOf(m).filter(x=>x.id!==id);if(m==='habits')DB.checkIns=DB.checkIns.filter(c=>c.habitId!==id);changed();openList(m);toast('已删除（内存模拟）');}}});}
/* ==================== 本地表单：独立草稿，保存即提交 ==================== */
const expenseCats=['餐饮','交通','购物','日用','居家','医疗','娱乐','通信','学习','人情','其他支出'],incomeCats=['工资','奖金','兼职','理财','其他收入'];
function defaults(m){const base={src:'manual'};if(m==='item')return{...base,name:'',cat:'',dateMode:'direct',prod:'',shelfN:'',shelfU:'天',opened:'',openN:'',openU:'天',direct:''};if(m==='ledger')return{...base,title:'',amt:'',dir:'out',cat:'',date:TODAY,note:''};if(m==='todo')return{...base,title:'',due:'',time:'',repeat:'不重复',note:'',mode:'inherit',sound:'inherit',custom:'',occurrence:'',reminderOccurrence:'',revision:1,generation:1,consumed:false,established:false};if(m==='weight')return{...base,value:'',inputUnit:state.unit,date:TODAY,time:nowT(),note:''};if(m==='notes')return{...base,title:'',body:''};return{...base,name:'',createdDay:TODAY};}
function openForm(m,id){if(sim.readFail.has(m)){toast('读取失败，请先恢复读取');return;}const original=id?findRecord(m,id):null;if(id&&!original){toast('对象已失效');return;}if(m==='todo'&&original&&done(original)){toast('已完成待办只可取消完成或删除');return;}formOrigin={view:$('.view.active').id,detail:currentDetail,mod:m,scroll:$('.view.active .pagebody')?.scrollTop||0};draft={m,data:{...defaults(m),...(original?clone(original):{})},id:id||null};if(m==='item'&&original){const match=(original.shelf||'').match(/(\d+)\s*(天|月|年)/);if(match){draft.data.shelfN=match[1];draft.data.shelfU=match[2];}draft.data.dateMode=original.prod?'prod':original.opened?'opened':'direct';if(!original.prod&&!original.opened&&!original.direct)draft.data.direct=original.expiry;}if(m==='weight'&&original){draft.data.inputUnit=original.inputUnit||'kg';draft.data.value=String(draft.data.inputUnit==='jin'?original.kg*2:draft.data.inputUnit==='lb'?original.kg*1000/453.59237:original.kg);}formInitial=JSON.stringify(draft.data);showView('view-form');renderForm();$('#record-form').scrollTop=0;}
function field(host,key,label,type='text',options=null,hint=''){const wrap=el('div','form-field'),lab=el('label','field-label',label),d=draft.data;lab.htmlFor='field-'+key;let input;if(options){input=el('select');options.forEach(o=>{const [v,t]=Array.isArray(o)?o:[o,o],opt=el('option','',t);opt.value=v;input.append(opt);});}else input=el(type==='textarea'?'textarea':'input');if(input.tagName==='INPUT')input.type=type;input.id='field-'+key;input.name=key;input.value=d[key]??'';if(type==='textarea')input.rows=key==='body'?12:3;input.addEventListener('input',()=>{d[key]=input.value;$('#form-error').hidden=true;if(draft.m==='todo')updateReminderPreview();if(draft.m==='weight')updateWeightPreview();});input.addEventListener('change',()=>{if(key==='dir'){d.cat='';renderForm();}if(key==='dateMode'){renderForm();toast('其他组已填内容会保留');}});wrap.append(lab,input);if(hint){const h=help(hint);h.id='help-'+key;input.setAttribute('aria-describedby',h.id);wrap.append(h);}host.append(wrap);return input;}
function renderForm(){const form=$('#record-form');form.replaceChildren();$('#form-error').hidden=true;$('#form-save').disabled=false;$('#form-save').textContent='保存';$('#form-title').textContent=(draft.id?'编辑':'新增')+DC_META[draft.m].name;const m=draft.m,d=draft.data;form.append(help('本地保存，不需要网络或密钥。保存即提交；仅删除/清空强确认。'));
 if(m==='item'){field(form,'name','名称（必填，1–30字）');field(form,'cat','分类（必选）','text',[['','请选择分类'],...DB.categories]);field(form,'dateMode','日期录入方式','text',[['prod','按生产日期'],['opened','按开封日期'],['direct','直填到期日']],'切换不清空其他组，保存取全部已填组的较早到期日。');if(d.dateMode==='prod'){field(form,'prod','生产日期','date');field(form,'shelfN','保质期（1–9999整数）','number');field(form,'shelfU','保质期单位','text',['天','月','年']);}else if(d.dateMode==='opened'){field(form,'opened','开封日期','date');field(form,'openN','开封后期限（1–9999整数）','number');field(form,'openU','开封期限单位','text',['天','月','年']);}else field(form,'direct','到期日','date',null,'包装只印到月？选择该月最后一天。');}
 if(m==='ledger'){field(form,'dir','收支方向','text',[['out','支出'],['in','收入']]);field(form,'amt','金额（元，必填）','text',null,'0.01–9,999,999.99，最多两位小数');field(form,'cat','分类（必选）','text',[['','请选择分类'],...(d.dir==='in'?incomeCats:expenseCats)]);field(form,'title','标题（选填）');field(form,'date','业务日期','date');form.append(button(d.note?'修改备注：'+d.note:'加备注',()=>editLedgerNote()));}
 if(m==='todo'){field(form,'title','标题（必填，1–50字）');field(form,'due','截止日期（可空）','date');form.append(button('不设日期',()=>{d.due='';d.time='';renderForm();}));field(form,'time','截止时刻（可空）','time',null,'移除时刻仍保留截止日期；有时刻必须有日期。');form.append(button('移除时刻',()=>{d.time='';renderForm();}));field(form,'repeat','重复','text',['不重复','每日','每周','每月','每年']);field(form,'note','备注（选填，≤200字）','textarea');field(form,'mode','提醒时间','text',Object.entries(modeLabels).map(([v,t])=>[v,t]),'仅日期：默认前一天07:00；显式提前量按到期日23:59计算。');field(form,'custom','自定义实际提醒日期与时刻','datetime-local',null,'只在自定义模式使用；不叠减默认提前量。');field(form,'sound','声音策略','text',[['inherit','跟随全局（当前：'+(sim.globalSound==='sound'?'有声':'静默')+'）'],['silent','静默'],['sound','有声（受系统渠道限制）']]);const preview=el('div','reminder-preview');preview.id='reminder-preview';form.append(preview);updateReminderPreview();}
 if(m==='weight'){field(form,'value','体重（必填）','text');const unit=field(form,'inputUnit','输入单位','text',[['kg','公斤 kg'],['jin','斤'],['lb','磅 lb']]);let prev=d.inputUnit;unit.addEventListener('change',()=>{const selected=unit.value;if(d.value&&selected!==prev){d.inputUnit=prev;unit.value=prev;openDialog({title:'更改输入单位？',body:['切换后 '+d.value+' 将按新单位解释，不静默换数。'],primary:{label:'使用新单位',fn:()=>{d.inputUnit=selected;prev=selected;unit.value=selected;updateWeightPreview();}}});}else prev=selected;});field(form,'date','记录日期','date',null,'允许同日多条，直接新增、不覆盖；不允许未来日期。');field(form,'time','记录时间','time');field(form,'note','备注（≤50字）');const p=el('div','field-help');p.id='weight-preview';form.append(p);updateWeightPreview();}
 if(m==='notes'){field(form,'title','标题（可空，≤50 Unicode码点）');field(form,'body','正文（必填，≤5000 Unicode码点）','textarea',null,'标题为空时动态取正文首行；纯文本，不渲染Markdown。');}
 if(m==='habits'){field(form,'name','习惯名称（必填，单行1–30 Unicode码点）');form.append(help('每天一次、仅今天打卡；历史只读。连续/今日撤销规则为专业候选，待整体确认。'));}
}
function updateWeightPreview(){if(!draft||draft.m!=='weight')return;const d=draft.data,kg=Number(d.value)*(d.inputUnit==='jin'?.5:d.inputUnit==='lb'?.45359237:1),p=$('#weight-preview');if(p)p.textContent=d.value?'换算为 '+kg.toFixed(3)+' kg；超过1位小数时先换克，再按100g四舍五入并提示。':'请输入体重';$('#form-save').disabled=!d.value||Number(d.value)===0;}
function editLedgerNote(){const initial=draft.data.note||'';openDialog({title:'账目备注',body:['完成只回填表单，外层保存后才提交。取消不会改动原备注。'],input:{value:initial},primary:{label:'完成',fn:(_s,val)=>{const chars=Array.from(val||'');draft.data.note=chars.slice(0,50).join('');renderForm();if(chars.length>50)toast('备注已按50字截断，请核对');}}});}
function formError(text,key){const n=$('#form-error');n.textContent=text;n.hidden=false;$('#form-save').disabled=false;if(key)$('#field-'+key)?.focus();}
function calendarExpiry(date,n,unit){const d=new Date(date+'T12:00:00Z');if(unit==='天')return addDay(date,n);const day=d.getUTCDate();d.setUTCDate(1);if(unit==='年')d.setUTCFullYear(d.getUTCFullYear()+n);else d.setUTCMonth(d.getUTCMonth()+n);const last=new Date(Date.UTC(d.getUTCFullYear(),d.getUTCMonth()+1,0)).getUTCDate();d.setUTCDate(Math.min(day,last));return d.toISOString().slice(0,10);}
function validateDraft(m,d){
 const fail=(text,key)=>({text,key});
 if(m==='notes'){if(Array.from(d.title).length>50)return fail('显式标题最多50个Unicode码点，内容已保留','title');if(!d.body.trim()||Array.from(d.body).length>5000)return fail('正文须非全空白，最多5000个Unicode码点','body');}
 if(m==='habits'){if(!d.name.trim()||/[\r\n]/.test(d.name)||countLen(d.name.trim())>30)return fail('习惯名称须单行1–30个Unicode码点','name');}
 if(m==='item'){if(!d.cat)return fail('请选择分类','cat');if(!d.name.trim()||countLen(d.name.trim())>30)return fail('物品名称须1–30字','name');const ends=[];for(const [dk,nk,uk]of[['prod','shelfN','shelfU'],['opened','openN','openU']]){if(d[dk]||d[nk]){if(!validDate(d[dk])||d[dk]>TODAY)return fail('生产/开封日期须有效且不晚于今天',dk);if(!/^\d+$/.test(String(d[nk]))||Number(d[nk])<1||Number(d[nk])>9999)return fail('保质期须为1–9999整数',nk);ends.push(calendarExpiry(d[dk],Number(d[nk]),d[uk]));}}if(d.direct){if(!validDate(d.direct))return fail('请输入有效到期日','direct');ends.push(d.direct);}if(!ends.length)return fail('请至少填写一组完整日期信息','direct');d.expiry=ends.sort()[0];d.shelf=d.prod?d.shelfN+' '+d.shelfU:'';d.openShelf=d.opened?d.openN+' '+d.openU:'';}
 if(m==='ledger'){if(!/^\d+(\.\d{1,2})?$/.test(String(d.amt))||Number(d.amt)<.01||Number(d.amt)>9999999.99)return fail(d.amt===''?'请输入金额':'金额要在0.01–9,999,999.99之间，最多两位小数','amt');if(!(d.dir==='in'?incomeCats:expenseCats).includes(d.cat))return fail('请选择与收支方向匹配的分类','cat');if(!validDate(d.date)||d.date>TODAY)return fail('不能记未来的账，请选择有效日期','date');d.amt=Number(d.amt);d.title=d.title||d.cat;}
 if(m==='weight'){if(!/^\d+(\.\d+)?$/.test(d.value))return fail('请输入有效体重数字','value');const raw=Number(d.value)*(d.inputUnit==='jin'?500:d.inputUnit==='lb'?453.59237:1000);let g=Math.round(raw);if(raw<10000||raw>500000)return fail('体重须在10.0–500.0 kg之间','value');if((d.value.split('.')[1]||'').length>1){g=Math.round(g/100)*100;toast('按0.1 kg取整为 '+(g/1000).toFixed(1)+' kg');}if(g<10000||g>500000)return fail('取整后超出范围','value');if(!validDate(d.date)||d.date>TODAY)return fail('记录日期不得晚于今天','date');if(countLen(d.note)>50){d.note=Array.from(d.note).slice(0,50).join('');toast('备注已按50字截断，请核对');}d.kg=g/1000;}
 if(m==='todo'){if(!d.title.trim()||countLen(d.title.trim())>50)return fail('标题须1–50字','title');if(countLen(d.note)>200)return fail('备注最多200字','note');if(d.due&&!validDate(d.due))return fail('请选择有效截止日期','due');if(d.time&&!d.due)return fail('有时刻必须有截止日期','due');if(d.repeat!=='不重复'&&!d.due)return fail('重复任务要先定到期日','due');if((d.mode==='custom'||d.mode==='inherit'&&sim.globalMode==='custom')&&!d.custom)return fail('请选择实际提醒日期和时刻','custom');const p=reminderPlan(d);if(p.issue)return fail(p.issue,'time');}
 return null;
}
function saveDraft(){if(!draft)return;const {m,id}=draft;if(sim.readFail.has(m)){formError('读取失败，不能提交未知库');return;}if(id&&!findRecord(m,id)){formError('原记录已失效，不能提交旧对象');return;}const data=clone(draft.data),error=validateDraft(m,data);if(error){formError(error.text,error.key);return;}if(!writeOK()){formError('保存失败，内容仍保留。点击保存重试，不会重复新增。');return;}const old=id?findRecord(m,id):null;data.id=id||nextId(m);data.src=old?old.src:'manual';data.edited=!!old;data.updatedAt=sim.now;data.createdAt=old?.createdAt||sim.now;if(m==='habits')data.name=data.name.trim();if(m==='todo'){data.title=data.title.trim();const revised=old&&(old.due!==data.due||old.time!==data.time);data.revision=(old?.revision||1)+(revised?1:0);data.generation=(old?.generation||0)+1;data.consumed=revised?false:old?.consumed||false;data.timeNeedsConfirmation=false;data.zone=sim.zone;data.established=false;const p=reminderPlan(data);data.established=!!p.base&&p.base>=clockEpoch()&&!p.issue&&p.mode!=='off'&&(!old?.consumed||revised);data.seg=old?.seg||todoSegment(data);data.lastPlanStatus=p.status;}
 if(old)Object.assign(old,data);else rowsOf(m).push(data);draft=null;changed();if(id){currentDetail=formOrigin.detail||{m,id,from:'list'};showView('view-dc-detail');renderDetail();}else{if(m==='ledger')listState.ledger.ym=data.date.slice(0,7);if(m==='todo')listState.todo.seg=todoSegment(data);if(m==='notes')listState.notes.query='';if(m==='item')Object.assign(listState.item,{status:'all',cat:'all',page:2});openList(m);$('#dc-list-body').scrollTop=0;}toast('已保存（内存模拟）');}
function leaveForm(){if(!draft)return;const exit=()=>{draft=null;showView(formOrigin.view);refreshVisible();if(formOrigin.view==='view-dc-detail')currentDetail=formOrigin.detail;const body=$('#'+formOrigin.view+' .pagebody');if(body)body.scrollTop=formOrigin.scroll;};if(JSON.stringify(draft.data)!==formInitial)openDialog({title:'放弃本次修改？',body:['未保存内容只在本页保留，不会自动提交。'],cancelLabel:'继续编辑',primary:{label:'放弃本次修改',fn:exit}});else exit();}
function guardScene(fn){if(draft&&JSON.stringify(draft.data)!==formInitial){openDialog({title:'切换演示将放弃未保存草稿',body:['只影响合成演示，不是真实产品操作。'],cancelLabel:'继续编辑',primary:{label:'放弃草稿并切换',fn:()=>{draft=null;fn();}}});return;}if($('#chat-input').value.trim()){openDialog({title:'切换演示场景？',body:['对话草稿会保留；合成时钟和示例数据可能改变。'],primary:{label:'保留草稿并切换',fn}});return;}fn();}
function categoryManager(){openSheet('物品分类（本地）',[{icon:'i-doc',label:'新增分类',desc:'不改变已有物品',fn:()=>openDialog({title:'新增分类',input:{},primary:{label:'保存',fn:(_s,v)=>{if(!v?.trim()||countLen(v.trim())>12){toast('分类须1–12字');return;}if(DB.categories.includes(v.trim())){toast('分类已存在');return;}if(!writeOK()){toast('保存失败，可重试');return;}DB.categories.push(v.trim());changed();renderList('item');}}})},...DB.categories.map(c=>({icon:'i-box',label:c,desc:'重命名或删除（物品保留）',fn:()=>openSheet(c,[{icon:'i-doc',label:'重命名',fn:()=>openDialog({title:'重命名分类',input:{value:c},primary:{label:'保存',fn:(_s,v)=>{if(!v?.trim()||countLen(v.trim())>12||DB.categories.includes(v.trim())&&v.trim()!==c){toast('名称无效或重复');return;}if(!writeOK()){toast('保存失败');return;}DB.categories=DB.categories.map(x=>x===c?v.trim():x);DB.items.forEach(i=>{if(i.cat===c)i.cat=v.trim();});changed();renderList('item');}}})},{icon:'i-close',label:'删除分类',desc:'仅删除分类，物品改为未分类',fn:()=>openDialog({title:'删除分类「'+c+'」？',body:['该分类下物品保留，归入未分类；不级联删除物品。','此操作不可撤销。'],danger:{label:'删除分类',fn:()=>{if(!writeOK()){toast('删除失败');return;}DB.categories=DB.categories.filter(x=>x!==c);if(!DB.categories.includes('未分类'))DB.categories.push('未分类');DB.items.forEach(i=>{if(i.cat===c)i.cat='未分类';});changed();renderList('item');}}})}])}))]);}
/* ==================== 提醒时间模拟：基于Intl本机时区数据，非Android双库证明 ==================== */
const timeCache=new Map();
function wallAt(epoch,zone=sim.zone){const parts=new Intl.DateTimeFormat('en-CA',{timeZone:zone,year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hourCycle:'h23'}).formatToParts(new Date(epoch)),p=Object.fromEntries(parts.map(x=>[x.type,x.value]));return p.year+'-'+p.month+'-'+p.day+'T'+p.hour+':'+p.minute+':'+p.second;}
function wallCandidates(wall,zone=sim.zone){const w=wall.slice(0,16)+':00',key=zone+w;if(timeCache.has(key))return timeCache.get(key);const naive=Date.parse(w+'Z');if(!Number.isFinite(naive))return[];const offsets=new Set();for(let h=-36;h<=36;h+=6){const sample=naive+h*3600000;offsets.add(Date.parse(wallAt(sample,zone)+'Z')-sample);}const result=[...offsets].map(o=>naive-o).filter(t=>wallAt(t,zone)===w).sort((a,b)=>a-b);timeCache.set(key,result);return result;}
function clockEpoch(){const choices=wallCandidates(sim.now);const base=choices[0]??Date.parse(sim.now+'Z');return base+Number(sim.now.slice(17,19)||0)*1000+Number(sim.now.slice(20,23)||0);}
function resolveWall(wall,choice,label){const c=wallCandidates(wall);if(!c.length)return{issue:label+'落在DST不存在的时间（gap），请改选有效时刻，不自动换算。'};if(c.length>1&&!choice)return{issue:label+'重复出现（overlap），请明确第一次 −04:00 或第二次 −05:00。',overlap:true};return{epoch:c[choice==='second'?1:0]??c[0]};}
const soundFor=r=>(r.sound&&r.sound!=='inherit'?r.sound:sim.globalSound);
function reminderPlan(r){
 const mode=r.mode&&r.mode!=='inherit'?r.mode:sim.globalMode,result={mode,base:null,target:null,deadline:null,baseText:'—',targetText:'—',status:'不安排'};
 if(!r.due){result.status='未设截止日期，不安排提醒';return result;}if(mode==='off'){result.status='已关闭提醒，旧排程将取消/过滤';return result;}
 const dueWall=r.due+'T'+(r.time||'23:59'),deadline=resolveWall(dueWall,r.occurrence,'截止时刻');if(deadline.issue)return{...result,...deadline,status:'时间需确认'};result.deadline=deadline.epoch;let baseWall,base;
 if(mode==='custom'){baseWall=r.custom;if(!baseWall)return{...result,status:'请选择自定义实际提醒日期与时刻'};}
 else if(mode==='default')baseWall=addDay(r.due,-1)+'T'+(r.time||'07:00');
 else if(mode==='1d'||mode==='7d')baseWall=addDay(r.due,mode==='1d'?-1:-7)+'T'+(r.time||'23:59');
 else if(mode==='due')base=deadline.epoch;
 else base=deadline.epoch-(mode==='10m'?600000:3600000);
 if(baseWall){const resolved=resolveWall(baseWall,r.reminderOccurrence,'基础提醒点');if(resolved.issue)return{...result,...resolved,status:'时间需确认'};base=resolved.epoch;}
 result.base=base;result.baseText=wallAt(base).replace('T',' ').slice(0,16)+(r.time?'':'（仅日期'+(mode==='default'?'默认D−1 07:00':'显式模式按D23:59')+'）');
 const bw=wallAt(base),hour=Number(bw.slice(11,13)),dnd=hour>=22||hour<8;let target=base;
 if(dnd){const day=hour>=22?addDay(bw.slice(0,10),1):bw.slice(0,10),resolved=resolveWall(day+'T08:05','first','免打扰后目标');if(resolved.issue)return{...result,...resolved,status:'时间需确认'};target=resolved.epoch;}
 result.target=target;result.targetText=wallAt(target).replace('T',' ').slice(0,16)+(dnd?'（免打扰顺延目标，非准点保证）':'');
 const end=deadline.epoch+60000;
 if(done(r))result.status='已完成，提醒已取消';
 else if(r.timeNeedsConfirmation)result.status='时间需确认：既有提醒挂起，不消费';
 else if(r.consumed)result.status='本截止版本已消费，不重复提交';
 else if(!sim.todoOn)result.status='待办总开关已关闭，不发布';
 else if(!r.established&&base<clockEpoch())result.status='基础提醒时间已过，本次不安排、不补发；可改到未来时间';
 else if(mode==='due'?target>=end:target>=deadline.epoch)result.status=dnd?'免打扰顺延后超出本模式有效窗，已跳过':'提醒点等于或晚于截止，超出本模式有效窗，已跳过';
 else if(!sim.permission)result.status='待办可保存；通知权限/渠道未允许';
 else if(!sim.background)result.status='后台执行/解锁受限，暂不能评估发布；不承诺必达';
 else result.status=(dnd?'免打扰中，目标顺延至08:05；':'')+(sim.exact?'系统已接受安排（模拟），实际可能延迟或漏发':'提醒可能晚到，超过本模式有效窗将不再显示');
 return result;
}
function updateReminderPreview(){if(!draft||draft.m!=='todo')return;const host=$('#reminder-preview');if(!host)return;host.replaceChildren();const p=reminderPlan(draft.data);host.append(el('div','group-title','提醒预览'),drow('截止',draft.data.due?(draft.data.due+' '+(draft.data.time||'仅日期，隐含23:59')):'未设'),drow('基础点',p.baseText),drow('DND后目标',p.targetText),drow('当前状态',p.issue||p.status));if(p.mode==='due')host.append(help('仅在所选occurrence的截止分钟 [S, next minute) 尝试一次；系统可能错过整分钟。'));else host.append(help('必须严格在截止前。自定义等于截止不等同“截止时”。1/7天按日历日；10分钟/1小时按实际时长。'));
 if(p.overlap){host.append(button('选择第一次 −04:00',()=>{draft.data.occurrence='first';draft.data.reminderOccurrence='first';updateReminderPreview();}),button('选择第二次 −05:00',()=>{draft.data.occurrence='second';draft.data.reminderOccurrence='second';updateReminderPreview();}));host.append(help('取消/返回不覆盖原有效记录，未选不能保存；选中后仍受DND和有效窗约束。'));}
}
function publishGate(r,at=clockEpoch()){
 const p=reminderPlan(r);if(sim.readFail.has('todo'))return'读取失败，不认领/不提交';if(p.issue||r.timeNeedsConfirmation)return'时间需确认，挂起不消费';if(done(r)||p.mode==='off'||!sim.todoOn)return'已完成或关闭，旧回调被过滤';if(r.consumed)return'本截止版本已消费，不重复发布';if(!r.established)return'未建立有效周期，不补建历史排程';if(!sim.background)return'系统未允许执行/尚未解锁，不能声称已触发';if(!sim.permission)return'通知权限/渠道拒绝，不声称已通知';
 if(p.mode==='due'?at>=p.deadline+60000:at>=p.deadline)return'已超本模式有效窗，跳过';if(at<p.base)return'基础点未到，不提前发布';const hour=Number(wallAt(at).slice(11,13));if(hour>=22||hour<8)return'免打扰中，挂起到08:05目标，不消费';if(at<p.target)return'等待免打扰后目标，不消费';
 r.consumed=true;const n={id:nextId('notice'),todoId:r.id,revision:r.revision,generation:r.generation,epoch:sim.epoch,title:r.title,sound:soundFor(r),status:'已提交通知请求（模拟）'};sim.notifications.push(n);changed();return'已提交通知请求（模拟），不是用户看见/听见的证明';
}
function scanExisting(){DB.todos.forEach(r=>{const p=reminderPlan({...r,timeNeedsConfirmation:false});if(p.issue&&r.established)r.timeNeedsConfirmation=true;});}
function calendarFor(h,ym){const first=ym+'-01',count=new Date(Date.UTC(Number(ym.slice(0,4)),Number(ym.slice(5,7)),0)).getUTCDate(),offset=(new Date(first+'T12:00:00Z').getUTCDay()+6)%7,keys=new Set(habitDays(h)),grid=el('div','calendar-grid');['一','二','三','四','五','六','日'].forEach(w=>grid.append(el('span','calendar-week',w)));for(let i=0;i<offset;i++)grid.append(el('span'));for(let n=1;n<=count;n++){const d=ym+'-'+String(n).padStart(2,'0'),inactive=d<h.createdDay||d>TODAY,label=d<h.createdDay?'创建前，不适用':d>TODAY?'尚未到':keys.has(d)?'已打卡':'未打卡',cell=el('div','calendar-day'+(inactive?' inactive':'')+(d===TODAY?' today':'')+(keys.has(d)&&!inactive?' checked':''));cell.setAttribute('aria-label',d+' '+label+(d===TODAY?' 今天':''));cell.append(el('span','num',String(n)));if(!inactive&&keys.has(d))cell.append(svgIcon('i-check'));grid.append(cell);}return grid;}
function habitCalendar(h){let ym=h.calendarMonth||TODAY.slice(0,7);const box=el('section','group calendar'),bar=el('div','monthbar'),previous=button('上月',()=>{h.calendarMonth=monthShift(ym,-1);renderDetail();}),next=button('下月',()=>{h.calendarMonth=monthShift(ym,1);renderDetail();});previous.disabled=ym<=h.createdDay.slice(0,7);next.disabled=ym>=TODAY.slice(0,7);bar.append(previous,el('span','mlab num',ym),next);box.append(el('div','group-title','历史日历 · 只读'),bar,calendarFor(h,ym));const details=el('details','calendar-text');details.append(el('summary','','查看按日文本'));const count=new Date(Date.UTC(Number(ym.slice(0,4)),Number(ym.slice(5,7)),0)).getUTCDate();for(let n=1;n<=count;n++){const d=ym+'-'+String(n).padStart(2,'0');details.append(help(d+' · '+(d<h.createdDay?'创建前，不适用':d>TODAY?'尚未到':habitDays(h).includes(d)?'已打卡':'未打卡')));}box.append(details,help('日历格没有点击动作，不能补记或修改过去/未来日期。'));return box;}
function habitAction(id,undo,requestDate=TODAY){const h=findRecord('habits',id);if(!h)return;if(sim.readFail.has('habits')){toast('习惯读取失败');return;}if(sim.crossDay){sim.crossDay=false;setClock(addDay(TODAY,1)+'T00:00:01.000');}if(requestDate!==TODAY){renderDetail();openDialog({title:'日期已变化，请确认今天的操作',body:['未写入昨天，也未静默改为新今天。刷新后请重新点今天打卡/撤销。'],primary:{label:'刷新并返回',fn:renderDetail}});return;}if(!writeOK()){toast('保存失败，今日状态与历史保留，请重试');return;}const checked=isChecked(h);if(undo&&!checked){toast('今天尚未打卡');return;}if(!undo&&checked){toast('今天已打卡，不重复记');return;}DB.checkIns=DB.checkIns.filter(c=>!(c.habitId===id&&c.dateKey===TODAY));if(!undo)DB.checkIns.push({habitId:id,dateKey:TODAY});changed();renderDetail();toast(undo?'已撤销今天打卡（候选）':'今天已打卡');}
function nextDue(t){if(t.repeat==='每日')return addDay(t.due,1);if(t.repeat==='每周')return addDay(t.due,7);if(t.repeat==='每月')return calendarExpiry(t.due,1,'月');return calendarExpiry(t.due,1,'年');}
function completeTodo(t){if(done(t))return false;t.seg='done';t.doneAt=sim.now;t.generation++;if(t.repeat!=='不重复'&&!t.nextId){const next={...clone(t),id:nextId('todo'),due:nextDue(t),seg:'later',doneAt:null,nextId:null,revision:1,generation:1,consumed:false,mode:'inherit',sound:'inherit',established:false,src:'repeat'};next.seg=todoSegment(next);const p=reminderPlan(next);next.established=!!p.base&&p.base>=clockEpoch()&&!p.issue;DB.todos.push(next);t.nextId=next.id;}return true;}
let quickUndo=null;
function completeLocal(t){if(!writeOK()){toast('保存失败，完成状态和下一期均未改变');return;}if(!completeTodo(t)){toast('这条待办已完成');return;}quickUndo={id:t.id,until:Date.now()+5000,next:t.nextId};changed();renderDetail();const host=$('#dc-detail-body'),b=button('撤销刚完成「'+t.title+'」（5秒内）',()=>uncompleteTodo(t,true),'undo-bar');host.prepend(b);setTimeout(()=>b.remove(),5000);toast(t.nextId?'完成已保存，仅生成一条下一期':'完成已保存');}
function uncompleteTodo(t,quick){if(!findRecord('todo',t.id)){toast('对象已删除，不能撤销复活');return;}if(quick&&(!quickUndo||quickUndo.id!==t.id||Date.now()>=quickUndo.until)){toast('快速撤销窗口已结束，可用取消完成');return;}if(!writeOK()){toast('保存失败，原完成状态保留');return;}if(quick&&quickUndo.next)DB.todos=DB.todos.filter(x=>x.id!==quickUndo.next);t.seg='later';t.seg=todoSegment(t);t.doneAt=null;if(quick)t.nextId=null;changed();renderDetail();toast(quick?'已撤销本次完成及其生成条目':'已取消完成；不回收已生成下一期，不增加提醒额度');}
/* ==================== 对话卡：同源对象、折线、日期与笔记请求门 ==================== */
function recordCard(m,id){const r=findRecord(m,id);if(!r)return buildResultCard({mod:m,sum:'记录已失效',status:'',statusLabel:'已失效'});const fields=fieldsFor(m,r).map(([k,v])=>({k,v:String(v??'—')}));const actions=[{label:'查看',fn:()=>openDetail(m,id,'chat')},{label:'修改',fn:()=>prefillDraft('修改'+DC_META[m].name+'「'+recordTitle(m,r)+'」：')}];if(m!=='todo')actions.push({label:'删除',danger:true,fn:()=>deleteRecord(m,id)});const card=buildResultCard({mod:m,sum:(r.edited?'已修改 · ':'已保存 · ')+recordTitle(m,r),fields,actions});card.dataset.recordId=id;card.dataset.recordMod=m;return card;}
function trendData(ym,dir='out'){return Array.from({length:6},(_,i)=>{const month=monthShift(ym,i-5),rows=DB.ledger.filter(l=>l.date.startsWith(month)&&l.dir===dir),fen=rows.reduce((n,l)=>n+Math.round(l.amt*100),0);return{month,fen,count:rows.length};});}
function trendCard(ym='2026-09',dir='out'){
 const values=trendData(ym,dir),label=dir==='in'?'收入':'支出',card=buildResultCard({mod:'ledger',sum:values[0].month+'—'+ym+' '+label+'趋势',fields:[{k:'所选月',v:ym},{k:'所选月'+label,v:money(values[5].fen/100)}]});
 if(sim.readFail.has('ledger')||sim.trendVariant==='fail'){card.append(buildFail('趋势读取失败','失败不补0，不用旧图冒充当前结果。','重试趋势',()=>{sim.trendVariant='normal';sim.readFail.delete('ledger');card.replaceWith(trendCard(ym,dir));}));return card;}
 if(!values.some(v=>v.count)){card.append(help('这段时间没有'+label+'记录；不伪造全0折线。'));return card;}
 const figure=el('figure','trend'),svg=document.createElementNS('http://www.w3.org/2000/svg','svg');svg.setAttribute('viewBox','0 0 300 180');svg.setAttribute('class','trend-svg');svg.setAttribute('role','img');svg.setAttribute('aria-label',values.map(v=>v.month+' '+money(v.fen/100)+(v.count?'':' 无'+label)).join('；'));
 const shape=(tag,attrs)=>{const n=document.createElementNS('http://www.w3.org/2000/svg',tag);Object.entries(attrs).forEach(([k,v])=>n.setAttribute(k,v));svg.append(n);return n;};const max=Math.max(...values.map(v=>v.fen),1),nice=Math.pow(10,Math.floor(Math.log10(max))),top=Math.ceil(max/nice)*nice;
 for(let i=0;i<=4;i++){const y=12+i*36;shape('line',{x1:42,x2:288,y1:y,y2:y,class:'trend-grid'});const amount=top*(4-i)/4/100,txt=shape('text',{x:38,y:y+4,'text-anchor':'end',class:'trend-axis'});txt.textContent=amount>=1000?(amount/1000).toFixed(1)+'k':amount.toFixed(0);}
 const pts=values.map((v,i)=>[48+i*46,156-v.fen/top*144]);shape('polyline',{points:pts.map(p=>p.join(',')).join(' '),class:'trend-line'});pts.forEach(([x,y],i)=>{const c=shape('circle',{cx:x,cy:y,r:2,class:'trend-point'}),title=document.createElementNS('http://www.w3.org/2000/svg','title');title.textContent=values[i].month+' '+money(values[i].fen/100);c.append(title);const t=shape('text',{x,y:176,'text-anchor':'middle',class:'trend-axis'});t.textContent=values[i].month.slice(5);});
 figure.append(svg,el('figcaption','field-help','金额单位：元；k=千元。纵轴从0起，6个月不抽样。'));card.append(figure);
 const details=el('div');details.hidden=true;values.forEach(v=>details.append(drow(v.month,money(v.fen/100)+(v.count?'':' · 无'+label),true)));const toggle=button('查看逐月金额',()=>{details.hidden=!details.hidden;toggle.textContent=details.hidden?'查看逐月金额':'收起逐月金额';toggle.setAttribute('aria-expanded',String(!details.hidden));},'expand');toggle.setAttribute('aria-expanded','false');card.append(toggle,details);
 // 分类按整数分做最大余数分配，稳定同余按分类名打平；仅演示确定性，不替代正式F05验收。
 const groups={};DB.ledger.filter(l=>l.dir===dir&&l.date.startsWith(ym)).forEach(l=>groups[l.cat]=(groups[l.cat]||0)+Math.round(l.amt*100));const entries=Object.entries(groups).sort((a,b)=>b[1]-a[1]||a[0].localeCompare(b[0])),total=entries.reduce((n,e)=>n+e[1],0);if(total){const shares=entries.map(([cat,fen],i)=>({cat,fen,p:Math.floor(fen*1000/total),rem:fen*1000%total,i}));let left=1000-shares.reduce((n,s)=>n+s.p,0);[...shares].sort((a,b)=>b.rem-a.rem||a.i-b.i).slice(0,left).forEach(s=>s.p++);card.append(el('div','group-title','所选月分类'));shares.forEach(s=>card.append(drow(s.cat,money(s.fen/100)+' · '+(s.p/10).toFixed(1)+'%')));}
 return card;
}
function dateDemo(kind){showView('view-chat');const tomorrow=addDay(TODAY,1),sentence='提醒我明天领外卖';if(kind==='ambiguous'){appendAgent('“七点”是早上还是晚上？请确认具体时刻。未创建待办。',[]);return;}if(kind==='lunar'){const card=buildResultCard({mod:'kit',sum:'农历查询（合成示例）',fields:[{k:'公历',v:tomorrow},{k:'农历',v:'十月十九（固定合成展示，非真实历法计算）'},{k:'干支',v:'丙午年（合成）'},{k:'生肖',v:'马（合成）'},{k:'节气',v:'小雪后（合成）'},{k:'星座',v:'射手座（合成）'}],actions:[{label:'复制',fn:()=>copyText('农历合成示例 · '+tomorrow)}]});appendAgent('显式农历查询保留全卡，不创建待办。',[card]);return;}if(!sim.online||!sim.key){appendAgent('离线/无密钥不新增自由自然语言待办分支。请到数据中心手动添加。',[buildResultCard({mod:'todo',sum:'手动管理仍可用',statusLabel:'本地',actions:[{label:'手动新增待办',fn:()=>{openList('todo','chat');openForm('todo');}}]})]);return;}if(kind==='internal')appendAgent('',[buildResultCard({mod:'kit',sum:'日期解析（模拟内部调用分支）',fields:[{k:'原句',v:sentence},{k:'解析日期',v:tomorrow}],disclose:'最终D+1，不把取今天的中间值当结果；不要求每次调用小工具。'})]);if(!writeOK()){appendAgent('',[buildResultCard({mod:'todo',failed:true,sum:'待办未保存',reason:'模拟写入失败，未创建任务；可重试。',actions:[{label:'重试',fn:()=>dateDemo(kind)}]})]);return;}const r={...defaults('todo'),id:nextId('todo'),title:'领外卖',due:tomorrow};r.seg=todoSegment(r);const p=reminderPlan(r);r.established=!!p.base&&p.base>=clockEpoch();DB.todos.push(r);changed();appendAgent('已保存待办，到期为 '+tomorrow+'。',[recordCard('todo',r.id)]);}
function noteMatches(query){return DB.notes.filter(n=>!query||(n.title+'\n'+n.body).includes(query)).sort((a,b)=>b.updatedAt.localeCompare(a.updatedAt)||a.id.localeCompare(b.id));}
function noteSearch(query='充电器'){
 if(sim.readFail.has('notes')){appendAgent('',[buildResultCard({mod:'notes',failed:true,sum:'笔记读取失败',reason:'不是未命中；其它域仍可用。',actions:[{label:'重试',fn:()=>retryRead('notes',()=>noteSearch(query))}]})]);return;}
 const matches=noteMatches(query),card=buildResultCard({mod:'notes',sum:'找到'+matches.length+'条（本地）',disclose:'仅本地展示标题。模型回填候选仅计数；本原型没有真实出站请求。'});
 matches.forEach(n=>card.append(button(recordTitle('notes',n),()=>openDetail('notes',n.id,'chat'),'source-link')));if(!matches.length)card.append(help('没有找到相关笔记；不会上传整库凑数。'));appendAgent('',[card]);diagnostics('普通笔记检索：模拟出站0次；不传已存标题/正文。');
}
function noteBudget(matches){let remaining=20000;const selected=[];for(const n of matches){if(selected.length>=20||remaining<=0)break;const chars=Array.from((n.title||'')+'\n'+n.body),take=Math.min(chars.length,remaining);selected.push({id:n.id,partial:take<chars.length,codePoints:take});remaining-=take;}return{selected,used:20000-remaining,omitted:matches.length-selected.length};}
function noteSummary(query='充电器'){
 if(!sim.key||!sim.online){appendAgent('模型不可用；笔记本地存取照常，当前请求保留，可稍后重试。',[]);return;}if(sim.readFail.has('notes')){noteSearch(query);return;}const matches=noteMatches(query);if(!matches.length){appendAgent('没有命中笔记，不发送整库；请调整关键词。',[]);return;}const budget=noteBudget(matches),body=['这是模拟LLM流程，不会真正联网。','目标：'+sim.provider,'用途：根据当前命中笔记总结。将读取'+budget.selected.length+'条，共'+budget.used+' Unicode码点；仅当前请求授权，不延续至无关轮。',budget.omitted||budget.selected.some(s=>s.partial)?'本次仅使用'+budget.selected.length+'条；'+budget.selected.filter(s=>s.partial).length+'条为部分内容，其余'+budget.omitted+'条未读取。':'仅发送命中的必要内容，不自动上传整本。'];
 const generate=()=>{sim.explained.add(sim.provider);sim.noteRequests++;const card=buildResultCard({mod:'notes',sum:'依据'+budget.selected.length+'条笔记（模拟生成）',disclose:body[3]});card.append(help('这里演示来源与读取范围，不伪造真实模型回答。'));budget.selected.forEach(s=>{const n=findRecord('notes',s.id);card.append(button((n?recordTitle('notes',n):'来源已删除')+(s.partial?' · 部分内容':''),()=>openDetail('notes',s.id,'chat'),'source-link'));});card.append(help('下一轮普通话题不会自动继续发送这些已存笔记。'));appendAgent('',[card]);diagnostics('模拟授权请求次数 '+sim.noteRequests+'；只记录合成id、计数和状态，不记录正文。');};
 if(!sim.explained.has(sim.provider)){openDialog({title:'将向模型服务商发送命中笔记',body:[...body,'来源预览：'+budget.selected.map(s=>recordTitle('notes',findRecord('notes',s.id))+(s.partial?'（部分）':'')).join('、')],primary:{label:'同意并发送（模拟）',fn:generate}});}else{const card=buildResultCard({mod:'notes',sum:'将读取'+budget.selected.length+'条笔记',disclose:body[3],actions:[{label:'生成回复（模拟）',fn:generate},{label:'取消',fn:()=>toast('已取消，未增加模拟发送次数')}]});appendAgent('',[card]);}
}
function replyEngine(text,via){const result=t=>[{text:t}];
 if(/每天吃药/.test(text)&&!/习惯|重复待办/.test(text))return result('你想建立每天打卡的习惯，还是每天到期的重复待办？未确认前不创建。');
 if(/根据.*笔记|笔记.*总结|总结.*笔记/.test(text)){noteSummary(/体检/.test(text)?'体检':/全部|预算/.test(text)?'':'充电器');return[];}
 if(/找.*笔记|笔记.*查找|充电器/.test(text)){noteSearch(/体检/.test(text)?'体检':'充电器');return[];}
 if(/农历/.test(text)){dateDemo('lunar');return[];}
 if(/明天.*七点|下下周/.test(text))return result('请确认具体日期与早上/晚上，不猜测、不丢失时刻；当前无记录写入。');
 if(/提醒.*明天/.test(text)){dateDemo('direct');return[];}
 if(/统计|半年|花了多少/.test(text))return[{card:trendCard(/9月|9 月/.test(text)?'2026-09':TODAY.slice(0,7))}];
 if(/笔记|记一下：/.test(text)){if(/删/.test(text)){const matches=noteMatches(/充电器/.test(text)?'充电器':'');if(matches.length>1){const c=buildMultiCard({mod:'notes',sum:'请选择要删除的笔记',rows:matches.map(n=>({id:n.id,title:recordTitle('notes',n),desc:n.updatedAt})),onOk:r=>deleteRecord('notes',r.id)});return[{card:c}];}if(matches[0])deleteRecord('notes',matches[0].id);return[];}if(/记一下|新增/.test(text)){const body=text.replace(/^.*?[：:]/,'');if(!writeOK())return[{card:{mod:'notes',failed:true,sum:'笔记保存失败',reason:'没有写入，原请求仍在对话，可重试。'}}];const n={...defaults('notes'),id:nextId('notes'),body,updatedAt:sim.now,createdAt:sim.now,src:via==='voice'?'voice':'manual'};const e=validateDraft('notes',n);if(e)return result(e.text);DB.notes.push(n);changed();return[{card:recordCard('notes',n.id)}];}}
 if(/习惯/.test(text)){const name=text.split(/[：:]/).pop().replace(/^新增习惯/,'').trim();if(/新增/.test(text)&&name){const h={...defaults('habits'),id:nextId('habits'),name};const e=validateDraft('habits',h);if(e)return result(e.text);if(!writeOK())return result('习惯保存失败，没有新增。');DB.habits.push(h);changed();return[{card:recordCard('habits',h.id)}];}return result('习惯只允许今天打卡。可从数据中心查看只读历史并进行当天操作。');}
 if(/删/.test(text)&&/牛奶/.test(text)){const matches=DB.items.filter(i=>i.name==='牛奶');return[{card:buildMultiCard({mod:'item',sum:'请选择要删除的牛奶',rows:matches.map(i=>({id:i.id,title:i.name,desc:i.cat+' · '+i.expiry})),onOk:r=>deleteRecord('item',r.id)})}];}
 if(/记一笔/.test(text)){const all=[...text.matchAll(/(午饭|午餐|打车|地铁|咖啡|晚饭)\s*(\d+(?:\.\d+)?)/g)];if(all.length){const out=[];for(const x of all){const r={...defaults('ledger'),id:nextId('ledger'),title:x[1],cat:/打车|地铁/.test(x[1])?'交通':'餐饮',amt:x[2],date:/昨天/.test(text)?addDay(TODAY,-1):TODAY,src:via==='voice'?'voice':'manual'};const e=validateDraft('ledger',r);if(e||!writeOK()){out.push({card:{mod:'ledger',failed:true,sum:'这一笔未保存',reason:e?.text||'模拟写入失败，其余逐笔处理'}});continue;}DB.ledger.push(r);changed();out.push({card:recordCard('ledger',r.id)});}return[{text:'逐笔处理，共'+all.length+'笔，结果分别如下。'},...out];}}
 const match=text.match(/(\d+(?:\.\d+)?)\s*(斤|公斤|kg|lb)/i);if(match){const r={...defaults('weight'),id:nextId('weight'),value:match[1],inputUnit:match[2]==='斤'?'jin':match[2]==='lb'?'lb':'kg',src:via==='voice'?'voice':'manual'},e=validateDraft('weight',r);if(e)return result(e.text);if(!writeOK())return result('保存失败，未新增体重。');DB.weight.unshift(r);changed();return[{card:recordCard('weight',r.id)}];}
 if(/bmi/i.test(text)){const w=lastWeight(false);if(!w||!state.heightCm)return result('缺少体重或身高，请先本地补充。');return[{card:{mod:'kit',sum:'BMI · '+(w.kg/(state.heightCm/100)**2).toFixed(1),fields:[{k:'说明',v:'只呈现数值，不作健康评价'}],actions:[{label:'复制',fn:()=>copyText('BMI '+(w.kg/(state.heightCm/100)**2).toFixed(1))}]}}];}
 if(/到期|过期/.test(text)){const rows=DB.items.filter(i=>!i.handled&&daysTo(i.expiry)<=7);return[{card:{mod:'item',sum:'找到'+rows.length+'件物品',rows:rows.map(i=>({id:i.id,name:i.name,cat:i.cat,val:fmtDays(daysTo(i.expiry)),tone:daysTone(daysTo(i.expiry))}))}}];}
 return result(!sim.online||!sim.key?'这句不在离线固定句式范围；六类管理可从数据中心手动添加，无需密钥或网络。':'这是本地模拟回复，不是真实LLM。可用演示控制选择笔记、趋势、日期等合成路径，或到数据中心手动管理。');
}
function buildInitialFlow(){messages=[];msgSeq=0;state.olderLoaded=1;flow().replaceChildren();appendAgent('',[buildBriefingCard()],'08:05');appendAgent('六类数据都能在数据中心本地管理。这里沿用暖管家对话，所有内容只是合成演示。',[]);if(DB.weight[0])appendAgent('',[recordCard('weight',DB.weight[0].id)]);if(DB.ledger[0])appendAgent('',[recordCard('ledger',DB.ledger[0].id)]);scrollToBottom(false);}
function buildNokeyGuide(){messages=[];flow().replaceChildren();appendAgent('你好，我是 CC Helper。没有密钥也可以在数据中心手动管理六类数据；自由对话和语音需要联网配置。本页不会接收真实密钥。',[buildBriefingCard(),buildResultCard({mod:'todo',sum:'本地手动管理',statusLabel:'可用',actions:[{label:'打开数据中心',fn:()=>showView('view-dc')},{label:'查看模拟设置',fn:()=>showView('view-settings')}]})]);}
function buildClearedGuide(){messages=[];flow().replaceChildren();appendAgent('对话已清空。六类业务数据不受影响。',[]);}
function tryLoadOlder(){/* 当前候选不伪造重新出现的历史；旧截图和旧记录保留于磁盘。 */}
function cardReminderMilk(){const i=findRecord('item','it2');return i?{mod:'item',sum:'到期提醒 · '+i.name+' · '+fmtDays(daysTo(i.expiry)),fields:[{k:'到期日',v:i.expiry},{k:'说明',v:'模拟物品渠道，仍按既有规则'}],actions:[{label:'查看',fn:()=>openDetail('item',i.id,'chat')},{label:'先别提醒',fn:()=>{i.ack=true;changed();toast('已先别提醒，台账保留');}}]}:{mod:'item',sum:'原物品已删除',statusLabel:'已失效',status:''};}
/* ==================== 六类只读 widget 投影（同源，共享真实计算时间） ==================== */
function computeWidget(){const snapshot={revision:sim.revision,computedAt:localStamp(),dateKey:TODAY,monthKey:TODAY.slice(0,7),zone:sim.zone,theme:resolveTheme(),cards:{}};
 MODS.forEach(m=>{if(sim.readFail.has(m)){snapshot.cards[m]={error:true};return;}const r=rowsOf(m);if(!r.length){snapshot.cards[m]={empty:true};return;}
 if(m==='todo'){const active=r.filter(x=>!done(x)),counts=todoCounts();snapshot.cards.todo={counts,total:active.length,titles:active.sort((a,b)=>(a.due||'9999').localeCompare(b.due||'9999')).slice(0,3).map(x=>({id:x.id,title:x.title,due:x.due||'未设日期'}))};}
 if(m==='item'){const active=r.filter(x=>!x.handled);snapshot.cards.item={total:active.length,rows:active.sort((a,b)=>a.expiry.localeCompare(b.expiry)).slice(0,3).map(x=>({id:x.id,title:x.name,due:fmtDays(daysTo(x.expiry))}))};}
 if(m==='notes')snapshot.cards.notes={total:r.length,rows:r.slice().sort((a,b)=>b.updatedAt.localeCompare(a.updatedAt)||a.id.localeCompare(b.id)).slice(0,3).map(x=>({id:x.id,title:recordTitle(m,x)}))};
 if(m==='habits')snapshot.cards.habits={total:r.length,rows:r.map(x=>({id:x.id,title:x.name,status:isChecked(x)?'今天已打卡':'今天未打卡',streak:streak(x)}))};
 if(m==='ledger'){const total=monthLedger(TODAY.slice(0,7)).out;snapshot.cards.ledger={month:TODAY.slice(0,7),amount:total,count:DB.ledger.filter(x=>x.date.startsWith(TODAY.slice(0,7))&&x.dir==='out').length};}
 if(m==='weight'){const sorted=r.slice().sort((a,b)=>(b.date+' '+b.time).localeCompare(a.date+' '+a.time)),latest=sorted[0],previous=sorted[1];snapshot.cards.weight={id:latest.id,value:weightDisp(latest.kg),date:latest.date,change:previous?latest.kg-previous.kg:null};}
 });return snapshot;}
function recomputeWidget(){sim.widget=computeWidget();sim.widgetOld=false;}
function redrawOldWidget(){if(!sim.widget)recomputeWidget();sim.widgetOld=true;}
function widgetChanged(){recomputeWidget();renderSystem();diagnostics('已重新计算同源摘要，computedAt='+sim.widget.computedAt+'；launcher是否显示仍受系统影响');}
function widgetRow(m,row){const b=button('',()=>{if(m==='ledger')openList('ledger','system');else if(m==='weight'&&!row.empty)openDetail('weight',row.id,'system');else if(row.id)openDetail(m,row.id,'system');else openList(m,'system');},'widget-row');b.append(el('span','widget-title',row.title),el('span','widget-meta',row.meta||''));return b;}
function widgetHtml(m,snap){const meta=DC_META[m],card=el('article','widget-card '+(m==='notes'?'widget-note':'widget-'+m));card.append(button(meta.name+' · 打开',()=>openList(m,'system'),'widget-heading'));
 if(snap?.error)card.append(help('读取失败，非空库。'));else if(snap?.empty)card.append(button('还没有'+meta.name+'，打开应用添加',()=>openList(m,'system'),'widget-empty'));
 else if(m==='todo'&&snap){card.append(el('div','widget-count num','逾期 '+snap.counts.overdue+' · 今天 '+snap.counts.today));snap.titles.forEach(r=>card.append(widgetRow(m,{id:r.id,title:r.title,meta:r.due})));if(!snap.titles.length)card.append(help('没有未完成待办'));}
 else if(m==='item'&&snap){snap.rows.forEach(r=>card.append(widgetRow(m,{id:r.id,title:r.title,meta:r.due})));if(!snap.rows.length)card.append(help('没有待管理物品'));}
 else if(m==='notes'&&snap)snap.rows.forEach(r=>card.append(widgetRow(m,r)));
 else if(m==='habits'&&snap)snap.rows.forEach(r=>card.append(widgetRow(m,{id:r.id,title:r.title,meta:r.status+' · 连续'+r.streak+'天'})));
 else if(m==='ledger'&&snap){card.append(button(snap.month+' · 支出 '+money(snap.amount),()=>{listState.ledger.ym=snap.month;openList('ledger','system');},'widget-value'));if(snap.count===0)card.append(help('本月无支出'));}
 else if(m==='weight'&&snap){card.append(button(snap.value,()=>openDetail('weight',snap.id,'system'),'widget-value'),help(snap.date+(snap.change===null?'':' · 较上次 '+(snap.change>=0?'+':'')+weightDisp(Math.abs(snap.change)).replace(' kg',' kg'))));}
 if((snap?.total||0)>(snap?.rows?.length||snap?.titles?.length||0))card.append(help('另有'+((snap.total)-(snap.rows?.length||snap.titles?.length||0))+'条，打开查看'));
 if(sim.widgetOld&&sim.widget){card.append(help('显示上次计算于 '+sim.widget.computedAt+' 的快照；可能不是当前数据。'));}else if(snap)card.append(help('计算于 '+sim.widget.computedAt));
 return card;}
function renderWidgetPanel(){if(!sim.widget)recomputeWidget();const host=$('#system-body');host.replaceChildren();const snap=sim.widget;host.append(help('六类只读固定摘要。无桌面完成、打卡、录入或筛选；真实刷新周期与launcher表现未验。'));
 if(sim.widgetSize==='small')host.classList.add('widget-small');else host.classList.remove('widget-small');
 if(sim.widgetSize==='large')host.classList.add('widget-large');else host.classList.remove('widget-large');
 if($('#demo-large')?.checked)host.classList.add('large-type');else host.classList.remove('large-type');
 MODS.forEach(m=>host.append(widgetHtml(m,snap.cards[m])));
 const foot=el('div','system-actions');foot.append(button('重绘旧快照（不更新计算时间）',()=>{redrawOldWidget();renderWidgetPanel();}),button('重新计算投影（非刷新保证）',widgetChanged));host.append(foot);
}
/* ==================== 模拟系统通知：逐条身份与幂等动作 ==================== */
function noticeRows(){return sim.notifications.slice().sort((a,b)=>a.title.localeCompare(b.title));}
// 完成事务自身会递增 todo.generation。先判定该通知已记录的成功提交，否则会把成功回调后的新generation误认为陈旧通知。
function noticeStatus(n){const t=findRecord('todo',n.todoId);if(n.epoch!==sim.epoch)return'清空后该提醒已失效';if(!t)return'该待办已删除';if(n.status==='已完成（内存模拟保存）')return n.status;if(done(t))return'这条待办已完成';if(t.revision!==n.revision||t.generation!==n.generation)return'该提醒已失效（旧版本）';return n.status;}
function retryNoticeAfterReconcile(n){const t=findRecord('todo',n.todoId);if(!t){n.status='该待办已删除';renderSystem();return;}if(t.revision!==n.revision||t.generation!==n.generation){n.status='该提醒已失效（旧版本）';renderSystem();return;}if(done(t)){n.status='这条待办已完成';renderSystem();return;}n.status='已提交通知请求（模拟）';applyNoticeComplete(n);}
function applyNoticeComplete(n){const status=noticeStatus(n);if(status!=='已提交通知请求（模拟）'){n.status=status;diagnostics(status+'；旧动作未修改共享对象');renderSystem();return;}if(!writeOK()){n.status='未能保存完成状态，打开本地详情核对';toast(n.status);renderSystem();return;}if(sim.notificationResult==='fail'){n.status='未能保存完成状态，打开本地详情核对';toast(n.status);renderSystem();return;}if(sim.notificationResult==='unknown'){n.status='结果未确认，打开本地详情核对';toast(n.status);renderSystem();return;}const t=findRecord('todo',n.todoId);if(!t||noticeStatus(n)!=='已提交通知请求（模拟）'){n.status=noticeStatus(n);renderSystem();return;}completeTodo(t);n.status='已完成（内存模拟保存）';changed();renderSystem();toast('已完成（内存模拟）；不代表Android通知action实测');}
function buildNotificationPanel(){const host=$('#system-body');host.replaceChildren();host.append(help('模拟系统通知面（非产品UI），至少三条独立子项；系统分组摘要不增加声音或消费。划掉只移除此条显示，不完成任务。'));
 if(!sim.notifications.length){host.append(buildEmpty('当前没有已提交通知','可在演示控制里执行通知提交或载入分组场景。','回对话查看演示',()=>gotoChat()));return;}
 const group=el('div','notification-group'),summaryRows=noticeRows(),summaryStatuses=summaryRows.map(noticeStatus),completedCount=summaryStatuses.filter(s=>s==='已完成（内存模拟保存）'||s==='这条待办已完成').length;group.append(el('div','system-disclaimer','CC Helper · 待办通知组（合成）· '+summaryRows.length+'条独立通知 · '+completedCount+'条已完成 · 摘要无额外声音/消费'));
 summaryRows.forEach(n=>{const sub=el('article','notification-child'),status=noticeStatus(n);sub.append(el('div','nhead',n.title),help('声音：'+(n.sound==='sound'?'有声（服从系统限制）':'静默')+' · 截止版本 '+n.revision+' · '+status));sub.append(button('查看待办',()=>{if(status.includes('已删除')||status.includes('已失效')){const m=el('div','card');m.append(el('div','sum',status),button('回待办列表',()=>openList('todo','system')));sub.append(m);return;}openDetail('todo',n.todoId,'system');}));if(status==='已提交通知请求（模拟）')sub.append(button('完成',()=>applyNoticeComplete(n)));if(status==='未能保存完成状态，打开本地详情核对'||status==='结果未确认，打开本地详情核对'){sub.append(button('打开本地详情核对',()=>{const t=findRecord('todo',n.todoId);if(t)openDetail('todo',t.id,'system');else diagnostics('对象已失效，未恢复数据');}));sub.append(button('核对当前状态后重试同一动作',()=>retryNoticeAfterReconcile(n)));}sub.append(button('划掉此通知（不完成）',()=>{sim.notifications=sim.notifications.filter(x=>x.id!==n.id);renderSystem();toast('只移除此通知显示，不改变待办或消费');}));group.append(sub);});host.append(group);
}
function openSystem(kind,from='view-chat'){systemKind=kind;systemOrigin=from;showView('view-system');$('#system-title').textContent=kind==='widgets'?'模拟桌面 widget':'模拟系统通知';renderSystem();}
function renderSystem(){if(!$('#view-system')?.classList.contains('active'))return;if(systemKind==='widgets')renderWidgetPanel();else buildNotificationPanel();}
function seedNotices(){const active=DB.todos.filter(t=>!done(t));while(active.length<3){const t={...defaults('todo'),id:nextId('todo'),title:['买水果','寄回图书','预约牙医'][active.length%3],due:addDay(TODAY,1),time:'15:00',seg:'later',established:true,mode:'default'};DB.todos.push(t);active.push(t);}sim.notifications=[];active.slice(0,3).forEach((t,i)=>{t.established=true;t.mode='due';t.consumed=true;t.sound=i===1?'sound':'silent';sim.notifications.push({id:nextId('notice'),todoId:t.id,revision:t.revision||1,generation:t.generation||1,epoch:sim.epoch,title:t.title,sound:t.sound,status:'已提交通知请求（模拟）'});});changed();}
function clearModule(m,completedOnly=false){const title=completedOnly?'清除已完成待办':'清空'+DC_META[m].name;openDialog({title:title+'？',body:[m==='habits'&&!completedOnly?'受影响：全部习惯及全部打卡记录。':'受影响：'+(completedOnly?'所有已完成待办。':'全部'+DC_META[m].name+'数据。'),'其它域与用户偏好不受影响。此操作不可撤销。'],danger:{label:title,fn:()=>{if(!writeOK()){toast('清空失败，数据仍保留，可重试');return;}if(completedOnly)DB.todos=DB.todos.filter(t=>!done(t));else DB[DOMAIN[m]]=[];if(m==='habits'&&!completedOnly)DB.checkIns=[];changed();renderList(m);toast(title+'（内存模拟）');}}});}
function clearAllData(){openDialog({title:'清空全部数据？',body:['受影响：物品、账目、待办、体重、笔记、习惯及其打卡、模型密钥与临时态。','保留：用户偏好。此操作不可撤销。'],danger:{label:'清空全部数据',fn:()=>{if(!writeOK()){toast('清空失败，数据仍保留');return;}MODS.forEach(m=>DB[DOMAIN[m]]=[]);DB.checkIns=[];sim.notifications=[];sim.epoch++;sim.key=false;applyScenario('nokey');changed();toast('六类数据已清空；用户偏好保留（内存模拟）');}}});}
function resetDemo(){guardScene(()=>{Object.keys(DB).forEach(k=>{if(Array.isArray(INITIAL_DB[k]))DB[k]=clone(INITIAL_DB[k]);});sim.notifications=[];sim.readFail.clear();sim.writeFail=false;sim.permission=true;sim.exact=true;sim.background=true;sim.online=true;sim.key=true;sim.widget=null;sim.widgetOld=false;sim.revision++;sim.epoch++;TODAY='2026-11-26';sim.now='2026-11-26T10:00:00.000';sim.zone='Asia/Shanghai';syncClockControls();buildInitialFlow();gotoChat();changed();diagnostics('已重置全部合成数据；模拟当地墙钟 '+sim.now.replace('T',' ')+' · '+sim.zone);toast('已重置合成数据，不影响任何真实数据');});}
function normalizeSimClock(value){
 const m=/^(\d{4}-\d{2}-\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,3}))?)?$/.exec(value||'');
 if(!m||!validDate(m[1])||Number(m[2])>23||Number(m[3])>59||Number(m[4]||0)>59)return null;
 return m[1]+'T'+m[2]+':'+m[3]+':'+(m[4]||'00')+'.'+(m[5]||'').padEnd(3,'0');
}
function syncClockControls(){$('#demo-now').value=sim.now;$('#demo-zone').value=sim.zone;}
function setClock(value){const normalized=normalizeSimClock(value);if(!normalized){diagnostics('模拟时钟格式无效，未应用；请填写有效日期和时分，可含秒/毫秒。');return;}sim.zone=$('#demo-zone')?.value||sim.zone;sim.now=normalized;TODAY=sim.now.slice(0,10);syncClockControls();state.systemDark=$('#dp-sysdark')?.checked||false;scanExisting();recomputeWidget();refreshVisible();diagnostics('模拟当地墙钟 '+sim.now.replace('T',' ')+' · '+sim.zone+'。该计算仅为原型；重算不增加提醒次数。');}
// 专项样本仍进入同一共享库；仅重新加载该专项才开启新的模拟截止版本，不借提交补建已过基础点。
function seedTimeScene(scene){
 const config={
  'B9-REMINDER':{title:'提醒规则 · 专项合成样本',now:'2026-11-26T10:00:00.000',zone:'Asia/Shanghai',due:'2026-11-26',time:'',mode:'default'},
  'B9-WINDOW':{title:'截止分钟窗 · 专项合成样本',now:'2026-11-26T15:00:20.000',zone:'Asia/Shanghai',due:'2026-11-26',time:'15:00',mode:'due'},
  'B9-DST':{title:'DST时间需确认 · 专项合成样本',now:'2027-03-14T03:00:00.000',zone:'America/New_York',due:'2027-03-14',time:'02:30',mode:'default'},
 }[scene];
 sim.now=config.now;sim.zone=config.zone;TODAY=sim.now.slice(0,10);
 let r=DB.todos.find(t=>t.demoScene===scene);
 const data={...defaults('todo'),id:r?.id||nextId('todo'),demoScene:scene,title:config.title,due:config.due,time:config.time,mode:config.mode,zone:config.zone,revision:(r?.revision||0)+1,generation:(r?.generation||0)+1,seg:'today',doneAt:null,nextId:null,consumed:false,established:true,timeNeedsConfirmation:scene==='B9-DST',note:'演示种子：本周期在基础点前已建立；重新加载专项才开始新模拟版本，提交不补建历史排程。'};
 if(r)Object.assign(r,data);else{r=data;DB.todos.push(r);}
 sim.notifications=sim.notifications.filter(n=>n.todoId!==r.id);
 syncClockControls();changed();openList('todo');openDetail('todo',r.id);
 return r;
}
function setScenario(s){sim.scene=s;state.scenario=s==='nokey'?'nokey':(s==='offline'||s==='B9-LOCAL')?'offline':s==='notify'?'notify':'normal';sim.key=s!=='nokey'&&s!=='offline'&&s!=='B9-LOCAL';sim.online=s!=='offline'&&s!=='B9-LOCAL';
 if(s==='B9-LOCAL'||s==='offline'){sim.key=false;sim.online=false;}
 if(s==='B9-TREND'){sim.trendVariant='normal';gotoChat();appendAgent('',[trendCard('2026-09')]);}
 if(s==='B9-DATE'){gotoChat();dateDemo('internal');appendAgent('显式农历查询：',[dateDemoCard('lunar')]);}
 if(s==='B9-NOTE'){gotoChat();noteSearch('充电器');noteSummary('充电器');}
 if(s==='B9-HABIT'){openList('habits');const h=DB.habits[0];if(h)openDetail('habits',h.id);}
 if(s==='B9-REMINDER'||s==='B9-WINDOW'||s==='B9-DST')seedTimeScene(s);
 if(s==='B9-NOTIFY'||s==='B9-GROUP'){seedNotices();openSystem('notifications');}
 if(s==='B9-WIDGET'){recomputeWidget();openSystem('widgets');}
 if(s==='B9-ACTION'){gotoChat();appendAgent('',[buildResultCard(cardWeight135())]);}
 if(s==='B9-LOCAL'||s==='offline'){showView('view-dc');}
 if(s==='normal'||s==='nokey'||s==='offline'||s==='notify'){if(s==='nokey')buildNokeyGuide();else buildInitialFlow();if(s==='notify')openSystem('notifications');else gotoChat();}
 applyScenario(state.scenario);applyTheme();diagnostics('当前 '+s+'；对话首页保持不变，深链仅是演示入口。');}
function dateDemoCard(kind){return buildResultCard({mod:'kit',sum:'农历查询（合成示例）',fields:[{k:'公历',v:addDay(TODAY,1)},{k:'农历',v:'合成占位，不是真实历法'},{k:'干支',v:'合成字段'},{k:'生肖',v:'合成字段'},{k:'节气',v:'合成字段'},{k:'星座',v:'合成字段'}],disclose:'完整卡字段示意，不是工具计算结果。'});}
/* ==================== 设置与演示控制面板 ==================== */
function refreshSettingsValues(){const key=$('#set-keymask');if(key)key.textContent=sim.key?'已配置（合成模拟）':'未配置';const u=$('#set-unit-val');if(u)u.textContent={kg:'公斤（kg）',jin:'斤',lb:'磅（lb)'}[state.unit];const t=$('#set-threshold-val');if(t)t.textContent=state.threshold+' 天';const h=$('#set-height-val');if(h)h.textContent=state.heightCm+' cm';const th=$('#set-theme-val');if(th)th.textContent=THEME_LABELS[state.theme];const g=$('#set-todo-default-val');if(g)g.textContent=modeLabels[sim.globalMode]||'产品默认';const s=$('#set-todo-sound-val');if(s)s.textContent=sim.globalSound==='sound'?'有声（系统限制）':'静默';const p=$('#set-permission-val');if(p)p.textContent=sim.permission?'已允许（模拟）':'未允许（模拟）';const x=$('#set-exact-val');if(x)x.textContent=sim.exact?'可用（模拟，不保证准点）':'未允许（模拟）';}
function wireSettings(){
 $('#set-key-input').addEventListener('click',()=>openDialog({title:'演示密钥开关',body:['不接收、不保存真实密钥。点击后只改变本地演示可用性。'],primary:{label:'模拟配置密钥',fn:()=>{sim.key=true;state.scenario='normal';refreshSettingsValues();updateVoiceState();toast('密钥状态已切为模拟可用');}}}));
 $('#set-key-clear').addEventListener('click',()=>openDialog({title:'模拟清除密钥？',body:['只影响合成演示，不接触真实密钥。'],danger:{label:'切换为未配置',fn:()=>{sim.key=false;state.scenario='nokey';refreshSettingsValues();updateVoiceState();toast('已切换无密钥模拟');}}}));
 $('#set-dnd').addEventListener('click',()=>openDialog({title:'免打扰时段（示例固定值）',body:['待办 22:00–08:00落窗顺延至08:05目标。目标不是送达保证；超本模式有效窗则跳过。']}));
 $('#set-sysnotify').addEventListener('click',()=>toast('这是权限演示状态，不会打开真实系统设置'));
 $('#set-todo-default').addEventListener('click',()=>openDialog({title:'待办默认提醒时间',radios:{options:Object.entries(modeLabels).filter(([v])=>['default','10m','1h','1d','7d','due','off'].includes(v)).map(([value,label])=>({value,label})),value:sim.globalMode,onPick:v=>{sim.globalMode=v;refreshSettingsValues();changed();toast('已更新模拟全局默认；单条显式设置不覆盖');}}}));
 $('#set-todo-sound').addEventListener('click',()=>openDialog({title:'待办默认声音',radios:{options:[{label:'静默',value:'silent'},{label:'有声（服从系统）',value:'sound'}],value:sim.globalSound,onPick:v=>{sim.globalSound=v;refreshSettingsValues();}}}));
 $('#set-unit').addEventListener('click',()=>openDialog({title:'体重显示单位',radios:{options:[{label:'公斤（kg）',value:'kg'},{label:'斤',value:'jin'},{label:'磅（lb）',value:'lb'}],value:state.unit,onPick:v=>{state.unit=v;refreshVisible();refreshSettingsValues();}}}));
 $('#set-height').addEventListener('click',()=>openDialog({title:'身高',input:{value:String(state.heightCm)},primary:{label:'保存',fn:(_s,v)=>{const n=Number(v);if(!n||n<100||n>250){toast('身高超出范围');return;}state.heightCm=n;refreshSettingsValues();}}}));
 $('#set-target').addEventListener('click',()=>toast('本原型只演示既有设置项'));
 $('#set-threshold').addEventListener('click',()=>openDialog({title:'临期阈值',radios:{options:[3,7,15,30].map(n=>({label:n+'天',value:n})),value:state.threshold,onPick:v=>{state.threshold=Number(v);changed();refreshVisible();}}}));
 $('#set-theme').addEventListener('click',()=>openDialog({title:'主题',radios:{options:[{label:'浅色',value:'light'},{label:'深色',value:'dark'},{label:'跟随系统',value:'system'}],value:state.theme,onPick:(v,label)=>{state.theme=v;applyTheme();toast('主题已切换为「'+label+'」');}}}));
 $('#set-lang').addEventListener('click',()=>toast('界面语言为演示占位'));
 $('#set-export').addEventListener('click',()=>openDialog({title:'备份预览（模拟）',body:['包含六类数据、习惯打卡与偏好；不包含密钥和对话历史。','失败态可通过对应域读取故障演示。'],primary:{label:'查看合成备份摘要',fn:()=>toast('仅显示合成数据摘要；没有写入文件')}}));
 [['ledger',false],['todo',true],['items',false],['weight',false],['notes',false],['habits',false]].forEach(([key,completed])=>{const id=key==='items'?'item':key;if(id==='todo')$('#set-clear-todone').addEventListener('click',()=>clearModule('todo',true));else{const buttonEl=$('#set-clear-'+(id==='item'?'items':id));buttonEl?.addEventListener('click',()=>clearModule(id,false));}});
 $('#set-clear-all').addEventListener('click',clearAllData);$('#set-note-reset').addEventListener('click',()=>{sim.explained.clear();toast('笔记出网说明记忆已重置（合成）');});
}
function wireDemoPanel(){
 $('#demo-load').addEventListener('click',()=>guardScene(()=>setScenario($('#demo-scenario').value)));
 $('#dp-sysdark').addEventListener('change',e=>{state.systemDark=e.target.checked;if(state.theme==='system')applyTheme();});
 $('#demo-width').addEventListener('change',e=>$('.phone').style.width=e.target.value+'px');
 $('#demo-large').addEventListener('change',e=>{
  $('.phone').classList.toggle('demo-large',e.target.checked);
  $$('.view').forEach(v=>v.classList.toggle('demo-large',e.target.checked));
  if(systemKind==='widgets')renderWidgetPanel();
 });
 $('#demo-widget-size').addEventListener('change',e=>{sim.widgetSize=e.target.value;if(systemKind==='widgets')renderWidgetPanel();});
 // 演示时钟（step=0.001，字段值可带秒/毫秒）：改字段只提示、不生效；点「应用时钟」才经 normalizeSimClock 统一归一化后写入 sim.now
 $('#demo-now').addEventListener('change',()=>diagnostics('模拟时钟输入已修改，尚未应用；点「应用时钟 / 重算已有提醒」后生效。'));
 $('#demo-zone').addEventListener('change',e=>sim.zone=e.target.value);
 $('#demo-clock').addEventListener('click',()=>setClock($('#demo-now').value));
 $('#demo-readfail').addEventListener('click',()=>{const m=$('#demo-domain').value;if(sim.readFail.has(m))sim.readFail.delete(m);else sim.readFail.add(m);refreshVisible();diagnostics(DC_META[m].name+(sim.readFail.has(m)?'读取失败（非空态）':'读取已恢复'));});
 $('#demo-empty').addEventListener('click',()=>{const m=$('#demo-domain').value;openDialog({title:'清空'+DC_META[m]+'合成数据？',body:['只影响内存合成样本，可重置演示恢复。'],danger:{label:'清空合成数据',fn:()=>{DB[DOMAIN[m]]=[];if(m==='habits')DB.checkIns=[];changed();refreshVisible();}}});});
 $('#demo-writefail').addEventListener('change',e=>sim.writeFail=e.target.checked);
 $('#demo-permission').addEventListener('change',e=>{sim.permission=e.target.checked;refreshSettingsValues();});$('#demo-exact').addEventListener('change',e=>{sim.exact=e.target.checked;refreshSettingsValues();});$('#demo-background').addEventListener('change',e=>sim.background=e.target.checked);$('#demo-action-result').addEventListener('change',e=>sim.notificationResult=e.target.value);
 $('#demo-midnight').addEventListener('click',()=>{sim.crossDay=true;diagnostics('下一次习惯操作会在提交前跨到次日；仅操作当天，不补记。');});
 $('#demo-provider').addEventListener('click',()=>{sim.provider=sim.provider.includes('A')?'模型服务商 B（合成目标）':'模型服务商 A（合成目标）';toast('目标已切换为'+sim.provider);});
 $('#demo-budget').addEventListener('click',()=>{DB.notes=Array.from({length:22},(_,i)=>({id:'budget'+i,title:'合成笔记'+i,body:'预算演示文本。'.repeat(55),updatedAt:'2026-11-'+String(26-Math.floor(i/3)).padStart(2,'0')+'T10:00',createdAt:'2026-11-01T10:00',src:'manual'}));changed();toast('已载入22条合成笔记，可请求按笔记总结；不会联网');});
 $('#demo-notifications').addEventListener('click',()=>{seedNotices();openSystem('notifications','view-chat');});$('#demo-widgets').addEventListener('click',()=>{recomputeWidget();openSystem('widgets','view-chat');});
 $('#dp-inject').addEventListener('click',()=>{gotoChat();appendAgent('这是一条合成模拟回复，不调用真实模型。',[],nowT());});$('#dp-reset').addEventListener('click',resetDemo);
 $('#dp-toggle').addEventListener('click',()=>{const body=$('#dp-body'),collapsed=body.hidden;body.hidden=!collapsed;$('#dp-toggle .tgl').textContent=collapsed?'收起':'展开';$('#dp-toggle').setAttribute('aria-expanded',String(collapsed));});
 const tools=$('#demo-tools');[['动作行','B9-ACTION'],['本地管理','B9-LOCAL'],['趋势空态','empty'],['趋势读取失败','fail'],['趋势极值/零月','extreme'],['日期歧义追问','ambiguous'],['精简日期卡','internal'],['农历完整卡','lunar'],['笔记本地检索','noteSearch'],['笔记按需总结','noteSummary'],['习惯打卡/撤销','habit'],['通知有效窗提交','publish'],['通知旧版本','old'],['习惯跨日确认','midnight']].forEach(([label,kind])=>tools.append(button(label,()=>runTool(kind),'dp-btn')));
}
function runTool(kind){
 if(kind==='B9-ACTION'){gotoChat();appendAgent('',[recordCard('weight',DB.weight[0].id)]);return;}
 if(kind==='B9-LOCAL'){sim.key=false;sim.online=false;openList('item');diagnostics('无key/断网；本地管理仍可用。');return;}
 if(kind==='empty'||kind==='fail'||kind==='extreme'){sim.trendVariant=kind;if(kind==='empty')DB.ledger=DB.ledger.filter(l=>l.date>='2026-10');if(kind==='extreme')DB.ledger.push({id:nextId('ledger'),date:'2026-04-02',cat:'医疗',title:'合成极值',amt:100000,dir:'out'});gotoChat();appendAgent('',[trendCard('2026-09')]);return;}
 if(['ambiguous','internal','lunar'].includes(kind)){dateDemo(kind);return;}
 if(kind==='noteSearch'){gotoChat();noteSearch('充电器');return;}if(kind==='noteSummary'){gotoChat();noteSummary('充电器');return;}
 if(kind==='habit'){const h=DB.habits[0];if(h){openList('habits');openDetail('habits',h.id);}return;}
 if(kind==='midnight'){sim.crossDay=true;const h=DB.habits[0];if(h){openList('habits');openDetail('habits',h.id);habitAction(h.id,false);}return;}
 // 提交工具只评估当前打开的待办详情样本：不改写截止/模式/是否已建立，不替过点新建补建周期；评估后按当前状态重绘所在页。
 if(kind==='publish'){
  const r=$('#view-dc-detail').classList.contains('active')&&currentDetail?.m==='todo'?findRecord('todo',currentDetail.id):null;
  if(!r){diagnostics('未评估：请先打开一条待办详情（如加载 B9-WINDOW）；提交工具只评估当前所看样本，不改写其它记录。');return;}
  const before=reminderPlan(r).status,result=publishGate(r,clockEpoch());
  refreshVisible();
  diagnostics('「'+r.title+'」提交前状态：'+before+'；发布门结果：'+result);
  return;
 }
 if(kind==='old'){seedNotices();const n=sim.notifications[0],t=findRecord('todo',n.todoId);t.generation++;diagnostics('注入旧generation；该提醒动作不得修改当前待办。');openSystem('notifications');return;}
}
function wireNav(){
 $$('.back-btn').forEach(b=>b.addEventListener('click',()=>showView(b.dataset.back)));
 $('#dc-list-back').addEventListener('click',()=>state.navFrom.list==='dc'?showView('view-dc'):state.navFrom.list==='chat'?gotoChat():showView('view-dc'));
 $('#dc-add').addEventListener('click',()=>openForm(currentMod));
 $('#dc-detail-back').addEventListener('click',()=>{if(currentDetail?.from==='chat')gotoChat();else if(currentDetail?.from==='system')openSystem(systemKind,'view-chat');else openList(currentDetail?.m||currentMod);});
 $('#form-back').addEventListener('click',leaveForm);$('#record-form').addEventListener('submit',e=>{e.preventDefault();saveDraft();});
 $('#system-back').addEventListener('click',()=>showView(systemOrigin));
}
function wireChat(){
 $('#btn-dc').addEventListener('click',()=>showView('view-dc'));$('#btn-settings').addEventListener('click',()=>showView('view-settings'));
 $('#btn-more').addEventListener('click',e=>{e.stopPropagation();$('#menu-pop').hidden=!$('#menu-pop').hidden;});
 $('#menu-clear-history').addEventListener('click',()=>{$('#menu-pop').hidden=true;openDialog({title:'清空对话历史？',body:['仅影响本机对话消息；六类业务数据完全不受影响。','此操作不可撤销。'],danger:{label:'清空对话',fn:buildClearedGuide}});});
 $('#fab-latest').addEventListener('click',()=>scrollToBottom(true));const input=$('#chat-input');input.addEventListener('input',()=>{syncInputOrigin();autoGrow();updateSendState();updateVoiceState();});$('#send-btn').addEventListener('click',sendCurrent);wireVoice();$('#msg-flow').addEventListener('scroll',updateFab);
 $$('#quick-bar .qbtn').forEach(b=>b.addEventListener('click',()=>sendText(b.dataset.q)));$('#banner-act').addEventListener('click',()=>state.scenario==='offline'?toast('断网演示：去演示控制切换场景'):showView('view-settings'));
 $('#msg-flow').addEventListener('contextmenu',e=>{const msg=e.target.closest('.msg');if(msg){e.preventDefault();openCopySheet(messages.find(m=>m.el===msg));}});
}
function applyScenario(s){state.scenario=s;sim.key=s!=='nokey'&&s!=='offline';sim.online=s!=='offline';$('#banner').hidden=s==='normal'||s==='notify';if(s==='nokey'){$('#banner-txt').textContent='本地规则模式（能力受限）· 手动管理仍可用';$('#banner-act').textContent='去设置';}if(s==='offline'){$('#banner-txt').textContent='连接不上服务；六类本地管理仍可用';$('#banner-act').textContent='重试';}$('#notify-card').hidden=s!=='notify';refreshSettingsValues();updateVoiceState();}
function init(){
 buildInitialFlow();wireChat();wireSettings();wireNav();wireDemoPanel();refreshSettingsValues();
 $('#set-todo-on').addEventListener('change',e=>{sim.todoOn=e.target.checked;refreshVisible();});$('#set-expiry-on').addEventListener('change',e=>diagnostics('物品提醒开关仅为合成示意，不改真实渠道'));
 $('#notify-open').addEventListener('click',()=>openSystem('notifications','view-chat'));$('#notify-ack').addEventListener('click',()=>{const i=findRecord('item','it2');if(i)i.ack=true;$('#notify-card').hidden=true;toast('已先别提醒；台账保留（模拟）');});
 sim.widget=computeWidget();const params=new URLSearchParams(location.search),scene=params.get('scenario');if(scene&&['normal','nokey','offline','notify'].includes(scene)){$('#demo-scenario').value=scene;applyScenario(scene);if(scene==='nokey')buildNokeyGuide();}else applyScenario('normal');updateSendState();applyTheme();
}
document.addEventListener('DOMContentLoaded',init);
