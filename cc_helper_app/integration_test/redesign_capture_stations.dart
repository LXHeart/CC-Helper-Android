// ============================================================================
// integration_test/redesign_capture_stations.dart —— 「逐页截图装置」的站点清单
// ----------------------------------------------------------------------------
// 依据：docs/design/redesign-2026-11-30（改版前后逐页对比的验收基础）。
//
// 【本文件是什么】
//   改版前逐页基线的**站点定义**（两轮共用的同一批站点）：
//   · 阶段 A（空库 · 未配置密钥）：首次进入 / 输入区 / 顶栏菜单 / 清空历史确认 /
//     空流引导 / 设置页（无密钥态）/ 数据中心空态；
//   · 阶段 B（六模块铺数据 · 已配置密钥）：对话首页（气泡 / 历史头 / 处理中 /
//     排队中 / 失败态 / 已放弃 / 回到最新浮钮 / 输入区 / 录音态 / 语音稿回填）/
//     今日简报卡 / 到期提醒卡 / ≥2 成功结果卡 / 趋势卡 / 失败结果卡 / 候选卡 /
//     待确认卡 / 撤销窗口 / 字段展开；数据中心六模块的首页 / 列表 / 分类管理 /
//     详情 / 表单 / 习惯日历；设置页各屏 + 五类弹层 + 三处强确认。
//
// 【为什么独立成一个文件】
//   拍摄轮（`redesign_capture_test.dart`）与溢出扫描轮
//   （`redesign_sweep_test.dart`）**共用同一批站点**，但分成两次
//   `flutter test` 运行：
//   · 模拟器在长跑中被宿主 OOM 杀掉时（实测 2026-12-01：拍摄轮跑完、扫描轮
//     跑到一半设备消失，`flutter test` 以 "did not complete" 收场），
//     分成两轮 → 拍摄产物已落盘取回，不受扫描轮失败影响；
//   · 两轮各自是**独立的 app 进程** → 内存不累积，模拟器压力减半。
//
// 【纪律】
//   · 只走真实控件（输入框 / 发送钮 / chips / 行 / 顶栏按钮），与
//     tool_flow_test.dart / chat_flow_test.dart 同一路径；LLM / ASR / 存储 /
//     通知用既有替身（见 redesign_capture_support.dart 头注）；
//   · 主题只走应用自己的三档状态机（appThemeModeProvider），不碰系统设置；
//   · 单个站点失败只记录到 manifest，不中断整轮；异常原文进 run.log。
// ============================================================================
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart' show ResultCard;
import 'package:cc_helper_app/data_center/data_center_widgets.dart'
    show DataCenterChip;
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/mocks.dart' show toolCallEvents;
import 'redesign_capture_support.dart';

/// 假密钥（**只在本机内存里**，用于让设置页显示「已配置」态）。
///
/// LLM 是脚本替身，密钥从不参与任何网络请求；这里用固定字面量而不是
/// 真实密钥 → 装置产物里不可能带出真凭据。
const String captureFakeApiKey = 'sk-capture-fixture-key-not-a-real-credential';

/// 分类 / 状态 chip（按文字）。
Finder _chip(String label) => find.descendant(
  of: find.byType(DataCenterChip),
  matching: find.text(label),
);

/// 是否有弹层 / 菜单 / sheet 在最上层。
bool _overlayOpen(WidgetTester tester) => find
    .byWidgetPredicate(
      (Widget w) =>
          w is Dialog ||
          w is BottomSheet ||
          w is PopupMenuItem<dynamic> ||
          w is DatePickerDialog,
    )
    .evaluate()
    .isNotEmpty;

/// 关掉所有弹层（最多四层）。
Future<void> _closeOverlays(CaptureContext ctx, WidgetTester tester) async {
  for (var i = 0; i < 4 && _overlayOpen(tester); i++) {
    await ctx.pop();
  }
}

/// 站点的 `arrive`：弹层会冻结展示时的主题 → 切主题后关掉再重开。
///
/// 关掉的是**所有**弹层：分类管理类站点是「管理弹层 → 新增/删除弹层」两层，
/// 只 pop 一层的话，下一次 `open()` 点的是被模态遮罩盖住的底层控件，点击会
/// 落到遮罩上把剩下的弹层也关掉（实测 2026-12-01：深色那轮 dc-category-add
/// 找不到「新增分类」）。
Future<void> _reopen(
  CaptureContext ctx,
  WidgetTester tester,
  Future<void> Function() open,
) async {
  await _closeOverlays(ctx, tester);
  await open();
}

/// 从根路由重新进入数据中心的某个模块列表。
///
/// 每个模块组的第一站都从这里起步：某一站失败时 guard 会退回根路由，
/// 后面的模块仍能独立到达（否则一个失败会连锁掉整条数据中心链）。
Future<void> _openModule(CaptureContext ctx, String module) async {
  await ctx.resetToRoot();
  await ctx.pushNamed('/data-center');
  await ctx.tapText(module);
}

