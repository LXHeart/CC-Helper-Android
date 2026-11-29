# REVIEW-S11-7-SECURITY —— 批 11 追加修复片 S11-7 独立安全审查

- 审查人：独立安全审查员（只读源码，不修复）
- 日期：2026-11-29
- 审查对象：gate worktree `/Users/LXH/claude/CC-Helper-Android-s11-7-gate/cc_helper_app`（HEAD `4e40dc11` + 未提交 S11-7 修复片，按现状审）
- 裁决依据：AD-039（主树 `docs/android/history/decisions.md` 末尾）+ AD-007（删除/清空始终确认门）/ AD-011 / AD-012⑬ / AD-037；D-B8-04 缺陷单
- 审查基线快照（审查期间 worktree 被其他实例并发改动，报告以该快照为准，见「附：并发改动提示」）：
  - `lib/agent/tools/expiry_tools.dart` sha1 `7c2962c8…`
  - `lib/agent/tool_executor.dart` sha1 `d108ff18…`
  - `lib/agent/agent_loop.dart` sha1 `ccb62740…`
  - `lib/agent/confirmations.dart` sha1 `3a240b2a…`
  - `lib/agent/json_utils.dart` sha1 `56b56483…`
  - `lib/core_logic/core/core.dart` sha1 `1a00f359…`
  - `test/agent/expiry_category_delete_s11_7_test.dart` sha1 `4f330088…`

## 结论

**发现 5 条：P0×0、P1×2、P2×1、P3×2。**

- **PASS 前提不成立**：AD-039② 把 `expiry.category.delete` 从「非空拒删（天然保险）」改成「置空 N 件物品 + 删类」后，该工具虽已补上确认门，但**确认门的凭证校验存在可自证旁路**（F-01），且**同轮可自证**；审查期间实测复现成功。
- **F-02 为并发编辑引入的重复写入循环**（同一分类下物品被置空两次），当前快照确实存在，属功能性/数据面缺陷，须在合入前清除。
- 其余面（`chat` 来源值注入、披露信息、日志/密钥、网络/权限）**未发现新增风险**，详见「清单核对」。

---

## 发现列表

### F-01 · P1 · `lib/agent/tool_executor.dart:152-162`（配合 `lib/agent/confirmations.dart:81/103-110`、`lib/agent/agent_loop.dart:88-96`）
**新增的 `expiry.category.delete` 确认门可被模型「同一轮自证」绕过：模型先发一次无 `confirmed` 的调用拿到确认单，再在同一轮/同一消息的后续调用里自填 `confirmed:true`，执行器 `confirmations.match` 按「同工具 + 参数一致（忽略 `confirmed`）」命中它自己刚登记的确认单 → 直接放行删除。AD-007「删除/清空**始终**确认门」的语义在 AD-039② 放大破坏面后仍未被真正堵住。**

- 描述：D-B8-04 的修复把凭证从 `args['confirmed']` 收窄为「登记在册的待确认单」，但 `confirmations.match` 的匹配键是 **「同工具 + 同参数（去掉 `confirmed`）」**，而「参数」里**不包含**任何「用户已表态」的标记。因此：
  1. 首次调用（无 `confirmed`）→ 工具返回 `confirmPending` → 执行器 `confirmations.put(...)` 登记确认单（`tool_executor.dart:228-239`）；
  2. 模型在同一 `runToolRound` 的 `calls` 列表里再发一条 `{name: '零食', confirmed: true}`（`agent_loop.dart:88-96` 对 `calls` 逐个执行，**不因上一条是 `confirmPending` 而中止**）→ 执行器 `tool_executor.dart:154-157` 命中自己登记的确认单 → 绑定 `ctx.confirmationId` → 工具 `confirmed == true` → **置空物品 + 删类**。
- 实测证据（探针，仅读代码外的临时测试，已删除，未留在仓库）：
  ```
  PROBE call1=ToolStatus.confirmPending
  PROBE call2=ToolStatus.ok
  PROBE 分类仍在=false
  PROBE 物品cat=[]        // 分类被删、物品已被置空为「未分类」
  ```
  即模型无需任何用户点击即可完成「置空 + 删类」。
