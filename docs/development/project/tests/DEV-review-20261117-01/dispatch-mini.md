# 小程序开发派发简报（主理人）

- project_root: `/Users/LXH/claude/CC Helper`；package_root: `/Users/LXH/.codex/skills/fused-mp-dev-team`，磁盘2026-11-16-channel-boundaries-v4；实际角色加载版须注明unknown或实读依据。
- cycle: DEV-review-20261117-01；授权D-220；context=`docs/requirements/WORKING-CONTEXT.md`顶部C-019；总并发2含主会话，全树同时仅1子代理，不再委派。你不是代码库唯一工作者，不回退他人改动。
- 必读：包coding/delivery/visual/wechatide职责章节；本周期qa-intake.md；架构师即将交付的 `docs/development/project/tasks/T-review-001.md`及更新后的architecture/data-model适用章节。未收到主理人确认契约就绪前不实施依赖该契约的源码。
- 只读：审查原件 `.e2e/reviews/2026-11-17-full-project-review.md` 与 `.evidence/`、当前六模块对应F/AC/handoff、已有tests/及tools/守卫。报告里的旧探针会覆盖旧log，禁止直接重跑覆盖；已有本轮复现已就绪，不需再原样证明旧缺陷。
- 视觉：`prototype/index.html`及模块design-direction/design-tokens，按受影响页面/状态定位，沿现有设计；长PRD/原型/i18n不默认全文读取。新错误/恢复状态保留现有布局风格，必要截图实际读取。
- 生产写入唯一所有者：你，限任务书所列 `miniprogram/app.js`、`utils/`、`pages/`、必要`i18n/`及根`project.config.json`失效编译入口。必要共享新模块先说明与架构方案对应。禁止写tests/断言/tools门禁/需求/其他周期报告；无需依赖改动，若确需先报主理人指定。可写本周期实现回执与作者日志。
- Git: HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd起；初始生产/tests无改动；已有需求与③测试工作区改动全保留，不暂存/提交/push/reset/stash。交付可复查diff，不为取基线造提交。
- 分段: 主理人实际派发指定A或B；A=CR001～010及已就绪DQ，B=CR011～015。每段形成可运行结果后移交QA，不把其他段混入无限自查；按根因核关联消费者，不只改报告样例。
- 作者验证: 先现有相关Node测试、原反例的正确行为自查与同因消费者，再适用编译/模拟器；记录命令/版本/实际结果，不能把旧REPRODUCED脚本报错当全组修复成功。测试预期/夹具因正确契约需迁移交QA，不改业务迎合已确认错误断言；缺测试可用有限作者探针记录而不代写正式QA结论。
- 计数: 初始development/integration/CR均0；已正式交付的已知缺陷修复若有效回归仍失败沿同一BUG记录，不靠报告后缀重置。初始模块内自查与环境缺口分列。
- GUI可在主理人明确交接后使用：CLI `/usr/local/bin/wechatide`；官方文档根 `/Applications/wechatwebdevtools.app/Contents/Resources/app.asar.unpacked/wechatide-skill` v0.3.11；clientName Codex；05:05已核equal/loginExpired=false/cliTokenRequired=false。实际IDE项目 `/Users/LXH/claude/CC Helper/miniprogram`，现有AppID wxf4ae013f03f2847c；最近页overview/pageId7；无pendingTask。根目录touristappid配置不能用于GUI入口，不改现有AppID/索权。操作前按角色文档核当前包/页，保护原有数据，不把真实密钥打印进日志。共享IDE仅一人操作，结束回传页面/Mock/数据恢复/在途写并释放；不要关闭后续QA需用的窗口。
- 完成回传：实际改动、根因与同因范围、源码清单/摘要或可复现diff、作者验证、IS_PASS及未验证范围、运行现场/资源/下一段。达到本段退出条件即结束，不扩展成通用重构或新验证框架。
