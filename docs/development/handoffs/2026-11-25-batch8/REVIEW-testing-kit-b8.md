# REVIEW-testing-kit-b8 · 批 8 kit 补齐测试有效性独立审查

- 维度/角色/实例：**测试有效性** / `fused-android-review-testing` / **review-testing-kit-b8**
- 周期/范围：`2026-11-25-batch8`（批 8）· `kit.lunar` + `kit.kinship` 补齐
- 共同基线：`12a6591` + D-B7-02/03 工作区修复 + 本补齐；
  **kit 子集 diff sha256 = `3a82fc4c9615323a32762ac379595cf4adf821460d5b091d72ad3a2b71cba51c`**
  （5 文件：`l1_kit_service.dart` / `kit_tools.dart` / `tool_registry_impl.dart` /
  `test/agent/tool_registry_test.dart` / `export_golden.mjs`）
- 新增文件 sha256（开始/结束各核一次，均一致）：
  `kinship.dart 269eb37c…`、`kinship_data.dart dad85618…`、
  `kit_lunar_kinship_tools_test.dart 8de0928d…`、`kinship_golden_test.dart 4df6bfee…`、
  `kinship_runner.dart d67fad28…`、`kinship_cases.mjs 2e6c506b…`、`kinship.json 5a5b0db7…`
- 报告路径：本文件。整合/跨模块：主理人；本席只出测试有效性发现，不代裁决。
- 独立性：独立上下文；输入为派发简报、实现交付（**不采信其结论**）、源码/测试/fixture、
  `miniprogram/utils/kit.js` + `miniprogram/utils/lunar.js` + `miniprogram/i18n/*` 权威实现。
  未读其他审查席报告正文；未改业务源码/测试/fixture（变异实验按简报逐条备份-还原）。
- 时间/环境：2026-11-25 04:50–04:58 CST · Flutter 3.50.1 stable · macOS arm64 ·
  定向测试单进程串行；**未跑全量套件、未碰设备**（按简报归主理人）。

---

## 一、裁定摘要

**测试有效性裁定：REVISE（限定补测，无阻断项）。**

| 维度 | 结论 | 关键证据 |
| --- | --- | --- |
| 金样本是否直接由 JS 权威生成 | **成立（强证据）** | `kinship_cases.mjs:51-183` 直接调用 `kit.kinshipResolve` / `kit.kinshipChainOfTerm`；导出器 `loadL1Module` 加载 `miniprogram/utils/kit.js`（`export_golden.mjs:157-168,232-251`） |
| fixture 是否被手改 | **未被手改（强证据）** | 内存重生成 `generateFixture('kinship')` + 同序列化后**逐字节一致**，sha256 同为 `5a5b0db7…`；3082 条 |
| 3082 条构成 | **数字成立；矩阵有 145 条重复计覆盖** | 见 §三 |
| Dart golden 逐值全字段 | **成立** | `goldenDiff` 深比 Map 键集合/List/数值，多键少键都判红（`golden_consumer.dart:172-206`）；425 条成功全部 11 键 |
| AC-20 三态（ok/needsInput/failed） | **失败语义成立** | `kit_lunar_kinship_tools_test.dart:90-121`；失败卡 `fields` 为空 |
| 注册表只增不改 | **成立** | 37 项；旧 35 id 逐个在册且差集恰为 `{kit.lunar, kit.kinship}`（`tool_registry_test.dart`「只增不改」） |
| 既有基线是否被削弱 | **未削弱** | 仅 3 个测试文件被改：注册表 +1 条更强断言、agent_loop 35→37 并加正向断言、kit_tools 纯注释；无删除/无 skip |
| 变异敏感性 | **核心失败模式全红** | M1/M3/M4/M5 逐条复现红；台账外反查性别探针红 |
| **lunar 成功字段值** | **未闭合（重要）** | 台账外「月柱 +1」变异 17/17 全绿；测试注释的期望值本身写错（§五） |
| **lunar 2/29 与表内边界** | **未闭合（重要）** | 工具级只测 1800/2101 表外与 2026-02-30；无 2024-02-29、1900-01-31、2100-12-31 |

