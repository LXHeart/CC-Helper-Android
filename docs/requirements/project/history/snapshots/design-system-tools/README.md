# 设计系统成文过程复算器 · 归档快照（非当前、非闸门）

> ⚠️ **仅对 2026-10-29 快照有效；绝对路径/层级引用已随迁移失效。** 勿直接运行，勿当现行闸门或当前验证依据。

- 来源：2026-11-01 文档迁移（迁移方案 #13）由 `docs/requirements/optimize/_tools/` 整目录 `mv` 至本目录；迁移前为 untracked。
- 改动：9 个 `.js` 文件仅在第 1 行加一行失效说明注释，其余内容逐字未改（迁移会话以 `tail -n +2 | shasum -a 256` 与迁移前哈希比对一致）；`_palette_result.json` 无法加注释，原样保存，由本说明覆盖。
- 性质：`docs/requirements/optimize/设计系统-暖纸调性.md`（r65 暖纸调性设计系统）成文时的一次性复算器——A7 同口径实算、WCAG 对比度与 OKLab 色差验算、图表色板求解 3 版迭代、最终交付全链路核对。当前令牌以 `docs/requirements/project/prototypes/design-tokens.md` 为准（迁移批 C 落位）。

## 已知失效点（行号为加注释后的本目录文件行号）

| 文件 | 依赖 | 现状 |
|---|---|---|
| `_a7_real.js:4`、`_final_check.js:4`、`_verify2.js:6` | 硬编码 `ROOT="/Users/LXH/claude/CC Helper"` | 仅在该机器该路径下可解析 |
| `_final_check.js:9-11` | 读 `docs/requirements/optimize/设计系统-暖纸调性.md` 并按 `### 2.1 原型端` / `### 2.2 小程序端` 标题切段 | 源文件迁移（批 C #48）后路径失效；标题锚由批 C 在 design-tokens.md 保留 |
| `_verify.js:12` | `__dirname + "/../../../prototype/index.html"` | 原位置即解析到不存在的 `docs/prototype/`（迁移会话 `ls -d docs/prototype` 实测不存在），迁移后层级再变 |
| `_solve_palette.js`、`_solve_palette2.js`、`_solve_palette3.js` | `fs.writeFileSync(__dirname+"/_palette_result.json", …)` | 运行会覆盖本目录已归档的 `_palette_result.json`，故勿运行 |
