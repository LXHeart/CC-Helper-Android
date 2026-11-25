# DISPATCH-review-kit-b8 · 批 8 kit 补齐两席审查（只读 · 独立上下文）

> 派发：主理人 · 2026-11-25。对象：AD-016 / TOOL-AC-20 的 `kit.lunar` + `kit.kinship` 补齐。
> 基线：`12a6591` + D-B7-02/03 修复 + 本补齐。**kit 子集 diff sha256 = `3a82fc4c…ca51c`**
> （5 个修改文件）；新增文件 sha256：`kinship.dart 269eb37c…`、`kinship_data.dart dad85618…`、
> `kit_lunar_kinship_tools_test.dart 8de0928d…`、`kinship_golden_test.dart 4df6bfee…`、
> `kinship_runner.dart d67fad28…`、`kinship_cases.mjs 2e6c506b…`、`kinship.json 5a5b0db7…`。
> 审查开始与结束各核一次（新增文件与子集 diff 应不变；全仓 diff 含 data-b8/docs 属正常）。
> 实现交付：`docs/development/handoffs/2026-11-25-batch8/DELIVERY-kit-b8.md`（**不采信其结论**）。

## 共同边界

- 可写：仅本席报告。业务源码/测试/fixture/其他 docs 只读；**fixture 不得手改**。
- 不 git commit、不碰设备、不自行再委派；允许定向 `flutter test <单文件>`（≤1 进程）。
- 结论须指到文件:行 / 用例名 / JS 权威行号；不确定的项标「需补证」，不猜。

## 一、正确性审查（通用代理承载 · 报告 REVIEW-correct-kit-b8.md）

必核：
1. **lunar**：是否复用 `lib/core_logic/kit/lunar.dart` 既有引擎（不得重写/复制）；日期解析
   （`YYYY-MM-DD`、本地今天口径、闰年 2/29）；范围外（<1901 / >2100）与不存在日期（2/30）
   **如实失败不猜**；输出字段（农历含闰月、干支年月日、生肖、节气、星座）与引擎语义一致；
   `needsInput` 只在缺参/格式非法时；结果卡可复制。
2. **kinship**：与 `miniprogram/utils/kit.js`（`KIN_ATOMS`/`KIN_ROLE_CHAINS`/`describe`/
   `reverseDesc`/`termIdsOf`/`kinshipResolve`）逐语义对照——空链、`self`、长度 1~4、
   超 4 层、非法原子、词表缺失（4 层祖先）、反查多档、性别（男/女/不限）语义；
   **词表外不得渲染空白**（与 JS 同错误码）；中文只在 data 文件（L1 零中文散落）。
3. **工具层**：schema/description/`askableFields`；入参中文步进词→原子键映射唯一；
   失败/needsInput 的卡片语义；结果 data 键；注册表 37 项且既有 35 id 不变；
   `KitTools.specs()` 与 `tool_registry_impl` 注释/计数同步；prompts 是否需要更新。
4. 是否误改冻结文件（storage/data_center/settings 的 D-B7 修复、android、pubspec）——
   以 `git status`/diff 核；是否引入新依赖（应无）。

## 二、测试有效性审查（fused-android-review-testing · 报告 REVIEW-testing-kit-b8.md）

必核：
1. **金样本来源**：`tools/node_golden/cases/kinship_cases.mjs` 是否直接调用 JS 权威实现生成
   （不是手写期望/不是跑 Dart 反录）；`fixtures/kinship.json` 是否由导出脚本生成且未被手改
   （核导出命令、fixture git 状态、与脚本输出一致性）。
2. **覆盖**：原子单步×3 性别；长度 2 全组合；长度 3/4 抽样；空链/非法原子/超深/词表外；
   反查多档；lunar 的 1901/2100 边界、闰月、2/29、2/30、格式非法。数量与抽样理由是否成立。
3. **Dart golden** 是否逐值断言（ids/chain/reverse/err 全字段），失败时能指到具体输入。
4. **工具级测试**是否覆盖 ok/needsInput/failed 与 AC-20 的「表外日期不猜」；是否有「删掉实现仍绿」的用例。
5. **变异台账抽验 ≥3 条 + ≥1 条台账外探针**（备份→变异→跑定向→必须红→还原→sha256/diff 校验，0 残留）；
   重点：lunar 表外回落到猜值、kinship 词表外空白、超深不报错、注册表漏注册。
6. 既有 625 基线是否被削弱；全量总数是否与新增相符。

## 三、回传

每席：报告路径 + ≤200 字摘要（结论/问题分级计数/阻断项）。发现阻断项立即回传。
