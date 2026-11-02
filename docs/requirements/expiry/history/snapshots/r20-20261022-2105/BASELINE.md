# BASELINE — r20 评审基线（只读快照实测值）

> 快照目录：`docs/snapshots/r20-20261022-2105/`
> 布局：**嵌套**（`docs/` `prototype/` `tools/` `config/`），三闸可在快照目录内**直接实跑**（无需复刻）。
> 下列全部为**实测值**（`stat` + `wc -l` + 在快照内实跑），不是估算。

## 文件实测

| 文件 | mtime | 行数 |
|---|---|---|
| `docs/PRD.md` | 2026-10-22 20:49:30 | **2816** |
| `docs/GLOSSARY.md` | 2026-10-22 21:08:05 | **132** |
| `docs/decisions/ADR-001-工具箱导航层级.md` | 2026-10-22 16:26:20 | **62** |
| `docs/decisions/ADR-002-语音录入的服务端边界.md` | 2026-10-22 17:48:13 | **78** |
| `prototype/index.html` | 2026-10-22 20:28:35 | **2176** |
| `prototype/core.js` | 2026-10-22 20:28:35 | **560** |
| `tools/selfcheck.js` | 2026-10-22 21:01:02 | **4767** |
| `tools/mutation-check.js` | 2026-10-22 20:53:08 | **1078** |
| `tools/dod_coverage_check.js` | 2026-10-22 20:48:55 | **550** |
| `README.md` | 2026-10-22 21:09:17 | **398** |
| `config/minimax.example.json` | 2026-10-22 17:13:40 | **20** |

> ⚠️ **快照里没有 `config/minimax.local.json`** —— 那是**含真实密钥**的本地私有文件，
> **绝不进仓库、绝不进快照**（PRD §14.6 / DoD 77）。
> 快照里只有 `config/minimax.example.json`（**无密钥的格式模板**）+ `.gitignore` ——
> 后者是 DoD 77 断言要检查的对象（它必须显式排除 `config/*.local.json`）。

## 三闸（**在快照目录内实跑**）

```
$ node tools/selfcheck.js
✅ 全部自检通过                      （✓ 202 / ✗ 0）

$ node tools/mutation-check.js
变异 136 条 | 抓到 136 条 | 漏网 0 条

$ node tools/dod_coverage_check.js
  ✅ 无阻塞问题
```

- **断言数**：**202**
- **变异**：变异 136 条 | 抓到 136 条 | 漏网 0 条
- **DoD 数**：**88**（§13，编号 1..88 连续；上界由 `tools/selfcheck.js` 从 PRD 文本**解析**，不硬编码）
- **本轮新增**：**L1 纯逻辑层抽模块**（新增 `prototype/core.js`）+ **DoD 88 的四条断言**（裸 require / 无宿主 API / §14.5.1 清单 ↔ 导出双向对账 / 职责边界不越界）+ 变异 M132–M136
- **§14.4 迁移清单主表行数**：**41 行**（r19 是 40 行；本轮 +1 行「单文件内联 `<script>` → 双文件」）
- **原型行数**：`prototype/index.html` **2176 行** + `prototype/core.js` **560 行** = **2736 行**
