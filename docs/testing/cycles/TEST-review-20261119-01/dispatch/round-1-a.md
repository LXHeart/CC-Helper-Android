# round-1-A 小程序执行派发

继承 intake.md、state、test-plan/test-cases/coverage v1.0、smoke-01原始结果。用户续跑同一任务，D222；N=2含root，整棵任务树唯一子席，禁止再委派。scope=本次开发core全周期中的有限A批；TC007–017共11条，所有必需子断言逐条落行，未可运行支必须有具体解除条件。生产基线198文件c75f10794451b964d4c6bed4c968d425560d3fbea7bce2058a883d908720be90，沿原工程。

## 所有权和资源

project_root=/Users/LXH/claude/CC Helper；package_root=/Users/LXH/.codex/skills/fused-mp-test-team。唯一工程miniprogram，AppID wxf4ae013f03f2847c；官方wechatide0.3.11/clientName Codex，Node miniprogram-automator0.13.0 ws://127.0.0.1:9420；SDK3.18.0、screen375×812/windowHeight721。smoke最终overview单页、K6 exact、probes无、maintenance/reloadPending=false、图片残留0。GUI/CLI/Node交本执行席独占；现有环境先核实际状态/源码匹配，不另起栈、不安装依赖或改构建配置。已知skill-call currentPage两次超时不要原样重复；native modal命令回执但未dismiss、CUA捕获白屏及日期picker无可靠路径均已保留，不无依据重试。

只写本周期 rounds/round-1/results-mini-a-20261119-01.md、fixtures/round-1-a/、screenshots/round-1-a/（含辅助驱动/原始输出）；只读其他角色文件。你并非独占代码库，不回滚他人修改。不得改业务、正式测试、三件套、state或BUG，不执行②工程闸门。

## 依据、边界与已知依赖

001/004 PASS；002保存落点FAIL=E2E-BUG-ledger-001，003日期新建BLOCKED但完成撤销冷持久化PASS；005/006系统选择器BLOCKED但真实canvas文件已取证。冒烟整体未放行，只释放已经证实的独立支：007分类/直填；008可采用本轮合成fixture核导出，不能声称四模块真实新增闭环全通过；009–017按子断言使用真实可运行入口。TC012删除确认、TC015原生确认沿已知能力障碍保留BLOCKED，不把受控确认伪称真实系统操作；可作明示受控分支补证但不抵销原必需断言。对TC013/016跨页竞争必须真实第二事件进入首写未释放窗口，顺序await不算竞争。无法得到现实入口证据就如实BLOCKED，独立步骤继续。

Q-TR-001仅TC011合法JSON/items非数组终态冲突：expiry §6.5/DoD20说备份重置，project A29/IF05说错误且不覆盖。不得自行挑实现做预期；仅该终态BLOCKED，非法JSON保护/恢复、deviceId仍需执行。

## 操作与证据

沿D222本机可逆测试授权，K6每条写前存在位/原类型/原值0600快照（可读取本轮已核原快照作对账，不能公开其值）。ai.KEY_STORAGE先解析实际键名，勿创建符号字面键。使用合成标记，网络禁止外发；受控wx存储读写故障、回调屏障、时钟与剪贴板出口允许，用于明确边界；page方法/setData/store不能替代业务tap/input。写前在results记录意图、标记、键、pending；unknown先新读不得重放。每条结束解除hook/回调、精确还原并冷新读；批末核source198与K6、pending、探针、当前页/栈、文件清理。

每条有run/attempt、实际步骤与期望、每个必需贡献状态、前后新读和证据指针。时间边界/跨页竞争须时间线。视觉只自检取景/geometry，产出visual-candidates.json含≤8图一批的单一判据/预期源/实际取景事实，交独立视觉席。颜色/图片判断不由执行席自签。

出现FAIL立即回传根，含复现/预期/实际/原件及影响建议；同路径连续2次失败停止原样重试。每条及时落盘，约5分钟给简短检查点。有限11条完成并精确清理后释放资源/槽位；不要自行进入B批。完成不是全部业务PASS，也不作终裁。
