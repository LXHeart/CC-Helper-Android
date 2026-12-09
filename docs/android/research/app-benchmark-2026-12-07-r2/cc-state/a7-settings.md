# CC 现状底稿：设置页

核对日期：2026-12-07。依据当前工作区代码（含接续前已有未提交内容）与现行决定；仅为静态能力核验，不构成构建、真机或独立验收通过。竞品事实的证据校正见第二轮 App 报告，本表只裁定 CC 现状。

## 一、结论先行

- 设置已有九组分层、独立显示组、行为说明和真实权限/AI 状态；BJ-06 的“未配置不显性”和 BJ-14 的分层缺口均不成立。
- 已有 JSON 导出，包含六类数据、个人记忆与偏好，不含密钥/对话历史；没有用户可见 CSV 导出和恢复入口。
- 小组件画廊和个人记忆已有入口；自动抓取账单、无障碍自动记账不是现有范围。

## 二、能力清单

| 能力 | 入口与路径 | 实现位置 | 备注 |
| --- | --- | --- | --- |
| 九组信息架构 | /settings | `cc_helper_app/lib/settings/settings_page.dart:172` | 智能助手、通知、瘦了么、保质期、小组件、显示、语言、数据、隐私与关于。 |
| 权限与行为说明 | 通知组 | `cc_helper_app/lib/settings/settings_page.dart:294` | 提醒、免打扰、简报都有说明；系统通知/准时提醒能表达未知状态。 |
| AI 连接与能力状态 | AI 服务二级页 | `cc_helper_app/lib/settings/ai_service_page.dart:103` | 服务/模型/状态/最近检查，并披露附件读取与模型理解的区别。 |
| 三档主题 | 显示组 | `cc_helper_app/lib/settings/settings_page.dart:785` | 跟随系统、浅色、深色；不是多套品牌皮肤。 |
| JSON 备份导出 | 数据组 | `cc_helper_app/lib/settings/settings_page.dart:930` | 明确六类数据、个人记忆与偏好；不含密钥和对话历史。 |
| 分通道隐私披露 | 隐私与关于组 | `cc_helper_app/lib/settings/settings_page.dart:1463` | 分别说明聊天附件、语音、笔记及小组件/通知可见性。 |

## 三、约束

- OV-7 密钥不进导出与日志；OV-1 业务仅本机，无自动上传；docs/android/requirements/overview.md:119 与 :125。
- AD-044 已把清空对话入口迁到设置数据组；不能采信代码中仍写“主控默认待裁决”的旧注释。docs/android/history/decisions.md:50；当前行见 cc_helper_app/lib/settings/settings_page.dart:998。
- AD-046 增补桌面小组件第九组；docs/android/history/decisions.md:52。
- 导出不等于已实现恢复；BackupExporter 和 DataOps 当前提供导出/清空操作。cc_helper_app/lib/storage/backup.dart:10；cc_helper_app/lib/settings/data_ops.dart:92。

## 四、可复用的现成件

- SettingsGroup/SettingsRow：cc_helper_app/lib/settings/settings_widgets.dart:1；现成 description 属性承载行为解释。
- 权限三态展示：cc_helper_app/lib/settings/settings_page.dart:398；AI 能力状态：cc_helper_app/lib/settings/ai_service_page.dart:210。
- 备份导出编排：cc_helper_app/lib/settings/data_ops.dart:92；三通道导出：cc_helper_app/lib/storage/backup.dart:18。

## 五、上一轮借鉴项复核

上一轮编号以 `docs/android/research/app-benchmark-2026-12-07/borrowable.md` 为主；不采用 widgets.md 的同号异义。分类中的“有误”指当前仍不能成立的现状描述；未查明历史写作时点的能力不强行标成“后来才有”。

| 借鉴项 | CC 现状 | 上一轮说法 | 依据 | 现状说明 |
| --- | --- | --- | --- | --- |
| BJ-06 自动记账通道状态显性化 | 部分已有 | 有误 | `cc_helper_app/lib/settings/ai_service_page.dart:103`；`cc_helper_app/lib/chat/widgets/degradation_banner.dart:7` | AI 状态、无 key 与规则降级横幅已显性；无障碍/自动截图采账没有且不可从“状态优化”顺带扩入。 |
| BJ-14 设置分层 | 已有 | 准确 | `cc_helper_app/lib/settings/settings_page.dart:172`；`cc_helper_app/lib/settings/settings_page.dart:785` | 九组已分层，外观独立；建议可参考但无需重做成竞品的三段。 |
| BJ-20 设置行为说明 | 已有 | 有误 | `cc_helper_app/lib/settings/settings_page.dart:294`；`cc_helper_app/lib/settings/settings_page.dart:1463` | 现已有通知/免打扰/隐私逐条说明；上一轮举的“语音阈值”并非这里的用户设置。应只补核具体不清楚的行。 |
| BJ-22 JSON 备份与 CSV 分档 | 部分已有 | 准确 | `cc_helper_app/lib/settings/settings_page.dart:930`；`cc_helper_app/lib/storage/backup.dart:10` | JSON 导出存在，CSV 没有；页面当前也没有恢复入口，不能将“完整备份可重新导入”照搬为已验证 CC 能力。 |

## 六、未解决的问题

- CSV 先选范围、日期时区、整数分精度、分隔/换行、公式字符转义和不可回导说明；无需全域一次铺开。
- 入口页“备份与导出/恢复”文案与设置页实际只提供导出存在能力表达落差，应另列修正文案候选，见 cc_helper_app/lib/hub/hub_page.dart:370。
- 本轮未运行导出、清空、密钥检查或系统权限变更。
