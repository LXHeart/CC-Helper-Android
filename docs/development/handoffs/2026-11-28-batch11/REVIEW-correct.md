# 批 11 独立正确性审查（挑得细 · correctness reviewer）

- 审查对象：基线 `24a6b930` → 当前工作区全部改动（`git diff 24a6b930 -- cc_helper_app`，27 文件 + 4 个未跟踪新文件）。
- 审查方式：只读代码与测试，静态审读 + 全仓 grep 复核；未跑 flutter test/analyze/build（主理人门禁已过：analyze 0 / 1459 全绿 / release 0.2.0+10 构建过）。
- 审查日期：2026-11-28。

## 结论

**PASS —— 未发现 P1/P2 阻断缺陷；发现 4 条 P3（建议项）**。六片（S11-1~S11-6）与主理人补修的实现均与裁决口径一致，关键边界全部有测试钉住。P3 主要是 5→15 秒口径清扫后残留的旧注释（与相邻代码直接矛盾的一处建议顺手修掉）。

---

## 逐片核对结果（先给核过即安心的部分）

### S11-1 截止时槽宽 60s→180s：三处一致，PASS

- **planner**（`lib/notify/reminder_planner.dart:513-514`）：`kAtDeadlineSlotMs = 180 * 1000`，唯一槽宽定义；全仓 grep 无第二处 60 秒槽残留（`60000` 命中均为时区偏移/提前量换算，与槽无关）。
- **开闭区间**：`ReminderPlan.isPublishableAt`（reminder_planner.dart:282-283）为 `nowMs >= S && nowMs < E` —— 半开 `[S, S+180s)`：S+179.999s 含、S+180s 拒。正确。
- **preview 文案**（`lib/notify/reminder_preview.dart:312`）：「只在截止后三分钟内尝试（[截止, 截止+3 分钟)」与 180s 一致；`todo_reminder_preview_test.dart` 与 `reminder_preview_test.dart` 双侧钉文案。
- **publish gate 测试**（`test/notify/publish_gate_test.dart:105-137`）：S+179s true / S+179.999s true / S+180s(=E) false / E+1ms false；`reminder_planner_test.dart:380-400` 同表。两处口径完全一致。
- **对既有计算无扰动**：windowStart/windowEnd 仅 atDeadline 模式赋值（planner:466-468/475-477），其它模式保持 null → 走严格 `now < D`（PRO-AC-64，测试组改名「无三分钟例外」并有 null 断言）；DND 顺延按 baseEpoch 计算，新增测试钉住「放宽后槽内（S+179s）仍先受免打扰 → defer 到 08:05」（publish_gate_test.dart:221-238）；overlap 槽按已选 occurrence 的端点同步 +180s（真 tzdata 测试）。旧超窗样本 `15:01:00.001` 已正确挪到 `15:03:00.001` 并注明原因（60s 旧样本现落槽内）——边界挪移是自洽的。

### S11-2 undo 15s + 下一期继承时刻：三处口径一致，PASS

- **单一定义**：`todoUndoMs = 15000`（`lib/core_logic/todo/todo.dart:75`）唯一常量；命令层判定 `ts <= 0 || atMs < ts || atMs - ts >= todoUndoMs`（todo_commands.dart:357）= `0 ≤ elapsed < 15000`，恰 15 秒整拒绝。
- **UI 同口径**：`chat_page.dart:43` `_undoWindow = Duration(seconds: 15)`；`_UndoWindowGate` 判定 `< _undoWindow`（:897）与命令层同形（UI 置灰只是提前提示，命令层权威——注释既有口径保留）。
- **文案**：`todo_tools.dart` 4 处（todo.undo 描述 :926、todo.uncomplete 文档 :1017/:1022、schema 描述 :1030）均 15 秒；`dc_writes.dart:109/229` 注释已改；超窗用户文案不变（「已超时，可在数据中心编辑这条待办。」）。
- **金样本映射**（`test/l1_golden/todo_runner.dart:245-262`）：fixture 不动、Dart 侧 elapsed ×3 进判定——#95 3000→9000 true、#96 4999→14997 true、#97 5000→15000 false，边界形态逐值保留，映射正确且留档。
- **spawn 继承**（todo.dart:883-893）：`todoNormalizeDueTime(task['dueTime'])` 非空才 `next['dueTime'] = dueTime`——仅日期父代（null/脏值归一为 null，含 v1 迁移存量与 v2 显式 null）**不添加键**、输出保持 v1 形状；日期仍由 `todoNextDue` 推进（daily +1 天），日号不漂移口径不动。写入路径全部经 `todoNormalizeDueTime`（严格 `HH:mm`）归一（todo.dart:583/643），存量无漂移。命令层不经手时刻（AD-031 reminder 继承分层不扰动），`commands_test.dart` 新增「AD-035 协同」用例钉住：daily 下一期 `dueISO=2030-06-21` + `dueTime=19:15` + reminder 继承不变 + revision 1。
- **残留 5 秒口径**：见 P3-1（8 处旧注释，无行为影响）。

