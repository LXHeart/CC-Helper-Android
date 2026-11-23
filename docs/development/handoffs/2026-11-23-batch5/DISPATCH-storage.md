# 批 5 派发简报 · client-storage-b5（D-B4-01 串行化 + OBS-B4-01 热区全行化）

> 主理人派发（2026-11-23）。依据：批 4 交接 §四 1/2 + 架构裁定
> `docs/android/architecture/2026-11-23-storage-reload-ruling.md` §1.3 与 R3（含批 4 补记）。
> 恢复入口：docs/android/WORKING-CONTEXT.md。

## 一、角色与边界

- 角色ID / 实例任务名：fused-android-client / **client-storage-b5**。
- 项目根：`/Users/LXH/claude/CC-Helper-Android`；工程根：`cc_helper_app/`。
- 业务结果：**导出/清空与写队列并发不再存在绕队换库路径**（D-B4-01 关闭的工程侧前提）；
  设置行整行可点（OBS-B4-01）。
- 本批与 client-voice-b5（语音全链，改 `lib/ai/`+`lib/chat/`）并行，文件域不相交。

## 二、任务 1：D-B4-01 · R3 串行化落地（P2）

**缺陷**（批 4 登记）：R3 原前提「批 3 无导出/清空入口」失效——数据组导出/清空行已随批 3 上线
（settings_page.dart 实接 DataOps），以下两条**现存可达路径**绕开写队列换库/重读：

1. `exportBackup()`（storage_service.dart:913-943）：:917 **直调 `await _loadNow()`**
   （不走队列；会 setDB 换库+重置 readState）；
2. `clearAll()`（:798-910）：走 MaintenanceGate 不走队列，:898 `setDB(cleared)` 换库。

**修法**（裁定 §1.3 同款纪律，方案已定，照做）：

- **复用既有 `SerialWriteQueue`，不引入第二把锁/第二条队列**（X5 纪律）。换库/重读临界体
  排进 `queue.submit`，与 `commit`/`save`/`reloadFromDisk` 互斥；发起顺序即完成顺序。
- **clearAll**：gate 时序与语义**原样保留**（close→清→open、undo journal、失败恢复分支），只把
  「setDB 换库+状态重置」的临界段排进队列；gate.close 在入队前（挡住新写入口），队列排空后
  才换库。具体编排由你定，**测试必须证明**：在途写先完整落盘（或回滚）再换库、无交错撕裂。
- **exportBackup**：`:917 _loadNow` 改为经队列执行（对齐批 4 `reloadFromDisk` 的排法）；注意
  `_loadNow` 注释「exportBackup 自己占着队列时用」的历史语义——排进队列后在临界区内直接调
  `_loadNow` 是安全的（队列临界区内 submit 直接执行，既有纪律）；死锁自查必须做。
- **失败语义不变**：重读仍坏→保留旧内存态如实报失败（§1.3.4）；导出 12 键、todo 读失败整体
  失败等行为断言不动。
- **T 系列**：批 4 的 T1-T8（守卫式 reload）必须全数仍绿（回归）；新增 D-B4-01 用例：
  - 慢写在途（fake raw store 延迟注入，沿 T2 手法）触发 exportBackup/clearAll → 时序流水断言
    无交错（先完整落盘/回滚，后换库）；
  - export 与 clearAll 并发互斥；
  - 行为不变量：导出 JSON 12 键逐键、清空后 readState='empty'、journal 可回滚。

## 三、任务 2：OBS-B4-01 · 设置行热区全行化

**现象**（批 4 走查）：设置行（主题/语言/单位行等）**上半非热区**——InkWell/点击命中域与视觉行
不对齐，点行上段不响应（裁定 F 已实证：行上半非热区+AppBar 非悬浮）。

**修法**：命中域**全行化**——整行（含 padding 区）可点；不改变视觉（令牌/间距不动）。检查
settings_page.dart 行组件的命中结构（Material+InkWell 包裹范围 vs 文本区域），对齐 Material
标准 ListTile 式全行热区。改法自选，回归测试：widget 测试断言整行区域命中（如 tap 行上沿触发
回调）。注意 material_ui 独立包的实际组件集。

## 四、本席禁区

- `lib/ai/`、`lib/chat/`、`lib/agent/`、`lib/data_center/`、`lib/theme/`、`lib/tokens/`、
  `lib/core_logic/`：**voice-b5 在改**（chat/ai 域）或非本批范围。
- `lib/storage/` 其他文件（queue.dart/maintenance_gate.dart 等）：**语义不动**（X5：不新建锁/队列）；
  确需动 `queue.dart` 先回传主理人。
- `pubspec.yaml/lock`；不动 AVD/模拟器；不 git 提交。
- 不改 clearAll 的用户可见行为与文案；不改导出格式。

## 五、坑清单与纪律

1. **单写者接力**：`settings_page.dart` 批 4 由 client-theme-b4 写（+541 行，含锚点制反馈）——
   你是批 5 该文件唯一写者，接手前通读现有结构（反馈锚点=组id.行id 渲染在触发行下方，勿破坏）。
2. **Riverpod 3 provider 异常自动重试坑**（批 3 裁定 #6）：失败返回结果对象不抛异常（现状维持）。
3. **kStorageTrace 探针**（批 4 加的 P1-P4 debugPrint 门控探针）保留可用；你若在换库点动代码，
   P1 探针语义（setDB@clearAll 等）保持输出正确。
4. 测试基建：`test/storage/`（T1-T8 在此）、`test/settings/`；FakeRawStore/MemoryRawStore 沿用。
5. **重型串行**：定向 `flutter test test/storage test/settings` + analyze；全套由主理人集成点串行跑。

## 六、输入基线与必读

- 代码基线：`61a5ec0`（批 4 收口）+ 本批并行改动仅 voice-b5 域（与你无交集）。
- 必读：裁定文档全文（§1.3/R3 优先）；storage_service.dart（exportBackup/clearAll/queue/canWrite/
  reloadFromDisk 相关段）；persisted_data.dart `reloadFromDisk`（批 4 落地的排队范本）；
  settings_page.dart（行组件+数据组+锚点反馈）；批 4 交接 README §二 H/§四 1-2。
- 测试参照：test/storage/ 批 4 T1-T8 用例（慢写注入手法在 T2）。

## 七、交付与回传

- 交付文档：`docs/development/handoffs/2026-11-23-batch5/DELIVERY-storage.md`。
- 回传主理人：改动点清单（文件:行为）、定向测试结果（数字）、T1-T8 回归结果、
  clearAll/export 编排时序说明（供 QA 设备走查对表）、未决项。
- 完成条件：D-B4-01 两路径均经队列串行化且有并发测试实证；OBS-B4-01 全行命中有测试；
  T1-T8 回归全绿；analyze 0。
