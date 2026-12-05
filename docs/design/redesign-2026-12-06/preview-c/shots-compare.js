/* 方向 C · 决策对比镜头（身份色三变体 / 品牌字两变体）—— 不属于应用页面 */
(function () {
  var S = window.SHOTS;

  var ACC = window.ACCENTS;

  var MODS = [
    ['box', '物品', '保质期与到期', '12', '1'],
    ['yen', '记账', '收支明细', '23', '4'],
    ['todo', '待办', '要做的事', '5', '5'],
    ['scale', '体重', '体重记录', '8', '3'],
    ['note', '笔记', '单一纯文本列表', '3', '6'],
    ['flame', '习惯', '今日打卡 · 只读历史', '2', '7']
  ];

  /* mode：a = 只在六入口用身份色；b = 全删；c = 按现有实现（入口 + 结果卡徽章都带底色与描边） */
  function entryRows(theme, mode) {
    return MODS.map(function (m) {
      var a = ACC[theme][m[4]];
      var icon;
      if (mode === 'c') {
        icon = h('span', {class: 'ri cbox', style: 'background:' + a[1] + ';box-shadow:inset 0 0 0 1px ' + a[0] + ';color:' + a[0]}, ic(m[0], 22));
      } else if (mode === 'a') {
        icon = h('span', {class: 'ri', style: 'color:' + a[0]}, ic(m[0], 24));
      } else {
        icon = h('span', {class: 'ri'}, ic(m[0], 24));
      }
      return h('div', {class: 'row'},
        icon,
        h('div', {class: 'rt'}, m[1], h('small', null, m[2])),
        h('div', {class: 'rv'}, m[3]),
        h('span', {class: 'rchev'}, ic('chev', 18)));
    });
  }

  function cardHead(theme, mode) {
    var a = ACC[theme]['4'];
    var badge;
    if (mode === 'c') {
      badge = h('span', {class: 'cbadge', style: 'background:' + a[1] + ';box-shadow:inset 0 0 0 1px ' + a[0] + ';color:' + a[0]}, ic('yen', 14));
    } else {
      badge = h('span', {class: 'cbadge plain'}, ic('yen', 18));
    }
    return h('div', {class: 'rh'}, badge, '记账', h('span', {class: 'sp'}), pill('已保存', 'ok'));
  }

  function accentShot(id, title, mode, cap) {
    S.push({ id: id, title: title, build: function (theme) {
      var card = rc(
        cardHead(theme, mode),
        h('div', {class: 'rs'}, '支出 28.00 元'),
        h('div', {class: 'rr'}, '2026-12-05 · 餐饮 · 咖啡'),
        h('div', {class: 'ra'},
          h('span', {class: 'link'}, '查看'),
          h('span', {class: 'link muted'}, '修改'))
      );
      return h('div', {class: 'page'},
        topbar('数据中心', {back: false}),
        page(
          h('div', {class: 'cmp-cap'}, cap),
          h('div', {class: 'sec-title'}, '数据中心 · 六入口'),
          grp(entryRows(theme, mode)),
          h('div', {class: 'sec-title'}, '对话 · 结果卡'),
          h('div', {class: 'pad', style: 'padding-bottom:24px'},
            h('div', {class: 'blk'}, h('p', null, '已记好。'), card))
        ));
    }});
  }

  function brandWord(serif) {
    return h('span', {class: 'cmp-brand ' + (serif ? 'serif' : 'sans')}, 'CC Helper');
  }

  function fontShot(id, title, serif, cap) {
    S.push({ id: id, title: title, build: function () {
      return h('div', {class: 'page chat'},
        h('div', {class: 'scroll'},
          h('div', {class: 'cmp-cap', style: 'padding-top:14px'}, cap),
          h('div', {class: 'sec-title'}, '空态标题'),
          h('div', {class: 'hero', style: 'padding-top:18px'},
            h('div', {class: 'logo'}, ic('spark', 40)),
            h('div', {class: 'ht'}, brandWord(serif)),
            h('div', {class: 'hs'}, '你好，我是 CC Helper。可以让我记账、记体重、登记物品、记待办，或者把想说的话直接发给我。')),
          h('div', {class: 'sec-title'}, '语音浮层胶囊'),
          h('div', {style: 'display:flex;justify-content:center;padding:6px 0 14px'},
            h('div', {class: 'cmp-pill'}, brandWord(serif), h('div', {class: 'vs'}, ic('mic', 16), '聆听中'))),
          h('div', {class: 'sec-title'}, '启动页字标'),
          h('div', {style: 'display:flex;flex-direction:column;align-items:center;padding:10px 0 24px'},
            h('div', {class: 'logo', style: 'width:88px;height:88px;border-radius:30px'}, ic('spark', 46)),
            h('div', {style: 'margin-top:14px'}, brandWord(serif)),
            h('div', {class: 'hint', style: 'margin-top:6px'}, '个人生活助理 · 数据只存本机'))
        ),
        composer(), disc());
    }});
  }

  accentShot('cmp-accent-a', '对比 · 身份色 A：只用在六入口图标', 'a', 'A：只有数据中心六入口图标用身份色（线性、无底色框）；结果卡徽章与其余图标全黑。');
  accentShot('cmp-accent-b', '对比 · 身份色 B：全部删掉', 'b', 'B：身份色全删，六入口图标与结果卡徽章统一黑色线性。');
  accentShot('cmp-accent-c', '对比 · 身份色 C：按现有实现', 'c', 'C：按现有实现——六入口 48px 图标位与结果卡 24px 徽章都用「身份色底 + 1px 身份色描边 + 身份色图标」。');
  fontShot('cmp-font-serif', '对比 · 品牌字衬线', true, '衬线：品牌字 20px / 700，字体栈取 app_tokens.dart 的 serifStack（Songti SC → STSong → Noto Serif SC → Georgia → Times New Roman → serif）。');
  fontShot('cmp-font-sans', '对比 · 品牌字无衬线', false, '无衬线：品牌字 20px / 700，字体栈取 app_tokens.dart 的 sansStack（Inter → -apple-system → BlinkMacSystemFont → PingFang SC → Helvetica Neue → Microsoft YaHei → sans-serif）。');
})();
