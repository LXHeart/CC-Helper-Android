# 批 4 交付 · client-storage-b4（D-B3-01 守卫式 reload + D-B3-04 复跑探针）

> 席位：fused-android-client「跑得顺」 · 任务代号 `client-storage-b4` · 2026-11-23
> 唯一实现规格：`docs/android/architecture/2026-11-23-storage-reload-ruling.md`（§1.2~§1.7 / §2.3）
> 输入基线：代码态 `3a0050c`（HEAD）+ 工作树在途改动（`client-theme-b4` 正在改
> `lib/theme/`、`lib/app.dart`、`lib/main.dart`、`lib/settings/settings_page.dart`、`lib/tokens/`——本席**未碰**）

---

## 一、已完成范围

| # | 范围项 | 状态 | 落点 |
| --- | --- | --- | --- |
| 1 | `StorageSession.reloadFromDisk()` + `_reloading` 单飞遮蔽 + 守卫 | ✅ 完成 | `cc_helper_app/lib/agent/persisted_data.dart` |
| 2 | 共享助手（先 `await reload` 后 `invalidate`，硬时序） | ✅ 完成 | `cc_helper_app/lib/data_center/data_center_controller.dart` |
| 3 | 三页失败卡 `onRetry` 接助手（`error:` 分支保持纯 invalidate） | ✅ 完成 | `data_center_page.dart` / `module_list_page.dart` / `module_detail_page.dart` |
| 4 | 探针 P1（storage 层换库点）/ P2 / P3 / P4 | ✅ 完成 | 见 §四 |
| 5 | 测试 T1~T8 + 用户可见口径（点「重试」真触达磁盘） | ✅ 全绿 | `test/storage/storage_reload_test.dart`、`test/data_center/data_center_retry_test.dart` |
| 6 | 顺带项：`settings_controller.reload()` 接同款助手 | ⚠️ **未做**（见 §五 决定 1） | — |

---

## 二、改动清单（文件级）

### 2.1 `cc_helper_app/lib/agent/persisted_data.dart`（核心）

- `StorageSession` 新增：
  - `reloadFromDisk()`：守卫式重读盘（**唯一**新增的公开 API）。
  - `_reloading`（`Future<StorageReadState>?`）：**单飞遮蔽**；`load()` / `ensureLoaded()` 见其在途 → `await` 它（**不读过渡态、不读旧缓存**）。
  - `_initialLoadInFlight`（`bool`）：判「初装仍在途」（`_loading` 不清空，不能拿它判在途）。
  - `_reloadAllowed()`：守卫判定（`corrupted` / `badVersion` / `ioError` 或 `moduleErrors` 非空 → 放行；否则好档 **no-op**）。
- `load()` 语义调整（**健康路径零行为变化**）：
  - 顺序改为「`_reloading` 在途 → `_lastState` 缓存 → `_loading` 在途 → `readState != 'initializing'` 短路」；
  - 已装载后返回**当前缓存态**（重载后缓存即最新态；不再返回过期的初装 Future）；
  - 初装完成标志 `_initialLoadInFlight` 用 `whenComplete` 复位。
- 执行体纪律（逐条对齐裁定 §1.2~§1.5）：
  ① 守卫放行；② 排 **`service.queue`**（既有同一条 `SerialWriteQueue`，零新原语）；
  ③ **不带 `recoverCorrupted`**（坏档不清空、留副本的承诺原样保留）；
  ④ 失败保留旧内存 db（`_loadNow` 失败分支本就不 `setDB`），状态刷新为最新失败态；
  ⑤ `deviceIdFresh` → **同一队列任务内立即落盘**（`service.save(db, quiet: true)`；临界区内 `submit` 直接执行 → 不死锁）。

### 2.2 `cc_helper_app/lib/data_center/data_center_controller.dart`

- 新增共享助手（三入口，一核心，**时序只写在一处**）：
  - `reloadStorageAndRefresh(WidgetRef, List<ProviderOrFamily>)` —— 界面侧入口；
  - `reloadStorageAndRefreshWithRef(Ref, List<ProviderOrFamily>)` —— 控制器侧入口（`Ref` 与 `WidgetRef` 不同类型，各给一个）；
  - `reloadStorageAndRefreshWith({session, targets, invalidate})` —— **核心**：`await session.reloadFromDisk()` → 再 `invalidate`。
