# TC024 统计关闭最小补证（设计终核发现）

本卡先准备，设计席完成释放后由root实际唤醒原E2执行席。全任务N=2含root，仅1活动子席；禁止再委派。授权沿D-222，本地可逆合成数据/受控wx事件边界，不真实外发。项目及源码基线与原round-1-e2卡相同，不改业务代码、配置、依赖、工程门禁。

责任：原E2席独占GUI/CLI/automator，仅追加自己的 `rounds/round-1/results-mini-e2-20261119-01.md`、`fixtures/round-1-e2/`（新前缀TC024-final-*）及必要截图；保留旧件/旧final-check，以独立 `analytics-final-supplement-handoff.json` 和 `analytics-final-supplement-restoration.json` 交接。其他席在代码库工作，不回滚他人修改。

需求由设计v1.4终核正式补入 expiry/F-05-AC-04，归TC024；读取三件套对应稳定断言。最小两项：

1. **关闭首次主写失败**：合法合成源、analytics=true，真实设置页switch关闭；受控且只命中此次关闭的首次落盘失败。新读仍true、UI恢复旧值、失败提示；该动作analytics_toggle=0。已有清理失败不替代此项。无重输真实重试可与下一项顺序合并，需保留失败边界、原记录/旁键、故障次数及冷读/必要恢复证据。
2. **合法成功关闭的payload和时序**：真实switch落盘成功前event=0，实际成功后恰1次analytics_toggle；捕获原始payload和事件次序，核device_id为本合成设备、enabled为字符型false，**不得含item_count或物品内容**。§12已定义enabled动作字段，不把“只带device_id”误解为禁止enabled。独立记录成功落盘、原值新读取和event的顺序；不得只凭Date.now同毫秒推定先后。关闭后一次真实普通业务动作不新增普通事件的DoD57贡献，如设计已有有效证据可明确引用，否则最小执行补齐。

原B/E2事件监测未记payload；成功off写被hold后的清理fail不构成首次off写失败。此次无需重跑mixed事件缺失反例，不扩大为所有统计事件/真实后台验收，不将受控reportEvent触达说成服务端收取。

接入必须核：原工程/AppID/SDK；新只读存储与前次原值一致、K6及extra精确快照0600、所有旧hooks undefined、overview单栈、pending/unknown空、198源码和原index不变。未知先查询，不重放。已有CLI currentPage超时路线不重试，按已核automator入口执行。监测守卫先于合成analytics=true设置，原生业务入口操作、不直接调用handler/store/setData代替。

每项完成落盘原件及参数判定；无需为非视觉数据义务新造视觉门槛。收尾精确恢复K6+extra，清新hook并官方刷新后新runtime读取，核源/index、pending/unknown/控制进程，明确GUI资源交还。原final-check保持历史，不覆盖；新交接提供仅此两项结果及完整恢复路径，整TC024既有FAIL不被局部PASS抹除。完成后停止写入释放，root交设计席消费再进入独立裁决。
