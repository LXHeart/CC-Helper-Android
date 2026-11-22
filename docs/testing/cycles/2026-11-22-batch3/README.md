# 批 3 测试周期 · 设置页 + 只读数据中心 + persona 文案轮（2026-11-22）

> 基线上一个提交：1fd60b7（批 2 交付）。批 3 座位产品由 client-aux-b3 交付，
> 主理人核收+设备走查+缺陷修复后关账。恢复入口：`docs/android/WORKING-CONTEXT.md`。

## 一、验证范围与结论

| 层 | 范围 | 结果 |
| --- | --- | --- |
| 静态 | `flutter analyze` | 0 issues |
| 单测/组件 | 全套 `flutter test` | **234 通过**（含批 3 新增：settings 14 / data_center 7 / chat_cold_start 2 / chat_key_startup 2 + D-AF2-01 回归 2） |
| 设备走查 | AVD `Fused_Android_API_36`（API 36，1080×2400），release APK | 见下表，**全项通过**（两处缺陷修复后复验） |

### 设备走查明细（种子信封：220 账目 / 8 体重 / 10 物品，deviceId `d-seedbatch3`）

| # | 项 | 判定 | 证据 |
| --- | --- | --- | --- |
| 1 | G-02 冷启动定位最新消息 | 通过 | `01` |
| 2 | 设置页八分组渲染 + 种子值加载（阈值 7 天/身高 170/单位/免打扰时段等） | 通过 | `02`/`03` |
| 3 | AUX-AC-04 单位切换 公斤→斤（选择器/就地提示/不重算口径） | 通过 | `04` |
| 4 | 体重模块按「斤」换算显示（65.0kg→130.0 斤 … ×2 精确，标注录入单位公斤，「已经到底」） | 通过 | `06` |
| 5 | 数据中心四入口计数（10/220/0/8，与种子一致；读取失败不造数口径在场） | 通过 | `05` |
| 6 | 账目列表分页（20/页「上拉加载更多」已触发翻页）+ 筛选三件套 | 通过 | `07` |
| 7 | 筛选空态（收入→「还没有记过账」+「清除筛选」） | 通过 | `08` |
| 8 | 账目只读详情（七字段含来源=手动/是否修改过=否；唯一操作「到对话中修改这条」） | 通过 | `09` |
| 9 | 「到对话中修改这条」深链回聊天页并预填草稿 | 通过（DOM 口径） | — |
| 10 | AUX-AC-10 坏档三态：损坏信封→「数据中心读取失败/数据没有被改动」+ 重试；恢复好档后**冷启动**恢复 | 通过 | `10` |
| 11 | AUX-AC-01 保存密钥→掩码 `sk-d••••6789`→横幅**即时**消失 | 通过（D-B3-02/03 修复后） | `11` |
| 12 | AUX-AC-02 清除密钥（强确认三行）→未配置→横幅**即时**回来 | 通过 | `12` |
| 13 | 已配 key **冷启动**→横幅不误报（启动异步补载修正） | 通过（D-B3-03 修复后） | `13` |

> 证据等级说明：本轮走查以 a11y 树（DOM 级，L3）+ 截图存档（L2 供后续人眼复核）为证；
> 视觉席位承载模型缺失（见 WORKING-CONTEXT 遗留），像素通道仅用于异常诊断（红屏判色 98.4% `#880000`）。

## 二、缺陷台账（本周期发现）

### D-B3-01（P2 · 转交批 4 前存储层裁定）数据中心「重试」不重读盘
- 现象：主信封损坏→失败卡正确；**修复磁盘文件后点「重试」仍失败**，唯一恢复途径=重启应用。
- 根因：`StorageSession.load()`（`lib/agent/persisted_data.dart:75-87`）`readState != 'initializing'`
  即返回缓存态——任何失败态（corrupted/badVersion/ioError）下重试都不重读盘。
- 影响面：`dataCenterCountsProvider` 等所有走 `ensureReadable` 的读口。
- 处置：**不在批 3 修**（`lib/storage`、`lib/agent` 是批 3 座位禁区；重装载涉及全局库对象
  并发纪律）。转交：批 4 前由主理人派存储层裁定「守卫式 reload（走写队列串行化）」方案。
- 设备验证：失败态如实显示 ✓、不写不清（磁盘原样保留）✓、冷启动恢复 ✓。

### D-B3-02（P1 · 已修复+回归）对话框控制器过早 dispose → 保存密钥整树红屏
- 现象：走查 AUX-AC-01 点「保存」瞬间 a11y 树塌成 ErrorBox，截图判色 98.4% 暗红
  （Flutter 错误屏）。**AUX-AC-01/02 设备级被堵死。**