- `ensureReadable()` 增「**过渡态不穿透**」兜底（裁定 §1.2 可选双保险）：`readState == 'initializing'` → 如实报「数据读取中，请稍候重试。」，**不许拿旧库伪装成功**。
- 探针 **P2**（`weightListProvider` 构建体）、**P3**（`dataCenterCountsProvider` 构建体）。
- `export '../storage/storage_service.dart' show kStorageTraceEnabled, storageTrace;`（供列表页用探针，免重复导入）。

### 2.3 `cc_helper_app/lib/data_center/data_center_page.dart` / `module_list_page.dart` / `module_detail_page.dart`

- 业务失败态（`read.failed`）的 `onRetry`：**9 处**（首页 1 + 列表页 4 + 详情页 4）全部改走 `reloadStorageAndRefresh(ref, [<provider>])`。
- **框架级异常分支（`error:`）保持纯 `ref.invalidate(...)` 不动**（裁定 §1.2 明列）。
- `module_list_page._buildRows` 增探针 **P4**（**仅体重分支**）。

### 2.4 `cc_helper_app/lib/storage/storage_service.dart`（**只加探针行，不改逻辑**）

- 新增编译期开关 `kStorageTraceEnabled`（`bool.fromEnvironment('kStorageTrace')`）与门控输出 `storageTrace(tag, message)`（`debugPrint`）。
- **5 个换库点各加一行门控探针**（P1）：`loadNow-ok` / `loadNow-empty` / `recoverCorrupted` / `rollback` / `clearAll`，
  输出 `identityHashCode(db)` + `weights` / `ledgerEntries` / `items` 三集合长度 + 调用点标记。
- `_rollback` / `clearAll` 各把内联对象提成局部变量再探针（**纯提取，逻辑不变**）。
- ⚠️ **唯一偏离**：`storage_service.dart` 增 `import 'package:flutter/foundation.dart';`（为用 `debugPrint`）。
  该层此前**零 Flutter 依赖**（`lib/storage/`、`lib/agent/` 皆无 flutter import）。
  理由：裁定 §2.3 明令「**全部 debugPrint，勿用 print**」，而 `dart:developer log()` 在 release AOT 下不可靠；
  探针**编译期开关、默认全静**，不引入运行时 Flutter 依赖（foundation 是薄封装）。**如主理人要求改位，可整体挪到新文件**（见 §六）。

### 2.5 新增测试文件

- `cc_helper_app/test/storage/storage_reload_test.dart`（**14 个用例**：T1~T8）。
- `cc_helper_app/test/data_center/data_center_retry_test.dart`（**2 个 widget 用例**：用户可见口径）。

---

## 三、T1~T8 逐项结果

> 执行方式：`flutter test test/storage/storage_reload_test.dart` → **14/14 全绿**（0.0s）。
> 夹具：沿用 `test/support/fake_raw_store.dart` 的 `FakeRawStore`；慢读 / 慢写用**派生类** `_SlowStore`
> （**不改共享夹具** → 不影响其他席位）。

