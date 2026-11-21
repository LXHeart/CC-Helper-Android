# TEST15 工程门禁方法维护与修后回归

DEV-review-20261117-01 / TEST15，D-223；N2含root、唯一QA席，不再委派。E=`docs/development/project/tests/DEV-review-20261117-01/test15-20261120/`。项目 `/Users/LXH/claude/CC Helper`；包 `/Users/LXH/.codex/skills/fused-mp-dev-team`。原六闸首段完整保留为qa-gates-record/blockers/migration；本简报由root在mini源码修正完/消费后激活。

唯一写入责任：`tools/minicheck.js`（blockers第1–11项）及`tools/mutation-check.js`（M191/209/212/263/280五锚），必要自身E/qa-gates-repair-*证据。生产/当前契约/需求/原型/原③/正式测试冻结，不更改UX-A-05判据；其他既有工具变更保留，不回退、不stage/commit/push/reset/stash。源码修复BUG-TEST15-GATE-01由mini交TEST15-FIELDS-FIX-02，一处等效px约束，QA按实际diff评价验证层级。此项原attempt失败1，不重置历史升级。

执行依据集中为qa-gates-blockers.md逐项表，覆盖目标和独立源AC/IF必须保留。先一次确认所有拟议迁移的原要求→新方法→反控；方法疑点有实质争议先回root，不自行把原运行义务降为静态。原语义断言不删/不弱化，旧预览回读及ready同步观察改在真实reader/队列/完成回调后；真实同步外形用可执行验证。i18n解析保namespace、子路径和方法作用域，不能豁免别名。coverage按真实测试文件/扫描入口及持久断言判断，不仅无限放宽字符距。保留前字节与精确diff、全部原红。

执行段/检查点：
1. 完成minicheck11方法及对应反控，先有效绿188项；新增px修正核UX-A05/01/06及实际样式等效，是否重取原生依实际影响，不重放已有效全库GUI链。将变更检查名、保留断言、原红/新绿及隔离反控集中回传。达到后再进入2。
2. 维护5锚，预检661唯一可用；只对变更的5反例做**定向实际变异验证**，root在本简报授权这一明确子集，唯一ownerQA。先核现有runner/筛选接口和会执行的范围，不偷偷启动661全量。若runner无子集，采用隔离副本逐项应用并运行对应实际守卫/必要命令，核可解析且因目标断言失败，不以语法错误/无关红杀死。保真实5项结果与局限，重复工具故障不扩大为新框架。段末回传。
3. 最终稳定输入冻结，按实际工具变化复验受影响selfcheck/DoD/minicheck/precheck/optimize与必要单测；不无条件全跑已证无影响项，也不能拿旧输入覆盖新守卫逻辑。selfcheck可能读取工具行数/结构，README/handoff计数变化给root机械同步；不改业务规范阈值。最终终态表逐闸说明重跑或沿用及依据。

首段已PASS npm1045/1045、selfcheck272/272、DoD无阻塞、optimize28/28，输入469=78d83863…abc35；生产35原24a3b804…a213将仅CSS变，正式10测试d52836ab…6d4e、架构3文档31667f86…2b2b。最后生产基线另由root给出。node22.22.3/npm10.9.8，原生SDK3.18.0最后09:57:49释放/恢复exact沿用；本段无GUI默认不接IDE、不cold原analytics=true库。

收口产物新建qa-gates-repair-record.md（不覆盖原失败记录），包含六闸权威结果及原件、每项方法等价/反控/五实际变异、BUG-GATE-01 QA结论、最终输入/changed-tools清单与manifest/diff、无未知运行/原暂存exact/未验证限制。给testing审查完整材料，由其独立核方法；未通过不代称工程完成。中间自然检查点后root消费续派，当前工作者结束方释放名额。你不是唯一代码库工作者，保护其他编辑及私密资料。
