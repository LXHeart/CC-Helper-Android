# QA 原生视觉复核 · AD018 · CR1-FIX-01

QA 测得全于 2026-11-18 在 SDK 3.18.0、有效视口 375×721 逻辑 px、截图 608×1316 上检查。原型取合并 `prototype/index.html`，Chrome 独立页 1100×1000，内嵌体重机框实测 366×768。下表各组原图已直接用图像查看器打开。比较限局部结构，保留视口、样本日期、演示标记及样式差异。源依据为项目、体重和记账设计令牌，体重设计方向第24行与 F02 页面构成。原型实际取图脚本 `cr1-qa-proto.cjs`。首选无头浏览器包缺失，使用已安装 Chrome 完成取图。

| view / TC | 原型与实际 | 实读与结果 |
|---|---|---|
| project-overview-ledger / TC008 | `cr1-qa-proto-ledger.png`、`mini-a3-ledger-error.png` | PASS 局部。整宽卡标题、读取失败和“查看记账 →”顺序相同。实际用红字强化错误，原型用次级灰字且带演示角标。实际图的邻卡体重 135 斤，物品和待办仍可读。作者截图来自上一 A3 运行，CR1 未改总览 WXML/WXSS，本段独立实读。 |
| project-overview-weight / TC008 | `cr1-qa-proto-weight.png`、`mini-a3-weight-error.png` | PASS 局部。右侧紧凑卡错误文案与“查看体重 →”分行，健康记账仍为 ¥123.45，左邻待办可读。实图稍有滚动，未全页像素比较。 |
| overview 维护恢复卡 / DQ001-V | `cr1-qa-ide-recovery.png`、事件行 38–42 | PASS。浅暖红底及边、标题、说明、独立“重试恢复”按钮四级清晰。实测按钮 x95.5–279.5、y110–154，184×44 逻辑 px。撤除合成坏日志后真实点击，维护态解除。原型无此独立恢复状态，依已定错误卡结构和 44px 令牌。 |
| mp-weight-add / TC003 | `cr1-qa-proto-form.png`、`cr1-qa-ide-form.png` | FAIL。两边为空值和公斤、同期日期，两边保存禁用。原型底部 0–9、小数点、删除始终可见。实际上部为输入框，底部只有取消、保存和说明。F02 明确要求自绘键盘与保存共同吸底。确认 BUG-review-020。 |
| mp-weight-unit-picker / TC003 | `cr1-qa-proto-unit.png`、`cr1-qa-ide-unit.png` | FAIL。三单位顺序正确，实际的逐项换算提示及取消入口清晰。原型当前公斤行有勾，实际三行均无选中标识。确认 BUG-review-019。 |

本段不签完整视觉等同。修复两项后核显式选中项、键盘输入与删除、日期/备注及保存不被遮挡，并重取同状态原件。
