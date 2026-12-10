// ============================================================================
// agent/commands/ —— 八域统一权威写入口（批 9 · 工程设计 §2.4；P1-1 补日程，P1-4 再加睡眠）
// ----------------------------------------------------------------------------
// 【定位（§2.4 / 需求稿 §9.3「同源落库」）】
//   · 对话工具（ToolExecutor）与数据中心表单**只调命令层**；
//   · 校验只在命令层一份（各模块 F-AC + 新域规则）→ 两入口**同因失败**
//     （AUX-AC-31：同一非法输入，两个入口给同一原因码）；
//   · 全部写经既有 `SerialWriteQueue` 串行提交（本文件不另建队列）；
//   · 写失败不假报、不清输入（OV-2）：失败原因码稳定、可读、可复述。
//
// 【冻结纪律】
//   · 本目录签名批 9 S1 冻结：S2（工具层）/ S3（数据中心）按此消费，
//     不另开第二条落库路径；
//   · 写成功后的「提醒重排钩子 / widget 投影刷新请求」归 S4 / S6 接线
//     （§2.4 触发次序：变更信号（Store 已发）→ 重排钩子 → 投影刷新；
//     本层只保证变更信号，不在此预埋第二套通知面）。
// ============================================================================

/// 一次权威写入的**结构化结果**（两入口共用的同因失败载体，AUX-AC-31）。
///
/// ⚠️ `reason` 是**稳定原因码**（蛇形短码，不带标点 / 不带中文）——
///   用户可读文案由各入口（卡片 / 表单）按同一码表渲染。
class CommandOutcome {
  /// 构造命令结果（成功用 [CommandOutcome.okOf]）。
  const CommandOutcome._({required this.ok, required this.reason, this.data});

  /// 成功结果（附领域负载）。
  factory CommandOutcome.okOf([Object? data]) =>
      CommandOutcome._(ok: true, reason: '', data: data);

  /// 失败结果（`reason` 必须是**稳定原因码**，不许空串）。
  factory CommandOutcome.failOf(String reason) =>
      CommandOutcome._(ok: false, reason: reason);

  /// 是否成功落库。
  final bool ok;

  /// 原因码（成功 = 空串）。
  final String reason;

  /// 领域负载（成功时：新建 / 更新后的条目或统计；失败时为 null）。
  final Object? data;

  /// 通用原因码：对象不存在（id 不认识）。
  static const String reasonNotFound = 'not_found';

  /// 通用原因码：读盘失败（**不写**，避免把余量覆盖掉）。
  static const String reasonReadFailed = 'read_failed';

  /// 通用原因码：写盘失败（如实失败，不假报成功，OV-2）。
  static const String reasonSaveFailed = 'save_failed';

  /// 通用原因码：参数形状不合法（类型 / 缺失）。
  static const String reasonInvalidInput = 'invalid_input';
}
