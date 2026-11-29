# REVIEW-S11-7-TESTING —— 批 11 追加修复片 S11-7 独立测试有效性审查

- 审查人：独立测试有效性审查员（只读代码，不改代码/测试）
- 日期：2026-11-29
- 审查对象：gate worktree `/Users/LXH/claude/CC-Helper-Android-s11-7-gate/cc_helper_app`（HEAD `4e40dc11` + 未提交 S11-7 修复片，**按审查时点现状**）
- 裁决依据：主树 `docs/android/history/decisions.md` 末尾 **AD-039①/②**（未提交），AD-011 / AD-012⑬ / AD-037 / AD-007 / D-B8-04 既有口径
- 审查清单：AC→测试去向、断言强度（删除后仍过吗）、种子保真、正常/异常/状态边、Mock 边界、证据对实际版本适用性
- 方法：静态逐用例核对 + 定向实跑（不重跑全量门禁）。**未修改任何业务源码与测试文件**（本报告除外）。

## 0. 基线漂移（必须先读）

审查期间 worktree **被其他实例持续写入**（含正确性审 F-01/F-02/F-03 与安全审 F-02 的修复落盘）。实测时间戳：

| 时刻 | 事件 |
|---|---|
| 21:23 / 21:27 | 两个新测试文件最后落盘（record_source 558 行 / expiry 375 行） |
| 21:27 | `core.dart` 落 `coreCategoryIsDefault`（结构化 `def` 判据，替换中文串匹配） |
| 22:14 | `expiry_tools.dart` 落「并回重复置空循环」修复 |
| 22:24 | `tool_executor.dart` 落「确认单跨消息判据」（安全审 F-01 同轮自证绕过）；`confirm_gate_bypass_test.dart` 改注册表枚举 + 补 Ⓞ 同轮自证 3 例；`tool_executor_test.dart` 补 messageId |

→ 我在 21:40~21:45 读到的 `expiry_tools.dart` **含两段相同置空循环**，22:14 后被修掉。**本报告结论以 22:28 时点快照为准**：

```
lib/agent/tools/expiry_tools.dart          f2fc09b2…f1b3ed
lib/agent/tool_executor.dart               4932ecab…585ffd
lib/core_logic/core/core.dart              f58535bf…866a7
lib/data_center/module_detail_page.dart    62ca6d65…cf8672c
test/agent/expiry_category_delete_s11_7_test.dart  438dd5ab…3eec5
test/agent/record_source_chat_s11_7_test.dart      7862bc06…6cf01
test/agent/confirm_gate_bypass_test.dart   20f88734…bfe52
test/agent/tool_executor_test.dart         b9fd7bc9…e2b99
integration_test/tool_flow_test.dart       62e67797…a672906（== HEAD，未改）
git diff 全量  0ed5e75e…b4a4d7
```

**因此本报告不覆盖 21:40 前那版的两段重复循环缺陷（当时属 P2 写放大，已在 22:14 自愈）**；该缺陷当时**无测试能发现**（见 F-06），这是本轮唯一实质覆盖缺口线索。若主理人需要「修复前基线」的结论，请以 22:28 快照为准，不必回滚。

**门禁数字对不上，必须重跑**：派发单里的「**1477 测试全过**」对应的是**确认门与安全审修复落地前**的构建。实证：`expiry_category_delete_s11_7_test.dart` 21:40 时 6 个用例（①/①b/②/③/④/②b），现 10 个；`confirm_gate_bypass_test.dart` 在 22:24 又补了同轮自证 3 例。当前全量 `flutter test` 实跑 = **1483**。1477 这个数字**不能作为最终快照的通过凭据**——它对应一个已被替换的版本（那一版 `expiry.category.delete` 还没有确认门、含两段重复置空循环、执行器也没有跨消息判据）。建议主理人按最终快照重跑 `analyze 0` + 全量测试 + format + 守卫 + release 后再引用门禁数，勿沿用 1477。

## 结论

**结论：发现 9 条（含 1 条审查期间已闭环）：P1×2、P2×0（原 1 条已修，见 F-02）、P3×7（F-02b/F-03~F-08）。P0×0。**（F-01 集成断言未随口径改；F-09 门禁 1477 对应已被替换的旧快照）