- 影响：模型误触发 / 提示注入（用户消息里夹带指令）即可在一轮内完成不可撤销的分类删除 + 批量归类改写；旧语义下非空分类直接拒绝，无此破坏面。物品本身保留（可手动重新归类），但**分类删除不可撤销**。触发面在 LLM 路径（无 key 的规则模式不路由 `expiry.category.delete`，见「清单核对 3」）。
- 根因补充（非本片引入，但本片激活）：`confirmations.match` 的设计假设是「确认单由**用户**点击产生、模型不可能在登记后立刻自行补发同参调用」；`agent_loop.runToolRound` 与 `serial_send_queue._runMessage` 的多轮续跑都不对「本轮已产生 `confirmPending`」做短路，因此该假设不成立。
- 建议（二选一，须落 AD）：
  1. **优先**：在 `agent_loop.runToolRound`（及 `serial_send_queue._runMessage`）里，一旦某轮出现 `result.status == confirmPending`，**本轮/本条消息剩余调用一律不执行**并回填「等待用户确认」——从结构上消除「同轮自证」；同时把确认单登记与「用户动作」绑定（例如确认单仅在 `confirm_accept` 卡片动作 / 规则文字确认路径可用，禁止 `executor.match` 为模型调用自动绑定）。
  2. 或：`ConfirmInfo` 增加一次性令牌，确认单登记时生成，只有控制器 `_confirmAndRun` 携带该令牌；执行器侧不再做 `confirmed` 自动绑定（`tool_executor.dart:154-162` 整段删除），彻底回到 D-B8-04 文档原本的「只有 ctx.confirmationId（控制器注入）算数」。
- 附注：本项同时覆盖 `expiry.delete` / `expiry.handle` / `ledger.delete` / `ledger.clear` / `todo.clear_completed` / `weight.delete` / `notes.delete` / `habit.delete` 等所有 `needsConfirm` 工具（同一执行器路径），并非仅分类删除——本片只是把破坏面从「单条删除」放大到「批量改写 + 删类」，因此按本片 P1 记。

### F-02 · P1 · `lib/agent/tools/expiry_tools.dart:1421-1431`
**置空循环被写了两遍（`for (final record in inCategory)` 连续两次）——同一分类下每件物品被 `update` 两次，且失败中断的中间态与注释/测试登记的「只有置空成功的那件被改」口径不符。**

- 描述：当前快照 1421-1425 与 1427-1431 是**逐字重复**的同一段置空循环（`record.copyWith(categoryId: '', categoryName: '未分类')`）。第一个循环后紧跟注释「④ 再删分类」后又是一个 `for` 循环、再跟注释「③ 再删分类」，注释编号也重复（③/④/③）。判断为并发编辑（正确性修复补确认门时）的合并残留。
- 影响（数据面）：
  1. **写放大**：N 件物品产生 2N 次 `update` → 2N 次 `storage.commit` → 2N 次整库 `jsonEncode` 快照 + 落盘（`storage_service.dart:1527` 每次 `commit` 都 `jsonEncode(getDB())`）。大分类下耗时/IO 翻倍，且延长「确认到执行」的窗口。
  2. **中间态与登记口径不符**：测试 ④（`test/agent/expiry_category_delete_s11_7_test.dart` 的「中途置空失败」用例）注入「第 2 次 `update` 抛错」，期望「只有置空成功的那件被改」。现在第 1 件会被 `update` 两次（第 1 次与第 2 次都是同一件），失败发生在第 2 次 → 断言 `cleared hasLength(1)` 仍碰巧成立，但语义已变成「同一件被改一次后再次被改（且失败）」——测试**未能发现**重复循环，属测试盲区。
  3. 第二次 `update` 用的是同一份 `record`（内存/持久仓储均按 id 覆盖），幂等无害，但**不是**「清物不净 → 仓储拒绝」的意图。
- 建议：删除第二段循环（1427-1431）与重复注释，恢复单循环；并补一条断言「`update` 调用次数 == 物品数」的用例（例如在 `_FailOnNthUpdateRepo` 增加调用计数并在成功用例断言 N），把写放大钉死。

### F-03 · P2 · `lib/agent/tools/expiry_tools.dart:1385-1390`（确认卡披露取自**确认前**快照）
**确认卡披露的 N 与执行时实际置空的 N 可能不一致：`inCategory` 在确认门前读取一次，确认后沿用同一份列表执行；确认与执行之间（用户思考期间）该分类下物品若被其他入口新增/删除，执行结果卡的「N 件物品已保留」与实际改写数量不符。**

