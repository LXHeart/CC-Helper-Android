# A3-01 QA Node checkpoint

2026-11-17 Asia/Shanghai; fix_attempt_id DEV-review-20261117-01-A3-01. 源码30文件 aggregate `5c5ca167ca7fc1af553c379c6641c0c030f26861101d0612ca8f4fcba5b9f242`，QA进入 verify 30/30。

正式 `review-a3-lifecycle.test.js`：13项，11 PASS/2 FAIL（qa-a3-lifecycle-first.log）。两条实际失败分别为明确清空备注被识别备注覆盖、空数值明确选lb被识别kg覆盖。按真实生产app reader/Page/handoff/onShow+ready微任务路径，外部wx IO替身；不是只调用apply函数。`review-a3-overview.test.js`38项与旧t-weight31项=69/69 PASS（qa-a3-independent.log），无跳过。合计本次82项=80PASS/2FAIL。

TC008覆盖坏amountFen/weightG/id/type/date/createdAt/unit/集合、合法整数和上下界、合法空与旧schema缺集合，每个坏样本均检查卡隔离、raw零写、导出失败、同页onRetry实际新读后恢复；IO_ERROR另测。TC003/007已通过双时序回填67500g冷读、手填135斤保值单位/日期/备注、偏好/密钥往返、单位确认取消及真实写失败后的第二保存、overview/home/list/stats/edit取消/保存/新建隔离。导航调用证据不宣称系统返回/实际焦点。

旧红3项原输出qa-a3-legacy-before.log及原文件qa-a3-before/t-weight-001-pages.test.js保留。取消预期按F02 AC22来源表从总览取消redirect体重首页改navigateBack；另外2项写路径增加生产loadStoredDB准入，保留原业务断言。原实现首跑31=28PASS/3FAIL，迁移后31/31。

隔离复制进行2个真实故障点反向变异：M003去掉草稿单位保护、M008去掉ledger卡字段校验，各选定基线exit0、变异exit1；qa-a3-sensitivity.log与4原输出。生产源码未变。

主理人已结算A3-01有效失败1（本批2反例同回填意图根因），A1历史1另存。下一步只执行已安排原生最小复现及安全恢复；其余A3视觉同状态配对/系统导航/日期picker确认、B组/全门禁未跑。记录冻结后交源码修复，不因报告拖延。
