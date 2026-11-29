# REVIEW-S11-7-CORRECT —— 批 11 追加修复片 S11-7 独立正确性审查

- 审查人：独立正确性审查员（只读代码，不修复）
- 日期：2026-11-29
- 审查对象：gate worktree `/Users/LXH/claude/CC-Helper-Android-s11-7-gate/cc_helper_app`（HEAD `4e40dc11` + 未提交 S11-7 修复片，按现状审）
- 裁决依据：AD-039（主树 `docs/android/history/decisions.md` 末尾，未提交）+ AD-007 / AD-011 / AD-012⑬ / AD-037 既有口径
- 定向验证：`flutter test test/agent/record_source_chat_s11_7_test.dart test/agent/expiry_category_delete_s11_7_test.dart` → **18/18 通过**（gate worktree 内实跑，2026-11-29）。其余门禁结果（analyze 0 / 1477 全过 / format / 双守卫 / release 0.2.0+11）按任务口径采信未重跑。

## 结论

**发现 6 条：P1×1、P0×0、P2×0、P3×5。**

AD-039① / ② 的实现语义本身**逐项核对正确**（见「清单核对」）；唯一 P1 是 AD-039② 语义放大后**激活的确认门缺口**（AD-007 既定口径冲突），属本片语义变更的直接后果，建议主理人裁决补门或立豁免 AD。

---

## 发现列表

### F-01 · P1 · `lib/agent/tools/expiry_tools.dart:1362-1419`
**expiry.category.delete 无确认门，AD-039② 把非门控路径从「只能删空类」放大为「置空 N 件物品 + 删类」，与 AD-007「删除/清空始终确认门」及同文件头 TOOL-AC-08 注记冲突。**
- 描述：该工具从批 6 起就未挂 `ConfirmFollowUp`（HEAD 已如此，非本片新增结构），执行器也没有按工具 id 的外部门（`tool_executor.dart` 仅幂等回放 + 工具自挂门）。旧语义下非空分类被拒、门控缺口无实际破坏面；本片按 AD-039② 改为「非默认分类先置空全部物品再删类」后，LLM 一句「删掉零食分类」即**立即**搬移该类全部物品（含已处理/先别提醒）并删除分类，对话路径无任何用户确认；UI 路径（`module_list_page.dart:1131-1233`）则有确认弹窗。AD-007 拍板口径是「删除/清空**始终**确认门」，`expiry.item.delete` / `expiry.handle` 均挂门，本工具是唯一例外且无豁免 AD；`expiry_tools.dart` 文件头第 18 行「删除走**确认门**（TOOL-AC-08）」对本工具不成立。
- 影响：模型误触发 / 用户口误即发生批量归类改写 + 分类删除；物品本身保留（可手动重新归类），但分类删除应用内不可撤销。规则模式（无 key）不路由此工具，暴露面在 LLM 模式。
- 建议：二选一并落 AD——① 给本工具补 `ConfirmFollowUp` 门（问句披露 N 件保留数，对齐 item.delete 模式）；② 主理人裁定「分类删除豁免确认门」并修订 AD-007/agent-tools §4 注记。修复片本身语义实现无误，不阻塞 P3 项合入。

### F-02 · P3 · `lib/agent/tools/expiry_tools.dart:1377-1380`
**默认分类挡板按 L1 中文 reason 串相等匹配（`== '默认分类不可删除'`），文案改动即静默失效。**
- 描述：判据函数 `coreCanDeleteCategory`（`core.dart:1099-1128`）当前返回该文案，挡板行为正确且与仓储 `removeCategory`（`persisted_data.dart:774`）同源；但若 L1 文案微调，挡板会静默不拦，走「先置空 → removeCategory 抛同因错误」路径 → 恰好复现挡板注释里要防的「失败的操作还改了数据」（默认类物品被置空、类还在）。UI 侧用的是另一套独立判据（`_isDefaultCategory` 直读 `def` 标记），两套实现并存。
- 建议：改按结构判（如 `guard['ok'] == false` 且分类存在于库时再区分原因），或 L1 返回结构化 `def` 标志；至少在 `core.dart` 文案处加「勿改，expiry_tools 串匹配依赖」注释。