| # | 用例 | 断言要点（裁定 §1.6） | 本席落点与结果 | 状态 |
| --- | --- | --- | --- | --- |
| **T1** | 坏档→修盘→重试→恢复 | 状态翻转 `ok`、`canWrite==true`、内存 `listOf` 与磁盘 payload 逐条相等 | `storage_reload_test.dart` 「T1 坏档 → 修盘 → 重试 → 恢复 状态翻转 + 内存与磁盘逐条相等」：`readState=='ok'`、`canWrite` 真、内存 id 集合 == 磁盘 id 集合（长度逐条相等） | ✅ PASS |
| **T2** | 重试与写并发 | 注入慢写；reload 排队后执行；write/read 流水无交错撕裂；新写按新态判定 | 拆两例：①「reload 排在在途写之后」——模拟在途写（队列层）→ 断言 `opLog` 里在途写 `inflight-end` **早于** reload 的 `read:main`（同一队列、无交错）；②「reload 在途时的新写按新态判定」——在途写**被入口拒绝**（`canWrite==false`），重载落定后写**恢复正常**且落在**新库**上 | ✅ PASS（2 例） |
| **T3** | 好档时重试无副作用 | 主键 read 计数不增、db `identityHashCode` 不变、无落盘写 | 「T3 好档时重试无副作用 不重读盘 / 不换库 / 无落盘写」：`readLog` 长度不变、`writeLog` 长度不变、`identityHashCode(getDB())` 不变 | ✅ PASS |
| **T4** | 坏档未修时重试 | 仍失败卡、旧内存 db 保留（引用与内容不变）、连点 → 实际重载 1 次 | 「T4 坏档未修时重试」：三次 `reloadFromDisk()` 并发 → 主键 read **恰好 +1**（单飞）；`identical(getDB(), oldDb)` 真、`marker=='old-db'`；状态仍 `corrupted` | ✅ PASS |
| **T5** | badVersion / ioError 参数化 | 三失败态行为一致（修好→恢复；未修→仍失败） | 参数化 3 场景 × 2 例（corrupted / badVersion / ioError）→ 共 6 例全绿 | ✅ PASS（6 例） |
| **T6** | 重载 deviceIdFresh | 修好的信封缺 `deviceId` → 重试后磁盘已带新 deviceId；冷启动不再生成 | 「T6 重载 deviceIdFresh」：`deviceIdFresh==true` → 磁盘 `deviceId` 非空且 == 内存；新 service 冷启动 `deviceIdFresh==false` 且 deviceId 稳定 | ✅ PASS |
| **T7** | 过渡窗口遮蔽 | reload 在途时并发 `ensureLoaded/ensureReadable` → 等终态，`initializing` 不穿透 | 「T7 过渡窗口遮蔽」：重载在途（慢读 60ms）→ 并发 `load()` / `ensureLoaded()` / `ensureReadable()`；断言并发读到的是**终态 `ok`**（不是旧缓存 `corrupted`、不是过渡态）、`readState != 'initializing'`、`ensureReadable` **不抛** | ✅ PASS |
| **T8** | 全量回归 | 既有 234 绿、analyze 0；健康路径零行为变化 | 本席侧：`load()` 仍只装一次（重复 `load`/`ensureLoaded` **不重读盘**）→「T8 健康路径零行为变化」PASS；`flutter analyze` **0 issues**；**全量 `flutter test` 未跑**（按简报留给主理人统一复跑） | ⚠️ 部分（见 §六 未尽 1） |

**用户可见口径（D-B3-01 的实际效果）**：`test/data_center/data_center_retry_test.dart` 2 例全绿
——① 首页失败卡点「重试」→ 修好磁盘后计数显示修好的数据；
② 列表页（体重）失败卡点「重试」→ 显示修好后的两条体重记录。
**这条用例在实现前必然失败**（重试只是原地 invalidate → 缓存短路 → 仍失败），是 D-B3-01 的行为级证据。

---

## 四、探针清单（P1~P4）

**门控开关（编译期，全局一个）**：`--dart-define=kStorageTrace=true`
**采集**：`adb logcat -s flutter | grep storage-trace`（release APK 同样有效；**默认构建全静，一行不出**）。

| 探针 | 落点 | 输出字段 | 判别用途（裁定 §2.3 判定树） |
| --- | --- | --- | --- |
| **P1** | `lib/storage/storage_service.dart` 的 **5 个 `setDB` 调用点**：`loadNow-ok` / `loadNow-empty` / `recoverCorrupted` / `rollback` / `clearAll` | `setDB@<调用点> id=<identityHashCode> weights=<n> ledgerEntries=<n> items=<n>` | **总闸**：捕获窗口内任何换库 → 排除 / 实锤机制 B/C/D/I |
| **P2** | `lib/data_center/data_center_controller.dart` → `weightListProvider` 构建体 | `weightList entries=<n> first=<date/id> last=<date/id> unit=<unit>` | 判定树 2：P3=8 而 P2=7 → 存储域实锤 |
| **P3** | 同文件 → `dataCenterCountsProvider` 构建体 | `counts expiry=<n> ledger=<n> todo=<n> weight=<n> dbId=<identityHashCode(getDB())>` | 判定树 1/2：计数口读数 + 当时内存库对象（与 P1 的 `id` 对照） |
| **P4** | `lib/data_center/module_list_page.dart` → `_buildRows`（**仅体重分支**） | `weightRows rows=<n> visible=<n> hasMore=<bool> scrollOffset=<px> maxScrollExtent=<px>` | 判定树 3：`rows==visible` 但像素仍少 → 纯渲染/布局层 |

