# 接入与派发参数卡 · TEST-review-20261119-01

- project_root=/Users/LXH/claude/CC Helper
- package_root=/Users/LXH/.codex/skills/fused-mp-test-team
- context_path=/Users/LXH/claude/CC Helper/docs/requirements/WORKING-CONTEXT.md C-020
- decision_log_path=/Users/LXH/claude/CC Helper/docs/requirements/history/decisions.md D-222
- conversation_log_path=/Users/LXH/claude/CC Helper/docs/requirements/history/conversations/2026-11-19-test-review-start.md
- requirements_path=docs/requirements/{project,expiry,ledger,todo,weight,kit}/requirements与prd.md；各自handoff.md及根handoff.md。project/expiry/ledger/weight 2026-11-16-4；todo/kit 2026-11-06-3。
- development_handoff_path=docs/development/project/handoff-dev.md；contract_path=architecture.md v2.1 §3.9（本地IF），模型data-model.md v2.0。
- prototype_path=prototype/index.html 2026-11-06-4修订1；design_direction_path/design_tokens_path=各模块prototypes/design-direction.md及design-tokens.md；platform_risks_path=各模块platform-risks.md。
- testing_root=/Users/LXH/claude/CC Helper/docs/testing；state_path=其下cycles/TEST-review-20261119-01/state.md
- development_reviews_path=docs/development/project/reviews/DEV-review-20261117-01；legacy_code_review_path=.e2e/reviews/2026-11-17-full-project-review.md（风险线索，不能当执行证据）
- requested_scope=本次开发内容全周期，depth=core；TC/AC选集以设计三件套v1.0为准，主理人审核后执行。
- baseline=inputs/source-baseline.json，198实际生产文件含未提交改动；开发530文件清单全部匹配，原件inputs/dev-baseline-check.json；HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd。
- runtime_capabilities=官方MCP未检出，/usr/local/bin/wechatide CLI skill-call；官方内置资料/Applications/wechatwebdevtools.app/Contents/Resources/app.asar.unpacked/wechatide-skill，version=0.3.11；clientName=Codex；success/loginExpired=false/versionRelation=equal/cliTokenRequired=false。原生view_image工具已提供但视觉席实际能力待首批核验。
- actual_project=/Users/LXH/claude/CC Helper/miniprogram，AppID=wxf4ae013f03f2847c，compileType=weapp；当前无该工程runtime。旧隔离副本不在项目列表；未动旧窗口。无本任务后台服务/写入/pendingTask。
- authorization_ref=D-222+用户本次直接指令；本地可逆模拟器与测试资产已授权，原值快照后精确恢复；额外付费识别/真实外发/真实相册未授权则只阻塞相关用例。不得修改业务源码、依赖/构建配置，不执行工程门禁与生产发布。
- concurrency=N=2（含主会话），本轮用户来源；任务树/root，子代理上限1；宿主总4扣主1=3，生效1；所有席不得再委派。活动记录只在state维护。
- resources=GUI由执行席独占，持权后主理人不再查CLI/切页；API/本地wx无需Web席；各席写入独立专业文件，结束后交回。
- output=设计师仅三件套；执行席仅当前cycle的results/screenshots/fixtures；视觉只读JSON由主理人署名原样代存；裁决官report/acceptance-report/缺陷C；主理人管理其他索引与缺陷A/B。