AD-039① / ② 的行为断言**质量总体达标**：两个新测试文件 22 个用例**零零断言**（逐条反问「删掉这段还过吗」均可答「不过」），种子保真问题（仓储 `add` 重生成 id）已在账目详情用例修好并用返回值回读真实 id。两项 P1 都是**证据层而非代码层**：F-01 是既有集成断言未随口径改（该文件默认不执行，红而不响）；F-09 是门禁数字对应已被替换的旧快照。**审查期间 F-02（`needsConfirm` 声明无断言 + 确认门工具枚举未扩）已被其他实例修掉**——`confirm_gate_bypass_test.dart` 改为从注册表枚举 needsConfirm 工具并显式断言含 `expiry.category.delete`（见 §「实时复核」），故不再列为发现。

---

## 发现列表

### F-01 · P1 · `cc_helper_app/integration_test/tool_flow_test.dart:86`
**打字对话轮的集成断言仍钉 `RecordSource.manual`，与 AD-039① 直接冲突；该文件未在本片范围、`flutter test` 默认不跑，故门禁全绿掩盖了这条假绿。**

- 描述：该用例键入 `'记一笔午餐 35'` 后发往对话，断言 `expect(records.first.source, RecordSource.manual, reason: '键盘文本录入记 manual')`。按 AD-039①，键盘对话轮必须落 `chat`；`chat_page.dart:336` 与 `chat_controller.dart:411` 已改为 chat。该断言在**当前实现下会失败**——但它从未被执行。
- 为什么全绿：`package.json` 的 `test:android` = `cd cc_helper_app && flutter test`，默认只扫 `test/`，**不扫 `integration_test/`**；`git diff --quiet -- cc_helper_app/integration_test/` 在 worktree 返回 IDENTICAL_TO_HEAD（主树另有 248 行未提交改动，属其他会话）。所以「1477 全绿」与这条断言无关。
- 危害：这是 AD-039① 唯一覆盖**真实端到端装配**（`CcHelperApp` + 真 composer + 真控制器）的键盘路径断言。它错着不响，等于本片最关键的「发送默认值改动」在所有**执行过的**证据里只有 widget/单元层佐证。
- 建议：把 `test/chat/tool_flow_widget_test.dart:81` 的同一改法（manual→chat）**同步**到 `integration_test/tool_flow_test.dart:86`；并在交接口径里明确「integration_test 是否属于本片验收面」（若属，需真机/模拟器跑一次；若不属，登记为未验，不得计入 1477 全绿的含义）。

### F-02 · P2 · 已修（审查期间闭环，保留记录）
**本席原发现：`expiry.category.delete` 新挂 `needsConfirm: true` 无断言，`confirm_gate_bypass_test.dart` 的「六个确认门工具」枚举未扩。22:24 已被其他实例修复。**

- 原描述：HEAD 确认门工具 8 个 → 本片增至 9 个（`grep -c "needsConfirm: true" lib/` = 9）；`confirm_gate_bypass_test.dart:96` 用例名「**六个**确认门工具」，`specs` 硬编码 6 个且 `expect(specs.length, 6)`，不含 `ExpiryCategoryDeleteTool`。反问「删掉 `needsConfirm: true` 有测试红吗」→ 不会（`needsConfirm` 本身无运行时消费者，纯声明标记）。
- 现状（22:24 后）：用例改为 `buildDefaultToolRegistry().tools.where(spec.needsConfirm)`，并显式 `expect(ids, contains('expiry.category.delete'), reason: 'S11-7 补门工具必须在护栏清单里');`（`confirm_gate_bypass_test.dart:106-114`）。**回退测试**：把本工具的 `needsConfirm: true` 删掉 → 该 `contains` 断言立刻红。缺口已闭合，且改为注册表枚举后不再手抄清单。
- 结论：**P2 已闭环，无需再派**。记录在案以保持本片问题谱系完整（同因问题由两个独立审查席各自发现，按并发规范合并不重复计数）。

