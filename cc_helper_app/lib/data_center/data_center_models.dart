// ============================================================================
// data_center/ · 数据中心的**展示模型**（**纯数据**，不含控件与副作用）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/batch9-draft/01-analyst-requirements.md §9
//         （七类本地管理；AD-019 修订旧「只读数据中心」，P1-4 再加睡眠）
//       + docs/design/design-spec.md §4（首页六入口 / 列表页统一模式 /
//         详情页统一模式 / 表单共同契约）
//
// 【纪律（批 9 · S3 可写化）】
//   · **八域按模块适用操作本地管理**（AUX-AC-20 六入口；AUX-AC-24 离线可用；P1-1 补日程后为七入口，P1-4 再加睡眠后为八入口）；
//     旧 AUX-AC-09「页内无编辑按钮（只读）」已被 AD-019 修订，不再成立；
//   · **删除 / 清空走强确认，文案写明对象**（§2.5：不泛「确定」）；
//   · **失败不伪装空库**（AUX-AC-10 / NOTE-AC-05 / HABIT-AC-06）：
//     读取失败态与空态**分开表达**；
//   · **加载态 ≠ 空态**（ux-spec 铁律 1）。
// ============================================================================

/// 数据中心的六个模块（**首页六入口**；AD-019 扩自旧四入口）。
enum DataCenterModule {
  /// 物品（保质期）。
  expiry('物品', '保质期与到期', 'accent-1'),

  /// 账目（记账）。
  ///
  /// 用户可见名统一为「记账」（主理人裁定 · 批 9 S3：用户可见文案收敛，
  /// 内部标识符不动）；身份色沿既有 accent-4（§1.4，不在批 9 换装范围）。
  ledger('记账', '收支明细', 'accent-4'),

  /// 待办。
  todo('待办', '要做的事', 'accent-5'),

  /// 体重。
  weight('体重', '体重记录', 'accent-3'),

  /// 笔记（批 9 新域；单一纯文本列表，AD-020 / U3）。
  ///
  /// 批 9 S8a：Q7 专属令牌已合入（design-spec §1.5 · 2026-11-26-b9-3），
  ///   S2/S3 的「临时复用 accent-2」占位就此回收 → accent-6（莓红）。
  notes('笔记', '单一纯文本列表', 'accent-6'),

  /// 习惯（批 9 新域；每日打卡 + 只读历史，AD-020 / U4）。
  ///
  /// 批 9 S8a：同上 → accent-7（苔绿）。
  habits('习惯', '今日打卡 · 只读历史', 'accent-7'),

  /// 日程（P1-1 新域；事件 / 时间块，手动录入 + 对话创建）。
  ///
  /// ⚠️ 身份色暂复用 accent-3（令牌总数钉死 51 项，accent-2 已删）；
  ///   专属令牌需设计席另行裁决（见 result_card 的同款注释）。
  schedule('日程', '时间安排', 'accent-3'),

  /// 睡眠（P1-4 健康三件套；手动记录起止 + 时长统计）。
  ///
  /// 身份色复用体重同系 accent-3（健康三件套同色；**不新增令牌**，
  ///   新增令牌需走设计席流程）。
  sleep('睡眠', '睡眠记录', 'accent-3');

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

  /// 方向 C 线性图标键（只改变图形，模块身份、路由与身份色不变）。
  String get iconKey => switch (this) {
    DataCenterModule.expiry => 'box',
    DataCenterModule.ledger => 'yen',
    DataCenterModule.todo => 'todo',
    DataCenterModule.weight => 'scale',
    DataCenterModule.notes => 'note',
    DataCenterModule.habits => 'flame',
    DataCenterModule.schedule => 'calendar',
    DataCenterModule.sleep => 'moon',
  };

  /// 详情页标题（「物品详情 / 账目详情 / 待办详情 / 记录详情 / 笔记详情 /
  /// 习惯详情 / 日程详情 / 睡眠详情」）。
  String get detailTitle => switch (this) {
    DataCenterModule.expiry => '物品详情',
    DataCenterModule.ledger => '记账详情',
    DataCenterModule.todo => '待办详情',
    DataCenterModule.weight => '记录详情',
    DataCenterModule.notes => '笔记详情',
    DataCenterModule.habits => '习惯详情',
    DataCenterModule.schedule => '日程详情',
    DataCenterModule.sleep => '睡眠详情',
  };

  /// 列表页标题。
  String get listTitle => title;

  /// 「到对话中修改这条」的引导语模板（**只填输入框，不自动发送**）。
  String guideDraft(String name) => '把「$name」这条$title记录改一下：';
}

/// 行内状态胶囊的色系（底色胶囊 `.pill`；**必带文字**，不只靠颜色，V9）。
enum DataCenterPillKind {
  /// 成功（`ok-bg` / `ok`）。
  ok,

  /// 警告（`warn-bg` / `warn`）。
  warn,

  /// 危险（`danger-bg` / `danger`）。
  danger,

  /// 中性（`block2` / `text-2`）。
  neutral,

  /// 品牌染底（`blue-bg` / `blue-d`）。
  blue,
}

/// 行内状态胶囊（**纯数据**；渲染在 `data_center_widgets.dart`）。
class DataCenterPillData {
  /// 构造胶囊。
  const DataCenterPillData(
    this.label, {
    this.kind = DataCenterPillKind.neutral,
  });

  /// 胶囊文字。
  final String label;

  /// 色系。
  final DataCenterPillKind kind;
}

/// 列表行（**七模块统一形态**；design-spec §4.2 + 方向 C dc-list 镜头）。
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
    this.pill,
    this.checkDone,
  });

  /// 业务 id（进详情页用）。
  final String id;

  /// 主字段（17dp `--text`）。
  final String title;

  /// 次字段（14dp `--sub`）。
  final String subtitle;

  /// 分类标签（`.tag` 小标签；可空）。
  final String? tag;

  /// 右侧数值（17/600 `--text-2`；可空）。
  final String? value;

  /// 右侧数值是否走危险色（状态色已由 [pill] 承载，仅留作语义标记）。
  final bool danger;

  /// 分组标题（体重按日期倒序分组；可空）。
  final String? groupLabel;

  /// 行内状态胶囊（标题旁底色胶囊；可空）。
  final DataCenterPillData? pill;

  /// 待办行首勾选圈状态（null = 不显示勾选圈；true 已完成 / false 待完成）。
  final bool? checkDone;
}

/// 详情字段行（label 13dp `--text-sub` / value 15dp `--text`）。
class DataCenterField {
  /// 构造字段行。
  const DataCenterField({
    required this.label,
    required this.value,
    this.numeric = false,
  });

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
    this.headlineNote,
    this.pillKind,
  });

  /// 所属模块。
  final DataCenterModule module;

  /// 标题（物品名 / 账目摘要 / 待办标题）。
  final String title;

  /// 字段列表（**完整字段可见**）。
  final List<DataCenterField> fields;

  /// 状态胶囊文字（可空）。
  final String? statusLabel;

  /// 状态是否走危险色（胶囊色系未显式给 [pillKind] 时据此推导）。
  final bool danger;

  /// 「到对话中修改这条」的引导语（**填进输入框，不自动发送**）。
  final String? guideDraft;

  /// 标题副行的说明文字（到期日 / 日期 / 连续天数等；可空）。
  final String? headlineNote;

  /// 状态胶囊色系（null = 按 [danger] 推导 danger / neutral）。
  final DataCenterPillKind? pillKind;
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
