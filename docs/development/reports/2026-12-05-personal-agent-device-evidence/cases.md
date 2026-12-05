# Personal Agent 真机走查用例 · 2026-12-05

实际机：Xiaomi 10 Ultra / Android 15。生产包保数据升级；首用空态在另包名隔离验证，另包证据不得冒充生产安装包哈希。

| ID | 检查 | 结果、包范围与证据 |
| --- | --- | --- |
| D01 | 生产覆盖安装、冷启动、旧数据与配置可见 | 通过已检查范围。+11 → +12 → +13 均保数据覆盖；firstInstallTime 未变，旧账目/历史可见，原配置成功请求模型。未对全部私有数据做字节审计。[设备终态](device-final.json) |
| D02 | 旧用户不显示首用例句；本地导航可达 | 通过。正式包旧历史无首用例句；“打开个人记忆”“打开今天”“打开设置”本地导航可达。[最终聊天](production-final-chat-stable.png) |
| D03 | 个人记忆新增默认仅本机，保存后可见 | 通过。正式 +12 默认关闭，保存内容可见。[保存图](memory-local-saved.png)；UI 不证明出网体 |
| D04 | 个人记忆编辑、启用、停用、忘记取消与确认 | 通过。正式 +12 编辑及启停，+13 再启用、取消忘记保留、确认删除。[编辑](memory-edited.png)、[取消](memory-forget-cancelled.png)、[删除](memory-forgotten.png) |
| D05 | 记忆冷启动持久化 | 通过。主控 terminate/launch 后内容及关闭状态保留；删除后再次冷启仍为空。[冷启记录](memory-cold-reopen.png)、[后续空态](production-memory-dark-stable.png) |
| D06 | 显式启用记忆在相关真实模型请求中生效 | 原 +12 命中但暴露思考文本；修复后 +13 通过。测试值只录入编辑器，按名称查询正确命中，新答复无思考文本。[修复后答复](memory-enabled-live-answer-fix.png) |
| D07 | 停用或忘记后模型不能通过旧回复继续引用测试值 | 本次可见行为通过。+13 停用后未复述但调用 3 个只读工具；忘记后冷启未复述且无业务工具。手机出网未抓包，请求体裁剪另由工程测试支撑。[停用](memory-disabled-live-answer.png)、[完整答复层级](production-forgotten-answer-final-ui.txt)、[复核](review-memory.md) |
| D08 | 结果卡修改精确打开原账目，保存后同对象更新 | 通过。隔离 +12：35 → 36.50，重启记账仍 1 条；正式 +13：唯一测试备注 3.50 → 4.50，保留同日期/分类/来源。路径由主控实点，精确 ID 另有工程回归。[预填](production-ledger-edit-prefill.png)、[保存](production-ledger-edit-saved.png) |
| D09 | 今天页面来源/原因、空态或分组可见 | 通过已检查范围。隔离 +12 三组及处理后空态；正式 +13 浅深只读冒烟，日期及两种物品来源可见。[深色下半屏](production-today-dark-lower-stable.png) |
| D10 | 今天待办完成后移除，返回原记录可确认 | 隔离 +12 真机通过。当天待办从未完成到已完成，返回今天仅待办移除，习惯保留；未改正式包旧待办。[完成](isolated-todo-done.png)、[移除](isolated-today-todo-removed.png) |
| D11 | 今天习惯打卡后移除 | 隔离 +12 真机通过。原习惯显示当天已打卡、连续 1 天，返回今天移除；未改正式包旧习惯。[打卡](isolated-habit-done.png)、[移除](isolated-today-habit-removed.png) |
| D12 | 今天物品编辑期限后刷新、回前台/手动刷新 | 隔离 +12 真机通过。保质期 7 → 30 天，到期从 12/12 → 2027/01/04，返回移除；刷新与回前台仍一致。正式 +13 仅查看/刷新；午夜切换为工程证据。[详情](isolated-expiry-detail-after.png)、[移除](isolated-today-expiry-removed.png) |
| D13 | 个人记忆及今天的深浅主题与键盘布局 | 该机竖屏已检查状态通过。个人记忆浅深稳定软键盘无遮挡；今天浅深稳定列表可读。旧动画过渡帧保留，补证关闭缺口；不含横屏/高字号矩阵。[浅色键盘](production-memory-light-keyboard-stable.png)、[深色键盘](production-memory-dark-keyboard-stable.png)、[今天深色](production-today-dark-stable.png) |
| D14 | 隔离安装首用 3 场景，点击只填草稿，已有草稿不覆盖 | 隔离 +12 真机通过。无 key 三例句；点记账填草稿后例句禁用，再点体重未覆盖。附件保护只做工程回归。[首用](isolated-first-use.png)、[草稿](isolated-example-draft.png) |
| D15 | 隔离包无模型示例实际落库、冷启动已有用户状态 | 隔离 +12 真机通过。记账、67.5 公斤、牛奶期限均成功；杀进程重启后三域各 1 条，首用隐藏。进程动作由主控记录。[数量](isolated-data-counts-cold.png)、[体重](isolated-weight-card.png)、[物品](isolated-expiry-card.png) |
| D16 | 测试数据清理与生产终态核对 | 通过本轮清理范围。正式测试记忆及账目移除，账本剩旧 3 条；隔离包卸载；主题恢复跟随系统，剪贴板清空，空输入无键盘。验证历史保留。[账本](production-ledger-cleanup-list.png)、[主题](production-theme-restored-final.png)、[设备](device-final.json) |

用户既有记录、历史和凭据不执行清空；不读出密钥。生产的测试对话需保留可追查回执，不通过清空全历史清理。实际网络请求次数、业务新增/更新/删除及失败如实记录。

最终结果不是“正式 +13 全产品 16/16 验收”：上述用例包含正式包、同源隔离包和工程补证，各自范围如表。真实模型主动发起 5 轮，工具续轮 HTTP 次数未抓包计数；最初思考文本外露已修复并复测。详见[主报告](../2026-12-05-personal-agent-device-verification.md)与两份[记忆](review-memory.md)、[流程](review-flows.md)复核。
