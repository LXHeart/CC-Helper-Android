/* 方向 C · 设置族、小组件与启动页 */
(function () {
  var S = window.SHOTS;

  function settingsGroups(theme, upto) {
    var groups = [
      grp([
        row({ic: 'spark', t: 'AI 服务', v: '检查已通过', goto: 'settings-ai-' + theme}),
        row({ic: 'brain', t: '个人记忆', v: '3 条', goto: 'settings-memory-' + theme})
      ]),
      grp([
        row({ic: 'box', t: '物品到期提醒', sw: true}),
        row({ic: 'todo', t: '待办到期提醒', sw: true}),
        row({ic: 'clock', t: '待办默认提醒时机', v: '提前 30 分钟'}),
        row({ic: 'moon', t: '免打扰时段', v: '22:00–08:00'}),
        row({ic: 'sun', t: '今日简报', sw: true}),
        row({ic: 'bell', t: '系统通知权限', v: '已开启'}),
        row({ic: 'alert', t: '准时提醒', v: '去授权'})
      ]),
      grp([
        row({ic: 'scale', t: '显示单位', v: 'kg'}),
        row({ic: 'user', t: '身高', v: '172 厘米'}),
        row({ic: 'chart', t: '目标体重', v: '65 公斤'}),
        row({ic: 'calendar', t: '目标日期', v: '2027-03-01'})
      ]),
      grp([row({ic: 'box', t: '临期阈值', v: '7 天'})]),
      grp([row({ic: 'widgets', t: '桌面小组件', v: '6 个', goto: 'widget-gallery-' + theme})]),
      grp([row({ic: 'sun', t: '主题', v: '跟随系统', goto: 'settings-dialogs-' + theme})]),
      grp([row({ic: 'globe', t: '界面语言', v: '简体中文'})]),
      grp([
        row({ic: 'down', t: '导出 App 备份', sub: '含六类数据与偏好；不含密钥与对话历史'}),
        row({ic: 'trash', t: '清空记账'}),
        row({ic: 'trash', t: '清除已完成待办'}),
        row({ic: 'trash', t: '清空物品'}),
        row({ic: 'trash', t: '清空体重记录'}),
        row({ic: 'trash', t: '清空笔记'}),
        row({ic: 'trash', t: '清空习惯', sub: '含全部打卡记录'}),
        row({ic: 'history', t: '清空对话历史', sub: '只清这段对话的消息记录；六类业务数据与密钥都不动', danger: true}),
        row({ic: 'alert', t: '清空全部数据', sub: '含六模块数据、密钥与临时态', danger: true, goto: 'strong-confirm-' + theme})
      ]),
      grp([
        row({ic: 'shield', t: '对话出网口径'}),
        row({ic: 'mic', t: '语音出网口径'}),
        row({ic: 'note', t: '笔记出网口径'}),
        row({ic: 'home', t: '桌面小组件与通知可见性'}),
        row({ic: 'lock', t: '本机数据声明'}),
        row({ic: 'info', t: '版本', v: '0.2.0+14', chev: false})
      ])
    ];
    return upto ? groups.slice(0, upto) : groups;
  }

  S.push({ id: 'settings', title: '设置 · 九分组', build: function (theme) {
    return h('div', {class: 'page'},
      topbar('设置', {goto: 'chat-' + theme}),
      page.apply(null, settingsGroups(theme).concat([h('div', {style: 'height:24px'})])));
  }});

  S.push({ id: 'settings-ai', title: 'AI 服务', build: function (theme) {
    return h('div', {class: 'page'},
      topbar('AI 服务', {goto: 'settings-' + theme}),
      page(
        grp([
          field('服务', 'MiniMax'),
          field('模型', 'MiniMax-M2.7'),
          field('状态', '检查已通过'),
          field('最近检查', '12-05 18:55 · 仅代表当时结果')
        ]),
        h('div', {class: 'pad', style: 'padding-bottom:14px'},
          btn('检查连接', 'primary', {block: true}),
          h('div', {class: 'hint', style: 'margin-top:10px'}, '检查会向 MiniMax 发送少量测试内容，可能产生 API 费用。不读取对话或业务数据。')),
        h('div', {class: 'sec-title'}, '能力状态'),
        grp([
          row({ic: 'spark', t: '文字对话', v: '已验证', chev: false}),
          row({ic: 'mic', t: '语音识别', v: '待验证', chev: false}),
          row({ic: 'image', t: '图片理解', v: '待验证', chev: false}),
          row({ic: 'file', t: '文档理解', v: '待验证', chev: false})
        ]),
        h('div', {class: 'sec-title'}, 'API 密钥'),
        grp([
          row({ic: 'lock', t: '密钥', v: 'sk-****1234', chev: false}),
          row({ic: 'trash', t: '移除密钥', danger: true})
        ]),
        grp([row({ic: 'info', t: '隐私与备份说明', sub: '密钥只存本机，排除系统备份；换设备需重配'})]),
        h('div', {style: 'height:24px'})
      ));
  }});

  S.push({ id: 'settings-memory', title: '个人记忆', build: function (theme) {
    function mem(title, body, meta, on, sub) {
      return h('div', {class: 'grp'},
        h('div', {class: 'field'},
          h('div', {class: 'fv', style: 'font-weight:600'}, title),
          h('div', {class: 'fv'}, body),
          h('div', {class: 'fl', style: 'margin-top:6px'}, meta)),
        row({ic: 'spark', t: '用于 AI 对话', sub: sub, sw: on}),
        h('div', {class: 'row', style: 'min-height:48px'},
          h('span', {class: 'link'}, '编辑'),
          h('span', {class: 'link danger'}, '忘记')));
    }
    return h('div', {class: 'page'},
      topbar('个人记忆', {goto: 'settings-' + theme, right: tbtn('新增')}),
      page(
        h('div', {class: 'pad', style: 'padding:2px 20px 14px'},
          h('div', {style: 'font-size:18px;font-weight:600'}, '只记住你明确保存的事'),
          h('div', {class: 'hint', style: 'margin-top:6px'}, '例如鞋码、饮食偏好。默认仅保存在本机；打开某条的「用于 AI 对话」后，相关内容会随问题发送给你配置的 AI 服务。随时可停用或忘记。'),
          h('div', {class: 'hint', style: 'margin-top:6px'}, '显示单位、提醒时间和免打扰等仍由设置管理；个人记忆不会自动更改设置或安排提醒。')),
        mem('鞋码', '42 码', '来源：你手动保存 · 更新于 2026-12-05 21:14', true, '已允许发送相关内容；关闭可停用'),
        mem('饮食偏好', '不吃香菜', '来源：你手动保存 · 更新于 2026-11-30 08:20', false, '仅保存在本机'),
        h('div', {class: 'hint', style: 'padding:4px 20px 28px'}, '个人记忆包含在 App 备份中；「清空全部数据」会删除这些记忆。停用或忘记后，新请求不再主动使用原内容；已发送给 AI 的内容无法撤回。')
      ));
  }});

  S.push({ id: 'settings-dialogs', title: '设置 · 主题选择', build: function (theme) {
    function opt(label, on) {
      return h('div', {class: 'row', style: 'min-height:50px;padding:0 4px'},
        h('div', {class: 'rt'}, label),
        on ? h('span', {style: 'color:var(--blue);display:flex'}, ic('check', 20)) : null);
    }
    return h('div', {class: 'page'},
      topbar('设置', {goto: 'chat-' + theme}),
      page.apply(null, settingsGroups(theme, 3)),
      overlay(dlg('主题', [opt('浅色'), opt('深色'), opt('跟随系统', true)], [{label: '取消'}])));
  }});

  S.push({ id: 'strong-confirm', title: '清空全部数据 · 强确认', build: function (theme) {
    return h('div', {class: 'page'},
      topbar('设置', {goto: 'chat-' + theme}),
      page.apply(null, settingsGroups(theme, 3)),
      overlay(dlg('要清空全部数据吗？', [
        ul([
          '会被清掉：物品、记账、待办、体重记录、笔记、习惯（含全部打卡）、个人记忆、模型密钥、临时状态与附件缓存文件。',
          '不会被清掉：应用本身与对话历史（对话历史要单独在本页「数据」组的「清空对话历史」里清）。',
          '不会被清掉：设置与偏好（显示单位、临期阈值、免打扰、各开关）。',
          '此操作不可撤销。'
        ])
      ], [{label: '取消'}, {label: '清空全部数据', kind: 'danger'}])));
  }});

  S.push({ id: 'widget-home', title: '桌面小组件 · 六类', build: function () {
    function wg(icon, title, big, lines) {
      var w = h('div', {class: 'wg'}, h('div', {class: 'wt'}, ic(icon, 16), title));
      if (big) w.appendChild(h('div', {class: 'wn'}, big));
      for (var i = 0; i < lines.length; i++) w.appendChild(h('div', {class: i === 0 && !big ? 'wl' : 'ws'}, lines[i]));
      return w;
    }
    return h('div', {class: 'home'},
      wg('todo', '待办', '2', ['今天到期', '另有 3 条，打开查看']),
      wg('box', '物品', '1', ['今天到期', '另有 2 条，打开查看']),
      wg('yen', '本月支出', '1,286.50', ['12 月 · 更新于 09:00']),
      wg('scale', '体重', '68.4', ['kg · 较上次 -0.2']),
      wg('note', '笔记', null, ['买猫粮要买无谷的', '更新于 12-05']),
      wg('flame', '习惯', null, ['今天已打卡 · 连续 6 天', '今天未打卡 · 连续 2 天']));
  }});

  S.push({ id: 'splash', title: '启动页', build: function () {
    return h('div', {class: 'splash'},
      h('div', {class: 'logo', style: 'width:88px;height:88px;border-radius:30px'}, ic('spark', 46)),
      h('div', {class: 'bn'}, 'CC Helper'),
      h('div', {class: 'bs'}, '个人生活助理 · 数据只存本机'));
  }});
})();
