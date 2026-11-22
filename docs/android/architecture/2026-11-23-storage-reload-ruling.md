# 存储层裁定 · D-B3-01 守卫式 reload 方案 + D-B3-04 分叉机制穷举（2026-11-23）

> 裁定人：fused-android-architect「立得稳」（D-B3-01 任务，只出裁定文档，不改代码）。
> 输入基线：代码态 `a33117c`（批 3 收口）+ 工作树批 4 在途改动（`main.dart`/`app.dart`/`settings_page.dart`/`theme/`；
> `lib/storage`、`lib/agent`、`lib/data_center` 相关文件均不在在途改动清单内，本裁定所引行为当前有效）。
> 输入材料：`docs/testing/cycles/2026-11-22-batch3/README.md` §二（D-B3-01/D-B3-04）、
> `docs/development/handoffs/2026-11-22-batch3/README.md` 裁定 #8/#10、
> `docs/android/history/decisions.md` AD-013（Flutter，纯本地无自有后端）。
> 本文档为批 4 工程实现的设计输入；执行席位按 §1.6/§1.7 落地。

---

## 0 根因确认（代码事实，先钉死）

- `StorageSession.load()`（`lib/agent/persisted_data.dart:75-87`）：`_loading` 进行中 → 复用同一 Future；
  `service.readState != 'initializing'` → **直接返回缓存态，不读盘**。引导期（`lib/bootstrap.dart:86`）
  一次装载后，无论终态是 `ok` 还是 `corrupted`/`badVersion`/`ioError`，`readState` 都不再是
  `initializing` → 之后所有 `ensureLoaded()`（:105-107）永远拿缓存。
- 数据中心重试口现状：失败卡的 `onRetry` 只做 `ref.invalidate(...)`（`lib/data_center/data_center_page.dart:39/47`、
  `module_list_page.dart:475-562`、`module_detail_page.dart:61-129`）→ provider 重算 →
  `ensureReadable`（`lib/data_center/data_center_controller.dart:61-67`）→ `ensureLoaded()` →
  **缓存短路 → 仍抛失败**。这就是 D-B3-01 的全部根因：重试没有任何通道触达磁盘。
- 主信封的内存库是**全局单点** `core.getDB()/setDB()`（`lib/core_logic/core/core.dart:145-150`），
  `StorageService.load()` 会重置它（`lib/storage/storage_service.dart:535-536/575`）——这正是
  StorageSession「只装一次」设计的原因，也是 reload 方案必须解决并发纪律的原因。
- 写侧串行化载体：`SerialWriteQueue`（`lib/storage/queue.dart:64-108`）。主信封与待办信封
  **共用同一条队列**（`lib/bootstrap.dart:74-81`）；`commit`（storage_service.dart:691-730）、
  `save`（:631-665）、`TodoStore.mutate/clear` 全部经它；任务出队时才取 `getDB()`（:629/643 既有纪律）。
  临界区内再次 `submit` 会**直接执行**（queue.dart:78-81），不会死锁。

---

## 1 裁定问题 1：D-B3-01 守卫式 reload 方案

### 1.1 方案总纲

**一句话**：`StorageSession` 新增 `reloadFromDisk()`，只在**读失败态**放行（守卫），执行体排进
**既有同一条 SerialWriteQueue**（串行化），成功则更新缓存态并换库，失败则保留旧内存态仍如实报失败；
调用方（重试口）**先 `await` reload 再 `invalidate` providers**。

安全前提（本方案的根基，先论证）：**守卫放行的状态下 `canWrite` 恒为假**
（`canWrite = gate.isOpen && (readState ∈ {ok,empty}) && moduleErrors.isEmpty`，storage_service.dart:415-418；
三失败态经 `_readFailure`/badVersion 分支置位，moduleErrors 非空亦使 canWrite 为假）→
自装载起一切写口（commit/save 入口先查 canWrite，:637/:695）都被拒、从未入队 →
**内存不可能存在「已改未落盘」的增量，磁盘是唯一真相源** → 整库重读重放是安全的，不会丢用户数据。

### 1.2 API 形态

**StorageSession 侧**（`lib/agent/persisted_data.dart`，新增，不改既有 `load()` 语义）：

