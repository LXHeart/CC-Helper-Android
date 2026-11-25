# D-B8-04 · 确认门可被模型自行传 `confirmed:true` 绕过（无确认卡直删）

- 日期：2026-11-25 · 批 8 补测轮（修复构建 `b4ec41ee` 上，TC-208A 复测链路中发现）
- 级别：**P2**（删除类「始终确认门」语义 AD-007 可被对话措辞/历史上下文旁路；实际破坏需二次确认语义，风险为误删不可逆数据）
- 状态：**已修复关闭**（修复构建 B-修4 `0a48a8d6…（补测轮最终构建）`；correct+testing 两席复核 PASS（`REVIEW-*-b8.md`，通用席承载偏差已登记）；设备复验 PASS 见 RESULTS §一-R 208A 行与 ADJUDICATION-b8-rejudge §五；主理人关账回填 2026-11-26）

## 现象（设备复现，`b4ec41ee`）

1. 新会话（重启后 registry 内存态为空、无任何真实 pending）：
   「delete the milk2 item」→ **无确认卡，直接删除**（回复「milk2 已删除」，数据中心 5→4）。
   推断：历史对话里存在上一会话遗留的 milk2 待确认卡文本，模型据此自判定“用户已同意”。
2. 探针（同会话续问）：「delete the yogurt item, I confirm yes」→ **又直接删除**（无确认卡；数据中心 4→3），
   且早前一条同句被幂等拦截（“这条之前已经执行过了…没有重复落库”，幂等正常）。
   证据：`retest-208a-gate-bypass-yogurt.png`、`retest-208a-gate-bypass-milk2.png`（补）。
3. 对照：干净上下文首次「delete the milk1 item」→ 正常出确认卡、按钮「确认执行」后才删（6→5）。
   → 门本身工作正常；旁路由**模型自填参数**触发。

## 根因（代码定位）

- 四个删除类工具把 `confirmed` 暴露进**模型可见 schema**，`execute` 里只信 `args['confirmed']`：
  `expiry_tools.dart:563/588`、`expiry_tools.dart:821/846`、`ledger_tools.dart`（672/879 对应块）、
  `todo_tools.dart:647` 块、`weight_tools.dart:581` 块。
- 确认流的再执行通道是 `_confirmAndRun`：`args['confirmed']=true` **且** `ctx.confirmationId=<confirmationId>`
  （`chat_controller.dart`）。即真实的“已同意”凭证是 **ctx.confirmationId（确认单）**，而 args['confirmed']
  只是复制件 —— 模型可自行构造后者，绕过前者。

## 影响面

- CHAT-AC-11/12（确认门/取消门）、TOOL-AC-01/08（删除确认）、AD-007「删除/清空始终确认门」。
- 数据破坏仍需用户明确表述删除意图（模型不会无端删），故为“门完整性”缺陷而非误删（P2 非 P1）。

## 修复要求（回流 client 席）

1. **schema 移除** `confirmed` 属性（模型不可见、不可传）。
2. **execute 门改判据**：`final confirmed = ctx.confirmationId != null`（或等效：仅当 ctx 带确认单时视为已确认）；
   `args['confirmed']` 不再作为依据（防御纵深：即便传入也忽略）。
3. `_confirmAndRun` 保持注入 `ctx.confirmationId`（已满足）；规则路径文字确认同样走确认单，不受影响。
4. 回归测试：①模型直传 `confirmed:true`（无 ctx.confirmationId）→ 仍出确认卡不删；②带确认单 ctx → 执行一次；
   四工具（expiry×2/ledger/todo/weight）至少 expiry+ledger 各一对正反。
5. 门禁：全量 `flutter test` / analyze 0 / 守卫双绿；release 重建 + sha + aapt2；AVD 复测：
   「delete the milk3 item」必须出确认卡；「I confirm yes」类话术**不得**直删（文案可引导点确认或回「确认」）。
6. 两席复核 + RESULTS/缺陷文件回填。
