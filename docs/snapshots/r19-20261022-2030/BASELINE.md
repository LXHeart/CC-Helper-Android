# BASELINE — r19 评审基线（只读快照实测值）

> 快照目录：`docs/snapshots/r19-20261022-2030/`
> 布局：**嵌套**（`docs/` `prototype/` `tools/` `config/`），三闸可在快照目录内**直接实跑**（无需复刻）。
> 下列全部为**实测值**（`stat` + `wc -l` + 在快照内实跑），不是估算。

## 文件实测

| 文件 | mtime | 行数 |
|---|---|---|
| `docs/PRD.md` | 2026-10-22 19:25:13 | **2759** |
| `docs/GLOSSARY.md` | 2026-10-22 19:33:26 | **115** |
| `docs/decisions/ADR-001-工具箱导航层级.md` | 2026-10-22 16:26:20 | **62** |
| `docs/decisions/ADR-002-语音录入的服务端边界.md` | 2026-10-22 17:48:13 | **78** |
| `prototype/index.html` | 2026-10-22 18:41:55 | **2678** |
| `tools/selfcheck.js` | 2026-10-22 19:40:25 | **4590** |
| `tools/mutation-check.js` | 2026-10-22 19:41:05 | **1042** |
| `tools/dod_coverage_check.js` | 2026-10-22 19:28:39 | **546** |
| `README.md` | 2026-10-22 19:46:35 | **397** |
| `config/minimax.example.json` | 2026-10-22 17:13:40 | **20** |

> ⚠️ **快照里没有 `config/minimax.local.json`** —— 那是**含真实密钥**的本地私有文件，
> **绝不进仓库、绝不进快照**（PRD §14.6 / DoD 77）。
> 快照里只有 `config/minimax.example.json`（**无密钥的格式模板**）+ `.gitignore` ——
> 后者是 DoD 77 断言要检查的对象（它必须显式排除 `config/*.local.json`）。

## 三闸（**在快照目录内实跑**）

```
$ node tools/selfcheck.js
✅ 全部自检通过                      （✓ 198 / ✗ 0）

$ node tools/mutation-check.js
变异 131 条 | 抓到 131 条 | 漏网 0 条

$ node tools/dod_coverage_check.js
  ✅ 无阻塞问题
```

- **断言数**：**198**
- **变异**：变异 131 条 | 抓到 131 条 | 漏网 0 条
- **DoD 数**：**87**（§13，编号 1..87 连续；上界由 `tools/selfcheck.js` 从 PRD 文本**解析**，不硬编码）
- **本轮新增**：**「迁移清单覆盖度」断言 2 条（双向对账 + 官方口径）**、变异 M128–M131（改 PRD §14.4 的迁移做法与事实陈述）
- **§14.4 迁移清单主表行数**：**40 行**（r18 是 32 行；本轮补 8 行、修 2 行）