**结论**：kinship 金样本、AC-20 失败三态、注册表、基线完整性可 PASS；
lunar 成功值证据与简报 §二.2 明确要求的 2/29/边界覆盖不足，**补 §六 R1/R2 后可 PASS**。
未发现实现缺陷证据；当前实现输出与 JS 权威一致（实测 2026-11-22 =
农历十月十四 / 丙午年 / 己亥月 / 庚子日 / 生肖马 / 小雪 / 天蝎）。

---

## 二、冻结基线核对

| 项 | 结果 |
| --- | --- |
| kit 子集 diff sha256 | `3a82fc4c…ca51c`：**逐一复现一致**（5 文件按 git 路径序做 `git diff` 后 sha256） |
| 7 个新增文件 sha256 | **全部与简报前缀一致**（见头框） |
| 未被 5 文件子集覆盖的改动 | `test/agent/agent_loop_test.dart`（`90addd3f…`）、`test/agent/kit_tools_test.dart`（`07b06927…`）、`lib/chat/chat_controller.dart`（`f1610c36…`）、`tools/node_golden/README.md`（`77588fc9…`）；四者审查开始/结束哈希一致 |
| **未纳入任何冻结清单的新增测试** | `test/core_logic/kinship_data_test.dart`（`418d87c9…`，6 条，交付称「词表守卫」）→ 流程缺口 T-K8-05 |
| fixture git 状态 | `?? tools/node_golden/fixtures/kinship.json`（新文件，非修改）；重生成证明见 §三 |
| 变异实验后残留 | **0**：17 个相关文件 start/end sha256 全同；kit 子集 diff sha 不变；`git status` kit 范围无新增改动 |

---

## 三、金样本来源、fixture 完整性与 3082 构成

### 3.1 来源（实现侧证据，非交付自述）

- `tools/node_golden/cases/kinship_cases.mjs:51-183` 只写**输入与覆盖循环**；
  每条期望值都是 `resolve(...)` / `chainOfTerm(...)` 的返回值（`:61,71,85,99,117,131,137…`）。
- 导出器 `export_golden.mjs:242-249` 先 `loadL1Module('kinship')`（`:157-168` 加载
  `miniprogram/utils/kit.js`），再调用用例生成器；固定时钟 `withFixedClock` 包裹（本族无时间依赖）。
- 反查用例的 id 集合来自 JS 自身 `kit.KIN_ROLE_CHAINS`（`:171-176`），不是手抄 75 个 id。

### 3.2 fixture 未被手改（强证据）

用导出器同一路径在**内存中**重生成（不写盘）：

```
generateFixture('kinship') → JSON.stringify(fixture, null, 2) + "\n"
sha256 = 5a5b0db7527e2f7c5cf6e3e52b36b108967091b7a5f52aa61a92b6a330157628
磁盘 fixture 同 sha，逐字节 identical = true；cases = 3082，schemaVersion = 1
```

交付的 `/tmp/cc_b8_mut_kit/fixture_before.sha` 与 `fixture_after.sha` 亦均为该哈希。

### 3.3 构成（实测，非表抄）

| 分组 | 条数 | 说明 |
| --- | --- | --- |
| `kinshipResolve` | 3004 | 成功 425；失败 2579 |
| —— `E_KIN_UNSUPPORTED` | 2571 | 含词表外 4 层祖先、无法消费的链等 |
| —— `E_KIN_ATOM` | 6 | 5 个单步非法 + 1 个链中混入 |
| —— `E_KIN_DEPTH` | 1 | `f,f,f,f,f` |
| —— `E_KIN_CHAIN` | 1 | 入参 42（非数组非串） |
| `kinshipChainOfTerm` | 78 | 75 个词表 id + 3 个词表外 id；词表外均返回 `""` |
| **合计** | **3082** | |

链长分布：0 层 3、1 层 41、2 层 433、3 层 2160、4 层 362、5 层 1、
非数组 1、字符串 3。`id` 3082 个全唯一。

### 3.4 覆盖矩阵核对