**本席已实测探针可用**（`flutter test --dart-define=kStorageTrace=true test/data_center/data_center_retry_test.dart` 实际输出）：

```
[storage-trace][P1] setDB@loadNow-ok id=72055752 weights=0 ledgerEntries=1 items=0
[storage-trace][P3] counts expiry=0 ledger=1 todo=0 weight=0 dbId=72055752
[storage-trace][P1] setDB@loadNow-ok id=398432988 weights=2 ledgerEntries=0 items=0
[storage-trace][P2] weightList entries=2 first=2026-08-08/w1 last=2026-08-02/w2 unit=kg
[storage-trace][P4] weightRows rows=2 visible=2 hasMore=false scrollOffset=-1.0 maxScrollExtent=-1.0
```

⚠️ **复跑取数提示**：
- P4 在**首帧构建**时 `ScrollController` 尚未挂载 → `scrollOffset/maxScrollExtent` 记 `-1`；
  **滚到底触发一次重建**后才会记真实像素值（`_showMore` → `setState` → 重建）。
- 复跑规程仍按裁定 §2.3 P5：**截图前先滚到底**（断言 `offset == maxScrollExtent` 再截），a11y dump 与截图同秒采集。

---

## 五、设计决定与偏离（如实登记）

### 决定 1：**未做**顺带项 `settings_controller.reload()` 接同款助手

裁定 §1.2 末把它列为「批 4 顺带，**非本裁定必需项**」。本席**判断为不做**，理由三条：

1. **收益不成立**：设置页 `loadError` 的真实触发源是 `keyStore.load()`（**密钥文件读失败**），
   不是主信封读盘态；`PersistedWeightRepository.profile()` 在坏档下**读默认值而不抛**。
   → 即接上助手，守卫也会判「好档 → no-op」，**该失败态根本走不到重读盘**。
2. **越界风险**：`lib/settings/` 是 `client-theme-b4` 的在途改动域（`settings_page.dart` 已被其大改 541 行）；
   本席不写该域，避免同文件并发写。
3. **裁定允许**：该项本身标注为可选，非必需。

→ 若主理人认为设置页也需要「重试真触达盘」，**建议另立任务**（先确认设置页失败态的真实触发源）。

### 决定 2：`storage_service.dart` 引入 `package:flutter/foundation.dart`

见 §2.4。**这是本席唯一超出「不改逻辑」的技术偏离**（仅为探针的 `debugPrint`）。
若主理人不接受该层依赖，可整体把 `kStorageTraceEnabled` / `storageTrace` 挪到新文件
（如 `lib/storage/storage_trace.dart`），本席可即刻改位（改动面 3 处调用 + 1 个 import）。

### 决定 3：`ensureReadable` 的「过渡态」兜底（裁定 §1.2 **可选**双保险）——**做了**

会话内 `readState == 'initializing'` 只可能是重载在途（引导在 `runApp` 前完成）→ 语义安全。
主遮蔽仍是 session 的 `_reloading`；此兜底只防「未来新增的重读盘路径」绕过遮蔽。

### 决定 4：T2 的「在途写」用**队列层模拟**

坏档态下 `canWrite` 恒假 → 真实写口在**入口**即被拒、不会入队（裁定 §1.1 的安全前提）。
因此 T2 用「**在既有队列上先排一个慢写任务**」来构造真实的**队列争用**，
断言的是**裁定 §1.3 的并发纪律本身**（reload 与在途写不交错），而非某个写入口的行为。

---

## 六、实际验证（命令 + 结果；均为本席实际执行）

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | **No issues found!**（0 issues，2.0s） |
| `flutter test test/storage/storage_reload_test.dart` | **14/14 全绿** |
| `flutter test test/data_center/data_center_retry_test.dart` | **2/2 全绿** |
| `flutter test --dart-define=kStorageTrace=true test/data_center/data_center_retry_test.dart` | 2/2 全绿 + **P1~P4 探针实际输出已验证**（见 §四） |
| `flutter test test/data_center/data_center_test.dart test/agent/persisted_data_test.dart test/core_logic/storage_layer_test.dart` | **37/37 全绿**（受影响面回归） |
| `flutter test test/l1_golden/storage_golden_test.dart test/l1_golden/todo_store_golden_test.dart` | **4/4 全绿**（存储金样本逐值一致 100%） |
| `flutter test test/chat/chat_key_startup_test.dart test/settings/settings_test.dart test/settings/settings_dialog_test.dart` | **16/16 全绿**（会话/设置面回归） |