### F-02b · P3 · `test/agent/expiry_category_delete_s11_7_test.dart:367-373`
**`expiry.category_delete` 自身的 schema 用例仍未断言 `needsConfirm`（护栏已由 F-02 的注册表枚举覆盖，此条降为「就地自证」的可选补强）。**

- 现状：注册表层已有 `contains('expiry.category.delete')` 兜住声明；本文件 `②c` 只断言「schema 无 confirmed」。若有人把 `needsConfirm` 删掉、同时把注册表断言误删，本文件不会红——但两层同时被误删的概率低。
- 建议（可选）：`expect(const ExpiryCategoryDeleteTool().needsConfirm, isTrue)` 一行。

### F-03 · P3 · `test/agent/expiry_category_delete_s11_7_test.dart:1-23`
**文件头「判据同源说明」仍写 `coreCanDeleteCategory`，实现与用例①已改用 `coreCategoryIsDefault`；注释与断言脱节（会误导后续维护者「改文案会失效」的旧结论）。**

- 描述：21:27 的修复把判据从「中文 reason 串相等匹配」换成结构化 `coreCategoryIsDefault(targetId)`（`expiry_tools.dart:1381`）。测试文件顶部 20-22 行仍称判据 = `coreCanDeleteCategory`；用例① 的注释（165-181 行）也只说「挂一份形状与生产一致的 L1 库」，**未点明它验证的是「def 标志读取」而非「reason 串」**。新函数 `coreCategoryIsDefault` 在 `test/l1_golden/core_runner.dart` 与 `test/core_logic/l1_mirror_test.dart` 里**均无登记**（golden 只映射了 `canDeleteCategory`）。
- 反问法：把 `coreCategoryIsDefault` 改成读 `order` 而非 `def`，有测试会红吗？——会（用例① 的 `def:true` 库 + 用例①b 的 `def:false` 库能兜住 def 判据）。所以**行为有覆盖**，问题纯在注释与 L1 镜像登记口径。
- 建议：文件头判据说明改为 `coreCategoryIsDefault`；若 L1 新增只读函数属金样本义务面，在 `core_runner.dart` 补一条映射（它与 `canDeleteCategory` 不同函数，现有 golden 覆盖不到它）。

### F-04 · P3 · `test/agent/expiry_category_delete_s11_7_test.dart`（缺用例）
**`expiry.category.delete` 分支矩阵缺两支：类名不存在（`没找到叫「…」`）、以及「确认前/后分类内容变化」的披露口径。**

- 任务清单要求逐支核对「默认类拒 / 非空置空披露 / 空类直删 / 类不存在」。前三支有（①/③/②），**类不存在无测试**（`expiry_tools.dart:1374` 的 `没找到叫「$name」的分类。` 分支零覆盖；`grep -rn "没找到叫" test/` 为空）。
- 另一支：实现注释明确「确认到执行之间分类内容可能变化，这里以执行时实数为准」（`expiry_tools.dart:1419-1420`），即 `⓪` 时披露 2 件、`⓪c` 重入时可能已变 1 件。**无测试钉住「重入时按执行时实数披露」**（`⓪`/`⓪c` 用同一份未变数据，无法区分「取确认时快照」与「取执行时实数」）。
- 反问法：把 `inCategory` 的取值改成「确认单签发时的快照」（比如把 count 塞进 confirmationId 解析），现有测试会红吗？——不会。
- 建议：补 ① `delete('不存在的类')` → `failed` + `没找到叫「不存在的类」的分类。`；② 在 `⓪c` 里于确认前再删掉一件物品，断言重入后的 disclosures 数量 = 执行时实数而非 2。

### F-05 · P3 · `test/agent/record_source_chat_s11_7_test.dart:88`
**用例名宣称「ledgerMakeEntry 放行 chat…白名单在 make 而非 validate」已修正（上轮 F-05 的命名问题已解决），但 `ledgerValidateEntry` 对 chat 的放行仍未被任何断言触及——名字诚实了，覆盖仍缺一格。**

