# 四款App第二轮调研：交付索引

承接被中断的ZCode研究，完成四款App的功能/UI分析、十区CC现状、61项候选与方案以及分批路线图。已在连接的手机补查14个页面。先读 [优化路线图](OPTIMIZATION-ROADMAP.md)，再按编号查看方案和原始证据。本轮不实施产品代码。

## 文档索引

| 文件 | 内容 | 什么时候看 |
| --- | --- | --- |
| [OPTIMIZATION-ROADMAP.md](OPTIMIZATION-ROADMAP.md) | 61项取舍、前置与分批建议 | 首先阅读 |
| [registry.md](registry.md) | 候选与88个App/UI来源＋1个CC发现映射 | 追溯某个建议 |
| [corrections.md](corrections.md) | 16类证据纠正及41个BJ状态 | 核对旧结论 |
| [CONTINUATION.md](CONTINUATION.md) | 旧任务恢复、并发与设备授权边界 | 了解接续过程 |
| [widgets/matrix.md](widgets/matrix.md) | 61个provider静态逐项矩阵 | 比较桌面形态 |
| [ui-patterns.md](ui-patterns.md) | 16种UI模式与反例 | 选择适合CC的交互 |
| [apps/qianji.md](apps/qianji.md) | 钱迹记账功能、设置、全部provider及手机补查 | 查竞品能力 |
| [apps/qianji-ui.md](apps/qianji-ui.md) | 钱迹记账布局/字阶/取色/10个候选 | 查界面证据 |
| [apps/wooden-letter.md](apps/wooden-letter.md) | 一个木函功能、设置、全部provider及手机补查 | 查竞品能力 |
| [apps/wooden-letter-ui.md](apps/wooden-letter-ui.md) | 一个木函布局/字阶/取色/10个候选 | 查界面证据 |
| [apps/habit.md](apps/habit.md) | 习惯（Loop）功能、设置、全部provider及手机补查 | 查竞品能力 |
| [apps/habit-ui.md](apps/habit-ui.md) | 习惯（Loop）布局/字阶/取色/10个候选 | 查界面证据 |
| [apps/ticktick.md](apps/ticktick.md) | 滴答清单功能、设置、全部provider及手机补查 | 查竞品能力 |
| [apps/ticktick-ui.md](apps/ticktick-ui.md) | 滴答清单布局/字阶/取色/10个候选 | 查界面证据 |
| [cc-state/a1-habit.md](cc-state/a1-habit.md) | 习惯现状、代码行和边界 | 确认是否已有 |
| [proposals/a1-habit.md](proposals/a1-habit.md) | 习惯逐项八字段方案 | 准备选定批次 |
| [cc-state/a2-ledger.md](cc-state/a2-ledger.md) | 记账现状、代码行和边界 | 确认是否已有 |
| [proposals/a2-ledger.md](proposals/a2-ledger.md) | 记账逐项八字段方案 | 准备选定批次 |
| [cc-state/a3-todo.md](cc-state/a3-todo.md) | 待办与提醒现状、代码行和边界 | 确认是否已有 |
| [proposals/a3-todo.md](proposals/a3-todo.md) | 待办与提醒逐项八字段方案 | 准备选定批次 |
| [cc-state/a4-items-notes-weight.md](cc-state/a4-items-notes-weight.md) | 物品、笔记与体重现状、代码行和边界 | 确认是否已有 |
| [proposals/a4-items-notes-weight.md](proposals/a4-items-notes-weight.md) | 物品、笔记与体重逐项八字段方案 | 准备选定批次 |
| [cc-state/a5-today-hub.md](cc-state/a5-today-hub.md) | 今天页与入口页现状、代码行和边界 | 确认是否已有 |
| [proposals/a5-today-hub.md](proposals/a5-today-hub.md) | 今天页与入口页逐项八字段方案 | 准备选定批次 |
| [cc-state/a6-chat.md](cc-state/a6-chat.md) | 对话页现状、代码行和边界 | 确认是否已有 |
| [proposals/a6-chat.md](proposals/a6-chat.md) | 对话页逐项八字段方案 | 准备选定批次 |
| [cc-state/a7-settings.md](cc-state/a7-settings.md) | 设置页现状、代码行和边界 | 确认是否已有 |
| [proposals/a7-settings.md](proposals/a7-settings.md) | 设置页逐项八字段方案 | 准备选定批次 |
| [cc-state/a8-widgets.md](cc-state/a8-widgets.md) | 桌面小组件现状、代码行和边界 | 确认是否已有 |
| [proposals/a8-widgets.md](proposals/a8-widgets.md) | 桌面小组件逐项八字段方案 | 准备选定批次 |
| [cc-state/a9-data-center.md](cc-state/a9-data-center.md) | 数据中心现状、代码行和边界 | 确认是否已有 |
| [proposals/a9-data-center.md](proposals/a9-data-center.md) | 数据中心逐项八字段方案 | 准备选定批次 |
| [cc-state/a10-ui-tokens.md](cc-state/a10-ui-tokens.md) | 通用界面与设计令牌现状、代码行和边界 | 确认是否已有 |
| [proposals/a10-ui-tokens.md](proposals/a10-ui-tokens.md) | 通用界面与设计令牌逐项八字段方案 | 准备选定批次 |
| [evidence/digests/](evidence/digests/) | 旧轮结构摘要 | 核对原始出处 |
| [evidence/widget-digests/](evidence/widget-digests/) | 旧桌面结构摘要 | 核对原始出处 |
| [evidence/apk/](evidence/apk/) | APK静态资源与预览 | 核对原始出处 |
| [evidence/device-20261207/](evidence/device-20261207/) | 14页新设备证据与操作记录 | 核对原始出处 |
| [evidence/continuation/](evidence/continuation/) | 量测、来源、保护指纹与审查 | 核对原始出处 |
| [真机记录](evidence/device-20261207/README.md) | 到达页、点击次数、未写入边界与脱敏 | 复核手机操作 |
| [公开来源](evidence/continuation/public-sources.md) | 官方页面与评论样本不足说明 | 核对联网资料 |
| [tools/apk_inventory.mjs](tools/apk_inventory.mjs) | 原流程/只读采集或本轮文档构建工具 | 需要复查/复生成时 |
| [tools/build_delivery.py](tools/build_delivery.py) | 原流程/只读采集或本轮文档构建工具 | 需要复查/复生成时 |
| [tools/build_index.py](tools/build_index.py) | 原流程/只读采集或本轮文档构建工具 | 需要复查/复生成时 |
| [tools/build_research.py](tools/build_research.py) | 原流程/只读采集或本轮文档构建工具 | 需要复查/复生成时 |
| [tools/digest_dump.mjs](tools/digest_dump.mjs) | 原流程/只读采集或本轮文档构建工具 | 需要复查/复生成时 |
| [tools/png_sample.mjs](tools/png_sample.mjs) | 原流程/只读采集或本轮文档构建工具 | 需要复查/复生成时 |
| [tools/research-round2.dwf.ts](tools/research-round2.dwf.ts) | 原流程/只读采集或本轮文档构建工具 | 需要复查/复生成时 |
| [tools/validate.mjs](tools/validate.mjs) | 原流程/只读采集或本轮文档构建工具 | 需要复查/复生成时 |
| [tools/verify_delivery.py](tools/verify_delivery.py) | 原流程/只读采集或本轮文档构建工具 | 需要复查/复生成时 |

