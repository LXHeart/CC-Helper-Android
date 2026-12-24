# TEST15 已知旧项技术复核资料 · correct

主理人机械摘录（仅将相对链接按本文件位置重定位，正文与历史结论不改），来源 `reviews/DEV-review-20261117-01/worklist-round-1.md` 的“CR3 同基线闭环登记”原行。用于完成本轮独立发现后的已知旧项影响核对；不声称旧结论适用于TEST15。旧AD016/017仍证据受阻，本批不扩大其关闭范围。其余按本批差异和适用QA事实评估是否影响原已签结论。

| AD | 修复或补证批次 | 当前裁定 | 执行状态 | QA结果、原维度签认与关闭依据（历史原文） |
|---|---|---|---|---|
| AD003 | CR1-FIX-01；CR-FIX-02 表单有变，CR3 重验 | 采纳-阻塞 | 闭环 | QA TAP 24–27、CR3 原生全清及 C 均 PASS。同一表单全清后恢复当地当天与默认单位；重填、保存及冷读正确，取消、失败及局部清空保留原选择。冷读日期按受控时钟取证。 |
| AD004 | CR1-FIX-01；CR3 重验 | 采纳-阻塞 | 闭环 | QA TAP 33–34 与 C 均 PASS，CR1 独立报告另有旧 schema 正控。两种坏集合分别从“查看”绑定进入对应模块，五处消费者区分读错与真空，健康邻卡及坏原文保留，重试新读恢复。路由与页面逻辑用受控接收核验，错误卡视觉证据见 AD018。 |
| AD005 | CR3-FIX | 采纳-阻塞 | 闭环 | QA TAP 7–9、35–36、49–51 及原生行 10–15，C 均 PASS。三个动作提交前只提示保存中，完成组、计数和重复子项与磁盘一致；失败可重试，成功冷读正确，4999/5000 ms 分界仍通过。关闭 R-C-005 的时窗和提交前状态两部分。 |
| AD006 | CR1-FIX-01；CR3 重验 | 采纳-阻塞 | 闭环 | QA TAP 35–36 与 C 均 PASS。已完成页跨午夜撤销后恢复正确分组，只定位目标行，另一行不受影响，冷读一致；定位依据为受控布局上的滚动请求。 |
| AD007 | CR1-FIX-01；CR3 无图片链变动 | 采纳-阻塞 | 闭环 | QA 离线 PASS，C 沿用，工程 TAP 648–649、680、685 复过。压缩及切图在解码中重选取消后原图仍可继续；真正换图、迟到回调、卸载均有对照。Canvas 时序及相册出口用受控回调。 |
| AD008 | CR1-FIX-01；CR3 无图片链变动 | 采纳-阻塞 | 闭环 | QA 离线核默认宽随剩余首图、重排、手选宽和 8000/8001 边界；C 核 PASS，沿用[作者真实成品](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/tests/DEV-review-20261117-01/cr1-mini-native.jsonl)行 33–34 的 500×100 SDK 读回，CR3 工程 TAP 661–662、681–683 复过。该成品由作者执行，QA 独立执行的是计划与导出边界。 |
| AD009 / R-C-009 | CR1-FIX-01；CR3 无图片链及工作目录变动 | 采纳-阻塞（裁定限本批实测路径） | 闭环（仅 SDK 3.18.0 官方移动路径） | [架构释义](./T-review-001-cr1-contract.md)明确平台临时文件与自建文件归属及官方移动探针。CR1 独立 QA 在 SDK 3.18.0 用真实 Canvas/文件系统完成两批九格，8/1、9/0 后 18 个平台临时路径及 18 个自建目标逐项明确不存在；第 19 个目标在途离页仍可读，回调后删除，源图保留。[QA 原生记录](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/tests/DEV-review-20261117-01/cr1-qa-native.md)与[CR3 C 复核](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/reviews/DEV-review-20261117-01/recheck-3-correct.md)、[T 复核](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/reviews/DEV-review-20261117-01/recheck-3-testing.md)支持该实测范围。关闭只涵盖本批已运行的官方移动路径，不扩大到无 `saveFile` 能力版本；后者物理回收时点及配额仍 NOT-RUN。 |
| AD018 | CR1-FIX-01；CR-FIX-02 | 采纳-阻塞 | 闭环 | QA CR1 局部视觉对照通过，恢复按钮 184×44 逻辑 px 并实点重试。CR2 独立运行证实唯一选中提示、12 个自绘键与保存后从存储读回 67700 克。C、T 签认，CR2 四文件与 CR3 内容相同，BUG-review-019/020 关闭。真机输入法和系统读屏未验。 |