```dart
/// 守卫式重读盘：仅读失败态放行；好档 no-op；并发单飞。
Future<StorageReadState> reloadFromDisk() async {
  // 1) 初装仍在途 → 直接等它（复用 _loading）。
  // 2) 守卫：service.readState ∈ {corrupted, badVersion, ioError}
  //    或 moduleErrors 非空（模块级结构损坏，AUX-AC-10 同一失败卡入口）→ 放行；
  //    否则（ok/empty 且无模块错误）→ 返回当前缓存态，不读盘、不 setDB、无任何副作用。
  // 3) 单飞：进行中的重载复用同一 Future（连点重试只重载一次）。
  // 4) 执行体：service.queue.submit(() async {
  //      final state = await service.load();            // 不带 recoverCorrupted
  //      _lastState = state;
  //      if (state.deviceIdFresh && service.canWrite) { // 与 bootstrap 同款立即落盘
  //        await service.save(getDB()!, quiet: true);   // 临界区内 submit 直接执行，无死锁
  //      }
  //      return state;
  //    });
}
```

要点：

- **不带 `recoverCorrupted: true`**：重试只重读，不触发 `_recoverCorrupted`（storage_service.dart:588-607），
  「坏档不清空、留副本」的既有承诺（bootstrap.dart 纪律注释、cycle README D-B3-01 设备验证项）原样保留。
- **好档守卫**：`ok`/`empty`（且 moduleErrors 空）时调用 = 纯 no-op 返回缓存态。这保证
  「好档时点重试无副作用」（T3 断言的依据），也杜绝健康态被意外整库重放。
- **过渡窗口遮蔽**：重载执行中 `_loadNow` 会把 `readState` 短暂置回 `initializing`（:448），
  而 `ensureReadable` 只拦三失败态 → 并发读者可能穿守卫读到旧库**伪装成功**。堵法：
  session 内置 `_reloading` 标志，`load()/ensureLoaded()` 见其在途 → `await` 它（读终态不读过渡态）。
  可选双保险：`ensureReadable` 把 `initializing` 一并按「读取中」处理（引导在 runApp 前完成，
  会话内出现 initializing 只可能是重载，语义安全）。

**调用方（data_center 重试口）**：在 `lib/data_center/data_center_controller.dart` 加一个共享助手
（示意名 `reloadStorageAndRefresh(Ref ref, List<ProviderListenable> targets)`）：

```dart
final session = ref.read(storageSessionProvider);
await session.reloadFromDisk();   // 先等重载终态
for (final p in targets) {        // 再失效重算
  ref.invalidate(p);
}
```

- **时序纪律（硬性）**：必须**先 `await reloadFromDisk()` 完成、后 `invalidate`**。
  反过来会在重载在途时触发 provider 重算 → `ensureLoaded` 读到旧缓存（仍失败）→ 之后不再重算，
  表现为「点重试没反应」。用共享助手把时序固化，替换以下各点：
  - `data_center_page.dart:39/47`（计数页失败卡，invalidate `dataCenterCountsProvider`）；
  - `module_list_page.dart:475-562` 与 `module_detail_page.dart:61-129`（四模块列表/详情失败卡）。
  - provider 的 `error:` 分支（框架级异常，非业务失败态）保持纯 invalidate 不动。
- 设置页 `SettingsController.reload()`（`lib/settings/settings_controller.dart:112-115`）的
  `loadError` 态同机制可接，批 4 顺带，非本裁定必需项。
- UX 细节（非阻塞）：`await reload` 期间（文件 IO，通常 <100ms）失败卡保持原样，invalidate 后自然进
  loading 骨架，无需额外状态。

### 1.3 并发纪律

1. **复用既有 `SerialWriteQueue`，不引入独立互斥**。理由：reload 的临界动作是「重读盘 + `setDB` 换库 +
   重置 `_readState`」，与 `commit` 的「取快照（:704）→ apply 改库 → save」必须互斥；独立互斥锁
   感知不到队列里排着的 commit/save/mutate，会形成「reload 与在途写交错 → 写的快照/落盘基于另一个库」
   的撕裂。排进同一条队列 = 发起顺序即完成顺序（queue.dart 纪律 ③），零新原语。
   `StorageService.queue` 是公开字段（storage_service.dart:397），session 可直接提交。
