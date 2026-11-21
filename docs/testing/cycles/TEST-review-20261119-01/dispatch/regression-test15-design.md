# TEST15 限定回归设计派发

时间2026-11-20T16:59:19.900569+08:00；root→fused-mp-test-designer。原周期TEST-review-20261119-01，原48TC/93AC/138断言保留。

- 项目根 `/Users/LXH/claude/CC Helper`；包根 `/Users/LXH/.codex/skills/fused-mp-test-team`；测试根 `/Users/LXH/claude/CC Helper/docs/testing`。
- scope=指定回归；depth=core；本次用户给出handoff-dev、test15-verdict-recheck-2、root-test15-final-delivery-verification，要求“按此基线限定回归”。
- 用户授权沿D-222：本机可逆模拟器、合成数据、精确恢复；N2含root，唯一活动子席上限1，禁止再委派。新范围登记D-224。
- 先读当前三件套、15BUG A/B/C及原结果相关章节；原件在inputs/regression-test15-20261120/before，勿修改。再读②当前handoff、TEST15契约v1.2和生产35文件diff影响、QA逐BUG关闭表，按需回源AC。不能照②PASS生成③PASS。
- 版本：需求project/expiry/ledger/weight 2026-11-16-4、todo/kit 2026-11-06-3；原型2026-11-06-4修订1；arch2.3/data-model2.1/TEST15契约1.2；基线1255项4203f60e…9cbf5已现场exact。当前源码完整冻结inputs/regression-test15-20261120/source-baseline.json。
- 原15BUG：ledger-001, ledger-002, ledger-003, todo-001, todo-002, todo-003, weight-002, weight-003, weight-004, weight-005, kit-001, kit-002, expiry-001, expiry-003, expiry-004。新增工程GATE01尺寸修正影响weight002真实控件几何；普通事件item_count公共变化影响TC024及相关真实事件，禁止把49入口调用转成49GUI。
- 输出当前test-plan/test-cases/coverage最小必要更新v1.6，另写cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md，明确本轮选中TC及逐参数差额、原有效断言引用候选及无影响依据、本轮未选集/原BLOCKED去向、源AC断言双向计数、批次、冒烟依赖、视觉单判据、停止条件。保持48/93/138原分母，如新增源义务确必要先报root并保旧编号。
- 重点缩至缺陷原复现+直接影响+核心冒烟；不重新启动原全周期、不重复原已完成探索，不额外制造笛卡尔积。旧外部/原生能力障碍不原样重试，实质新能力路线才安排最小核验。此次③必测逐参数实际新测，不允许用②工程绿或旧FAIL覆盖新版状态。
- 旧未完成义务保留，除本轮修复解除的本地可跑影响，不扩大真机/真实AI/焦点等停止范围。需未选原TC时明示原事实和待续，不把未选当N/A。
- fix_attempt：DATA-FIX01→02、FIELDS-FIX01→02、IMAGES-FIX01均带TEST15前缀；②已用源码失败计数保留（DATA/FIELDS各1），③当前尚无修后执行，不能重置②计数。
- 本席只写三件套和selection，不写state/shared/BUG/results/acceptance，不碰GUI、不修改业务/正式测试/工程工具；你不是独自在工作区，不回退他人改动。
- 请先完成可执行选集并回传摘要；下一检查点=选集/映射齐备，10分钟无进展回报原因。