- 描述：命名已改为「白名单在 make 而非 validate」，与实现一致（正确性审 F-05 已闭环）。但 AD-039① 的实际写路径是 `PersistedLedgerRepository.add` → `ledgerMakeEntry`（已验证），`ledgerValidateEntry` 不检查 source。若将来有人把白名单挪进 validate 并写错，现有用例不会红（它们只调 make）。
- 危害：低。属「补一格更稳」而非缺陷。
- 建议：可选补一行 `ledgerValidateEntry({...source:'chat'})` 期望 `ok`，或在注释里写明「validate 不涉 source，故不测」。

### F-06 · P3 · `test/agent/expiry_category_delete_s11_7_test.dart`（写放大无守）
**置空循环无「调用次数」断言——22:14 那版两段重复循环（2N 次 update + 2N 次快照落盘）在测试下完全不可见。**

- 描述：`expiry` 测试的 `_FailOnNthUpdateRepo._calls` 只用于「第 N 次抛错」，**从不断言总调用次数**。所以「置空跑两遍」这类写放大（安全审 F-02 已修）在本测试里是绿。用例③ 只断言最终 3 件都置空、`after` 长度 3——两遍与一遍结果相同。
- 反问法：把 `for (final record in inCategory)` 复制成两段（22:14 前的真实状态），有测试会红吗？——不会。
- 建议：在用例③ 用可计数的仓储子类断言 `updateCalls == 3`（而非 6）；一句话即可把「写放大」变成可回归项。

### F-07 · P3 · `test/agent/record_source_chat_s11_7_test.dart:391-418`
**笔记详情用例改为 `findsNWidgets(2)`（statusLabel 徽标 + 「来源」行各一处），这是本片 F-03 修复后的正确期望；但断言不再区分「哪两处」，若将来第三处出现「对话」会假失败、若其中一处回退为「手动」而另一处仍在仍会……不会红。**

- 描述：`expect(find.text('对话'), findsNWidgets(2))` 只数总量。把「来源」字段改回 `'手动'`、只留 statusLabel 一处「对话」——总数变 1，会红（这条没问题）。但若把「来源」行与 statusLabel 都换成某个不含「对话」的第三态而别处（如 guideDraft 文案、页脚提示）恰好含「对话」，可能凑巧补到 2。这是 `findsNWidgets` 的通病，非本片独有。
- 反问法：把「来源」字段的 chat 分支改成 `'手动'` → 总数为 1 → 红 ✓；把 statusLabel 的 chat 分支删掉 → 总数为 1 → 红 ✓。**两条关键回退都能抓住**，故降为 P3。
- 建议：若想更严，可 `expect(find.widgetWithText(DataCenterFieldTile, '对话'), findsOneWidget)` 把「来源」行单独钉住（需确认该 widget 可 find）。

### F-08 · P3 · `test/agent/record_source_chat_s11_7_test.dart`（域不对称）
**「来源字段族 chat 往返」在 ledger/todo/weight/notes 四域均有，但**详情页「来源」行 chat 只在 ledger 钉住**；todo / weight 详情的 `_sourceLabel(chat)` 无 widget 断言，仅由 `_sourceLabel` 是同一 switch 间接覆盖。**

- 描述：详情三态用例只泵了 `DataCenterModule.ledger`（chat/voice/manual）与 `DataCenterModule.notes`（chat）。`_todoDetail` / `_weightDetail` 也调同一 `_sourceLabel`（`module_detail_page.dart:1209/1308`），逻辑同源所以**风险低**；但若有人把其中一个改成独立分支（不调 `_sourceLabel`），无测试会红。
- 另：`expiry` 物品**无 source 字段**（`persisted_data.dart:597-610` 的 item 键集无 source；`core.dart` items 亦无），所以任务清单里「expiry 物品 chat 值往返」**实际不适用**（N/A 有据），这点应在覆盖台账里写明「expiry 域无 source 字段族」，避免被当成漏测。
- 建议：可选在账目三态用例旁加一个 weight 或 todo 的 chat→对话 断言（一行 pump 复用 `_pumpDetail`）；并在本片覆盖说明里显式登记「expiry 无 source = N/A 有据」。