| 声称 | 实测 | 判定 |
| --- | --- | --- |
| 12 原子 × 3 性别 = 36 | 36（1 层合法） | 成立 |
| 长度 2 全组合 12² × 3 = 432 | 432（另有 1 条 `f,zz`） | 成立 |
| 长度 3 全量 12³ = 1728 | 1728 条唯一链，性别轮转 | 成立 |
| 长度 3 性别轮扫 432 条 | **发出 432，其中 144 条与 ③ 的 `mySex=1` 完全重复**；新增唯一组合仅 288 | **计数口径不成立**（T-K8-04） |
| 长度 4 抽样 120 链 × 3 = 360 | 360（另有 1 条显式 `f,f,f` 补 4 层祖先） | 成立 |
| 边界/失败 16 | 3 空链 + 5 非法原子 + 1 混合 + 1 超深 + 2 四层祖先 + 1 非数组 + 3 字符串 = 16（仅 `kinshipResolve`） | 成立 |
| 反查 78 | 75 + 3 | 成立 |
| **合计 3082** | 3082；**唯一输入 2937，重复 145** | 总数成立，唯一覆盖应记 2937 |

重复来源：③' 每 12 条链重发 3 性别，其中 `mySex=1` 已由 ③ 发过 → 144 条；
长度 4 抽样首链 `f,f,f,f` 的 `mySex=1` 与显式词表外用例重复 → 1 条。
**这 145 条仍会逐值执行（不是假执行），但不应计入新增覆盖分母。**
`kind` 标签上，2571 条 `E_KIN_UNSUPPORTED` 分布在 `normal`/`boundary`；
第三条 golden 用例按 `output.err` 判四个错误码，未依赖 `kind`，因此不影响护栏强度。

---

## 四、Dart golden 与工具级测试

### 4.1 Dart golden（3 条，实跑全绿）

- `kinship_golden_test.dart:21-38` 遍历**全部** fixture cases，无过滤、无 skip；
  `goldenDiff` 对 Map 比较键集合 + 逐键递归（多键/少键都报），List 比长度逐项，
  数值按数值比（`golden_consumer.dart:172-206`）。
- 425 条成功输出**全部 11 键**：`ok, gen, line, sub, sex, ord, termIds,
  reverseIds, reverseOk, chain, mySex`；2579 条失败均为 `{ok:false, err}`。
  → `ids` / `chain` / `reverse` / `err` 全字段成立。
- 多档覆盖充分：`termIds` 长度 1/2/3 = 271/46/108；`reverseIds` 长度 0/1/2/3/4 =
  135/178/92/2/18；`reverseOk=false` 135 条 → 「反查多档/不支持」有金样本。
- 失败信息含 case id + 字段路径，能定位；但不回显输入原文（需按 id 查 fixture）→ T-K8-08（信息）。
- 路由覆盖用例只查「fixture→runners」，未查「runners→fixture」；实际两个 runner 都被用到，无影响。

### 4.2 工具级（17 条，实跑全绿）

已覆盖：ok（查得到/缺省今天/闰月/可复制）、needsInput（格式非法、缺链）、
failed（2026-02-30、1800/2101 表外、超 4 层、词表外、不认识词）。
AC-20 的「表外/不存在日期不猜」由 **状态 + 失败原因 + `card.fields` 为空** 三重断言钉住，
不是只看返回码。

但成功侧存在以下**弱断言/盲区**：

| 项 | 现状 | 影响 |
| --- | --- | --- |
| 农历日 | 只断言 `contains('十月')` | 日号错（十三/十四）不红 |
| 月柱/日柱 | 只断言 `contains('干支')` 与年柱 `丙午` | 月柱/日柱整体错不红（已实证，见 §五 L5） |
| 生肖 | 只断言标签 `生肖` | 生肖值错不红 |
| 节气 | 只断言标签；闰月用例只断言 `contains('闰')` | 节气名/闰月标记错不红 |
| 星座 | 只断言标签 | 星座值错不红 |
| 反查值 | 只断言标签，另用「女/男不同」间接验证 | 单链反向称谓错可能不红（金样本在 L1 层兜底） |
| 工具 `data` 键 | 测试只读 `card`，未断言 `data['module']/['result']` | 数据面契约无护栏（T-K8-07，信息） |

---

## 五、变异实验（4 条台账 + 3 条台账外；逐条备份-还原-sha256）