- 根因：`showSettingsTextInput`（`lib/settings/settings_widgets.dart`）在 `await showDialog`
  返回时即 `controller.dispose()`——而 `showDialog` 的 Future 在 pop 时完成，**退出动画仍在
  引用 TextField** → 动画期读已销毁控制器 → `A TextEditingController was used after being
  disposed.` 级联塌树。本地复现测试取到同款异常全栈。
- 修复（主理人落地）：控制器生命周期移入 `_SettingsInputField`（StatefulWidget），
  随输入框真正卸载（=退出动画完成）才 dispose；确认按钮经 `GlobalKey` 读值。
- 回归：`test/settings/settings_dialog_test.dart`（真实对话框路径：点行→输入→保存→
  过场动画帧断言无异常+掩码行出现）。设备复验：保存/更换/清除全流程无红屏（证据 11/12）。

### D-B3-03（P1 · 已修复+回归）密钥口嵌套 ProviderScope 覆盖不可见 → 横幅误报
- 现象一（运行时）：保存密钥成功但降级横幅不消失，直到发下一条消息。
- 现象二（冷启动）：已配 key 重启后横幅仍误报「本地规则模式」。
- 根因（两层）：
  1. `CcHelperApp` 的**嵌套 ProviderScope 覆盖 `keyStoreProvider`** 对
     `connectivityProvider` 的依赖解析**不可见**（探针实证：ConnectivityNotifier 读到
     `UnconfiguredKeyStore`；本地按生产结构复现一致）。
  2. `bootstrapStorage()` 只装信封不装密钥文件；`ConnectivityNotifier.build()` 只在构建时
     读一次 `hasKey` → 启动首帧必为 noKey；保存/清除也不通知状态机。
- 修复（主理人落地，4 点）：
  1. `lib/main.dart`：密钥口覆盖**上移根层** `keyStoreProvider.overrideWith((ref) => ref.read(fileKeyStoreProvider))`（子容器继承根覆盖；删除 app.dart 嵌套 scope）；
  2. `lib/ai/key_store.dart`：抽象口加 `ensureLoaded()`（默认空实现，不破坏既有实现/测试）；
  3. `lib/settings/key_store.dart`：`FileKeyStore` 覆写 `ensureLoaded`；
  4. `lib/chat/chat_controller.dart`：`ConnectivityNotifier` 启动未装载则异步补载修正（一次性护栏）；新增 `reportKeyConfigured/reportKeyCleared`；
  5. `lib/settings/settings_controller.dart`：保存/清除成功即时通知状态机。
- 回归：`test/chat/chat_key_startup_test.dart`（生产结构：已配 key 冷启动横幅不误报 /
  未配 key 如实显示）；`test/settings/settings_test.dart` 新组（保存→即时 normal、清除→
  即时 noKey、启动未预载→装载后自动修正）。设备复验：证据 11/12/13。
- ⚠️ 连带修正：批 3 关账将「app.dart 嵌套 ProviderScope」原裁定（保留）推翻——实测有缺陷。

### P3 观察项（不阻塞，记档待批 7 文案轮）
- 筛选空态标题与真空态共用「还没有记过账。」——筛选下实为「筛选后没有账目」更准确
  （action 已按状态切换「清除筛选」；`module_list_page.dart:512/581`）。

## 三、已知限制与本轮测试口径

- **AppBar 吞点现象**：设置页顶部若干行（如「显示单位」「输入密钥」）滚到悬浮 AppBar
  条带（约 y≤273）下方时，点击被 AppBar 吸收——自动化坐标点击需点行下半部；**真机用户
  视觉上同样存在「行顶部在条带下点不到」的窄区**（半透明悬浮条带遮挡约 130px）。记 P3
  观察项待批 4（主题轮）评估是否加滚动安全边距（`Scrollable.ensureVisible` 边距）。
- 走查键盘输入用 ASCII 哑密钥（`sk-dummy-batch3-not-a-real-key-…`）——真实 MiniMax key
  全程未进入会话/命令行（PE-5/OV-7）；横幅判定只看「是否配置」不校验真实性。
- 单位切斤后坏档测试**还原了种子信封**（单位偏好随信封回滚为公斤）——测试副产物，
  非回归；换算显示在还原前已验（证据 06）。

## 四、资源收尾

- AVD `Fused_Android_API_36` 走查后已 `emu kill`；种子/坏档临时文件已清理；
  设备侧应用数据保留（密钥已清除，留干净未配置态给下一批）。
