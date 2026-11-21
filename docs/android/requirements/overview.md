# Android 版产品总览（persona agent 应用）

| 项目 | 内容 |
| --- | --- |
| 文档 | docs/android/requirements/overview.md（产品总览，Android 需求首稿） |
| 版本 / 状态 | 2026-11-21-1 · 首稿，待用户阶段门确认；未确认项集中见 [open-questions.md](open-questions.md) |
| 决定依据 | AD-001~AD-004（[decisions.md](../history/decisions.md)，不可重开）；本文件不含未经用户确认的新决定，提案均标「建议」 |
| 业务规则基线 | 小程序六模块 PRD 与 F-AC（版本见 §4 基线表）；Android 需求只写增量与差异，字段/校验/状态迁移/删除与时间规则**直接引用对应 F-AC 编号，不复制正文** |
| 平台可行性 | 平台不确定项一律标「待架构核验」，汇总见 §6；架构师查证稿落 `docs/android/research/platform-feasibility.md` 后回填核对（落稿前本稿先按待核验处理） |
| 恢复入口 | [../WORKING-CONTEXT.md](../WORKING-CONTEXT.md)（A-C01） |

## 1. 产品定位

把本仓原小程序 CC Helper 改造为 **Android 本机应用**：一个以 **persona agent 对话为主界面**的个人生活助理。用户主要用自然语言对话完成五类日常数据事务——保质期（expiry）、记账（ledger）、待办（todo）、体重（weight）、百宝箱小工具（kit）——传统图形界面为辅、可后置。

沿用小程序阶段的产品底盘，不因换形态重开：

- **单用户、本机数据、零后端**（零注册、零账号、零云同步；沿用项目既有铁律）。
- **AI 能力 = 用户自配密钥、设备直连服务商**（沿用「设备直连识别」模式；Android 版引申为对话 LLM 通道，见 §7 与 [agent-chat.md](agent-chat.md)）。
- **中性呈现、界面不说谎、落盘成功才算成功**：沿用各模块既有纪律（统计不评价消费、体重不给健康结论、写盘失败不得报成功等）。

## 2. 产品形态：对话为主（AD-002）

- **冷启动第一屏 = 对话主界面**（小程序「冷启动固定今日总览」的外壳规则在 Android 版由对话页承接；今日总览的去留见 [aux-ui.md](aux-ui.md) §5）。
- 五模块的全部数据能力以 **agent 工具**形式暴露给对话（首期工具层范围见 [agent-tools.md](agent-tools.md)）；传统表单/列表/图表界面为辅助，首批最小集提案见 [aux-ui.md](aux-ui.md)。
- 上次方案存档（模块为主 + agent 入口）已被 AD-002 推翻；其摸底事实（L1 五件套可复用、存储适配点收敛、MiniMax 支持 OpenAI 兼容 tool_calls、alerts.js 纯函数等）仍然有效，但页面批次不照搬。
- 主动能力（到期通知、今日简报）在对话形态下重新组织，见 [proactive.md](proactive.md)。

## 3. 产品全景

### 3.1 首期（本期需求稿覆盖范围）

| 域 | 内容 | 需求文档 |
| --- | --- | --- |
| 对话主界面 | 消息流、输入发送、回复与结果卡片、会话历史、persona 行为、无 key/断网降级 | [agent-chat.md](agent-chat.md) |
| agent 工具层 | 五模块数据能力全覆盖：expiry / ledger / todo / weight 的查询、新增、修改、删除、统计类工具 + 分类与设置类工具；kit 纳入纯计算类子集（建议，见文档） | [agent-tools.md](agent-tools.md) |
| 主动能力 | expiry 到期提醒接 Android 本地通知（精确触发待架构核验）；今日简报（方案待选） | [proactive.md](proactive.md) |
| 首批辅助界面最小集 | 设置页 + 只读数据中心（提案，待用户阶段门确认） | [aux-ui.md](aux-ui.md) |

### 3.2 后续批次（首期不做，方向性路线图）

- 辅助界面的编辑表单、统计图表页（ledger 月度图表、weight 趋势曲线等可视化）；提醒中心独立页。
- kit 图像工具界面（压缩/拼图/证件照/拼豆等 canvas 管线，见 [agent-tools.md](agent-tools.md) §7）。
- 数据导入/迁移扩展、通知能力扩展（如 todo 到期通知）。
- 逐项排期在原型/选型阶段定，本文只登记方向，不构成承诺。

