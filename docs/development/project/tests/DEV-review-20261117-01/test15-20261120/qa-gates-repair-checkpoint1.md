# TEST15 工程门禁修复检查点1

2026-11-20 / QA `/root/qa_test15_intake`。限定方法维护完成；仅tools/minicheck.js及本席qa-gates-repair-*证据写入，五变异锚尚未改。架构v2.2 / IF09 v1 / 任务书v1.1 / IF05、各原DoD及UX来源沿qa-gates-blockers.md逐行依据。原六闸红例完整保留。

## 当前真实结果

- 完整minicheck **188 PASS / 0 FAIL**，无环境跳过：`qa-gates-repair-04-minicheck-run3.log/json`，11:13:33.374–11:14:05.337 +08，exit0、pid56719已回收，前后469输入exact。输入`qa-gates-repair-step1-run3-baseline.json` aggregate `3a561c76dcda46145b7939483236493ed324682b941f8715d675bf63773abb43`。
- run1原188中186PASS/2FAIL：仅文档行数及连带selfcheck；root同步12307→12372后run2=188PASS。此后反控暴露覆盖结构漏检，保留记录，收紧首次scanFinals调用+返回值断言（同行替换，行数仍12372），run3再取完整绿态。
- 25个隔离负控均命中目标失败，4个隔离基线均11/11通过。`qa-gates-repair-controls-summary.json`串联run3/4/5/6；脚本和所有补跑/原红保留。只临时插入check派发过滤，选中的检查体不改；未执行检查不算PASS。每个JS变异先`node --check` exit0，实际minicheck目标检查exit1，确认具体错误，不以语法/无关红杀死。
- 工具前字节`qa-gates-repair-before-minicheck.js.txt`、精确diff `qa-gates-repair-step1-minicheck.patch`。三项原暂存改名摘要保持exact。无GUI/IDE连接。

## 方法/原断言/反控回链

| TC | 原检查/来源 | 新方法与保留断言 | 反控ID（summary中原件） |
|---|---|---|---|
| TGR01 | 八组L1覆盖 / DoD12/13/16 | 其他7组不改；实际alerts suite的completion helper及scanAlerts/scanAll；storage-queue首次scanFinals和length=1；persist suite读LS_KEY、JSON、onDisk.alerted位及内存/磁盘断言 | coverage-suite/final/disk |
| TGR02 | i18n按作用域 | 绑定ns+点式子对象，逐段own-key解析；函数/方法作用域重置及无原型map保留；别名不豁免 | i18n-namespace/subtree/key |
| TGR03 | scanAll同步外形 / IF09 | 真实成功reader、真实模块调用；立即非Promise且alerts/finals数组可length/map；另等待完成结果 | scan-promise/array |
| TGR04 | 数据准入/隐私 / IF05,DoD36/51/62 | initializing/ioError零事件/写入/归档全部保留；真实新读后两次完成结果1→0且外部归档；预览数组不改内存 | prereq-report/final-repeat/preview-mutation |
| TGR05 | home_view时序 / DoD47 | ready前事件0；队列完成后恰1、report晚于列表setData | home-early/double/render |
| TGR06 | 空态三分支 / F06AC06,DoD18/44 | 每分支实际reader+onShow+队列后新读；notifyOff/muted件数/normal逐字和不得谎报原断言全保留 | empty-notify/muted/normal |
| TGR07 | 跨页静音/撤销 / DoD14/15/17 | 显式共用core/storage及app，读外部库，真实commit/scan后onShow；角标/待处理−1、物品统计不删、muted与恢复全部保留 | ack-noop/restore-noop |
| TGR08 | 终局一次归档折叠 / DoD16/37 | 两次onShow均等真实扫描；首toast含名、handledAt、统计排除、默认折叠/再次不提示全保留 | final-repeat/noarchive |
| TGR09 | 剔除示例埋点 / DoD42 | 扫描完成再取实际home_view；示例确有过期/临期正前置及item_count/三态断言全保留 | demo-item-count/state-count |
| TGR10 | 阈值跨页返回 / DoD9 | 同一模块真实保存；外部库15/7确认后返回onShow，等待扫描重绘；卡片、状态、列表、15选中、回7筛选空全保留 | threshold-save/return-render（后者初次正常、返回保持旧0,0,2而红） |
| TGR11 | unread_count / §12 | 实际完成上报恰1，字段number保留 | unread-count |

所有运行是Node22.22.3受控外部IO夹具；实际storage.load、commit、commitInternal、scan、页面handler/lifecycle执行，未替换生产事务。`settleRead`通过真实队列无变更栅栏和事件循环轮次等待回调派生扫描；没有用ready立即断言、render(true)绕过或同步commit替身。跨页共享仅为opt-in，其余旧夹具调用不改。

## BUG-TEST15-GATE-01

fix_attempt_id TEST15-FIELDS-FIX-02，源码35项 `b6c7aa7a147f76577b5704b3c7352c11c0fc1220eb482ad6ef47ccae006e79cd`。QA独立检查exact diff只把min-width88rpx改44px、width88px!important/min-height44px/flex:none保持；320/375/390/430计算使用宽均88px，旧约束均未超固定宽。`qa-gates-repair-css-equivalence.json`。当前完整minicheck的UX-A01/A05/A06均PASS，原规则未修改。

本席实际view_image查看旧同态`qa-fields-weight-list-scrolled.png`，“记一笔”仍有可对照原生外观；原88×44测量/可点及取消回scroll500参见qa-fields-visual TF09和qa-fields-weight-list-control。因单声明几何等效按派发复用既有效原生业务链；**新源码原生编译/截图NOT-RUN**，不把旧图冒称修后新图。既有原型纵向差异、真机/读屏和AD016/017限制不变。原TEST15-FIELDS-FIX-01有效源码失败1保留。

## 下一段

请root消费本检查点后继续五锚预检/实际定向变异。当前未运行全661变异，未代签C/S/T或③。本段工具输入相关新证据以run3为准；数字文档由root持有写权。
