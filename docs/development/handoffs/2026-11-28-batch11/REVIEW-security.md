# 批 11 安全独立审查（守得严）

- 日期：2026-11-28
- 基线：`24a6b930` → 当前工作区（含 4 个未跟踪新文件）
- 范围：`git diff 24a6b930 -- cc_helper_app`（27 文件，+1374/−175）+
  `alarm_tools.dart` / `alarm_tools_test.dart` / `chat_empty_settle_test.dart` /
  `expiry_category_manage_test.dart`
- 方式：只读代码检视（git diff / grep / 定向 Read），未跑 test/analyze/build，未改任何代码。

## 结论

**PASS（带保留）——发现 3 条（P2 ×1、P3 ×2），均不阻断本批门禁。**

无越权、无密钥/隐私接触面、无注入或崩溃路径。P2 是平台层「兜底校验」声明与实现不符
（当前两个调用方都在 Dart 侧先校验，今天不可达，但双道防线承诺只兑现了一道），
建议本批内或下批开头补齐；两条 P3 为防御纵深与竞态观察，记录在案即可。

---

## 逐条发现

### F1 · P2 — Kotlin 兜底校验缺 hour/minute 范围检查，与注释声明不符

- 位置：`cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/MainActivity.kt:249-262`
  （`handleSetAlarm`），声明见同文件 `:57`、`:240-242`、`:258-259`（KDoc）
- 证据：`hour` / `minute` 只做了**类型 + 整数性**校验：
  ```kotlin
  hourRaw is Number && hourRaw.toDouble() % 1.0 == 0.0 -> hourRaw.toInt()
  else -> return false
  ```
  之后**没有任何 `0..23` / `0..59` 范围判断**就直接 `putExtra(AlarmClock.EXTRA_HOUR, hour)`（:290-291）。
  而 KDoc 与通道注释声称「hour 0-23 / minute 0-59 …… 此处**兜底再校验一道** —— 非法一律
  `false`」。对比之下 `days` 确有 `if (day !in 1..7) return false`（:277）。实际实现的兜底层
  只覆盖类型/整数性/minute-无-hour，不覆盖范围。
- 影响：越界值（甚至 `1e18` 这类大 double 会经 `toInt()` 饱和成 `Int.MAX_VALUE`）会被
  组进 intent 发给**第三方时钟应用**。今天不可达——两个现有调用方都在 Dart 侧先校验
  （`alarm_tools.dart parseAlarmLaunchArgs` 0-23/0-59 + 100 字上限；
  `module_detail_page.dart _parseDueTimeParts` 正则 + `hour > 23 || minute > 59 → null`）——
  但注释让审阅者误以为存在双道范围防线；未来任何绕过 Dart 解析直调通道的代码都会把
  这条边界漏穿。
- 建议（二选一，推荐前者）：在 Kotlin 侧补 `if (hour !in 0..23) return false` /
  `if (minute !in 0..59) return false`（与 days 同形，一行各一）；或如实改注释，声明
  范围校验只在 Dart 层。

### F2 · P3 — Kotlin 兜底不校验 label 长度（Dart 上限 100，Kotlin 无上限）

- 位置：`MainActivity.kt:263-267`（label 只做 `is String` + trim + 空串归 null）
- 证据：`EXTRA_MESSAGE` 直接放入任意长度字符串。Dart 侧有 `kAlarmLabelMaxLength = 100`
  （`alarm_tools.dart:46`、`:138-139`），Kotlin 兜底层没有对应上限。
- 影响：不崩——`startActivity` 若因超大 extra 抛 `TransactionTooLargeException`（继承
  RuntimeException），已被 `catch (error: Exception)`（:309）接住如实回 `false`；仅是
  与 F1 同源的「兜底声明 > 兜底实现」缺口。
- 建议：与 F1 一并补 `if (label.length > 100) return false`（常量对齐 Dart 侧）。

### F3 · P3 — 删分类编排的窄窗口竞态与前置挡板降级（均 fail-safe，无删物风险）

- 位置：`cc_helper_app/lib/data_center/module_list_page.dart:1128-1225`（`_delete`）
- 证据与影响：
  1. **丢失更新窗口**：确认弹窗前读的 `inCategory` 快照，执行时逐条
     `repo.update(record.copyWith(categoryId: '', ...))`；仓储 `update`
     （`persisted_data.dart:613-665`）会以旧快照覆盖 `name/cat/日期/ackAt/handledAt`
     等字段。若弹窗挂起期间同条记录被并发改动（如同 isolate 内 agent 工具写），
     该改动会被旧值覆盖（例如 `handledAt` 被清 → 重新进提醒）。单用户本地应用、
     窗口极窄，且 `cat` 字段本身就是本操作意图，实害有限。
  2. **前置挡板降级**：`_isDefaultCategory`（:1232-1241）经 `getDB()` 直读，读不出来
     （`categories` 非 List）返回 `false` → 默认分类可漏过 UI 挡板进入「先清物」。
     但权威判据 `coreCanDeleteCategory`（`core.dart:1099-1128`，默认分类拒 +
     残留物品拒）在 `removeCategory`（`persisted_data.dart:759-767`）里再拦一道：
     最坏结果 = 默认分类下物品被置空成「未分类」而分类保留，**不发生删除**。
