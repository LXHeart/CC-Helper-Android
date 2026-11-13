# T-project-002 App 组合备份、全量清空扩展与待办信封（mini-frontend，utils 层）

周期：DEV-project-20261113-01　输入基线：同 T-project-001　代码基线：commit `1a00e72`（以 T-project-001 产出为新基线）
派发上下文：主理人派发简报 + 本文件；设计依据 `../architecture.md` §3.9（IF-project-01/03/04）、`../data-model.md` §2.2~§4。

依赖：T-project-001　关联：D-167（备份补 `todo` 键 + 待办区块的存储侧）、D-187 连带（信封不含默认工具）；expiry F-07-AC-12~14（全量备份 / 清空的存储侧）、todo F-07-AC-03/05/08/13　契约：IF-project-01、IF-project-03、IF-project-04　估计文件：`utils/storage.js`、`utils/todo.js`、`utils/todo-store.js`、`tests/` 2~3 个（storage / todo-store / todo 相关 + 新用例落位）

## 任务目标

utils 层具备三项能力且单测全绿（先红后绿）：
1. `storage.exportBackup(now)` 产出 12 键组合备份信封（11 键 L1 信封 + `todo`），待办读盘错误态时失败退出。
2. `storage.clearAll()` 扩展为清待办独立键（经 `todoStore.clear()`），`failures` 如实报告。
3. 待办信封构造统一：组合备份与独立导出共用 `utils/todo.js` 内同一构造函数；独立导出增 `exportedAt`、`updatedAt` 取存储原值（ARCH-02 方案 a；裁定 b 时本子项裁剪，见 blockers）。

本任务只动 utils 层与测试；页面接线归 T-project-004（设置中心）与 T-todo-001（导出执行页）。

## 实现要求

- **范围（要改）**
  1. `utils/storage.js`：新增 `exportBackup(now)`（IF-project-01：`core.exportPayload()` 结果 + `todo` 键；`todo` 值 = 待办存储信封同构副本，`version` / `tasks` / `updatedAt` 原样；错误态抛出或返回失败对象，由调用方给用户提示——返回形态在实现时定，但错误不得被吞）；`clearAll()` 逐删清单增加待办键（复用 `todoStore.clear()` 以同时清其内存态），返回结构扩展；新增 `require("./todo-store.js")`（依赖方向 storage → todo-store → todo，无环，已核）。
  2. `utils/todo.js`：抽出信封构造函数（建议名 `exportTasksPayload(tasks, opts)`，返回对象；`exportTasksJSON` 调它再序列化）；按 ARCH-02 方案 a 调整 `exportTasksJSON`：`updatedAt` 取调用方传入的存储原值、新增 `exportedAt`（导出时刻）。若主理人裁定方案 b：不改 `exportTasksJSON` 行为，构造函数仅供备份使用。
  3. `utils/todo-store.js`：核对 `loadState()` 是否带出信封 `updatedAt`；未带出则只增返回字段，不改既有字段。
  4. 测试：data-model.md §5.3 的 M9、M10、M11 + 独立导出信封语义用例（`exportedAt` / `updatedAt` 各自语义）；`exportTasksJSON` 既有用例按新形状改写并重锚相关 mutation 锚（以实跑为准）。
- **范围（不做）**：设置中心 UI 与调用（T-project-004）；`pages/todo/export` 页（T-todo-001）；`core.js`（任何改动都禁止——逐字节副本约束）。
- **依据**：data-model.md §2.2/§2.3/§4；todo F-07「随 App 备份导出」行与 :66 接口约定段。
- **约束**：待办信封键名冻结（`version` / `updatedAt`，不重命名、不 bump）；识别密钥不进任何导出；错误态不得伪装成功；`clearAll` 既有顺序（主键成功才继续）不变。
- **阅读范围**：`utils/storage.js` 的 `clearAll` / exports 段；`utils/todo-store.js` 全文；`utils/todo.js` 的导出段（`:704-722`）与 `normTasks`；data-model.md §3/§4。
- **执行段**：① M9~M11 红例 → ② `exportBackup` + `clearAll` 扩展 → ③ 信封构造统一 → ④ 全绿 + grep（`exportTasksPayload` 单一来源）。
- **公共层使用**：沿用 `core.exportPayload()`、`todoStore` 四态；不新建文件（新用例并入既有测试文件或按最小新文件，计入 docnums 联动）。

## 完成标准

- [ ] M9~M11 与独立导出语义用例先红后绿留证
- [ ] `npm test` 全绿；轻量六闸中受影响者（mutation 锚在 `todo.js` / `storage.js` 的项）重锚后绿
- [ ] 错误态与空态两条路径都有用例（不以空数组冒充完整备份）
- [ ] 回传：文件清单、红绿证据、`exportBackup` 的错误返回形态说明（供 T-project-004 接线）、ARCH-02 裁定执行情况
- [ ] 开发自查不代替 WF3 三审与 QA 复跑

## 给主理人的回执栏

{实际完成状态 / 偏差 / ARCH-02 裁定影响 / 移交 T-project-004 与 T-todo-001 的接口说明}

## 模块验证与协作边界

| 模块 / 切片 | 前置依赖 | 适用命令 / 操作 | 必需结果 / 证据 | 失败时暂停的依赖 |
|---|---|---|---|---|
| M9~M11 + 导出语义用例 | T-project-001 | `npm test` | 红绿两份输出 | T-project-004、T-todo-001 |
| 受影响闸门 | 本任务改动 | `node tools/mutation-precheck.js` 等轻量闸 | 绿 | 后续 |

- 风险 / 审查维度：数据安全（备份完整性、清空范围）——正确性审查重点；无跨区写入。
- 视觉依据：N/A。
- 可写路径：`miniprogram/utils/{storage,todo,todo-store}.js`、`miniprogram/tests/`。`tools/mutation-check.js` 仅在锚失配时按实跑结果重锚。
- 集成 / Git 负责人：主理人指定唯一提交人。

## 就绪与切片验收

- 切片结果：设置中心与导出执行页所需的全部存储侧能力就绪并被单测锁定。
- 状态：pending
- blockers：T-project-001 完成；ARCH-02 裁定未决时，第 2 项的信封调整段搁置（备份与清空两段不受影响，可先行）。
- 就绪条件：T-project-001 移交基线；`todoStore.loadState()` 返回形状已核对。
- 首条验证：M9 红例（`exportBackup` 未存在时调用报错 / 用例失败输出）。
- 本批收口：utils 层全绿后解锁 T-project-004 与 T-todo-001。
- 业务回链：todo F-07-AC-03/05/08/13（存储侧）→ M9~M11；expiry F-07-AC-12~14 存储侧 → M11；完整 AC 待页面接线后由 QA 验。
- 新增支撑设施：无。重构例外：不适用。
