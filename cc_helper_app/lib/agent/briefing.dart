// ============================================================================
// agent/briefing.dart —— 今日简报（本地聚合）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §4 批 6（今日简报 = 本地聚合，
//       F9.3 口径移植至 briefing.dart）+ 固定模板引导句 + 每自然日频控 + 设置开关。
//
// 【纪律】
//   · 简报内容**完全本地聚合**，不调 LLM；
//   · **每自然日**频控（本地日，非滚动 24h）；
//   · 固定模板引导句（不随日期变化，避免模型化措辞）。
//
// ⚠️ 批 0 只落**签名级 stub**（批 6 实现）。
// ============================================================================

/// 简报条目。
class BriefingItem {
  /// 构造简报条目。
  const BriefingItem({required this.title, required this.detail, required this.route});

  /// 条目标题。
  final String title;

  /// 条目详情。
  final String detail;

  /// 点击落点路由（对话页内的定位标识）。
  final String route;
}

/// 今日简报。
class Briefing {
  /// 构造今日简报。
  const Briefing({required this.dateKey, required this.items, required this.guidance});

  /// 自然日（`YYYY-MM-DD`，频控键）。
  final String dateKey;

  /// 简报条目。
  final List<BriefingItem> items;

  /// 固定模板引导句。
  final String guidance;
}

/// 简报生成器（本地聚合）。
abstract class BriefingBuilder {
  /// 聚合今日简报。
  Future<Briefing> build();

  /// 该自然日是否已发过简报（频控判定）。
  Future<bool> alreadySent(String dateKey);
}