- 建议：现状可接受。若要收口，`update` 循环前对每条按 id 重读一次（或在
  `_isDefaultCategory` 读库失败时按「不可判定 → 拒绝」处理）。

---

## 确认无发现（按审查重点逐项）

1. **权限最小化** ✅ manifest 本批仅新增 `com.android.alarm.permission.SET_ALARM`
   （normal，安装即授）；既有 6 项（RECORD_AUDIO / POST_NOTIFICATIONS /
   SCHEDULE_EXACT_ALARM / RECEIVE_BOOT_COMPLETED / VIBRATE / INTERNET）未动，未顺手
   加任何危险权限。`<queries>` 仅新增 `android.intent.action.SET_ALARM` 一个 intent
   声明，**无 package 通配、无 `android:package` 限定放宽**；既有 PROCESS_TEXT intent
   未动。
2. **通道输入面** ✅（除 F1/F2）Kotlin 侧对 4 个参数全部显式判型，缺失键
   （`argument` 回 null）不炸；非整数、非 List、越界 days、minute-缺-hour 一律
   `false`；`startActivity` 包 `try/catch(Exception)`（含
   ActivityNotFoundException / SecurityException / TransactionTooLargeException），
   无未捕获异常崩 app 路径；不猜、不改写参数。Dart 侧 `launchSystemAlarmClock`
   捕 `MissingPluginException` / `PlatformException` / `on Object` 全兜住。
3. **LLM 工具滥用面** ✅ `alarm.set` 是**唯一**闹钟工具（注册面 51 项中 1 项），
   实现只走 `ACTION_SET_ALARM` 一个动作：**无** EXTRA_SKIP_UI（用户按保存才生效，
   确认点语义完整保留）、**无**读取闹钟列表 / 删除闹钟 / 改系统设置的任何参数与
   通道方法（Kotlin 非 `set` 方法一律 `notImplemented()`）。`isWrite=false` 成立：
   应用自身数据零写入，唯一持久化发生在系统时钟 UI 的用户确认之后。提示注入最坏
   效果 = 反复拉起时钟新建界面（扰目，不越权）。规则模式（无 key）三写入口不含
   alarm.set（grep 全量引用点确认只有 LLM 路径 + 详情页按钮两处可达）。详情页
   「设为系统闹钟」同样只预填不代存，失败如实报错留手动路径。
4. **S11-5 数据安全** ✅（除 F3）删分类编排 = `repo.update(cat 置空)` 逐条 +
   `repo.removeCategory`，**全程无任何物品删除调用**；`removeCategory` 只删
   categories 行不触 items；`coreCanDeleteCategory` 权威挡默认分类 + 挡残留物品，
   清物不净则删类被拒、无悬空物品（UI 层 `copyWith(categoryId: '', ...)` 落库映射
   `cat` 字段正确，`_ensureCategory` 对空 id 直接 return 不建空分类）。确认弹窗写明
   对象与连带范围（「N 件物品会保留，归类改为未分类」「此操作不可撤销」）。
   组件测试钉住：3 件物品全保留、`handledAt` 不被动、其他分类不受影响、取消零变更。
5. **密钥与隐私零接触** ✅ 对整份 diff 新增行 grep（apikey / secret / password /
   token / print / debugPrint / dev.log / logger / console）零命中；本批不触密钥
   存储、API key 配置、日志输出。闹钟标签只进 EXTRA_MESSAGE 与结果卡字段，无日志
   落点。
6. **S11-3 占位文案** ✅ `kToolOnlyTurnPlaceholder = '（已执行操作，见下方卡片）'`
   为静态常量，**不含任何工具参数/结果**；仅 `ToolStatus.ok/failed/cancelled`
   （确已执行到业务结果）登记一次性标记，待确认 / 补答 / 多候选门槛态不登记
   （不谎报「已执行」）；占位只改气泡显示，历史落盘（`_historyAppend`）仍按结算串
   `hasText` 判 → 占位不进持久层、也不进后续 LLM 请求组装；测试 ④ 专钉「不入历史
   持久层」。

其余改动（提醒窗 180s / 撤销窗 5→15s / spawn 继承 dueTime / widget 月份键）为纯
调度与显示语义，三入口撤销窗口口径一致（`todoUndoMs=15000` / chat_page
`_undoWindow=15s` / dc_writes 文案），无安全面。
