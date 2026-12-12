const noteFix = (id: string, text: string): void => {
  const found = open.find((item) => item.id === id);
  if (found !== undefined) {
    found.suggestion = `${found.suggestion}\n【主会话处置（用户未答复；只选不放宽的 retry）】${text}`;
  }
};
noteFix("M1", "按代码修：today_page.dart 的 _acceptAlternative 对重复日程（repeat 非空且非 none）不再补写 endDate；schedule_commands.dart 的 _validateEvent 放开「重复日程有 endTime、无 endDate」（重复日程本就忽略 endDate，见工单 §9.3）。非重复日程维持现状。补用例：重复日程的更新只给 startTime/endTime 时成功且 endDate 仍为 null；今日页对重复日程接受备选后落库 endDate 仍为 null。");
noteFix("M2", "按文档修，不改实现与测试：workorders/PA-1A.md 在步骤 4（:101）与 §4.3（:142）、§9.3 补明「纯数字形非法（如 25:00）在 add/update 都保持既有失败卡（数字形回归不变，P1-1 已有用例，:140/:143）；全天降级 / 追问只适用于中文说法认不出」。主会话裁定：实现与测试的口径正确，工单补例外即可。");
noteFix("M3", "按代码修，只改 add 路径：schedule_tools.dart 的 schedule.add 在 start.timeUndetermined 为真时不要落 endTime（endDate 已解析可保留，代表日期跨度），结果卡 disclosure 如实写「结束时刻这次没记」。补用例：中文时刻认不出（如「下午六点」）且同时给了 endDate/endTime → 落库 startTime 与 endTime 均为 null、endDate 按解析结果，卡片含「时刻未定」与结束时刻未记的说明。update 侧 clearStartTime 的同形残留属既有行为，本批不改，交 PA-4A 核对。");
state.pending.push("PA-1A 评审死锁处置（主会话，用户未答复）：M1 按代码修（重复日程不补写 endDate + 放开重复日程 endTime 无 endDate + 用例）；M2 不改实现与测试，修订员工单补「纯数字形非法保持失败卡」的例外；M3 按代码修（add 时刻未定时不落 endTime，卡片说明结束时刻未记），update 侧 clearStartTime 的同形残留交 PA-4A。");
await touchLedger();
return {
  action: "retry",
  note: "主会话处置（用户尚未答复；四种处置里只有 accept 是替用户放宽，故只选 retry）：M1/M3 按代码修并补用例，M2 按主会话裁定在工单补纯数字形非法的例外（实现与 P1-1 数字形测试口径保持），详见各条评审意见的 suggestion 与总账待定事项。",
};