# 项目数据模型 · ②开发周期（本地存储，无表 / 集合）

模型版本：v1.1　契约依据：`architecture.md` §3.9（IF-project-01~04；本项目无 api-contract.md，理由见 architecture.md 文首）　需求依据：六模块需求 2026-11-06-3（expiry prd §7.5 与 F-07、todo F-07、expiry F-05；D-167 / D-187）　周期：DEV-project-20261113-01

本项目零后端（D-010），「数据模型」= 微信本地存储键集 + 导出信封。代码基线 `1a00e72`，行号为该基线实测，实现时以符号名为准。

---

## 1. 存储键清单

| 键 | 归属 | 形状 | 版本字段 | 本周期变化 |
|---|---|---|---|---|
| `shelf-life-manager-v1`（`storage.LS_KEY`） | 主库：expiry + ledger + weight 业务数据与共享偏好 | 对象；v4 现状 15 键 → **v5 目标 14 键** | `schemaVersion` | **v4→v5 迁移（D-187）**，见 §2.1 / §5 |
| `shelf-life-manager-v1_prefs`（`PREFS_KEY`） | 影子键，8 个标量：analytics、continuousMode、notify、dnd、threshold、everAdded、favHintOff、deviceId | 扁平对象 | 无 | 不变 |
| `shelf-life-manager-v1_corrupted`（`CORRUPTED_KEY`） | 主库损坏副本 | 主库原文 | — | 不变 |
| `ai.KEY_STORAGE` | 识别密钥 | — | — | 不变；永不进任何导出 |
| `shelf-life-manager-v1_todo`（`todoStore.TODO_KEY`） | 待办独立键 | `{version, tasks, updatedAt}` | `version: 1` | 键与信封**冻结不动**；新增两个只读消费方（组合备份、全量清空） |

无其他持久键。`weight-handoff.js` 是进程内内存交接，不落盘。

## 2. 结构定义

### 2.1 主库根对象

v5 恒为 14 键（expiry prd §7.5）；v4 = 下表 14 键 + `defaultTool` = 15 键。

| 字段 | 说明 | 本周期 |
|---|---|---|
| `schemaVersion` | 迁移版本号 | **4 → 5** |
| `threshold` | expiry 提醒阈值（取值集合 `storage.THRESHOLD_SET`） | 不变 |
| `notify`、`dnd`、`analytics`、`continuousMode` | 开关类偏好（同时在 prefs 影子键） | 不变 |
| `categories`、`items` | expiry 分类与物品 | 不变 |
| `deviceId` | 设备标识（缺失时 `migrate()` 兜底生成） | 不变 |
| `lastCategory`、`lastShelfByCat` | expiry 录入 / 筛选记忆态（定义见 expiry prd §7.5） | 结构不变；F-01-AC-12 要求删分类后清 `lastCategory` 失效引用 |
| `weights`、`weightSettings` | weight 记录与设置（v3 迁移段引入） | 不变 |
| `ledgerEntries` | ledger 记录数组（v4 迁移段引入） | 不变 |
| ~~`defaultTool`~~ | 默认工具 | **v5 删除**（D-187）；旧库读到即丢弃 |

各数组元素结构与金额 / 日期口径以对应 L1 模块（`core.js`、`ledger.js`、`weight.js`）为准，本周期不改；本文不重复定义。

三处必须写出同一份 14 键清单（现状三处各自手写，已出现漂移）：
1. `load()` 正常读盘的白名单合并（基线 `storage.js:167-172`，含 `defaultTool`）；
2. `load()` 损坏分支的 fresh 对象（`:188-189`，含 `defaultTool: null`）；
3. `clearAll()` 重置内存库的对象（`:574` 附近，含 `defaultTool: null` 且**缺 `ledgerEntries`**——现存缺陷，本周期修复）。

补一条单测断言「三处键集彼此相等且恰为 14 键」，防再次漂移。是否抽成单一常量由实现席定，本文只约束可观察结果。

索引 / 状态字段 / 敏感字段：不适用。主库不含密钥；状态规则在各模块 L1 内维护。

### 2.2 待办独立键（冻结）

信封：`{ version: 1, tasks: [...], updatedAt: <最后写入时刻毫秒> }`（`todo-store.js:224`）。`version` 是结构版本，`updatedAt` 是数据更新时间——键名与语义冻结（todo F-07「业务字段与生产序列化的接口约定」，TODO-IF-01）。四态读盘（READ_EMPTY / OK / CORRUPTED / BAD_VERSION）与 `isReadError()` 唯一判据不变。

`tasks` 元素字段：需求定义见 todo F-07「字段与数据」表；生产实际字段名本轮未逐一核对，T-todo-001 执行首步核对两者差异并回报，不得为对齐文档静默改名或丢字段。

### 2.3 导出面（三个）

