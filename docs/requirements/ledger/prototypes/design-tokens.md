# 记账 · 模块设计令牌（最小有据版）

- 模块：ledger（记账）｜版本：2026-11-02（迁移批 B 新建）｜维护：视觉设计师席
- 性质：**项目令牌不在此复制**。色彩/排版/间距/组件及状态规则的唯一权威是 [docs/requirements/project/prototypes/design-tokens.md](../../project/prototypes/design-tokens.md)（批 C 落位；主源 `docs/requirements/optimize/设计系统-暖纸调性.md` §2–§7 + `docs/design/03-视觉定稿规范.md` 有效部分）。本文件只登记**记账模块自有的事实令牌**与落盘约束。
- 方向与采用状态（生产已随 r65 换暖纸 / 模块原型未重绘）：见 [design-direction.md](design-direction.md)。

## 一、原型端模块令牌（4 个，`prototypes/prototype.html:36-41`）

| 令牌 | 值 | 用途（同文件） |
|---|---|---|
| `--led-expense` | `#C4453B` | 支出金额（`.amt.exp`:165、`.drow .v.exp`:314） |
| `--led-expense-bg` | `#FBEDEB` | 支出色浅底 |
| `--led-income` | `#2E7D5B` | 收入金额（`.amt.inc`:165、`.seg button.on.inc`:179） |
| `--led-income-bg` | `#E8F3EC` | 收入色浅底 |

落盘约束（`prototype.html:36-39` 原注，仍然有效）：这 4 个**不是 App 级令牌**，只属于记账工具；小程序端落地须在**模块作用域**，**不得直接加进 `page{}`**——App 级令牌数是被闸门断言的口径，动它须同批改断言（该约束由 r62 前置批登记，见 [history/requirements-changes.md](../history/requirements-changes.md)「本轮未改」清单末条）。

## 二、生产端事实色（`miniprogram/pages/ledger/*`，字面值不落 var()，D-053）

| 事实 | 值 | 出处 | 与原型令牌的关系 |
|---|---|---|---|
| 收入色（收入行金额，与支出区分；不加评价词） | `#436d54` | `index.wxss:77` `.row-income` | ≠ 原型 `--led-income` `#2E7D5B`；**恰为暖纸 `--ok` 终值**（设计系统令牌表 `--ok` 两轮修正后 `#436d54`） |
| 支出金额色 | 无专用色，随正文深色（`.row-r` `#29251f`，`index.wxss:76`） | — | **原型的「支出红」`#C4453B` 未进生产**（`grep -rn "C4453B" miniprogram/` 零命中，2026-11-02 实测） |
| 主色/选中态 | 随 App 全局暖纸 `#4d3045` | `app.wxss:27`；`add.wxss:18`、`stats.wxss:47`、`capture.wxss:49` 等 | 项目令牌，不在本表复制 |

## 三、分类色板（16 类，三处现状如实登记）

> 分类 id 的唯一权威表在 [F-02](../requirements/F-02-手动记一笔.md)（`c_food` 型 id）；生产 `LEDGER_CATEGORIES` 用 `food` 型 camelCase id（`miniprogram/utils/ledger.js:66-83`）。色板绑定按生产固定顺序。

| 载体 | 内容 | 出处 | 状态 |
|---|---|---|---|
| ① 原型 CATS | 每类一色（如 `c_food #E07A5F`），16 类 16 色，供列表/详情/选择器色点 | `prototype.html:405-421` | ✅ 原型在用（绿调基座内） |
| ② 生产统计色板 | `PALETTE` 16 色互不相同（`#2E7D5B` 起）+ 合并桶 `MERGED_COLOR` `#c3b8a8`（暖灰）；`CAT_COLOR` 按 `LEDGER_CATEGORIES` 固定顺序绑定（`stats.js:31-45`，使用 :197） | `stats.js:31-39` | ✅ 生产在用（r62 落地，含绿/红色相） |
| ③ 设计系统 §6.2 目标板 | OKLab 求解 16 色 + **camelCase id 逐类映射表**；约束：排除绿族（75°–165°）与状态色抢通道、两两 ΔE≥0.048、与状态色 ΔE≥0.085、饱和度≤0.35、on surface≥2.5:1；**明确以「记账分类」为目标用例** | `设计系统-暖纸调性.md:1047`（§6）、`:1063`（§6.2） | ⏳ **生产未采用**（`grep -rn "474a6b\|5e7c8d\|8d5e8d" miniprogram/ prototype/` 零命中，2026-11-02 实测）；批 C 并入 project 令牌文档后为项目级权威候选 |

- 合并桶可区分约束（F-05-AC-15）：①原型 `MERGE_COLOR` `#4A5550`（P8 修复，`prototype.html:739-745`）②生产 `#c3b8a8`（`stats.js:39`）——两处各自满足「与 16 类色板及『其他支出』色肉眼可区分」，但**取值不一致**。
- 图表色 ≠ 状态色原则（设计系统 §6.1）：分类色板承载「记账分类」，不得与 `--danger/--warn/--ok` 状态语义抢通道。生产色板②含绿族（`#2E7D5B`/`#4F9E3E`/`#175E43`），与该原则的相符性**未核**（见未验证项）。

## 四、未验证项与待决

- 🤔 本席结论全部来自源码层实读，**未目视渲染画面**（含生产真机与两端原型截图）；色板两两可区分性、对比度达标情况未实测，不作达标宣称。
- ⏳ **三套色板 + 收入色两值 + 合并桶两值的收敛**：方向二选一——生产对齐设计系统 §6.2（③），或 §6.2 改为登记 r62 现状（②）——随 F05-Q2（「环形图配色是否沿用分类固定色板…评审确认具体色值」，`F-05-统计报表.md:113`）一并评审拍板；「支出红是否补进生产」同轮决定。本席只登记，不擅改生产代码或项目令牌文档。
