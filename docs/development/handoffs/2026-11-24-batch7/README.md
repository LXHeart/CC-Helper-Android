# 批 7 交接 README · 备份导出 + 清空 + 数据收口（设备走查收口）

> 主理人收口 · 2026-11-24。基线 `bc7c92b`（批 6 收口）；走查结果全量见
> `docs/testing/cycles/2026-11-24-batch7/`（TEST-PLAN.md + RESULTS.md + evidence/ 25 件）；
> 实现交付细节见同目录 `DELIVERY-data.md`（R1~R14 风险台账），三审意见同目录
> `REVIEW-{security,correct,testing}.md`。

## 一、批 7 范围与结论

- **范围**：C-8 契约 storage 层实装——导出三通道（剪贴板/share_plus/SAF 文件，
  MethodChannel ACTION_CREATE_DOCUMENT 零新依赖）+ clearAll 持久 undo journal（D-221
  协议移植）+ `DataClear.clearModule` 下沉 storage 层（消除 ClearScope/ModuleKey 双枚举）
  + 清空对话历史（对话顶栏溢出菜单，设置页无入口）。
- **结论**：**19 TC 全部执行，判定 PASS（206/209 的 UI 计数一条归 D-B7-02）**；无跳项、
  无虚报。AC：AUX-AC-05/06/07/14 + CHAT-AC-08/09 全过；AF-5 AVD 面 PASS（真机归批 8）；
  C-8 退出条件（信封逐键一致）双保险成立。
- **门禁谱系**：实现席定向绿 → 修复轮后全套 **607 测试绿 + analyze 0 + 守卫双绿 +**
  **变异 24（23 红 + 1 复合覆盖登记）+ release `4121c9f0c345d692`（aapt2 图标门禁 ≥1）**。
  **实现席全程未 git 提交，收口提交由主理人执行。**

## 二、审查与修复轮（一批一修复，未二次立案）

- 三审并发（security/correct/testing）；security 复核补一节 §九：排除三行
  （新名 aikey/旧名 `ai_key` 双保险/clear_undo）在云备份+设备迁移两域独立复核 **PASS**。
- 修复回流 F1~F11：**D-B7-01**（键名 `ai_key`→`aikey` 与 JS 权威逐字一致；旧名一次性
  迁移：新名先写后删旧名、写失败保留旧名，任何时刻不丢密钥）为安全席 S1 阻断项的闭环。
- 审查承载偏差：review 三席派发即败（`magpie/auto/glm-5.3`→linuxdo-临时 凭据失效）→
  **general-purpose 独立席承载同版审查指令**（独立性=独立上下文+只读纪律），已登记。

## 三、设备面实证要点（后续批次可直接采信的事实）

1. **D-221 journal 协议**：中断恢复实证——合法 journal+删 main/prefs 槽位 → 冷启动自动
   还原（main/prefs/todo 全还原、absent 槽如实、**journal 消费**），恢复后与普通冷启动
   **逐语义一致**（唯一差异=批 6 通知编排正常置位 `alerted`，对照实验排除还原特有行为）。
2. **夹具纪律（复用必读）**：journal 槽位值必须是**文件原文字符串**（`FileRawStore.read`
   口径），存成解码对象会触发诚实 pending `restoreFailed`（该行为本身已作为正向证据记录，
   RESULTS §三.2）。
3. **AD-014 实证**：清空全部保留用户偏好——threshold/notify/dnd/analytics/continuousMode/
   deviceId 随新库带入（证据 21/22）；prefs 槽文件删除属 5 槽协议设计内。
4. **导出三通道字节级一致**：剪贴板 ↔ SAF 文件逐字节一致（40,576 字符 AF-5 长库）；
   todo 读失败=整体失败如实；无 key 降级态可导出（731B）。
5. **SAF 通道**：ACTION_CREATE_DOCUMENT 在 AVD API 36 系统文件 UI 可用，取消路径反馈如实。
6. **清空对话历史**：chat 键独立（不入 clearAll 5 槽）；流空态+降级引导如实；
   设置页反向断言成立（AUX-AC-14）。

## 四、遗留与移交

- **D-B7-02（P2）**：数据中心进程内清空后计数陈旧（模块清空+清空全部同根因；重启归零
  已证）→ client-data-b7，批 8 开工前闭。
- **D-B7-03（P3）**：分享通道用户取消后文案不实 → 同轮修复复验。
- **AF-5 真机面**：剪贴板长 JSON 在真机 ROM 的表现 → 批 8 真机矩阵。
- **R13（DELIVERY）**：JS 有公开口 `recoverPendingClear`、Dart 运行时恢复走
  `reloadFromDisk`（设置页重试路径），非完全等价——如实登记，后续按需补口。
- **305（清空后通知落点）**：BLOCKED（正当）——本批未发通知无残留可点，批 6 域回归
  已在批 6 收口覆盖。

## 五、批 8 恢复入口

1. `docs/android/WORKING-CONTEXT.md`（恢复指针，钉批 7 收口哈希）。
2. 测试资产：`docs/testing/cycles/2026-11-24-batch7/`（TEST-PLAN 可作批 8 数据域回归底稿）。
3. 缺陷台账：`docs/testing/defects/D-B7-02`、`D-B7-03`（均回流 client-data-b7）。
4. AVD：Fused_Android_API_36 已关停（数据保留）；设备终态：通知 granted / 准点 revoked /
   key 注入态保留（新名文件，勿进日志/证据）/ unroot。