| 导出面 | 键集 | 本周期变化 |
|---|---|---|
| L1 信封 `core.exportPayload()` | 11 键：schemaVersion、exportedAt、threshold、notify、dnd、analytics、categories、items、weights、weightSettings、ledgerEntries | 键集不变（本就不含 `defaultTool`）；`schemaVersion` 值随库为 5 |
| **App 组合备份** `storage.exportBackup()`（新增，IF-project-01） | 上述 11 键 + `todo` = **12 键**；`todo` = `{version, tasks, updatedAt}`，与待办存储信封同构，`updatedAt` 取存储原值 | 新增（D-167） |
| 独立待办导出（`pages/todo/export`，经 `utils/todo.js`） | 现状 `{version, updatedAt, tasks}`，其中 `updatedAt` 填的是导出时刻 | ARCH-02：`updatedAt` 改取存储原值，另**增** `exportedAt`（导出时刻）。主理人若裁定缩小范围，本行维持现状并登记偏差 |

三者均不含识别密钥。L1 信封既有地不含 `deviceId`、`continuousMode`、`lastCategory`、`lastShelfByCat`，保持。组合备份与独立导出共用 `utils/todo.js` 内同一信封构造函数，页面层不各拼一份。

### 2.4 prefs 影子键与损坏副本

不变。保持既有纪律：主键异步写 + 影子键同步写；损坏时先 `writeCorruptedCopy` 再 `save(db, true, {keepCorrupted:true})`；全量清空「落盘成功之后才删损坏副本」（expiry F-07）。

## 3. 状态与一致性

- 主库写入走统一串行写队列（CR-002）与三条硬纪律（零同步布尔回滚、success / fail 双分支、快照式回滚）。本周期不改写队列。
- 主库与待办独立键之间没有跨键事务。全量清空（IF-project-03）按固定顺序逐键执行，`failures` 如实列出失败项；存在失败项时不得显示完成状态。
- 待办读盘状态与组合备份：错误态（`isReadError` 为真）→ 备份失败退出，不以空数组冒充完整数据；`READ_EMPTY` 是合法空，可导出空 `tasks`。
- 模块级清空（清空待办 / 清空账目）只动本模块数据，与全量清空是两个操作；两者的会话临时态失效范围见 todo F-07、ledger F-06、expiry F-07。

## 4. TODO-IF-01 处置（ARCH-02，待主理人确认）

需求示意信封为 `{schemaVersion, tasks, exportedAt}`，生产为 `{version, tasks, updatedAt}`。需求明文要求②给出兼容读取 / 导出策略及时间字段，且不得为对齐文案静默重命名或丢弃存量字段。

1. **存储不迁移**：信封键名与 `version: 1` 冻结。改名需要对全部用户本机数据做一次写迁移，并改动四态判定所读的键，收益只是文案对齐，不做。
2. **导出补语义**：独立导出增加 `exportedAt`，`updatedAt` 回归「数据更新时间」原义。项目没有导入功能（todo O-12 未决），不存在读取兼容负担；已导出的旧文件不受影响。
3. **组合备份** `todo` 键取存储信封同构副本，键名即 `version`。
4. **不做别名读取**：生产从未写过 `schemaVersion` 键形态的待办数据，不加兼容读取分支（否则是死代码）。
5. **需求侧回写**：todo F-07 三处示意与原型 `prototype/index.html:4194` 由主理人安排回写；回写完成前不宣称「文档与生产同构」。
6. 实现前置核对：`todoStore.loadState()` 是否带出信封 `updatedAt`；未带出则只增字段，不改既有返回形状。

## 5. 初始化与迁移（v4 → v5）

### 5.1 变更点

| 位置 | 基线 | 目标 |
|---|---|---|
| `core.DEFAULTS` | `schemaVersion: 4`，含 `defaultTool: null` | `schemaVersion: 5`，无 `defaultTool` |
| `storage.migrate()` | 最高为 `v < 4` 段 | 追加 `v < 5` 段：删除 `db.defaultTool`，置 `db.schemaVersion = 5` |
| `storage.load()` 白名单 | 15 键，返回值带 `rawDefaultTool` | 14 键，返回值不再带 `rawDefaultTool` |
| 损坏分支 fresh 对象、`clearAll()` 重置对象 | 见 §2.1 | 同一份 14 键 |
| `app.js` | 脏 defaultTool 写回、落点分流 | 删除 |
| `core.resolveDefaultTool` | 存在并导出 | 删除 |

全新安装：直接以 `DEFAULTS` 建 v5 库，无迁移。

策略 = **读时在内存迁移 + 惰性落盘**（沿 v3→v4 先例）：`load()` 内完成 v5 化，随下一次正常 `save` 落盘；迁移本身不主动写盘。

白名单收窄与 `migrate()` 新段两者都要：`load()` 先做白名单合并再调 `migrate()`，正常读盘靠白名单丢弃旧键；`migrate()` 是导出的纯函数，被单测与 minicheck 直接调用，需自身完备。

### 5.2 性质与边界

