# DISPATCH-qa-b8 · 批 8 测试设计与 AC 台账派发（qa-b8-plan）

> 派发：主理人 · 2026-11-25。基线：`12a6591`（批 7 收口；607 测试绿 / analyze 0 / 守卫双绿）。
> 本阶段（Phase 1，**只设计与台账，不执行**）交付：
> 92 AC 全量去向台账 + 批 8 测试计划 + 真机矩阵移交清单 + API 档位测试计划。
> Phase 2（设备证据判定）待主理人走查回传后另行派发，届时复用本阶段产物。

## 一、角色与边界

- 角色ID：`fused-android-qa` · 唯一实例任务名：**qa-b8-plan**。
- 项目根 `/Users/LXH/claude/CC-Helper-Android`；包根 `cc_helper_app/`。
- 唯一工作共识：`docs/android/WORKING-CONTEXT.md`；阶段计划：`docs/android/architecture/development-plan.md` §4 批 8。
- **允许写**：仅 `docs/testing/cycles/2026-11-25-batch8/`（本阶段四个文件，见 §四）。
- **禁止**：业务源码、其他 docs、测试代码；**不执行** flutter test/build、不碰 AVD/MCP、不 git commit。
- 不自行再委派；所有结论落盘到本席文件，消息只回路径+≤200 字摘要。

## 二、必读输入（先读，再设计）

1. AC 权威：`docs/android/requirements/overview.md`、`agent-chat.md`（CHAT-AC-01~34）、
   `agent-tools.md`（TOOL-AC-01~25）、`aux-ui.md`（AUX-AC-01~18）、`proactive.md`（PRO-AC-01~15）、
   `open-questions.md`（只作已收口引用，不新增 AC）。**共 92 AC**。
2. 既有证据：`docs/development/handoffs/2026-11-22-batch0` ~ `2026-11-24-batch7` 全部 README/DELIVERY/REVIEW；
   `docs/testing/cycles/2026-11-23-batch4/5/6`、`2026-11-24-batch7` 的 TEST-PLAN/RESULTS；
   `docs/testing/defects/`（全部缺陷状态）。
3. 需求确认与决策：`docs/android/history/decisions.md`（AD-001~AD-014）。
4. 测试资产现状：`cc_helper_app/test/` 目录结构（84 个测试文件、607 用例）与
   `cc_helper_app/integration_test/`；只读，不运行。
5. 已知未验项：批 5 NR-1~5（真机麦克风/权限页/域名）、批 6 NR-B6-1~6（ROM 通知面/Doze/自启动/recents/准点页/强停）、
   批 7 AF-5 真机面；`docs/testing/L3真机验收清单.md` 属旧小程序周期，**不得混入 Android 分母**。

## 三、产物内容要求

### 3.1 `AC-MATRIX.md`（92 行，唯一分母）
每行：AC 编号 | 一句话判据（引需求文件章节/行号）| 验证手段（自动化用例/设备 TC/两者）|
批 0~7 已验证据（文件+行/TC 号；无则写「无」）| 批 8 去向（`本轮实测` / `有效历史证据采信` / `有据不适用` / `待验-NOT-VERIFIED` / `待验-BLOCKED`）|
采信依据（版本未变/影响面未触及；**必须具体到文件或行为**）| 风险与备注。
纪律：
- **不得**把「有测试用例」直接写成 PASS；已有证据必须能指回具体 RESULTS/TC 或测试文件+用例名。
- 真机专属能力（麦克风/真实 ASR/ROM 通知面/Doze 等）标 `待验-BLOCKED` 或 `待验-NOT-VERIFIED`，**不得 N/A**。
- 发现 AC 无任何证据、或证据与当前代码版本不符 → 在备注中显式标红（这将是交付门的缺口清单）。

### 3.2 `TEST-PLAN.md`（批 8 设备走查计划）
- Wave 0 环境：release 构建 + sha256 + `aapt2 dump resources` 图标门禁、pm clear 全新态、权限、key 注入（§5.5 阶梯 b 沿用批 6/7 口径）、设备终态还原。
- Wave 1 **D-B7-02/03 关闭复验**：数据中心（模块清空四例 + 清空全部）即时归零/空态；分享取消中性文案；分享成功/失败三态；清空失败/取消不变。逐条断言与证据命名。
- Wave 2 **回归抽样**：覆盖 92 AC 中「本轮实测」项的高风险子集（对话闭环/四模块工具/设置/主题/通知/简报/导出/清空/语音无麦降级），给出 TC 编号、操作、断言、观察通道；可复用批 6/7 TC 编号的写「复用 TC-xxx + 本轮增量断言」。
- Wave 3 **性能复测**：与批 1 基线对照（冷启动 3203ms / janky 19.4% / p99 550ms / PSS 134MB）。
  给出精确命令与取样口径：`adb shell am force-stop` + `am start -W`（冷启动，≥3 次取中位）、
  `dumpsys gfxinfo <pkg> reset` + 滚动/发送若干消息后读 janky%、`dumpsys meminfo <pkg>`（PSS）。
  判定口径：AUX-AC-08 维持定性「无明显卡顿到不可用」；**劣化 >30% 或出现 ANR/白屏>2s 记缺陷**（主理人 AD-015 登记口径），基线数据并列展示。
- Wave 4 设备终态还原与证据清单（命名 `{NN}-tcXXX-描述.png`，目录 `evidence/`）。
- 每 TC 三态判定（PASS/FAIL/BLOCKED/NOT-RUN），**不虚报**；执行主体=主理人（MCP），QA 判证据。

### 3.3 `REAL-DEVICE-MATRIX.md`（真机矩阵移交清单）
合并去重：批 5 NR-1~5、批 6 NR-B6-1~6、批 7 AF-5 真机面 + AF-9 OEM 强制浅色 + 其它 ROM 风险
（权限弹窗形态/永久拒绝、应用详情页落点、准点授权页、通知动作按钮折叠、自启动与电池白名单、
Doze/省电、recents 划除、强停、ROM 剪贴板长文本限制、麦克风采集源/采样率）。
每行：ID | 来源 | 关联 AC | 风险 | 验证方法（真机步骤）| 期望 | 状态（一律「待验（真机）」）| 移交说明。
另附：**执行主体=用户/QA 真机人工**；本团不要求用户真机，不代填「已验」。

### 3.4 `API-LEVEL-PLAN.md`（档位测试建议）
minSdk 26 → targetSdk 36 的代表档位（建议 26/28/30/33/34/36）测试计划：每档验什么
（通知权限/渠道、准点闹钟、SAF、剪贴板、后台限制、深色三档）、如何建 AVD、资源与时间预估、
**本轮只登记不执行**（本机资源约束；唯一实跑档位=API 36 AVD）。

## 四、完成条件与回传

- 四个文件落盘于 `docs/testing/cycles/2026-11-25-batch8/`；
- `AC-MATRIX.md` 行数 = 92（另附统计：本轮实测/采信/不适用/待验 计数）；
- 缺口清单（无证据/证据过期/与当前代码不符）单列一节，供主理人派修复或补证；
- 回传：四文件路径 + ≤200 字摘要（92 行统计、主要缺口、建议）。
- 停止条件：输入读完仍无法判定的 AC，标「无法判定-需补证」并说明缺什么，不猜。
