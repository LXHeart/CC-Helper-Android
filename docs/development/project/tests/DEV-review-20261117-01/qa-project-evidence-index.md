# QA 工程首轮冻结索引

cycle DEV-review-20261117-01；fix_attempt_id PROJECT-GATES-01；执行 QA 测得全。

- 主报告：qa-project-record.md（六门槛3 PASS /3 FAIL，真实退出及方法错误）。
- 逐项31失败及13锚迁移：qa-project-classification.md；原检查名称/行号/夹具位置：qa-project-failure-markers.json。
- 生产BUG017/018：qa-project-bugs.md；只读源片段：qa-project-source-excerpts.txt。
- 完整有效运行前缀：qa-project-npm-run1、selfcheck-run1、dod-run1、minicheck-run1、precheck-run2、optimize-run1；每个均为 .json/.stdout/.stderr 三件。
- 无效方法执行前缀：qa-project-precheck-run1 三件 + invalid.json，保留，不计为有效precheck。
- 独立前置诊断：qa-project-prerequisite-probe.cjs及.json/.stdout/.stderr。只证明真实load前后资格差异、终局重复保护、出口无合成密钥、ready scanner结果；不是31条重跑。
- 数字独立实测：qa-project-independent-counts.json（253全量名单、52 test.js名单、原TAP959），未同步文档。
- 起始976输入：qa-project-input-files.json / input-baseline.json；生产35与执行436沿B-02独立原manifest。
- 收尾差异：qa-project-final-verification.json；活动history严格追加：qa-project-history-drift.json / history-appended.txt / history-end-snapshot.md。
- 结束976独立快照：qa-project-end-input-baseline.json，聚合ece791101c9644448115d99a1dc5350bebbfc3f88d2a39f7379ffdbc148e20dd。仅activity history与起始不同；此快照不替换起始输入。
- 释放回执：qa-project-release.json。全部记录PID退出、无在途门禁、未取得GUI、未启停服务。
- 运行封装：qa-project-run.py。原始输出不是tail拷贝，exit来自真实child.wait。

本索引及全部qa-project文件由qa-project-evidence-files.json / evidence-baseline.json冻结；清单本身和baseline不自引用。正式测试/工具迁移、源码UX修复、后续新运行分别建立新段，不能覆盖这里的初红。B-02原记录仍独立保留。本段冻结后QA停止写入。