- 描述：`inCategory` 在 `tool_executor` 走确认卡的路径上是**同一次 `execute` 调用内**读取的（确认门在同一次 `execute` 内先读后返回 `confirmPending`）；用户点击确认后控制器重新 `execute` 同工具同参数（`chat_controller.dart:_confirmAndRun`），此时**会重新读取** `inCategory`——因此单看控制器路径，确认卡文案与执行是两次独立读取，可能不一致（代码注释 1419-1420 已承认「以执行时实数为准」，但**确认卡上展示给用户看的 N 是第一次读取的**）。
- 影响：披露「N 件物品已保留」可能少报/多报（例如确认卡上说 3 件，实际置空 5 件——用户在此期间经数据中心新增了 2 件到该分类）。属**信息披露准确性**问题，非数据破坏；AD-039② 要求「结果卡披露 N 件物品已保留」，结果卡取的是执行时那次读取（正确），但确认卡（用户据此决策的界面）取的是更早的快照。
- 建议：确认卡文案改为定性（如「分类下的物品会保留、归类改为未分类，数量以执行结果为准」）或标注「当前」，避免用户据陈旧计数决策；若保留计数，可考虑执行前二次校验数量变化并如实提示。

### F-04 · P3 · `docs/android/requirements/agent-tools.md:55`、`lib/agent/data_repositories.dart:18`
**需求文档与仓储端口注释仍写旧语义「有物品的分类拒绝删除并报数量（F-04-AC-04）」「写侧只产生 manual / voice（无 chat 值）」，与 AD-039①② 已实现的语义相反。**

- 描述：AD-039 明确「修订 agent-tools §8」与「『拒绝删除并报数量』过时注释同步修订」，但主树 `docs/android/requirements/agent-tools.md` 第 55 行仍为「有物品的分类拒绝删除并报数量（F-04-AC-04 口径）」，第 122 行仍为「`source` 枚举不新增 `chat` 值」；`lib/agent/data_repositories.dart:18` 头注释仍为「写侧只产生 `manual` / `voice`（agent-tools §8，无 `chat` 值）」。
- 影响：文档/注释与实现相反，后续维护者按注释可能回退 `chat` 白名单或误判分类删除语义；不影响运行行为。属**文档一致性**风险（安全面：误导性安全口径描述可能掩盖真实行为）。
- 建议：本片范围内至少同步 `data_repositories.dart` 头注释；`docs/android/requirements/agent-tools.md` 的 §4/§8 修订归主理人/文档席落账（按 AD-039 裁决）。

### F-05 · P3 · `test/agent/confirm_gate_bypass_test.dart:96-108`
**确认门不变式测试仍固定「六个确认门工具」，未纳入本片新增门的 `expiry.category.delete`（现共 9 个 `needsConfirm` 工具），回归护栏存在缺口。**

- 描述：`confirm_gate_bypass_test.dart` 的「构造层：模型看不见 confirmed」用例硬编码 `specs.length == 6` 与六个工具（`ExpiryDeleteTool` / `ExpiryHandleTool` / `LedgerDeleteTool` / `LedgerClearTool` / `TodoClearCompletedTool` / `WeightDeleteTool`），未包含 `ExpiryCategoryDeleteTool`、`NotesDeleteTool`、`HabitDeleteTool`（现 `needsConfirm: true` 共 9 处）。本片已把分类删除升为破坏性工具，但共享护栏未扩。
- 影响：若未来有人在 `expiry.category.delete` 的 schema 里加回 `confirmed` 属性，或漏挂确认门，这道 D-B8-04 根因直锁**不会**报警。属护栏完备性缺口（F-01 的探针即靠临时用例才发现）。
- 建议：护栏改为**按注册表枚举**（`buildDefaultToolRegistry().tools.where((s) => s.needsConfirm)` 全量断言 schema 无 `confirmed`），避免硬编码计数随工具增减漂移。

---

## 清单核对（6 项）

1. **破坏性工具确认门（重点）**：**部分不成立 → F-01（P1）**。确认门本身已加（`expiry_tools.dart:1395-1417`，`needsConfirm: true` 于 1347，schema 只暴露 `name`、无 `confirmed`），tool 侧判据只认 `ctx.confirmationId`（正确），确认卡 payload 由 `ConfirmFollowUp` 携全参（`confirmationId/question/scope/irreversible`，`agent_loop.dart:260-266` 回填）。**但执行器 `tool_executor.dart:152-162` 的 `confirmations.match` 自动绑定构成同轮自证旁路**（实测复现）。「无确认直删」的纯路径已不存在（模型单发 `confirmed:true` 不带前置待确认单 → 出确认卡，`confirm_gate_bypass_test` 同款已验证），但「一轮两次调用」路径存在。