### 3.3 明确不做（沿用各模块既有排除项，Android 版不借机扩入）

- 账号、云同步、多人/家庭共享、管理后台、后端服务（六模块 PRD 排除项总口径）。
- 消费评价/预算、健康建议/评价性结论（ledger R-5、weight B5.7 纪律）。
- kit 在线解析类/联网数据类/AI 识别类工具、插件市场（kit PRD §2.2 与 D-076 终局不做清单）。
- 小程序专属回访机制（「添加到我的小程序」引导等，见 §5）。
- 新的出网面：不新增 LLM 服务商之外的网络依赖；kit 图像处理若后续批次迁入，沿用「图片全程本地」铁律。

## 4. 与小程序版的关系

**同一业务数据能力，不同交互形态。** 业务字段、校验、状态迁移、删除与时间规则以小程序六模块 F-AC 为唯一权威，Android 需求只写增量与差异；两侧规则若必须分叉（如「AI 对话统计」排除项在对话形态下的重述），在对应需求文档中逐条标注并进入 [open-questions.md](open-questions.md)。

### 4.1 业务规则基线（引用不重写）

| 模块 | 业务内容 | 权威文档 | 版本 |
| --- | --- | --- | --- |
| project | 外壳、今日总览聚合口径（F9.3 简报数据沿用）、统一设置中心 | [project prd](../../requirements/project/prd.md) + F-01 | 2026-11-16-4 |
| expiry | 物品/分类/到期计算/状态判定/提醒档位/数据迁移 | [expiry prd](../../requirements/expiry/prd.md) + F-01~F-07 | 2026-11-16-4 |
| ledger | 账目/固定16类/金额分/日期规则/统计 | [ledger prd](../../requirements/ledger/prd.md) + F-01~F-06 | 2026-11-16-4 |
| todo | 待办/分组/完成撤销/重复/存储导出 | [todo prd](../../requirements/todo/prd.md) + F-01~F-08 | 2026-11-06-3 |
| weight | 体重记录/单位换算/统计口径/目标 | [weight prd](../../requirements/weight/prd.md) + F-01~F-07 | 2026-11-16-4 |
| kit | 小工具目录/图片内核/计算工具族 | [kit prd](../../requirements/kit/prd.md) + F-01~F-11 | 台账登记 2026-11-06-3（kit prd.md 文内标 2026-11-03-7 · v0.11，版本登记不一致已报主理人核对，业务内容以 prd 当前文为准） |

版本登记总口径以 [docs/README.md](../../README.md) 为准。

### 4.2 数据关系

- Android 版与小程序版**各自本机库，不互通、不同步**（零后端铁律的直接结果）。
- 跨版本搬数据的唯一候选路径是「小程序导出的 JSON 备份 → Android 导入」，属新功能且涉及两套存储信封对齐，列为未决项 OQ-06（[open-questions.md](open-questions.md)），首期不做。

## 5. 小程序专属功能在 Android 的去留（逐项）

| 小程序机制 | Android 去留 | 替代方式 / 说明 |
| --- | --- | --- |
| 订阅消息推送 | 不适用（v1.0/v1.1 已放弃，§16.2 #24/D-172） | Android 到期提醒改走**本地通知**（[proactive.md](proactive.md)），仍无服务端推送；精确触发待架构核验 |
| request 合法域名白名单 | 不适用 | Android 无平台级域名白名单；HTTPS 直连 LLM/识别服务可行性（网络安全配置、证书校验）待架构核验 |
| 隐私接口申报（wx.requirePrivacyAuthorize / agreePrivacyAuthorization，挂在导出按钮上） | 不适用 | 由 Android 应用级隐私说明/首次使用提示承接；对话出网口径见 [agent-chat.md](agent-chat.md) §6；具体合规形式待架构核验 |
| 微信分享（wx.shareFileMessage 文件分享、转发） | 不适用 | 备份导出改用 Android 系统分享/文件保存；能力与限制待架构核验 |
| 剪贴板导出（wx.setClipboardData） | 保留等价能力 | Android 剪贴板可用；备份导出首选路径见 [aux-ui.md](aux-ui.md) 设置页 |
| 「添加到我的小程序」回访引导 | 不做 | Android 无对应机制；回访杠杆由本地通知（到期提醒/简报）承接 |
| we 分析（微信基础使用数据） | 不适用 | 埋点体系在 Android 的去留为 OQ-12；倾向首期不建远程上报，沿用「不采集内容」白名单纪律 |
| wx.setStorage / localStorage | 替换 | Android 本地存储（方案待选型）；存储信封与 schema 迁移口径引用 expiry F-07，不新造第二套字段名 |
| wx.chooseMedia 选图（识图记账/OCR/kit） | 首期不启用图片入口（OQ-09） | 若后续批次启用，改用系统相册选择器 + Android 权限模型 |
| wx.saveImageToPhotosAlbum（kit 导出） | 首期不涉及（kit 图像工具不在首期） | 后续批次迁入时改用 Android 相册写入权限（运行时权限，拒绝时结果仍可见，沿用 kit PRD §3 口径） |
| 小程序自检闸门（selfcheck/minicheck） | 不沿用 | 权威留在原小程序仓流程；Android 版验收走本目录 AC + 后续测试计划 |

