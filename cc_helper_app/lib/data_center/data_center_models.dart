// ============================================================================
// data_center/ · 只读数据中心的**展示模型**（**纯数据**，不含控件与副作用）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §3（只读数据中心）
//       + docs/design/design-spec.md §4（首页四入口 / 列表页统一模式 /
//         详情页统一模式）
//
// 【纪律】
//   · **只读**：详情页**无任何编辑 / 删除 / 新增按钮**（AUX-AC-09）；
//     唯一的动作是页脚固定条「到对话中修改这条」（**只填输入框，不自动发送**）；
//   · **失败不伪装空库**（AUX-AC-10）：读取失败态与空态**分开表达**；
//   · **加载态 ≠ 空态**（ux-spec 铁律 1）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

/// 数据中心的四个模块（**首页四入口**；AD-012 ⑤）。
enum DataCenterModule {
  /// 物品（保质期）。
  expiry('物品', '保质期与到期', 'accent-1'),

  /// 账目（记账）。
  ledger('账目', '收支明细', 'accent-4'),

  /// 待办。
  todo('待办', '要做的事', 'accent-5'),

  /// 体重。
  weight('体重', '体重记录', 'accent-3');

  const DataCenterModule(this.title, this.subtitle, this.accentToken);

  /// 模块名（16dp/700 `--text`）。
  final String title;

  /// 短说明（12dp `--text-sub`）。
  final String subtitle;

  /// 身份色令牌名（**身份色只作图标位底色 / 描边，文字永不用身份色**，J1/J2）。
  final String accentToken;

  /// 身份色底令牌名（`--accent-bg-N`）。
  String get accentBgToken =>
      'accent-bg-${accentToken.substring(accentToken.length - 1)}';

  /// 模块图标（40dp 图标位）。
  IconData get icon => switch (this) {
        DataCenterModule.expiry => Icons.inventory_2_outlined,
        DataCenterModule.ledger => Icons.account_balance_wallet_outlined,
        DataCenterModule.todo => Icons.checklist_outlined,
        DataCenterModule.weight => Icons.monitor_weight_outlined,
      };

  /// 详情页标题（「物品详情 / 账目详情 / 待办详情 / 记录详情」）。
  String get detailTitle => switch (this) {
        DataCenterModule.expiry => '物品详情',
        DataCenterModule.ledger => '账目详情',
        DataCenterModule.todo => '待办详情',
        DataCenterModule.weight => '记录详情',
      };

  /// 列表页标题。
  String get listTitle => title;

  /// 「到对话中修改这条」的引导语模板（**只填输入框，不自动发送**）。
  String guideDraft(String name) => '把「$name」这条$title记录改一下：';
}

/// 列表行（**四模块统一形态**；design-spec §4.2）。
class DataCenterRow {
  /// 构造列表行。
  const DataCenterRow({
    required this.id,
    required this.title,
    required this.subtitle,
    this.tag,
    this.value,
    this.danger = false,
    this.groupLabel,
  });

  /// 业务 id（进详情页用）。
  final String id;

  /// 主字段（15dp `--text`）。
  final String title;

  /// 次字段（13dp `--text-sub`）。
  final String subtitle;

  /// 分类标签（`.tag` 小标签；可空）。
  final String? tag;

  /// 右侧数值 / 状态（**必带文字**，不只靠颜色；V9）。
  final String? value;

  /// 右侧数值是否走危险色。
  final bool danger;

  /// 分组标题（体重按日期倒序分组；可空）。
  final String? groupLabel;
}

/// 详情字段行（label 13dp `--text-sub` / value 15dp `--text`）。
class DataCenterField {
  /// 构造字段行。
  const DataCenterField({required this.label, required this.value, this.numeric = false});

  /// 字段名。
  final String label;

  /// 字段值（**完整可见，不截断**；AUX-AC-09）。
  final String value;

  /// 是否是数字（数字用 tabular 排版）。
  final bool numeric;
}

/// 详情（**只读展示**）。
class DataCenterDetail {
  /// 构造详情。
  const DataCenterDetail({
    required this.module,
    required this.title,
    required this.fields,
    this.statusLabel,
    this.danger = false,
    this.guideDraft,
  });

  /// 所属模块。
  final DataCenterModule module;

  /// 标题（物品名 / 账目摘要 / 待办标题）。
  final String title;

  /// 字段列表（**完整字段可见**）。
  final List<DataCenterField> fields;

  /// 状态胶囊文字（可空）。
  final String? statusLabel;

  /// 状态是否走危险色。
  final bool danger;

  /// 「到对话中修改这条」的引导语（**填进输入框，不自动发送**）。
  final String? guideDraft;
}

/// 读取状态（**三态分开表达**；空 ≠ 载 ≠ 败）。
enum DataCenterLoadState {
  /// 读取中（**不是空态**）。
  loading,

  /// 读到了（可能为空库）。
  data,

  /// 读不出来（**不伪装空库**；AUX-AC-10）。
  failed,
}

/// 读取结果（**数据 / 失败**；空库是「数据」的一种，不是失败）。
///
/// ⚠️ **为什么不让 provider 抛异常**：Riverpod 3 的容器**默认会重试**失败的
///   provider（最多 10 次、指数退避）→ 抛异常会让界面长时间停在「加载中」，
///   失败态迟迟不出现（AUX-AC-10 要求「读取失败」如实显示）。
///   → 读不出来时**返回失败结果**，由界面显式表达失败态。
class DataCenterRead<T> {
  /// 构造成功结果。
  const DataCenterRead.data(this.value) : error = null;

  /// 构造失败结果。
  const DataCenterRead.failed(this.error) : value = null;

  /// 数据（失败时为 null）。
  final T? value;

  /// 失败原因（**可读中文**，不回显内部报文）。
  final String? error;

  /// 是否失败。
  bool get failed => error != null;
}
