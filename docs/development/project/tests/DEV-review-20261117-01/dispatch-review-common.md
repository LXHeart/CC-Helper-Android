# 独立发现共同事实简报（待实际派发冻结基线）

主理人准备文件，不自动授权执行。阶段WF3 / DEV-review-20261117-01 round-1。实际派发给出具体维度、同一冻结生产/测试/工具清单与核验命令，所有独立发现期间禁止实现漂移。项目 /Users/LXH/claude/CC Helper；包 /Users/LXH/.codex/skills/fused-mp-dev-team。高风险：本地数据破坏/恢复、并发读改写、金额与隐私密钥；正确性/安全/测试有效性各独立检查，评审官后裁。N=2包含root，全树仅1活动子席，不得再委派。你不是唯一工作者，不回退编辑，不提交/push/reset/stash。

隔离：每席新建并显式fork_turns=none；不读父会话/作者过程聊天/其他维度报告、历史审查清单、worklist或包含观点的通配扫描。共享文件系统只靠阅读范围约束，非技术不可见。只能写自己维度reviews/DEV-review-20261117-01/round-1-{track}.md；生产、测试、需求、其他专业报告只读。不要整读WORKING-CONTEXT/主理人活动记录，其中可能含他审信息；问题经root转述客观事实。发现污染或基线漂移即时回报。

业务输入：docs/development/project/architecture.md v2.1、data-model.md v2.0、tasks/T-review-001.md v1.0（设计时旧状态、v2.0引用和阅读旧审查建议不适用于本次独立发现，架构以当前v2.1为准；只读固定业务结果/约束/验证要求，勿循其旧审查链接）；对应docs/requirements/{project,expiry,ledger,weight,todo,kit}/requirements与prd及platform-risks。project/expiry/ledger/weight当前2026-11-16-4、todo/kit2026-11-06-3；按当前适用AC/IF定位，不整读超长PRD/i18n/原型。视觉适用时prototype/index.html 2026-11-06-4修订1，模块prototypes/design-direction.md/design-tokens.md。初始HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd；已有用户需求/测试文档修改不归本轮生产实现，实际新增/变更文件与当前baseline由派发提供。

已确认技术约束：未知读取不能授权写；队列内完成读改写；全清单键完整journal、准备读回后才删、失败补偿、最后移除journal是提交点、未恢复禁普通写/禁止代码降级；不更改schema5/todo1。显式单位锁完整值/单位组、备注编辑意图和来源取消保留。图像产物真实测量、同path保存、有序同源、统一坐标缩放、逐格诚实汇总。具体均按架构与需求独立核，不以当前代码自证正确。

阅读范围：首轮审本周期全部实际交付文件及合理依赖；原始qa-*测试脚本/日志/截图及QA方法报告可按实际派发清单读取，是运行证据而非你本维度结论。不要读取.e2e/reviews原审清单或本轮其他三审/裁决。没有来源支持的假设标待核实，阻塞须有适用AC/IF/P-ID和可达反例/证据。不能以更严设计偏好无限扩大必须范围；必要未验证仍保留BLOCKED/NOT-RUN。实际图像需打开才称目视，替身/模拟器/真机边界分开。

输出每条R-ID：级别、文件/行/输入基线、现象、独立条款、影响、具体证据与限制、建议责任路由。维度结论注明已核范围和未验证项；没有发现明确写无，不虚构问题。结果/脚本只写自己目录，禁止修改或覆盖原证据；不操作GUI、用户数据或真实相册（若需要先由root安排独占权）。完成即停止写入回传，由root在全部三维发现完成后转裁决，不相互互通。

冻结准备：review-current-input-candidates.json仅候选清单，尚未冻结；待QA迁移结束更新实际source/tests/tools新增项并以包内baseline_manifest.py生成同一review-input-baseline.json。排除root持续编辑的共识/活动/开发交接和历史reviews/snapshots；各席核验manifest只证明输入一致，不代表允许读取全部清单。审核所需稳定证据另给明确索引与完整范围，限制/待核方法不得由root改成N/A。

文件类别以 `git diff --name-status HEAD -- miniprogram/tests` 及 `git ls-files --others --exclude-standard -- miniprogram/tests` 判定；初始清单未列入不等于Git新增，例如 `_page-helpers.js` 是已跟踪文件，`_wxml-events.js` 是未改动依赖。`review-scope-preparation.json` 只作候选定位。文档数字以 `qa-gate-migration-n-incremental.patch` 识别此次增量，不把原有需求正文修改列为本周期开发交付。