### S11-3 QueueTextDone 三分支：语义严格保持，PASS

- **三分支**（`lib/chat/chat_controller.dart:926-952`）：① `hasText` → 用结算串（批 10 语义不变）；② 空串 + `toolExecuted` + 气泡仍空 → 占位；③ 空串 + 无标记 → `nextText = null`（`copyWith(text: null)` = 维持现有文本，批 10「空串不清流式累积」的显式形态）。测试③（chat_empty_settle_test.dart:176-196）钉住「流式累积『在记了，稍等』+ 工具帧 → 结算原样落一次、不落占位」。
- **标记生命周期**：`_turnsWithToolExecution` 仅在 `onResult` 且 status ∈ {ok, failed, cancelled} 时登记（:1006-1024）——对照 `ToolStatus` 六值（cards.dart:34-52），confirmPending/needsInput/candidates（门槛三态）确实不登记，不谎报「已执行」。QueueTextDone 为整轮一次（队列缓冲结算）→ `.remove(id)` 一次性消费，多工具轮 Set 幂等。失败轮残留与重试的影响见 P3-4（判定可接受）。
- **占位不入历史**：历史写入仍按结算串 `if (hasText)`（:970-982），占位只改气泡显示；`chat_empty_settle_test.dart` 用例④直接断言持久层无占位条目（:198-224）。方向「下方卡片」有列表序断言（卡片 index > 气泡 index，:149-155）。

### S11-4 Kotlin+Dart 边界：双层一致，PASS

- **校验双层同边界**：Dart `parseAlarmLaunchArgs`（alarm_tools.dart:103-168）hour 0-23 / minute 0-59 / days 1-7 / 非整数（1.5）拒绝不取整 / 只给 minute 拒绝 / 只给 hour 放行（EXTRA_MINUTES 缺省=0）；Kotlin `handleSetAlarm`（MainActivity.kt:253-305）兜底同规则（`toDouble() % 1.0 == 0.0` 整数判定、`day !in 1..7` 拒、`minute != null && hour == null` 拒、非空 label 才带）。非法一律 `false`/失败卡，不静默丢字段、不改写。
- **days 编码**：1=周日…7=周六（`alarmDayLabel` 表与 Calendar.DAY_OF_WEEK 一致），Kotlin `putIntegerArrayListExtra(AlarmClock.EXTRA_DAYS, days)` 符合系统契约（ArrayList<Integer>）；空表 Dart/Kotlin 双侧都视同一次性、不带 EXTRA_DAYS。
- **intent 参数名**：`AlarmClock.ACTION_SET_ALARM` + `EXTRA_HOUR` / `EXTRA_MINUTES` / `EXTRA_MESSAGE` / `EXTRA_DAYS` / `EXTRA_VIBRATE=true`，全部 SDK 常量引用（无手拼字符串，不存在拼写风险）；**`EXTRA_SKIP_UI` 全仓未使用**（grep 仅命中「不用 SKIP_UI」的注释）——符合 AD-036「用户按保存生效」。`FLAG_ACTIVITY_NEW_TASK` 合理。
- **manifest**：`com.android.alarm.permission.SET_ALARM`（normal 权限）+ `<queries>` SET_ALARM intent 声明（Android 11+ 包可见性），双项齐。
- **双端同名**：通道 `cc_helper/alarm_clock`、方法 `set` 在 Dart（alarm_tools.dart:31-34）与 Kotlin（MainActivity.kt:409-413）一致，测试钉住字面量。
- **如实口径**：成功卡「已为你打开系统闹钟，确认保存后生效」+ 披露「预填只是草稿」；拉不起 / 通道异常 / MissingPlugin 一律失败卡无成功文案。详情页路径 `_parseDueTimeParts` 挡 0-23/0-59 外时刻、仅日期条目不出按钮；label=标题 ≤ 50 < 上限 100。
- 说明：Kotlin 侧无本地测试源集，其兜底校验与 intent 组装由代码审读 + 真机回归承接——`alarm_tools_test.dart` 文件头已如实注明，与 DISPATCH 门禁注意点一致。

### S11-5 分类管理：编排正确，PASS（两条 P3）