2. **排队效果**：在途/积压写先完整走完（含落盘或快照回滚），reload 后执行；reload 在途时新写排其后，
   出队时按重载后的新 `readState`/新库判定（坏→好则在好档上正常写；仍坏则 `canWrite=false` 被
   commit/save 入口直接拒绝）。失败态下 commit/save 入口本就不入队（:637/695 先查 canWrite），
   所以「重试 vs 写」的真实竞态窗口极小，但 T2 仍必须用注入的慢写显式覆盖。
3. **临界区内不再排新任务**：reload 任务体内只允许调 `service.save`（临界区内 submit 直接执行，
   既有语义安全）；不得嵌套 `commit`（会绕过快照纪律）。
4. **失败时旧内存态：保留，不清空、不置 failed 标记位**。`_loadNow` 失败分支本就不 `setDB`
   （`_readFailure` :421-432 只改状态，db 取 `getDB() ?? coreDefaults()` 旧值；corrupted 分支 :574-575
   仅非 corrupted 才 setDB）→ 重读仍坏时内存库原样保留（仅供诊断），`_lastState`/`moduleErrors`
   刷新为最新失败态，UI 仍按失败卡如实渲染。不引入额外「failed 内存态」枚举——失败语义已由
   `StorageReadState.state` 承载，新增状态机是过度设计。

### 1.4 一致性口径与悬挂引用

- **核对口径**：重载成功后「内存 == 磁盘」由构造保证——`_loadNow` 在同一队列临界区内完成
  「解析磁盘 → 建 db → migrate → `setDB(finalDb)`」，期间无并发写可插入。测试断言口径（T1/T2 用）：
  reload 后 `rawStore.read(main)` 解析出的 `weights`/`ledgerEntries`/`items` 与
  `listOf()` 结果**逐条相等**（长度 + id 集合）。生产不加双读校验（多一次整库 IO，收益为零）。
- **已派发 db 引用的悬挂审计**（现行代码逐点核过）：所有读点都是**用时即取** `getDB()`——
  `persisted_data.dart:147/657/1122`（listOf/threshold/weightSettings）、
  `settings_store.dart:138-149/178`、`data_center_controller.dart:181`、`module_detail_page.dart:369`；
  无任何字段长期持有 db 对象。`StorageReadState.db`（load 返回值）仅引导期消费；
  `bootstrap.dart:117` 局部变量仅启动期。→ 换库后旧引用只剩**已算出的 provider 结果快照**
  （如缓存的 `DataCenterRead<WeightListData>`），它们是只读值对象，由 §1.2 的 invalidate 消费，
  不存在换库后仍被写的路径——写口全在队列内且出队时重取 `getDB()`（:629/643 既有注释即此纪律）。
  **`core.setDB` 仍是唯一换库点，本方案不新增第二 db 持有者。**
- `core setDB` 特殊点：无（见上）。

### 1.5 deviceIdFresh 处理

重载产生新设备标识（修好的信封缺 `deviceId`，`_loadNow` 会 `_newDeviceId()`）时，必须**在同一队列任务内
立即落盘**——与 `bootstrap.dart:116-122` 同款；否则下次冷启动再生成一个，污染 deviceId 语义
（storage_service.dart:923-933 对撞号/再生成的说明）。实现见 §1.2 伪码第 4 步。

### 1.6 测试要求（回归用例清单，批 4 实现必须全绿）

| # | 用例 | 断言要点 |
| --- | --- | --- |
| T1 | 坏档→修复磁盘→重试→恢复 | 坏主键启动 → 计数失败卡；`rawStore.write` 修好主键 → 点「重试」→ 计数显示修好数据、`readState=='ok'`、`canWrite==true`；reload 后内存 listOf 与磁盘 payload 逐条相等 |
| T2 | 重试与写并发 | 注入慢写（fake raw store 延迟）在途时触发 reload → reload 排队后执行；先完整落盘（或失败回滚）再换库；fake store 的 write/read 时序流水可断言无交错撕裂；reload 在途时新写出队后按新态判定 |
| T3 | 好档时重试无副作用 | `ok` 态走重试口 → 主键 read 计数不增（未重读盘）、不 setDB（db identityHashCode 不变）、无 deviceIdFresh 落盘写、providers 数据不变 |
| T4 | 坏档未修时重试 | 仍失败卡、旧内存 db 保留（引用与内容不变）、无 crash；快速连点重试 → 重载实际执行次数=1（单飞） |
| T5 | badVersion / ioError 参数化 | 同 T1/T4 各跑一遍（三失败态行为一致） |
| T6 | 重载 deviceIdFresh | 修好的信封缺 deviceId → 重试后磁盘已带新 deviceId（再冷启动不再生成） |
| T7 | 过渡窗口遮蔽 | reload 在途时并发 `ensureLoaded/ensureReadable` → 等待终态，不得出现「读旧库伪装成功」（`initializing` 不穿透） |
| T8 | 全量回归 | 既有 234 测试绿、analyze 0——健康路径零行为变化（`load()` 缓存语义未动） |