> 只在工作区临时改；每条用 `cp -p` 备份到 `/tmp/cc_b8_review_testing_b8/backup/`，
> 精确字符串替换（命中数 = 1），跑定向 `flutter test`（单进程），随后无条件还原并比对 sha256。
> 最终 17 个相关文件哈希全部与开工一致，kit 子集 diff sha 不变 → **0 残留**。

| # | 变异 | 目标/行 | 定向用例 | 期望 | 实测 |
| --- | --- | --- | --- | --- | --- |
| M1（台账①） | lunar 表外回落「猜一个」：范围失败改为查 2100-12-31 | `l1_kit_service.dart:723-725` | 工具级 17 条 | 红 | **红 1**：`kit.lunar **表外**（1800/2101）…（TOOL-AC-20）` |
| M3（台账③） | kinship 词表外返回空白成功（termIds 空、chain 空） | `kinship.dart:902-906` | 金样本 + 工具级 | 红 | **红 2**：`kit.kinship **词表外**（4 层祖先）…`；金样本 5/3082 不一致 |
| M4（台账④） | 超深守卫失效（`> kinMaxDepth` → `> 100`） | `kinship.dart:882` | 金样本 + 工具级 | 红 | **红 2**：`kit.kinship **超 4 层**…`；金样本 1/3082（`#2998: $.err actual=E_KIN_UNSUPPORTED expected=E_KIN_DEPTH`） |
| M5（台账⑤） | 注册表漏注册 `KitLunarTool()` | `kit_tools.dart:33` | 注册表 + agent_loop | 红 | **红 5**：总数 37→36、族齐备、在册、只增不改、schema 投影 |
| L4（台账外） | 反查忽略我方性别：`direct` 分支 `sex: me` → `sex: 1` | `kinship.dart:651` | 金样本 | 红 | **红**：金样本 4/3082，`$.reverseIds[0] actual=K.SON expected=K.DAUGHTER` 等 |
| L5（台账外） | lunar 月柱展示错位：`ganzhiMonthIndex % 60` → `(…+1) % 60` | `l1_kit_service.dart:743` | 工具级 17 条 | 红（应有） | **绿 17/17 → 假绿**（T-K8-01 证据） |
| L6（台账外） | 中文词条值改错：`K.ANC_MMM` → `错误称谓` | `kinship_data.dart:36` | 词表守卫 + 工具级 | 红（应有） | **绿 23/23 → 假绿**（T-K8-03 证据） |

台账佐证：检查交付的 `/tmp/cc_b8_mut_kit/run_mutations.py`，其流程为
备份 → 精确替换（命中数必须 1）→ 跑红 → 还原 → sha 一致 → 再跑绿，与台账描述一致；
fixture before/after sha 相同。

---

## 六、问题清单