- **顺序与挡板**：默认分类在强确认**之前**被 UI 前置挡板拦下（`_isDefaultCategory` 读 `def` 标记）；仓储 `removeCategory` 仍用 L1 `coreCanDeleteCategory`（默认/有物拒）作权威判据，双层重复拒绝无害。失败路径不动数据（默认分类不进清物循环）。
- **清物→删类**：逐条 `repo.update(copyWith(categoryId: '', categoryName: '未分类'))`；仓储侧 `_ensureCategory('')` 早退（persisted_data.dart:841-842）**不产生幽灵分类**，`_categoryName('')` 派生「未分类」；`coreCanDeleteCategory` 按 `item['cat'] == id` 计数，与清物写的键同源。测试钉住：三件全保留、已处理件保留、其他分类不受影响、筛选对账回「全部分类」。
- **add/rename 契约**：仓储校验只抛 `ToolWriteException`（长度/重名），成功必返回对象 → `_submit` 忽略返回值 `pop(true)` 正确；`removeCategory` 的 bool=false 仅竞态可达，`_delete` 已处理（「这个分类没能删掉。」）。
- **mounted 守卫**：`_openCategoryManager` showDialog 后 `if (!mounted) return;`（主理人补修位）✓；`_delete` 每个 await 后均有守卫，`ref.read` 在 try 内、dispose 后异常被 `on Object` 接住且 setState 前有 mounted 检查——所有 async gap 覆盖。
- **读失败不开放写**：管理入口在 `if (categories.isNotEmpty)` 行内，读失败整行（含入口）不出现。
- 中途失败中间态见 P3-2。

### S11-6 月份键同源：PASS

- lib 零改动（diffstat 证实无 data_center_controller / widget 相关 lib 变更）；`widget_projection_test.dart:1015-1144` 新增四用例：事发时钟（2026-11-28 18:20 → 2026-11）、跨年零点切换、月界/闰日/补零表、纯函数层「标签=快照 monthKey 原样透传、读失败态不换标签只换数值的中间态不存在」。根键/标签/金额窗口同一字符串同源的错位被结构性钉死。

### 主理人补修复核：全部到位

`chat_page.dart:43` 15s ✓；`todo_tools.dart` 4 处 15 秒 ✓；`dc_writes.dart:109/229` 注释 ✓；`module_list_page.dart` showDialog 后 mounted 守卫 ✓、循环变量去类型注解 ✓。附带的 `pubspec.yaml 0.2.0+10`、`prompts.dart` 规则 10（闹钟路由）、注册面 50→51（agent_loop_test / tool_registry_test 双处钉住）自洽。

---

## 发现清单（4 条 P3）

### P3-1 残留旧「5 秒」注释 8 处（其中 1 处与相邻代码直接矛盾）

- **位置与证据**（全仓 grep `5 秒|5000` 于 lib/ + test/，排除 notes 5000 码点等无关项）：
  1. `cc_helper_app/lib/chat/chat_page.dart:40-41` —— 文档写「5 秒硬窗口（AD-032；命令层同窗校验 0≤elapsed<5000ms」，紧邻其下的 `:42-43` 已是 AD-034 15 秒常量。**文档与代码直接矛盾**，是最该修的一处。
  2. `lib/chat/chat_page.dart:601` —— 「撤销完成卡接 **5 秒硬窗口**」。
  3. `lib/chat/chat_page.dart:845` —— `_UndoWindowGate` 类注释「5 秒硬窗口闸」。
  4. `lib/chat/chat_controller.dart:1722` —— `undoToolIdFor` 注释「命令层自带 5 秒硬窗口校验」。
  5. `lib/data_center/module_detail_page.dart:1021` —— `_undoCompleteTodo` 注释「命令层 5 秒硬窗口」。
  6. `test/chat/result_card_test.dart:487` —— 断言 reason「超窗后撤销不可点（5 秒硬窗口）」（该用例直接传 `disabledActionIds`，不测窗口数值，仅注释陈旧）。
  7. `test/data_center/module_state_actions_test.dart:245-246` —— 注释「5 秒硬窗口」且引用失效行号「todo_commands.dart:303/319」（实际判定在 :357）。
  8. `test/agent/tool_registry_test.dart:54` —— 「只回退本条 + 5 秒硬窗口」。
- **影响**：全部为注释/断言 reason 文案，不改运行行为、不影响任何测试判定；但 AD-034 的「三入口同口径」落档后，旧注释会误导后续读者（尤其 chat_page:40 与代码自相矛盾）。
- **建议**：顺手清扫（8 处均为机械替换 5 秒→15 秒 / 5000ms→15000ms / 补行号），或将 chat_page:40-41 重写为单一 AD-034 口径注释、删掉 601/845 的旧数值表述。

### P3-2 S11-5 清物循环中途失败 → 「部分置空 + 分类还在」中间态，且错误文案不含进度

