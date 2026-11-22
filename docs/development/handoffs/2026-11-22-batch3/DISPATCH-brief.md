# 批 3 派发简报 · 设置页 + 只读数据中心 + persona 文案轮（client-aux-b3）

- **角色ID / 实例任务名**：fused-android-client / `client-aux-b3`
- **业务结果**：两页族上线（设置八分组、数据中心四模块列表/详情只读）+ persona 文案三项收口；`flutter analyze` 0 问题、全量单测绿（含新增）。
- **项目根 / 共识**：`/Users/LXH/claude/CC-Helper-Android`；唯一工作共识 `docs/android/WORKING-CONTEXT.md`（恢复指针基线 `73149fc`）。
- **必读**（先读再动手）：
  1. `docs/android/architecture/development-plan.md` §4「批 3」行、§2 模块映射、§3 工程结构/契约（C-1~C-8）
  2. `docs/android/requirements/aux-ui.md` 全文（AUX-AC-01/02/04/08/09/10/11/12 为主；AUX-AC-03/13 只做行 UI，行为归批 6）
  3. `docs/design/design-spec.md` §3（设置页结构——退出条件含与 §3 一致的截图对照，由主理人设备走查承担）与数据中心相关节
  4. `docs/development/handoffs/2026-11-22-batch2/README.md` §六（移交上下文）
- **代码基线**：`73149fc`（main）。工程 `cc_helper_app/`（Flutter/Riverpod，minSdk 26）。
- **工作包**：
  1. **设置页**（`lib/settings/`）：八分组（AI 能力/通知/瘦了么/保质期/显示组容器/语言/数据组容器/隐私与关于）；密钥行=本机存储+掩码+**备份排除说明**；单位切换=显示换算不重算（B1.2/B1.7）；替换 `lib/chat/placeholder_pages.dart` 占位（app.dart 路由挂载）。
  2. **数据中心**（`lib/data_center/`）：首页四入口；四模块列表（筛选/分页，读侧走批 2 真实仓 `lib/agent/persisted_data.dart`，**只读纪律**：详情只展示+「到对话中修改这条」引导）；空/载/败三态（损坏态 AUX-AC-10 对接 `lib/storage/` 既有 recoveryRequired）。
  3. **persona 文案轮**：① `lib/chat/prompts.dart:78` 附近「查到期」超承诺——**改文案**（需求未承诺规则模式查询句式，权威族无查询分支，AF-2 已证），同步审空流引导文案同款措辞；② 规则模式文案过 OV-2/OV-3 口径审计（如实/不假成功）；③ **G-02 冷启动定位最新**：重启后视口自动落最新消息（现已有持久化历史，可写真断言；widget 测试 + 实现）。
- **可写文件**：`lib/settings/**`、`lib/data_center/**`、`lib/chat/prompts.dart`、`lib/chat/chat_page.dart`（G-02 与入口）、`lib/chat/placeholder_pages.dart`（删除/替换）、`lib/app.dart`（路由挂载）、`test/settings/**`、`test/data_center/**`、`test/chat/**`（G-02 断言）。共享文件（如确需）先报主理人。
- **禁止改动**：`lib/core_logic/**`、`lib/storage/**`、`lib/agent/**`、`lib/ai/**`、`tools/node_golden/**`、`test/l1_golden/**`、`docs/**`（简报本身除外不写）。
- **测试要求**：单测=设置读写与信封联动、单位切换显示不重算、密钥掩码/清除、数据中心列表分页与三态、G-02 定位断言；不新增金样本；**AVD/构建/MCP 不归你**（主理人收口走查），你只需 `flutter analyze`+`flutter test` 全绿。
- **并发/资源**：本实例单线程；不起模拟器、不构建 APK、不跑集成测试（重型设备会话由主理人串行执行）。
- **完成条件**：上列工作包全实现、analyze 0、`flutter test` 全绿（当前基线 209 例，只增不减）、回传报告含改动清单+测试结果+你对 AC 的自评表（PASS/未测-原因）。
- **回传**：结论、产物清单、测试输出摘要、未完成项、下一步建议。异常不空转：阻塞超 15 分钟写检查点回报主理人。