## 方法与证据等级

| 等级 | 含义 | 不能推导的事 |
| --- | --- | --- |
| L1 | 作者实际目视已保存截图 | 不能证明保存、动态联动或完整流程 |
| L2 | 像素工具可复现的取色/扫描线结果 | 不是源代码sp、字重或全屏合格 |
| L3 | 可访问性结构与摘要 | 边框不是字号，元素存在不等于可点成功 |
| L4 | APK资源、provider XML与配置声明 | 不是当前界面或桌面实例实际运行 |
| L5 | 官方公开页面；来源日期单列 | 不是独立用户评价或最新商店版本 |

新手机证据另含实际导航路径，只对到达的页面负责。当前设备密度440dpi、fontScale1.0已核实；旧截图换算仍按原2.75前提，不能倒推采集时状态。API输出JSON里保存原元素信息；截图含账户部分已脱敏。

CC现状从本轮工作区（含此前未提交修改）核对。主代理与第二代理两席交叉审核；方案评审独立于方案作者，但评审写过底稿，未冒充十位全程独立专家。

## 验证与重生成

从仓库根运行本目录tools/build_research.py（加-I）生成四份功能报告、候选池和矩阵；build_delivery.py生成61项方案；build_index.py生成路线图、来源与索引。四份UI、十份现状及审查记录由各作者独立保存，不被这三个脚本覆盖。

结构检查使用tools/validate.mjs，候选/来源/BJ/provider/依赖与保护指纹另在verification.json对账。2026-12-09第一轮证据入库前做了隐私处理，protected-before.json中第一轮目录若干文件的指纹因此不再匹配，属预期；范围见第一轮evidence/redaction-2026-12-09.json。2026-12-09第一轮证据入库前做了隐私处理，protected-before.json中第一轮目录若干文件的指纹因此不再匹配，属预期；范围见第一轮evidence/redaction-2026-12-09.json。2026-12-09第一轮证据入库前做了隐私处理，protected-before.json中第一轮目录若干文件的指纹因此不再匹配，属预期；范围见第一轮evidence/redaction-2026-12-09.json。检查不替代事实审核，也没有运行原research-round2.dwf.ts重新调度。

## 边界与未覆盖

没有代表性用户评论样本，因此不编造称赞/抱怨热度。功能表覆盖有证据的入口与声明，不等于每个子菜单或业务动作全部完成。手机补查未保存记录、改开关、付费、同步、触发通知或添加桌面实例。

61个静态provider不等于实际可添加数量，也不证明配置和后台刷新。没有验证全部深色、大字体、读屏或所有Android宿主。CC产品未重新构建/安装/运行，本轮结论是研究交付，不是功能验收。

产品代码、测试、设计真源、需求、历史和第一轮资料受指纹保护。最终校验与遗留审查问题请看 [verification.json](evidence/continuation/verification.json)、[方案评审](evidence/continuation/review-proposals.json)、[UI复核](evidence/continuation/review-ui.json)。