### F-03 · P3 · `lib/data_center/module_detail_page.dart:1322`
**笔记详情页顶部状态胶囊不映射 chat（列表徽标与「来源」字段都映射了）。**
- 描述：`statusLabel: record.source == 'voice' ? '语音' : null` 为存量行（本片只在其上加注释）；笔记列表徽标 `noteRow`（`data_center_controller.dart:578-582`）chat→「对话」、详情「来源」字段（1332-1339）chat→「对话」，但详情页胶囊 chat 记录不显示（与 manual 同待遇）。行为无功能损害（来源字段为准），但 1321 行新增注释「AD-039①：笔记 source 是自由 String」放在 statusLabel 上方，暗示此处已处理而实际未处理，易误导后续维护。
- 建议：statusLabel 补 `chat → '对话'` 或把注释挪到「来源」字段处。

### F-04 · P3 · `lib/chat/chat_controller.dart:546-557`、`lib/agent/chat_history.dart:30-58`
**ChatEntry.source 不随会话历史持久化，重启后同一条目 source 由 chat 回落默认 manual（当前无可达行为缺陷，属潜伏不一致）。**
- 描述：`ChatHistoryEntry` 无 source 字段，`_loadPage` 恢复条目走 `ChatEntry` 默认 `RecordSource.manual`（`chat_state.dart:55`）。当前无实际影响：① 确认单 registry 纯内存（`confirmations.dart`），`_confirmAndRun` 的 `_find(pending.messageId)?.source` 只在活会话内取值，取到的一定是真实 source；② 失败重试不跨重启（恢复条目一律 `ChatStatus.done`，`retryLatestFailed` 找不到目标）；③ 条目 source 不在聊天 UI 渲染。但「打字轮条目」的 source 在重启前后不一致，若未来确认单持久化或 UI 展示来源，会静默回退 manual（恰是 AD-039① 要消除的值）。
- 建议：登记即可；后续若动确认单持久化，需同步把 source 带进 `ChatHistoryEntry`（可选字段，旧信封缺省 manual）。

### F-05 · P3 · `test/agent/record_source_chat_s11_7_test.dart:88-112`
**用例名写「ledgerValidateEntry 放行 chat」，实际只测了 `ledgerMakeEntry`，`ledgerValidateEntry` 从未被调用。**
- 描述：行为口径本身正确——白名单按设计落在 `ledgerMakeEntry`（`ledger.dart:364-371`），`ledgerValidateEntry`（`ledger.dart:279-304`）不检查 source、只回 ok/err，因此「validate 放行 chat」天然成立无需断言；但用例名宣称的覆盖不存在，读者会误以为 validate 分支被钉住。
- 建议：改名为「ledger：ledgerMakeEntry 放行 chat…」；或补一行 `ledgerValidateEntry(...source:'chat')` 期望 ok 的断言使名实相符。

### F-06 · P3（观察项，非缺陷）· `lib/chat/chat_controller.dart:1164`
**卡片动作/候选回放（`_runTool`）写侧固定 `RecordSource.manual`，即使卡片属于 chat 轮。**
- 描述：AD-039① 字面范围 = 打字轮 chat / 语音轮 voice / 确认回放沿用原条目（`_confirmAndRun` 已按 pending.messageId 条目 source 接线，`chat_controller.dart:1189`）。卡片按钮点选属「界面操作」而非对话轮话术，记 manual 可辩护（与「表单/数据中心仍 manual」同类）。登记备查：若主理人意图是「chat 发起的写全记 chat」，此处需另接线。

---

## 清单核对（7 项全过，佐证要点）