### 1.7 实现落点建议（文件级，给批 4 执行席位）

- `lib/agent/persisted_data.dart`：`StorageSession` 增 `reloadFromDisk()` + `_reloading` 单飞（核心改动）。
- `lib/storage/storage_service.dart`：**最小侵入 = 不改**（`queue` 字段已公开）；仅当要消除
  `initializing` 过渡暴露时才在 storage 层加重载专用入口（内部仍复用 `_loadNow`），非必需。
- `lib/data_center/data_center_controller.dart`：共享 reload+invalidate 助手。
- `lib/data_center/data_center_page.dart`、`module_list_page.dart`、`module_detail_page.dart`：失败卡
  `onRetry` 接助手（error 分支保持纯 invalidate）。
- `test/data_center/`、`test/agent/`（或 `test/storage/`）：T1-T8。
- 可选顺带：`settings_controller.reload()` 的 loadError 分支接同款助手。

---

## 2 裁定问题 2：D-B3-04 分叉机制穷举（计数 8 vs 列表 7）

### 2.1 已确认事实（输入）

- 同一只读浏览会话：21:15:49 `dataCenterCountsProvider` 首算读出体重 **8** 条（证据 05，像素双通道确认字形）；
  21:16:33 `weightListProvider` 首算的列表帧只见 **7** 行（2026-08-08…08-02，缺 08-01/130.0 斤；证据 06）。
- 两 provider 均非 autoDispose、各只算一次；底层同调 `PersistedWeightRepository.list()`；
  `_toRecord` 逐条转换无跳过无抛出；渲染 `rows.take(_visibleCount)` 页大小 20≥8、`weightRow` 无条件转行
  ——三口静态无丢行路径（主理人已核）。
- **关键旁证**：当轮走查 item 4 的 DOM 断言「×2 精确（含 130.0）」**通过**——即 21:16:33 同帧的
  a11y 树里**存在第 8 行**（130.0 斤），像素帧没有。DOM=8 / 像素=7 的矛盾是判责的核心线索。

### 2.2 机制穷举（存储/缓存/会话域逐项判定）

