# B批独立小程序执行记录

执行席 /root/round1_b_mini；run B-20261119-01；N2含root，唯一GUI/CLI/Node持有者。范围TC018/019/021–025/020和15分钟探索。授权D222；方案v1.1；198源冻结；原工程miniprogram、AppID按任务卡。wx受控边界只验客户端，原生确认/真实AI另列缺口。

## 写操作台账与逐TC证据

|TC/时间|操作/授权|对象|原值/预期|状态/pending|清理|
|---|---|---|---|---|---|

|TC018-a1-cancel / 2026-11-19T14:45:47.415Z|受控本地夹具；D222|TR19-TC018-a1-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC018-a1-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC018-a1-staging：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC018-a2-cancel / 2026-11-19T14:47:04.468Z|受控本地夹具；D222|TR19-TC018-a2-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC018-a2-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC018-a2-staging：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC018-a3-cancel / 2026-11-19T14:50:04.307Z|受控本地夹具；D222|TR19-TC018-a3-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC018-a3-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC018-a3-cancel|真实清空待办按钮→受控确认/cancel|TR19-B-todo|其他三草稿真实输入已存证|提交前/pending=clear|逐键恢复|

恢复 TC018-a3-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC018-a3-fail / 2026-11-19T14:51:07.823Z|受控本地夹具；D222|TR19-TC018-a3-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC018-a3-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC018-a3-fail|真实清空待办按钮→受控确认/fail|TR19-B-todo|其他三草稿真实输入已存证|提交前/pending=clear|逐键恢复|

恢复 TC018-a3-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC018-a3-success / 2026-11-19T14:52:10.749Z|受控本地夹具；D222|TR19-TC018-a3-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC018-a3-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC018-a3-success|真实清空待办按钮→受控确认/success|TR19-B-todo|其他三草稿真实输入已存证|提交前/pending=clear|逐键恢复|

恢复 TC018-a3-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-018

run B-20261119-01；2026-11-19T14:53:14.362Z；**BLOCKED**。受控cancel/删除fail/成功三支均执行；其他三表单逐页回栈顶新读。逐值结果见checks；有效撤销保留贡献由019补，原生确认必需边界仍BLOCKED。

证据：TC018-a3-{cancel,fail,success}-check.json与restoration。原生确认未操作成功，受控wx回调不证明原生确认。


|TC019-a1-local-cancel / 2026-11-19T14:54:27.880Z|受控本地夹具；D222|TR19-TC019-a1-local-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC019-a1-local-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC019-a1-local-cancel|完成→真实undo正控→完成→清理→旧元素tap|TR19-B-todo|旧撤销实际元素句柄|提交前/pending=clear|K6精确恢复|

恢复 TC019-a1-local-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC019-a1-local-fail / 2026-11-19T14:54:49.156Z|受控本地夹具；D222|TR19-TC019-a1-local-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC019-a1-local-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC019-a1-local-fail|完成→真实undo正控→完成→清理→旧元素tap|TR19-B-todo|旧撤销实际元素句柄|提交前/pending=clear|K6精确恢复|

恢复 TC019-a1-local-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC019-a1-local-success / 2026-11-19T14:55:09.745Z|受控本地夹具；D222|TR19-TC019-a1-local-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC019-a1-local-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC019-a1-local-success|完成→真实undo正控→完成→清理→旧元素tap|TR19-B-todo|旧撤销实际元素句柄|提交前/pending=clear|K6精确恢复|

恢复 TC019-a1-local-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC019-a1-all-success / 2026-11-19T14:55:30.325Z|受控本地夹具；D222|TR19-TC019-a1-all-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC019-a1-all-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC019-a1-all-success|完成→真实undo正控→完成→清理→旧元素tap|TR19-B-todo|旧撤销实际元素句柄|提交前/pending=clear|K6精确恢复|

恢复 TC019-a1-all-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-019

run B-20261119-01；2026-11-19T14:55:51.053Z；**BLOCKED**。完成→撤销正控、再次完成后保存真实元素引用，清理后尝试旧元素tap；具体可达性见每支check。原生确认与无法再达的旧元素不冒充已触发业务事件。

证据：TC019-a1-*-check.json。原生确认未操作成功，受控wx回调不证明原生确认。


|TC021-a1 / 2026-11-19T14:56:22.268Z|受控本地夹具；D222|TR19-TC021-a1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-a1|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC021-a1|全清取消/成功真实按钮→受控确认|TR19-B-*|五键存在/journal缺失|提交前/pending=clear|K6恢复|

恢复 TC021-a1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-021

run B-20261119-01；2026-11-19T14:57:18.379Z；**BLOCKED**。全清取消/成功受控边界已执行；cancelExact、成功点六键不存在、四草稿失效/真实返回及overview均留新读；原生确认必需断言仍BLOCKED。详情旧引用参数未实跑。

证据：TC021-a1-check.json、boundary.json、各return与restoration。原生确认未操作成功，受控wx回调不证明原生确认。


019-a1 方法核验：4组 oldTapError=null 不代表事件进入。elapsed=7448–7465ms，超过5秒；cancel/fail仍done=true不能判产品FAIL，success空库不能判旧事件保护PASS。仅真实完成→当前可见undo正控PASS；旧事件必需断言BLOCKED。018的有效撤销保留贡献同步仍BLOCKED，与原生确认缺口分别保留。

|TC022-a1-prepare-write|全清故障矩阵wx边界prepare-write|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-prepare-write|解除规则→真实重试→K6恢复|

|TC022-a1-prepare-write / 2026-11-19T14:58:36.365Z|受控本地夹具；D222|TR19-TC022-a1-prepare-write主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-prepare-write|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 prepare-write：{"label":"prepare-write","allRulesHit":true,"expected":"preserved","firstMaintenance":false,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":false,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-prepare-write","draftPreserved":true}；证据TC022-a1-prepare-write-*.json。

恢复 TC022-a1-prepare-write：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-prepare-readback|全清故障矩阵wx边界prepare-readback|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-prepare-readback|解除规则→真实重试→K6恢复|

|TC022-a1-prepare-readback / 2026-11-19T14:59:06.809Z|受控本地夹具；D222|TR19-TC022-a1-prepare-readback主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-prepare-readback|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 prepare-readback：{"label":"prepare-readback","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-prepare-readback","draftPreserved":true}；证据TC022-a1-prepare-readback-*.json。

恢复 TC022-a1-prepare-readback：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-prepare-capacity|全清故障矩阵wx边界prepare-capacity|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-prepare-capacity|解除规则→真实重试→K6恢复|

|TC022-a1-prepare-capacity / 2026-11-19T14:59:37.579Z|受控本地夹具；D222|TR19-TC022-a1-prepare-capacity主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-prepare-capacity|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 prepare-capacity：{"label":"prepare-capacity","allRulesHit":true,"expected":"preserved","firstMaintenance":false,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":false,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-prepare-capacity","draftPreserved":true}；证据TC022-a1-prepare-capacity-*.json。

恢复 TC022-a1-prepare-capacity：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-delete-0|全清故障矩阵wx边界delete-0|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-delete-0|解除规则→真实重试→K6恢复|

|TC022-a1-delete-0 / 2026-11-19T15:00:07.976Z|受控本地夹具；D222|TR19-TC022-a1-delete-0主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-delete-0|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 delete-0：{"label":"delete-0","allRulesHit":true,"expected":"preserved","firstMaintenance":false,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":false,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-delete-0","draftPreserved":true}；证据TC022-a1-delete-0-*.json。

恢复 TC022-a1-delete-0：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-delete-1|全清故障矩阵wx边界delete-1|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-delete-1|解除规则→真实重试→K6恢复|

|TC022-a1-delete-1 / 2026-11-19T15:00:37.800Z|受控本地夹具；D222|TR19-TC022-a1-delete-1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-delete-1|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 delete-1：{"label":"delete-1","allRulesHit":true,"expected":"preserved","firstMaintenance":false,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":false,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-delete-1","draftPreserved":true}；证据TC022-a1-delete-1-*.json。

恢复 TC022-a1-delete-1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-delete-4|全清故障矩阵wx边界delete-4|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-delete-4|解除规则→真实重试→K6恢复|

|TC022-a1-delete-4 / 2026-11-19T15:01:07.696Z|受控本地夹具；D222|TR19-TC022-a1-delete-4主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-delete-4|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 delete-4：{"label":"delete-4","allRulesHit":true,"expected":"preserved","firstMaintenance":false,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":false,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-delete-4","draftPreserved":true}；证据TC022-a1-delete-4-*.json。

恢复 TC022-a1-delete-4：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-delete-2|全清故障矩阵wx边界delete-2|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-delete-2|解除规则→真实重试→K6恢复|

|TC022-a1-delete-2 / 2026-11-19T15:01:38.328Z|受控本地夹具；D222|TR19-TC022-a1-delete-2主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-delete-2|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 delete-2：{"label":"delete-2","allRulesHit":true,"expected":"preserved","firstMaintenance":false,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":false,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-delete-2","draftPreserved":true}；证据TC022-a1-delete-2-*.json。

恢复 TC022-a1-delete-2：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-delete-3|全清故障矩阵wx边界delete-3|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-delete-3|解除规则→真实重试→K6恢复|

|TC022-a1-delete-3 / 2026-11-19T15:02:08.013Z|受控本地夹具；D222|TR19-TC022-a1-delete-3主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-delete-3|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 delete-3：{"label":"delete-3","allRulesHit":true,"expected":"preserved","firstMaintenance":false,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":false,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-delete-3","draftPreserved":true}；证据TC022-a1-delete-3-*.json。

恢复 TC022-a1-delete-3：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-write-0|全清故障矩阵wx边界restore-write-0|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-write-0|解除规则→真实重试→K6恢复|

