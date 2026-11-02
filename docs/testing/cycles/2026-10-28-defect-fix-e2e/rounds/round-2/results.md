# round-2 执行记录(回归 + 探索)

周期 2026-10-28-defect-fix-e2e · 回归脚本 `fixtures/run-round1.js`(冻结版重跑)/ 探索脚本 `fixtures/run-round2.js`(原 `.e2e/stack/run-round{1,2}.js`,2026-11-02 随迁移重算路径)
构建:HEAD d786c72 + 工作区未提交缺陷修复 · 模式同 round-1(mixed)

## 回归(全量 13 例)

| TC-ID | 尝试 | 结果 | 备注 |
|---|---|---|---|
| TC-002~TC-013(12 例) | 1 | **pass** | 全部一次通过 |
| TC-001 | 2 | **pass** | 首跑失败于 automator 瞬时响应超时(负载抖动,非产品问题);把该错误纳入元素操作可重试集合后单独重跑通过 |

回归结论:round-1 的全部结论稳定复现;round-1 期间的 11 项测试脚本修复未引入产品行为变化。

## 探索(EX-01~03)

| EX-ID | 尝试 | 结果 | 实际观察 | BUG |
|---|---|---|---|---|
| EX-01 首启空态 | 1 | **pass** | 全空仓:首页空列表+统计零;添加页表单干净+默认分类在;提醒中心三分区空+空态文案;设置页无残留密钥 | 无 |
| EX-02 损坏主键冷启动 | 3 | **pass** | LS_KEY 写脏 JSON→冷启动:主键重建空库、`_corrupted` 副本留证、首页可用;恢复库可写(录入 1 件落盘);恢复库无 continuousMode 字段→默认开→保存留页+toast「已保存,继续录入下一件」+表单重置+分类预填 | 无 |
| EX-03 导出 | 3 | **pass** | 隐私授权按钮(bindtap=onExport)→requirePrivacyAuthorize→setClipboardData;payload 为合法 JSON 字符串(schemaVersion/categories/items/weights/ledgerEntries 全带走),含台账数据,**AI 密钥不进导出**(DoD 98) | 无 |

失败历史(EX-02/EX-03 首跑,均为测试侧期望错误):
1. EX-02 曾期望「保存跳首页」——实际恢复库默认连续录入开→留页(产品正确,baseDb 种子关了该开关致误判)。
2. EX-03 首版 mock 用 `String(options.data)` 存证产生歧义;改为 `typeof|原文` 捕获后证实 payload 一直是合法 JSON 字符串。

## 写操作台账

| 用例 | 操作 | 对象 | 清理 |
|---|---|---|---|
| EX-01/02 | clearStorageSync + 重播种(临时工程模拟器) | 本程序全部键 | 脚本收尾 closeProject+删临时目录 |
| EX-02 | setStorageSync LS_KEY=脏 JSON | LS_KEY/_corrupted | 同上 |
| EX-03 | setStorageSync AI_KEY="sk-e2e-ex03-not-exported"(假密钥,验证不进导出) | `+_aikey` | 用例结束未恢复即销毁(随临时工程) |

## 资源与恢复

- 两个脚本收尾均 closeProject + 删除临时工程目录;未新增常驻服务。
- Mock(chooseMedia/compressImage/request/showToast/showModal/removeStorage/removeStorageSync/setStorage/requirePrivacyAuthorize/setClipboardData/时钟)按用例恢复或随模拟器会话销毁。

## 迁移整理注记(2026-11-02,文档迁移批 E · fused-mp-dev-qa)

- 本文件随 `.e2e/` 整体迁入;除页眉脚本路径外正文未动。证据:截图在本周期 `screenshots/round-2/`(EX-01 两张、EX-02/EX-03 各一张),原始 stdout 在 `logs/`(回归 regress-12of13 + regress-tc001-retry-1of1;探索 explore-1of3 → explore-retry-0of2 → explore-retry2-2of2)。
- **logs 首行横幅均打「E2E round-1」**:系当时 `run-round2.js` 整段复制 run-round1 的横幅所致(盘点 testing.md §三-6),日志为原始输出保留不改;脚本标签已在 `fixtures/run-round2.js` 更正。
- **尝试数口径差异(迁移核对发现,未改任何一方)**:本表 EX-02/EX-03「尝试 3」与 logs 一致(两例各 ✗→✗→✓ 三次);同目录 `results.json` 记 EX-02/EX-03 attempts=2,少计 1。`results.json` 的形状(`id/attempts/final`)与脚本 RESULTS.push 写出的字段(`id/title/ok/ms/note`)不同,属事后汇编件而非脚本原始输出;以 logs 为事实依据,本表数字保留。