### F-09 · P1 · 门禁证据 · `docs/testing/cycles/2026-11-28-batch11/DELIVERY.md` 引用面
**「1477 全过」对应的是确认门落地前的旧快照；当前快照实跑 1481。以旧数字作为本片门禁凭据属证据对版本不适用（假绿）。**

- 描述：见 §0 实证。21:40 时 `expiry_category_delete_s11_7_test.dart` = 6 例，22:22 时 = 10 例（+⓪/⓪b/⓪c/②c）。全量实跑 1481 通过。因此「1477 全过」既非当前数量、也不覆盖确认门这一本轮最大语义新增（它恰好是本片相对 HEAD 最危险的一处改动）。
- 反问法：若确认门的 4 个用例有 1 个写错（例如 `⓪` 断言了 confirmPending 但实际没登记 `followUp`），1477 这个数字能发现吗？——不能，它根本不包含这些用例。
- 危害：门禁数字被当作「本片已验」的证据引用，但数字对应一个语义不同的版本。这不是代码缺陷，是**审查证据链的假绿**，属测试有效性问题。
- 建议：主理人按 22:22 快照（或后续最终快照）重跑 `flutter analyze` + `flutter test` + `dart format` 校验 + 双守卫 + `release`，用真实数字替换 1477；并在 DELIVERY 注明「门禁数对应 commit/diff 哈希」。

---

## 已核对通过项（不列为发现，供裁决参考）

**① 断言强度（逐用例反问）**：`record_source_chat_s11_7_test.dart` 12 用例 + `expiry_category_delete_s11_7_test.dart` 10 用例，**零零断言、零「只断调用序列」**。均为行为断言（归一化输出 / 读回 source / 卡片披露文本 / 物品归属 / 中间态计数 / 确认卡字段），未出现「mock 交互序列 = 覆盖」的替代品。白名单类用例（todo/ledger/weight/notes）都同时钉了「放行 chat」与「集外 → manual」两侧，可反向验证。

**② 种子保真**：账目详情用例已修——`services.ledger.add` 传入 `id:'led_chat'` 但用**返回值** `chatRec.id` 去泵页（`record_source_chat_s11_7_test.dart:353`），注释明写「add 会归一化并重新生成 id，页面按返回值回读真实 id（探针实证：传入 id 不保真）」。核对实现：`InMemoryLedgerRepository.add` 只在 `record.id.isEmpty` 时重生成，**非空 id 原样保留**（`in_memory_data.dart:102-118`）——所以本用例实际传入的是**保留的** `led_chat`，但**断言用返回值**，将来内存仓储改成「总是重生成」也不会假绿。✅
    - 同类排查：`record_source_chat_s11_7_test.dart:258-335`（往返用例）用 `id:''` 交给 add 生成，再 `list()` 读回——不假设传入 id 保真 ✅。todo/weight/notes 的往返同样走 `list()`/`loadState()` 读回，不依赖传入 id ✅。
    - `expiry_category_delete` 种子（`_seed`）用 `id:''` + 仓储生成，`find('E1')`/按 name 查找——不假设保真 ✅。

**③ 覆盖缺口逐项**：
- chat 白名单拒绝非法值 → 已测（todo `'weird'`/`''`/`null`、ledger `'weird'`/缺字段、weight `'weird'`、notes `'weird'`/`null`，均断言收敛 manual）。
- voice 轮不回归 → 已测两层：`record_source_chat_s11_7_test.dart:498-518`（send(source:voice) → 条目+落库 voice）+ `voice_composer_widget_test.dart:536/595/737`（语音/部分编辑/覆盖重录仍 voice）。
- weight/notes chat 往返 → 已测（`record_source_chat_s11_7_test.dart:287-334`）。expiry 物品 chat 往返 → **N/A 有据**（物品无 source 字段，见 F-08）。
- 详情页 voice→语音、manual→手动 → 已测（`record_source_chat_s11_7_test.dart:359-389`，ledger 详情的 voice 与 manual 两态各自泵页 + 滚动断言）。
- expiry_category_delete 分支矩阵 → 默认类拒（①）/非空置空披露（③）/空类直删（②）/确认门（⓪/⓪b/⓪c）/中途失败（④）/schema 无 confirmed（②c）**均有**；缺「类不存在」与「执行时实数披露」（F-04）。