| # | 机制 | 判定 | 理由 |
| --- | --- | --- | --- |
| A | `StorageSession.load()` 会话内重读（两口之间重读盘） | **不可能** | `_loading`/`readState != 'initializing'` 双短路（persisted_data.dart:75-87）；引导后 readState 恒非 initializing，会话内无重读通道 |
| B | `exportBackup() → _loadNow()` 换库（storage_service.dart:889 直调、不走队列、会 setDB+重置 readState） | **本轮不可能 / 代码隐患属实** | 批 3 构建无导出入口（data_ops 批 7 移交未启用，handoff 裁定 #4）；只读浏览中无人触发。但这是全库**唯一**会话内主键重读+换库的现存路径，批 7 启用前必须按 §1.3 同款纪律串行化（见 R3） |
| C | `clearAll()` 重置库（:772-882，走 gate 不走队列，853 setDB） | **本轮不可能 / 同 B 登记** | 同上无入口；且清空会同时影响计数口，与「计数=8」矛盾 |
| D | `commit` 写失败快照回滚换库引用（:765-769） | **不可能** | 回滚内容=出队时快照，只会整体回到写前态（weights 仍 8 条）；且 21:15:49-21:16:33 只读窗口内无写（单位切换写在计数帧之前已出队完成；该写只动 `weightSettings` 不动 `weights`） |
| E | 种子推送与冷启动时序（adb 推信封文件） | **不可能造成同会话 8→7** | 种子在冷启动前就位（两帧 deviceId 同为 d-seedbatch3 的种子数据）；若会话中途推盘，无重读路径（见 A/B/C）→ 两口都读内存旧值，只会「双双一致」，不会分叉。唯一变体「进程被杀重启+磁盘恰为 7 条版本」与同一浏览流 44 秒、release APK 走查无重启证据矛盾，且重启会重置两口的首算语义 |
| F | 测试钩子残留 / dart-define 通道 | **不可能** | lib 内唯一 `String.fromEnvironment` 是 LLM key 注入（ai/key_store.dart:42），不触存储；`MemoryRawStore` 默认绑定被 main.dart 根层 `overrideWithValue` 覆盖（D-B3-03 修正后）——若覆盖失效，计数应为 0/0/0/0 而非与种子一致的 10/220/0/8 |
| G | `listOf()` 静默丢非 Map 条目（persisted_data.dart:146-154） | **不可能产生分叉** | 计数口与列表口同走 `repo.list() → listOf('weights')`，同一内存 db 同一过滤——任一丢条两口同时丢；且若第 8 条非 Map，a11y 树也不会有 130.0 行 |
| H | 内存 db 与磁盘不一致 + 某一口重读盘 | **不可能** | 主信封会话内重读路径仅 A/B/C，全部排除；todo 键每读走盘但与 weights 无关 |
| I | 两 provider 首算之间 db 被换的任何路径（汇总） | **不可能（存储域无路径）** | 会话内 setDB 调用点全集 = `_loadNow`(B) / `_rollback`(D) / `_recoverCorrupted`(无入口) / `clearAll`(C)，逐一排除 |
| J | **渲染/视口层（域外，必须记录）**：第 8 行已构建但未进入视口 | **可能（当前最可能解释）** | `module_list_page.dart:591-646`：「已经到底」是 Column 布局中**滚动区之外**的固定 footer，`hasMore = rows.length > visible.length`，8≤20 恒为假 → footer **无论滚动到哪都显示「已经到底」**。因此「到底之后无内容」只证明 footer 下方无内容，**不能证明列表只有 7 行**——第 8 行完全可能在滚动视口下沿之下已布局未入画；ListView.builder 惰性构建 + 默认 cacheExtent 足以让它在 a11y 树中存在（item 4 DOM 断言含 130.0）而像素帧不可见。这与 DOM=8/像素=7 的矛盾自洽，也与 quality.md「视口滚出不作为断言依赖」的既有纪律相印证 |

**存储域结论**：在已确认的代码与走查时序事实下，**同一会话内计数 8 / 列表 7 不存在存储/缓存/会话层的
分叉路径**（A-I 全排除）。分叉最可能出在取证链（视口/截图时机，机制 J），与 D-B3-01 不同根因——
**除非批 4 复跑实锤数据层 8 vs 7，否则不应并入 D-B3-01 修复**。

### 2.3 批 4 走查复跑的判别手段（一次复跑定责）

**一次性日志探针（全部 `debugPrint`，勿用 `print`——release AOT 树摇；日志经 `adb logcat -s flutter`
可采，逐条带时间戳与两帧对齐。建议以 `--dart-define=kStorageTrace=true` 门控，复跑构建带上）：**

| 探针 | 位置 | 输出 |
| --- | --- | --- |
| P1 | `core.setDB` 包装（或 storage 层换库点各一处） | `identityHashCode(db)`、`weights/ledgerEntries/items` 长度、调用点标记——**捕获窗口内任何换库**，是排除/实锤机制 B/C/D/I 的总闸 |
| P2 | `weightListProvider` 构建体 | 结果 `entries.length`、首/末条 `date+id`、`unit` |
| P3 | `dataCenterCountsProvider` 构建体 | weight 计数值 + 当时 `identityHashCode(getDB())` |
| P4 | `module_list_page._buildRows`（weight 分支） | `rows.length`、`visible.length`、`hasMore`、构建时刻 `scrollOffset/maxScrollExtent` |
| P5 | 帧采集规程 | 截图**前先滚到底**（断言 `offset == maxScrollExtent` 再截），a11y dump 与截图同一秒采集，两者都盖时间戳 |

**判定树（一次复跑即定责）**：

1. P1 在两口之间**无任何换库日志** 且 P2=P3=8 且滚到底后 8 行入画 → **D-B3-04 关闭为取证视口伪象**
   （机制 J 成立），修正当轮 item 4 DOM 断言口径为「滚到底后断言行数」；