## 6. 平台不确定项汇总（待架构核验）

以下事项**不沿用小程序结论**，统一待架构师查证稿（`docs/android/research/platform-feasibility.md`）核对；需求侧行为已按「能力可用」书写，若查证结论限制能力，回填本表与对应 AC：

1. 本地通知**精确到点触发**（后台限制/系统省电/厂商杀后台对定时提醒的影响；不精确时的降级口径见 proactive §1.4）。
2. HTTPS 直连 LLM/识别服务的网络栈约束（明文策略不豁免、超时与重试边界）。
3. LLM key 的**安全存储**（Android 密钥库方案；密钥不进导出/日志/埋点的纪律不变，落点待核）。
4. 麦克风权限模型（若首期纳入语音输入，OQ-04）。
5. 剪贴板/系统分享/文件保存路径的能力与限制（备份导出）。
6. 通知动作按钮、通知点击深链到对话上下文的能力边界。

编号 AF-1~AF-6 与 [open-questions.md](open-questions.md) §3 对齐（另含 AF-7 会话历史本地存储规模）。

## 7. 共性产品原则（全需求域适用）

| 编号 | 原则 | 来源 |
| --- | --- | --- |
| OV-1 | 业务数据只存本机，不自动上传、不云同步；唯一功能出网=用户主动发起的 LLM/识别请求（用户自配 key），对话上下文出网口径见 agent-chat §6 | 零后端铁律 + 设备直连识别模式的 Android 引申 |
| OV-2 | 写入以落盘成功为成功；失败不改可见数据、不假报成功、不清用户输入 | 六模块公共纪律 |
| OV-3 | 界面/对话不说谎：无数据不伪装有、压不到目标如实说、降级如实标识 | 项目既有纪律（kit KIT-B10/B11 等） |
| OV-4 | 中性呈现：不评价消费、不给健康结论、不催办 | ledger R-5、weight B5.7、todo F-04 口径 |
| OV-5 | 不猜值：agent 抽不准/缺字段时追问或留空确认，不填「看起来合理的错值」；相对日期一律客户端按设备本地日解析 | 语音语义抽取三底线（GLOSSARY） |
| OV-6 | 不可逆操作（删除/清空）必须显式确认，确认文案写清范围 | ledger B5.4、weight B3.5、expiry F-07 清空口径 |
| OV-7 | 密钥不进导出、埋点、日志；界面只显示掩码，可一键清除 | 设备直连识别 DoD 98 口径 |

## 8. 文档地图

| 文件 | 内容 |
| --- | --- |
| [agent-chat.md](agent-chat.md) | 对话主界面需求域（CHAT-AC） |
| [agent-tools.md](agent-tools.md) | 工具层需求域（TOOL-AC） |
| [proactive.md](proactive.md) | 主动能力需求域（PRO-AC） |
| [aux-ui.md](aux-ui.md) | 首批辅助界面最小集提案（AUX-AC） |
| [open-questions.md](open-questions.md) | 未决项集中清单（OQ）与待架构核验回填表 |

## 9. 当前确认状态与阶段门

- 已确认：AD-001（流程与周期）、AD-002（对话为主形态）、AD-003（首期分层推进）、AD-004（选型第三阶段拍板）。
- 本稿全部具体方案（persona 候选、首批界面集、简报方案、工具直接落库口径、kit 纳入清单等）均为**需求稿建议**，未获用户确认；需用户拍板项按优先级集中于 [open-questions.md](open-questions.md)，其中 OQ-01/02/03/07 为阶段门前置项。
