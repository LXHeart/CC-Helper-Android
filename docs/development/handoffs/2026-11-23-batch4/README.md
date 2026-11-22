# 批 4 关账 · 深色三档 + 主题全量 + D-B3-01 守卫式 reload + D-B3-05（2026-11-23）

> 派发：`DISPATCH-brief.md`（client-theme-b4）+ 前置裁定（fused-android-architect，
> `docs/android/architecture/2026-11-23-storage-reload-ruling.md`）；席位交付：`DELIVERY.md`
> （client-theme-b4）、`DELIVERY-storage.md`（client-storage-b4）；走查与缺陷：
> `docs/testing/cycles/2026-11-23-batch4/README.md`。恢复入口：`docs/android/WORKING-CONTEXT.md`。

## 一、交付物（本批合入）

- **三档主题状态机**（C-4 / §7.3）：`lib/theme/theme_preferences.dart`（新）——轻偏好
  `cc_helper.theme_mode`（SharedPreferences，**不进主信封**）、Memory/Shared 双实现、
  异常降级 Memory、`bootstrapTheme()`（2s 超时兜底 system）；`lib/app.dart`
  `AppThemeModeNotifier` 构造注入 initialMode + 先改态后落盘；`lib/main.dart` 冷启动
  `bootstrapTheme()` → **根层** override 双 provider（防闪白：偏好先于 MaterialApp 首帧）。
- **设置页主题行 + D-B3-05 锚点制反馈**：`lib/settings/settings_page.dart`（+541 行）——
  反馈锚点=组id.行id、渲染在触发行下方、跨组不显示；开关关态改 surface-sunken/line/text-2。
- **主理人裁定 A 落地**：`lib/theme/app_theme.dart`——`surfaceContainerHigh=surface`
  （消 M3 组件 seed 派生紫调面底）+ `dialogTheme`（surface 面底 + 1dp line 描边 + r-md 圆角，亮暗同构）。
- **D-B3-01 守卫式 reload**：`lib/agent/persisted_data.dart` `reloadFromDisk()`（守卫式：
  仅读失败态放行、排既有写队列临界区内直接执行、不带 recoverCorrupted、失败保留旧内存库、
  deviceIdFresh 同任务落盘、`_reloading` 单飞遮蔽）；`lib/data_center/data_center_controller.dart`
  共享助手 `reloadStorageAndRefresh`（先 await 后 invalidate）+ 三页 9 处 onRetry 接线
  + ensureReadable 过渡态兜底。
- **kStorageTrace 门控探针**（D-B3-04 判别用）：`lib/storage/storage_service.dart`
  P1 换库/P2 列表读数/P3 计数读数/P4 渲染行数+滚动位（debugPrint，AOT 可达）。
- **测试**：新增 28（三档/主题行/偏好 12 + 守卫式 reload T1-T8 14 + 重试行为级 2）→ 全套
  **262 绿**；analyze 0；check_tokens 142/142；scan_bare_colors 0。
- **裁定 B 测试时钟纪律**（三处）：`tool_flow_test` 幂等键日期改 `todayIso()` 同源取值
  （agent 层时钟不走 coreNow）；`alerts_golden_test`/`l1_mirror_test` 静音件钉
  `coreNow=2026-11-22`（金样本导出日，prevNow/try/finally）。

## 二、主理人裁定清单（批 4）

| # | 事项 | 裁定 |
| --- | --- | --- |
| A | AlertDialog/M3 组件面底 seed 派生紫调（脱离令牌） | **已落地**（app_theme.dart:89/108-114）：surfaceContainerHigh + dialogTheme 对齐令牌；亮暗双 leg 像素核验过（浅=08，深=#262220 面 + #332E29 描边逐像素可见） |
| B | 三测试时钟隐患（日历滚动假红） | **已落地**（见 §一 末条）：双时钟链纪律（core 层 coreNow / agent 层 todayIso）入档，后续涉日期测试沿用 |
| C | 存储席决定 2（storage_service 引 flutter/foundation） | **接受**（仅 debugPrint 探针依赖，AOT 树摇安全；不挪文件） |
| D | 存储席决定 1（设置页 reload 顺带项不做） | **接受**：设置页 loadError 真实触发源是密钥文件而非主信封，接助手亦 no-op；如需「重试真触达盘」另立任务 |
| E | D-B3-04 复跑归因 | **关闭（视口伪象）**：探针三口一致 + 滚到底第 8 行入画（maxScrollExtent≈117px）；批 3 走查 item 4 DOM 断言口径修正为「滚到底后断言行数」（P5 规程入档） |
| F | 裁定 #9（批 3 AppBar 吞点 P3） | **关闭（坐标伪象）**：行上半非热区 + AppBar 非悬浮（body 排其下）；不落 ensureVisible 边距 |
| G | D-B3-05 锚点制 | **验证关闭**：三路径设备实证（单位/主题/清空确认），锚点提示在触发行下方同组可见 |
| H（新） | **D-B4-01（P2）**：R3 前提失效——数据组导出/清空入口已随批 3 上线（a33117c 实接 DataOps），`exportBackup→_loadNow`（绕队列换库）与 `clearAll`（gate 不走队列）为**现存可达路径** | **登记升级**：裁定文档 R3 已补记；串行化时点建议前移（批 5 排期评估），批 7 前置地位不变 |
| — | **R3 批 7 前置登记**（architect 裁定）：批 7 data_ops 启用导出/清空前必须按裁定 §1.3 同款串行化；因 D-B4-01 前提已变，见上行 | 执行时带上裁定文档 R3 行（含批 4 补记） |

## 三、设备走查结论

**10 项全过**（明细与 24 件证据见 cycle README §一）：AUX-AC-15/16/17/18 全实锤
（冷启动像素 33.4 深色 / 手动档即时压系统 / uimode 双向实时 231.3↔244 / force-stop 冷启动
382 帧零亮帧不闪白+档位持久）；§7.3.3 组件逐项过（对话框亮暗双 leg 像素级、chips、确认卡、
未读角标、发送键 primary 实底白字 6.25:1 实算、primary-deep 仅文字/描边）；**1 组件缺口**：
Toast 无 UI 消费者（storage.lastToast 留痕未上屏）→ 转后续组件批次。设备终态还原
（跟随系统/浅色/公斤），AVD 已释放。

## 四、批 5 交接要点

1. **D-B4-01 评估**（P2）：R3 串行化是否提前至批 5（入口已在、隐患现存；见裁定文档 R3 补记）。
2. **设置行热区全行化评估**（OBS-B4-01）：InkWell 命中域与视觉行对齐（主题/语言/单位行均复现上段不响应）。
3. Toast UI 消费者（§7.3.3 缺口）与排队胶囊实机触发条件归后续组件批次（LLM 路径需真密钥场景）。
4. 带上批 3 裁定 #6（Riverpod 3 重试坑）与批 4 裁定 B（双时钟链）纪律。
