# L1 compatibility golden fixtures

> 依据：`docs/android/architecture/development-plan.md` §2.3「测试护栏迁移方案」
> 第二步「双层护栏」第 1 条「金样本对照（硬护栏）」。

## 这个目录做什么

在 **Node 侧跑历史纯逻辑 JavaScript 快照**（`source/utils/*.js`），把「输入 → 输出」
导出成 fixture JSON，供 **Dart 侧** `cc_helper_app/test/l1_golden/` 消费并**逐值断言**。

```
source/utils/*.js  ──(export_golden.mjs)──▶  fixtures/<module>.json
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
node cc_helper_app/tool/l1_golden/export_golden.mjs --selfcheck   # 加载全部 L1 模块 + 校验 schema
node cc_helper_app/tool/l1_golden/export_golden.mjs --list        # 列出模块与首期范围
node cc_helper_app/tool/l1_golden/export_golden.mjs --all         # 导出全部已有模块的金样本
node cc_helper_app/tool/l1_golden/export_golden.mjs --module core # 导出单个模块
```

**Dart 侧对照**：

```bash
cd cc_helper_app && flutter test test/l1_golden
```

### 未覆盖模块（**如实登记**，不冒称覆盖）

| 模块 | 状态 | 说明 |
| --- | --- | --- |
| `todo` | **未落** | `todo.js`（831 行）+ `todo-ai.js`（646 行）本批未移植 → `todo.test.js`（63 断言）/ `todo-store.test.js`（21 断言）的金样本**缺** |
| `kit` | **部分** | `kit.js` 的八族子集已落金样本（`fixtures/kit.json` 310 条）；**亲戚关系族**（`kinship`）单独成模块（见下「批 8 补齐」）；`kit.test.js`（116 断言）等**缺**；图像族按 §2.2 **本就不迁** |
| `lunar` | **已落** | `lunar.js`（549 行）+ 农历数据已落金样本（`fixtures/lunar.json` 76 条）→ `lunar.test.js`（15 断言）**缺** |
| `storage` | **部分** | `RawStore` 三态 / `sameRaw` / maintenance gate / 写队列 / 迁移链已落并有 Dart 单测；`storage.js` 的编排（load/save/clearAll/exportBackup）**未落** → `storage.test.js` 等**缺** |

> ⚠️ **「A 类金样本 100% 一致」这条退出硬条件**在 `todo` / `kit`（含 `kinship`）
>   / `storage` 编排落地前**不能宣称达成**；已落模块的金样本**逐条 100% 一致**。

## 批 8 补齐（client-kit-b8 · 2026-11-25）

批 8 补 `kit` 八族里的**最后两族**（`kit.lunar` / `kit.kinship`）→ 落**新模块 `kinship`**：

| 已交付 | 内容 |
| --- | --- |
| **新模块 `kinship`** | 源快照 = `source/utils/kit.js` 的 `KIN_ATOMS` / `KIN_ROLE_CHAINS` / `kinshipResolve` / `kinshipChainOfTerm`（**与 `kit` 同源文件**，单独一个模块 id 便于单独守） |
| **用例生成器** | `cases/kinship_cases.mjs` —— 输入与期望输出**都来自原 JS 实现** |
| **金样本** | `fixtures/kinship.json` **3082 条** |
| **Dart 侧消费者** | `cc_helper_app/test/l1_golden/kinship_runner.dart` + `kinship_golden_test.dart`（逐值断言） |
| **中文词表金样本** | 新模块 `kinship-terms` —— 源快照 = `source/i18n/kinship-data.js`（`TERMS` 75 条 + `ATOMS` 12 条）→ `fixtures/kinship-terms.json`（87 条）→ `kinship_terms_golden_test.dart`（逐值断言；**钉住「中文值漂移」这个盲区**） |

**覆盖矩阵**（`--module kinship` 可复现）：

| 维度 | 覆盖 | 条数 |
| --- | --- | --- |
| 全部原子单步 | 12 原子 × 3 性别（男 1 / 女 0 / 不限 -1） | 36 |
| 长度 2 | **全组合** 12² × 3 性别 | 432 |
| 长度 3 | **全量链** 12³（性别按序轮转） | 1728 |
| 长度 3 性别轮扫 | 每 12 条链再补齐另两种性别 | 432 |
| 长度 4 | 抽样（20736 条链里每 173 条取 1）× 3 性别 | 360 |
| 边界 / 失败 | 空链 / 非法原子 / 超深（5 层）/ **词表外**（4 层祖先）/ 入参格式不对 | 16 |
| 反查 | `kinshipChainOfTerm`（词表全部 id + 词表外 id） | 78 |

```bash
node cc_helper_app/tool/l1_golden/export_golden.mjs --module kinship        # 重新导出（禁止手改 fixture）
node cc_helper_app/tool/l1_golden/export_golden.mjs --module kinship-terms  # 中文词表（i18n 词表 → 逐值）
cd cc_helper_app && flutter test test/l1_golden                  # Dart 侧逐值对照
```

> ⚠️ `kinship-terms` 的源快照位于 `source/i18n/`，由模块表相对路径 `../i18n/kinship-data.js` 指向
>   （`loadL1Module` 走 `path.join`，可越出 `utils/`）；模块 id 含 `-` →
>   用例导出函数名单独指定（`casesExport: 'kinshipTermsCases'`）。

> ⚠️ **故意排除的输入（不是漏测）**：`KIN_ATOMS` 是普通对象字面量 →
>   `KIN_ATOMS["toString"]` 会命中 `Object.prototype` 上的方法（真值）→ JS 会把
>   `toString` 当成合法原子并算出「妈妈」。这是 JS 的**原型链 bug**，不是亲属语义；
>   Dart 侧按「必须是 12 个原子之一」判定 → 报 `E_KIN_ATOM`。本金样本**不收录**
>   这类输入（收录会把 JS 的 bug 固化成契约）。

## 用法

```bash
# 导出单个模块
node cc_helper_app/tool/l1_golden/export_golden.mjs --module core

# 导出全部模块
node cc_helper_app/tool/l1_golden/export_golden.mjs --all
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

`source/` 是历史纯逻辑 JavaScript 快照；它仅用于 Android 兼容性对照，不包含小程序页面或运行工程。
（development-plan.md §1.1）。本目录只**读取**它，不写回。
