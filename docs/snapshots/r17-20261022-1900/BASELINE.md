# BASELINE — r17 评审基线（只读快照实测值）

> 快照目录：`docs/snapshots/r17-20261022-1900/`
> 布局：**嵌套**（`docs/` `prototype/` `tools/` `config/`），三闸可在快照目录内**直接实跑**（无需复刻）。
> 下列全部为**实测值**（`stat` + `wc -l` + 在快照内实跑），不是估算。

## 文件实测

| 文件 | mtime | 行数 |
|---|---|---|
| `docs/PRD.md` | 2026-10-22 18:18:05 | **2733** |
| `docs/GLOSSARY.md` | 2026-10-22 18:46:03 | **100** |
| `docs/decisions/ADR-001-工具箱导航层级.md` | 2026-10-22 16:26:20 | **62** |
| `docs/decisions/ADR-002-语音录入的服务端边界.md` | 2026-10-22 17:48:13 | **78** |
| `prototype/index.html` | 2026-10-22 18:41:55 | **2678** |
| `tools/selfcheck.js` | 2026-10-22 18:32:37 | **4358** |
| `tools/mutation-check.js` | 2026-10-22 18:30:09 | **986** |
| `tools/dod_coverage_check.js` | 2026-10-22 18:26:04 | **544** |
| `README.md` | 2026-10-22 18:46:03 | **397** |
| `config/minimax.example.json` | 2026-10-22 17:13:40 | **20** |

> ⚠️ **快照里没有 `config/minimax.local.json`** —— 那是**含真实密钥**的本地私有文件，
> **绝不进仓库、绝不进快照**（PRD §14.6 / DoD 77）。
> 快照里只有 `config/minimax.example.json`（**无密钥的格式模板**）+ `.gitignore` ——
> 后者是 DoD 77 断言要检查的对象（它必须显式排除 `config/*.local.json`）。

## 三闸（**在快照目录内实跑**）

```
$ node tools/selfcheck.js
✅ 全部自检通过                      （✓ 195 / ✗ 0）

$ node tools/mutation-check.js
变异 123 条 | 抓到 123 条 | 漏网 0 条

$ node tools/dod_coverage_check.js
  ✅ 无阻塞问题
```

- **断言数**：**195**
- **变异**：变异 123 条 | 抓到 123 条 | 漏网 0 条
- **DoD 数**：**86**（§13，编号 1..86 连续；上界由 `tools/selfcheck.js` 从 PRD 文本**解析**，不硬编码）
- **本轮新增**：DoD 79–86（阈值闭集 / 只导出 JSON / 存储不分片 / 物品表无数量字段 /
  组合期限整组留空 / 组合期限留空原因如实说明 / 首页「其中 N 件按开封后期限计算」 / 首页排序分组）、
  变异 M114–M123
