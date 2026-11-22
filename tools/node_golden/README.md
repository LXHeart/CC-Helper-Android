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

## 批 0 状态：骨架

批 0（`client-infra-b0`）只交付**骨架 + 本说明**：

| 已交付 | 未交付（批 2） |
| --- | --- |
| 工具链（加载 L1、模块清单、fixture schema、写盘） | 金样本**全集**生成 |
| 模块清单与首期范围（对应 §2.2 映射表） | 各模块的用例采集与期望值推导 |
| fixture schema 契约（`schemaVersion: 1`） | A 类测试文件的依赖图谱盘点定集 |

**当前可运行**：

```bash
node tools/node_golden/export_golden.mjs --selfcheck   # 加载全部 L1 模块 + 校验 schema
node tools/node_golden/export_golden.mjs --list        # 列出模块与首期范围
```

## 用法（批 2 实现后）

```bash
# 导出单个模块
node tools/node_golden/export_golden.mjs --module core --out fixtures/core.json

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
      "id": "expiry/effectiveExpiry/shelf-source",
      "input":  { "prod": "2026-10-01", "shelfVal": 6, "shelfUnit": "m" },
      "output": { "date": "2027-04-01", "source": "shelf" },
      "kind":   "normal"        // normal | boundary | failure
    }
  ]
}
```

> ⚠️ 改 schema 必须**同步**改 Dart 侧消费者（`cc_helper_app/test/l1_golden/`），
> 并在契约变更记录里版本化（development-plan.md §3「契约变更须版本化并通知消费者」）。

## 与批 2 的衔接

批 2（`client-l1-b2`）在本目录的交付：

1. **依赖图谱盘点定集** —— 扫描 `miniprogram/tests/` 全部 58 个测试文件，
   区分 A 类（纯 L1/存储层，随迁移）与 B 类（页面级，不迁移，逐文件登记去向）；
2. **金样本全集导出** —— 覆盖 A 类全部用例，含边界与失败用例；
3. **Dart 侧镜像断言** —— A 类测试中有业务语义的断言在 Dart 侧等价重述（软护栏）。

## 权威性提醒

小程序 `miniprogram/` 在迁移期是**业务规则权威 + 金样本源**，**不改动**
（development-plan.md §1.1）。本目录只**读取**它，不写回。
