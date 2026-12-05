/* 方向 C · 桌面小组件可操作版（原型探索）
   ⚠️ 与 AD-021「六类只读小组件」/ WDG-AC-08「无桌面写控件」冲突，属产品决定变更，见 proposal-c.md §5.2。
   动作集只取用户点名的两类：待办完成、习惯打卡；其余四类保持只读 + 整卡深链。 */
(function () {
  var S = window.SHOTS;

  function wcard(icon, title, count) {
    return h('div', {class: 'wg'},
      h('div', {class: 'wt'}, ic(icon, 16), title, count ? h('span', {class: 'wcount'}, count) : null));
  }
  function wrow(o) {
    var r = h('div', {class: 'wrow' + (o.done ? ' done' : '')});
    r.appendChild(h('div', {class: 'wrt'},
      h('div', {class: 'wrn'}, o.t),
      o.s ? h('div', {class: 'wrs'}, o.s) : null,
      o.fail ? h('div', {class: 'wfail'}, o.fail) : null));
    if (o.action) r.appendChild(o.action);
    return r;
  }
  function wfoot(text) { return h('div', {class: 'ws'}, text); }
  function wbig(text) { return h('div', {class: 'wn'}, text); }
  function acts(a, b) { return h('span', {style: 'display:inline-flex;align-items:center;gap:10px;flex:none'}, a, b); }

  /* 待办：24dp 圆形勾选（44dp 热区）；完成 = 蓝色实底 + 白勾 */
  function check(on) {
    return h('span', {class: 'wcheck' + (on ? ' on' : ''), 'aria-label': on ? '已完成' : '标记完成'},
      h('i', null, on ? ic('check', 14) : null));
  }
  /* 习惯：蓝色实底「打卡」；已打卡 = 灰底「已打卡」+「撤销」（当天可撤，无 15 秒窗口） */
  function actBtn(label, off) { return h('span', {class: 'wbtn' + (off ? ' off' : '')}, label); }
  function actLink(label, off) { return h('span', {class: 'wlink' + (off ? ' off' : '')}, label); }

  function todoCard(count) {
    var w = wcard('todo', '待办', count || '今天 2 · 逾期 1');
    w.appendChild(wrow({t: '取快递', s: '今天 15:00', action: check(false)}));
    w.appendChild(wrow({t: '交水电费', s: '已逾期 1 天', action: check(false)}));
    w.appendChild(wfoot('另有 3 条，打开查看'));
    return w;
  }
  function habitCard() {
    var w = wcard('flame', '习惯', null);
    w.appendChild(wrow({t: '每天喝八杯水', s: '今天未打卡 · 连续 6 天', action: actBtn('打卡', false)}));
    w.appendChild(wrow({t: '每天读书 20 分钟', s: '今天已打卡 · 连续 2 天', action: acts(actBtn('已打卡', true), actLink('撤销', false))}));
    w.appendChild(wfoot('更新于 09:00'));
    return w;
  }
  function itemsCard() {
    var w = wcard('box', '物品', '今天到期 1');
    w.appendChild(wrow({t: '牛奶', s: '还剩 1 天'}));
    w.appendChild(wfoot('另有 2 条，打开查看'));
    return w;
  }
  function ledgerCard() {
    var w = wcard('yen', '本月支出', null);
    w.appendChild(wbig('1,286.50'));
    w.appendChild(wfoot('12 月 · 更新于 09:00'));
    return w;
  }
  function weightCard() {
    var w = wcard('scale', '体重', null);
    w.appendChild(wbig('68.4'));
    w.appendChild(wfoot('kg · 较上次 -0.2'));
    return w;
  }
  function notesCard() {
    var w = wcard('note', '笔记', null);
    w.appendChild(wrow({t: '买猫粮要买无谷的', s: '更新于 12-05'}));
    w.appendChild(wfoot('更新于 09:00'));
    return w;
  }

  S.push({ id: 'widget-actions', title: '桌面小组件 · 可操作版六类', build: function () {
    return h('div', {class: 'page'},
      h('div', {class: 'wnote'}, '六类按 2 列缩小展示（实际 250×248dp）。待办与习惯带操作；物品 / 记账 / 体重 / 笔记只读，整卡点击深链进应用。'),
      h('div', {class: 'home'},
        todoCard(), habitCard(), itemsCard(), ledgerCard(), weightCard(), notesCard()));
  }});

  S.push({ id: 'widget-closeup', title: '桌面小组件 · 待办与习惯原尺寸', build: function () {
    return h('div', {class: 'page'},
      h('div', {class: 'wnote'}, '原尺寸 250×248dp（4×4 单元格，可缩放）。勾选与按钮热区 44dp，视觉 24 / 32dp。'),
      h('div', {class: 'home single'}, todoCard(), habitCard()));
  }});

  S.push({ id: 'widget-states', title: '桌面小组件 · 操作后的状态', build: function () {
    var a = wcard('todo', '待办', '今天 1 · 逾期 1');
    a.appendChild(wrow({t: '取快递', s: '今天 15:00 · 刚刚完成', done: true, action: acts(check(true), actLink('撤销', false))}));
    a.appendChild(wrow({t: '交水电费', s: '已逾期 1 天', action: check(false)}));
    a.appendChild(wfoot('撤销只在完成后 15 秒内可用'));

    var b = wcard('todo', '待办', '今天 1 · 逾期 1');
    b.appendChild(wrow({t: '取快递', s: '今天 15:00 · 已完成', done: true, action: acts(check(true), actLink('撤销', true))}));
    b.appendChild(wrow({t: '交水电费', s: '已逾期 1 天', action: check(false)}));
    b.appendChild(wfoot('超过 15 秒：撤销置灰、不可点'));

    var c = wcard('flame', '习惯', null);
    c.appendChild(wrow({t: '每天喝八杯水', s: '今天已打卡 · 连续 7 天', action: acts(actBtn('已打卡', true), actLink('撤销', false))}));
    c.appendChild(wfoot('更新于 09:02'));

    var d = wcard('flame', '习惯', null);
    d.appendChild(wrow({t: '每天读书 20 分钟', s: '今天未打卡 · 连续 2 天', fail: '没打上，重试', action: actBtn('打卡', false)}));
    d.appendChild(wfoot('写失败如实显示，不假装已打卡'));

    return h('div', {class: 'page'},
      h('div', {class: 'wnote'}, '操作后的四种状态：刚完成（可撤销）、超过 15 秒撤销窗口、已打卡（当天可撤）、写失败。'),
      h('div', {class: 'home single'}, a, b, c, d));
  }});

  /* ===== 桌面小组件 · 画廊页（设置入口；参考图：返回 + 标题、卡片下方标名字）
     名称取自 res/values/widget_strings.xml 的 widget_title_*；尺寸 250×248dp / 4×4 格取自 res/xml/widget_*.xml。 */
  var WGALLERY = [
    {key: 'todo', name: '待办', make: function () { return todoCard(); }},
    {key: 'items', name: '物品', make: function () { return itemsCard(); }},
    {key: 'notes', name: '笔记', make: function () { return notesCard(); }},
    {key: 'habits', name: '习惯', make: function () { return habitCard(); }},
    {key: 'ledger', name: '本月支出', make: function () { return ledgerCard(); }},
    {key: 'weight', name: '体重', make: function () { return weightCard(); }}
  ];
  function gitem(spec, on) {
    var prev = h('div', {class: 'wprev'}, h('div', {class: 'wscale'}, spec.make()));
    /* 选中徽章放在预览容器外侧（.wprev 裁切会切掉它），避免盖住卡片右上角的计数文字 */
    var wrap = h('div', {class: 'wprevwrap'}, prev);
    if (on) wrap.appendChild(h('span', {class: 'wbadge'}, ic('check', 14)));
    return h('div', {class: 'witem' + (on ? ' on' : '')}, wrap, h('div', {class: 'wname'}, spec.name));
  }
  function galleryGrid(onKey) {
    var g = h('div', {class: 'wgal'});
    for (var i = 0; i < WGALLERY.length; i++) g.appendChild(gitem(WGALLERY[i], WGALLERY[i].key === onKey));
    return g;
  }
  function galleryHint(text) {
    return h('div', {class: 'hint', style: 'padding:2px 20px 14px'}, text || '共 6 个小组件。点选一个，再点「添加到桌面」。');
  }
  function galleryBar(theme, name) {
    return h('div', {class: 'wbar'},
      h('div', {class: 'wsel'}, '已选 ', h('b', null, name), ' · 4×4 格'),
      btn('添加到桌面', 'primary', {goto: 'widget-gallery-pin-' + theme}));
  }
  function galleryPage(theme, onKey, extra) {
    var p = h('div', {class: 'page'},
      topbar('桌面小组件', {goto: 'settings-' + theme}),
      page(galleryHint(), galleryGrid(onKey)));
    if (extra) append(p, extra);
    return p;
  }

  S.push({ id: 'widget-gallery', title: '设置 · 桌面小组件（全部六类）', build: function (theme) {
    return galleryPage(theme, null);
  }});

  S.push({ id: 'widget-gallery-pick', title: '设置 · 桌面小组件（已选待办）', build: function (theme) {
    return galleryPage(theme, 'todo', galleryBar(theme, '待办'));
  }});

  S.push({ id: 'widget-gallery-pin', title: '设置 · 桌面小组件（系统确认框）', build: function (theme) {
    var d = dlg('添加到主屏幕？', [
      h('div', {class: 'sysnote'}, '系统弹窗，样式由启动器决定，此处为示意'),
      h('div', {class: 'wprev', style: 'margin:14px auto 2px'}, h('div', {class: 'wscale'}, todoCard()))
    ], [{label: '取消'}, {label: '添加', kind: 'strong', goto: 'widget-gallery-done-' + theme}]);
    return galleryPage(theme, 'todo', [galleryBar(theme, '待办'), overlay(d)]);
  }});

  S.push({ id: 'widget-gallery-done', title: '设置 · 桌面小组件（已添加）', build: function (theme) {
    return galleryPage(theme, null, h('div', {class: 'wbar'},
      h('div', {class: 'wsel'}, '已添加到桌面，可在桌面长按调整大小'),
      btn('完成', 'soft', {})));
  }});

  S.push({ id: 'widget-gallery-manual', title: '设置 · 桌面小组件（手动添加）', build: function (theme) {
    var steps = h('div', {class: 'grp', style: 'padding:12px 18px'},
      h('div', {class: 'wstep'}, h('b', null, '1'), '长按桌面空白处'),
      h('div', {class: 'wstep'}, h('b', null, '2'), '在菜单里选「小组件」'),
      h('div', {class: 'wstep'}, h('b', null, '3'), '找到 CC Helper'),
      h('div', {class: 'wstep'}, h('b', null, '4'), '把要用的那个拖到桌面'));
    return h('div', {class: 'page'},
      topbar('桌面小组件', {goto: 'settings-' + theme}),
      page(
        h('div', {class: 'hint', style: 'padding:2px 20px 12px'}, '当前桌面不支持一键添加，按下面四步手动添加。'),
        steps,
        galleryGrid(null)));
  }});

  /* ===== 桌面（启动器）示意：长按图标 → 对话 ===== */
  S.push({ id: 'launcher-icon-longpress', title: '桌面 · 长按图标出现「对话」', build: function (theme) {
    var chat = h('div', {class: 'lmrow', 'data-goto': 'chat-' + theme},
      h('span', {class: 'lbadge'}, ic('chat', 18)), '对话');
    return h('div', {class: 'page'},
      h('div', {class: 'wnote'}, '菜单样式由启动器决定（照微信的样子画）。分隔线上面由启动器提供（示意）；下面带徽章图标的「对话」是本应用提供的静态快捷方式，点按直接进入对话页。'),
      h('div', {class: 'lhome'},
        h('div', {class: 'lmenu'},
          h('div', {class: 'lmrow danger'}, ic('trash', 20), '卸载'),
          h('div', {class: 'lmrow'}, ic('more', 20), '更多功能', h('span', {class: 'sp'}), ic('chevDown', 18)),
          h('div', {class: 'ldiv'}),
          chat),
        h('div', {class: 'licon'},
          h('div', {class: 'lapp'}, ic('spark', 32)),
          h('div', {class: 'lname'}, 'CC Helper'))));
  }});
})();
