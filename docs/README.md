# CC-Helper-Android 文档入口

本项目原为微信小程序 CC Helper（五模块工具箱：保质期管家 expiry / 百宝箱 kit / 记账 ledger / 待办 todo / 瘦了么 weight），现正改造为 **Android persona agent 应用**（agent 对话为主形态，AD-002）。

## 当前方向（进行中）

- 唯一工作共识与恢复入口：[docs/android/WORKING-CONTEXT.md](android/WORKING-CONTEXT.md)
- Android 需求文档：`docs/android/requirements/`
- 平台可行性查证：`docs/android/research/`
- 决定台账：[docs/android/history/decisions.md](android/history/decisions.md)（AD-001 起）
- Android 原型：`docs/design/prototypes/`（建成前无）

## 历史与参照（小程序时期，冻结）

- 小程序工作共识（C-001~C-022 各周期）：[docs/requirements/WORKING-CONTEXT.md](requirements/WORKING-CONTEXT.md)
- 业务规则权威（Android 需求引用，不重写）：`docs/requirements/{project,expiry,kit,ledger,todo,weight}/prd.md` 及各 `requirements/F-*.md`（expiry/ledger/project/weight=2026-11-16-4，todo=2026-11-06-3，kit=2026-11-03-7 v0.11 未定稿——以各 prd 文内版本行为准）
- 术语表：`docs/requirements/GLOSSARY.md`
- 小程序原型（UI 参照）：`prototype/index.html`（2026-11-06-4 修订1）
- 小程序开发/测试档案：`docs/development/`、`docs/testing/`
- 小程序侧权威仍在原仓 `/Users/LXH/claude/CC Helper`；本仓 `miniprogram/` 保留作 UI 翻译参照，小程序六闸工具链随改造退役
