# DEV-review-20261117-01 · A2-01 QA 视觉复核

执行/实际查看：QA 测得全，2026-11-17 07:16–07:20 +08:00。源码 mini-a2-source-baseline.json 聚合721e4be1a3dd0cbcae93d9f2747cf940e650d32631469fb8fc2114238790998b，前后校验一致。

依据：project/prototypes/design-direction.md 与 design-tokens.md，版本2026-11-06-3；prototype/index.html renderSettings / data-view=mp-app-settings（3938行附近）。dispatch-mini规定新错误/恢复状态复用既有布局风格。A2新增状态在原型无同状态画面，不能做同状态像素配对；本报告只评价实际新增恢复卡可读性与原样式复用。未获取原型运行截图，原型整体还原 NOT-RUN。

环境：官方 wechatide CLI skill-call，client Codex，root skill0.3.11，IDE项目 /Users/LXH/claude/CC Helper/miniprogram，SDK3.18.0，逻辑375×721、截图608×1316。合成五键和完整journal；真实数据原值仅内存保护，不进入截图。实际用 functions.view_image 逐张打开下表5图。

| view / AC / TC | 状态/实际动作 | 实现图 | 所见与差异 | 结果/边界 |
|---|---|---|---|---|
| mp-app-settings / expiry F05 AC11 / DQ001 | 恢复写失败后真实tap重试 | qa-a2-native-settings-failed.png | 暖纸底、陶土红错误卡、标题“数据维护中”、保留草稿/禁保存导出/重试文案完整换行；按钮文字清晰，实际可点击。不是已清空/假空态 | 此状态可读性PASS；无同状态原型，像素还原NOT-RUN |
| mp-overview / A29 / DQ001 | 同样失败状态，真实tap重试 | qa-a2-native-overview-failed.png | 与设置同卡、同文案和按钮；业务空态未泄露到恢复状态，正文未裁字 | 此状态可读性PASS；完整总览/A3聚合未据此通过 |
| mp-ledger-add / TC006相关 | 恢复成功后CLI navigateBack，原实例金额123.45 | qa-a2-native-ledger-return.png | 金额完整、分类必填仍显示，保存按钮禁用原因“请选择分类”与原输入匹配 | 草稿展示PASS；并非全清成功后的草稿失效 |
| mp-ledger-add / TC006相关 | 恢复未完成时CLI navigateBack，原实例金额123.45 | qa-a2-native-ledger-failure-return.png | 原金额保留且未假装保存；存储闸门拒绝保存由Node覆盖 | 草稿展示PASS；系统原生返回按钮tap未执行，导航API返回实际完成 |
| mp-overview / 环境恢复 | 8IO恢复、6原键等价后返回正常总览 | qa-a2-native-restored.png | 正常总览，无恢复卡或确认框；仅作为环境收尾图 | 环境收尾PASS，非新功能/全量视觉通过 |

截图模拟器圆角外缘可见极小的裁切背景碎片；未把截图外边缘当页面内容验收。正文卡、导航及金额在有效可视区域内无遮挡。未量测按钮像素热区/对比度，未测窄屏、输入法、放大字体、真机或完整页面长滚动；这些均NOT-RUN，不凭样式名称宣称无障碍通过。

原型/实现同状态画面与真实系统清空确认仍缺口。testing审查员需判断本次新增恢复状态的等价既有样式依据与Node/原生分工；本席不代签审C认可，不将缺口改为N/A。