/// 点某个表单字段：按字段 label 找到它所在的 Column，再点这个 Column 里的
/// InkWell（下拉/日期/时刻行都是「label Text + InkWell」同构）。
///
/// 不用 `find.text('未选').last` —— 320dp + 2.0 倍字号下表单很长，屏幕外的
/// 字段根本没构建，`.last` 会点到别的字段上。
Future<void> _tapField(CaptureContext ctx, String label) async {
  await ctx.scrollUntilVisible(find.text(label));
  final column = find.ancestor(
    of: find.text(label).first,
    matching: find.byType(Column),
  );
  final field = find.descendant(
    of: column.first,
    matching: find.byType(InkWell),
  );
  if (field.evaluate().isEmpty) {
    throw StateError('_tapField: no InkWell under label "$label"');
  }
  await ctx.tap(field.first);
}

/// 在指定横向 chips 行里点某个 chip（先横滚到它被构建；320dp 下末位 chip
/// 常常还没进构建范围）。
Future<void> _tapChipInRow(
  CaptureContext ctx,
  String label,
  Finder anchor,
) async {
  final chip = _chip(label);
  await ctx.scrollHorizontallyUntilVisible(chip, within: anchor);
  await ctx.tap(chip);
}

/// 打开物品列表的「管理分类」弹层。
///
/// 「管理分类」在分类 chips 行尾，横向 ListView 未滚到时不构建 → 必须先横向
/// 滚到它出现（直接 tap 会 finder 0 个）。
Future<void> _openCategoryManager(
  CaptureContext ctx,
  WidgetTester tester,
) async {
  final manage = find.byKey(const Key('dc-category-manage'));
  await ctx.scrollHorizontallyUntilVisible(
    manage,
    // 物品页有两条横向 chips 行（状态 / 分类）；用分类行首的「全部分类」
    // 作锚点，确保滚的是分类那一行。
    within: find.text('全部分类'),
  );
  await ctx.tap(manage);
}

ArriveCallback _arrive(
  CaptureContext ctx,
  WidgetTester tester,
  Future<void> Function() open,
) =>
    (AppThemeMode mode) => _reopen(ctx, tester, open);

Finder get _input => find.byKey(const Key('chat-input'));
Finder get _voiceButton => find.byKey(const Key('chat-voice-button'));

/// 一段纯文本 LLM 响应。
List<LlmEvent> _text(String reply) => <LlmEvent>[
  TextDelta(reply),
  const Done(),
];

// ─────────────────────────────────────────────────────────────────────────────
// 阶段 A：空库 · 未配置密钥
// ─────────────────────────────────────────────────────────────────────────────

/// 走完阶段 A 的全部站点（空库 · 未配置密钥）。
///
/// [sweep] = true 时只落点、不截图（溢出扫描轮用）。
/// [ledger] 跨阶段共享 → 两阶段的站点累积进同一份清单。
Future<CaptureContext> runPhaseEmptyNoKey(
  WidgetTester tester,
  CaptureStore store,
  OverflowCollector collector,
  CaptureLedger ledger, {
  bool sweep = false,
}) async {
  final t = tester;
  final ctx = await pumpCaptureApp(
    t,
    store: store,
    apiKey: null,
    withData: false,
    sweep: sweep,
    collector: collector,
    ledger: ledger,
  );

  // 首次进入：空库 + 今日简报（零数据）+ 无密钥横幅。
  await ctx.guard('chat-home-first-run', () async {
    await ctx.jumpTo(0);
    await ctx.station(
      'chat-home-first-run',
      state: '首次进入（空库 · 未配置密钥）：今日简报零数据卡 + 无密钥降级横幅',
    );
  });
  await ctx.guard('chat-composer-nokey', () async {
    await ctx.jumpToBottom();
    await ctx.station(
      'chat-composer-nokey',
      state: '未配置密钥时的输入区（空输入 · 发送钮置灰 · 语音钮置灰 + 原因提示行）',
    );
  });
  await ctx.guard('chat-home-menu', () async {
    await ctx.jumpTo(0);
    await ctx.station(
      'chat-home-menu',
      state: '顶栏「更多」溢出菜单展开（仅「清空对话历史」一项）',
      arrive: _arrive(ctx, t, () => ctx.tap(find.byTooltip('更多'))),
    );
  });
  await ctx.guard('chat-home-clear-confirm', () async {
    await ctx.station(
      'chat-home-clear-confirm',
      state: '「清空对话历史」强确认弹层',
      arrive: _arrive(ctx, t, () async {
        await ctx.tap(find.byTooltip('更多'));
        await ctx.tapText('清空对话历史');
      }),
    );
  });
  // 确认清空 → 空流引导（当日简报已发过，不会再来一张）。
  await ctx.guard('chat-home-empty-nokey', () async {
    await _reopen(ctx, t, () async {
      await ctx.tap(find.byTooltip('更多'));
      await ctx.tapText('清空对话历史');
    });
    await ctx.tapText('清空对话历史');
    await ctx.station(
      'chat-home-empty-nokey',
      state: '空流 · 无密钥引导（铃铛图标 +「你好，我是 CC Helper。」+ 引导正文 + 隐私说明 +「去设置」）',
    );
  });
  await ctx.guard('chat-composer-nokey-typed', () async {
    await ctx.type(_input, '记一笔午餐 35 元');
    await ctx.hideKeyboard();
    await ctx.station(
      'chat-composer-nokey-typed',
      state: '未配置密钥时输入了文字（发送钮点亮 · 规则模式）',
    );
  });

  // 设置（未配置密钥）。
  await ctx.guard('settings-nokey', () async {
    await ctx.pushNamed('/settings');
    await ctx.jumpTo(0);
    await ctx.station('settings-nokey', state: '设置页首屏（未配置密钥：「输入密钥」行，无「清除密钥」行）');
  });
  await ctx.guard('settings-nokey-lower', () async {
    await ctx.jumpToBottom();
    await ctx.station(
      'settings-nokey-lower',
      state: '设置页下半屏（瘦了么 / 保质期 / 显示 / 语言 / 数据 / 隐私与关于）',
    );
  });
  await ctx.resetToRoot();

  // 数据中心空态。
  await ctx.guard('dc-home-empty', () async {
    await ctx.pushNamed('/data-center');
    await ctx.station('dc-home-empty', state: '数据中心首页（空库：六入口计数全为 0）');
  });
  await ctx.guard('dc-list-empty', () async {
    await ctx.tapText('物品');
    await ctx.station('dc-list-empty', state: '物品列表空库态（筛选 chips + 搜索框 + 空态引导）');
  });
  await ctx.resetToRoot();
  return ctx;
}

