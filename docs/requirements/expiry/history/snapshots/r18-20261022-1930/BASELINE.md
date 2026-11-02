# BASELINE — r18 评审基线（只读快照实测值）

> 快照目录：`docs/snapshots/r18-20261022-1930/`
> 布局：**嵌套**（`docs/` `prototype/` `tools/` `config/`），三闸可在快照目录内**直接实跑**（无需复刻）。
> 下列全部为**实测值**（`stat` + `wc -l` + 在快照内实跑），不是估算。

## 文件实测

| 文件 | mtime | 行数 |
|---|---|---|
| `docs/PRD.md` | 2026-10-22 18:58:55 | **2734** |
| `docs/GLOSSARY.md` | 2026-10-22 18:46:03 | **100** |
| `docs/decisions/ADR-001-工具箱导航层级.md` | 2026-10-22 16:26:20 | **62** |
| `docs/decisions/ADR-002-语音录入的服务端边界.md` | 2026-10-22 17:48:13 | **78** |
| `prototype/index.html` | 2026-10-22 18:41:55 | **2678** |
| `tools/selfcheck.js` | 2026-10-22 19:00:00 | **4434** |
| `tools/mutation-check.js` | 2026-10-22 19:00:48 | **1014** |
| `tools/dod_coverage_check.js` | 2026-10-22 18:26:04 | **544** |
| `README.md` | 2026-10-22 19:06:43 | **397** |
| `config/minimax.example.json` | 2026-10-22 17:13:40 | **20** |

> ⚠️ **快照里没有 `config/minimax.local.json`** —— 那是**含真实密钥**的本地私有文件，
> **绝不进仓库、绝不进快照**（PRD §14.6 / DoD 77）。
> 快照里只有 `config/minimax.example.json`（**无密钥的格式模板**）+ `.gitignore` ——
> 后者是 DoD 77 断言要检查的对象（它必须显式排除 `config/*.local.json`）。

## 三闸（**在快照目录内实跑**）

```
$ node tools/selfcheck.js
✅ 全部自检通过                      （✓ 196 / ✗ 0）

$ node tools/mutation-check.js
变异 127 条 | 抓到 127 条 | 漏网 0 条

$ node tools/dod_coverage_check.js
  ✅ 无阻塞问题
```

- **断言数**：**196**
- **变异**：变异 127 条 | 抓到 127 条 | 漏网 0 条
- **DoD 数**：**86**（§13，编号 1..86 连续；上界由 `tools/selfcheck.js` 从 PRD 文本**解析**，不硬编码）
- **本轮新增**：**「规格 ↔ 实现 防漂移」断言 1 条（6 组比对）**、变异 M124–M127（改 PRD 里的实现数字）
