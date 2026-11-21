# E2E-BUG-todo-004：总览快捷新增待办保存后停留总览，未进入归属列表定位新条

分类：产品实现；状态：open。②BUG映射及状态：未转交；整链closed：否。
发现于：TEST-review-20261119-01 / regress-test15 / segment1-20261120 / R15-003-T01 attempt1；执行席 /root/test15_regression_segment1；2026-11-20 17:31:57–17:32:45 +08。关联TC003；TC010同来源保存另有同类观察，影响范围待设计最小核定。

## A. 回流合规区（主理人据执行事实登记）

1. 依据：todo需求版本2026-11-06-3，[F-01录入「进入与连续操作」](../../../docs/requirements/todo/requirements/F-01-录入.md)第80–84行明确总览快捷、列表加待办、空态手填新建，成功到按dueISO决定的今天/以后tab并定位新条，失败留表单、取消回来源。本条未设日期，应今天tab的没定日期段。该行为属于本轮TC003核心冒烟与project/F-01-A21/a1新建保存导航贡献，完整源映射由设计席复核。
2. 预期与实际：真实从总览快捷输入标题并保存，新增记录应唯一落库且自动进入归属列表定位。实际唯一未定日期记录已落库，但成功关闭表单后稳定停在pages/overview/index；直到测试执行者另行点击待办入口才进入pages/todo/index看到新条。后续主动进入不构成自动保存落点通过。
3. 环境：原工程/Users/LXH/claude/CC Helper/miniprogram，AppID wxf4ae013f03f2847c，SDK3.18.0，CLI0.3.11/Codex，automator0.13.0，375×721窗口。TEST15用户三件交接基线；262目录文件预检exact、HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd及未提交快照。生产35摘要0f6f6a3c99b564a6c215d6a4214040ac06d6397cb818c9ed615aeeecdc299b06。合成TR19-R15数据、analytics=false，wx外部边界受控；导航由真实tap/input完成，不直接调用页面handler。
4. 原次复现：17:31:56.509总览pageId5559点击.q-todo → 17:31:57.202录入TR19-R15-new → 17:31:57.346新增pageId5564点击.td-save → 17:31:57.807实际页overview，17:31:57.821检查created/unique/undated均true、list=false → 在overview查tab失败 → 17:32:44.973才主动进入待办 → 17:32:45.429列表可见。稳定时序排除仅截图过早；未为确认同一偏差重复新增。
5. 原件：[执行报告](../cycles/TEST-review-20261119-01/rounds/regress-test15/results-mini-segment1-20261120.md)的R15-003-T01/save-landing；[原次时间线](../cycles/TEST-review-20261119-01/fixtures/regress-test15-segment1/003-landing-timeline.json)、R15-003-T01-added.json、R15-003-T01-add-check.json、R15-003-T01-listed.json，均在同fixtures目录。原始时间戳UTC，本文转换Asia/Shanghai。截图若无原时点不追补冒称原图；页面路径与真实动作时间线足以支撑此导航事实。
6. 更正与边界：执行席先把list=false误列为驱动额外预期，原文字保留，现已根据明确源要求撤回该归类。唯一落库、后续完成/撤销/冷读证据继续有效。本次未证明数据丢失、所有新增来源都失败，或该缺陷是TEST15修改新引入。

## B. 管理字段（主理人）

- defect_severity：P2；成功新建后失去需求指定的列表定位，有手动进入列表的绕行，不称数据丢失。处置优先级：中；置信度：确认。
- 负责人：②开发团，由用户转交；A/B充分即可接收，C区不作为前置。
- 当前TC003参数与S-todo：FAIL；合法存储和状态事务独立正证保留。依赖必须自动落点的分支暂停；其他可从真实独立入口执行的链，由设计席核定放行。
- 影响/采信：H01/H02导航历史候选即时暂停，原证据保历史；设计席核本次返回路径与候选依赖、原001/003等最小补测，不重复完整矩阵。H03–H07未受本次证据直接影响，仍待终裁。
- 修复尝试：本BUG无②修复，fix_attempt_id=无，连续/累计有效修复失败0/0；属于本次新发现而非原15BUG修复失败重复计数。既有DATA/FIELDS尝试历史不重置。
- 延期/拒绝：无；风险接受：未获接受，不改变FAIL/必需门槛。回归：待②修复新基线及影响说明。

### v1.7直接影响核定（2026-11-20）

设计席已回源确认本反例归原project/F-01-A21/a1→003，project A-3明确成功沿模块规则；source-diff未改todo/add.js，只说明尚未证本次引入，不取消FAIL。新增003-T02（列表/空态保存）及028-T01（跨来源/空态取消草稿）在段2，不重复已知总览保存。两条实际源AC已补覆盖，原138断言保持，现95AC/140行。

H01/H02暂停后按原入口/根页导航依赖未改的证据仅重新提出候选，仍待终裁；并非批准或抵销本FAIL。既有真实“查看待办→列表”及读写恢复证据可放行独立状态/清理，S-todo仍FAIL。完整专业回执见[定向设计核定](../cycles/TEST-review-20261119-01/dispatch/regression-test15-design-followup.md)。

### 段2影响正证（2026-11-20）

执行席/root/test15_regression_segment2已完成003-T02两个独立来源：非空列表与空态手填的真实保存均自动到列表today，唯一新id实际可见且旁对象exact；028-T01跨来源/空态取消均同页面/tab/滚动与草稿、零业务写。原件在本周期fixtures/regress-test15-segment2，results-mini-segment2-20261120.md逐成员落行。截图待独立视觉，暂不升级整个包。当前可确认偏差范围为总览快捷保存成功返程；上述正证不撤销总览反例，不称所有新增来源失败，也无新增扩001依据。

- 最终视觉补充：segment2独立visual2-01已确认列表/空态新增定位、跨来源/空态取消续稿等可见判据全部PASS。上述局部正证仅界定影响；总览快捷成功返程原FAIL保持，原历史候选待独立裁决。

