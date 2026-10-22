# BASELINE — r16 评审基线（只读快照实测值）

> 快照目录：`docs/snapshots/r16-20261022-1745/`
> 布局：**嵌套**（`docs/` `prototype/` `tools/` `config/`），三闸可在快照目录内**直接实跑**（无需复刻）。
> 下列全部为**实测值**（`stat` + `wc -l` + 在快照内实跑），不是估算。

## 文件实测

| 文件 | mtime | 行数 |
|---|---|---|
| `docs/PRD.md` | 2026-10-22 17:55:10 | **2570** |
| `docs/GLOSSARY.md` | 2026-10-22 17:50:25 | **84** |
| `docs/decisions/ADR-001-工具箱导航层级.md` | 2026-10-22 16:26:20 | **62** |
| `docs/decisions/ADR-002-语音录入的服务端边界.md` | 2026-10-22 17:48:13 | **78** |
| `prototype/index.html` | 2026-10-22 17:55:44 | **2621** |
| `tools/selfcheck.js` | 2026-10-22 17:55:49 | **4128** |
| `tools/mutation-check.js` | 2026-10-22 17:55:56 | **916** |
| `tools/dod_coverage_check.js` | 2026-10-22 17:45:36 | **536** |
| `README.md` | 2026-10-22 17:58:43 | **392** |
| `config/minimax.example.json` | 2026-10-22 17:13:40 | **20** |

> ⚠️ **快照里没有 `config/minimax.local.json`** —— 那是**含真实密钥**的本地私有文件，
> **绝不进仓库、绝不进快照**（PRD §14.6 / DoD 77）。
> 快照里只有 `config/minimax.example.json`（**无密钥的格式模板**）+ `.gitignore` ——
> 后者是 DoD 77 断言要检查的对象（它必须显式排除 `config/*.local.json`）。

## 三闸（**在快照目录内实跑**）

```
$ node tools/selfcheck.js
✅ 全部自检通过                      （✓ 187 / ✗ 0）

$ node tools/mutation-check.js
变异 113 条 | 抓到 113 条 | 漏网 0 条

$ node tools/dod_coverage_check.js
  ✅ 无阻塞问题
```

- **断言数**：**187**
- **变异**：变异 113 条 | 抓到 113 条 | 漏网 0 条
- **DoD 数**：**78**（§13，编号 1..78 连续；上界由 `tools/selfcheck.js` 从 PRD 文本**解析**，不硬编码）
- **本轮新增**：DoD 71–78（主色已决 / 同名各录一条 / 录音前必先示例 / 只填空字段 / 中文数字解析 /
  语音失败不阻塞手填 / 密钥不进仓库 / 识别文本不外传）、变异 M104–M113