1. **chat 全链路**：`chat_page.dart:336` 打字路径 manual→chat；`chat_controller.dart:411` send 默认参 chat；LLM 路径 `_onToolCalls:998-1000`、规则路径 `_handleRuleMessage:1258`、降级兜底 `:889`、重试 `:465`、确认回放 `:1189` 全部取条目真实 source（manual 仅作条目缺失兜底）；语音路径不经改动——`chat_composer.dart`/`composer_rules.dart`（DraftOrigin 判据）零 diff，onSend 仅 `DraftOrigin.voice → voice` 分支保留。
2. **归一化白名单落点**：ledger 白名单在 `ledgerMakeEntry`（`ledger.dart:364-371`，含 image），`ledgerValidateEntry` 不涉 source——产品码与测试口径一致、行为正确（见 F-05 命名瑕疵）；todo 在 `todoNormalizeSource`（`todo.dart:274-279`），被写路径 `todoMakeTask:527` 与读路径 `:631` 共用；weight 在 `weightMakeRecord`（`weight.dart:349-354`），编辑 `weightEditRecord` 保 source；notes 命令层 `_normSource` 三值（`notes_commands.dart:217-223`），update/edit 均保 `before.source`（:90、:148）。
3. **持久化往返**：`persisted_data.dart:305-318` `_sourceName`/`_sourceOf` 三值对射、完全对称；存量 manual/voice/缺省读入不变（unknown→manual 收敛，不炸不回退）；`ChatEntry.source` 不持久化见 F-04。
4. **详情映射**：`_sourceLabel` 三态 switch（`module_detail_page.dart:1507-1511`），ledger/todo/weight 详情三处「来源」行（:1178/:1209/:1308）同源；notes「来源」字段 chat→对话（:1332-1339）、列表徽标同口径（`data_center_controller.dart:577-582`）——仅 statusLabel 残缺口（F-03）。
5. **expiry.category.delete 新语义**：默认类挡板在置空之前（`expiry_tools.dart:1377-1380`，判据 = removeCategory 同一 L1 函数）；置空走既有 `update` 写 `cat=''`（与 UI `_delete:1209` 逐字同编排；`_ensureCategory` 对空 id 早退不造垃圾分类；到期组不动 → 不误清 ackAt/handledAt/alerted，`persisted_data.dart:661` 判据两侧非 null 才撤位）；计数披露含已处理/先别提醒（includeHandled:true，与 UI 弹窗同基数）、空类无披露行；类名不存在分支「没找到叫…」在前；置空上限 `_scanLimit=100000` 且注释写明读不全由仓储判据兜底；中途失败如实抛、非事务中间态与 UI 同口径登记（测试④钉住）；工具端口（id/schema/askableFields）与 HEAD 逐字一致。**但确认门缺口见 F-01（P1）。**
6. **存量兼容 / weight source 偏差**：weight 的 `source` 字段**有据**——agent-tools §8 明列「ledger/todo/weight 的 source 枚举」，`weightMakeRecord` 本片之前已写 source（本片只扩白名单），storage/weight 金样未钉 'chat' 输入、gate 全过；新测试「旧备份导入」（weight 旧记录含 source:'voice'）经真实读路径验证原样展示，「新导出→再导入」chat 往返无损。旧 JSON（manual/voice/缺省）行为逐键不变。
7. **零断言检查**：两个新测试文件逐用例核对**均有实质断言**（白名单 4 用例断言归一化输出；旧备份/往返断言读回 source 逐域逐条；详情三态用真页泵 + 滚动断言文案；接线 2 用例断言条目 source + 落库 source）；expiry 6 用例断言状态/卡片 reason/披露文本/物品归属/中间态计数；`②b` 断言工具 description 已删旧口径。定向实跑 18/18 通过。`widget_projection_test.dart` 的 `_dayShift→固定日期` 修改**必要且正确**（投影「今天」取注入时钟 2026-11-27，真实时钟 2026-11-29 下 `_dayShift(-2)` 不再落在逾期段，`rows.first.overdue` 会假失败；与批 10 S04-4 habits 钉日修复同一模式）；其余残留 `_dayShift` 用例自洽（items 用例传真实今天、weight 用例只断相对序），不在本片义务内。

## 附：实跑记录

```
cd /Users/LXH/claude/CC-Helper-Android-s11-7-gate/cc_helper_app
flutter test test/agent/record_source_chat_s11_7_test.dart \
             test/agent/expiry_category_delete_s11_7_test.dart
→ 00:04 +18: All tests passed!
```
未改动任何代码与测试文件；本次验证仅上述两个测试文件的单次 dart/flutter test 进程，已随命令结束释放。