|TC022-a1-restore-write-0 / 2026-11-19T15:02:37.750Z|受控本地夹具；D222|TR19-TC022-a1-restore-write-0主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-write-0|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-write-0：{"label":"restore-write-0","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-write-0","draftPreserved":true}；证据TC022-a1-restore-write-0-*.json。

恢复 TC022-a1-restore-write-0：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-write-1|全清故障矩阵wx边界restore-write-1|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-write-1|解除规则→真实重试→K6恢复|

|TC022-a1-restore-write-1 / 2026-11-19T15:03:08.334Z|受控本地夹具；D222|TR19-TC022-a1-restore-write-1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-write-1|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-write-1：{"label":"restore-write-1","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-write-1","draftPreserved":true}；证据TC022-a1-restore-write-1-*.json。

恢复 TC022-a1-restore-write-1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-write-4|全清故障矩阵wx边界restore-write-4|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-write-4|解除规则→真实重试→K6恢复|

|TC022-a1-restore-write-4 / 2026-11-19T15:03:39.289Z|受控本地夹具；D222|TR19-TC022-a1-restore-write-4主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-write-4|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-write-4：{"label":"restore-write-4","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-write-4","draftPreserved":true}；证据TC022-a1-restore-write-4-*.json。

恢复 TC022-a1-restore-write-4：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-write-2|全清故障矩阵wx边界restore-write-2|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-write-2|解除规则→真实重试→K6恢复|

|TC022-a1-restore-write-2 / 2026-11-19T15:04:10.011Z|受控本地夹具；D222|TR19-TC022-a1-restore-write-2主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-write-2|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-write-2：{"label":"restore-write-2","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-write-2","draftPreserved":true}；证据TC022-a1-restore-write-2-*.json。

恢复 TC022-a1-restore-write-2：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-write-3|全清故障矩阵wx边界restore-write-3|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-write-3|解除规则→真实重试→K6恢复|

|TC022-a1-restore-write-3 / 2026-11-19T15:04:40.604Z|受控本地夹具；D222|TR19-TC022-a1-restore-write-3主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-write-3|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-write-3：{"label":"restore-write-3","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-write-3","draftPreserved":true}；证据TC022-a1-restore-write-3-*.json。

恢复 TC022-a1-restore-write-3：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-verify-0|全清故障矩阵wx边界restore-verify-0|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-verify-0|解除规则→真实重试→K6恢复|

|TC022-a1-restore-verify-0 / 2026-11-19T15:05:11.697Z|受控本地夹具；D222|TR19-TC022-a1-restore-verify-0主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-verify-0|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-verify-0：{"label":"restore-verify-0","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-verify-0","draftPreserved":true}；证据TC022-a1-restore-verify-0-*.json。

恢复 TC022-a1-restore-verify-0：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-verify-1|全清故障矩阵wx边界restore-verify-1|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-verify-1|解除规则→真实重试→K6恢复|

|TC022-a1-restore-verify-1 / 2026-11-19T15:05:42.318Z|受控本地夹具；D222|TR19-TC022-a1-restore-verify-1主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-verify-1|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-verify-1：{"label":"restore-verify-1","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-verify-1","draftPreserved":true}；证据TC022-a1-restore-verify-1-*.json。

恢复 TC022-a1-restore-verify-1：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-verify-4|全清故障矩阵wx边界restore-verify-4|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-verify-4|解除规则→真实重试→K6恢复|

|TC022-a1-restore-verify-4 / 2026-11-19T15:06:13.110Z|受控本地夹具；D222|TR19-TC022-a1-restore-verify-4主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-verify-4|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-verify-4：{"label":"restore-verify-4","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-verify-4","draftPreserved":true}；证据TC022-a1-restore-verify-4-*.json。

恢复 TC022-a1-restore-verify-4：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-verify-2|全清故障矩阵wx边界restore-verify-2|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-verify-2|解除规则→真实重试→K6恢复|

|TC022-a1-restore-verify-2 / 2026-11-19T15:06:44.553Z|受控本地夹具；D222|TR19-TC022-a1-restore-verify-2主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-verify-2|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-verify-2：{"label":"restore-verify-2","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-verify-2","draftPreserved":true}；证据TC022-a1-restore-verify-2-*.json。

恢复 TC022-a1-restore-verify-2：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-restore-verify-3|全清故障矩阵wx边界restore-verify-3|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-restore-verify-3|解除规则→真实重试→K6恢复|

|TC022-a1-restore-verify-3 / 2026-11-19T15:07:15.035Z|受控本地夹具；D222|TR19-TC022-a1-restore-verify-3主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-restore-verify-3|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 restore-verify-3：{"label":"restore-verify-3","allRulesHit":true,"expected":"preserved","firstMaintenance":true,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":true,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-restore-verify-3","draftPreserved":true}；证据TC022-a1-restore-verify-3-*.json。

恢复 TC022-a1-restore-verify-3：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-final-exists|全清故障矩阵wx边界final-exists|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-final-exists|解除规则→真实重试→K6恢复|

