# QA续段派发简报（主理人）

引用：C-019/D-220/D-221，周期DEV-review-20261117-01，项目与包根同dispatch-mini.md。总并发2含主会话，仅你一个子代理，禁止再委派；不是代码库唯一工作者，保留他方编辑。

契约更新已经生效：architecture/data-model v2.0，T-review-001 v1.0；IF-project-01/03 v2与IF05～08。QA intake预期与红例保持有效；DQ用D-221完整单键恢复日志，不再有待用户技术选择。只有主理人实际指定的当前段允许执行，别一次承包所有组。

写入：正式 miniprogram/tests/ 回归/夹具、受影响tools守卫及本周期tests/qa-{段}-*证据；生产源码只读。已有原.e2e/其他周期证据只读。主理人写共识/决定/交接，mini写源码，QA不修业务实现。若源码FAIL，交最小复现+同基线输出并结束释放，独立不依赖FAIL的用例可先完成。编译工具守卫不得弱化，若需要更新按已确认契约与有区分力反例逐项说明。

测试方法：沿qa-intake.md与T-review-001的TC/AC。只在wx IO/Canvas/网络外部边界替身，实际生产调用链保持，必须有失败后的二次写/新读取、生命周期microtask、控制交错屏障和正控制。测试夹具不可用getStorageInfo缺失伪装不存在；主库写资格不能靠直接core.setDB绕过真实load。保留原错误红例，对新增测试可在初始生产快照或明确逆向变异上证明能抓目标问题；不要求全量mutation。

每段先定向正确行为与共享消费者，再本段必需原生入口。全部源码/测试就绪后统一npm test与项目要求门禁；不要每段重复数小时全量mutation。原已知错误取消断言由QA按weight来源表/project A17改，单独记录原→新→独立依据。测试预期与生产无关性由testing审查员再核。

资源：GUI需主理人明确移交（初次mini持有）；CLI /usr/local/bin/wechatide 0.3.11、clientName Codex；真实项目 /Users/LXH/claude/CC Helper/miniprogram，登录/版本检查05:05 equal/false，无CLI token要求。按当前前提变更重核，沿已获授权不反复索权；root touristappid不可当IDE工程。敏感原值不进仓库/日志，合成fixture与原数据恢复分别记录，当前段结束报恢复/Mock/页/在途写/进程/GUI释放，不关闭下一消费者需用的窗口。

自然检查点：测试方法/回归实现→原反例绿或最小FAIL回执→原生适用断言→停止回传。报告实际覆盖与缺口，不能用套件计数替代本批AC。回归若有效确认已交修复仍错，写fix_attempt_id/BUG/基线/证据，主理人结算attempt；环境/夹具失败单列不虚耗源码额度。

基线：初始HEAD9000bd6，当前修复基线由主理人实际派发给出mini回执/显式清单；命令准确cwd项目根，冻结输出保存run-id，不覆盖旧日志。只更新测试不触发生产改动，实跑冻结源码时间段与测试版本必须绑定。完成本段即停写，保留后续明确未跑组。