**④ 改动回归面**：
- `tool_flow_widget_test.dart:81`：manual→chat，**属实现口径变更的正确同步**（AD-039① 明文），非放宽迁就——断言仍是 `records.first.source == chat` 的精确等值，且同用例其余断言（金额/分类/卡片）未动。
- `voice_composer_widget_test.dart:598/646/701`：三处 manual→chat 同为口径同步；关键的是**语音侧三条断言（536/595/737）保持 voice 未放宽**，说明「打字与语音互斥/部分编辑不改标」的原有回归力仍在。
- `widget_projection_test.dart:562-581`（A4 日期锚定）：**修复正确且必要**。锚的是 **projection 注入 now**（`_compute(..., '2026-11-27 10:00:00')` → `computeWidgetProjection` 里 `dateKey = todayIso(now)`，`widget_projection_compute.dart:154/224`），**不是 `DateTime.now()`**。原用 `_dayShift(-2)`（真实时钟）→ 真实今天 2026-11-29 时 `-2` 落 11-27，与投影「今天」的逾期判定打架 → 假失败。改为固定 `2026-11-30/25/26/27` 后，排序期望 `t-c,t-d,t-e,t-a,t-b` 与注入的 11-27 自洽。**未引入新的真实时钟脆弱点**（该用例已无 `_dayShift/_todayIso`）。同文件其余 `_dayShift` 用例：items 用例传真实今天（`_todayIso()`）自洽；weight 用例只断相对序（+0.5/-0.5）不依赖绝对日。✅

**⑤ 集成测试与主树关系**：worktree 的 `integration_test/` 与 HEAD **完全相同**（`git diff --quiet` 返回 0）；主树另有 chat_flow_test +60 / tool_flow_test +194 行的未提交改动，**属其他会话**（非本片范围）。本片的 manual→chat 口径变更**未传播**到 worktree 的集成层 → 见 F-01。

**⑥ 1477 全绿的有效性抽查**：随实现改期望的只有 `tool_flow_widget_test`（1 行）、`voice_composer_widget_test`（3 处）、`widget_projection_test`（1 用例）三处，均属 AD-039① 明文口径或纯测试自洽修复，**未见「把断言放宽到能过」**（都是等值/精确文本换新值，非改 `contains`/删断言）。反向抽查：`tool_executor_test.dart:509`「键盘文本录入落库记 manual」——该处 `ctx()` 默认 `RecordSource.manual`（工具层上下文默认值，**未随 send 默认值改**，`ToolContext.source` 默认仍 manual），用例走 `executor.execute` 直调工具、不经 `send`，**语义仍成立**，不是假绿。但用例名在 AD-039① 之后易被误读为「对话键盘 = manual」，建议加注「工具层 ctx 默认值，非对话通道」。实测：`flutter test` 全量 **1483 通过**（22:28 快照）；定向 `expiry_category_delete + record_source_chat` **22/22**；`tool_flow_widget + voice_composer + widget_projection + confirm_gate_bypass + notes_tools` **80/80**（22:28 复核 44/44 亦过）。

**⑦ Mock 边界**：
- `_sessionOver(FakeRawStore)` 走**真实** `StorageService` / `StorageSession` / `buildPersistedToolServices`（真信封读路径），不是桩 → 旧备份导入/往返用例的「导入」等价性成立（文件头 17-20 行已如实说明「按三键还原 + 真实读路径」，与实现核对一致：`exportBackup` 输出 `payload` 顶层 + `todo`/`notes` 两键，测试按 `StorageKeys.main/todo/notes` 写回，映射正确）。
- `_FailOnNthUpdateRepo` 只覆写 `update` 抛错，其余继承内存仓储 → 故障注入边界清晰，且用例④ 同时断言「分类还在 / 只 1 件被改 / 2 件原样」，**没有**用注入态冒充用户操作。
- 详情页用例用**真** `ModuleDetailPage` + 真 `StorageSession` 读盘，非构造桩 → 「来源」行是真实渲染断言。
- `record_source_chat` ④ 接线用例用 `InMemoryLedgerRepository` + 真 `chatControllerProvider` 规则路径（零网络），模拟「无 key 规则模式」；LLM 模式发送默认值由 `voice_composer_widget_test`（ScriptedLlmClient）覆盖 → 两通道都有，非只测一条。

