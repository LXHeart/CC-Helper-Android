/* 方向 C · 数据中心镜头 */
(function () {
  var S = window.SHOTS;

  S.push({ id: 'dc-home', title: '数据中心 · 六入口', build: function (theme) {
    var mods = [
      ['box', '物品', '保质期与到期', '12', 'dc-list-items-', '1'],
      ['yen', '记账', '收支明细', '23', 'dc-list-ledger-', '4'],
      ['todo', '待办', '要做的事', '5', 'dc-list-todo-', '5'],
      ['scale', '体重', '体重记录', '8', 'dc-list-weight-', '3'],
      ['note', '笔记', '单一纯文本列表', '3', 'dc-notes-', '6'],
      ['flame', '习惯', '今日打卡 · 只读历史', '2', 'dc-habit-', '7']
    ];
    var rows = mods.map(function (m) {
      return h('div', {class: 'row tap', 'data-goto': m[4] + theme},
        accentBox(theme, m[5], m[0]),
        h('div', {class: 'rt'}, m[1], h('small', null, m[2])),
        h('div', {class: 'rv'}, m[3]),
        h('span', {class: 'rchev'}, ic('chev', 18)));
    });
    return h('div', {class: 'page'},
      topbar('数据中心', {goto: 'chat-' + theme}),
      page(
        h('div', {class: 'hint', style: 'padding:2px 20px 12px'}, '六类数据都在本机，无密钥、断网也能用。'),
        grp(rows)
      ));
  }});

  S.push({ id: 'dc-list-items', title: '物品 · 列表', build: function (theme) {
    var rows = [
      lrow({t: '牛奶', pill: pill('即将到期', 'warn'), s: '乳制品 · 到期 2026-12-07', v: '还剩 1 天', goto: 'dc-detail-' + theme}),
      lrow({t: '酸奶', pill: pill('已过期', 'danger'), s: '乳制品 · 到期 2026-12-04', v: '已过期 2 天', goto: 'dc-detail-' + theme}),
      lrow({t: '鸡蛋', pill: pill('时间充足', 'ok'), s: '蛋类 · 到期 2026-12-20', v: '还剩 14 天'}),
      lrow({t: '酱油', pill: pill('时间充足', 'ok'), s: '调味 · 到期 2027-03-01', v: '还剩 85 天'}),
      lrow({t: '猫粮', pill: pill('已处理', 'neutral'), s: '宠物 · 到期 2026-11-30', v: '已处理'})
    ];
    return h('div', {class: 'page'},
      topbar('物品', {goto: 'dc-home-' + theme, right: tbtn('新增', {goto: 'dc-form-' + theme})}),
      chips(chip('全部', true), chip('已过期'), chip('即将到期'), chip('时间充足'), chip('已处理')),
      search('搜物品名'),
      page(grp(rows), h('div', {class: 'hint center', style: 'padding:10px 0 90px'}, '已经到底')),
      h('button', {class: 'fab', 'aria-label': '新增', 'data-goto': 'dc-form-' + theme}, ic('plus', 26)));
  }});

  S.push({ id: 'dc-list-todo', title: '待办 · 列表', build: function (theme) {
    var rows = [
      lrow({check: false, t: '取快递', pill: pill('今天到期', 'warn'), s: '今天 15:00 · 提醒：提前 30 分钟', goto: 'dc-detail-' + theme}),
      lrow({check: false, t: '交水电费', pill: pill('已逾期', 'danger'), s: '2026-12-05 · 无提醒'}),
      lrow({check: false, t: '买猫粮', s: '2026-12-09 · 无提醒'}),
      lrow({check: true, t: '寄生日贺卡', s: '2026-12-03 · 已完成'})
    ];
    return h('div', {class: 'page'},
      topbar('待办', {goto: 'dc-home-' + theme, right: tbtn('新增')}),
      chips(chip('今天', true), chip('以后'), chip('已完成')),
      page(grp(rows), h('div', {class: 'hint center', style: 'padding:10px 0 90px'}, '已经到底')),
      h('button', {class: 'fab', 'aria-label': '新增'}, ic('plus', 26)));
  }});

  S.push({ id: 'dc-list-ledger', title: '记账 · 列表', build: function (theme) {
    var monthBar = grp([
      h('div', {class: 'row'},
        h('span', {class: 'ri'}, ic('calendar', 24)),
        h('div', {class: 'rt'}, '2026年12月'),
        h('div', {class: 'rv'}, '全部月份'),
        h('span', {class: 'rchev'}, ic('chev', 18)))
    ]);
    var rows = [
      lrow({t: '咖啡', s: '12-05 · 餐饮 · 支出', v: '-28.00'}),
      lrow({t: '超市', s: '12-04 · 日用 · 支出', v: '-156.80'}),
      lrow({t: '打车', s: '12-03 · 交通 · 支出', v: '-32.00', pill: pill('已修改', 'neutral')}),
      lrow({t: '工资', s: '12-01 · 收入', v: '+8,500.00'})
    ];
    return h('div', {class: 'page'},
      topbar('记账', {goto: 'dc-home-' + theme, right: tbtn('新增')}),
      chips(chip('全部', true), chip('支出'), chip('收入'), chip('全部分类')),
      page(h('div', {style: 'margin-top:2px'}, monthBar), grp(rows),
        h('div', {class: 'hint center', style: 'padding:10px 0 90px'}, '已经到底')),
      h('button', {class: 'fab', 'aria-label': '新增'}, ic('plus', 26)));
  }});

  S.push({ id: 'dc-list-weight', title: '体重 · 列表', build: function (theme) {
    function day(text) { return h('div', {class: 'sec-title'}, text); }
    var rows = [
      day('2026-12-05'),
      grp([lrow({t: '62.4 公斤', s: '录入单位：公斤 · 晨起空腹', goto: 'dc-detail-weight-' + theme})]),
      day('2026-12-04'),
      grp([lrow({t: '62.8 公斤', s: '录入单位：斤', v: '已修改', goto: 'dc-detail-weight-' + theme})]),
      day('2026-12-02'),
      grp([lrow({t: '63.1 公斤', s: '录入单位：公斤'})]),
      day('2026-11-29'),
      grp([lrow({t: '63.5 公斤', s: '录入单位：公斤'})])
    ];
    return h('div', {class: 'page'},
      topbar('体重', {goto: 'dc-home-' + theme, right: tbtn('新增')}),
      page(rows, h('div', {class: 'hint center', style: 'padding:10px 0 90px'}, '已经到底')),
      h('button', {class: 'fab', 'aria-label': '新增'}, ic('plus', 26)));
  }});

  S.push({ id: 'dc-notes', title: '笔记 · 列表', build: function (theme) {
    var rows = [
      lrow({t: '买猫粮要买无谷的', s: '更新于 2026-12-05 21:14'}),
      lrow({t: '周末露营清单', s: '更新于 2026-12-02 10:31'}),
      lrow({t: '搬家师傅电话 138****5678', s: '更新于 2026-11-28 19:02'})
    ];
    return h('div', {class: 'page'},
      topbar('笔记', {goto: 'dc-home-' + theme, right: tbtn('新增')}),
      search('本地查找笔记'),
      page(grp(rows), h('div', {class: 'hint center', style: 'padding:10px 0 90px'}, '已经到底')),
      h('button', {class: 'fab', 'aria-label': '新增'}, ic('plus', 26)));
  }});

  S.push({ id: 'dc-detail', title: '物品 · 详情', build: function (theme) {
    var fields = [
      field('分类', '乳制品'),
      field('状态', '即将到期'),
      field('剩余天数', '还剩 1 天', {num: true}),
      field('到期日', '2026-12-07'),
      field('生产日期', '2026-11-20'),
      field('保质期', '17 天'),
      field('开封日期', '未开封'),
      field('开封后期限', '未填'),
      field('直填到期日', '未填'),
      field('先别提醒于', '未静默'),
      field('已处理于', '未处理'),
      field('记录日期', '2026-11-20')
    ];
    return h('div', {class: 'page'},
      topbar('物品详情', {goto: 'dc-list-items-' + theme, right: tbtn('编辑', {goto: 'dc-form-' + theme})}),
      page(
        h('div', {class: 'dhead'},
          h('div', {class: 'dt'}, '牛奶'),
          h('div', {class: 'ds'}, pill('即将到期', 'warn'), '到期 2026-12-07')),
        grp(fields),
        h('div', {class: 'pad', style: 'padding-bottom:28px'},
          h('div', {class: 'btnrow', style: 'margin-bottom:10px'},
            btn('先别提醒', 'ghost'),
            btn('标记已处理', 'ghost')),
          btn('删除', 'danger', {block: true}))
      ));
  }});

  S.push({ id: 'dc-detail-weight', title: '体重 · 详情', build: function (theme) {
    var fields = [
      field('体重', '62.4 公斤', {num: true}),
      field('录入单位', '公斤'),
      field('日期', '2026-12-05'),
      field('备注', '晨起空腹'),
      field('来源', '手动'),
      field('是否修改过', '否')
    ];
    return h('div', {class: 'page'},
      topbar('记录详情', {goto: 'dc-list-weight-' + theme, right: tbtn('编辑')}),
      page(
        h('div', {class: 'dhead'},
          h('div', {class: 'dt'}, '62.4 公斤'),
          h('div', {class: 'ds'}, '2026-12-05')),
        grp(fields),
        h('div', {class: 'pad', style: 'padding-bottom:28px'},
          btn('删除', 'danger', {block: true}))
      ));
  }});

  S.push({ id: 'dc-form', title: '物品 · 新增表单', build: function (theme) {
    var seg = h('div', {class: 'seg', style: 'flex-wrap:wrap'});
    seg.appendChild(chip('直填到期日', true));
    seg.appendChild(chip('生产日期 + 保质期'));
    seg.appendChild(chip('开封日期 + 开封后期限'));
    var cat = h('div', {class: 'seg'});
    cat.appendChild(chip('未分类', true));
    cat.appendChild(chip('乳制品'));
    cat.appendChild(chip('调味'));
    return h('div', {class: 'page'},
      topbar('新增物品', {goto: 'dc-list-items-' + theme, right: tbtn('保存')}),
      page(
        grp([
          h('div', {class: 'field'}, h('div', {class: 'fl'}, '物品名（必填，1–30 字）'), h('div', {class: 'input ph'}, '如：牛奶')),
          h('div', {class: 'field'}, h('div', {class: 'fl'}, '分类'), cat),
          h('div', {class: 'field'}, h('div', {class: 'fl'}, '到期方式'), seg),
          h('div', {class: 'field'}, h('div', {class: 'fl'}, '到期日（必填）'), h('div', {class: 'input'}, '2026-12-20'))
        ]),
        h('div', {class: 'hint', style: 'padding:0 20px 14px'}, '保存即校验并落盘，不再多问一次；未保存内容只在本页保留。'),
        h('div', {class: 'pad', style: 'padding-bottom:28px'}, btn('保存', 'primary', {block: true}))
      ));
  }});

  S.push({ id: 'dc-habit', title: '习惯 · 详情与日历', build: function (theme) {
    var cal = h('div', {class: 'cal'});
    ['一', '二', '三', '四', '五', '六', '日'].forEach(function (d) { cal.appendChild(h('div', {class: 'cd hd'}, d)); });
    var days = [30, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 1, 2, 3];
    days.forEach(function (d, i) {
      var cls = 'cd';
      if (i === 0 || i > 31) cls += ' off';
      else if (d === 6) cls += ' on';
      else if (d >= 1 && d <= 5) cls += ' dot';
      cal.appendChild(h('div', {class: cls}, String(d)));
    });
    return h('div', {class: 'page'},
      topbar('习惯详情', {goto: 'dc-home-' + theme, right: tbtn('改名')}),
      page(
        h('div', {class: 'dhead'},
          h('div', {class: 'dt'}, '每天喝八杯水'),
          h('div', {class: 'ds'}, pill('今天已打卡', 'ok'), '连续 6 天')),
        grp([
          field('今日状态', '今天已打卡'),
          field('连续天数', '6 天', {num: true}),
          field('创建日期', '2026-11-20')
        ]),
        h('div', {class: 'sec-title'}, '打卡历史（只读）'),
        h('div', {class: 'grp'}, cal),
        h('div', {class: 'pad', style: 'padding-bottom:28px'},
          h('div', {class: 'btnrow', style: 'margin-bottom:10px'},
            btn('撤销今天打卡', 'ghost'),
            btn('今天打卡', 'primary')),
          btn('删除', 'danger', {block: true}))
      ));
  }});

  S.push({ id: 'dc-category', title: '分类管理 · 删除确认', build: function (theme) {
    function crow(name, count, locked) {
      return h('div', {class: 'row'},
        h('span', {class: 'ri'}, ic('tag', 24)),
        h('div', {class: 'rt'}, name, h('small', null, count + (locked ? ' · 默认分类不可删除' : ''))),
        locked ? null : h('span', {class: 'link'}, '改名'),
        locked ? null : h('span', {class: 'link danger'}, '删除'));
    }
    return h('div', {class: 'page'},
      topbar('管理分类', {goto: 'dc-list-items-' + theme, right: tbtn('完成')}),
      page(
        h('div', {class: 'hint', style: 'padding:2px 20px 12px'}, '删除分类后，分类下的物品会保留并归为「未分类」。'),
        grp([crow('乳制品', '3 件'), crow('调味', '5 件'), crow('蛋类', '2 件'), crow('未分类', '1 件', true)])
      ),
      overlay(dlg('删除「调味」？', [
        ul(['将删除分类「调味」。', '分类下的 5 件物品会保留，归类改为「未分类」。', '此操作不可撤销。'])
      ], [{label: '取消'}, {label: '删除这个分类', kind: 'danger'}])));
  }});
})();