**目标测试合计 73 例全绿**（14 + 2 + 37 + 4 + 16）。

### 未尽事项

1. **全量 `flutter test` 未跑**（按简报「留给主理人统一复跑」）。
   本席侧的 T8 只覆盖了「健康路径零行为变化」的**定向证据**；**基线 234 绿 + 新增 16 例 = 250 例**的全局结论**待主理人复跑签收**。
2. **设备走查（AVD）未做**：本席**不动模拟器**（禁区）；D-B3-04 复跑（P5 规程 + AVD 种子信封）由主理人执行。
3. **D-B3-04 未定责**：本席只落了**探针**（P1~P4），未做归因结论——按裁定 §2.2 存储域 A~I 已全排除，
   判定树第 1 条（取证视口伪象）概率最高，但**必须等复跑实测**才能定责（裁定 R6：不把两个缺陷捆成一个额度）。
4. **R3 登记项未动**：`exportBackup` 直调 `_loadNow`（`storage_service.dart:889`）与 `clearAll`（走 gate 不走队列）
   仍绕开写队列换库 —— 裁定 §1.3 R3 明令**本裁定不修**，登记为**批 7 data_ops 启用导出/清空的前置条件**。**本席未改，等主理人转批 7。**
5. **`client-theme-b4` 在途改动未受影响**：本席未碰 `lib/theme/`、`lib/app.dart`、`lib/main.dart`、
   `lib/settings/settings_page.dart`、`lib/tokens/`、`tool/`；也未回滚或覆盖其任何改动。

---

## 七、资源纪律记录

- **flutter 命令串行**：每次运行前 `pgrep -fl "dart-sdk/bin/dart|bin/flutter "` 均为空 → 才运行。
  首轮盘点发现 **4 个 `flutter_tester` 残留进程**（PID 634 / 10845 / 99777 / 99922，
  **PPID=1（父进程已退出）**、0% CPU、各约 5~7 MB RSS、已存在 4 小时+）→ 判定为**历史遗留孤儿**，
  **非活动任务**；按简报做了一次 **60 秒复查**（结果不变、CLI 仍为空）→ 判定「无并发重型任务」→ 放行。
  ⚠️ **这 4 个孤儿非本席创建、归属不明 → 本席未擅自停止**，交主理人处置（可 `kill 634 10845 99777 99922`）。
- 本席**未启动任何服务 / 容器 / AVD**；未留任何 watcher 或后台进程（所有 flutter 均为前台一次性运行）。
- **未越禁区**：`lib/core_logic/` 未碰；`lib/storage/storage_service.dart` **只加探针行**（逻辑未改）；
  `lib/theme/`、`lib/app.dart`、`lib/main.dart`、`lib/settings/settings_page.dart`、`lib/tokens/`、`tool/` **一律未碰**。

---

## 八、移交主理人的清单建议

1. **统一复跑**：`flutter analyze` + **全量** `flutter test`（基线 234 + 本席新增 16 = 250 例）→ 签收 T8。
2. **D-B3-04 复跑**（批 4 首项）：
   - 构建：`flutter build apk --release --dart-define=kStorageTrace=true`（**沿用 AVD 种子信封，不另起隔离栈**）；
   - 采集：`adb logcat -s flutter | grep storage-trace`；
   - 规程：**先滚到底再截图**（P5），a11y dump 与截图同秒、都盖时间戳；
   - 判读：按裁定 §2.3 判定树 1/2/3（P1 无换库日志 + P2=P3=8 + 滚到底 8 行入画 → 关闭为取证视口伪象）。
3. **D-B3-01 设备复验**（AUX-AC-10 路径）：坏档 → 首页失败卡 → 修盘 → 点「重试」→ 显示修好的数据。
4. **裁定确认**：§五 决定 1（不做设置页顺带项）/ 决定 2（storage 层加 flutter 依赖）/ 决定 3（做过渡态兜底），
   如有异议请回本席改（改面 ≤ 3 处）。
5. **R3 转批 7**：`exportBackup` / `clearAll` 串行化前置条件 → 写进 data_ops 交接。
