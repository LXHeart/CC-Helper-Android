/* 品牌改版 · 吉祥物浮层 / 图标 / 入口页
   ----------------------------------------------------------------------
   用户裁决（2026-12-07，逐条累积）：
     ① 图标用整卡、圆角方；
     ② 图标下面的「CC」文字全部去掉（对话页浮层与语音浮层都不带文字）；
     ③ 点击图标 → 以图标为原点展开一个「类似图 2」的角色主页式入口页；
     ④ 设置、数据中心放进这个入口页；后续扩展功能统一从这个图标进；
     ⑤ **入口页不要「对话」和「更多」两格，只把设置与数据中心放上去。**

   图 2 参照点（Muse 角色主页）：
     顶栏：左上关闭(圆) · 中间大头像(带铅笔角标) · 右上分享(圆角方)
     其下：名字 + 「在线」→ 一条图标 tab 栏 → 分组标题 + 记录列表
   本版按裁决 ⑤：图标栏只保留「设置」「数据中心」两格 → 三种排法供选。
 */
(function () {
  var S = window.SHOTS;

  /* ===== 吉祥物浮层 ===== */
  /* 整卡圆角方，固定挂对话区顶部正中；不带任何文字标签（裁决 ②）。 */
  function mascot(o) {
    o = o || {};
    var size = o.size || 84;
    return h('div', {class: 'mascot ' + (o.cls || '')},
      h('div', {class: 'mascot-img', style: 'width:' + size + 'px;height:' + size + 'px'},
        h('img', {src: 'assets/icon-card.png', alt: 'CC'})));
  }

  S.push({ id: 'mascot-float', title: '对话 · 吉祥物浮层（顶部正中 · 整卡圆角方 · 无文字）', build: function (theme) {
    var flow = h('div', {class: 'flow'},
      h('div', {class: 'ts'}, '今天 09:12'),
      me('帮我记一笔：昨天买咖啡花了 28 块'),
      blk(
        h('p', null, '已记好。'),
        rc(
          rchead(accentBadge(theme, '4', 'yen'), '记账', pill('成功', 'ok')),
          h('div', {class: 'rs'}, '支出 28.00 元'),
          h('div', {class: 'rr'}, '2026-12-05 · 餐饮 · 咖啡'),
          h('div', {class: 'ra'},
            h('span', {class: 'link'}, '查看'),
            h('span', {class: 'link muted'}, '修改'))
        )
      ),
      h('div', {class: 'ts'}, '09:13'),
      blk(
        tagline('spark', '今日简报'),
        h('p', null, '早上好。今天有 2 条待办到期，1 件物品明天到期，1 个习惯还没打卡。'))
    );
    return h('div', {class: 'page chat'},
      h('div', {class: 'scroll'}, flow),
      mascot({cls: 'mascot-top'}),
      composer(),
      disc());
  }});

  /* ===== 入口页 · 公共骨架 ===== */
  function hubTop() {
    return h('div', {class: 'hub-top'},
      h('button', {class: 'hub-x', 'aria-label': '关闭'}, ic('close', 22)),
      h('div', {class: 'hub-ava'},
        h('div', {class: 'hub-ava-img'}, h('img', {src: 'assets/icon-card.png', alt: 'CC'})),
        h('div', {class: 'hub-ava-badge'}, ic('edit', 13))),
      h('button', {class: 'hub-share', 'aria-label': '分享'}, ic('share', 22)));
  }

  function hubIdentity() {
    return h('div', {class: 'hub-id'},
      h('div', {class: 'hub-name'}, 'CC'),
      h('div', {class: 'hub-state'}, '在线'));
  }

  /* 图标栏：裁决 ⑤ 后只留「设置」「数据中心」两格。 */
  var HUB_TABS = [
    {id: 'settings', ic: 'gear', label: '设置'},
    {id: 'data', ic: 'db', label: '数据中心'}
  ];

  function hubRail(active) {
    var rail = h('div', {class: 'hub-rail'});
    HUB_TABS.forEach(function (t) {
      rail.appendChild(h('div', {class: 'hub-tab' + (t.id === active ? ' on' : '')},
        ic(t.ic, 22), h('span', null, t.label)));
    });
    return rail;
  }

  /* 功能入口行：图标 + 标题 + 副标 + 当前值 + chevron */
  function hubEntry(icon, title, sub, value) {
    return h('div', {class: 'hub-entry'},
      h('div', {class: 'hub-eicon'}, ic(icon, 22)),
      h('div', {class: 'hub-emain'},
        h('div', {class: 'hub-etitle'}, title),
        h('div', {class: 'hub-esub'}, sub)),
      value ? h('div', {class: 'hub-evalue'}, value) : null,
      h('span', {class: 'hub-echev'}, ic('chev', 18)));
  }

  /* 设置分组内容 */
  function settingsBlock() {
    return [
      h('div', {class: 'sec-title'}, '设置'),
      h('div', {class: 'hub-card'},
        hubEntry('sun', '主题与外观', '浅色 / 深色、字号', '跟随系统'),
        hubEntry('bell', '通知', '提醒频控、准点闹钟', '已开启'),
        hubEntry('brain', 'AI 服务', '模型、密钥、语音', 'MiniMax')),
      h('div', {class: 'sec-title'}, '数据'),
      h('div', {class: 'hub-card'},
        hubEntry('user', '个人记忆', 'CC 记住的偏好与事实', '12 条'),
        hubEntry('widgets', '桌面小组件', '六类可操作小组件', '已添加'),
        hubEntry('down', '备份与导出', '导出本机数据 / 恢复', null),
        hubEntry('trash', '清空全部数据', '不可撤销，操作前会二次确认', null))
    ];
  }

  /* 数据中心分组内容（六域入口，右侧带计数） */
  function dataBlock() {
    return [
      h('div', {class: 'sec-title'}, '数据中心'),
      h('div', {class: 'hub-card'},
        hubEntry('yen', '记账', '收支明细', '1,286.50'),
        hubEntry('todo', '待办', '要做的事', '5'),
        hubEntry('box', '物品', '保质期与到期', '12'),
        hubEntry('scale', '体重', '体重记录', '8'),
        hubEntry('note', '笔记', '纯文本列表', '3'),
        hubEntry('flame', '习惯', '今日打卡 · 历史', '2'))
    ];
  }

  /* ---- 排法 A：两格 tab 切换（最贴图 2 原骨架） ---- */
  S.push({ id: 'hub-a-settings', title: '排法 A · 设置（两格 tab 切换）', build: function (theme) {
    var body = h('div', {class: 'scroll'});
    append(body, settingsBlock());
    return h('div', {class: 'page hub'},
      hubTop(), hubIdentity(), hubRail('settings'), body);
  }});

  S.push({ id: 'hub-a-datacenter', title: '排法 A · 数据中心（两格 tab 切换）', build: function (theme) {
    var body = h('div', {class: 'scroll'});
    append(body, dataBlock());
    return h('div', {class: 'page hub'},
      hubTop(), hubIdentity(), hubRail('data'), body);
  }});

  /* ---- 排法 B：一屏两段（设置 + 数据中心 都在同一屏往下滚） ---- */
  S.push({ id: 'hub-b-stacked', title: '排法 B · 一屏两段（设置 + 数据中心）', build: function (theme) {
    var body = h('div', {class: 'scroll'});
    append(body, settingsBlock());
    append(body, dataBlock());
    return h('div', {class: 'page hub'},
      hubTop(), hubIdentity(), hubRail('settings'), body);
  }});

  /* ---- 排法 C：两张入口大卡（点开进入；后续扩展 = 再加一张卡） ---- */
  S.push({ id: 'hub-c-cards', title: '排法 C · 两张入口大卡', build: function (theme) {
    var pick = h('div', {class: 'hub-pick'},
      h('div', {class: 'hub-pickcard'},
        h('div', {class: 'hub-pickic'}, ic('gear', 26)),
        h('div', {class: 'hub-pickt'}, '设置'),
        h('div', {class: 'hub-picks'}, '主题、通知、AI 服务、备份'),
        h('span', {class: 'hub-echev'}, ic('chev', 18))),
      h('div', {class: 'hub-pickcard'},
        h('div', {class: 'hub-pickic'}, ic('db', 26)),
        h('div', {class: 'hub-pickt'}, '数据中心'),
        h('div', {class: 'hub-picks'}, '记账、待办、物品、体重、笔记、习惯'),
        h('span', {class: 'hub-echev'}, ic('chev', 18))));
    var body = h('div', {class: 'scroll'},
      h('div', {class: 'sec-title'}, '从这里进'),
      pick);
    return h('div', {class: 'page hub'},
      hubTop(), hubIdentity(), body);
  }});

  /* ===== 展开过程：图标为原点的过渡中间帧 =====
     真实实现走共享元素（Hero）：浮层图标原地放大成入口页顶部的大头像，
     位置不变 → 视觉上就是「以图标为原点展开」。 */
  S.push({ id: 'hub-expand', title: '入口页 · 以图标为原点展开（过渡中间帧）', build: function (theme) {
    var flow = h('div', {class: 'flow'},
      h('div', {class: 'ts'}, '今天 09:12'),
      me('帮我记一笔：昨天买咖啡花了 28 块'),
      blk(h('p', null, '已记好。'))
    );
    var grow = h('div', {class: 'hub-grow'},
      h('div', {class: 'hub-grow-img'}, h('img', {src: 'assets/icon-card.png', alt: 'CC'})),
      h('div', {class: 'hub-grow-fade'},
        h('div', {class: 'hub-grow-name'}, 'CC'),
        h('div', {class: 'hub-grow-state'}, '在线'),
        h('div', {class: 'hub-grow-rail'},
          h('span', {class: 'on'}, ic('gear', 22)),
          h('span', null, ic('db', 22)))));
    return h('div', {class: 'page chat'},
      h('div', {class: 'scroll'}, flow),
      grow,
      composer(),
      disc());
  }});

  /* ===== 空态 hero：品牌标换成整卡圆角方 ===== */
  S.push({ id: 'brand-empty', title: '对话 · 空态（我是 CC）', build: function (theme) {
    var body = h('div', {class: 'scroll'},
      h('div', {class: 'hero'},
        h('div', {class: 'brand-logo'},
          h('img', {src: 'assets/icon-card.png', alt: 'CC'})),
        h('div', {class: 'ht'}, '我是 CC'),
        h('div', {class: 'hs'}, '记账、待办、物品保质期、体重、笔记、习惯，都可以直接对我说。')),
      h('div', {class: 'hint center', style: 'padding:4px 16px 14px'}, '选一个例句，改成自己的内容再发送。'),
      h('div', {class: 'scn'}, h('div', {class: 'st'}, '记账'), h('div', {class: 'sd'}, '昨天买咖啡花了 28 块')),
      h('div', {class: 'scn'}, h('div', {class: 'st'}, '待办'), h('div', {class: 'sd'}, '明天下午三点提醒我取快递')),
      h('div', {class: 'hint center', style: 'padding:14px 24px 0'}, '点顶部的图标，打开设置与数据中心。')
    );
    return h('div', {class: 'page chat'}, body, composer(), disc());
  }});

  /* ===== 桌面启动器：整卡圆角方 + CC ===== */
  S.push({ id: 'brand-launcher', title: '桌面 · 启动器图标与名称', build: function (theme) {
    return h('div', {class: 'page'},
      h('div', {class: 'lhome'},
        h('div', {class: 'licon'},
          h('div', {class: 'lapp-img'}, h('img', {src: 'assets/icon-card.png', alt: 'CC'})),
          h('div', {class: 'lname'}, 'CC'))));
  }});

  /* ===== 启动页：整卡圆角方 + CC ===== */
  S.push({ id: 'brand-splash', title: '启动页 · CC', build: function () {
    return h('div', {class: 'splash'},
      h('div', {class: 'brand-logo splash-logo'},
        h('img', {src: 'assets/icon-card.png', alt: 'CC'})),
      h('div', {class: 'bn'}, 'CC'),
      h('div', {class: 'bs'}, '个人生活助理 · 数据只存本机'));
  }});

  /* 语音浮层：头像整卡圆角方，胶囊里只留「聆听中」（不留 CC） */
  function voiceOverlayBrand(cancel) {
    var dots = h('div', {class: 'vdots'});
    var n = 57;
    for (var i = 0; i < n; i++) {
      var edge = Math.min(i, n - 1 - i);
      var op = Math.max(0.18, Math.min(1, edge / 5));
      var hgt = cancel ? 5 : 5 + Math.round((Math.sin(i * 0.55) + 1) / 2 * 4);
      dots.appendChild(h('i', {style: 'height:' + hgt + 'px;opacity:' + op.toFixed(2)}));
    }
    return h('div', {class: 'vov'},
      h('div', {class: 'vveil'}),
      h('div', {class: 'vtop'},
        h('div', {class: 'vava-img'}, h('img', {src: 'assets/icon-card.png', alt: 'CC'})),
        h('div', {class: 'vpill'},
          h('div', {class: 'vs'}, ic('mic', 16), '聆听中'))),
      h('div', {class: 'vbot ' + (cancel ? 'cancel' : 'send')},
        h('div', {class: 'vhint' + (cancel ? ' cancel' : '')}, cancel ? '松手取消，移回继续' : '松手发送，上移取消'),
        dots));
  }

  function brandVoiceFlow() {
    return h('div', {class: 'flow'},
      h('div', {class: 'ts'}, '今天 09:20'),
      me('牛奶什么时候到期？'),
      blk(h('p', null, '牛奶还有 1 天到期，12 月 7 日。'))
    );
  }

  S.push({ id: 'brand-voice', title: '对话 · 按住说话（整卡头像 · 无 CC 文字）', build: function () {
    return h('div', {class: 'page chat'},
      h('div', {class: 'scroll'}, brandVoiceFlow()),
      composer(),
      disc(),
      voiceOverlayBrand(false));
  }});

  /* ===== 桌面图标裁切对照（整卡为主推，头部特写仅作参考） ===== */
  S.push({ id: 'brand-icon-compare', title: '桌面图标候选（整卡 / 头部）', build: function (theme) {
    function masked(src, shape, label, note) {
      return h('div', {class: 'icand'},
        h('div', {class: 'icand-img ' + shape}, h('img', {src: src, alt: label})),
        h('div', {class: 'icand-n'}, label),
        h('div', {class: 'icand-t'}, note));
    }
    var body = h('div', {class: 'scroll', style: 'padding:18px 16px'},
      h('div', {class: 'hint'}, '用户 2026-12-07 裁决：桌面图标用整卡圆角方。头部特写仅留作小尺寸备选参考。'),
      h('div', {class: 'icand-grid'},
        masked('assets/icon-card.png', 'rounded', '整卡 · 圆角方', '主推：已定'),
        masked('assets/icon-card.png', 'circle', '整卡 · 圆形', 'Pixel 圆形遮罩'),
        masked('assets/mascot-head.png', 'rounded', '头部 · 圆角方', '48px 下更清晰'),
        masked('assets/mascot-head.png', 'circle', '头部 · 圆形', '头像特写')),
      h('div', {class: 'sec-title'}, '实际尺寸对照'),
      h('div', {class: 'icand-grid small'},
        masked('assets/icon-card-192.png', 'rounded', '整卡 192', 'xxhdpi'),
        masked('assets/icon-card-48.png', 'rounded', '整卡 48', 'mdpi'),
        masked('assets/mascot-head-192.png', 'rounded', '头部 192', 'xxhdpi'),
        masked('assets/mascot-head-48.png', 'rounded', '头部 48', 'mdpi')));
    return h('div', {class: 'page'}, body);
  }});
})();