- **位置**：`cc_helper_app/lib/data_center/module_list_page.dart` `_delete` 的 `for (final record in inCategory) { await repo.update(...); }`（清物①）与后续 `removeCategory`（删类②）。
- **证据**：`repo.update` 无事务性；第 k 条抛 `ToolWriteException`（如物品已被删：「这件物品已经不在了，修改没落上。」）时，前 k−1 件已置空「未分类」、其余仍在该分类、分类未删。catch 只透传单条 update 的 reason，用户看不到「已部分改归类」的进度信息。类头注释「中途失败则删类被既有校验拒绝…不产生悬空物品」只覆盖第②步失败，不描述第①步中途失败的中间态。
- **影响**：数据始终一致（无悬空物品、不删物、分类仍在），重试自愈（剩余物品再清、再删类）；属可恢复中间态，非数据损坏。但失败文案与实际状态有落差。
- **建议**：三选一（克制即可）：a) 类头/方法注释补一句第①步中途失败的中间态说明（零代码）；b) 清物失败时错误文案附加「部分物品的归类已改为未分类，可重试」；c) 清物改为先查后清的幂等重试提示。不阻塞交付。

### P3-3 `_CategoryNameDialog._submit` 缺 `on Object` 兜底，意外异常会卡死「正在保存…」

- **位置**：`cc_helper_app/lib/data_center/module_list_page.dart` `_CategoryNameDialogState._submit`（catch 仅 `ToolWriteException` / `ToolReadException`）。
- **证据**：若 `widget.action`（addCategory/renameCategory → `ensureReady`/`commit` 存储链路）抛出非 Tool* 异常（StateError/IO 等），`_busy` 保持 true、`_errorText` 不置——按钮永久「正在保存…」禁用且无错误提示。同文件 `_delete` 有 `on Object` 兜底，两者不同构。用户仍可点「取消」退出弹层，可恢复、无数据损坏。
- **建议**：补 `on Object` 分支（`_busy = false` + 通用错误文案），与 `_delete` 对齐。

### P3-4 （观察，可接受）`_turnsWithToolExecution` 失败轮残留标记在重试轮生效

- **位置**：`cc_helper_app/lib/chat/chat_controller.dart`（登记 :1006-1024；消费 :943）。
- **证据**：QueueFailed / Abandoned / Superseded 路径不消费标记；`retry(entryId)`（:450）复用同一消息 id 重跑 → 若首次尝试执行过工具但整轮失败（未走到 QueueTextDone），重试轮空串结算时会凭残留标记落占位。
- **判定**：可接受——标记只在「确有工具执行」时登记，重试轮的「已执行操作」陈述仍属实（结果卡在/幂等复述）；Set 按用户条目 id 有界、跨会话不持久（内存态）、id 不复用则无错配。同模式 `_notesAuthorizedTurns` 既有先例。建议仅在交接/decisions 留档一句，不改码。

---

## 边界核对明细（审查重点逐条回答）

1. **180s 三处一致？** 一致（planner 常量 / preview 文案 / publish_gate+planner 双测试边界表）；开闭区间代码正确（`>=S && <E`，S+179.999 含、S+180 拒）；窗口放宽不影响提前模式（window 恒 null、严格 `now < D`）与 DND 顺延（按 baseEpoch，测试钉 S+179s 仍 defer）。
2. **spawn 继承？** 仅日期父代不添键（形状不变）；v1 经 `todoNormalizeDueTime` 严格归一无漂移；15s 三处（常量/命令层/UI）+ 文案 4 处 + 金样本 ×3 映射全一致；第五处残留=上述 P3-1 的 8 处旧注释（无行为影响）。
3. **三分支泄漏？** 标记登记枚举精确排除门槛三态；整轮一次结算消费一次；占位不入历史有持久层断言；空串不清文本与批 10 严格同语义（`copyWith(text: null)` 显式形态 + 测试③）；失败轮残留见 P3-4（可接受）。
4. **Kotlin+Dart 边界？** 双层同边界（0-23/0-59/1-7/整数判定/minute 缺 hour）；days=Calendar.DAY_OF_WEEK 口径一致且经 putIntegerArrayListExtra；EXTRA_* 全 SDK 常量引用、SKIP_UI 全仓未用（符合 AD-036）；通道/方法名双端同名有测试。
5. **删除编排？** 默认分类双层挡板；中途失败不产生悬空物、重试自愈（中间态与文案落差见 P3-2）；错误文案如实透传（ToolWriteException.reason 原样）；mounted 守卫覆盖全部 async gap（含 dispose 后 ref.read 的兜底路径）。
6. **主理人补修？** 三处全部到位；5 秒→15 秒 grep 复核仅余 P3-1 所列注释。

## 审查资源说明

只读检视（git diff / grep / sed），未启动任何服务、未跑 flutter test/analyze/build、未改动任何代码与测试；本报告为唯一产出文件。
