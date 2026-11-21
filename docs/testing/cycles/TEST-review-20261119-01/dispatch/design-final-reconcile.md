# 执行后设计覆盖核对卡（已派发 /root/design_review_tests）

前置：C/D/E已完成全部本地可跑分支、独立视觉/探索已落盘，root已逐TC对账及恢复核验；实际派发前重核活动子席=0。N=2含root，最多一个活动子席，禁止再委派，无GUI操作。

责任：由原设计席串行维护docs/testing/test-plan.md、test-cases.md、coverage.md。不改其他席位results、root state/轮次/BUG、业务源码或配置；代码库还有他人工作，不回滚他人修改。按包内test-design/evidence规范核原始执行件，不能以root统计直接签专业结论。

输入为当前cycle state/report及smoke和round-1 report、各执行席最终更正段/有效attempt、独立visual JSON+provenance、探索原始时间/步骤、现有BUG A/B。以inputs/design-v1.3为核前基线：48TC/91源AC/134行，原132行ID/预期/去向完整保留；weightAC19新增2行归029，049未启用。范围没有用户缩减；所有48必需，无采信候选/历史有效引用（若最终仍为0按0）。

逐条工作：

- 原42基础与新增坏源参数分开核；原PASS不等于新参数PASS，受控客户端不冒充原生系统/真实AI/相册。新043–048与原TC的共同断言按实际贡献组合，任一必需贡献缺口仍待验证。
- 027已由C按F03-AC19回源证明真实单位取消与显式选择正反控，任意历史picker取消不是本TC额外门槛；源与运行件须复核，不因临时BLOCKED模板遮盖最终更正。028系统日期子层按自身要求保缺口。
- C发现E2E-BUG-weight-002：非空24条列表scroll500无新增入口，028 FAIL；029该来源依赖与其他可达来源分别核；新增/取消/辅助返回/保存定位现有028/029/探索均保去向，不推断所有来源都失败。另有新增缺陷时按最终BUG索引核影响。
- C探索weight004已确认并由v1.3正式纳029：AC19/a1 FAIL、a2当时NOT-RUN；51/60完整保留、maxlength140且禁保存，未按AC截断50。E最小补0/50实际保存/cold、超长后删改恢复及同id编辑取消/不同50字合法保存；已有C探索原件保留，不伪称事前正式TC。004坏源新增由C029-a5/a6同周期实际贡献已恢复PASS，不要求重复。
- 025坏待办两出口导出假成功保FAIL；ledger同页原导出重试按E原件裁定，不能用hasRetry=false反推必须有单独重试控件。
- A/B撤回attempt、资产错位与后续最小补证不得合并冒充一次全绿。B023 prepare没有持久日志，其他三阶段有真实完整journal；计划无额外独立外观门槛。旧undo与4999/5000精确时钟缺口继续独立。
- 每条断言回填适用证据/未完参数/责任及解除条件；AC全部贡献满足才满足。机械核TC唯一数、分模块数、断言五态总数、源AC去重及判定总数；保留历史检查点，当前表与root最终逐TC对齐。

若发现可跑项被遗漏或证据冲突，先回传具体TC/参数/原预期/缺哪份证据，root续派补证；不擅自豁免/发明额外必需参数。只交覆盖专业结论，不替裁决官签周期验收。完成后停止写入释放槽位，回传版本/精确计数/实测适用性限制及剩余缺口。

## D与E1已回传增量（E1尚在执行，以最终件为准）

D已completed/恢复并完成独立视觉：032–040原3PASS/2FAIL/4BLOCKED；D-V01–06独立PASS后032/034仅视觉缺口解除，当前D5PASS/2FAIL/2BLOCKED。039平铺缺入口kit002 FAIL，V15的pass只确认缺入口可见事实；V16现有单点成品不满足平铺，未声称实际执行平铺生成。035命名kit001 FAIL，九格内容/序号独立正证保留。D17视觉16P/1F含V17辅助PASS，不加AC/TC门槛。D探索601701ms/74变体，恢复988创建路径全清、K6+extra exact，198源码/暂存原样。

