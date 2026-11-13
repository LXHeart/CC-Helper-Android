# C-015 · ②开发周期启动（2026-11-13）

## 用户原话与授权

- 入口指令：「[$fused-mp-dev-team] 根据需求文档和原型开始开发吧」（2026-11-13，本会话）。
- 启动询问答复（主理人按②团规范询问，用户当日答复）：
  - 并发：**6**（总并发，含主会话；子代理上限 5）。
  - Git 基线：**先提交收口**——需求侧未提交改动（C-008~C-014 累计）先提交，作为干净的开发基线。

## 主理人执行记录（2026-11-13，Asia/Shanghai）

1. 接入核验：读 WORKING-CONTEXT（C-014 检查点）与②团规范（orchestration / concurrency / documents / runtime）。入口判定=**全新开发（IMPL-②）**：六模块需求 2026-11-06-3、原型 2026-11-06-4 修订1（15144 行）齐备；六模块 `development_handoff_path` 均 unknown（未启动生产开发），即未决表 IMPL-② 登记的「用户派 fused-mp-dev-team」时刻。
2. 工作区核验：未提交改动全属需求侧（docs 168 + prototype 2〔含 dist〕+ README + tools 闸门脚本 10 + package.json 补 jsdom devDependency + package-lock），**`miniprogram/` 零改动**，与 C-014「生产/core 未改」一致。
3. 快速闸门串行实跑全绿：selfcheck ✅ / dod_coverage 无阻塞 ✅ / minicheck ✅ / verify-optimize 28 项 ✅ / mutation-precheck 661/661 无死变异 ✅（全量 mutation-check 未跑，沿需求侧既有纪律；npm test 未重跑）。
4. 提交收口：commit **`1a00e72`**（286 文件 +32318/−7705，含 189 未跟踪评审/走查证据文件），工作区归零。**仅 commit 未 push**（push 待用户授权）。
5. 周期登记：cycle-id **`DEV-project-20261113-01`**（project 外壳为跨模块周期责任席，模块产物挂同一 cycle-id）；并发预算 N=6 / 子代理上限 5 写入 WORKING-CONTEXT C-015 节；决定 **D-212** 入台账。

## 范围依据（主理人盘点，待架构师 WF1 精确拆解）

- **IA/外壳**：D-185（去倒计时占位、core.TOOLS 清理）、D-186（今日总览第一页五入口、`pages/tools` 退役、app.json overview 提首）、D-187（defaultTool 全链移除 + 导出 schema **v4→v5 bump + 迁移** + 受牵连测试约 10 文件改写）；D-191~D-198（首页重设计、左侧五模块抽屉、程序级今日总览四模块概览、独立四快捷）。
- **模块增量**：D-199~D-201（C-012 ledger 优化 + C-014 D-206 备注弹窗）；D-202~D-204（C-013 todo/weight 优化）；D-205/D-207/D-209~D-211（C-014 单返回、todo 按钮居中、expiry 七功能有限优化）；D-208/D-210（统一应用设置中心按模块分组 + 来源返回）。
- **杂项清理**：D-167（设置页「待办」区块 + exportPayload 补 `todo` 键）、D-168（todo/weight 权限弹窗补「去设置」）、D-179①（app.wxss:99 衬线选择器组）、D-180 界内部分（miniprogram 注释旧称谓）、`kit/prototypes/core.js:15/:243` 旧称谓、D-187 连带（`kit.TOOL` defaultable 标记清理）。
- 生产基线 `1a00e72`：36 页 + custom-tab-bar + utils 18 模块（架构师实测 18 文件，纠正常见误记 19）+ tests 37 文件（572 用例，npm test）。

## 风险路由（主理人初判，WF1 复核）

schema v4→v5 属本地数据迁移（用户可见数据破坏风险维度）→ 本周期按**标准偏高防**编排：WF3 三审（正确性/安全/测试有效性）+ 评审官裁定；每批完成后即验证留证，不留 WF2 末尾集中自查。

- 生产上线/提审仍由用户执行；L3 真机 119 条由用户按 H-04 执行，②侧只负责可本地验证范围。