| 问题ID | 严重度 | 触发条件/证据 | 位置 | 影响 | 建议 |
| --- | --- | --- | --- | --- | --- |
| **T-K8-01** | **重要（补测前置）** | 月柱展示 +1 的变异 **17/17 全绿**；且测试注释写的期望值本身与 JS 权威不符 | `kit_lunar_kinship_tools_test.dart:68-82,123-129`；注释 `:79`；实现 `l1_kit_service.dart:742-750` | `kit.lunar` 的成功字段（农历日/月柱/日柱/生肖/节气/星座）没有逐值护栏；展示层回归可全绿上线 | 按 §七 R1 补精确断言；先订正注释：2026-11-22 实为 **十月十四 / 丙午年 / 己亥月 / 庚子日 / 马 / 小雪 / 天蝎**（JS `lunarFromDate` + `lunar-data.js`；Dart 服务实测同） |
| **T-K8-02** | **重要（补测前置）** | 工具级只测 1800-01-01、2101-01-01（表外）与 2026-02-30；无 2/29、无表内首个/末个有效日 | `kit_lunar_kinship_tools_test.dart:101-109` | 简报 §二.2 明确必核的 `2/29` 与 `1901/2100 边界`未覆盖；服务层误拒 2100-12-31 或 2/29 不会红 | 按 §七 R2 补 3 条成功 + 1 条边界失败 |
| **T-K8-03** | 轻微 | `K.ANC_MMM` 值改错，词表守卫 + 工具级 **23/23 全绿** | `kinship_data_test.dart:47-51`（只验非空/自洽）；`kinship.json` 只含 id 不含中文 | 75 条中文称谓、12 个原子名、4 条错误文案无跨端值护栏（当前实测 75/75、12/12 与 JS 一致，仅是回归保护缺口） | 建议按 §七 R3 从 `miniprogram/i18n/kinship-data.js` 生成值对照；不必改现有 fixture |
| **T-K8-04** | 轻微 | 3082 中 145 条输入重复（144 条来自长度 3 性别轮扫，1 条来自长度 4 `ffff`）；唯一输入 2937 | `kinship_cases.mjs:90-105,107-124,147-154`；README/交付矩阵「432 条」 | 覆盖分母被高估 145；不影响断言强度（重复仍执行） | 报告口径改为「432 发出 / 288 新增唯一」；fixture 冻结，不建议为此重导 |
| **T-K8-05** | 轻微（流程） | `test/core_logic/kinship_data_test.dart`（6 条）不在简报 7 个新增文件 sha256 清单；另有 4 个修改文件不在 5 文件子集 | 文件本身 `418d87c9…` | 冻结基线无法发现该 6 条守卫被后续修改；本席只能自行 start/end 哈希佐证 | 主理人补登记该文件 sha256，并说明其余 4 个修改文件是否故意在子集外 |
| **T-K8-06** | 信息 | 交付「625 基线 / 652 总数」与当前工作区不符：静态声明 **653**，`storage_reload_test` 参数化 10→14，实跑预期 **657**；kit 自身新增 27 条与交付一致；差额 5 来自并发 data-b8 侧测试（`data_center_refresh_test` 16 + `export_feedback_test` 7 = 23，交付记 18） | 全 `cc_helper_app/test` | 652 是交付时快照，当前不可复现；不是 kit 覆盖问题 | 主理人全量跑以实际计数为准；本席未跑全量（简报归主理人） |
| **T-K8-07** | 信息 | 两工具 `data: {'module':'kit','result':copyText}` 未被任何测试断言 | `kit_tools.dart:537-541,663-667` | 若 `data` 键是验收契约，当前无护栏 | 若要守，加 1 条 `result.data['module']/'result'` 断言 |
| **T-K8-08** | 信息 | golden 失败信息含 case id + 字段路径，不含输入原文 | `kinship_golden_test.dart:31-37`；`golden_consumer.dart:172-206` | 3082 条中定位需按 id 查 fixture；可接受但可更直接 | 失败 reason 追加输入摘要（可选） |
| **T-K8-09** | 信息 | 工具层 `chain: []` → needsInput；JS/L1 `kinshipResolve([])` → 自己（金样本 3 条成功） | `kit_tools.dart:616-630`；`kit_lunar_kinship_tools_test.dart:199-206` | 测试一致地钉住了工具层选择，不是自相矛盾；但交付未把该差异与「toString 原型链 bug」并列说明 | 交正确性席/主理人确认产品口径；测试有效性本身无缺陷 |

---

## 七、闭合补测要求（先给清单，避免后续追加无依据门槛）

> 只有 **R1/R2 是签 PASS 的前置**（直接对应简报 §二.2 与 AC-20 的 `kit.lunar` 输出验收）；
> R3–R6 是建议/信息，不构成新的放行门槛。

**R1（必须）lunar 成功值逐值断言**
在 `kit_lunar_kinship_tools_test.dart` 的「查得到」或新增用例中断言 2026-11-22 的完整值：
- 农历 **十月十四**；干支 **丙午年 / 己亥月 / 庚子日**；生肖 **马**；
  节气 **小雪**（下一节气大雪，距 15 天）；星座 **天蝎**。
- 同日把 `:79` 注释从「十月十三（丙午年 乙卯月 丙戌日）」改为上述权威值。
- 期望来源：`miniprogram/utils/lunar.js` 的 `lunarFromDate(2026,11,22)` +
  `miniprogram/i18n/lunar-data.js`；Dart 服务实测已一致。
- 顺带把闰月用例从 `contains('闰')` 改为断言 **闰六月初八**（2025-08-01）。

