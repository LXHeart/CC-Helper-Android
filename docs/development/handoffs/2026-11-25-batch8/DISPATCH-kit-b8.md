# DISPATCH-kit-b8 · 批 8 补齐派发（client-kit-b8 · kit.lunar + kit.kinship）

> 派发：主理人 · 2026-11-25。基线：`12a6591` + 工作区已有 D-B7-02/03 修复（**冻结、勿碰**）。
> 触发：qa-b8-plan 台账 G-01（P1）——`TOOL-AC-20` 的 `kit.lunar` 未注册；
> `agent-tools.md §7` 工具表含 `kit.lunar`/`kit.kinship`，AD-009 确认「kit 纯计算八族纳入首期」；
> 实现侧注释称「已裁定后移」但 `decisions.md` 无对应 AD、`development-plan.md` 未记版本。
> **主理人裁定：本批补齐两族工具，不把已确认范围缩水。** 对应 TOOL-AC-20 纳入批 8 验收。

## 一、角色与边界

- 角色ID：`fused-android-client` · 唯一实例任务名：**client-kit-b8** ·
  交付报告：`docs/development/handoffs/2026-11-25-batch8/DELIVERY-kit-b8.md`。
- 项目根 `/Users/LXH/claude/CC-Helper-Android`；包根 `cc_helper_app/`。
- **允许写**：`cc_helper_app/lib/core_logic/kit/kinship.dart`（新增）、`kinship_data.dart`（新增）、
  `cc_helper_app/lib/agent/l1_kit_service.dart`、`cc_helper_app/lib/agent/tools/kit_tools.dart`、
  `cc_helper_app/lib/agent/tools/tool_registry_impl.dart`、必要的注册/提示词注释文件、
  `cc_helper_app/test/`（新增/扩展测试）、`tools/node_golden/cases/`（新增 kinship 用例模块）
  与 `tools/node_golden/fixtures/`（**只能由导出脚本生成，禁止手改**）、本席报告。
- **禁止改**：`lib/storage/**`、`lib/data_center/**`、`lib/settings/**`、`test/data_center/data_center_refresh_test.dart`、
  `test/settings/export_feedback_test.dart`（这 6 处属 D-B7-02/03 冻结改动，正在被三审）；
  `android/`、`pubspec.yaml`/`pubspec.lock`（禁新依赖）、其他 docs、`miniprogram/`、原型。
- 不 git commit；不碰设备/AVD/MCP；不自行再委派。
- BUG/AC 计数：TOOL-AC-20 = 本批首次实现（非修复轮）。

## 二、工作包 K1 · `kit.lunar`（优先级最高；TOOL-AC-20）

- 权威实现：`miniprogram/utils/lunar.js`（**已移植**到 `lib/core_logic/kit/lunar.dart`，含
  `lunarFromDate(y,m,d)` 与干支/节气/星座/生肖函数——**复用，不重写引擎**）。
- 工具：`kit.lunar`，入参 `{date?: "YYYY-MM-DD"}`（缺省=设备本地今天；用 `lib/agent/date_utils.dart`
  或 `coreToday()` 同源口径，不得自造时钟）。输出：农历日期（含闰月）、干支（年/月/日）、生肖、
  当日/所在节气、星座；结果卡可复制。
- **TOOL-AC-20 硬要求**：表外/不存在日期（如 `2026-02-30`）与引擎范围外（1901–2100 之外）
  → **如实报不支持/日期不存在，不猜、不给近似值**；`date` 格式非法 → `needsInput` 追问而非猜测。
- 与 `kit.dart` 目录项（`KitItem(id:'lunar')`）无冲突；不要改目录数据。

## 三、工作包 K2 · `kit.kinship`

- 权威实现：`miniprogram/utils/kit.js` 的 `KIN_ATOMS` / `KIN_ROLE_CHAINS` / `describe` /
  `reverseDesc` / `termIdsOf` / `kinshipResolve` / `kinshipChainOfTerm`（约 :2956-3425）；
  词表：`miniprogram/i18n/kinship-data.js` 的 `TERMS`（id→中文）+ `KIN_ROLE_CHAINS`。
- **移植方式**：Dart 逐语义移植到 `lib/core_logic/kit/kinship.dart` + `kinship_data.dart`
  （**零中文散落**：中文只在 data 文件；L1 只认 id，与 JS 同口径）。
- **金样本（硬护栏）**：新增 `tools/node_golden/cases/kinship_cases.mjs`，从 JS 权威实现导出
  `fixtures/kinship.json`（覆盖：全部原子单步 × 3 性别；长度 2 全组合；长度 3 抽样/全量；
  长度 4 抽样；空链/非法原子/超深/词表外；反查）。Dart 侧 `test/l1_golden/kinship_golden_test.dart`
  逐值断言（fixture 由脚本生成，禁止手改）。导出命令见该目录 README。
- 工具：`kit.kinship`，入参 `{chain: string[], mySex?: "male"|"female"|"any"}`；
  `chain` 接受**中文步进词**（爸爸/妈妈/哥哥/弟弟/姐姐/妹妹/兄弟/姐妹/丈夫/妻子/儿子/女儿）
  或原子键（f/m/ob/lb/os/ls/xb/xs/h/w/s/d）——映射只一处；输出「我该叫他/她什么」（可能多档）、
  「他/她该叫我什么」、关系链文字；算不了/超 4 层/词表外 → 如实失败（与 JS 错误码同语义），不空白。
- 结果卡可复制；中性语气（无评价）。

## 四、测试与门禁

- 工具级测试：`test/agent/kit_tools_test.dart`（或新增文件）覆盖 lunar/kinship 的
  ok/needsInput/失败/边界；注册表断言更新（35→37；两 id 在册；**既有 33 id 不变**）。
- L1 golden：lunar 既有 golden 不动；kinship 新 golden 逐值过。
- 跑：`flutter test`（全量，记录总数）、`flutter analyze`（0）、
  `dart run tool/check_tokens.dart`、`dart run tool/scan_bare_colors.dart`（守卫双绿）。
- **变异台账 ≥4 条**：①lunar 表外日期回落到「猜一个」→ AC-20 用例红；②kinship 词表外返回空白词 →
  对应用例红；③kinship 超深不报错 → 红；④注册表漏注册 → 注册表用例红。逐条备份/还原/0 残留。
- 报告含：改动清单、工具 schema、golden 生成命令与用例数、AC-20 映射、测试/守卫输出、变异台账、风险。

## 五、完成与停止

- TOOL-AC-20 语义成立且有两族工具 + golden + 工具级测试；全量绿。
- 若 kinship 移植出现**无法用金样本钉住**的分歧（JS 语义模糊）→ 停止并回传具体分歧，由主理人裁定；
  不得自创口径。
- 不触碰 §一 冻结文件；发现必须改 → 停止回传。