|TC022-a1-final-exists / 2026-11-19T15:07:46.009Z|受控本地夹具；D222|TR19-TC022-a1-final-exists主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-final-exists|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 final-exists：{"label":"final-exists","allRulesHit":true,"expected":"preserved","firstMaintenance":false,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":false,"noFalseDone":true,"secondWriteThreshold":15,"secondWriteRecordsPreserved":true,"draftName":"TR19-B-preserve-final-exists","draftPreserved":true}；证据TC022-a1-final-exists-*.json。

恢复 TC022-a1-final-exists：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-final-absent|全清故障矩阵wx边界final-absent|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-final-absent|解除规则→真实重试→K6恢复|

|TC022-a1-final-absent / 2026-11-19T15:08:15.738Z|受控本地夹具；D222|TR19-TC022-a1-final-absent主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-final-absent|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 final-absent：{"label":"final-absent","allRulesHit":true,"expected":"cleared","firstMaintenance":false,"firstDone":"已清空全部数据：保质期物品与分类、记账账目、待办、体重记录、识别密钥，以及本次会话的草稿与语音临时结果，都已清掉。","recoveredMaintenance":false,"recoveredDone":"已清空全部数据：保质期物品与分类、记账账目、待办、体重记录、识别密钥，以及本次会话的草稿与语音临时结果，都已清掉。","fiveExact":false,"sixAbsent":true,"journalPresent":false,"noFalseDone":true,"draftName":"","draftPreserved":true}；证据TC022-a1-final-absent-*.json。

恢复 TC022-a1-final-absent：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a1-final-unknown|全清故障矩阵wx边界final-unknown|TR19-B-*|合成五原键精确快照/回读|提交前/pending=clear-final-unknown|解除规则→真实重试→K6恢复|

|TC022-a1-final-unknown / 2026-11-19T15:08:43.442Z|受控本地夹具；D222|TR19-TC022-a1-final-unknown主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a1-final-unknown|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC022参数 final-unknown：{"label":"final-unknown","allRulesHit":false,"expected":"cleared","firstMaintenance":false,"firstDone":"","recoveredMaintenance":false,"recoveredDone":"","fiveExact":true,"sixAbsent":false,"journalPresent":false,"noFalseDone":true,"draftName":"TR19-B-preserve-final-unknown","draftPreserved":false}；证据TC022-a1-final-unknown-*.json。

恢复 TC022-a1-final-unknown：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-022

run B-20261119-01；2026-11-19T15:09:11.421Z；**BLOCKED**。21个失败标签分别真实按钮执行并单独记录；受控边界及每组恢复/第二写/草稿返回已检。详情旧引用、原生确认仍未完整验证；矩阵不以首个绿概括。

证据：TC022-matrix-summary.json与每参数check/first/recovered/boundary/restoration。原生确认未操作成功，受控wx回调不证明原生确认。


|TC023-a1-prepare / 2026-11-19T15:10:09.527Z|受控本地夹具；D222|TR19-TC023-a1-prepare主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC023-a1-prepare|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC023-a1-prepare|真实清理进入prepare后官方冷刷新中断runtime|TR19-B-*|已存完整原值|提交前/pending=clear-prepare|冷启动恢复→精确K6还原|

TC023参数prepare：{"label":"prepare","heldCount":1,"journalSafety":{"exists":true,"parse":false},"rebootMaintenance":false,"rebootRawFiveExact":true,"journalAfterReboot":false,"recoveredFiveExact":true}。

恢复 TC023-a1-prepare：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC023-a1-delete / 2026-11-19T15:10:32.145Z|受控本地夹具；D222|TR19-TC023-a1-delete主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC023-a1-delete|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC023-a1-delete|真实清理进入delete后官方冷刷新中断runtime|TR19-B-*|已存完整原值|提交前/pending=clear-delete|冷启动恢复→精确K6还原|

TC023参数delete：{"label":"delete","heldCount":1,"journalSafety":{"exists":true,"operationId":"clear-1795101042944-6db28214d805a8","kind":"clearAllUndo","entryCount":5},"rebootMaintenance":false,"rebootRawFiveExact":true,"journalAfterReboot":false,"recoveredFiveExact":true}。

恢复 TC023-a1-delete：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC023-a1-rollback / 2026-11-19T15:10:54.429Z|受控本地夹具；D222|TR19-TC023-a1-rollback主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC023-a1-rollback|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC023-a1-rollback|真实清理进入rollback后官方冷刷新中断runtime|TR19-B-*|已存完整原值|提交前/pending=clear-rollback|冷启动恢复→精确K6还原|

TC023参数rollback：{"label":"rollback","heldCount":1,"journalSafety":{"exists":true,"operationId":"clear-1795101065351-766142d7703ed8","kind":"clearAllUndo","entryCount":5},"rebootMaintenance":false,"rebootRawFiveExact":true,"journalAfterReboot":false,"recoveredFiveExact":true}。

恢复 TC023-a1-rollback：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC023-a1-commit / 2026-11-19T15:11:16.945Z|受控本地夹具；D222|TR19-TC023-a1-commit主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC023-a1-commit|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC023-a1-commit|真实清理进入commit后官方冷刷新中断runtime|TR19-B-*|已存完整原值|提交前/pending=clear-commit|冷启动恢复→精确K6还原|

TC023参数commit：{"label":"commit","heldCount":1,"journalSafety":{"exists":true,"operationId":"clear-1795101087879-872ee91a462fc8","kind":"clearAllUndo","entryCount":5},"rebootMaintenance":false,"rebootRawFiveExact":true,"journalAfterReboot":false,"recoveredFiveExact":true}。

恢复 TC023-a1-commit：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC023-a1-bad-journal / 2026-11-19T15:11:39.740Z|受控本地夹具；D222|TR19-TC023-a1-bad-journal主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC023-a1-bad-journal|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC023-a1-bad-journal|真实清理进入bad-journal后官方冷刷新中断runtime|TR19-B-*|已存完整原值|提交前/pending=clear-bad-journal|冷启动恢复→精确K6还原|

TC023参数bad-journal：{"label":"bad-journal","heldCount":1,"journalSafety":{"exists":true,"operationId":"clear-1795101111478-00cc1df87a74e8","kind":"clearAllUndo","entryCount":5},"rebootMaintenance":true,"rebootRawFiveExact":false,"journalAfterReboot":true,"noClearButton":true,"recoveredFiveExact":true,"recoveredMaintenance":false}。

恢复 TC023-a1-bad-journal：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC023-a1-unknown-version / 2026-11-19T15:12:04.019Z|受控本地夹具；D222|TR19-TC023-a1-unknown-version主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC023-a1-unknown-version|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC023-a1-unknown-version|真实清理进入unknown-version后官方冷刷新中断runtime|TR19-B-*|已存完整原值|提交前/pending=clear-unknown-version|冷启动恢复→精确K6还原|

TC023参数unknown-version：{"label":"unknown-version","heldCount":1,"journalSafety":{"exists":true,"operationId":"clear-1795101135191-2ff1514d91afb8","kind":"clearAllUndo","entryCount":5},"rebootMaintenance":true,"rebootRawFiveExact":false,"journalAfterReboot":true,"noClearButton":true,"recoveredFiveExact":true,"recoveredMaintenance":false}。

恢复 TC023-a1-unknown-version：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-023

run B-20261119-01；2026-11-19T15:12:27.699Z；**BLOCKED**。prepare/delete/rollback/commit四真实中断阶段、坏/未知版本日志分别留证；unknown删除回调由022独立参数补证。原生确认及细分提示视觉保缺口。

证据：TC023-summary.json及held/reboot/retry/restoration。原生确认未操作成功，受控wx回调不证明原生确认。


|TC022-a2-final-unknown / 2026-11-19T15:15:16.412Z|受控本地夹具；D222|TR19-TC022-a2-final-unknown主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a2-final-unknown|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC022-a2-final-unknown|最后日志已删回调fail+读/枚举unknown定点补|TR19-B-*|a1误触发不计|提交前/pending=clear|查结果→真实恢复→K6还原|

恢复 TC022-a2-final-unknown：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

022-final-unknown a2定点补：{"allRulesHit":true,"firstMaintenance":true,"firstDone":"","firstText":"清空结果尚未确认，暂时无法保存或导出。请重试恢复以确认数据状态。","sixAbsent":true,"recoveredDone":"已清空全部数据：保质期物品与分类、记账账目、待办、体重记录、识别密钥，以及本次会话的草稿与语音临时结果，都已清掉。","recoveredMaintenance":false,"recoveredSixAbsent":true}。a1错误枚举时点不作业务结论；a2才为该标签有效证据。

|TC024-a1-main-fail / 2026-11-19T15:20:15.246Z|受控本地夹具；D222|TR19-TC024-a1-main-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC024-a1-main-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC024-a1-main-fail|真实main写hold→清理进入→释放首写|TR19-B-*|合成五键|提交前/pending=held-write+clear|查询pending→释放→恢复|

恢复 TC024-a1-main-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC024-a1-main-success / 2026-11-19T15:20:35.622Z|受控本地夹具；D222|TR19-TC024-a1-main-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC024-a1-main-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC024-a1-main-success|真实main写hold→清理进入→释放首写|TR19-B-*|合成五键|提交前/pending=held-write+clear|查询pending→释放→恢复|

恢复 TC024-a1-main-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC024-a1-todo-fail / 2026-11-19T15:20:55.249Z|受控本地夹具；D222|TR19-TC024-a1-todo-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC024-a1-todo-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC024-a1-todo-fail|真实todo写hold→清理进入→释放首写|TR19-B-*|合成五键|提交前/pending=held-write+clear|查询pending→释放→恢复|

恢复 TC024-a1-todo-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC024-a1-todo-success / 2026-11-19T15:21:12.192Z|受控本地夹具；D222|TR19-TC024-a1-todo-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC024-a1-todo-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC024-a1-todo-success|真实todo写hold→清理进入→释放首写|TR19-B-*|合成五键|提交前/pending=held-write+clear|查询pending→释放→恢复|

恢复 TC024-a1-todo-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-024

run B-20261119-01；2026-11-19T15:21:30.488Z；**BLOCKED**。主库和todo两队列×清理失败/成功共4组已实际重叠，第二清理在首写hold期间进入。新密钥入口在维护态消失；统计开关交错/内部提醒参数尚未执行，保留BLOCKED。

证据：TC024-summary.json及admitted/blocked/final时间线。原生确认未操作成功，受控wx回调不证明原生确认。


|TC025-a1-ledger-amount / 2026-11-19T15:23:52.627Z|受控本地夹具；D222|TR19-TC025-a1-ledger-amount主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-ledger-amount|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-ledger-amount|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数ledger-amount：clipboard=0，原main/todo未变=true/true，todo完整=null，ledger完整=null；见TC025-a1-ledger-amount-check.json。

恢复 TC025-a1-ledger-amount：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-ledger-amount-mixed / 2026-11-19T15:24:13.156Z|受控本地夹具；D222|TR19-TC025-a1-ledger-amount-mixed主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-ledger-amount-mixed|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-ledger-amount-mixed|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数ledger-amount-mixed：clipboard=0，原main/todo未变=true/true，todo完整=null，ledger完整=null；见TC025-a1-ledger-amount-mixed-check.json。

恢复 TC025-a1-ledger-amount-mixed：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-ledger-date / 2026-11-19T15:24:33.597Z|受控本地夹具；D222|TR19-TC025-a1-ledger-date主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-ledger-date|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-ledger-date|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数ledger-date：clipboard=0，原main/todo未变=true/true，todo完整=null，ledger完整=null；见TC025-a1-ledger-date-check.json。

恢复 TC025-a1-ledger-date：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-ledger-date-mixed / 2026-11-19T15:24:53.973Z|受控本地夹具；D222|TR19-TC025-a1-ledger-date-mixed主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-ledger-date-mixed|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-ledger-date-mixed|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数ledger-date-mixed：clipboard=0，原main/todo未变=true/true，todo完整=null，ledger完整=null；见TC025-a1-ledger-date-mixed-check.json。

恢复 TC025-a1-ledger-date-mixed：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-todo-null / 2026-11-19T15:25:14.137Z|受控本地夹具；D222|TR19-TC025-a1-todo-null主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-todo-null|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-todo-null|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数todo-null：clipboard=1，原main/todo未变=true/true，todo完整=false，ledger完整=true；见TC025-a1-todo-null-check.json。

恢复 TC025-a1-todo-null：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-todo-null-mixed / 2026-11-19T15:25:34.908Z|受控本地夹具；D222|TR19-TC025-a1-todo-null-mixed主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-todo-null-mixed|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-todo-null-mixed|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数todo-null-mixed：clipboard=1，原main/todo未变=true/true，todo完整=false，ledger完整=true；见TC025-a1-todo-null-mixed-check.json。

恢复 TC025-a1-todo-null-mixed：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-todo-badjson / 2026-11-19T15:25:55.219Z|受控本地夹具；D222|TR19-TC025-a1-todo-badjson主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-todo-badjson|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-todo-badjson|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数todo-badjson：clipboard=0，原main/todo未变=true/true，todo完整=null，ledger完整=null；见TC025-a1-todo-badjson-check.json。

恢复 TC025-a1-todo-badjson：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-todo-io / 2026-11-19T15:26:15.527Z|受控本地夹具；D222|TR19-TC025-a1-todo-io主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-todo-io|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-todo-io|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数todo-io：clipboard=0，原main/todo未变=true/true，todo完整=null，ledger完整=null；见TC025-a1-todo-io-check.json。

恢复 TC025-a1-todo-io：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-main-badjson / 2026-11-19T15:26:36.492Z|受控本地夹具；D222|TR19-TC025-a1-main-badjson主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-main-badjson|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-main-badjson|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数main-badjson：clipboard=1，原main/todo未变=true/true，todo完整=true，ledger完整=false；见TC025-a1-main-badjson-check.json。

恢复 TC025-a1-main-badjson：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-main-io / 2026-11-19T15:26:56.862Z|受控本地夹具；D222|TR19-TC025-a1-main-io主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-main-io|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-main-io|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数main-io：clipboard=1，原main/todo未变=true/true，todo完整=true，ledger完整=false；见TC025-a1-main-io-check.json。

恢复 TC025-a1-main-io：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-maintenance / 2026-11-19T15:27:17.378Z|受控本地夹具；D222|TR19-TC025-a1-maintenance主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-maintenance|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-maintenance|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

## TC025 新FAIL即时记录

真实设置页导出，wx.setClipboardData仅截获参数不外发。todo-null与todo-null-mixed两组：原输入tasks分别[null]、[null,TR19-B-todo]；实际导出tasks分别[]、[合法对象]，两组均提示“已复制到剪贴板”，allTodoPreserved=false。原main/todo同对象新读均未变。违反expiry/F07 AC04a2/AC12a1及v1.1完整性预期：过滤后假完整成功。证据TC025-a1-todo-null[-mixed]-check/after/boundary；**TC025=FAIL**。后续状态模板如BLOCKED只表示额外缺口，不覆盖此FAIL。

TC025参数maintenance：clipboard=0，原main/todo未变=true/true，todo完整=null，ledger完整=null；见TC025-a1-maintenance-check.json。

恢复 TC025-a1-maintenance：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a1-legal / 2026-11-19T15:27:37.231Z|受控本地夹具；D222|TR19-TC025-a1-legal主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a1-legal|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a1-legal|坏记录/读取异常备份完整性|TR19-B-*|原文保留+受控剪贴板不外发|提交前/pending=fixture|K6恢复|

TC025参数legal：clipboard=1，原main/todo未变=true/true，todo完整=true，ledger完整=true；见TC025-a1-legal-check.json。

恢复 TC025-a1-legal：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-025

run B-20261119-01；2026-11-19T15:27:57.693Z；**BLOCKED**。备份12参数已逐一执行；任何已发现过滤后假成功按FAIL追加，不以原文未变豁免导出缺失。恢复未完/错误提示和合法正控分别记录。

证据：TC025-summary.json与各check/boundary/restoration。原生确认未操作成功，受控wx回调不证明原生确认。


|TC025-a2-todo-export-null / 2026-11-19T15:29:09.225Z|受控本地夹具；D222|TR19-TC025-a2-todo-export-null主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a2-todo-export-null|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a2-todo-export-null|独立待办导出null/mixed扩测|TR19-B-todo|剪贴板受控|提交前/pending=seed|K6还原|

恢复 TC025-a2-todo-export-null：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a2-todo-export-mixed / 2026-11-19T15:29:31.278Z|受控本地夹具；D222|TR19-TC025-a2-todo-export-mixed主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a2-todo-export-mixed|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a2-todo-export-mixed|独立待办导出null/mixed扩测|TR19-B-todo|剪贴板受控|提交前/pending=seed|K6还原|

恢复 TC025-a2-todo-export-mixed：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a2-main-io / 2026-11-19T15:29:53.907Z|受控本地夹具；D222|TR19-TC025-a2-main-io主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a2-main-io|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

TC025 a1 main-io原fixture是坏JSON，未实际触发目标read规则，不作为IO证据。a2另行核只读重试入口；主坏JSON已走规范损坏副本保全/空库恢复，allLedgerPreserved=false不自动作FAIL。

恢复 TC025-a2-main-io：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a3-main-io / 2026-11-19T15:30:35.234Z|受控本地夹具；D222|TR19-TC025-a3-main-io主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a3-main-io|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a3-main-io|未知版本只作错误入口布景→合法原文+真实retry读IO故障|TR19-B-*|合法原文留私有snapshot|提交前/pending=main-io|解故障重试→K6恢复|

恢复 TC025-a3-main-io：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

### 2026-11-19T15:33Z 正式状态更正

**E2E-TC-review-025 = FAIL**（E2E-BUG-todo-002由root登记）。025导出无需原生确认；前文通用模板“BLOCKED/原生确认”不适用且撤回。明确反例来自App全量备份设置common/.export-row，不是独立待办页。null/mixed两个原始反例保留。独立待办出口已实际查得null被显示0条且无copy入口；mixed显示1条，真实copy tap尚未截获剪贴板，需继续核隐私边界，不能推断为通过。

023 prepare安全摘要更正：held.storage[5].exists=false，首日志写仍在wx边界hold尚未持久；journal-safety.json catch分支写死exists=true是测试摘要缺陷，以held原存储证据为准。delete/rollback/commit确有实际operationId和5entry完整日志，二者不可混同。

024 a1 main-fail时目标corrupted删除被已准入主写的内部清理提前消费，journal创建在其之后，故该参数不构成清理失败支；仅成功终态事实保留，补测改作用主键删除。

|TC020-a1-todo-local-cancel / 2026-11-19T15:32:12.494Z|受控本地夹具；D222|TR19-TC020-a1-todo-local-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a1-todo-local-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a1-todo-local-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a1-failure：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2-todo-local-cancel / 2026-11-19T15:35:45.779Z|受控本地夹具；D222|TR19-TC020-a2-todo-local-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2-todo-local-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2-todo-local-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2-todo-local-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2-todo-local-fail / 2026-11-19T15:36:11.213Z|受控本地夹具；D222|TR19-TC020-a2-todo-local-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2-todo-local-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2-todo-local-fail|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2-todo-local-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2-todo-local-success / 2026-11-19T15:36:35.315Z|受控本地夹具；D222|TR19-TC020-a2-todo-local-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2-todo-local-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2-todo-local-success|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2-todo-local-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2-todo-all-success / 2026-11-19T15:36:59.624Z|受控本地夹具；D222|TR19-TC020-a2-todo-all-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2-todo-all-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2-todo-all-success|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

025坏主库特殊恢复语义：原文`{TR19-B-broken`启动后精确保存到corrupted，main初始化schemaVersion5且items/weights/ledger均空；设置导出对应恢复后的合法空主库，不以其ledger为空另报FAIL。a1-main-io其实复用了此坏JSON而未命中IO规则，撤回IO贡献；有效IO证据为a3-main-io-check：真实设置retry触发getStorage fail，loadError=true/exportAvailable=false/retryAvailable=true/rawSame=true，解除后真实retry/reexport clipboard=1，rawStillSame=true。

020-a1前置资产错误：合成key未带实现所需sk-前缀，voiceOff=true/提示尚未配置，未发起识别。已恢复，不作业务失败；a2先全禁网络再配置合法格式的本地合成key。

恢复 TC020-a2-todo-all-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2-weight-local-cancel / 2026-11-19T15:37:25.902Z|受控本地夹具；D222|TR19-TC020-a2-weight-local-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2-weight-local-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2-weight-local-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2-weight-local-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2-weight-local-fail / 2026-11-19T15:37:50.697Z|受控本地夹具；D222|TR19-TC020-a2-weight-local-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2-weight-local-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2-weight-local-fail|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2-weight-local-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2-weight-local-success / 2026-11-19T15:38:14.945Z|受控本地夹具；D222|TR19-TC020-a2-weight-local-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2-weight-local-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2-weight-local-success|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2-weight-local-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2-weight-all-success / 2026-11-19T15:38:39.243Z|受控本地夹具；D222|TR19-TC020-a2-weight-all-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2-weight-all-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2-weight-all-success|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2-weight-all-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2-ledger-local-cancel / 2026-11-19T15:39:03.528Z|受控本地夹具；D222|TR19-TC020-a2-ledger-local-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2-ledger-local-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2-ledger-local-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2-ledger-entry：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2b-ledger-local-cancel / 2026-11-19T15:41:48.554Z|受控本地夹具；D222|TR19-TC020-a2b-ledger-local-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2b-ledger-local-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2b-ledger-local-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2b-ledger-local-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2b-ledger-local-fail / 2026-11-19T15:42:12.947Z|受控本地夹具；D222|TR19-TC020-a2b-ledger-local-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2b-ledger-local-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2b-ledger-local-fail|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2b-ledger-local-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2b-ledger-local-success / 2026-11-19T15:42:37.764Z|受控本地夹具；D222|TR19-TC020-a2b-ledger-local-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2b-ledger-local-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2b-ledger-local-success|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2b-ledger-local-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2b-ledger-all-success / 2026-11-19T15:43:01.787Z|受控本地夹具；D222|TR19-TC020-a2b-ledger-all-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2b-ledger-all-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2b-ledger-all-success|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2b-ledger-all-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2b-expiry-local-cancel / 2026-11-19T15:43:26.083Z|受控本地夹具；D222|TR19-TC020-a2b-expiry-local-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2b-expiry-local-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2b-expiry-local-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2b-expiry-local-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2b-expiry-local-fail / 2026-11-19T15:43:49.534Z|受控本地夹具；D222|TR19-TC020-a2b-expiry-local-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2b-expiry-local-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2b-expiry-local-fail|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2b-expiry-local-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2b-expiry-local-success / 2026-11-19T15:44:13.063Z|受控本地夹具；D222|TR19-TC020-a2b-expiry-local-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2b-expiry-local-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2b-expiry-local-success|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2b-expiry-local-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a2b-expiry-all-success / 2026-11-19T15:44:36.574Z|受控本地夹具；D222|TR19-TC020-a2b-expiry-all-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a2b-expiry-all-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a2b-expiry-all-success|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a2b-expiry-all-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-020

run B-20261119-01；2026-11-19T15:45:00.316Z；**BLOCKED**。四模块×局部取消/失败/成功、全清成功的受控识别迟到回调逐组执行。仅客户端边界；真实AI保持041独立缺口。新会话候选正控及不足参数见补充，不凭callback回执判定。

证据：TC020-summary.json与每组pending/old/clear/after-release。原生确认未操作成功，受控wx回调不证明原生确认。


|TC020-a4-todo-all-cancel / 2026-11-19T15:45:19.509Z|受控本地夹具；D222|TR19-TC020-a4-todo-all-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a4-todo-all-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a4-todo-all-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a4-todo-all-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a4-todo-all-fail / 2026-11-19T15:45:43.657Z|受控本地夹具；D222|TR19-TC020-a4-todo-all-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a4-todo-all-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a4-todo-all-fail|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a4-todo-all-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a4-weight-all-cancel / 2026-11-19T15:46:08.529Z|受控本地夹具；D222|TR19-TC020-a4-weight-all-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a4-weight-all-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a4-weight-all-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a4-weight-all-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a4-weight-all-fail / 2026-11-19T15:46:32.666Z|受控本地夹具；D222|TR19-TC020-a4-weight-all-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a4-weight-all-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a4-weight-all-fail|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a4-weight-all-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a4-ledger-all-cancel / 2026-11-19T15:46:56.650Z|受控本地夹具；D222|TR19-TC020-a4-ledger-all-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a4-ledger-all-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a4-ledger-all-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a4-ledger-all-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a4-ledger-all-fail / 2026-11-19T15:47:20.796Z|受控本地夹具；D222|TR19-TC020-a4-ledger-all-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a4-ledger-all-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a4-ledger-all-fail|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a4-ledger-all-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a4-expiry-all-cancel / 2026-11-19T15:47:45.295Z|受控本地夹具；D222|TR19-TC020-a4-expiry-all-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a4-expiry-all-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a4-expiry-all-cancel|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a4-expiry-all-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a4-expiry-all-fail / 2026-11-19T15:48:09.062Z|受控本地夹具；D222|TR19-TC020-a4-expiry-all-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a4-expiry-all-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC020-a4-expiry-all-fail|真实语音入口/录音按钮+wx受控录音/ASR/抽取hold|TR19-B合成候选|外发0，pending可查|提交前/pending=ai-held|释放旧回调后K6恢复|

恢复 TC020-a4-expiry-all-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-020

run B-20261119-01；2026-11-19T15:48:32.625Z；**BLOCKED**。四模块×局部取消/失败/成功、全清成功的受控识别迟到回调逐组执行。仅客户端边界；真实AI保持041独立缺口。新会话候选正控及不足参数见补充，不凭callback回执判定。

证据：TC020-summary.json与每组pending/old/clear/after-release。原生确认未操作成功，受控wx回调不证明原生确认。


|TC020-a3-todo-new-session / 2026-11-19T15:49:41.424Z|受控本地夹具；D222|TR19-TC020-a3-todo-new-session主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a3-todo-new-session|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC020-a3-todo-new-session：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a3-weight-new-session / 2026-11-19T15:50:20.759Z|受控本地夹具；D222|TR19-TC020-a3-weight-new-session主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a3-weight-new-session|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

## 2026-11-19 23:48+08 补证待办检查点

|补证|当前状态/依据|下一步|
|---|---|---|
|020四模块清理范围/结果|24组有效原件：a2 todo/weight8、a2b ledger/expiry8、a4全清cancel/fail8；回调hold/release及同页新读|全清后新会话4正控|
|019有效cancel/fail undo|a1旧tap超过5秒无效原件保留|受控modal挂起后当前可见undo<5s正控；成功后旧事件可达仍独立缺口|
|021/022四旧详情|旧草稿/六键已验证|四模块×cancel/fail/success真实列表进入详情并返回|
|024主写fail|a1故障误消费，无产品结论|定点主键删除；analytics及提醒内部写真实入口|
|025独立mixed导出|只证显示1条，无复制回调不能推断payload|真实按钮文字点击+隐私回调观测；App假完整FAIL已独立充分|
|B探索|NOT-RUN|补证后连续实际15分钟操作|

恢复 TC020-a3-weight-new-session：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a3-ledger-new-session / 2026-11-19T15:50:59.713Z|受控本地夹具；D222|TR19-TC020-a3-ledger-new-session主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a3-ledger-new-session|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC020-a3-ledger-new-session：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a3-expiry-new-session / 2026-11-19T15:51:38.074Z|受控本地夹具；D222|TR19-TC020-a3-expiry-new-session主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a3-expiry-new-session|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC020-a3-expiry-new-session：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC019-a2-cancel / 2026-11-19T15:52:10.898Z|受控本地夹具；D222|TR19-TC019-a2-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC019-a2-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC019-a2-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC019-a2-fail / 2026-11-19T15:52:37.807Z|受控本地夹具；D222|TR19-TC019-a2-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC019-a2-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC019-a2-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

019-a2补正控采用已点击清理入口的wx.showModal回调挂起→布景进入todo当前页真实完成→受控cancel/fail释放→当前可见undo点击。明确受控回调时间线；不代替success后旧事件证据。

|TC021-022-a2-expiry-cancel / 2026-11-19T15:53:03.631Z|受控本地夹具；D222|TR19-TC021-022-a2-expiry-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-expiry-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-expiry-cancel：真实模块行进入详情，清理后真实回栈顶；storageExact=true/sixAbsent=false/editAvailable=true；详TC021-022-a2-expiry-cancel-check.json。

恢复 TC021-022-a2-expiry-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-expiry-fail / 2026-11-19T15:53:33.226Z|受控本地夹具；D222|TR19-TC021-022-a2-expiry-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-expiry-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-expiry-fail：真实模块行进入详情，清理后真实回栈顶；storageExact=true/sixAbsent=false/editAvailable=true；详TC021-022-a2-expiry-fail-check.json。

恢复 TC021-022-a2-expiry-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-expiry-success / 2026-11-19T15:54:03.276Z|受控本地夹具；D222|TR19-TC021-022-a2-expiry-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-expiry-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-expiry-success：真实模块行进入详情，清理后真实回栈顶；storageExact=false/sixAbsent=true/editAvailable=false；详TC021-022-a2-expiry-success-check.json。

恢复 TC021-022-a2-expiry-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-ledger-cancel / 2026-11-19T15:54:33.265Z|受控本地夹具；D222|TR19-TC021-022-a2-ledger-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-ledger-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-ledger-cancel：真实模块行进入详情，清理后真实回栈顶；storageExact=true/sixAbsent=false/editAvailable=true；详TC021-022-a2-ledger-cancel-check.json。

恢复 TC021-022-a2-ledger-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-ledger-fail / 2026-11-19T15:55:02.914Z|受控本地夹具；D222|TR19-TC021-022-a2-ledger-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-ledger-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-ledger-fail：真实模块行进入详情，清理后真实回栈顶；storageExact=true/sixAbsent=false/editAvailable=true；详TC021-022-a2-ledger-fail-check.json。

恢复 TC021-022-a2-ledger-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-ledger-success / 2026-11-19T15:55:32.497Z|受控本地夹具；D222|TR19-TC021-022-a2-ledger-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-ledger-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-ledger-success：真实模块行进入详情，清理后真实回栈顶；storageExact=false/sixAbsent=true/editAvailable=false；详TC021-022-a2-ledger-success-check.json。

恢复 TC021-022-a2-ledger-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-todo-cancel / 2026-11-19T15:56:02.286Z|受控本地夹具；D222|TR19-TC021-022-a2-todo-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-todo-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-todo-cancel：真实模块行进入详情，清理后真实回栈顶；storageExact=true/sixAbsent=false/editAvailable=true；详TC021-022-a2-todo-cancel-check.json。

恢复 TC021-022-a2-todo-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-todo-fail / 2026-11-19T15:56:31.876Z|受控本地夹具；D222|TR19-TC021-022-a2-todo-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-todo-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-todo-fail：真实模块行进入详情，清理后真实回栈顶；storageExact=true/sixAbsent=false/editAvailable=true；详TC021-022-a2-todo-fail-check.json。

恢复 TC021-022-a2-todo-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-todo-success / 2026-11-19T15:57:01.402Z|受控本地夹具；D222|TR19-TC021-022-a2-todo-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-todo-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-todo-success：真实模块行进入详情，清理后真实回栈顶；storageExact=false/sixAbsent=true/editAvailable=false；详TC021-022-a2-todo-success-check.json。

恢复 TC021-022-a2-todo-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-weight-cancel / 2026-11-19T15:57:30.994Z|受控本地夹具；D222|TR19-TC021-022-a2-weight-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-weight-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-weight-cancel：真实模块行进入详情，清理后真实回栈顶；storageExact=true/sixAbsent=false/editAvailable=true；详TC021-022-a2-weight-cancel-check.json。

恢复 TC021-022-a2-weight-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-weight-fail / 2026-11-19T15:58:00.806Z|受控本地夹具；D222|TR19-TC021-022-a2-weight-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-weight-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-weight-fail：真实模块行进入详情，清理后真实回栈顶；storageExact=true/sixAbsent=false/editAvailable=true；详TC021-022-a2-weight-fail-check.json。

恢复 TC021-022-a2-weight-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC021-022-a2-weight-success / 2026-11-19T15:58:31.234Z|受控本地夹具；D222|TR19-TC021-022-a2-weight-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-022-a2-weight-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

旧详情补证TC021-022-a2-weight-success：真实模块行进入详情，清理后真实回栈顶；storageExact=false/sixAbsent=true/editAvailable=false；详TC021-022-a2-weight-success-check.json。

恢复 TC021-022-a2-weight-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC024-a3-main-fail / 2026-11-19T15:59:02.874Z|受控本地夹具；D222|TR19-TC024-a3-main-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC024-a3-main-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC024-a3-main-fail|真实main写hold→清理进入→释放首写|TR19-B-*|合成五键|提交前/pending=held-write+clear|查询pending→释放→恢复|

恢复 TC024-a3-main-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## E2E-TC-review-024

run B-20261119-01；2026-11-19T15:59:33.924Z；**BLOCKED**。主库和todo两队列×清理失败/成功共4组已实际重叠，第二清理在首写hold期间进入。新密钥入口在维护态消失；统计开关交错/内部提醒参数尚未执行，保留BLOCKED。

证据：TC024-summary.json及admitted/blocked/final时间线。原生确认未操作成功，受控wx回调不证明原生确认。


|TC024-a2-analytics-fail / 2026-11-19T15:59:34.124Z|受控本地夹具；D222|TR19-TC024-a2-analytics-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC024-a2-analytics-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC024-a2-analytics-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC024-a2-analytics-success / 2026-11-19T15:59:52.541Z|受控本地夹具；D222|TR19-TC024-a2-analytics-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC024-a2-analytics-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC024-a2-analytics-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC024-a4-reminder-fail / 2026-11-19T16:00:11.724Z|受控本地夹具；D222|TR19-TC024-a4-reminder-fail主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC024-a4-reminder-fail|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC024-a4-reminder-fail|到期合成物品→真实home读取触发提醒内部写hold→清理|TR19-B-item|原记录合成|提交前/pending=reminder-write|解除hold→K6恢复|

恢复 TC024-a4-reminder-fail：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC024-a4-reminder-success / 2026-11-19T16:00:36.139Z|受控本地夹具；D222|TR19-TC024-a4-reminder-success主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC024-a4-reminder-success|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC024-a4-reminder-success|到期合成物品→真实home读取触发提醒内部写hold→清理|TR19-B-item|原记录合成|提交前/pending=reminder-write|解除hold→K6恢复|

恢复 TC024-a4-reminder-success：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a4-todo-export-mixed / 2026-11-19T16:01:01.281Z|受控本地夹具；D222|TR19-TC025-a4-todo-export-mixed主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a4-todo-export-mixed|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

|TC025-a4-todo-export-mixed|独立导出真实copy+隐私边界只读观测|TR19-B-todo/null|原生隐私回调不替代|提交前/pending=copy|K6恢复|

恢复 TC025-a4-todo-export-mixed：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC025-a5-app-visible-mixed / 2026-11-19T16:01:24.764Z|受控本地夹具；D222|TR19-TC025-a5-app-visible-mixed主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC025-a5-app-visible-mixed|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC025-a5-app-visible-mixed：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a5-todo-apply / 2026-11-19T16:02:25.655Z|受控本地夹具；D222|TR19-TC020-a5-todo-apply主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a5-todo-apply|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC020-a5-todo-apply：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a5-weight-apply / 2026-11-19T16:02:41.869Z|受控本地夹具；D222|TR19-TC020-a5-weight-apply主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a5-weight-apply|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC020-a5-weight-apply：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a5-ledger-apply / 2026-11-19T16:02:57.616Z|受控本地夹具；D222|TR19-TC020-a5-ledger-apply主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a5-ledger-apply|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC020-a5-ledger-apply：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC020-a5-expiry-apply / 2026-11-19T16:03:13.538Z|受控本地夹具；D222|TR19-TC020-a5-expiry-apply主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC020-a5-expiry-apply|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC020-a5-expiry-apply：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC022-a3-visible-failure / 2026-11-19T16:03:29.008Z|受控本地夹具；D222|TR19-TC022-a3-visible-failure主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC022-a3-visible-failure|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC022-a3-visible-failure：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|TC018-a4-visible-cancel / 2026-11-19T16:03:47.026Z|受控本地夹具；D222|TR19-TC018-a4-visible-cancel主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC018-a4-visible-cancel|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC018-a4-visible-cancel：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## B探索会话

开始2026-11-19T16:04:04.350Z；计划连续真实操作15分钟，范围返回/清理/旧撤销/设置，D222；无纯等待凑时。每轮实际交互与读数写explore-session.json；业务日期逐轮按Asia/Shanghai记录。

|EXP-B-01 / 2026-11-19T16:04:04.353Z|受控本地夹具；D222|TR19-EXP-B-01主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-01|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

探索EXP-B-01 cancel / 2026-11-20：undoDone=false/299ms，returnGroup=weight，todoExists=true，otherFiveExact=true，draft={"title":"EXP-B-01-draft","note":"","dueISO":"","repeat":""}；逐项={"undoEffective":true,"otherKeysExact":true,"todoExistence":true,"draftLifecycle":true,"groupReturn":true}。

恢复 EXP-B-01：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|EXP-B-02 / 2026-11-19T16:04:47.876Z|受控本地夹具；D222|TR19-EXP-B-02主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-02|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

探索EXP-B-02 fail / 2026-11-20：undoDone=false/319ms，returnGroup=weight，todoExists=true，otherFiveExact=true，draft={"title":"EXP-B-02-draft","note":"","dueISO":"","repeat":""}；逐项={"undoEffective":true,"otherKeysExact":true,"todoExistence":true,"draftLifecycle":true,"groupReturn":true}。

恢复 EXP-B-02：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|EXP-B-03 / 2026-11-19T16:05:31.491Z|受控本地夹具；D222|TR19-EXP-B-03主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-03|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

探索EXP-B-03 success / 2026-11-20：undoDone=false/296ms，returnGroup=weight，todoExists=false，otherFiveExact=true，draft={"title":"","note":"","dueISO":"","repeat":""}；逐项={"undoEffective":true,"otherKeysExact":true,"todoExistence":true,"draftLifecycle":true,"groupReturn":true}。

恢复 EXP-B-03：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|EXP-B-04 / 2026-11-19T16:06:15.518Z|受控本地夹具；D222|TR19-EXP-B-04主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-04|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

探索EXP-B-04 cancel / 2026-11-20：undoDone=false/300ms，returnGroup=weight，todoExists=true，otherFiveExact=true，draft={"title":"EXP-B-04-draft","note":"","dueISO":"","repeat":""}；逐项={"undoEffective":true,"otherKeysExact":true,"todoExistence":true,"draftLifecycle":true,"groupReturn":true}。

恢复 EXP-B-04：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|EXP-B-05 / 2026-11-19T16:06:59.207Z|受控本地夹具；D222|TR19-EXP-B-05主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-05|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

探索EXP-B-05 fail / 2026-11-20：undoDone=false/305ms，returnGroup=weight，todoExists=true，otherFiveExact=true，draft={"title":"EXP-B-05-draft","note":"","dueISO":"","repeat":""}；逐项={"undoEffective":true,"otherKeysExact":true,"todoExistence":true,"draftLifecycle":true,"groupReturn":true}。

恢复 EXP-B-05：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|EXP-B-06 / 2026-11-19T16:07:42.613Z|受控本地夹具；D222|TR19-EXP-B-06主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-06|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

探索EXP-B-06 success / 2026-11-20：undoDone=false/307ms，returnGroup=weight，todoExists=false，otherFiveExact=true，draft={"title":"","note":"","dueISO":"","repeat":""}；逐项={"undoEffective":true,"otherKeysExact":true,"todoExistence":true,"draftLifecycle":true,"groupReturn":true}。

恢复 EXP-B-06：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

|EXP-B-07 / 2026-11-19T16:08:25.802Z|受控本地夹具；D222|TR19-EXP-B-07主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-07|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

探索EXP-B-07 cancel / 2026-11-20：undoDone=false/333ms，returnGroup=weight，todoExists=true，otherFiveExact=true，draft={"title":"EXP-B-07-draft","note":"","dueISO":"","repeat":""}；逐项={"undoEffective":true,"otherKeysExact":true,"todoExistence":true,"draftLifecycle":true,"groupReturn":true}。


## B探索变体（安全续段）

首段7轮实际操作计299794ms；暂停与准备间隔排除。变体开始2026-11-19T16:13:16.753Z，不同来源/快速分组/子页返回/清理顺序；累计实际操作>=900000ms。

探索意图EXP-B-V01：ledger来源经过快速设置分组及子页后todo/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V01 / 2026-11-19T16:13:16.759Z|受控本地夹具；D222|TR19-EXP-B-V01主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V01|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V01：{"n":"EXP-B-V01","source":"ledger","scope":"todo","mode":"cancel","businessDay":"2026-11-20","hypothesis":"ledger来源经过快速设置分组及子页后todo/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["common","weight","expiry","todo","ledger"],"rapidMs":211,"subReturns":[{"expected":"weight","actual":"weight","path":"pages/settings/index"},{"expected":"ledger","actual":"ledger","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true,"ledgerDraftPreserved":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V01"}

恢复 EXP-B-V01：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V02：weight来源经过快速设置分组及子页后todo/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V02 / 2026-11-19T16:14:02.298Z|受控本地夹具；D222|TR19-EXP-B-V02主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V02|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V02：{"n":"EXP-B-V02","source":"weight","scope":"todo","mode":"fail","businessDay":"2026-11-20","hypothesis":"weight来源经过快速设置分组及子页后todo/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["ledger","todo","expiry","common","weight"],"rapidMs":228,"subReturns":[{"expected":"ledger","actual":"ledger","path":"pages/settings/index"},{"expected":"weight","actual":"weight","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V02"}

恢复 EXP-B-V02：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V03：todo来源经过快速设置分组及子页后todo/success，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V03 / 2026-11-19T16:14:46.861Z|受控本地夹具；D222|TR19-EXP-B-V03主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V03|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V03：{"n":"EXP-B-V03","source":"todo","scope":"todo","mode":"success","businessDay":"2026-11-20","hypothesis":"todo来源经过快速设置分组及子页后todo/success，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["common","weight","expiry","todo","ledger"],"rapidMs":237,"subReturns":[{"expected":"weight","actual":"weight","path":"pages/settings/index"},{"expected":"ledger","actual":"ledger","path":"pages/settings/index"}],"undo":{"elapsedMs":270,"done":false},"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"otherFiveExact":true,"undoEffective":true},"overviewTodoDue":0,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V03"}

恢复 EXP-B-V03：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V04：ledger来源经过快速设置分组及子页后all/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V04 / 2026-11-19T16:15:31.573Z|受控本地夹具；D222|TR19-EXP-B-V04主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V04|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V04：{"n":"EXP-B-V04","source":"ledger","scope":"all","mode":"cancel","businessDay":"2026-11-20","hypothesis":"ledger来源经过快速设置分组及子页后all/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["ledger","todo","expiry","common","weight"],"rapidMs":212,"subReturns":[{"expected":"ledger","actual":"ledger","path":"pages/settings/index"},{"expected":"weight","actual":"weight","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true,"ledgerDraftPreserved":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V04"}

恢复 EXP-B-V04：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V05：weight来源经过快速设置分组及子页后all/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V05 / 2026-11-19T16:16:15.446Z|受控本地夹具；D222|TR19-EXP-B-V05主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V05|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V05：{"n":"EXP-B-V05","source":"weight","scope":"all","mode":"fail","businessDay":"2026-11-20","hypothesis":"weight来源经过快速设置分组及子页后all/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["common","weight","expiry","todo","ledger"],"rapidMs":250,"subReturns":[{"expected":"weight","actual":"weight","path":"pages/settings/index"},{"expected":"ledger","actual":"ledger","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V05"}

恢复 EXP-B-V05：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V06：todo来源经过快速设置分组及子页后all/success，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V06 / 2026-11-19T16:16:59.810Z|受控本地夹具；D222|TR19-EXP-B-V06主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V06|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V06：{"n":"EXP-B-V06","source":"todo","scope":"all","mode":"success","businessDay":"2026-11-20","hypothesis":"todo来源经过快速设置分组及子页后all/success，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["ledger","todo","expiry","common","weight"],"rapidMs":240,"subReturns":[{"expected":"ledger","actual":"ledger","path":"pages/settings/index"},{"expected":"weight","actual":"weight","path":"pages/settings/index"}],"undo":{"elapsedMs":245,"done":false},"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"sixAbsent":true,"undoEffective":true},"overviewTodoDue":0,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V06"}

恢复 EXP-B-V06：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V07：ledger来源经过快速设置分组及子页后todo/success，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V07 / 2026-11-19T16:17:44.663Z|受控本地夹具；D222|TR19-EXP-B-V07主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V07|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V07：{"n":"EXP-B-V07","source":"ledger","scope":"todo","mode":"success","businessDay":"2026-11-20","hypothesis":"ledger来源经过快速设置分组及子页后todo/success，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["common","weight","expiry","todo","ledger"],"rapidMs":211,"subReturns":[{"expected":"weight","actual":"weight","path":"pages/settings/index"},{"expected":"ledger","actual":"ledger","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"otherFiveExact":true,"ledgerDraftPreserved":true},"overviewTodoDue":0,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V07"}

恢复 EXP-B-V07：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V08：weight来源经过快速设置分组及子页后todo/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V08 / 2026-11-19T16:18:28.917Z|受控本地夹具；D222|TR19-EXP-B-V08主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V08|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V08：{"n":"EXP-B-V08","source":"weight","scope":"todo","mode":"cancel","businessDay":"2026-11-20","hypothesis":"weight来源经过快速设置分组及子页后todo/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["ledger","todo","expiry","common","weight"],"rapidMs":214,"subReturns":[{"expected":"ledger","actual":"ledger","path":"pages/settings/index"},{"expected":"weight","actual":"weight","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V08"}

恢复 EXP-B-V08：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V09：todo来源经过快速设置分组及子页后all/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V09 / 2026-11-19T16:19:13.245Z|受控本地夹具；D222|TR19-EXP-B-V09主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V09|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V09：{"n":"EXP-B-V09","source":"todo","scope":"all","mode":"fail","businessDay":"2026-11-20","hypothesis":"todo来源经过快速设置分组及子页后all/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["common","weight","expiry","todo","ledger"],"rapidMs":238,"subReturns":[{"expected":"weight","actual":"weight","path":"pages/settings/index"},{"expected":"ledger","actual":"ledger","path":"pages/settings/index"}],"undo":{"elapsedMs":251,"done":false},"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true,"undoEffective":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V09"}

恢复 EXP-B-V09：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V10：ledger来源经过快速设置分组及子页后all/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V10 / 2026-11-19T16:19:57.976Z|受控本地夹具；D222|TR19-EXP-B-V10主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V10|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V10：{"n":"EXP-B-V10","source":"ledger","scope":"all","mode":"fail","businessDay":"2026-11-20","hypothesis":"ledger来源经过快速设置分组及子页后all/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["ledger","todo","expiry","common","weight"],"rapidMs":215,"subReturns":[{"expected":"ledger","actual":"ledger","path":"pages/settings/index"},{"expected":"weight","actual":"weight","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true,"ledgerDraftPreserved":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V10"}

恢复 EXP-B-V10：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V11：weight来源经过快速设置分组及子页后all/success，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V11 / 2026-11-19T16:20:41.638Z|受控本地夹具；D222|TR19-EXP-B-V11主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V11|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V11：{"n":"EXP-B-V11","source":"weight","scope":"all","mode":"success","businessDay":"2026-11-20","hypothesis":"weight来源经过快速设置分组及子页后all/success，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["common","weight","expiry","todo","ledger"],"rapidMs":245,"subReturns":[{"expected":"weight","actual":"weight","path":"pages/settings/index"},{"expected":"ledger","actual":"ledger","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"sixAbsent":true},"overviewTodoDue":0,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V11"}

恢复 EXP-B-V11：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V12：todo来源经过快速设置分组及子页后all/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V12 / 2026-11-19T16:21:26.078Z|受控本地夹具；D222|TR19-EXP-B-V12主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V12|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V12：{"n":"EXP-B-V12","source":"todo","scope":"all","mode":"cancel","businessDay":"2026-11-20","hypothesis":"todo来源经过快速设置分组及子页后all/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["ledger","todo","expiry","common","weight"],"rapidMs":223,"subReturns":[{"expected":"ledger","actual":"ledger","path":"pages/settings/index"},{"expected":"weight","actual":"weight","path":"pages/settings/index"}],"undo":{"elapsedMs":268,"done":false},"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true,"undoEffective":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V12"}

恢复 EXP-B-V12：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V13：ledger来源经过快速设置分组及子页后todo/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V13 / 2026-11-19T16:22:10.846Z|受控本地夹具；D222|TR19-EXP-B-V13主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V13|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V13：{"n":"EXP-B-V13","source":"ledger","scope":"todo","mode":"cancel","businessDay":"2026-11-20","hypothesis":"ledger来源经过快速设置分组及子页后todo/cancel，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["common","weight","expiry","todo","ledger"],"rapidMs":211,"subReturns":[{"expected":"weight","actual":"weight","path":"pages/settings/index"},{"expected":"ledger","actual":"ledger","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true,"ledgerDraftPreserved":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V13"}

恢复 EXP-B-V13：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

探索意图EXP-B-V14：weight来源经过快速设置分组及子页后todo/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。

|EXP-B-V14 / 2026-11-19T16:22:55.614Z|受控本地夹具；D222|TR19-EXP-B-V14主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|EXP-B-V14|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

变体EXP-B-V14：{"n":"EXP-B-V14","source":"weight","scope":"todo","mode":"fail","businessDay":"2026-11-20","hypothesis":"weight来源经过快速设置分组及子页后todo/fail，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。","rapidGroups":["ledger","todo","expiry","common","weight"],"rapidMs":230,"subReturns":[{"expected":"ledger","actual":"ledger","path":"pages/settings/index"},{"expected":"weight","actual":"weight","path":"pages/settings/index"}],"undo":null,"checks":{"sourceReturned":true,"subgroupReturned":true,"todoDraftLifecycle":true,"newDraftSurvivesReturn":true,"noNewPending":true,"storageExact":true},"overviewTodoDue":1,"fixtureDue":"2026-11-20","evidencePrefix":"EXP-B-V14"}

恢复 EXP-B-V14：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

B探索结束：合计实际操作924054ms；21轮（首段7、变体14）；间隔不计。详explore-final.json。

|TC021-a3-default-settings / 2026-11-19T16:24:48.927Z|受控本地夹具；D222|TR19-TC021-a3-default-settings主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|

|TC021-a3-default-settings|五原键合成状态+损坏副本；D222|TR19-B-*|K6原值private-k6-original.json|提交前/pending=seed-extra|按原值恢复|

恢复 TC021-a3-default-settings：K6 exact=true；pages/overview/index；hook=undefined；pending=none。

恢复 B-final：K6 exact=true；pages/overview/index；hook=undefined；pending=none。


## B最终恢复与资源交接

2026-11-19T16:25:13.824Z：K6存在位/类型/值精确相等；额外1历史键精确相等；198生产文件sha256无变化；官方冷刷新后的新runtime为overview单页，__B/旧探针均解除，maintenance/reloadPending=false，pending/unknown=0；外部请求0。原工程保留开启，GUI完成后交主理人；不进入C。详final-check.json。


## B最终逐TC与逐断言对账（本节优先于早期通用模板结论）

run B-20261119-01；1 PASS / 1 FAIL / 6 BLOCKED / 0 NOT-RUN / 0 SKIPPED。实际日期跨11/19–11/20；TR19仅对象标记，跨日后今日日期均按Asia/Shanghai生成。五态按完整TC，内部有效贡献单列，视觉仍由独立席判。


### E2E-TC-review-018 — BLOCKED

逐断言：project/F-01-A30/a1；project/F-01-A35/a1；todo/F-07-AC-04/a1；todo/F-07-AC-10/a1；todo/F-07-AC-10/a2。

有效贡献：a3取消/删除失败/成功：其他五键精确相等；weight67.5kg、ledger123.45、expiry名称逐页回真实栈顶均原样；todo取消/失败恢复草稿，成功键缺/新建空；同对象总览todo空、其他卡匹配未变数据。有效撤销取消/失败由019-a2贡献。



缺口：原生系统确认完整交互不可操作；已知能力障碍，受控wx.showModal仅证明客户端分支。



证据：fixtures/round-1-b/TC018-a3-cancel-check.json；fixtures/round-1-b/TC018-a3-fail-check.json；fixtures/round-1-b/TC018-a3-success-check.json；fixtures/round-1-b/TC019-a2-cancel-check.json；fixtures/round-1-b/TC019-a2-fail-check.json。

### E2E-TC-review-019 — BLOCKED

逐断言：expiry/F-05-AC-12/a2；expiry/F-07-AC-14/a1；todo/F-03-AC-11/a2；todo/F-07-AC-10/a3；todo/F-07-AC-14/a1。

有效贡献：真实完成/撤销正控；a2先真实清理入口hold平台回调，再真实完成daily待办，释放cancel/fail后当前可见undo分别370/340ms内有效，目标done=false且后继撤回。



缺口：局部/全清成功后没有保有可实际进入处理链的合法旧撤销事件，目标及后继不复活断言仍未证；expiry相关旧撤销贡献同样未证。；原生确认完整交互不可操作。

a1旧元素tap在7448–7465ms后，不是有效5秒旧撤销证据；成功回执和undo消失均不作PASS或FAIL。

证据：fixtures/round-1-b/TC019-a2-cancel-check.json；fixtures/round-1-b/TC019-a2-fail-check.json。

### E2E-TC-review-020 — PASS

逐断言：expiry/F-05-AC-12/a2；expiry/F-07-AC-14/a1；todo/F-07-AC-10/a1；todo/F-07-AC-10/a3；todo/F-07-AC-14/a1；weight/F-03-AC-20/a1。

有效贡献：四模块×局部取消/失败/成功、全量取消/失败/成功=24有效组合。实际录入/录音按钮进入，wx录音/ASR/抽取受控，旧回调hold在清理后释放；局部只失效todo，全清成功失效四模块，取消失败保留。所有组存储与清理点相等、外发0。a3全清后4新会话接受新候选；a5四页面真实核对确认/关闭回表单，todo标题/明日、weight67.5kg/今日、ledger23.45/今日、expiry名称回填且存储零新增；expiry日期不作本次候选完整性断言。

仅TC020明示受控客户端验收范围；不证明原生录音授权/真实AI或TC041。通用旧result()追加的原生确认BLOCKED不适用本TC的受控范围，正式撤回。

缺口：本TC受控范围无待执行业务分支。



证据：fixtures/round-1-b/TC020-completed-index.json；fixtures/round-1-b/TC020-a3-todo-new-session-check.json；fixtures/round-1-b/TC020-a3-weight-new-session-check.json；fixtures/round-1-b/TC020-a3-ledger-new-session-check.json；fixtures/round-1-b/TC020-a3-expiry-new-session-check.json；fixtures/round-1-b/TC020-a5-todo-apply-check.json；fixtures/round-1-b/TC020-a5-weight-apply-check.json；fixtures/round-1-b/TC020-a5-ledger-apply-check.json；fixtures/round-1-b/TC020-a5-expiry-apply-check.json。

### E2E-TC-review-021 — BLOCKED

逐断言：project/F-01-A30/a1；expiry/F-05-AC-11/a1；expiry/F-05-AC-12/a1；expiry/F-05-AC-12/a2；expiry/F-07-AC-10/a1；expiry/F-07-AC-13/a1；expiry/F-07-AC-14/a1；todo/F-07-AC-14/a1。

有效贡献：取消K6精确相等；成功点六键全部不存在，停留设置且有完成文案；四草稿/新建为空，expiry仅默认3分类，四总览卡真实空。a2四模块×取消/失败/成功12组旧详情实际返回栈顶：取消失败原文/编辑保留，成功notFound且编辑不可用。a3进入真实weight设置核默认单位/身高/目标，无默认数据偷偷写回。



缺口：原生确认文案的实际展示/取消/确认完整交互不可操作；捕获wx参数不能替代。



证据：fixtures/round-1-b/TC021-a1-check.json；fixtures/round-1-b/TC021-022-details-summary.json；fixtures/round-1-b/TC021-a3-default-settings-check.json。

### E2E-TC-review-022 — BLOCKED

逐断言：expiry/F-05-AC-11/a2；expiry/F-07-AC-10/a1；expiry/F-07-AC-13/a1。

有效贡献：21故障标签：准备写/读回/容量3，五原键delete5/恢复write5/恢复verify5，final日志删除复查存在/已无/unknown3；20个a1有效组+final-unknown的a2。补偿组五原键/损坏副本/草稿精确保全，无假完成；真实retry后解除维护，合法第二写threshold15成功且业务记录不变。unknown先查不重放，解除后retry按六键空的真实结果成功；旧详情失败保留由a2四模块实返补足。



缺口：原生确认完整交互不可操作。

a1-final-unknown故障提前消费，allRulesHit=false，仅资产错位；用a2有效定点补证替代结论，保留原件。

证据：fixtures/round-1-b/TC022-matrix-summary.json；fixtures/round-1-b/TC022-a2-final-unknown-check.json；fixtures/round-1-b/TC021-022-details-summary.json。

### E2E-TC-review-023 — BLOCKED

逐断言：expiry/F-05-AC-11/a2；expiry/F-07-AC-13/a1；expiry/F-07-AC-14/a1。

有效贡献：prepare首日志尚未持久的hold，以及已生成完整journal后的delete/rollback/commit三阶段真实冷刷新；已持久日志均由产品生成并含operationId/kind/5entries。冷启恢复五原键精确相等、日志消失/维护解除。真实生成日志受控破坏或version999后冷启保日志/维护且无清理按钮；回原有效日志→真实retry恢复。unknown由022a2证明不伪成功与查明后恢复。



缺口：原生确认完整交互不可操作。

prepare-held.storage[5].exists=false；早期journal-safety catch误写exists=true，正式撤回该字段推断；未持久首写与持久后删除前阶段区分记录。

计划没有023独立外观判据；坏/未知日志用实际维护页状态、无清理入口、真实重试与存储证明，不再称细分提示视觉为永久障碍。

证据：fixtures/round-1-b/TC023-summary.json；fixtures/round-1-b/TC023-a1-prepare-held.json；fixtures/round-1-b/TC023-a1-bad-journal-reboot.json；fixtures/round-1-b/TC023-a1-unknown-version-reboot.json；fixtures/round-1-b/TC022-a2-final-unknown-check.json。

### E2E-TC-review-024 — BLOCKED

逐断言：expiry/F-05-AC-11/a2。

有效贡献：主库/todo在途真实写hold未完成时进入清理维护闸门，key保存入口不可达。a3主库正确delete阶段失败后已准入threshold15保留；维护期真实weight输入70保存被拒且输入保留。todo失败保已准入done=true；两队列成功六键空。统计开→关闭写hold×清理失败/成功2组和真实home提醒内部写hold×失败/成功2组均执行：失败保关闭状态/提醒标记，成功六键空；reportEvent受控，关闭后无新业务统计事件。



缺口：原生确认完整交互不可操作。

a1-main-fail的corrupted故障被首业务写内部清理提前消费，不能证明清理失败；a3改正确main删除阶段补证。

证据：fixtures/round-1-b/TC024-summary.json；fixtures/round-1-b/TC024-a3-main-fail-check.json；fixtures/round-1-b/TC024-a3-main-fail-new-write-check.json；fixtures/round-1-b/TC024-a2-analytics-fail-check.json；fixtures/round-1-b/TC024-a2-analytics-success-check.json；fixtures/round-1-b/TC024-a4-reminder-fail-check.json；fixtures/round-1-b/TC024-a4-reminder-success-check.json。

### E2E-TC-review-025 — FAIL

逐断言：expiry/F-07-AC-04/a2；expiry/F-07-AC-12/a1。

有效贡献：应用全量导出：todo tasks=[null]或[null,合法]被过滤为空/只剩合法仍复制并toast成功。独立todo mixed导出a4真实文字“复制”、原生隐私自然success，产物同样漏null且toast成功。原库未改。ledger坏金额/日期单条和mixed4组均拒导出/原文不变；todo坏JSON/IO明确拒绝并指向恢复；主库IO a3设置retry有效命中，导出入口隐藏且解除后合法备份完整。维护态无导出入口，有恢复。合法正控不含key/journal/损坏副本。



缺口：本TC受控范围无待执行业务分支。ledger结构坏字段拒导出但仅通用“导出失败，请重试”，hasRetry=false；不把此项写成恢复出口已PASS，交主理人据源AC评估。

a2独立导出只有count/按钮无payload，不作导出完整性结论；a4成功拿到自然授权后的真实产物，才扩大同缺陷出口范围。

主库坏JSON启动把原文精确保存在corrupted后恢复合法空库，不因恢复后空导出另判假成功。

a1-main-io未击中IO，结论用a3替代；本TC无需原生清理确认，早期通用BLOCKED文字撤回。

证据：fixtures/round-1-b/TC025-summary.json；fixtures/round-1-b/TC025-a4-todo-export-mixed-check.json；fixtures/round-1-b/TC025-a4-todo-export-mixed-boundary.json；fixtures/round-1-b/TC025-a3-main-io-check.json；fixtures/round-1-b/TC025-a5-app-visible-mixed-after.json。


探索实际操作924054ms，21轮，首段7轮及14变体；暂停/准备间隔不计。逐轮真假判据无新失败，不外推清后旧撤销已通过。确认缺陷仍为025导出缺项。详explore-final.json及安全切换记录。

视觉：7图，每图单判据，已读图自检页面/时点/无无关工具遮挡；待独立判定。BV07预期按坏源应拒绝备份，成功toast是违约反例。

本批计划内未跑=0；已知不可达原生确认和成功后旧撤销保持BLOCKED；其解除需可操作原生确认与能够在产品UI中实际触发的有效旧事件，不能改data/内部方法或过期tap代替。其他C/D/041与扩测由主理人另派。K6/额外键精确还原、198源文件不变、无mock/pending/unknown，GUI释放。完整结构化汇总final-summary.json。