// ─────────────────────────────────────────────────────────────────────────────
// 阶段 B：六模块铺数据 · 已配置密钥
// ─────────────────────────────────────────────────────────────────────────────

/// 走完阶段 B 的全部站点（六模块铺数据 · 已配置密钥）。
///
/// [sweep] = true 时只落点、不截图（溢出扫描轮用）。
/// [ledger] 跨阶段共享 → 两阶段的站点累积进同一份清单。
Future<CaptureContext> runPhaseSeeded(
  WidgetTester tester,
  CaptureStore store,
  OverflowCollector collector,
  CaptureLedger ledger, {
  required bool sweep,
}) async {
  final t = tester;
  final ctx = await pumpCaptureApp(
    t,
    store: store,
    apiKey: captureFakeApiKey,
    withData: true,
    sweep: sweep,
    collector: collector,
    ledger: ledger,
  );
  final today = isoFromToday(0);

  // ── 对话：首页 / 主动卡 / 输入区 ─────────────────────────────────────────
  await ctx.guard('chat-home', () async {
    await ctx.jumpTo(0);
    await ctx.station(
      'chat-home',
      state: '对话首页顶部（衬线品牌字顶栏 + 历史头 + 昨天的 3 轮用户 / 助手气泡）',
    );
  });
  await ctx.guard('chat-cards-alert', () async {
    await ctx.jumpTo(0);
    await ctx.scrollUntilVisible(find.textContaining('件物品到了提醒的档位'), delta: 400);
    await ctx.station('chat-cards-alert', state: '进入对话时的到期提醒卡（应用内「打开即见」）');
  });
  await ctx.guard('chat-cards-briefing', () async {
    await ctx.scrollUntilVisible(find.textContaining('今日简报 ·'), delta: 400);
    await ctx.station(
      'chat-cards-briefing',
      state: '今日简报卡（物品 / 记账 / 待办 / 体重四块）',
    );
  });
  await ctx.guard('chat-composer', () async {
    await ctx.jumpToBottom();
    await ctx.station(
      'chat-composer',
      state: '输入区（已配置密钥 · 空输入 · 发送钮置灰 · 语音钮可用）',
    );
  });
  await ctx.guard('chat-composer-typed', () async {
    await ctx.type(_input, '记一笔午餐 35 元，另外明天下午三点提醒我去取干洗的衣服，谢谢');
    await ctx.hideKeyboard();
    await ctx.station(
      'chat-composer-typed',
      state: '输入区有文字（发送钮点亮 · 计数行 · 多行换行）',
    );
  });
  await ctx.guard('chat-composer-recording', () async {
    await ctx.type(_input, '');
    await ctx.hideKeyboard();
    final gesture = await t.startGesture(t.getCenter(_voiceButton));
    await t.pump();
    await t.pump();
    await ctx.settle();
    await ctx.station(
      'chat-composer-recording',
      state: '按住语音钮：输入框被录音条替换（「松手结束 · 正在听」+ 静态波形）',
    );
    await gesture.up();
    await ctx.settle();
  });
  await ctx.guard('chat-composer-voice-result', () async {
    await ctx.station('chat-composer-voice-result', state: '松手识别后：语音稿回填输入框');
    await ctx.type(_input, '');
    await ctx.hideKeyboard();
  });

  // ── 对话：处理中 / 排队中 / 失败态 / 已放弃 / 回到最新浮钮 ───────────────
  await ctx.guard('chat-home-processing', () async {
    final held = await ctx.sendHold('帮我把下周的待办都列出来');
    await ctx.jumpToBottom();
    await ctx.station('chat-home-processing', state: '「正在处理…」处理中指示（请求挂起）');
    await ctx.feed(held, _text('下周的待办我整理在这儿了。'));
  });
  await ctx.guard('chat-home-queued', () async {
    final first = await ctx.sendHold('顺便记一笔地铁 6 块');
    final second = await ctx.sendHold('再加一条：周五买牛奶');
    await ctx.jumpToBottom();
    await ctx.station('chat-home-queued', state: '处理中继续发送 → 后一条带「排队中」胶囊');
    await ctx.feed(first, _text('记好了：交通支出 ¥6.00。'));
    await ctx.feed(second, _text('已记下「周五买牛奶」。'));
  });
  await ctx.guard('chat-home-fab', () async {
    await ctx.jumpTo(0);
    await ctx.station('chat-home-fab', state: '上滚离开底部 →「回到最新消息」浮钮（含未读角标）');
  });
  await ctx.guard('chat-home-failed', () async {
    final failed = await ctx.sendHold('明天天气怎么样？');
    await ctx.feed(failed, <LlmEvent>[const Fail(LlmError.network)]);
    await ctx.jumpToBottom();
    await ctx.station(
      'chat-home-failed',
      state: '气泡失败态（error_outline + 原因行 +「重试」/「放弃」）',
    );
  });
  await ctx.guard('chat-home-abandoned', () async {
    // 2.0 倍字号 / 320dp 扫描下失败气泡变高，「放弃」会滚出构建范围 → 先找回来。
    final abandon = find.byKey(const Key('chat-abandon-button'));
    final position = ctx.primaryScrollable()?.position;
    ctx.log(
      'abandon pre: btn=${abandon.evaluate().length} '
      'msg=${find.text('明天天气怎么样？').evaluate().length} '
      'pos=${position?.pixels.toStringAsFixed(0)}/'
      '${position?.maxScrollExtent.toStringAsFixed(0)}',
    );
    if (abandon.evaluate().isEmpty) {
      // 退一步：先滚到失败消息本身，再找它下面的动作行。
      try {
        await ctx.scrollUntilVisible(find.text('明天天气怎么样？'), delta: -300);
      } on StateError catch (error) {
        ctx.log('abandon msg scroll failed: $error');
      }
    }
    await ctx.scrollUntilVisible(abandon, delta: -300);
    await ctx.tap(abandon);
    await ctx.station('chat-home-abandoned', state: '放弃后气泡带「已放弃」状态胶囊');
  });

  // ── 对话：卡片族 ─────────────────────────────────────────────────────────
  // ① 记一笔 → 成功结果卡。
  await ctx.guard('chat-cards-success', () async {
    await ctx.send(
      '记一笔午餐 35 元',
      toolResponse: toolCallEvents('cap-ledger', 'ledger.add', <String, Object>{
        'amount': 35.0,
        'category': '餐饮',
        'direction': 'out',
        'date': today,
      }),
      continuation: _text('记好了：餐饮支出 ¥35.00，记在今天。'),
    );
    await ctx.jumpToBottom();
    await ctx.station(
      'chat-cards-success',
      state: '「记一笔」成功结果卡（用户气泡 + 助手文字 + 卡片动作）',
    );
  });
  await ctx.guard('chat-cards-expanded', () async {
    await ctx.scrollUntilVisible(find.text('已记一笔支出 · ¥35.00'));
    final card = find.ancestor(
      of: find.text('已记一笔支出 · ¥35.00'),
      matching: find.byType(ResultCard),
    );
    final expand = find.descendant(
      of: card,
      matching: find.byKey(const Key('card-expand-fields')),
    );
    await ctx.tap(expand);
    await ctx.station('chat-cards-expanded', state: '成功结果卡「展开全部字段」');
    await ctx.tap(expand);
  });
  // ② 加待办 → 第二张成功卡。
  await ctx.guard('chat-cards-todo', () async {
    await ctx.send(
      '加个待办：明天给设计师回改版意见',
      toolResponse: toolCallEvents('cap-todo', 'todo.add', <String, Object>{
        'title': '给设计师回改版意见',
        'dueDate': isoFromToday(1),
        'note': '重点看深色模式的对比度',
      }),
      continuation: _text('已记下待办「给设计师回改版意见」，截止明天。'),
    );
    await ctx.jumpToBottom();
    await ctx.station('chat-cards-todo', state: '「加待办」成功结果卡 + 助手文字');
  });
  // ③ 问统计 → 趋势折线卡。
  await ctx.guard('chat-cards-trend', () async {
    await ctx.send(
      '这几个月花了多少？',
      toolResponse: toolCallEvents(
        'cap-stats',
        'ledger.stats',
        <String, Object>{'scope': 'current', 'direction': 'out'},
      ),
      continuation: _text('本月支出合计 ¥1,116.50，餐饮和日用最多；近几个月都在 1,100 上下。'),
    );
    await ctx.jumpToBottom();
    await ctx.station('chat-cards-trend', state: '「花了多少」统计结果卡（趋势折线 + 分类汇总）');
  });
  // ④ 删一笔不存在的账 → 失败结果卡。
  await ctx.guard('chat-cards-failed', () async {
    await ctx.send(
      '把上周五那笔咖啡删掉',
      toolResponse: toolCallEvents(
        'cap-del-miss',
        'ledger.delete',
        <String, Object>{'id': 'no-such-ledger-id'},
      ),
      continuation: _text('没找到那笔咖啡，可能已经删过了。'),
    );
    await ctx.jumpToBottom();
    await ctx.station(
      'chat-cards-failed',
      state: '「删除」失败结果卡（line-danger 描边 + 失败原因 + 页面提示）',
    );
  });
  // ⑤ 删「牛奶」→ 多候选卡。
  await ctx.guard('chat-cards-select', () async {
    await ctx.send(
      '把牛奶删了',
      toolResponse: toolCallEvents(
        'cap-expiry-kw',
        'expiry.delete',
        <String, Object>{'keyword': '牛奶'},
      ),
      continuation: _text('有两件牛奶，你要删哪一件？'),
    );
    await ctx.jumpToBottom();
    await ctx.station('chat-cards-select', state: '多候选「待选择」卡（两件牛奶 · 可选行）');
  });
  // ⑥ 删指定物品 → 待确认卡。
  await ctx.guard('chat-cards-confirm', () async {
    await ctx.send(
      '酸奶不要了，删掉',
      toolResponse: toolCallEvents(
        'cap-expiry-id',
        'expiry.delete',
        <String, Object>{'id': ctx.seedIds.yogurtItemId},
      ),
      continuation: _text('删除不可撤销，确认后我就删。'),
    );
    await ctx.jumpToBottom();
    await ctx.station(
      'chat-cards-confirm',
      state: '「待确认」卡（问句 + 范围 + 不可逆提示 + 危险主钮）',
    );
  });
  // ⑦ 完成待办 → 带 15 秒撤销窗口的成功卡。
  await ctx.guard('chat-cards-undo', () async {
    await ctx.send(
      '取快递已经拿到了',
      toolResponse: toolCallEvents(
        'cap-complete',
        'todo.complete',
        <String, Object>{'id': ctx.seedIds.pickupTodoId},
      ),
      continuation: _text('已完成「取快递」，15 秒内可以撤销。'),
    );
    await ctx.jumpToBottom();
    await ctx.station('chat-cards-undo', state: '「完成待办」成功卡（撤销窗口内「撤销」可点）');
  });
  // ⑧ 汇总：对话底部一屏多卡。
  await ctx.guard('chat-cards', () async {
    await ctx.jumpToBottom();
    await ctx.station('chat-cards', state: '对话底部（候选卡 / 待确认卡 / 完成卡同屏）');
  });
  // ⑨ 清空历史 → 已配置密钥的中性欢迎语。
  await ctx.guard('chat-home-empty-key', () async {
    await ctx.jumpTo(0);
    await ctx.tap(find.byTooltip('更多'));
    await ctx.tapText('清空对话历史');
    await ctx.tapText('清空对话历史');
    await ctx.jumpTo(0);
    await ctx.station('chat-home-empty-key', state: '空流 · 已配置密钥的中性欢迎语（无「去设置」）');
  });

  // ── 数据中心 ────────────────────────────────────────────────────────────
  await ctx.pushNamed('/data-center');
  await ctx.guard('dc-home', () async {
    await ctx.station('dc-home', state: '数据中心首页（六入口 + 真实计数）');
  });
  // 物品。
  await ctx.guard('dc-list', () async {
    await _openModule(ctx, '物品');
    await ctx.station(
      'dc-list',
      state: '物品列表「全部」（状态 chips + 分类 chips + 搜索框 + 行）',
    );
  });
  await ctx.guard('dc-list-expired', () async {
    await _tapChipInRow(ctx, '已过期', find.text('全部'));
    await ctx.station('dc-list-expired', state: '物品列表筛「已过期」（含「先别提醒」行）');
  });
  await ctx.guard('dc-list-handled', () async {
    await _tapChipInRow(ctx, '已处理', find.text('已过期'));
    await ctx.station('dc-list-handled', state: '物品列表筛「已处理」（已归档物品）');
  });
  await ctx.guard('dc-list-filter-empty', () async {
    // 上一站已筛「已处理」，这里只补分类条件。
    await _tapChipInRow(ctx, '美妆', find.text('全部分类'));
    await ctx.station(
      'dc-list-filter-empty',
      state: '筛选条件下无记录（「这个条件下没有记录」+「清除筛选」）',
    );
  });
  await ctx.guard('dc-category-manager', () async {
    // ⚠️ 不要用「点『全部』chip」复位筛选：chip 行是横向懒构建的 ListView，
    //    选过靠后的「美妆」后「全部」已滚出构建范围（实测 finder 0 个）。
    //    从根重新进「物品」= 全新筛选状态。
    await _openModule(ctx, '物品');
    await ctx.station(
      'dc-category-manager',
      state: '「管理分类」弹层（默认分类 + 自定义分类 · 改名 / 删除 · 新增 / 完成）',
      arrive: _arrive(ctx, t, () => _openCategoryManager(ctx, t)),
    );
  });
  await ctx.guard('dc-category-manager-add', () async {
    await ctx.station(
      'dc-category-manager-add',
      state: '分类管理 →「新增分类」命名弹层（输入框 + 取消 / 保存）',
      arrive: _arrive(ctx, t, () async {
        await _openCategoryManager(ctx, t);
        await ctx.tap(find.byKey(const Key('dc-category-add')));
      }),
    );
  });
  await ctx.guard('dc-category-manager-delete', () async {
    await ctx.station(
      'dc-category-manager-delete',
      state: '分类管理 → 删除分类强确认（「分类下 N 件物品会保留」+「此操作不可撤销。」）',
      arrive: _arrive(ctx, t, () async {
        await _openCategoryManager(ctx, t);
        await ctx.tap(find.text('删除').last);
      }),
    );
  });
  await ctx.guard('dc-detail', () async {
    await _closeOverlays(ctx, t);
    await ctx.scrollUntilVisible(find.text('酸奶 500g'));
    await ctx.tapText('酸奶 500g');
    await ctx.station(
      'dc-detail',
      state: '物品详情「酸奶 500g」（已过期 · 状态胶囊 + 12 字段 + 编辑 / 先别提醒 / 标记已处理 / 删除）',
    );
  });
  await ctx.guard('strong-confirm-dialog', () async {
    await ctx.station(
      'strong-confirm-dialog',
      state: '物品详情「删除」强确认弹层（影响范围逐行 + 不可逆 + 危险色执行钮）',
      arrive: _arrive(ctx, t, () => ctx.tapText('删除')),
    );
  });
  await ctx.guard('dc-detail-actions', () async {
    await _closeOverlays(ctx, t);
    await ctx.scrollUntilVisible(find.text('删除'));
    await ctx.station('dc-detail-actions', state: '物品详情底部操作区 + 页脚「到对话中修改这条」');
  });
  await ctx.guard('dc-form-edit', () async {
    await ctx.tapText('编辑');
    await ctx.station('dc-form-edit', state: '编辑物品表单（预填「酸奶 500g」）');
  });
  await ctx.guard('dc-form', () async {
    await ctx.pop();
    await ctx.pop();
    await ctx.tap(find.byKey(const Key('dc-add')));
    await ctx.station('dc-form', state: '新增物品空表单（名称 / 分类 / 到期方式 / 日期 + 底部保存条）');
  });
  await ctx.guard('dc-form-choice', () async {
    await ctx.station(
      'dc-form-choice',
      state: '表单单选弹层（「分类」→ showSettingsChoice）',
      arrive: _arrive(ctx, t, () => _tapField(ctx, '分类')),
    );
  });
  await ctx.guard('dc-form-date', () async {
    await ctx.station(
      'dc-form-date',
      state: '表单日期选择器（showSettingsDate；标题写死为「目标日期」）',
      arrive: _arrive(ctx, t, () => _tapField(ctx, '到期日（必填）')),
    );
  });
  // 待办。
  await ctx.guard('dc-list-todo', () async {
    await _closeOverlays(ctx, t);
    await _openModule(ctx, '待办');
    await ctx.station('dc-list-todo', state: '待办列表「今天」分段（今天到期 / 已逾期）');
  });
  await ctx.guard('dc-list-todo-done', () async {
    await ctx.tap(_chip('已完成'));
    await ctx.station('dc-list-todo-done', state: '待办列表「已完成」分段');
  });
  await ctx.guard('dc-detail-todo', () async {
    await ctx.tap(_chip('今天'));
    await ctx.scrollUntilVisible(find.text('周五站会准备'));
    await ctx.tapText('周五站会准备');
    await ctx.station(
      'dc-detail-todo',
      state: '待办详情「周五站会准备」（截止时刻 / 提醒配置 / 提醒预览 + 设为系统闹钟页脚）',
    );
  });
  await ctx.guard('dc-form-todo', () async {
    await ctx.pop();
    await ctx.tap(find.byKey(const Key('dc-add')));
    await ctx.station(
      'dc-form-todo',
      state: '新增待办空表单（标题 / 截止日期 / 截止时刻 / 重复 / 备注 / 提醒 / 提醒声音 / 预览）',
    );
  });
  await ctx.guard('dc-form-time', () async {
    await ctx.station(
      'dc-form-time',
      state: '表单时间选择器（showSettingsTime ·「截止时刻」）',
      arrive: _arrive(
        ctx,
        t,
        () => _tapField(ctx, '截止时刻（可空；有时刻必须有日期）'),
      ),
    );
  });
  await ctx.guard('dc-form-dirty-confirm', () async {
    await _closeOverlays(ctx, t);
    await ctx.jumpTo(0);
    await ctx.type(find.byType(TextField).first, '草稿');
    await ctx.hideKeyboard();
    ctx.navigator.maybePop();
    await ctx.station(
      'dc-form-dirty-confirm',
      state: '脏稿返回保护弹层「放弃本次修改？」',
      // 弹层会冻结展示时的主题 → 切主题后关掉（继续编辑）再触发一次。
      arrive: (AppThemeMode mode) async {
        if (_overlayOpen(t)) await ctx.tapText('继续编辑');
        ctx.navigator.maybePop();
        await ctx.settle();
      },
    );
    await ctx.tapText('继续编辑');
    await ctx.type(find.byType(TextField).first, '');
    await ctx.hideKeyboard();
  });
  // 记账。
  await ctx.guard('dc-list-ledger', () async {
    await _openModule(ctx, '记账');
    await ctx.station(
      'dc-list-ledger',
      state: '记账列表（月份切换 + 方向 / 分类 chips + 按日分组行）',
    );
  });
  await ctx.guard('dc-detail-ledger', () async {
    await ctx.scrollUntilVisible(find.text('支出 · ¥35.00'));
    await ctx.tapText('支出 · ¥35.00');
    await ctx.station('dc-detail-ledger', state: '记账详情（对话来源的午餐 ¥35.00）');
  });
  await ctx.guard('dc-form-ledger', () async {
    await ctx.pop();
    await ctx.tap(find.byKey(const Key('dc-add')));
    await ctx.station(
      'dc-form-ledger',
      state: '新增记账空表单（金额 / 方向 / 分类 / 日期 / 备注）',
    );
  });
  // 体重。
  await ctx.guard('dc-list-weight', () async {
    await _openModule(ctx, '体重');
    await ctx.station('dc-list-weight', state: '体重记录列表（按日期分组 + 目标概览）');
  });
  await ctx.guard('dc-detail-weight', () async {
    await ctx.scrollUntilVisible(find.text('71.5 公斤'));
    await ctx.tapText('71.5 公斤');
    await ctx.station('dc-detail-weight', state: '体重记录详情（今天的 71.5 公斤 + BMI）');
  });
  // 笔记。
  await ctx.guard('dc-list-notes', () async {
    await _openModule(ctx, '笔记');
    await ctx.station('dc-list-notes', state: '笔记列表（本地查找框 + 纯文本行 + 来源标签）');
  });
  await ctx.guard('dc-detail-note', () async {
    await ctx.scrollUntilVisible(find.text('改版验收要点'));
    await ctx.tapText('改版验收要点');
    await ctx.station('dc-detail-note', state: '笔记详情（标题 + 多行正文）');
  });
  await ctx.guard('dc-detail-note-long', () async {
    await ctx.pop();
    await ctx.scrollUntilVisible(find.textContaining('很长的会议记录'));
    await ctx.tap(find.textContaining('很长的会议记录').first);
    await ctx.station('dc-detail-note-long', state: '笔记详情（无标题长正文 · 窄屏换行）');
  });
  await ctx.guard('dc-form-note', () async {
    // 不依赖上一站留下的导航栈：从根重新进「笔记」再点新增。
    await _openModule(ctx, '笔记');
    await ctx.tap(find.byKey(const Key('dc-add')));
    await ctx.station('dc-form-note', state: '新增笔记空表单（标题 + 6 行正文）');
  });
  // 习惯（含日历）。
  await ctx.guard('dc-list-habits', () async {
    await _openModule(ctx, '习惯');
    await ctx.station('dc-list-habits', state: '习惯列表（今天已打卡 / 未打卡 + 当前连续天数）');
  });
  await ctx.guard('habit-calendar', () async {
    await ctx.scrollUntilVisible(find.text('晨间拉伸 10 分钟'));
    await ctx.tapText('晨间拉伸 10 分钟');
    await ctx.station(
      'habit-calendar',
      state: '习惯详情「晨间拉伸 10 分钟」（历史日历 · 连续 40 天 + 今天打卡 / 改名 / 删除）',
    );
  });
  await ctx.guard('habit-calendar-prev', () async {
    await ctx.scrollUntilVisible(find.text('历史日历 · 只读'));
    await ctx.tap(find.byTooltip('上个月'));
    await ctx.station('habit-calendar-prev', state: '习惯日历翻到上月（有打卡 / 缺卡混合）');
  });
  await ctx.guard('habit-calendar-text', () async {
    await ctx.scrollUntilVisible(find.text('查看按日文本'));
    await ctx.tapText('查看按日文本');
    await ctx.station('habit-calendar-text', state: '习惯日历「查看按日文本」展开（逐日状态）');
  });
  await ctx.guard('habit-calendar-empty', () async {
    await ctx.pop();
    await ctx.scrollUntilVisible(find.text('23 点前放下手机'));
    await ctx.tapText('23 点前放下手机');
    await ctx.station(
      'habit-calendar-empty',
      state: '习惯详情「23 点前放下手机」（无打卡记录的空日历 · 创建前「·」）',
    );
  });
  await ctx.resetToRoot();

  // ── 设置 ────────────────────────────────────────────────────────────────
  await ctx.pushNamed('/settings');
  await ctx.guard('settings', () async {
    await ctx.jumpTo(0);
    await ctx.station('settings', state: '设置页首屏（AI 能力：密钥已配置掩码 + 通知组上半）');
  });
  await ctx.guard('settings-notify', () async {
    await ctx.scrollUntilVisible(find.text('今日简报'));
    await ctx.station(
      'settings-notify',
      state: '设置页「通知」组下半（今日简报 / 提醒方式 / 权限 / 准时提醒）',
    );
  });
  await ctx.guard('settings-weight', () async {
    await ctx.scrollUntilVisible(find.text('显示单位'));
    await ctx.station(
      'settings-weight',
      state: '设置页「瘦了么」（显示单位 / 身高 / 目标体重 / 目标日期）+「保质期」组',
    );
  });
  await ctx.guard('settings-display', () async {
    await ctx.scrollUntilVisible(find.text('导出 App 备份'));
    await ctx.station('settings-display', state: '设置页下半（显示 / 语言 / 数据：七个危险行）');
  });
  await ctx.guard('settings-about', () async {
    await ctx.jumpToBottom();
    await ctx.station('settings-about', state: '设置页「隐私与关于」组（多行长说明 + 版本）');
  });
  await ctx.guard('settings-dialogs', () async {
    await ctx.scrollUntilVisible(find.text('主题'), delta: -300);
    await ctx.station(
      'settings-dialogs',
      state: '「主题」三档单选弹层（跟随系统 / 浅色 / 深色 + 取消）',
      arrive: _arrive(ctx, t, () => ctx.tapText('主题')),
    );
  });
  await ctx.guard('settings-dialogs-input', () async {
    // 上一个站点把单选弹层留在屏上 → 先关掉，否则滚动手势被模态遮罩吃掉。
    await _closeOverlays(ctx, t);
    await ctx.scrollUntilVisible(find.text('身高'), delta: -300);
    await ctx.station(
      'settings-dialogs-input',
      state: '「身高」文本输入弹层（说明 + label + 预填 175 + 取消 / 保存）',
      arrive: _arrive(ctx, t, () => ctx.tapText('身高')),
    );
  });
  await ctx.guard('settings-dialogs-date', () async {
    await _closeOverlays(ctx, t);
    await ctx.scrollUntilVisible(find.text('目标日期'), delta: -300);
    await ctx.station(
      'settings-dialogs-date',
      state: '「目标日期」日期选择器（showSettingsDate）',
      arrive: _arrive(ctx, t, () => ctx.tapText('目标日期')),
    );
  });
  await ctx.guard('settings-dialogs-time', () async {
    await _closeOverlays(ctx, t);
    await ctx.scrollUntilVisible(find.text('免打扰时段'), delta: -300);
    await ctx.station(
      'settings-dialogs-time',
      state: '「免打扰开始」时间选择器（showSettingsTime）',
      arrive: _arrive(ctx, t, () => ctx.tapText('免打扰时段')),
    );
  });
  await ctx.guard('settings-dialogs-sheet', () async {
    await _closeOverlays(ctx, t);
    await ctx.scrollUntilVisible(find.text('导出 App 备份'));
    await ctx.station(
      'settings-dialogs-sheet',
      state: '「备份要放到哪儿？」底部面板（复制 / 分享 / 保存为文件）',
      arrive: _arrive(ctx, t, () => ctx.tapText('导出 App 备份')),
    );
  });
  await ctx.guard('strong-confirm-dialog-clear-all', () async {
    await _closeOverlays(ctx, t);
    await ctx.scrollUntilVisible(find.text('清空全部数据'));
    await ctx.station(
      'strong-confirm-dialog-clear-all',
      state: '「清空全部数据」强确认弹层（四行范围 · 正文可滚动）',
      arrive: _arrive(ctx, t, () => ctx.tapText('清空全部数据')),
    );
  });
  await ctx.guard('strong-confirm-dialog-clear-key', () async {
    await _closeOverlays(ctx, t);
    await ctx.jumpTo(0);
    await ctx.station(
      'strong-confirm-dialog-clear-key',
      state: '设置「清除密钥」强确认弹层（三行范围）',
      arrive: _arrive(ctx, t, () => ctx.tapText('清除密钥')),
    );
  });
  await _closeOverlays(ctx, t);
  await ctx.resetToRoot();
  return ctx;
}