**R2（必须）lunar 表内边界与 2/29**
- `2024-02-29` → ok，农历 **正月二十**；
- `1900-01-31` → ok，农历 **正月初一**（表首日）；
- `2100-12-31` → ok，农历 **腊月初一**（表末日）；
- `1900-01-30` → failed，失败原因含 `1900-01-31` 与 `2100-12-31`（紧邻下界）；
- 均断言 `status` + 精确 `lunarText`（失败为 `card.fields` 为空）。
- 期望来源：JS `lunarFromDate` 实测（1900-01-30 返回 `E_LUNAR_RANGE`，2100-12-31/2024-02-29 成功）。

**R3（建议）中文词表值对照**：从 `miniprogram/i18n/kinship-data.js` 生成
75 条 `id→中文` + 12 条 `原子→中文` + 4 条错误文案的值 fixture（或快照测试）；
当前实测全部一致，补的是回归护栏。

**R4（报告口径）**：覆盖矩阵把「长度 3 性别轮扫 432」改为「432 发出 / 288 唯一新增」，
并给出唯一输入 2937；fixture 已冻结，不要求重导。

**R5（流程）**：把 `test/core_logic/kinship_data_test.dart`（`418d87c9…`）补进冻结清单；
明确 `agent_loop_test.dart` / `kit_tools_test.dart` / `chat_controller.dart` / `README.md`
是否故意在 kit 子集之外。

**R6（可选）**：工具 `data` 键断言；golden 失败 reason 回显输入；
`chain: []` 的工具层语义确认。

---

## 八、实际执行与未完成项

| 类别 | 内容 |
| --- | --- |
| **静态检查** | 5 文件子集 diff sha256 复现；7 新增文件 sha256；17 相关文件 start/end 哈希；`git status`/diff；fixture 内存重生成逐字节比对；3082 构成与唯一性；Dart/JS 中文表 75/75、原子 12/12 对照；测试声明静态计数（653）与参数化展开（`storage_reload_test` 10→14） |
| **真实执行** | 定向 `flutter test`（单进程）：kinship golden 3、工具级 17、词表守卫 6、注册表 9，共 **35 条全绿**；`storage_reload_test` 14 条用于确认参数化展开；变异 7 条（4 台账 + 3 台账外）逐条跑定向用例并还原 |
| **未完成/受限** | 全量 `flutter test` **NOT-RUN**（简报归主理人）→ 652/657 以主理人实跑为准；设备/AVD **NOT-RUN**（简报禁碰）；未复跑既有 625 基线（只做静态「未削弱」核对）；实现语义正确性交正确性席 |
| **证据分级** | 实现：本席不评（仅引用 JS/Dart 输出作期望来源）；静态：如上；真实执行：上述定向测试与变异，未外推到全量或设备 |

---

## 九、回传要点

- 基线：`3a82fc4c…ca51c` 与 7 个新增文件哈希**全部复现**；变异后 **0 残留**。
- 强项：金样本确由 JS 权威生成且 fixture 与脚本输出逐字节一致；Dart golden 逐值全字段；
  AC-20 失败三态与注册表只增不改均有硬断言；既有测试未被削弱。
- 问题计数：**0 阻断 / 2 重要 / 3 轻微 / 4 信息**。
- 抽验：台账 4 条（M1/M3/M4/M5）全部按台账转红；台账外 3 条探针中
  反查性别探针红，lunar 月柱与中文词条两条**绿**，据此定位两处假绿。
- 盲区：lunar 成功字段值、2/29 与表内边界、中文词表值、工具 `data` 键；
  全量与设备未跑（归主理人/QA）。
- 下一步：补 R1/R2（必须）后可签测试有效性 PASS；R3–R6 为建议/流程。

---

## 十、修复轮定向复核（R1 / R2 / R3）

> 复核对象：修复轮工作区（`l1_kit_service 965ba7df…`、`kit_service 34bddda6…`、
> `kit_tools 20d76cde…`、`kinship_data d93d96d7…`、工具测试 `752e521d…`、
> `kinship-terms` fixture `0f6162a5…`）。每条变异均 `cp -p` 备份 → 精确替换（命中数 1）
> → 定向 `flutter test`（单进程）→ 无条件还原 → sha256 对比；结束 15 个相关文件
> start/end 哈希全同，kit 范围 `git status` 无新增改动，**0 残留**。