E1 TC025追加expiry001 P2：a2 amount/date同页连续点击无新读、同id源修正合法后仍失败；同源cold合法导出正控成功。映射已存在AC04/a3，不增加分母。原hasRetry=false观察不据此追认新BUG；以E1完整sync/async追踪两参数为独立有效确认。合法三条todo独立导出已同构/updatedAt，纯null无copy入口不声称存在新产物。TC029 AC19/a2的50/删空0保存cold与编辑60取消/不同50保存已完成，原AC19/a1与保存中disabled FAIL保留。其余043–048及E2必须取最终回传，不能用此检查点代签。

E1 TC044最终FAIL（更正原BLOCKED检查点）：todo003 P1实证第二合法C完成写将旁null删除落盘/cold，failureHit1/无其他故障/BExact/C仅doneAt和done改；不是只显示/导出过滤。输入最小补证实际控件值为最新标题/备注，无重输重试同id成功，旧dataForm滞后不能误报失败输入丢失。原生改期仍具体BLOCKED。root全48当前11P/8F/23B/6NR，最终以E1/E2完成后为准；12确认BUG，新增参数不另加分母。

045样本适用性需独立复核：E1三日期prod/openDate/directExpiry=bad导致实际日历NaN-NaN/null格，清除三组后自绘重选可修正。root已要求规范invalid（日期全空信息不足）最小补证，避免用存储污染字符串替代PRD563–577的计算越界/信息不足invalid主例。保留两种事实，依据AC06及PRD619/660判断关联与缺陷适用范围；不能把它描述成所有无效日期均无法修正，也不能按实现正常化删除反例。新BUGexpiry002仅预留，root按最终证据登记。045执行席当前FAIL事实已进入逐TC表，待最终专业复核。

E1 TC047最终FAIL已正式登记expiry003 P1（13确认BUG，expiry002仍预留）：TC047-internal-confirmation证明scan/finals首写fail后，第二阈值写分别潜伏提交alerted/handledAt且cold保持。手动ack/restore/all保护正证保留；坏旁null内部扫描未触发仍具体BLOCKED。E2仅引用实际同参数贡献，继续024等剩余自身义务。

045最终适用性增量：TC045-e1-norm-invalid-check为合法全日期空的信息不足invalid，真实日历修正11-23、同id详情/来源/总览/cold保旁B；TC045-context-checks home/alerts各scroll250→250。执行席据此更正045为BLOCKED（仅独立规范视觉），原bad污染NaN保观察、expiry002不计确认BUG。设计终核复核此有据更正，不能用原FAIL检查点当最终结果。047另scroll800→800/目标恢复贡献已补。

E1及独立视觉最终均completed/已消费：E1八TC有效1PASS(045)/4FAIL(025/029/044/047)/3BLOCKED(043/046/048)。16图17判据15PASS/2FAIL，14必需全PASS，3辅助（null显示FAIL/备注PASS/NaN污染FAIL）；045规范3判据PASS解除唯一视觉缺口。全48当前12/9/23/4；13确认缺陷（expiry002仅预留观察），全期63视觉56/7含4辅助。E1 completion-handoff及final-check、root after-e1-source-index-check/e1-evidence-index为交接；E2接入条件具备，仍须核自己的现场。

## E2当前增量（执行中，以最终交接为准）

E2首轮010新增、013完成、014撤销/取消完成与015清完成已确认同源null过滤持久化，扩既有todo003。003仅共享A21/a3新增坏源贡献为FAIL，原今日picker另BLOCKED；010/013/014/015相应整TC FAIL。证据TC010-e2-add-mixed-confirmation、todo-state-confirmation、TC015-e2-mixed-check；合法旁记录exact/失败动作不潜伏的正证保留。全48当前12PASS/14FAIL/20BLOCKED/2NOT-RUN，007/016等待最终。

