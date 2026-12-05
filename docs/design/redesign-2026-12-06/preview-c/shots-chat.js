/* 方向 C · 对话族与「今天」镜头 */
(function () {
  var S = window.SHOTS;

  S.push({ id: 'chat', title: '对话 · 正常流', build: function (theme) {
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
            h('span', {class: 'link', 'data-goto': 'dc-detail-' + theme}, '查看'),
            h('span', {class: 'link muted', 'data-goto': 'dc-form-' + theme}, '修改'))
        )
      ),
      h('div', {class: 'ts'}, '09:13'),
      blk(
        tagline('spark', '今日简报'),
        h('p', null, '早上好。今天有 2 条待办到期，1 件物品明天到期，1 个习惯还没打卡。'),
        h('div', {class: 'ra'},
          h('span', {class: 'link', 'data-goto': 'today-' + theme}, '查看今天'),
          h('span', {class: 'link muted', 'data-goto': 'chat-cards-' + theme}, '看看结果卡'))
      )
    );
    return h('div', {class: 'page chat'}, h('div', {class: 'scroll'}, flow), composer(), disc());
  }});

  S.push({ id: 'chat-empty', title: '对话 · 空态引导', build: function (theme) {
    var body = h('div', {class: 'scroll'},
      h('div', {class: 'hero'},
        h('div', {class: 'logo'}, ic('spark', 40)),
        h('div', {class: 'ht'}, '我是 CC Helper'),
        h('div', {class: 'hs'}, '记账、待办、物品保质期、体重、笔记、习惯，都可以直接对我说。')),
      h('div', {class: 'hint center', style: 'padding:4px 16px 14px'}, '选一个例句，改成自己的内容再发送。'),
      h('div', {class: 'scn'}, h('div', {class: 'st'}, '记账'), h('div', {class: 'sd'}, '昨天买咖啡花了 28 块')),
      h('div', {class: 'scn'}, h('div', {class: 'st'}, '待办'), h('div', {class: 'sd'}, '明天下午三点提醒我取快递')),
      h('div', {class: 'scn'}, h('div', {class: 'st'}, '物品'), h('div', {class: 'sd'}, '牛奶 12 月 20 号到期')),
      h('div', {class: 'hint center', style: 'padding:14px 24px 0'}, '直接对我说「打开设置」或「打开数据中心」，我来帮你打开。')
    );
    return h('div', {class: 'page chat'}, body, composer(), disc());
  }});

  S.push({ id: 'chat-cards', title: '对话 · 结果卡族', build: function (theme) {
    var flow = h('div', {class: 'flow'},
      h('div', {class: 'ts'}, '昨天 20:08'),
      blk(
        h('p', null, '这三件事都办好了。'),
        rc(
          rchead(accentBadge(theme, '5', 'todo'), '待办', pill('成功', 'ok')),
          h('div', {class: 'rs'}, '取快递'),
          h('div', {class: 'rr'}, '2026-12-06 15:00 · 提醒：提前 30 分钟'),
          h('div', {class: 'ra'},
            h('span', {class: 'link', 'data-goto': 'dc-list-todo-' + theme}, '查看'),
            h('span', {class: 'link'}, '完成'))
        ),
        rc(
          rchead(accentBadge(theme, '4', 'yen'), '记账', pill('成功', 'ok')),
          h('div', {class: 'rs'}, '本月支出 1,286.50 元'),
          h('div', {class: 'rr'}, '共 23 笔 · 收入 0.00 元'),
          h('div', {class: 'ra'}, h('span', {class: 'link', 'data-goto': 'dc-list-ledger-' + theme}, '查看账目'))
        ),
        rc(
          rchead(accentBadge(theme, '4', 'yen'), '记账', pill('失败', 'danger')),
          h('div', {class: 'rs'}, '这条记账没能落盘'),
          h('div', {class: 'rr'}, '数据没有被改动，原始记录还在。'),
          h('div', {class: 'ra'},
            h('span', {class: 'link'}, '重试'),
            h('span', {class: 'link muted'}, '放弃'))
        )
      )
    );
    var failed = flow.querySelectorAll('.rc')[2];
    failed.className = 'rc fail';
    return h('div', {class: 'page chat'}, h('div', {class: 'scroll'}, flow), composer(), disc());
  }});

  /* 录音浮层：文案取自 voice_recording_overlay.dart；头像 + 状态胶囊为参考图新增元素 */
  function voiceOverlay(cancel) {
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
        h('div', {class: 'vava'}, ic('spark', 36)),
        h('div', {class: 'vpill'},
          h('div', {class: 'vn'}, 'CC Helper'),
          h('div', {class: 'vs'}, ic('mic', 16), '聆听中'))),
      h('div', {class: 'vbot ' + (cancel ? 'cancel' : 'send')},
        h('div', {class: 'vhint' + (cancel ? ' cancel' : '')}, cancel ? '松手取消，移回继续' : '松手发送，上移取消'),
        dots));
  }

  function voiceFlow() {
    return h('div', {class: 'flow'},
      h('div', {class: 'ts'}, '今天 09:20'),
      me('牛奶什么时候到期？'),
      blk(h('p', null, '牛奶还有 1 天到期，12 月 7 日。'))
    );
  }

  S.push({ id: 'chat-voice', title: '对话 · 按住说话（松手发送）', build: function () {
    return h('div', {class: 'page chat'},
      h('div', {class: 'scroll'}, voiceFlow()),
      composer(),
      disc(),
      voiceOverlay(false));
  }});

  S.push({ id: 'chat-voice-cancel', title: '对话 · 按住说话（上移取消）', build: function () {
    return h('div', {class: 'page chat'},
      h('div', {class: 'scroll'}, voiceFlow()),
      composer(),
      disc(),
      voiceOverlay(true));
  }});

  S.push({ id: 'chat-attach', title: '对话 · 附件条', build: function () {
    var flow = h('div', {class: 'flow'},
      h('div', {class: 'ts'}, '今天 09:31'),
      me('这张小票帮我记一下'),
      blk(h('p', null, '我看到了小票上的三行商品。要按这三笔分别记，还是合并成一笔？'))
    );
    var att = h('div', {class: 'att'},
      h('div', {class: 'thumb'}, ic('image', 22)),
      h('div', {style: 'flex:1;min-width:0'},
        h('div', {class: 'at'}, 'IMG_20261206_0931.jpg'),
        h('div', {class: 'as'}, '1 张图片 · 1.2 MB · 随问题发送给你配置的 AI 服务')),
      h('span', {class: 'cbtn'}, ic('close', 20)));
    return h('div', {class: 'page chat'}, h('div', {class: 'scroll'}, flow), att, composer(), disc());
  }});

  S.push({ id: 'today', title: '今天', build: function (theme) {
    var body = h('div', {class: 'scroll'},
      h('div', {class: 'pad', style: 'padding-top:4px'},
        h('div', {class: 'hint'}, '2026-12-06'),
        h('div', {class: 'hint', style: 'margin-top:6px;color:var(--text2)'}, '从原记录整理，点开即可处理。完成、改期或打卡后，这里会同步更新。')),
      h('div', {class: 'sec-title'}, '到期与逾期待办'),
      grp([
        row({ic: 'todo', t: '取快递', sub: '待办 · 今天到期 · 2026-12-06 15:00', goto: 'dc-detail-' + theme}),
        row({ic: 'todo', t: '交水电费', sub: '待办 · 已逾期 · 2026-12-05', goto: 'dc-detail-' + theme})
      ]),
      h('div', {class: 'sec-title'}, '物品到期'),
      grp([
        row({ic: 'box', t: '牛奶', sub: '物品 · 还剩 1 天 · 到期 2026-12-07（生产日期推算）', goto: 'dc-detail-' + theme}),
        row({ic: 'box', t: '酸奶', sub: '物品 · 已过期 2 天 · 到期 2026-12-04（填写的到期日）', goto: 'dc-detail-' + theme})
      ]),
      h('div', {class: 'sec-title'}, '今天的习惯'),
      grp([
        row({ic: 'flame', t: '每天喝八杯水', sub: '习惯 · 今天尚未打卡 · 2026-12-06', goto: 'dc-habit-' + theme})
      ]),
      h('div', {class: 'pad', style: 'padding:6px 16px 28px'},
        btn('查看全部记录与未安排待办', 'ghost', {block: true, goto: 'dc-home-' + theme}))
    );
    return h('div', {class: 'page'},
      topbar('今天', {right: h('button', {class: 'backbtn', 'aria-label': '刷新今天'}, ic('refresh', 20))}),
      body);
  }});
})();
