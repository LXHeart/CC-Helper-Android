# A2-01 QA Node 检查点

2026-11-17 Asia/Shanghai；QA 测得全；fix_attempt_id=DEV-review-20261117-01-A2-01。本文件冻结 Node 已执行阶段，后续原生另行追加新证据。生产只读、无依赖/Git/真实存储变更、未使用GUI。

源码基线 mini-a2-source-baseline.json：721e4be1a3dd0cbcae93d9f2747cf940e650d32631469fb8fc2114238790998b；qa-a2-source-before.log verify true。

- 12套定向：qa-a2-impact-02.log **222/222 PASS，0 fail/cancel/skip**，node v22.22.3；其中新增正式协议56+页面17=73项。未跑全量项目门禁。
- DQ：五键完整日志/逐键snapshot与delete failure、全部恢复write/verify failure、准备容量/未知/不保真、最后删除未知双向、7个冷阶段、无效日志、已存在日志、两队列真实hold排空/新写拒绝、旧视图/敏感导出、失败后二次写冷读。
- TC006：实际输入及页面方法、外部modal callback，todo/all×取消/失败/成功，同实例ledger回流；撤销、栈外草稿、迟到实际网络回调、settings/overview恢复入口、导出/迟到load。Node替身不是原生系统确认。
- 3个隔离反向变异由断言抓红：跳过密钥恢复、跳过日志验证、todo越界全局失效。qa-a2-sensitivity.json与三个原始log；临时副本自动删除。非全量mutation，待审C独立复核。

## 测试迁移

原件 qa-a2-test-before/ 保留。qa-a2-legacy-original.log 50=17pass/4fail/29cancel；qa-a2-legacy-migrated-first.log 50/50。

- clear-results / export-backup M11：旧部分删除/mainDeleted=true → IF03v2/D221完整回滚/status failed/原值等价，无日志；失败即停止删除，failures仅触达失败点；UI提示原值保留。
- storage-queue：旧只驱动remove → 同时驱动journal set/rollback；清空期新写旧预期排队成功 → D221入口关闭拒绝且回调不执行，清空完新请求正控制仍成功。
- review-a1-storage：启动不能确认journal存在性时 mutate readFailed→recoveryRequired；恢复存在性未知后不能直接todo.clear，显式恢复后可清。
- clear-results密钥失败场景先执行页面render，真实用户动作前已有状态；失败保原状态及输入，不要求失败回调重复渲染。
- qa-a2-impact-first.log 216=209pass/7fail：export M11同上；cr006与fix-wf3旧内存置DB未取得真实load资格，迁移为loadStoredDB；wxNotFound补成功keys枚举。业务断言保留。qa-a2-consumer-migrated.log 27/27。
- qa-a2-pages-first.log 15=11pass/4fail是QA写错方法名onCheck；按真实WXML/页面改onToggle，qa-a2-pages-corrected.log15/15。未削弱断言，非产品失败。

## 下段

官方CLI核运行版本/恢复入口真实tap、失败恢复前后草稿回流、实际截图读取与方法边界。系统确认通道已知BLOCKED不重试CUA。全部相关真实六键仅内存保护，IO隔离到合成map；不将敏感原文落证据。完成后安全还原/释放。A3基础结论待此必要段完成。

本段未发现产品FAIL；本A2-01有效失败0，A1历史有效失败1独立保留。