**⑧ 证据对实际版本适用性**：本片设备证据 `device-s11-7-source-chat.png` / `device-s11-7-category-delete-confirm.png` 属主树产物，其构建是否含本片最终代码（尤其 22:14 的循环并回、21:27 的判据替换）**未经我核实**；若设备截图取自修复前构建，则「确认门 + 披露」的现物证据需按最终快照重取。此项**转主理人/QA 核定**（超出只读测试审查可证范围），不擅自判定为有效或无效。

---

## 实跑记录（2026-11-29 22:28 CST，gate worktree）

```
cd /Users/LXH/claude/CC-Helper-Android-s11-7-gate/cc_helper_app
flutter test test/agent/expiry_category_delete_s11_7_test.dart \
             test/agent/record_source_chat_s11_7_test.dart        → 22/22 passed
flutter test test/chat/tool_flow_widget_test.dart \
             test/chat/voice_composer_widget_test.dart \
             test/widgets/widget_projection_test.dart \
             test/agent/confirm_gate_bypass_test.dart \
             test/agent/notes_tools_test.dart                     → 80/80 passed
flutter test（全量 test/）                                        → 1483 passed
```
`integration_test/` 未执行（需设备/模拟器；本席未获授权起步 AVD，非本片任务范围）。
补充说明：`test:android` 脚本为 `cd cc_helper_app && flutter test`，只扫 `test/`——**这就是 F-01 假绿的结构性原因**（`integration_test/tool_flow_test.dart:86` 的 manual 断言从未进入「全绿」统计）。

## 实时复核（审查期间其他实例的落盘，非本席修复）

| 时刻 | 落盘内容 | 对本报告的影响 |
|---|---|---|
| 21:27 | `coreCategoryIsDefault` 替换中文串判据 | F-03 注释同步缺口成立（代码正确、注释过期） |
| 22:14 | 并回重复置空循环 | 该 P2 写放大自愈；F-06（无调用次数断言）仍成立，是它当初未被测试发现的原因 |
| 22:24 | 执行器「确认单跨消息」判据 + `confirm_gate_bypass_test` 注册表枚举 + 同轮自证 3 例 | **F-02 闭环**（降为 F-02b 可选补强）；新增的同轮自证用例经我实跑 44/44 通过，断言为行为态（`second.status == confirmPending` + 数据未动 + 确认单被重登记），**不是**只断调用序列 |

对新增同轮自证用例的独立评价（任务要求核「新测试是否钉行为而非实现细节」）：`同轮自证（category.delete）` 用例断言「同消息重发 → confirmPending + 数据未动」，**行为正确且是安全面的关键回归**；`跨消息 + 同目标 → ok + 数据已删 + 确认单被消费` 亦为行为断言。唯一可挑的是它依赖 `_ctx(messageId:)` 参数化（`tool_executor_test.dart` 同步补了 `messageId: 'm0'` 默认与 `m10` 覆盖），若将来 `ToolContext.messageId` 语义变化会连带调整——属可接受的耦合。

## 未完成 / 受阻

- 基线在审查期间持续变动（见 §0）：**无法给出「冻结基线盲审」声明**，本次属「随写随读」的持续复核。若需冻结基线结论，请在 22:22 快照上加锁后重新派审。
- 设备截图对应构建版本未核实（§⑦-⑧），转主理人。
- `integration_test/` 未跑（无设备），F-01 的「当前会红」为静态推断（实现已改 chat、断言仍 manual，逻辑上必红），未实跑取证。

## 未做的事（遵守只读边界）

未修改任何业务源码与测试文件；未改 AD/需求/AC 文档；未触碰主树未提交改动；报告仅本文件。
