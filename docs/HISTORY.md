# 历史文档归档索引

主仓库只保留当前有效文档。以下目录已整体搬到私有归档仓库：
https://github.com/LXHeart/CC-Helper-Android-history

## 搬迁信息

- 来源提交：`6735b7ed`（主仓库 `main`）
- 搬迁日期：2026-12-24
- 归档仓库提交：`48e8ab4`
- 原则：保留原目录结构，不改动文件内容

## 旧路径对照

| 原路径 | 归档位置 |
| --- | --- |
| `docs/testing/cycles/` | `docs/testing/cycles/` |
| `docs/testing/history/` | `docs/testing/history/` |
| `docs/testing/bugs/` | `docs/testing/bugs/` |
| `docs/testing/defects/` | `docs/testing/defects/` |
| `docs/testing/batch1-chat-test-plan.md` | 同名 |
| `docs/development/project/tests/` | `docs/development/project/tests/` |
| `docs/development/project/history/` | `docs/development/project/history/` |
| `docs/development/project/reviews/` | `docs/development/project/reviews/` |
| `docs/development/reports/` | `docs/development/reports/` |
| `docs/development/handoffs/` | `docs/development/handoffs/` |
| `docs/android/research/personal-agent-deep-research-2026-12-04/` | 同名 |
| `docs/android/research/app-benchmark-2026-12-07/` | 同名 |
| `docs/android/research/app-benchmark-2026-12-07-r2/` | 同名 |
| `docs/design/redesign-2026-11-30/` | 同名 |
| `docs/design/redesign-2026-12-06/` | 同名 |
| `docs/design/six-item-decisions-2026-12-08/` | 同名 |
| `docs/design/hub-personalization-2026-12-07/` | 同名 |
| `docs/requirements/history/` | `docs/requirements/history/` |
| `docs/requirements/expiry/history/` | `docs/requirements/expiry/history/` |
| `.walkthrough*`、`.e2e/` | 仓库根目录同名 |

## 怎么查

1. 先在上表找到原路径，再拼到归档仓库地址后面：
   `https://github.com/LXHeart/CC-Helper-Android-history/tree/main/<原路径>`
2. 证据类目录一般有 `evidence/`、`screenshots/`、`fixtures/` 子目录，结论写在同级报告正文里。
3. 代码注释里的 `依据：docs/...` 指的就是归档仓库里的同名路径。

## 不要做的事

- 不要把归档内容复制回主仓库。
- 不要把归档文档当作当前实现依据，当前行为以代码为准。
- 归档里的真机截图和日志只做追溯，不代表当前版本已验收。
