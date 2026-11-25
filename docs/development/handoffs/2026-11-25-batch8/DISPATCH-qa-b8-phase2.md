# DISPATCH-qa-b8-phase2 · 批 8 证据判定与 92 AC 去向核销（只读业务代码 · 可写测试周期文档）

- 派发：主理人 · 2026-11-25。对象：批 8 设备走查已执行部分 + 两个缺陷修复（D-B8-01 已闭、D-B8-02 修复待复验）。
- 执行记录（首要输入）：`docs/testing/cycles/2026-11-25-batch8/RESULTS.md`（§〇 构建绑定 + 总表 + 偏差/阻断/缺陷）。
- 证据：同目录 `evidence/`（图/文/命令输出）。
- 计划：`TEST-PLAN.md`；台账：`AC-MATRIX.md`；真机：`REAL-DEVICE-MATRIX.md`。
- 实现交付/复核：`docs/development/handoffs/2026-11-25-batch8/DELIVERY-parser-b8.md`、
  `REVIEW-correct-parser-b8.md`、`REVIEW-testing-parser-b8.md`、`DELIVERY-prefs-b8.md`（待出）。

## 任务（只判定，不改业务源码）

1. **逐 TC 判定**：按 RESULTS 总表与证据，给每个已执行 TC 四态结论（PASS/FAIL/BLOCKED/NOT-RUN）+ 一句依据；
   FAIL 必须指到断言与证据文件。对“部分执行”的 TC 拆分断言级结论（如 TC-102 四域 PASS/偏好 FAIL 待修）。
2. **92 AC 去向核销**：在 `AC-MATRIX.md` 上把“本轮实测”按实际结果改写为
   `本轮实测-PASS / 本轮实测-FAIL(缺陷) / 本轮实测-部分(缺项) / 未执行-NOT-RUN / BLOCKED`，
   更新 §1 统计表（92 = 各态之和，分母不变）；TOOL-AC-20 按 kit 两路径（成功/表外）与逻辑测试分列。
   未执行 TC 对应的 AC 不得因“有计划”写成 PASS。
3. **缺陷闭环状态**：D-B7-02/03 是否关闭（D-B7-02：写后刷新 + 清空即时归零 + 取消不变；D-B7-03：三态文案）；
   D-B8-01 修复 + 两席复核 + 最终构建复验；D-B8-02 修复复验（等主理人回填最终构建结果后再落）。
4. **RESULT 终判**：写 `RESULTS.md` §七“QA 判定”段：逐域 PASS/FAIL/BLOCKED 计数、阻断项清单、
   对“交付门”的建议结论（PASS / 条件 PASS / REVISE / NOT-VERIFIED）与未覆盖项移交。
5. 真机矩阵核对：语音 8 条 BLOCKED、NR-D1~D15 是否覆盖；PRO-AC-11 7 日 NOT-VERIFIED 保留。

## 边界

- 可写：`AC-MATRIX.md`、`RESULTS.md`（只追加判定段/改去向列，不改写执行事实）、`REAL-DEVICE-MATRIX.md` 备注。
- 只读：业务源码/测试/evidence/其他 docs；不 git commit；不碰设备；不自行再委派；不跑重型构建。
- 结论必须可复核：每条 TC 判定指到 TC 行 + 证据文件；对主理人执行记录中的“待补/待复验”如实保留。

## 回传

≤200 字摘要：逐 TC 三态计数、AC 四态计数、阻断/未覆盖清单、建议结论。
