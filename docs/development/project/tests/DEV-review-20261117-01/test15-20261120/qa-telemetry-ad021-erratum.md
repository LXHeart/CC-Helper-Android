# AD021：TF11修前失败归因勘误

2026-11-20，QA /root/qa_test15_intake。只改qa-fields-migration.md的归因文字；原版本完整保存在qa-telemetry-before-fields-migration.md。正式review-test15-fields.test.js、原TAP、5PASS/13FAIL与修后18/254结果保持不变，不重跑GUI。

| 原表述 | 准确观察 / 原件 | 勘误 |
|---|---|---|
| TF11/12合写“截断/反馈新建编辑与60字可提交故障命中原红” | qa-fields-before-target.tap:318/339两TF11（new/edit），均在n=0输入handler返回值undefined≠空串处停止；栈指review-test15-fields.test.js:88，尚未运行51/60分支 | 两TF11自动before红只能证明返回值不满足此断言，不作为51/60截断/反馈原症状已自动复现 |
| TF12与TF11混为同类截断红 | 同TAP:360，TF12在60字稿保存后预期写入数1、实际0，栈指测试:92；这是独立60字可提交/持久化路径 | TF12红独立列出，不借其证明TF11后续分支已运行 |
| “13个失败为行为断言”易被读成13条原症状均被命中 | 5PASS/13FAIL事实准确；断言失败不等于每项均执行到原症状 | 改为13项均为断言错误非缺模块/helper，同时明确TF11提前停止；不改数字或日志 |

真正截断原症状证据：qa-intake.md:35追溯③ `F/round-1-c/EXP-C-note60-confirm-check.json`，真实输入60、控件maxlength140/form60、禁存；TF11修后真实input0/50/51/60→0/50/50/50及51/60提示见qa-fields-record.md:52和其原生json。本段仅纠正证据归属，不重新主张这些旧证据是当前新执行，也不改TF11组织或扩emoji规则。

AD021为纯文案勘误，按R/test15-worklist-round-1.md§3及原T判据提交root机械核对；不是新源码失败，不记新修复尝试。旧全文与精确diff供引用方核对。