2. **置空写放大/原子性**：部分成立 → **F-02（P1，重复循环导致 2N 次写）+ F-03（P2，确认卡计数为陈旧快照）**。单次 `update` 的原子性本身 OK（`storage.commit` 快照回滚，`storage_service.dart:1513-1545`）；失败中断留「部分置空 + 分类仍在」的中间态，数据一致（无悬空物品），异常原样抛给执行器转失败卡（`tool_executor.dart:206-214` 文案「数据没写进去，可以再试一次」——该文案在**已部分写入**时略显误导，但因分类未删、物品可重试自愈，可接受；建议随 F-02 一并复核）。**SerialWriteQueue 串行性**：多次 `commit` 各自入队串行执行，无并发交错风险（`queue.dart:80-125`）。

3. **输入校验 / source 注入**：不成立（无风险）。`RecordSource` 新增 `chat` **不可由模型参数伪造**：`source` 不在任何工具的 `jsonSchema.properties` 中（`grep "'source'" lib/agent/tools/*.dart` 无命中），工具从 `ctx.source` 取值（`todo_tools.dart:344` / `ledger_tools.dart:379` / `weight_tools.dart:317` / `notes_tools.dart:317-321`），`ctx.source` 由控制器按**发起通道**接线（`chat_page.dart:330-335`、`chat_controller.dart:411/889/1000/1189`）。`json_utils.validateAgainstSchema` 忽略 schema 外的额外参数（`json_utils.dart:14` 注释 + 137-148 只遍历 properties），因此即便模型硬塞 `args['source']='voice'` 也**不会被工具读取**——防御成立。分类名入参：`name` 仅 `.trim()` 后按名称匹配既有分类（`expiry_tools.dart:1368-1374`），不拼 SQL/路径/正则，无注入面；长度/重名由仓储校验（`persisted_data.dart:709-712`）。

4. **披露信息泄漏**：不成立。确认卡 `scope` 文案与结果卡 `CardDisclosure` 只含**计数**与固定中文（`expiry_tools.dart:1403/1451`），不含物品名/正文/分类外其他数据。计数含已处理/先别提醒（`includeHandled: true`）与 UI 弹窗同基数，属必要范围。

5. **密钥/日志面**：不成立。全量 diff 扫描 `sk-|api[_-]?key|token|secret|password|Bearer` **零命中**；无新增 `print/debugPrint/Logger` 写入路径；`_sourceName`/`_sourceOf` 仅做枚举↔字符串映射，不落日志（`persisted_data.dart:305-319`）。

6. **网络/权限面**：不成立。新增 import 仅 `core_logic/core/core.dart show coreCategoryIsDefault`（纯 Dart 只读判据）；`pubspec.yaml` 仅 `0.2.0+10 → 0.2.0+11`，无依赖增减；无 manifest / 权限变更。

---

## 附：并发改动提示（对主理人的重要提醒）

审查期间 gate worktree **被其他实例并发修改**（`expiry_tools.dart` mtime 从 21:28 到稳定于 22:0x，内容从「无确认门」演变为「已补确认门 + 重复置空循环」；`core.dart` 新增 `coreCategoryIsDefault`；`module_detail_page.dart` 补了 chat 状态胶囊）。本报告以 22:11 快照（sha1 见文首）为准。

- 这意味着**正确性审 `REVIEW-S11-7-CORRECT.md` 的 F-01（确认门缺失 P1）与 F-02（reason 串匹配 P3）、F-03（笔记胶囊缺 chat P3）已在并发修复中被处理**（分别补门、改用 `coreCategoryIsDefault`、补 statusLabel），但**新引入 F-02 重复循环**。
- 合入前请重新跑一次全量门禁与本次 F-01 的自证实测（`agent_loop.runToolRound` 同轮短路），因为并发编辑可能仍在进行。

## 附：实际执行记录

```
# 定向验证（gate worktree 内）
flutter test test/agent/expiry_category_delete_s11_7_test.dart            → 10/10 passed
flutter test test/agent/confirm_gate_bypass_test.dart \
             test/agent/record_source_chat_s11_7_test.dart                → 22/22 passed
# F-01 自证旁路探针（临时用例，运行后已删除，未留仓库文件）
flutter test test/zz_probe_tmp_test.dart → PROBE call1=confirmPending / call2=ok /
             分类仍在=false / 物品cat=[]
```

- 未修改任何代码与测试文件；唯一写入为本报告文件。临时探针 `test/zz_probe_tmp_test.dart` 运行后立即删除（`ls` 确认不存在），未纳入 `git status`。
- 未启动服务栈、未触碰生产或用户真机；仅跑 flutter test（串行，单次进程，已随命令结束释放）。
