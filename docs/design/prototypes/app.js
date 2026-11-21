/* ============================================================
   CC Helper · Android 对话原型 · 交互逻辑（模拟数据，无真实后端）
   版本 2026-11-22-2（android-prototype-1）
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
const TODAY = '2026-11-21';
const state = {
  scenario: 'normal',        // normal | nokey | offline | notify
  briefingFail: true,        // 简报「待办」块读取失败演示（PRO-AC-10）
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
function fmtKeyMask() { return state.scenario === 'nokey' ? null : 'sk-e••••••••3f9a'; }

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
      row.addEventListener('click', () => openDetail('item', r.id, 'chat'));
      wrap.appendChild(row);
    });
    card.appendChild(wrap);
    if (c.pageHint) card.appendChild(el('div', 'page-hint', c.pageHint));
  } else if (c.fields) {
    const shown = c.fields.slice(0, 3);
    const rest = c.fields.slice(3);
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
  head.appendChild(el('span', 'brief-date num', '2026-11-21 周六'));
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
  if (state.briefingFail) {
    b3.appendChild(el('div', 'bfail', '读取失败'));
    b3.appendChild(el('div', 'bsub', '待办数据暂不可用，其余数据正常'));
  } else {
    const r1 = el('div', 'brow');
    r1.appendChild(el('span', 'bl', '今日到期'));
    r1.appendChild(el('span', 'bn num', '1'));
    b3.appendChild(r1);
    const r2 = el('div', 'brow');
    r2.appendChild(el('span', 'bl', '已逾期'));
    r2.appendChild(el('span', 'bn num', '1'));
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
    acts.appendChild(ok); acts.appendChild(cancel);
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
  return f.scrollHeight - f.scrollTop - f.clientHeight < 80;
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
  const show = !nearBottom() && messages.length > 0 && $('#view-chat').classList.contains('active');
  fab.hidden = !show;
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
  const d = new Date();
  return String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
}

function ledgerCardData(title, amt, cat, date, isNew) {
  return {
    mod: 'ledger', sum: '已记一笔支出 · ' + money(amt), status: 'ok',
    fields: [
      { k: '分类', v: cat },
      { k: '日期', v: date + (date === TODAY ? '（今天）' : '') },
      { k: '金额', v: money(amt), num: true },
    ],
    more: isNew ? [] : [
      { k: '收支方向', v: '支出' },
      { k: '来源', v: '对话录入（manual）' },
    ],
    disclose: isNew ? '' : '多笔语句只取第一笔；分类未指明时按语义映射',
  };
}

function replyEngine(text, via) {
  const out = [];
  const numMatch = text.match(/(\d+(?:\.\d+)?)/);
  // AD-011 ④：语音来源的落库口径（voice）；文本输入仍为 manual
  const srcLabel = via === 'voice' ? '语音（voice）' : '对话录入（manual）';

  if (/删/.test(text) && /牛奶/.test(text)) {
    out.push({ text: '库里有 3 件牛奶，我先列出来，你选要删的那件。' });
    out.push({ card: 'multi-milk' });
    return out;
  }
  if (/(斤|公斤|kg)/i.test(text) && numMatch) {
    const raw = parseFloat(numMatch[1]);
    const unit = /斤/.test(text) ? '斤' : (/(公斤|kg)/i.test(text) ? '公斤' : '斤');
    const kg = unit === '斤' ? raw / 2 : raw;
    out.push({ text: '记好了：听到 ' + raw + ' ' + unit + '，按 ' + kg.toFixed(1) + ' 公斤入账，记在今天。' });
    out.push({ card: { mod: 'weight', sum: '已记一次体重 · ' + kg.toFixed(1) + ' 公斤',
      fields: [{ k: '记录值', v: kg.toFixed(1) + ' 公斤', num: true }, { k: '日期', v: TODAY + '（今天）' }, { k: '采用单位', v: '公斤（' + unit + ' 换算）' }],
      more: [{ k: '存储值', v: Math.round(kg * 1000) + ' g', num: true }, { k: '来源', v: srcLabel }],
      disclose: unit === '斤' ? '听到 ' + raw + ' 斤 → 记为 ' + kg.toFixed(1) + ' 公斤' : '',
      actions: ['view-weight', 'edit', 'del'] } });
    DB.weight.unshift({ id: 'w' + (DB.weight.length + 1) + Date.now(), date: TODAY, time: nowT(), kg, src: srcLabel });
    return out;
  }
  if (/记/.test(text) && numMatch && /(午|早|晚|饭|餐|宵|咖啡|地铁|打车|买|奶茶|水果|零食)/.test(text)) {
    const amt = parseFloat(numMatch[1]);
    const catMap = [[/午|餐|饭/, '餐饮'], [/咖啡/, '餐饮'], [/地铁|打车|交通/, '交通'], [/买|购/, '日用']];
    let cat = '其他支出';
    for (const [re, c] of catMap) { if (re.test(text)) { cat = c; break; } }
    out.push({ text: '记好了：' + (cat === '餐饮' ? '这顿' : '这笔') + '支出 ' + money(amt) + '，分类' + cat + '，记在今天。' });
    const id = 'lg' + Date.now();
    DB.ledger.unshift({ id, date: TODAY, cat, title: cat === '餐饮' ? '午餐' : text.slice(0, 8), amt, dir: 'out', src: srcLabel });
    out.push({ card: { mod: 'ledger', sum: '已记一笔支出 · ' + money(amt),
      fields: [{ k: '分类', v: cat }, { k: '日期', v: TODAY + '（今天）' }, { k: '金额', v: money(amt), num: true }],
      more: [{ k: '收支方向', v: '支出' }, { k: '来源', v: srcLabel }, { k: '备注', v: '—' }],
      actions: [{ label: '查看', fn: () => openDetail('ledger', id, 'chat') }, 'edit', 'del'] } });
    return out;
  }
  if (/到期|过期/.test(text)) {
    const n = DB.items.filter(i => !i.handled && daysTo(i.expiry) >= 0 && daysTo(i.expiry) <= 7).length;
    out.push({ text: '这周到期的一共 ' + n + ' 件，我先给你前 2 件。' });
    out.push({ card: 'query-week' });
    return out;
  }
  if (/继续/.test(text)) {
    out.push({ text: '剩下 1 件在这里，已经全部列出。' });
    out.push({ card: 'query-week-2' });
    return out;
  }
  if (/bmi/i.test(text)) {
    const w = lastWeight(false);
    const h = state.heightCm;
    const bmi = w ? (w.kg / Math.pow(h / 100, 2)).toFixed(1) : null;
    if (!h) {
      out.push({ text: '还没有记录身高，算不了 BMI。到「设置 · 瘦了么」补一下身高，或直接告诉我。' });
      return out;
    }
    out.push({ text: '按身高 ' + h + ' cm、今天体重 ' + w.kg.toFixed(1) + ' kg 算，BMI 是 ' + bmi + '。' });
    out.push({ card: { mod: 'kit', sum: 'BMI · ' + bmi,
      fields: [{ k: '身高', v: h + ' cm', num: true }, { k: '体重（今日）', v: w.kg.toFixed(1) + ' kg', num: true }, { k: '计算口径', v: '体重 ÷ 身高²' }],
      more: [{ k: '所在区间', v: '18.5–23.9（当前 ' + bmi + '）', num: true }, { k: '区间参考', v: '18.5 以下 · 18.5–23.9 · 24–27.9 · 28 及以上' }],
      disclose: 'BMI 仅呈现数值与所在区间，不构成健康结论。',
      actions: [{ label: '复制', fn: () => copyText('BMI ' + bmi + '（身高 ' + h + ' cm，体重 ' + w.kg.toFixed(1) + ' kg）') }] } });
    return out;
  }
  if (/月|花了多少|支出/.test(text)) {
    const m = monthLedger('2026-11');
    out.push({ text: '11 月到今天：支出 ' + money(m.out) + '、收入 ' + money(m.inn) + '，共 ' + m.n + ' 笔。' });
    out.push({ card: { mod: 'ledger', sum: '11 月账目合计',
      fields: [{ k: '月份', v: '2026-11' }, { k: '支出合计', v: money(m.out), num: true }, { k: '收入合计', v: money(m.inn), num: true }],
      more: [{ k: '笔数', v: '共 ' + m.n + ' 笔（支出 ' + m.nOut + ' · 收入 ' + m.nIn + '）', num: true }],
      actions: [{ label: '查看', fn: () => { showView('view-dc-list'); $('#dc-list-title').textContent = '记账'; renderList('ledger'); $('#dc-list-body').scrollTop = 0; state.navFrom.list = 'chat'; } }] } });
    return out;
  }
  if (/修改|改一下/.test(text)) {
    out.push({ text: '好的，要改哪一项：金额、分类，还是日期？' });
    return out;
  }
  if (/(密钥|key)/i.test(text)) {
    out.push({ text: '密钥不能在对话里显示。到「设置 · AI 能力」可以查看掩码或更换。' });
    return out;
  }
  if (/(股市|行情|天气|新闻)/.test(text)) {
    out.push({ text: '我主要负责物品保质期、记账、待办、体重和小工具计算，行情类问题答不了，怕说错。先记点什么吗？' });
    return out;
  }
  out.push({ text: '这句我暂时理解不了，怕记错不乱猜。可以换成固定句式（例如「记一笔午餐 35」），也可以去数据中心核对，或到设置配置密钥后使用完整对话。' });
  return out;
}

/* 预制卡片工厂（演示消息流用） */
function cardLedger35() {
  return { mod: 'ledger', sum: '已记一笔支出 · ¥35.00', status: 'ok',
    fields: [{ k: '分类', v: '餐饮' }, { k: '日期', v: TODAY + '（今天）' }, { k: '金额', v: '¥35.00', num: true }],
    more: [{ k: '收支方向', v: '支出' }, { k: '来源', v: '对话录入（manual）' }, { k: '备注', v: '—' }],
    actions: [{ label: '查看', fn: () => openDetail('ledger', 'lg1', 'chat') }, { label: '修改', fn: () => prefillDraft('修改这笔账（午餐 ¥35.00）：') }, { label: '删除', danger: true, fn: confirmDeleteLedger35 }] };
}
function cardWeight135() {
  return { mod: 'weight', sum: '已记一次体重 · 67.5 公斤', status: 'ok',
    fields: [{ k: '记录值', v: '67.5 公斤', num: true }, { k: '日期', v: TODAY + '（今天）' }, { k: '采用单位', v: '公斤（斤换算）' }],
    more: [{ k: '存储值', v: '67500 g', num: true }, { k: '来源', v: '对话录入（manual）' }],
    disclose: '听到 135 斤 → 记为 67.5 公斤',
    actions: [{ label: '查看', fn: () => openDetail('weight', 'w1', 'chat') }, { label: '修改', fn: () => prefillDraft('修改这次体重（67.5 公斤）：') }, { label: '删除', danger: true, fn: confirmDeleteWeight }] };
}
function cardItemMilk() {
  return { mod: 'item', sum: '已记一件物品 · 牛奶', status: 'ok',
    fields: [{ k: '分类', v: '冷藏' }, { k: '生产日期', v: '2026-11-15' }, { k: '保质期', v: '6 个月' }],
    more: [{ k: '到期日', v: '2027-05-15' }, { k: '剩余天数', v: '175 天', num: true }, { k: '状态', v: '时间充足' }],
    actions: [{ label: '查看', fn: () => openDetail('item', 'it1', 'chat') }, { label: '修改', fn: () => prefillDraft('修改「牛奶（冷藏）」：') }, { label: '删除', danger: true, fn: () => toast('演示：删除前会先出确认卡（见下方流程）') }] };
}
function cardQueryWeek(page2) {
  const rows = DB.items
    .filter(i => !i.handled && daysTo(i.expiry) >= 0 && daysTo(i.expiry) <= 7)
    .sort((a, b) => daysTo(a.expiry) - daysTo(b.expiry))
    .map(i => ({ name: i.name, cat: i.cat, val: fmtDays(daysTo(i.expiry)), tone: daysTone(daysTo(i.expiry)), id: i.id }));
  if (!page2) {
    const shown = rows.slice(0, 2);
    return { mod: 'item', sum: '找到 ' + rows.length + ' 件物品本周到期', status: 'ok', rows: shown,
      pageHint: rows.length > 2 ? '还有 ' + (rows.length - 2) + ' 件，可以说「继续」看下一页' : '已全部列出' };
  }
  const rest = rows.slice(2);
  return { mod: 'item', sum: '第 2 页 · 剩余 ' + rest.length + ' 件', status: 'ok', rows: rest, pageHint: '已全部列出' };
}
function cardAckYogurt() {
  return { mod: 'item', sum: '已先别提醒「酸奶」', status: 'ok',
    fields: [{ k: '物品', v: '酸奶（冷藏）' }, { k: '生效', v: '2026-11-20 起' }, { k: '台账', v: '保留在统计中' }],
    actions: [{ label: '查看', fn: () => openDetail('item', 'it6', 'chat') }] };
}
function cardLedger6() {
  return { mod: 'ledger', sum: '已记一笔支出 · ¥6.00', status: 'ok',
    fields: [{ k: '分类', v: '交通' }, { k: '日期', v: '2026-11-19' }, { k: '金额', v: '¥6.00', num: true }],
    more: [{ k: '收支方向', v: '支出' }, { k: '来源', v: '对话录入（manual）' }],
    actions: [{ label: '查看', fn: () => openDetail('ledger', 'lg4', 'chat') }] };
}
function cardStatsOct() {
  return { mod: 'ledger', sum: '10 月账目合计', status: 'ok',
    fields: [{ k: '月份', v: '2026-10' }, { k: '支出合计', v: '¥1,842.30', num: true }, { k: '收入合计', v: '¥0.00', num: true }],
    more: [{ k: '笔数', v: '共 8 笔（支出 8 · 收入 0）', num: true }] };
}
function cardReminderMilk() {
  const card = { mod: 'item', sum: '到期提醒 · 牛奶还剩 3 天', status: 'ok',
    fields: [{ k: '物品', v: '牛奶（常温）' }, { k: '到期日', v: '2026-11-24' }, { k: '剩余天数', v: '3 天', num: true }],
    actions: [
      { label: '查看', fn: () => openDetail('item', 'it2', 'chat') },
      { label: '先别提醒', fn: ackMilkReminder },
      { label: '已处理', fn: handleMilkReminder },
    ] };
  return card;
}
function ackMilkReminder() {
  const it = DB.items.find(i => i.id === 'it2');
  if (it) it.ack = true;
  appendAgent('好的，先不再提醒这件牛奶，它仍保留在台账和统计里。', [buildResultCard({ mod: 'item', sum: '已先别提醒「牛奶（常温）」', status: 'ok', fields: [{ k: '物品', v: '牛奶（常温）' }, { k: '生效', v: TODAY + ' 起' }, { k: '台账', v: '保留在统计中' }], actions: [{ label: '查看', fn: () => openDetail('item', 'it2', 'chat') }] })], nowT());
}
function handleMilkReminder() {
  appendAgent('', [buildConfirmCard({ mod: 'item', q: '要把「牛奶（常温 · 2026-11-24）」标记为已处理吗？', scope: '标记后它退出统计与提醒；台账保留这条记录。', okLabel: '标记已处理', destructive: false,
    onOk: (cardEl) => {
      const it = DB.items.find(i => i.id === 'it2');
      if (it) it.handled = true;
      cardEl.replaceWith(buildResultCard({ mod: 'item', sum: '已标记已处理 · 牛奶（常温）', status: 'ok', fields: [{ k: '物品', v: '牛奶（常温）' }, { k: '生效', v: TODAY }, { k: '台账', v: '保留记录，退出统计与提醒' }] }));
      toast('已标记已处理');
    },
    onCancel: (cardEl) => { replaceConfirmCancelled(cardEl, 'item', '要把「牛奶（常温）」标记为已处理吗？'); } })], nowT());
  scrollToBottom(true);
}
function confirmDeleteLedger35() {
  appendAgent('', [buildConfirmCard({ mod: 'ledger', q: '要删除「午餐 · ¥35.00（今天）」这笔账吗？', scope: '删除后不再出现在账目列表与月度统计中；本月其他账目不受影响。', irreversible: '此操作不可撤销。', okLabel: '删除', destructive: true,
    onOk: (cardEl) => {
      const i = DB.ledger.findIndex(l => l.id === 'lg1');
      if (i >= 0) DB.ledger.splice(i, 1);
      cardEl.replaceWith(buildResultCard({ mod: 'ledger', sum: '已删除 1 笔账目 · 午餐', status: 'ok', fields: [{ k: '金额', v: '¥35.00', num: true }, { k: '原日期', v: TODAY }, { k: '删除时间', v: TODAY + ' ' + nowT() }] }));
      toast('已删除');
    },
    onCancel: (cardEl) => replaceConfirmCancelled(cardEl, 'ledger', '要删除「午餐 · ¥35.00」这笔账吗？') })], nowT());
  scrollToBottom(true);
}
function confirmDeleteWeight() {
  appendAgent('', [buildConfirmCard({ mod: 'weight', q: '要删除今天这条体重记录（67.5 公斤）吗？', scope: '删除后趋势统计不再包含这条；历史记录不受影响。', irreversible: '此操作不可撤销。', okLabel: '删除', destructive: true,
    onOk: (cardEl) => {
      const i = DB.weight.findIndex(w => w.id === 'w1');
      if (i >= 0) DB.weight.splice(i, 1);
      cardEl.replaceWith(buildResultCard({ mod: 'weight', sum: '已删除 1 条体重记录', status: 'ok', fields: [{ k: '数值', v: '67.5 公斤', num: true }, { k: '原日期', v: TODAY }, { k: '删除时间', v: TODAY + ' ' + nowT() }] }));
      toast('已删除');
    },
    onCancel: (cardEl) => replaceConfirmCancelled(cardEl, 'weight', '要删除今天这条体重记录吗？') })], nowT());
  scrollToBottom(true);
}
function replaceConfirmCancelled(cardEl, mod, q) {
  cardEl.replaceWith(buildConfirmCard({ mod, q, status: 'cancel' }));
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

function buildMultiMilk() {
  return buildMultiCard({
    mod: 'item', sum: '找到 3 件「牛奶」', okLabel: '删除所选',
    rows: [
      { title: '牛奶', desc: '冷藏 · 到期 2027-05-15 · 还剩 175 天', id: 'it1' },
      { title: '牛奶', desc: '常温 · 到期 2026-11-24 · 还剩 3 天', id: 'it2' },
      { title: '牛奶', desc: '冷藏 · 到期 2026-11-19 · 已过期 2 天（先别提醒中）', id: 'it3' },
    ],
    onOk: (row) => {
      appendAgent('好的，删除前跟你确认一次范围。', [buildConfirmCard({ mod: 'item', q: '要删除「牛奶（' + row.desc.split(' · ')[0] + ' · ' + row.desc.split(' · ')[1] + '）」这件物品吗？', scope: '删除后它不再出现在统计与提醒中；台账里另外 2 件牛奶不受影响。', irreversible: '此操作不可撤销。', okLabel: '删除', destructive: true,
        onOk: (cardEl) => {
          const i = DB.items.findIndex(x => x.id === row.id);
          if (i >= 0) DB.items.splice(i, 1);
          cardEl.replaceWith(buildResultCard({ mod: 'item', sum: '已删除 1 件物品 · 牛奶', status: 'ok', fields: [{ k: '分类', v: row.desc.split(' · ')[0] }, { k: '原到期日', v: row.desc.split(' · ')[1].replace('到期 ', '') }, { k: '删除时间', v: TODAY + ' ' + nowT() }] }));
          toast('已删除');
        },
        onCancel: (cardEl) => replaceConfirmCancelled(cardEl, 'item', '要删除这件牛奶吗？') })], nowT());
      scrollToBottom(true);
    },
  });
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

  if (state.scenario === 'offline') {
    setTimeout(() => { m.fail = true; rerenderMessage(m); }, 650);
    return;
  }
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

/* ==================== 更早消息加载 ==================== */
const olderBatches = [
  [
    { side: 'a', t: '09:00', text: '补告诉你：昨晚 22:40「酸奶」到了提醒档位，落在免打扰时段没有通知。它已过期 2 天，要处理的话随时说。' },
    { side: 'u', t: '09:02', text: '先别提醒酸奶' },
    { side: 'a', t: '09:02', text: '好的，先不再提醒「酸奶」，它仍保留在台账和统计里。', card: 'ack-yogurt' },
  ],
  [
    { side: 'u', t: '18:20', text: '记一笔地铁 6' },
    { side: 'a', t: '18:20', text: '记好了：地铁支出 ¥6.00，分类交通，记在今天。', card: 'ledger6' },
    { side: 'u', t: '18:22', text: '上个月花了多少' },
    { side: 'a', t: '18:22', text: '10 月支出合计 ¥1,842.30，共 8 笔。', card: 'stats-oct' },
  ],
];

let loadingOlder = false;
function tryLoadOlder() {
  if (loadingOlder || state.olderLoaded >= olderBatches.length) return;
  if (flow().scrollTop > 40) return;
  loadingOlder = true;
  const hint = el('div', 'load-hint', '正在加载更早消息…');
  flow().insertBefore(hint, flow().firstChild);
  const keepHeight = flow().scrollHeight;
  setTimeout(() => {
    const batch = olderBatches[state.olderLoaded];
    state.olderLoaded += 1;
    const nodes = [];
    batch.forEach(b => {
      const nodesInner = [];
      if (b.text) nodesInner.push(textNode(b.text));
      if (b.card === 'ack-yogurt') nodesInner.push(buildResultCard(cardAckYogurt()));
      if (b.card === 'ledger6') nodesInner.push(buildResultCard(cardLedger6()));
      if (b.card === 'stats-oct') nodesInner.push(buildResultCard(cardStatsOct()));
      const m = (b.side === 'u') ? userMsg(b.t, { text: b.text }) : agentMsg(b.t, nodesInner);
      // 手工插入到顶部（不重算分组）
      messages.unshift(m);
      nodes.push(buildMessage(m));
    });
    // 顺序：更早的在最上
    const frag = document.createDocumentFragment();
    nodes.forEach(n => frag.appendChild(n));
    hint.remove();
    flow().insertBefore(frag, flow().firstChild);
    flow().scrollTop = flow().scrollHeight - keepHeight;
    loadingOlder = false;
    if (state.olderLoaded >= olderBatches.length) {
      const end = el('div', 'load-hint', '没有更早的消息了');
      flow().insertBefore(end, flow().firstChild);
    }
  }, 650);
}

/* ==================== 初始演示消息流 ==================== */
function buildInitialFlow() {
  messages = [];
  msgSeq = 0;
  state.olderLoaded = 0;   // 场景切换=重新开始：初始流可重新上滚加载两个历史批次
  flow().innerHTML = '';

  appendAgent('', [buildBriefingCard()], '08:00');

  appendMessage(userMsg('12:03', { text: '记一笔午餐 35' }));
  appendAgent('记好了：午餐支出 ¥35.00，分类餐饮，记在今天。', [buildResultCard(cardLedger35())], '12:03');

  appendMessage(userMsg('12:40', { text: '我今天 135 斤' }));
  appendAgent('记好了：听到 135 斤，按 67.5 公斤入账，记在今天。', [buildResultCard(cardWeight135())], '12:40');

  appendMessage(userMsg('13:15', { text: '记一下牛奶，保质期 6 个月' }));
  appendAgent('好的，先记「牛奶」。它的生产日期是哪天？也可以直接告诉我到期日。', [], '13:15');

  appendMessage(userMsg('13:16', { text: '生产日期 11 月 15 日' }));
  appendAgent('记好了，牛奶按生产日期 2026-11-15、保质期 6 个月入账，到期日 2027-05-15。', [buildResultCard(cardItemMilk())], '13:16');

  appendMessage(userMsg('14:02', { text: '把牛奶删了' }));
  appendAgent('库里有 3 件牛奶，我先列出来，你选要删的那件。', [buildMultiMilk()], '14:02');

  appendMessage(userMsg('14:10', { text: '这周有什么到期' }));
  appendAgent('这周到期的一共 3 件，我先给你前 2 件。', [buildResultCard(cardQueryWeek(false))], '14:10');

  appendMessage(userMsg('14:18', { text: '我 BMI 多少' }));
  appendAgent('按身高 170 cm、今天体重 67.5 kg 算，BMI 是 23.4。', [buildResultCard({ mod: 'kit', sum: 'BMI · 23.4',
    fields: [{ k: '身高', v: '170 cm', num: true }, { k: '体重（今日）', v: '67.5 kg', num: true }, { k: '计算口径', v: '体重 ÷ 身高²' }],
    more: [{ k: '所在区间', v: '18.5–23.9（当前 23.4）', num: true }, { k: '区间参考', v: '18.5 以下 · 18.5–23.9 · 24–27.9 · 28 及以上' }],
    disclose: 'BMI 仅呈现数值与所在区间，不构成健康结论。',
    actions: [{ label: '复制', fn: () => copyText('BMI 23.4（身高 170 cm，体重 67.5 kg）') }] })], '14:18');

  appendAgent('', [buildResultCard(cardReminderMilk())], '14:26');

  appendMessage(userMsg('14:31', { text: '这个月花了多少', fail: true }));

  scrollToBottom(false);
}

/* 无密钥空流引导态（CHAT-AC-01） */
function buildNokeyGuide() {
  messages = [];
  msgSeq = 0;
  state.olderLoaded = olderBatches.length;   // nokey=重新开始：引导态无历史可加载，上滚不注入旧批次
  flow().innerHTML = '';

  const wrap = el('div', 'empty-chat');
  const eico = el('div', 'eico');
  eico.appendChild(svgIcon('i-bell'));
  wrap.appendChild(eico);
  wrap.appendChild(el('div', 'emain', '你好，我是 CC Helper。'));
  const sub = el('div', 'esub');
  sub.appendChild(el('div', '', '对话能力需要先配置模型密钥；没有密钥时，我可以按固定句式帮你快速记账、记体重、查到期。'));
  sub.appendChild(el('div', '', '密钥只存本机，设备直连服务商。'));
  wrap.appendChild(sub);
  const go = el('button', 'ego', '去设置');
  go.type = 'button';
  go.addEventListener('click', () => showView('view-settings'));
  wrap.appendChild(go);
  flow().appendChild(wrap);
  messages = [{ side: 'a', t: '', contentNodes: [], el: wrap, guide: true }];
}

/* 清空对话历史后 */
function buildClearedGuide() {
  flow().innerHTML = '';
  messages = [];
  msgSeq = 0;
  state.olderLoaded = olderBatches.length;   // W-04：旧批次视为已加载完，清空后滚动到顶不再注入
  const nodes = [textNode('对话已清空。你的物品、账目、待办、体重数据都不受影响，随时继续。')];
  const m = agentMsg(nowT(), nodes);
  m.cleared = true;   // 标记清空态：场景切换=重新开始，applyScenario 据此重建初始流
  appendMessage(m);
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
  if (!immediate && opts.danger) {
    const b = el('button', 'btn-danger-line', opts.danger.label);
    b.type = 'button';
    b.addEventListener('click', () => { const s = grabState(); closeOverlay(); opts.danger.fn(s.radioIdx, s.inputValue); });
    acts.appendChild(b);
  }
  if (!immediate && opts.primary) {
    const b = el('button', 'btn-primary-line', opts.primary.label);
    b.type = 'button';
    b.addEventListener('click', () => { const s = grabState(); closeOverlay(); opts.primary.fn(s.radioIdx, s.inputValue); });
    acts.appendChild(b);
  }
  if (!immediate) {
    const cancel = el('button', 'btn-cancel-txt', opts.cancelLabel || '取消');
    cancel.type = 'button';
    cancel.addEventListener('click', closeOverlay);
    acts.appendChild(cancel);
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

/* ==================== 数据中心 ==================== */
const DC_META = {
  item: { name: '物品', icon: 'i-box', cls: 'mb1', sub: '按状态与分类浏览台账' },
  ledger: { name: '记账', icon: 'i-wallet', cls: 'mb4', sub: '按月份浏览账目' },
  todo: { name: '待办', icon: 'i-cal', cls: 'mb5', sub: '今天 / 以后 / 已完成' },
  weight: { name: '体重', icon: 'i-scale', cls: 'mb3', sub: '按日期倒序浏览记录' },
};

function renderDCHome() {
  const host = $('#dc-home');
  host.innerHTML = '';
  const counts = {
    item: DB.items.length + ' 件（含已处理 ' + DB.items.filter(i => i.handled).length + '）',
    ledger: monthLedger('2026-11').n + ' 笔（11 月）',
    todo: state.todoReadFail ? null : DB.todos.filter(t => t.seg !== 'done').length + ' 条未完成',
    weight: state.weightEmpty ? '0 条' : DB.weight.length + ' 条',
  };
  Object.keys(DC_META).forEach(mod => {
    const meta = DC_META[mod];
    const row = el('button', 'dcrow');
    row.type = 'button';
    const ico = el('span', 'dcico mod-badge ' + meta.cls);
    ico.appendChild(svgIcon(meta.icon));
    row.appendChild(ico);
    const main = el('div', 'dmain');
    main.appendChild(el('div', 'dname', meta.name));
    main.appendChild(el('div', 'dsub', meta.sub));
    row.appendChild(main);
    if (mod === 'todo' && state.todoReadFail) {
      row.appendChild(el('span', 'dcount fail', '读取失败'));
    } else {
      row.appendChild(el('span', 'dcount num', counts[mod]));
    }
    const ch = el('span', 'chev');
    ch.appendChild(svgIcon('i-chevr'));
    row.appendChild(ch);
    row.addEventListener('click', () => openList(mod));
    host.appendChild(row);
  });
}

/* 列表页状态 */
const listState = {
  item: { status: 'all', cat: 'all', page: 1, PAGE: 20 },
  ledger: { ym: '2026-11' },
  todo: { seg: 'today' },
};

function openList(mod) {
  state.navFrom.list = 'dc';
  showView('view-dc-list');
  $('#dc-list-title').textContent = DC_META[mod].name;
  renderList(mod);
  $('#dc-list-body').scrollTop = 0;
}

function renderList(mod) {
  const body = $('#dc-list-body');
  body.innerHTML = '';
  if (mod === 'item') renderItemList(body);
  else if (mod === 'ledger') renderLedgerList(body);
  else if (mod === 'todo') renderTodoList(body);
  else if (mod === 'weight') renderWeightList(body);
}

function chipBar(host, chips, current, onPick) {
  const bar = el('div', 'chips');
  chips.forEach(c => {
    const ch = el('button', 'chip' + (c.value === current ? ' on' : ''), c.label);
    ch.type = 'button';
    ch.addEventListener('click', () => onPick(c.value));
    bar.appendChild(ch);
  });
  host.appendChild(bar);
}

function renderItemList(body) {
  const st = listState.item;
  chipBar(body, [
    { label: '全部', value: 'all' },
    { label: '已过期', value: 'expired' },
    { label: '即将到期', value: 'expiring' },
    { label: '时间充足', value: 'ok' },
  ], st.status, v => { st.status = v; st.page = 1; renderItemList($('#dc-list-body')); });

  const cats = ['全部'].concat(Array.from(new Set(DB.items.map(i => i.cat))));
  chipBar(body, cats.map(c => ({ label: c === '全部' ? '全部分类' : c, value: c === '全部' ? 'all' : c })), st.cat, v => { st.cat = v; st.page = 1; renderItemList($('#dc-list-body')); });

  let rows = DB.items.slice();
  if (st.status !== 'all') {
    rows = rows.filter(i => {
      const d = daysTo(i.expiry);
      const tone = i.handled ? 'done' : daysTone(d);
      if (st.status === 'expired') return tone === 'danger';
      if (st.status === 'expiring') return tone === 'warn';
      if (st.status === 'ok') return tone === 'ok';
      return true;
    });
  }
  if (st.cat !== 'all') rows = rows.filter(i => i.cat === st.cat);

  if (!rows.length) {
    body.appendChild(buildEmpty('还没有符合条件的物品', '换个筛选条件，或回对话记一件。', '清除筛选', () => { st.status = 'all'; st.cat = 'all'; st.page = 1; renderItemList($('#dc-list-body')); }));
    return;
  }

  const total = rows.length;
  const shown = rows.slice(0, st.page * st.PAGE);
  const wrap = el('div', 'listwrap');
  shown.forEach(i => {
    const d = daysTo(i.expiry);
    const row = el('button', 'lrow');
    row.type = 'button';
    const main = el('div', 'lmain');
    main.appendChild(el('div', 'lt', i.name));
    const sub = el('div', 'ls');
    sub.appendChild(el('span', 'num', i.expiry));
    sub.appendChild(el('span', 'tag', i.cat));
    main.appendChild(sub);
    row.appendChild(main);
    const rv = el('div', 'lval');
    if (i.handled) {
      rv.appendChild(el('span', 'pill', '已处理'));
    } else if (i.ack) {
      rv.appendChild(el('span', 'pill', '先别提醒'));
      const n = el('div', 'n ' + daysTone(d) + ' num', fmtDays(d));
      rv.appendChild(n);
    } else {
      const n = el('div', 'n ' + daysTone(d) + ' num', fmtDays(d));
      rv.appendChild(n);
      rv.appendChild(el('div', 'cap', d < 0 ? '已过期' : (d <= state.threshold ? '即将到期' : '时间充足')));
    }
    row.appendChild(rv);
    row.addEventListener('click', () => openDetail('item', i.id));
    wrap.appendChild(row);
  });
  body.appendChild(wrap);

  const foot = el('div', 'foot-hint');
  if (shown.length < total) {
    const more = el('button', '', '上拉加载更多（还剩 ' + (total - shown.length) + ' 件）');
    more.type = 'button';
    more.addEventListener('click', () => { st.page += 1; renderItemList($('#dc-list-body')); });
    foot.appendChild(more);
  } else {
    foot.textContent = '已经到底（共 ' + total + ' 件）';
  }
  body.appendChild(foot);
}

function renderLedgerList(body) {
  const st = listState.ledger;
  const months = Array.from(new Set(DB.ledger.map(l => l.date.slice(0, 7)))).sort().reverse();
  const bar = el('div', 'monthbar');
  const prev = el('button', '');
  prev.type = 'button';
  prev.setAttribute('aria-label', '上一月');
  prev.appendChild(svgIcon('i-back'));
  prev.addEventListener('click', () => {
    const idx = months.indexOf(st.ym);
    if (idx < months.length - 1) { st.ym = months[idx + 1]; renderLedgerList($('#dc-list-body')); }
  });
  const lab = el('span', 'mlab num', st.ym.replace('-', ' 年 ') + ' 月');
  const next = el('button', '');
  next.type = 'button';
  next.setAttribute('aria-label', '下一月');
  const nx = svgIcon('i-back');
  nx.style.transform = 'rotate(180deg)';
  next.appendChild(nx);
  next.addEventListener('click', () => {
    const idx = months.indexOf(st.ym);
    if (idx > 0) { st.ym = months[idx - 1]; renderLedgerList($('#dc-list-body')); }
  });
  bar.appendChild(prev); bar.appendChild(lab); bar.appendChild(next);
  body.appendChild(bar);

  const m = monthLedger(st.ym);
  body.appendChild(el('div', 'month-sum num', '支出 ' + money(m.out) + ' · 收入 ' + money(m.inn) + ' · 共 ' + m.n + ' 笔'));

  const rows = DB.ledger.filter(l => l.date.startsWith(st.ym));
  if (!rows.length) {
    body.appendChild(buildEmpty('这个月还没有账目', '回对话说「记一笔午餐 35」就能记上。', '回对话记一笔', () => gotoChat(true)));
    return;
  }
  const wrap = el('div', 'listwrap');
  rows.forEach(l => {
    const row = el('button', 'lrow');
    row.type = 'button';
    const main = el('div', 'lmain');
    main.appendChild(el('div', 'lt', l.title));
    const sub = el('div', 'ls');
    sub.appendChild(el('span', 'num', l.date));
    sub.appendChild(el('span', 'tag', l.cat));
    main.appendChild(sub);
    row.appendChild(main);
    const rv = el('div', 'lval');
    const n = el('div', 'n num', (l.dir === 'in' ? '+' : '-') + money(l.amt));
    rv.appendChild(n);
    rv.appendChild(el('div', 'cap', l.dir === 'in' ? '收入' : '支出'));
    if (l.edited) rv.appendChild(el('span', 'pill mini', '已修改'));
    row.appendChild(rv);
    row.addEventListener('click', () => openDetail('ledger', l.id));
    wrap.appendChild(row);
  });
  body.appendChild(wrap);
  body.appendChild(el('div', 'foot-hint', '已经到底（共 ' + rows.length + ' 笔）'));
}

function renderTodoList(body) {
  if (state.todoReadFail) {
    body.appendChild(buildFail('待办读取失败', '待办数据结构异常，没有伪装成空列表；其他模块不受影响。', '重试', () => {
      state.todoReadFail = false;
      $('#dp-todofail').checked = false;
      renderTodoList($('#dc-list-body'));
      toast('重试成功');
    }));
    return;
  }
  const st = listState.todo;
  const seg = el('div', 'seg');
  [['today', '今天'], ['later', '以后'], ['done', '已完成']].forEach(([v, lab]) => {
    const b = el('button', st.seg === v ? 'on' : '', lab);
    b.type = 'button';
    b.addEventListener('click', () => { st.seg = v; renderTodoList($('#dc-list-body')); });
    seg.appendChild(b);
  });
  body.appendChild(seg);

  const rows = DB.todos.filter(t => t.seg === st.seg);
  if (!rows.length) {
    body.appendChild(buildEmpty('这一段还没有待办', '回对话说「提醒我明天交报告」就能加上。', '回对话记一笔', () => gotoChat(true)));
    return;
  }
  const wrap = el('div', 'listwrap');
  rows.forEach(t => {
    const row = el('button', 'lrow');
    row.type = 'button';
    const main = el('div', 'lmain');
    main.appendChild(el('div', 'lt', t.title));
    const sub = el('div', 'ls');
    sub.appendChild(el('span', 'num', t.due ? '到期 ' + t.due : '未定日期'));
    sub.appendChild(el('span', 'tag', t.repeat));
    main.appendChild(sub);
    row.appendChild(main);
    const rv = el('div', 'lval');
    if (t.seg === 'done') rv.appendChild(el('span', 'pill', '已完成'));
    else if (t.overdue) rv.appendChild(el('span', 'pill warn', '已逾期'));
    else if (t.seg === 'today') rv.appendChild(el('span', 'pill ok', '今天到期'));
    row.appendChild(rv);
    row.addEventListener('click', () => openDetail('todo', t.id));
    wrap.appendChild(row);
  });
  body.appendChild(wrap);
  body.appendChild(el('div', 'foot-hint', '已经到底（共 ' + rows.length + ' 条）'));
}

function renderWeightList(body) {
  if (state.weightEmpty || !DB.weight.length) {
    body.appendChild(buildEmpty('还没有体重记录', '回对话说「我今天 67.5 公斤」就能记上。', '回对话记一笔', () => gotoChat(true)));
    return;
  }
  const groups = {};
  DB.weight.forEach(w => { (groups[w.date] = groups[w.date] || []).push(w); });
  Object.keys(groups).sort().reverse().forEach(date => {
    const g = el('div', 'dgroup');
    g.appendChild(el('div', 'dghead num', date + (date === TODAY ? '（今天）' : '')));
    const wrap = el('div', 'listwrap');
    groups[date].forEach(w => {
      const row = el('button', 'lrow');
      row.type = 'button';
      const main = el('div', 'lmain');
      main.appendChild(el('div', 'lt num', weightDisp(w.kg)));
      const sub = el('div', 'ls');
      sub.appendChild(el('span', 'num', w.time));
      sub.appendChild(el('span', 'tag', w.src));
      main.appendChild(sub);
      row.appendChild(main);
      const rv = el('div', 'lval');
      const n = el('div', 'n num', w.kg.toFixed(1) + ' kg');
      rv.appendChild(n);
      rv.appendChild(el('div', 'cap', '存储 ' + Math.round(w.kg * 1000) + ' g'));
      row.appendChild(rv);
      row.addEventListener('click', () => openDetail('weight', w.id));
      wrap.appendChild(row);
    });
    g.appendChild(wrap);
    body.appendChild(g);
  });
  body.appendChild(el('div', 'foot-hint', '已经到底（共 ' + DB.weight.length + ' 条）'));
}

function buildEmpty(main, sub, cta, fn) {
  const box = el('div', 'empty');
  const eico = el('div', 'eico');
  eico.appendChild(svgIcon('i-doc'));
  box.appendChild(eico);
  box.appendChild(el('div', 'emain', main));
  box.appendChild(el('div', 'esub', sub));
  if (cta) {
    const b = el('button', 'ecta', cta);
    b.type = 'button';
    b.addEventListener('click', fn);
    box.appendChild(b);
  }
  return box;
}
function buildFail(title, reason, retryLabel, fn) {
  const box = el('div', 'failcard');
  box.appendChild(el('div', 'ft', title));
  box.appendChild(el('div', 'fr', reason));
  const b = el('button', 'fa', retryLabel);
  b.type = 'button';
  b.addEventListener('click', fn);
  box.appendChild(b);
  return box;
}

/* ==================== 详情页 ==================== */
function openDetail(mod, id, from) {
  state.navFrom.detail = from || 'list';
  showView('view-dc-detail');
  const body = $('#dc-detail-body');
  body.innerHTML = '';
  $('#dc-detail-title').textContent = { item: '物品详情', ledger: '账目详情', todo: '待办详情', weight: '记录详情' }[mod];

  const wrap = el('div', 'group');
  const pills = el('div', 'dpills');

  if (mod === 'item') {
    const i = DB.items.find(x => x.id === id);
    if (!i) { body.appendChild(buildFail('物品不存在', '这条物品可能已被删除（对话里执行过删除）。', '回到列表', () => openList('item'))); return; }
    const d = daysTo(i.expiry);
    pills.appendChild(statusPill(d < 0 ? 'fail' : (d <= state.threshold ? 'warn' : 'ok'), d < 0 ? '已过期' : (d <= state.threshold ? '即将到期' : '时间充足')));
    if (i.ack) pills.appendChild(statusPill('', '先别提醒'));
    if (i.handled) pills.appendChild(statusPill('', '已处理'));
    wrap.appendChild(pills);
    [['名称', i.name, false], ['分类', i.cat, false], ['生产日期', i.prod, false], ['保质期', i.shelf, false], ['到期日', i.expiry, false], ['剩余天数', fmtDays(d), true], ['提醒状态', i.handled ? '已处理（退出提醒）' : (i.ack ? '先别提醒（ack）' : '按档位提醒'), false], ['来源', i.src, false]].forEach(f => wrap.appendChild(drow(f[0], f[1], f[2])));
  } else if (mod === 'ledger') {
    const l = DB.ledger.find(x => x.id === id);
    if (!l) { body.appendChild(buildFail('账目不存在', '这笔账可能已被删除。', '回到列表', () => openList('ledger'))); return; }
    pills.appendChild(statusPill('ok', l.dir === 'in' ? '收入' : '支出'));
    if (l.edited) pills.appendChild(statusPill('mini', '已修改'));
    wrap.appendChild(pills);
    [['标题', l.title, false], ['金额', (l.dir === 'in' ? '+' : '-') + money(l.amt), true], ['分类', l.cat, false], ['业务日期', l.date, false], ['来源', l.src, false], ['已修改', l.edited ? '是（保留来源标记）' : '否', false]].forEach(f => wrap.appendChild(drow(f[0], f[1], f[2])));
  } else if (mod === 'todo') {
    const t = DB.todos.find(x => x.id === id);
    if (!t) { body.appendChild(buildFail('待办不存在', '这条待办可能已被清除。', '回到列表', () => openList('todo'))); return; }
    pills.appendChild(statusPill(t.seg === 'done' ? '' : (t.overdue ? 'warn' : 'ok'), t.seg === 'done' ? '已完成' : (t.overdue ? '已逾期' : '未完成')));
    wrap.appendChild(pills);
    [['标题', t.title, false], ['分组', { today: '今天', later: '以后', done: '已完成' }[t.seg], false], ['到期日', t.due || '未定日期', false], ['重复规则', t.repeat, false], ['完成时间', t.doneAt || '—', false], ['来源', t.src, false]].forEach(f => wrap.appendChild(drow(f[0], f[1], f[2])));
  } else if (mod === 'weight') {
    const w = DB.weight.find(x => x.id === id);
    if (!w) { body.appendChild(buildFail('记录不存在', '这条体重记录可能已被删除。', '回到列表', () => openList('weight'))); return; }
    pills.appendChild(statusPill('ok', '体重记录'));
    wrap.appendChild(pills);
    [['日期', w.date + (w.date === TODAY ? '（今天）' : ''), false], ['时间', w.time, true], ['显示值（' + state.unit + '）', weightDisp(w.kg), true], ['存储值', Math.round(w.kg * 1000) + ' g', true], ['来源', w.src, false]].forEach(f => wrap.appendChild(drow(f[0], f[1], f[2])));
  }
  body.appendChild(wrap);
  body.scrollTop = 0;
}
function drow(k, v, isNum) {
  const r = el('div', 'drow');
  r.appendChild(el('span', 'dk', k));
  r.appendChild(el('span', 'dv' + (isNum ? ' num' : ''), String(v)));
  return r;
}

/* ==================== 设置页交互 ==================== */
function refreshSettingsValues() {
  const mask = fmtKeyMask();
  const km = $('#set-keymask');
  km.textContent = mask || '未配置';
  km.style.color = mask ? 'var(--text-2)' : 'var(--text-sub)';
  $('#set-unit-val').textContent = { kg: '公斤（kg）', jin: '斤', lb: '磅（lb）' }[state.unit];
  $('#set-threshold-val').textContent = state.threshold + ' 天';
  $('#set-height-val').textContent = state.heightCm + ' cm';
  const tv = $('#set-theme-val');
  if (tv) tv.textContent = THEME_LABELS[state.theme];
}

function wireSettings() {
  $('#set-key-input').addEventListener('click', () => {
    openDialog({
      title: '输入 / 更换密钥',
      body: ['密钥仅存本机、设备直连服务商；不进导出与日志。'],
      input: { placeholder: 'sk-…（演示：任意输入即可）' },
      primary: { label: '保存', fn: (_s, val) => {
        if (!val || !val.trim()) { toast('未输入，密钥未更改'); return; }
        if (state.scenario === 'nokey') { applyScenario('normal'); }
        refreshSettingsValues();
        toast('密钥已保存，对话已恢复完整模式');
      } },
    });
  });
  $('#set-key-clear').addEventListener('click', () => {
    openDialog({
      title: '清除密钥？',
      body: ['清除后对话切换到本地规则模式（能力受限）。', '业务数据不受影响。'],
      danger: { label: '清除密钥', fn: () => { applyScenario('nokey'); refreshSettingsValues(); toast('密钥已清除，对话进入降级引导态'); } },
    });
  });
  $('#set-dnd').addEventListener('click', () => {
    openDialog({ title: '免打扰时段', body: ['时段内不弹通知，静默计数，可打扰后或打开应用时补报。（演示：仅展示当前值）'], primary: { label: '保持 22:00–08:00', fn: () => {} } });
  });
  $('#set-sysnotify').addEventListener('click', () => toast('（演示）跳转系统通知设置'));
  $('#set-unit').addEventListener('click', () => {
    openDialog({
      title: '显示单位',
      radios: { options: [{ label: '公斤（kg）', value: 'kg' }, { label: '斤', value: 'jin' }, { label: '磅（lb）', value: 'lb' }], value: state.unit },
      primary: { label: '确定', fn: (idx) => {
        const vals = ['kg', 'jin', 'lb'];
        if (idx >= 0) { state.unit = vals[idx]; refreshSettingsValues(); toast('已切换显示单位，历史按新单位换算显示'); }
      } },
    });
  });
  $('#set-height').addEventListener('click', () => {
    openDialog({
      title: '身高',
      body: ['用于 BMI 计算；不设则不计算。'],
      input: { placeholder: 'cm', value: String(state.heightCm) },
      primary: { label: '保存', fn: (_s, val) => {
        const n = parseInt(val, 10);
        if (!n || n < 100 || n > 250) { toast('身高数值超出范围，未保存'); return; }
        state.heightCm = n; refreshSettingsValues(); toast('身高已保存');
      } },
    });
  });
  $('#set-target').addEventListener('click', () => {
    openDialog({ title: '目标体重与日期', body: ['仅作记录与对照，不生成评价结论。（演示：值不变）'], primary: { label: '保持当前值', fn: () => {} } });
  });
  $('#set-threshold').addEventListener('click', () => {
    openDialog({
      title: '临期阈值',
      radios: { options: [{ label: '3 天', value: 3 }, { label: '7 天', value: 7 }, { label: '15 天', value: 15 }, { label: '30 天', value: 30 }], value: state.threshold },
      primary: { label: '确定', fn: (idx) => {
        const vals = [3, 7, 15, 30];
        if (idx >= 0) { state.threshold = vals[idx]; refreshSettingsValues(); toast('临期阈值已更新为 ' + state.threshold + ' 天'); }
      } },
    });
  });
  $('#set-theme').addEventListener('click', () => {
    openDialog({
      title: '主题',
      radios: {
        options: [{ label: '浅色', value: 'light' }, { label: '深色', value: 'dark' }, { label: '跟随系统', value: 'system' }],
        value: state.theme,
        onPick: (v, label) => { state.theme = v; applyTheme(); toast('主题已切换为「' + label + '」'); },
      },
    });
  });
  $('#set-lang').addEventListener('click', () => {
    openDialog({
      title: '界面语言',
      radios: { options: [{ label: '简体中文', value: 'zh' }, { label: 'English（演示占位）', value: 'en' }, { label: '跟随系统（演示占位）', value: 'sys' }], value: 'zh' },
      primary: { label: '确定', fn: () => toast('（演示）界面语言切换未真正实现 i18n') },
    });
  });
  $('#set-export').addEventListener('click', () => {
    openSheet('导出 App 备份', [
      { icon: 'i-copy', label: '复制到剪贴板', desc: 'JSON 文本复制到系统剪贴板', fn: () => toast('已复制到剪贴板（演示）') },
      { icon: 'i-doc', label: '系统分享', desc: '拉起系统分享面板发送备份文件', fn: () => toast('已拉起系统分享（演示）') },
      { icon: 'i-down', label: '保存到文件', desc: '保存 JSON 文件到本地存储', fn: () => toast('已保存到文件（演示）') },
    ], '导出内容含物品、账目、待办、体重数据与偏好设置，不含密钥。');
  });
  const moduleClear = (id, title, rows, fn) => {
    $(id).addEventListener('click', () => {
      openDialog({ title, body: rows, danger: { label: title, fn }, });
    });
  };
  moduleClear('#set-clear-ledger', '清空账目', ['受影响：全部账目记录与月度统计。', '不受影响：物品、待办、体重、密钥与设置。'], () => { DB.ledger = []; toast('账目已清空'); });
  moduleClear('#set-clear-todone', '清除已完成待办', ['受影响：全部完成记录（含 7 天窗口外仍在本机的）。', '不受影响：未完成待办、其他模块数据。'], () => { DB.todos = DB.todos.filter(t => t.seg !== 'done'); toast('已完成待办已清除'); });
  moduleClear('#set-clear-items', '清空物品', ['受影响：全部物品与分类数据、到期提醒。', '不受影响：账目、待办、体重、密钥与设置。'], () => { DB.items = []; toast('物品已清空'); });
  moduleClear('#set-clear-weight', '清空体重记录', ['受影响：全部体重记录与趋势统计。', '不受影响：物品、账目、待办、密钥与设置。'], () => { DB.weight = []; toast('体重记录已清空'); });
  $('#set-clear-all').addEventListener('click', () => {
    openDialog({
      title: '清空全部数据？',
      body: ['受影响：物品、账目、待办、体重全部记录；偏好设置；模型密钥与临时态。', '不受影响：无——这是全量清空。', '清空后各模块将显示空态，需重新配置密钥。'],
      danger: { label: '清空全部数据', fn: () => {
        DB.items = []; DB.ledger = []; DB.todos = []; DB.weight = [];
        applyScenario('nokey');
        refreshSettingsValues();
        toast('已清空全部数据（演示：可点演示面板「重置演示数据」恢复）');
      } },
    });
  });
}

/* ==================== 场景（演示控制） ==================== */
function applyScenario(sc) {
  state.scenario = sc;
  $$('#dp-body input[name=dsc]').forEach(r => { r.checked = r.value === sc; });

  // 横幅
  const banner = $('#banner');
  const btxt = $('#banner-txt');
  const bact = $('#banner-act');
  if (sc === 'nokey') {
    banner.hidden = false;
    btxt.textContent = '本地规则模式（能力受限）· 只能识别固定句式';
    bact.textContent = '去设置';
    bact.onclick = () => showView('view-settings');
  } else if (sc === 'offline') {
    banner.hidden = false;
    btxt.textContent = '连接不上服务，已切本地规则模式';
    bact.textContent = '重试';
    bact.onclick = () => toast('仍连接不上（演示：切回「正常」场景可看横幅消失）');
  } else {
    banner.hidden = true;
  }

  // 通知卡片
  $('#notify-card').hidden = sc !== 'notify';

  // 会话内容（场景切换=重新开始：引导态/清空态切走时重建初始流）
  if (sc === 'nokey' && !messages.some(m => m.guide)) {
    buildNokeyGuide();
  } else if (sc !== 'nokey' && messages.some(m => m.guide || m.cleared)) {
    buildInitialFlow();
  }
  refreshSettingsValues();
  updateVoiceState();
  updateFab();
}

function wireDemoPanel() {
  $$('#dp-body input[name=dsc]').forEach(r => {
    r.addEventListener('change', () => applyScenario(r.value));
  });
  $('#dp-brieffail').addEventListener('change', e => {
    state.briefingFail = e.target.checked;
    const old = $('#card-briefing');
    if (old) old.replaceWith(buildBriefingCard());
  });
  $('#dp-todofail').addEventListener('change', e => {
    state.todoReadFail = e.target.checked;
    if ($('#view-dc').classList.contains('active')) renderDCHome();
  });
  $('#dp-wempty').addEventListener('change', e => {
    state.weightEmpty = e.target.checked;
    if ($('#view-dc').classList.contains('active')) renderDCHome();
  });
  $('#dp-sysdark').addEventListener('change', e => {
    state.systemDark = e.target.checked;
    if (state.theme === 'system') {
      applyTheme();
      toast('系统深色已' + (state.systemDark ? '开启' : '关闭') + '，「跟随系统」档即时切换');
    } else {
      toast('当前为「' + THEME_LABELS[state.theme] + '」手动档，系统深浅色切换不影响界面');
    }
  });
  $('#dp-inject').addEventListener('click', () => {
    showView('view-chat');
    appendAgent('', [buildResultCard(cardReminderMilk())], nowT());
  });
  $('#dp-reset').addEventListener('click', () => {
    const sc = state.scenario;
    location.href = location.pathname + '?scenario=' + sc;
  });
  $('#dp-toggle').addEventListener('click', () => {
    const body = $('#dp-body');
    const hidden = body.style.display === 'none';
    body.style.display = hidden ? '' : 'none';
    $('#dp-toggle .tgl').textContent = hidden ? '收起' : '展开';
  });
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
      body: ['受影响：仅本机对话消息。', '不受影响：物品、账目、待办、体重数据完全不变。'],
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

/* ==================== 通知点击落点（演示） ==================== */
function wireNotify() {
  $('#notify-open').addEventListener('click', () => {
    $('#notify-card').hidden = true;
    showView('view-chat');
    // 定位到期提醒卡并高亮 1.5s
    let target = null;
    $$('#msg-flow .card').forEach(c => {
      const sum = c.querySelector('.sum');
      if (sum && sum.textContent.indexOf('到期提醒 · 牛奶') === 0) target = c;
    });
    if (!target) {
      appendAgent('', [buildResultCard(cardReminderMilk())], nowT());
      $$('#msg-flow .card').forEach(c => {
        const sum = c.querySelector('.sum');
        if (sum && sum.textContent.indexOf('到期提醒 · 牛奶') === 0) target = c;
      });
    }
    if (target) {
      if (typeof target.scrollIntoView === 'function') target.scrollIntoView({ block: 'center' });
      else target.scrollTop = 0;
      target.classList.add('hl');
      setTimeout(() => target.classList.remove('hl'), 1500);
    }
  });
  $('#notify-ack').addEventListener('click', () => {
    const it = DB.items.find(i => i.id === 'it2');
    if (it) it.ack = true;
    $('#notify-card').hidden = true;
    toast('已先别提醒「牛奶（常温）」，台账保留');
  });
}

/* ==================== 返回导航 ==================== */
function wireNav() {
  $$('.back-btn').forEach(b => b.addEventListener('click', () => showView(b.dataset.back)));
  $('#dc-list-back').addEventListener('click', () => {
    if (state.navFrom.list === 'dc') showView('view-dc'); else showView('view-chat');
  });
  $('#dc-detail-back').addEventListener('click', () => {
    if (state.navFrom.detail === 'chat') showView('view-chat');
    else if (state.navFrom.detail === 'list') showView('view-dc-list');
    else showView('view-dc');
  });
  $('#dc-detail-gochat').addEventListener('click', () => {
    const title = $('#dc-detail-title').textContent;
    prefillDraft('修改这条' + title.replace('详情', '') + '：');
  });
}

/* ==================== 初始化 ==================== */
function init() {
  buildInitialFlow();
  wireChat();
  wireSettings();
  wireNav();
  wireNotify();
  wireDemoPanel();
  refreshSettingsValues();

  const usp = new URLSearchParams(location.search);
  const sc = usp.get('scenario');
  if (sc && ['normal', 'nokey', 'offline', 'notify'].indexOf(sc) >= 0) {
    applyScenario(sc);
  } else {
    applyScenario('normal');
  }
  updateSendState();
  applyTheme();          // 三档解析后写到根节点 data-theme（AD-012⑥）
}
document.addEventListener('DOMContentLoaded', init);
