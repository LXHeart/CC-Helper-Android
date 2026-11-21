# 全项目工程验证派发准备（主理人）

仅实际派发消息确认当前代码/测试基线后执行；当前B1/B2未全部就绪，不代表本文件授权立即跑。周期DEV-review-20261117-01、N=2含root；你是唯一活动QA，不再委派，不回滚他人编辑，无提交/push/reset/stash。项目/包根与职责沿dispatch-qa.md，architecture当前v2.1；任务T-review-001 §3的既定门槛。

在B段回归和就绪修复齐备后，冻结当前生产/测试/工具显式清单并核对，保留初始9000bd6及用户已有文档修改身份。顺序串行执行 npm test → node tools/selfcheck.js → node tools/dod_coverage_check.js → node tools/minicheck.js → node tools/mutation-precheck.js → node tools/verify-optimize.js。mutation-precheck是独立脚本；不得传给mutation-check当flag，也不盲开数小时全量变异。涉及实际规模数字时才按项目既有docnums入口有据同步/验证。

每步保存真实命令/cwd/起止时间时区/Node退出码/未截断原输出、pass/fail/skip/cancel及源码测试版本，别让后置cat/tail覆盖退出码。保留所有初红。共同前置失败先诊断；不把大套件绿当逐AC覆盖。源码错误交mini；测试/工具有明确契约依据可由QA修，但列原→新→独立AC/IF→反例与新结果，不只删断言或接受现代码。工具文档锚变动须保留断言的行为区分力，必要局部反向测试。最终当前基线是否仍有缺口按实际报，不能把已知平台/视觉未验换成PASS。

自然检查点为完整一轮工程命令结果与分类/可执行修复路由，不扩③独立验收、不新启服务或GUI（除实际另行授权）。无变更时不重复此前有效子组；有改动仅重验影响组及必要统一门槛。写qa-project-*测试报告/原日志/终态候选证据索引，正式报告明确当前采用哪一次输出；历史全量907/891+16只保留历史身份。结束停写并交审查就绪包。
