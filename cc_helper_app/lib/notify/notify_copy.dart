// ============================================================================
// notify/notify_copy.dart —— 通知 / 提醒 / 补报 / 引导的**文案表**
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.2~§1.4（通知渠道与诚实降级）
//       + docs/requirements/expiry/prd.md §6.3（倒计时文案口径）
//       + docs/requirements/project/prd.md F9.3（今日总览四概览口径）
//
// 【归属】批 6（client-notify-b6）。
//
// 【纪律】
//   · **全部中文**；沿 `chat/prompts.dart` 既有风格（陈述句、不夸张、不催办）；
//   · **中性陈述**（PE-1 / PE-3）：体重块与记账块**不评价**、不催办；
//   · 文案表（带 AC 映射）见交付文档 `DELIVERY-notify.md` §文案表 ——
//     **表与码一一对应**，改文案先改表。
// ============================================================================

/// 通知与提醒的文案（**集中登记**；避免各调用点各写各的）。
class NotifyCopy {
  const NotifyCopy._();

  /// 通知动作按钮「知道了」（PRO-AC-04：写 ackAt，不打开应用）。
  static const String ackActionLabel = '知道了';

  /// 通知动作 id（**载荷回传用**；与工具层 `expiry.ack` 同语义）。
  static const String ackActionId = 'ack';

  /// 通知渠道 id（Android 渠道；创建后不可改名）。
  static const String channelId = 'expiry_reminder';

  /// 通知渠道名（系统设置里可见）。
  static const String channelName = '到期提醒';

  /// 通知渠道说明。
  static const String channelDescription = '物品到期前的提醒（含「知道了」快捷动作）';

  // ── todo 提醒（批 9 S5 · §4 通知面；AD-025）────────────────────────────

  /// todo 子通知动作「完成」（通知上直接完成；**不打开应用**——后台完成事务
  ///   §3.6；无「稍后/再次提醒」动作，U20 明确排除）。
  static const String todoCompleteActionLabel = '完成';

  /// todo「完成」动作 id（**载荷回传用**；后台分发按它路由）。
  static const String todoCompleteActionId = 'complete';

  /// todo 子通知标题（触发时正文用重读库的标题；标题本身中性）。
  static const String todoReminderTitle = '待办提醒';

  /// todo 组摘要标题（摘要永远静默；PRO-AC-62）。
  static const String todoGroupSummaryTitle = '待办提醒';

  /// todo 组摘要正文（按当前有效子项数现算；不为刷新计数重发历史子项）。
  static String todoGroupSummaryBody(int count) {
    if (count <= 0) return '';
    return '有 $count 条待办提醒，点开单条可查看与处理。';
  }

  /// todo 子通知的失效文案（旧 generation / 版本动作回调的诚实反馈语，
  ///   PRO-AC-54：不宽匹配、不冒称完成）。
  static const String todoStaleNotificationNotice =
      '这条提醒已失效（任务已更新或改期），以应用内详情为准。';

  // ── todo 详情页「通知完成」状态行（批 9 S5b · D-B9-02；文案闭集）────────
  //  背景：通知上「完成」的后台事务有 处理中 / 失败可重试 等未确认终态
  //  （journal intent 未翻 done），S5 只在事务层有状态闭集，详情页未接。

  /// 状态行字段标签。
  static const String todoCompleteStatusFieldLabel = '通知完成';

  /// 未确认状态文案（**双态诚实**：intent 未翻 done 时「处理中」与「已失败」
  ///   不可区分，按「结果未确认」陈述；重试接详情页既有「完成」路径，重复
  ///   点击不记两次——PRO-AC-55）。
  static const String todoCompleteUnconfirmedNotice =
      '通知上的「完成」还没确认结果；可点这行再完成一次，重复点击不会记两次。';

  /// 未确认状态的行内动作短标签（点整行等效）。
  static const String todoCompleteRetryLabel = '再试一次';

  /// 通知标题：还剩 N 天（PRO-AC-01 的口径）。
  static String titleForDays(String name, int days) {
    if (days < 0) return '$name · 已过期 ${days.abs()} 天';
    if (days == 0) return '$name · 今天到期';
    return '$name · 还剩 $days 天到期';
  }

  /// 通知正文（**普通档**）。
  static String bodyFor({
    required String categoryName,
    required String expiryIso,
  }) {
    final head = categoryName.isEmpty ? '' : '$categoryName · ';
    return '$head到期日 $expiryIso。点开看详情，或点「$ackActionLabel」先别提醒。';
  }

  /// 通知正文（**终局档**：曾「先别提醒」后到期，PRO-AC-12）。
  static String finalBodyFor({
    required String categoryName,
    required String expiryIso,
    required int expiredDays,
  }) {
    final head = categoryName.isEmpty ? '' : '$categoryName · ';
    return '$head到期日 $expiryIso，已过期 $expiredDays 天。点开看详情。';
  }

  /// 应用内提醒卡摘要（**打开即见**；proactive §1.2「应用内提示」兜底）。
  static String inAppSummary(int count) =>
      count <= 0 ? '暂时没有要提醒的物品' : '$count 件物品到了提醒的档位';

  /// 应用内提醒卡的**引导句**（中性陈述；不评价、不催办）。
  static const String inAppGuidance = '点开卡片可以看具体是哪几件，也可以直接说「先别提醒这件」。';

  /// 补报引导句（PRO-AC-05 / proactive §1.4：通知没发出时的应用内补报口径）。
  ///
  /// ⚠️ **批 6 · S-B6-04**：**中性化**（不写「昨天」——当日失败场景也成立）。
  static String catchUpGuidance(int count) => '应提醒的 $count 件现在补告诉你。';

  /// 一次性「去系统设置开启通知」引导（PRO-AC-05：再次被拒不反复索权）。
  static const String permissionGuide =
      '系统通知还没开，到期提醒只能在这里说一声。想开的话，去「设置 → 通知」里打开一下。';

  /// 通知权限被拒时的**卡内披露**（不说「已通知」）。
  static const String permissionDeniedDisclosure =
      '系统通知没开，这次没有发出系统通知；上面的内容是在应用里给你看的。';
}