- **幂等**：v5 库再次读取，`v < 5` 段不执行；重复执行 `migrate()` 结果不变。
- **只删一键**：迁移只删除 `defaultTool`，其余 14 键原样透传，不重排、不改值。
- **失败保留原数据**：迁移零写盘。后续落盘失败时走既有快照回滚，存储中的原 JSON 不变，下次启动重新迁移（幂等保证无副作用累积）。界面按既有纪律提示保存失败。
- **回退边界**：保证「v5 数据被基线版本（v4 代码，`1a00e72`）读取」安全——`schemaVersion` 为 5，v4 代码各 `v < N` 段均不触发；v4 白名单 15 键覆盖 v5 的全部 14 键；`defaultTool` 缺失解析为空，按 v4 语义落工具箱页。业务数据无损。
- **升降级往返**：v4 代码在 v5 数据上保存会写回 `defaultTool: null` 且 `schemaVersion` 仍为 5；再升回 v5 代码时 `v < 5` 段不执行，残留键由白名单丢弃——这是白名单必须收窄的原因。
- **不在保证范围**：回退到 v3 及更早代码。那些版本的白名单本就不认识 `ledgerEntries` 等后加键，属既有性质，须在交接中写明，避免误以为可任意回退。
- **唯一不可逆损失**：`defaultTool` 偏好值本身。这是 D-187 的产品决定，不是迁移缺陷。
- **停止条件**：无服务端步骤，无批量操作。发布侧的停止条件是 §5.3 用例任一未绿即不得进入后续批次。

### 5.3 测试要求（先红后绿）

顺序强制：先写用例并在基线代码上跑出红 → 留红例输出 → 再改实现 → 全绿。红绿证据均入 `docs/development/project/tests/DEV-project-20261113-01/`。

| # | 用例 | 基线预期 | 目标 |
|---|---|---|---|
| M1 | v4 库（含 `defaultTool:"ledger"` 与全部业务键）经 `load()` | 红：仍为 v4 且带 `defaultTool` | `schemaVersion === 5`；无 `defaultTool` 键；其余 14 键与输入逐一相等 |
| M2 | 对 v5 库再 `migrate()` | 新用例 | 深度相等 |
| M3 | v1 / v2 / v3 旧库长链迁移到 v5（扩展既有迁移用例） | 红：终态 v4 | 终态 14 键、v5 |
| M4 | 直接调 `migrate()` 传入带 `defaultTool` 的 v4 对象 | 红 | 键被删、版本为 5 |
| M5 | 回退边界：v5 的 14 键是 v4 白名单 15 键的子集（v4 清单作为历史夹具写在测试内；键集断言，非行为模拟） | 新用例 | 成立 |
| M6 | 往返：v5 库加上 `defaultTool: null` 残留键后经 `load()` | 新用例 | 内存库无 `defaultTool` |
| M7 | 迁移后首次 `save` 失败（沿 storage-queue 既有 mock 模式） | 新用例 | 存储原值不变；重试成功后落盘为 v5 |
| M8 | `load()` 白名单、损坏分支 fresh 对象、`clearAll()` 重置对象三处键集 | 红：`clearAll` 缺 `ledgerEntries`、三处含 `defaultTool` | 三者相等且恰 14 键 |
| M9 | `exportBackup()`：v5 库 + 3 条待办 | 红：函数不存在 | 12 键；`todo` 与待办存储信封同构；不含密钥 |
| M10 | `exportBackup()`：待办读盘错误态 / 合法空态 | 新用例 | 错误态失败退出；空态导出空 `tasks` |
| M11 | `clearAll()`：含待办数据时全量清空，以及待办键删除失败的分支 | 红：现状不清待办键 | 成功时待办键被清；失败时 `failures` 含待办项且 `ok` 为假 |

**用例归属**：M1~M8 → T-project-001；M9~M11 → T-project-002。改写：`export-default-tool.test.js` 的 `resolveDefaultTool` 用例删除，「导出不含 defaultTool」断言并入 M9 与 M1；其余命中文件按 architecture.md §7.4 清理。`minicheck :684`（migrate 真跑 v2→v4、15 键）在 T-project-001 随批改为 v5、14 键。

### 5.4 验证与恢复责任

- 实施：迁移本体（M1~M8）T-project-001；备份与清空编排（M9~M11）T-project-002。
- 验证：QA 独立复跑 §5.3 全部用例，并在微信开发者工具用一份真实 v4 存储快照做端到端读取（启动 → 各模块数据仍在 → 触发一次保存 → 重启仍在）。方案完成不等于已执行，未执行项如实标 NOT-RUN。
- 无服务端恢复脚本。用户侧数据兜底是导出 JSON；本周期组合备份补上此前缺失的待办出口（D-167）。
- 生产发布由用户执行，②不在用户真实数据上做任何操作。

---

历史入口：本文是开发侧首版数据模型（v1.0；v1.1 补用例归属与任务引用）。后续变更原因、D / AD-ID 与迁移影响写入 `history/data-model-changes.md`，正文只保留当前模型。