017恢复观察已更正：原newReadCount包含todo键，ledger/weight等reenter-after-repair主库main实际未读且坏值仍在，不可按loadError=false声称恢复PASS。TC017-recovery-audit保留原件及更正，执行席补目标键/同id/合法冷读正控。可计算numeric string金额预期按原coverage兼容范围独立核，不凭integer模型机械加FAIL；weight badG的null斤候选有运行树，待最终截图/正控，weight005仅保留号未登记。045规范invalid与bad污染观察沿E1更正核，不把辅助NaN判据升为新必需门槛。

E2 TC017最小确认已消费并正式登记weight005 P2：坏G与合法67500g混合时总览单卡错误，模块显示null斤/变化量null；同id修为65000后重入main读0仍旧值，cold正控130斤/-5斤、旁记录exact/业务写0。确认缺陷14（P1四/P2十），独立视觉仍待本批结束；整TC017既有FAIL不变。其余恢复对照：item-null原页retry main读1、todo重入todo读2均恢复，ledger/weight重入main读0不能声称恢复通过。018/021/022/023混合清理矩阵继续。

weight005映射请专门核：当前v1.3未直接列weight/F-01-AC-12或14，017的既定F-read mixed参数已要求模块坏字段/错误与恢复。原件足以证明null数值，root引用源31/60/116而不擅增断言。由你判应落既有projectA29/a3及017参数，或需正式最小补源AC/断言；任何新增保持原134稳定ID/预期/映射及历史计数，不扩大成全weight首页重验，不新增未必要TC。真实显示/冷合法正控和独立视觉按E2最终件核。

E2 018/021混合源三分支已消费，原生确认缺口保留。021成功后六键无，cold正常bootstrap新建空main/prefs，因此原coldStorageExact=false保留且只声称业务仍空；TC021-e2-success-cold-explanation记录差异。取消/失败分支与018三支cold exact为true。E2 031新增16个真overview时点独算可用卡匹配；误名home取样已剔除，坏todo读错误仍归017。022单样本21标签补偿矩阵在途。

E2 024队列混合源todo-fail确认既有todo003：先准入合法完成写删旁null，后清理失败补偿/cold仍缺；不是清理失败动作自行删记录。整024由BLOCKED变FAIL，原生确认子缺口保留。全48当前13PASS/15FAIL/19BLOCKED/1NOT-RUN（007），确认BUG14不变，统计交错/007/019剩余参数及最终恢复尚在执行。

E2 007直接mixed成功正控已消费PASS：null/旁物品exact且唯一新增回home。019取消/失败清理后真实undo120/123ms可达，A恢复/后继删/B保全但null过滤，扩todo003并落FAIL；成功清后旧事件依然BLOCKED。全48当前14PASS/16FAIL/18BLOCKED/0NOT-RUN；TC均有状态不等于子断言已齐，024统计观测最小补证及E2最终恢复/视觉/覆盖终核/裁决仍未完成。

E2 024统计最终隔离确认expiry004 P2：mixed无交错/无维护，真实switch关闭成功落盘/已关闭toast，但reportEvent0且UI data仍true；同guard合法正控事件1/raw与UI false，排除观测盲区。依据expiry/F05设置:30、AC04/DoD57必须照发；原BLOCKED仅为历史检查点，现统计贡献FAIL。确认缺陷15（P1四/P2十一），TC仍14P/16F/18B；不据console空或静态item_count猜根因。设计核原134是否需最小补源AC/断言，保持稳定映射，不重复执行有效样本。

E2执行与独立视觉均completed/已消费：18TC2P/9F/7B，新增weight005与expiry004，todo003范围扩展；全48 14PASS/16FAIL/18BLOCKED/0NOT-RUN，15确认缺陷。E2四图四判据3PASS/1FAIL（3必需中2P1F，1辅助PASS），全期67可见判据59P/8F，其中62必需/5辅助；raw/provenance与image hash核对齐。E2 final-check及root after-e2-source-index-check核198源码/index不变、K6+extra精确恢复、无pending/unknown/控制进程。GUI无人持有。
