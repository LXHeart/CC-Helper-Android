# BASELINE — r14 评审基线（只读快照实测值）

> 快照目录：`docs/snapshots/r14-20261022-1530/`
> 布局：**嵌套**（`docs/` `prototype/` `tools/`），三闸可在快照目录内**直接实跑**（无需复刻）。
> 下列全部为**实测值**（`stat` + `wc -l` + 在快照内实跑），不是估算。

## 文件实测

| 文件 | mtime | 行数 |
|---|---|---|
| `docs/PRD.md` | 2026-10-22 15:14:14 | **2147** |
| `prototype/index.html` | 2026-10-22 15:13:25 | **2139** |
| `tools/selfcheck.js` | 2026-10-22 15:14:23 | **3719** |
| `tools/mutation-check.js` | 2026-10-22 15:14:51 | **795** |
| `tools/dod_coverage_check.js` | 2026-10-22 15:14:38 | **523** |
| `README.md` | 2026-10-22 15:24:06 | **316** |

## 三闸（**在快照目录内实跑**）

```
$ node tools/selfcheck.js
✅ 全部自检通过                      （✓ 174 / ✗ 0）

$ node tools/mutation-check.js
变异 97 条 | 抓到 97 条 | 漏网 0 条

$ node tools/dod_coverage_check.js
✅ 无阻塞问题
```

- **断言数**：**174**
- **变异**：97 条 | 抓到 97 条 | 漏网 0 条
- **DoD 数**：**65**（§13，编号 1..65 连续；上界由 `tools/selfcheck.js` 从 PRD 文本**解析**，不硬编码）
- **对账**：DoD 65 条 | 断言块 169 条 | 运行时断言 174 条（✓174 / ✗0，自检退出码 0） | 原型导出 API 61 个
