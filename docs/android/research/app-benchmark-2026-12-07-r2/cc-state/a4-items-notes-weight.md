# CC 现状底稿：物品、笔记与体重

核对日期：2026-12-07。依据当前工作区代码（含接续前已有未提交内容）与现行决定；仅为静态能力核验，不构成构建、真机或独立验收通过。竞品事实的证据校正见第二轮 App 报告，本表只裁定 CC 现状。

## 一、结论先行

- 物品效期、纯文本笔记、体重记录均已有本地管理和对话工具；本轮只补读现状，不扩数据域。
- 物品已有剩余/过期天数，纪念日正向计数是新对象语义，不能拿过期天数直接冒充。
- 笔记是纯文本单列表，未实现清单勾选或富文本；体重已有确定性统计，但禁止健康评价。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 效期与剩余天数 | expiry.add/query/update | `cc_helper_app/lib/agent/tools/expiry_tools.dart:142` | 生产/开封/直接到期日由既有有效到期日规则计算；过期允许如实展示。 |
| 效期状态查询 | 对话与数据中心物品 | `cc_helper_app/lib/agent/tools/expiry_tools.dart:479` | 已过期、即将到期、时间充足；今日聚合排除已处理物品。 |
| 纯文本笔记 | notes.add/update/query | `cc_helper_app/lib/agent/tools/notes_tools.dart:279` | 正文必填，标题可派生；修改为整篇替换，不是富文本编辑器。 |
| 按笔记回答出网边界 | 明确请求后的说明与检索 | `cc_helper_app/lib/agent/notes_egress.dart:24` | 说明身份包括服务商、端点和模型，密钥不入指纹；不是自动上传全部笔记。 |
| 体重统计 | weight.stats | `cc_helper_app/lib/agent/tools/weight_tools.dart:725` | 较上次、最近7条均值、区间变化、次数；有身高才给中性 BMI。 |
| 体重目标与显示单位 | weight.settings 和设置页 | `cc_helper_app/lib/agent/tools/weight_tools.dart:860` | 目标、目标日期、身高、单位已有；不等于健康建议。 |

## 三、约束

- AD-020 笔记为单一纯文本列表；docs/android/history/decisions.md:26。
- OV-4 禁止健康结论/消费评价，OV-6 不可逆操作显式确认；docs/android/requirements/overview.md:122。
- 纪念日不在 DataCenterModule 六域中；cc_helper_app/lib/data_center/data_center_models.dart:20。若新增需先定义对象、事件日期、年度重复、备份/清空/通知边界。
- 笔记默认本地，明确要求按笔记回答才按命中发送；docs/android/history/decisions.md:30（AD-024）。

## 四、可复用的现成件

- 物品剩余天数共用有效到期函数：cc_helper_app/lib/agent/tools/expiry_tools.dart:142；今天聚合：cc_helper_app/lib/today/today_items.dart:59。
- 体重统计确定性实现：cc_helper_app/lib/agent/tools/weight_tools.dart:725。
- 同端点笔记出网说明存储接口：cc_helper_app/lib/agent/notes_egress.dart:76。

## 五、上一轮借鉴项复核

上一轮编号以 `docs/android/research/app-benchmark-2026-12-07/borrowable.md` 为主；不采用 widgets.md 的同号异义。分类中的“有误”指当前仍不能成立的现状描述；未查明历史写作时点的能力不强行标成“后来才有”。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-27 纪念日独立正向计数 | 部分已有 | 准确 | `cc_helper_app/lib/agent/tools/expiry_tools.dart:142`；`cc_helper_app/lib/data_center/data_center_models.dart:20` | 有效期剩余/过期天数已有；纪念日独立类型、起始日正向计数和常驻组件没有，不应把它标为只加一条文案。 |

## 六、未解决的问题

- 纪念日需求优先证明高频价值；先判断是否需独立域，勿把生活事件强塞进保质期。
- 笔记清单/标签/富文本为范围变更；体重目标不得衍生成健康处方。
- 本轮不验证附件、笔记真实出网、通知或数据迁移。