| 项 | 结论 | 证据 |
| --- | --- | --- |
| **R1 逐值** | **闭合** | 新增用例 `kit.lunar **逐值断言**（2026-11-22 → 十月十四 / 丙午年 己亥月 庚子日 / 马 / 小雪 / 天蝎）`（`kit_lunar_kinship_tools_test.dart:89-104`）按标签取字段，逐值断言：公历 `2026-11-22`、农历 `十月十四（2026 年）`、干支 `年 丙午 · 月 己亥 · 日 庚子`、生肖 `马`、星座 `天蝎`、节气 `今日节气 · 小雪`、下一节气 `下一个节气 · 大雪（15 天后）`。**变异核验**：`l1_kit_service.dart` 月柱 `+1`（`ganzhiMonthIndex % 60` → `(…+1) % 60`）→ 该用例**红**，期望 `年 丙午 · 月 己亥 · 日 庚子`；还原 sha `965ba7df3420`。 |
| **R2 边界** | **闭合（非空洞）** | 新增用例 `kit.lunar **表内边界 + 2/29**（2024-02-29 / 1900-01-31 / 2100-12-31 / 1900-01-30）`（`:156-182`）：2024-02-29 → `正月二十（2024 年）` ok；1900-01-31 → `正月初一（1900 年）` ok；2100-12-31 → `腊月初一（2100 年）` ok、节气 `所在节气 · 冬至（已过 9 天）`、下一节气含「明年」；1900-01-30 → failed，原因同时含 `1900-01-31` 与 `2100-12-31`、`fields` 为空。**变异核验**：把范围失败改为 `_lunarOf('1900-01-31')`（摘掉范围守卫）→ 该边界用例**红**，且表外用例同步红；还原 sha `965ba7df3420`。 |
| **R3 词表护栏** | **闭合** | `tools/node_golden/cases/kinship-terms_cases.mjs:20-34` 直接遍历 JS `i18n.terms` / `i18n.atoms`；`export_golden.mjs` 新模块 `kinship-terms` 加载 `miniprogram/i18n/kinship-data.js`。fixture 实测 **87 条 = 75 词条 + 12 原子**，内存重生成与磁盘**逐字节一致**（sha `0f6162a5…`）；`kinship_terms_golden_test.dart:20-75` 遍历全部 87 条逐值比对，并钉住 75/12 数量。**变异核验**：`kinship_data.dart` 的 `K.ANC_MMM` 改为「错误称谓」→ 该测试**红**（`kinship-terms/term#15: $.term actual=错误称谓 expected=外曾外祖母`，1/87）；还原 sha `d93d96d7ded7`。 |

**总数与基线**：当前静态测试声明 **661** 条；`storage_reload_test` 参数化 10 条声明跑 14 条（+4）→ **665**，与「新增 8 条」相符：工具级 17→**22**（+5：R1 逐值、R2 边界、老公/老婆、空段忽略、年末节气）、词表金样本 **+3**（新文件），其余文件计数不变。
既有未削弱：本轮无测试删除/无 `skip`；`agent_loop_test`、`kit_tools_test` 哈希与上轮一致；`tool_registry_test` 仅把「六个模块」标签订正为「五个模块」（断言未减）；`kinship_data_test` 的别名断言由「1 词 : 1 原子」放宽为「同一原子可多词」以容纳 `老公/老婆`，仍保留「12 原子全覆盖 + 无重复词」两条约束。本席未复跑全量（定向范围），665 由声明数 + 参数化展开核对，定向 25 条（工具 22 + 词表金样本 3）实跑全绿。

**新假绿**：R1/R2/R3 范围内**无新假绿**（三处变异均按预期转红）。范围外备注两条，不计入本轮闭合：
① P2 新增年首分支（`termPrev.isEmpty` → 「跨年」）仍无断言（测试未用 1 月初日期；`termPrev` 非空与 `termNext` 空两侧已覆盖）；
② R3 只钉 `terms`/`atoms` 值，别名表值仍无全量金样本（本轮新增 `老公/老婆` 有工具断言；`弟弟/妹妹` 等既有别名互换仍不会被现有用例抓到，属既有缺口，非本轮新增）。
