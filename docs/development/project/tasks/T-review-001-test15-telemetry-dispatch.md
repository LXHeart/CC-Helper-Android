# TEST15 统计公共字段契约澄清与增量闭环

root编排，DEV-review-20261117-01 / TEST15，D-223，N2含root且最多1活动子席、禁止再委派。当前派发须等R/test15-verdict-round-1.md正式到件激活，不以本准备稿代裁定。项目 `/Users/LXH/claude/CC Helper`；包 `/Users/LXH/.codex/skills/fused-mp-dev-team`。E=docs/development/project/tests/DEV-review-20261117-01/test15-20261120；R=docs/development/project/reviews/DEV-review-20261117-01。

## 技术争议输入

R-TEST15-S-001：源`docs/requirements/expiry/prd.md:1393/1395`默认每事件session_id/device_id/item_count，analytics_toggle例外；当前task contract §5行104增加“事件允许才算”，track.js83按core逐事件白名单判item_count，而core仅home_view显式有件数。S用真实settings onTapThreshold+真实持久化/track及异步wx边界复现：保存阈值15成功，threshold_change发出但缺item_count；home_view正控有1，analytics_toggle正控无件数且不访问items。原件R/test15-round-1-security-count-probe.cjs/json，S报告§4。S无泄露判断不替C判断AC违反。

当前源/测试/工具/契约统一审查基线E/test15-review-baseline.json，1155 aggregate eb65b56a150d6447f6829852bab20a668c65f25898e6445fa5d0c35e99669808。精确差异与QA/工程在E。初次三审已完成，不再以本次技术核证冒称盲审。旧基线原件保留；必要修改另增量冻结，不覆盖原日志。

## 架构席范围与出口

核源PRD统一字段与逐事件表的关系、契约已确认业务预期、事件公开调用及关闭隐私边界；读必要源码仅为解释，不代C技术复核。明确这是本批回归、历史不一致或已授权行为哪一种，给依据；如业务预期已明确，不把内部技术决定上抛用户。若真有源要求冲突，列唯一冲突及可选影响，不自行改PRD。给最小实现/验证边界：普通事件合法数据必须携带非demo件数且字段覆盖保护仍成立，关闭事件完全不访问items；不新建事件/改变同意时点/真实外发。

架构可写architecture.md、data-model.md、tasks/T-review-001-test15-contract.md中确有本次语义影响部分及E/arch-telemetry-*说明/diff/manifest。若只需任务契约校正、不影响其他两稿则明确保留，不为版本号改无关内容。修文前保留本次前字节，给精确增量diff；不改需求/生产/测试/工具/QA原件/③。完整解释及已需修正处一次落盘，C随后核源规则/契约解释，源码修改由mini、验证由QA。你非唯一工作者，不回退其他编辑。

## 已有必需验证边界（后续角色以裁定及C结论为准）

保留expiry004原链：坏items下关闭成功恰1仅session_id/device_id/enabled=false、fail/hold0、reportEvent抛错不妨碍UI，同意未持久普通事件0、成功1。增量须由QA独立期望核真实settings threshold成功普通事件item_count，至少1/0非demo正控、公共字段不可由props覆盖、analytics_toggle getter禁止访问仍有效；按公共track影响覆盖原事件调用契约而非只修一个handler。已有原生关闭证据在源码内容/影响分析允许时引用；无真实遥测要求，不发外网。必要正式测试及受影响门槛按新改动选择，避免复跑无影响全部GUI/661变异。

AD021/R-TEST15-T-001是QA文案归因修正：TF11自动before在n0返回undefined停止，51/60原症状红应引用原③真实60字输入；当前原生绿/TF12仍有效。由QA后续最小更正原migration说明，保before日志，不必以测试扩写代替本应勘误。此项不归架构修改。

专业席达到完整解释/修改及机械末验即可结束，不常驻等下游；无GUI/服务/运行前提。root消费后交原C定向技术判断，按具体结论继续mini/QA/S/T/裁定增量。
