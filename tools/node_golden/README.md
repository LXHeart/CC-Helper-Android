# tools/node_golden —— Node 侧金样本导出（骨架）

> 依据：`docs/android/architecture/development-plan.md` §2.3「测试护栏迁移方案」
> 第二步「双层护栏」第 1 条「金样本对照（硬护栏）」。

## 这个目录做什么

在 **Node 侧跑原小程序 L1 实现**（`miniprogram/utils/*.js`），把「输入 → 输出」
导出成 fixture JSON，供 **Dart 侧** `cc_helper_app/test/l1_golden/` 消费并**逐值断言**。

```
miniprogram/utils/*.js  ──(export_golden.mjs)──▶  fixtures/<module>.json
                                                          │
                                                          ▼
                                       cc_helper_app/test/l1_golden/ 逐值断言
```

## 不可扭曲的语义

- **原 JS 实现是权威**，Dart 输出必须**逐值一致**；
- 不一致即**移植缺陷** —— **不是改 fixture 凑绿**（quality 纪律）；
- fixture 必须含**边界与失败用例**，不能只有 happy path；
- 金样本对照是**硬护栏**：批 2 退出条件之一是「A 类全量金样本对照一致」。

## 批 2 状态（client-l1-b2 · 2026-11-22）

批 2 落了**盘点定集 + 金样本导出器 + 首批金样本**：

| 已交付 | 内容 |
| --- | --- |
| **A/B 类盘点定集** | [`A_CLASS_INVENTORY.md`](./A_CLASS_INVENTORY.md) —— 58 文件 require 依赖图谱实点 + 逐文件断言数实点 → **A 类 26 文件 / 525 断言**、**B 类 32 文件 / 526 断言** |
| **金样本导出器** | `export_golden.mjs --all / --module <id>`；**固定时钟**（`FIXED_CLOCK_ISO`）保证输出可复现 |
| **用例生成器** | `cases/<module>_cases.mjs` —— 输入与期望输出**都来自原 JS 实现**（期望值 = JS 的输出，不是手写的） |
| **首批金样本** | `fixtures/` 共 **939 条**：`core` 429 / `weight` 239 / `ledger` 161 / `rule` 106 / `alerts` 4 |
| **Dart 侧消费者** | `cc_helper_app/test/l1_golden/` —— 逐值断言（**不一致即移植缺陷**） |

**当前可运行**：

```bash
node tools/node_golden/export_golden.mjs --selfcheck   # 加载全部 L1 模块 + 校验 schema
node tools/node_golden/export_golden.mjs --list        # 列出模块与首期范围
node tools/node_golden/export_golden.mjs --all         # 导出全部已有模块的金样本
node tools/node_golden/export_golden.mjs --module core # 导出单个模块
```

**Dart 侧对照**：

```bash
cd cc_helper_app && flutter test test/l1_golden
```

### 未覆盖模块（**如实登记**，不冒称覆盖）

| 模块 | 状态 | 说明 |
| --- | --- | --- |
| `todo` | **未落** | `todo.js`（831 行）+ `todo-ai.js`（646 行）本批未移植 → `todo.test.js`（63 断言）/ `todo-store.test.js`（21 断言）的金样本**缺** |
| `kit` | **未落** | `kit.js` 八族子集（convert/datediff/bmi/random_pick/finance/kinship/text）本批未移植 → `kit.test.js`（116 断言）等**缺**；图像族按 §2.2 **本就不迁** |
| `lunar` | **未落** | `lunar.js`（549 行）+ 农历数据本批未移植 → `lunar.test.js`（15 断言）**缺** |
| `storage` | **部分** | `RawStore` 三态 / `sameRaw` / maintenance gate / 写队列 / 迁移链已落并有 Dart 单测；`storage.js` 的编排（load/save/clearAll/exportBackup）**未落** → `storage.test.js` 等**缺** |

> ⚠️ **「A 类金样本 100% 一致」这条退出硬条件**在 `todo` / `kit` / `lunar` / `storage` 编排
>   落地前**不能宣称达成**；已落模块的金样本**逐条 100% 一致**（939/939）。

## 用法

```bash
# 导出单个模块
node tools/node_golden/export_golden.mjs --module core

# 导出全部模块
node tools/node_golden/export_golden.mjs --all
```

## fixture schema（`schemaVersion: 1`）

```jsonc
{
  "schemaVersion": 1,
  "module": "core",
  "cases": [
    {
      "id": "core/effectiveExpiry#1",   // <module>/<fn>[#<序号>]
      "input":  { "prod": "2026-10-01", "shelfVal": 6, "shelfUnit": "m" },
      "output": { "date": "2027-04-01", "source": "shelf" },
      "kind":   "normal"        // normal | boundary | failure
    }
  ]
}
```

> **id 形态 = `<module>/<fn>[#<序号>]`**：`<fn>` 段是 **Dart 侧的函数路由键**
> （Dart 侧按它把 fixture 的 `input` 喂给对应实现）。
> ⚠️ 改 schema 必须**同步**改 Dart 侧消费者（`cc_helper_app/test/l1_golden/`），
> 并在契约变更记录里版本化（development-plan.md §3「契约变更须版本化并通知消费者」）。
> **批 2 未改 schema**（仍为 `schemaVersion: 1`）。

## 与批 2 的衔接

批 2（`client-l1-b2`）在本目录的交付：

1. **依赖图谱盘点定集** —— 扫描 `miniprogram/tests/` 全部 58 个测试文件，
   区分 A 类（纯 L1/存储层，随迁移）与 B 类（页面级，不迁移，逐文件登记去向）；
   → **已交付**（`A_CLASS_INVENTORY.md`）；
2. **金样本全集导出** —— 覆盖 A 类全部用例，含边界与失败用例；
   → **部分交付**（见上「未覆盖模块」）；
3. **Dart 侧镜像断言** —— A 类测试中有业务语义的断言在 Dart 侧等价重述（软护栏）；
   → **已交付**（`cc_helper_app/test/core_logic/l1_mirror_test.dart`）。

## 权威性提醒

小程序 `miniprogram/` 在迁移期是**业务规则权威 + 金样本源**，**不改动**
（development-plan.md §1.1）。本目录只**读取**它，不写回。