2. P3=8 而 P2=7 → **存储域实锤**（内存读数分叉），按 P1 是否出现换库日志二分：有 → 直接按调用点定责
   （B/C/D 之某一，推翻 §2.2 对应判定）；无 → 内存库同引用两次读出不同长度，升级为更深层缺陷
   （并发撕裂），并入 D-B3-01 裁定域，先落 §1 方案再复验；
3. P4 显示 `rows.length==8` 且 `visible.length==8` 但像素仍 7 行 → 纯渲染/布局问题（行高、裁切、
   overscroll），转 UI 席位，与存储无关。

复跑环境注意：沿用 AVD 种子信封（仍在设备应用数据内）；复跑构建 = release APK + `kStorageTrace`
dart-define，不另起隔离栈。

---

## 3 风险清单

| # | 风险 | 缓解 |
| --- | --- | --- |
| R1 | 调用方时序写反（先 invalidate 后 reload）→ 重试假死 | 共享助手固化「先 await 后 invalidate」；T1 断言点重试后状态翻转 |
| R2 | 重载过渡态 `initializing` 被并发读穿透 → 读旧库伪装成功 | session `_reloading` 单飞遮蔽（主）；可选 ensureReadable 收紧（辅）；T7 |
| R3 | **既有同类隐患**：`exportBackup` 直调 `_loadNow`（:889）与 `clearAll`（gate 不走队列）都会绕开写队列换库/重读——与本方案并发纪律相悖 | 本裁定不修（无入口、批 7 域）；**登记为批 7 data_ops 启用导出/清空的前置条件**：必须先按 §1.3 同款串行化，handoff 裁定 #4 执行时带上本条。⚠️ **批 4 走查补记（D-B4-01，2026-11-23）**：「批 3 无入口」前提与事实不符——数据组导出/清空行已随批 3 上线（a33117c：settings_page.dart:697-756 实接 DataOps；走查实测清空账目可达强确认门）。隐患为**现存可达路径**，串行化时点建议前移（批 5 排期评估），批 7 前置地位不变 |
| R4 | Riverpod 3 provider 异常自动重试坑（批 3 裁定 #6） | reload 相关 provider 继续返回失败结果对象、不抛异常（现状已如此，维持） |
| R5 | release 无日志可观测性 | 验收依赖 T1-T8 + 设备走查（AUX-AC-10 路径）+ §2.3 门控探针 |
| R6 | 若 D-B3-04 复跑实锤存储域，本方案只提供「重读盘」入口，不自动解释分叉根因 | 按 §2.3 判定树 2 分支走，先定责再扩修复，不把两个缺陷捆成一个额度（quality 修复计数纪律） |
| R7 | `reloadFromDisk` 被未来调用方滥用为「强刷」 | 守卫硬编码失败态白名单；好档 no-op 是契约（T3），文档即契约 |

## 4 排除项（明确不做）

- X1 不做自动/后台/文件监听式重载——**只有用户点「重试」才重读盘**。
- X2 不触发 `recoverCorrupted` 自动恢复——重试只重读；「受保护恢复」是否做成显式按钮属产品决策，另行立项。
- X3 不改 `TodoStore` 语义——待办键本就每读走盘（`loadState` 无缓存），无此缺陷。
- X4 不改信封 schema/版本/迁移链/影子键/损坏副本/清空 journal 任何机制。
- X5 不引入第二把互斥锁、不新建第二条写队列、不动 `MaintenanceGate` 语义。
- X6 不做「好档强制刷新」——healthy 态 reload 恒 no-op（X1 的另一面）。
- X7 不顺手修 D-B3-04（批 4 首项复跑按 §2.3 定责）与 D-B3-05（批 4 主题轮同文件域顺手修）。
- X8 本裁定不改任何代码；批 4 实现由主理人另派工程席位按 §1.6/§1.7 执行，`lib/storage`/`lib/agent`
  的写权限届时随派发简报明确。

## 5 与既有裁定/纪律的关联

- 批 3 关账裁定 #8（D-B3-01 转交本裁定）、#10（D-B3-04 复跑归因，不一致则并入本裁定域）——本文即其交付。
- 批 3 裁定 #6（Riverpod 3 重试坑）→ R4 沿用。
- quality.md「两轮加一次架构修复」：D-B3-01 属首派架构裁定（转交处理），非修复额度重置。
- engineering.md「Flutter/Riverpod 已知坑」之 provider 覆盖根层（D-B3-03）→ §2.2 F 项判定依据之一。
