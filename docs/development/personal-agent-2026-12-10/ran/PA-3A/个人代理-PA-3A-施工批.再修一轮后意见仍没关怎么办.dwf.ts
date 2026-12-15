// 主会话 2026-12-15 的决定：用户未在场，不替用户放宽标准；这是最后一次再修机会，按处置说明定点再修。
const expected = ["C26", "C28", "C29", "C30", "C31"];
const lines = [
  "主会话的决定（2026-12-15，用户未在场、尚未答复）：不替用户放宽标准，定点再修下面点名的意见。",
  "点名的五条都认同，按确认员的建议修并补用例；都在应用层解决，不改 core.dart、todo.dart 及工单其余禁改文件，不新增依赖。",
  "C26：全量重排已经串行，剩下的是发布门日程回调的顺延分支——_handleScheduleCallback 读完日程后还异步读权限和开关，_applySchedule 的 defer 分支仍按读到的旧事件直接排桥。排桥前在同一事件的串行段内重读日程：事件已删或 updatedAt 变了就不排，返回值能区分「没排」；排完再重读，变了就按最新事件重算。走 syncAll 的 reconcile 分支不动。",
  "C28：认领占位（lastError 为 kScheduledTaskErrorClaimPending）和最终结果共用同一执行点与水位。水位与 lastRunAt 相等时，包内是占位而本机是同一执行点的最终结果，保留本机的 lastResult 与 lastError；反过来本机是占位、包内是最终结果时，也不让占位盖掉最终结果。补用例：认领期间导出的包，在本机写完成功或带具体原因的失败后恢复，任务行显示确认后的结果。",
  "C29：把「发布前的资格」（任务在、未完成、同版本、同认领）和「发布后的结果归属」（投递凭据仍是这一笔）分开判断。发布后的回写只核对凭据与账上的 generation、consumedAtEpoch 一致，任务此时已完成也照常把结果记下（成功记 ok，失败把凭据置为不再在途），不改完成状态；发布前那次复核仍要求未完成。补确认员列的交错用例，断言只投一次。",
  "C30：恢复对账在途时不再一律延后。普通同步照常跑，但跳过对账名单里的任务（对账开始时读到的那批），名单外的任务（含用户新建的）立即处理；名单里的过期活账在对账裁决前不被普通同步降级；对账自己写账引起的同步仍合并到对账结束后。补确认员列的用例，核对新任务的设备排程与账。",
  "C31：扫描的队列任务里不再经会话的 load() 等后面的重载。入队前已经装载过，出队后直接读当前内存态并检查读状态，是错误态就不写、如实返回。补确认员列的用例：同一会话先阻塞队首，再依次排入扫描和错误重载，放行后两者和后续写入都能结束。",
  "做不通的不要硬做，停下来说清卡点再来问。全程不运行测试；用例写完整，未执行前不标通过，交接里单列待核对与未实测项。",
];
const present = open.map((one) => one.id);
const unmentioned = present.filter((id) => !expected.includes(id));
const absent = expected.filter((id) => !present.includes(id));
if (unmentioned.length > 0) lines.push(`清单里另有没点名的意见 ${unmentioned.join("、")}：认同的修掉，不认同的给出证据。`);
if (absent.length > 0) lines.push(`说明点到了清单里已经没有的编号 ${absent.join("、")}，忽略那几条。`);
const remedy: ReviewRemedy = { action: "retry", note: lines.join("\n") };
return remedy;