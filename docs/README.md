# CC-Helper-Android 文档入口

本仓库是 CC Android 个人代理应用（Flutter 工程 `cc_helper_app/`），以对话为主形态。

## 当前版本口径

- 正式版本号使用 `0.0.NNNN-alpha`，alpha 就是正式发布，不再使用 `v0.2.x+19` 这类旧格式。
- Android 内部版本号 = 19 + alpha 序号，首个 alpha 为 20。
- GitHub Release 不勾选 prerelease，否则应用内更新取不到 latest。
- 正式包缺少 `key.properties` 时构建必须失败，不允许回退 debug 签名。

## 当前文档

| 内容 | 入口 |
| --- | --- |
| 唯一工作共识与恢复入口 | [android/WORKING-CONTEXT.md](android/WORKING-CONTEXT.md) |
| Android 需求与契约 | [android/requirements/](android/requirements/) |
| 架构与工程决策 | [android/architecture/](android/architecture/) |
| 决定台账（AD-001 起） | [android/history/decisions.md](android/history/decisions.md) |
| 提醒投递矩阵 | [android/reminder-delivery-matrix.md](android/reminder-delivery-matrix.md) |
| 平台可行性研究 | [android/research/](android/research/) |
| 设计规范与原型 | [design/design-spec.md](design/design-spec.md)、[design/prototypes/](design/prototypes/) |
| 开发计划 | [development/plans/](development/plans/) |
| 个人代理落地材料 | [development/personal-agent-2026-12-10/](development/personal-agent-2026-12-10/) |
| 业务规则 PRD（权威） | [requirements/](requirements/) |
| 测试计划与用例 | [testing/](testing/) |
| 参考索引 | [reference/](reference/) |

## 历史文档

已结束的批次报告、测试证据、调研截图和旧设计稿都搬到了私有归档仓库：
https://github.com/LXHeart/CC-Helper-Android-history

搬迁明细和旧路径对照见 [HISTORY.md](HISTORY.md)。

## 说明

- 文档里的绝对链接如果指向 `CC-Helper-Android-history`，表示该文件已归档，不再更新。
- 代码注释中 `依据：docs/...` 的旧路径同样对应归档仓库的同名路径。
- 小程序时期的业务规则仍以 `requirements/` 下的 PRD 和 F-AC 为准，但小程序工程已不在本仓。
