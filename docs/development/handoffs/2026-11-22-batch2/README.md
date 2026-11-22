# 批 2 交接记录 · L1 移植 + 工具层 + 真实存储（2026-11-22）

| 项 | 值 |
|---|---|
| 批次 | 批 2：L1 核心逻辑移植（金样本硬护栏）+ 35 项工具层 + 存储换绑 + 对话全链路真数据 |
| 执行 | 客户端席「跑得顺」三轮（storage 路由补齐 / L1 续轮恢复 / 换绑+持久化）+ 主理人（权威链修复、走查、两缺陷修复、V 组补验、本记录）|
| 依据 | development-plan.md §4 批 2 行、§2.2 模块映射表、§2.4 存储；agent-chat.md §2/§4/§7；agent-tools §8 |
| 关联 AC | TOOL-AC 全组（含 21 幂等）、CHAT-AC-02（持久化侧）/06/07/16/17/19、DATA-AC 落盘侧、OV-2/3/6 |

## 一、L1 移植（`lib/core_logic/` 10 模块，纯 Dart 零 Flutter 依赖）

| 模块 | Dart 文件 | 金样例数 |
|---|---|---|
| core | core/core.dart（parseVoiceText 等全量） | 431 |
| ledger | ledger/ledger.dart | 161 |
| todo | todo/todo.dart | 148 |
| todo-store | todo/todo.dart（store 部分） | 27 |
| weight | weight/weight.dart | 239 |
| kit | kit/kit.dart + kit/dev_tools.dart | 310 |
| lunar | kit/lunar.dart + kit/lunar_data.dart | 76 |
| rule | rule/rule_ledger.dart(+_data)、rule/rule_todo.dart | 106 |
| alerts | alerts/alerts.dart | 4 |
| storage | storage/storage_service.dart（含迁移/损坏态/toast 通道） | 30 |
| **合计** | | **1532** |

- 消费方式：`test/l1_golden/`（10 组 `*_golden_test.dart` + `*_runner.dart` + `golden_consumer.dart`）直接读 `tools/node_golden/fixtures/*.json` 逐值断言；**fixture 永不手改**，不一致=移植缺陷。
- JS 权威链修复（主理人直接修复，披露）：`tools/node_golden/cases/storage_cases.mjs` 存根字段名 `wx.store`→`wx.disk` 崩溃修复，storage 夹具 19→30 例后重导出，字节一致性校验通过。

## 二、工具层与真实存储换绑

- **35 项工具**：注册表（C-6 单一投影源）+ 执行引擎（schema 校验/确认门 OV-6/幂等作用域 TOOL-AC-21）+ 结果卡片 + agent loop 回填续轮；camelCase 契约（productionDate/shelfLifeValue/openDate/directExpiryDate…），缺省字段**省键不传空串**（空串过不了 schema）。
- **真实数据仓**（`lib/agent/persisted_data.dart`）：Ledger/Expiry/Todo/Weight 四仓 + `StorageSession`（load-once 合流）+ `lib/agent/l1_kit_service.dart`（Kit 工具）。
- **存储底座**（`lib/storage/`）：`file_raw_store.dart`（文件后端）/`memory_raw_store.dart`（仅测试与未引导态）/`device_id.dart`（进程内去重）/`queue.dart`（串行写队列）/`maintenance_gate.dart`/`migrate.dart`/`envelope.dart`（schemaVersion 5 信封）。
- **引导**（`lib/bootstrap.dart`）：`main.dart` 在 `runApp` 前 `bootstrapStorage()`——文件后端 + `load().timeout(8s)`，损坏/读不出→如实进不可写态（保留数据不静默清空），临时目录兜底但**不静默回退内存**。
- **单点换绑**（`chat_controller.dart`）：`toolServicesProvider`→真实仓、`chatHistoryProvider`→`PersistedChatHistorySource`（自有键 `shelf-life-manager-v1_chat`，不入模块信封/导出/清库）、`storageSessionProvider`（生产由 main 覆盖为文件后端）。
- **双写风险消解**（批 1 遗留 2）：规则接管与 LLM 路径**共用执行器+同一消息 id 幂等作用域**；LLM 失败→规则兜底接管执行落库出卡（AD-007），重试命中已执行标记不重复落库。
- 规则引擎升级 **L1 全量版**：解析接管为 L1 同源（`ruleLedgerFallback`/`coreParseVoiceText`/`weightExtractFallback`），工具调用形状（toolId+args）保持批 1 契约；规则句式=**解析并执行**（agent-chat §2）。

## 三、缺陷记录（本批两处，均已修复+回归+设备复验）

### D-B2-01 跨进程条目 id 碰撞 → 历史旧句重放落库（高危，主理人修复）

- **发现**：V4 断网走查中，发送英文 "test offline 1" → 断网失败接管后竟回复「已记一笔支出 · ¥35.00。已经记上了」且**账本真多出一笔 ¥35**（led_1795338006288_1）；该句不含任何记账要素，35 唯一来源=历史 m1「记一笔午餐 35」。
- **根因**：`chat_controller._nextId()` 每进程从 `m1` 重计数；`_loadPage` 把历史带**原始 id** 装入 `state.entries`；`_find`/`_update` 按 id 首命中 → 新消息 id=m1 与历史 m1 撞号 → 失败接管 `_find(id).text` 取到**历史旧句**当新消息重放解析并执行。附带伤害：`_update('m1', failed)` 把 16:24 旧气泡误标失败。noKey 直连路径（传原文）不受影响，仅 LLM 失败接管/重试等 `_find` 路径中招。
- **修复**：`_nextId()` 改进程级静态计数器（以启动时刻 µs 为基数单调递增，与数据侧 `led_<epoch>` 风格一致）→ 跨进程/跨控制器实例永不撞号。
- **回归**：`test/chat/chat_widget_test.dart` 新组 2 例——失败接管不重放历史旧句（缺陷签名断言）+ 新消息 id 不与历史撞号；**207/207 全绿**。
- **设备复验**：17:12 断网重发 "test offline 2" → 接管回复=「这句我暂时理解不了」（不再重放）；17:19 断网发「记一笔地铁 6」→ 兜底**正确执行当前句**落库 ¥6 交通（V6 顺带闭环）；账本复核无脏数据新增。
- 17:00 的缺陷现场（聊天记录与 led_1795338006288_1）已按原样保留为证据，未清理。

### D-B2-02 规则引擎 expiry 参数短键接缝（主理人修复，走查前段）

- `_parseExpiry` 曾把 L1 解析短键（prod/shelfVal/directExpiry）直接塞进 args → `expiry.add` 三组日期全读不到 → 永远 needsInput 追问。修复为工具契约 camelCase + 缺省省键；单测新增 3 例回归（含 CR-003 无年份不猜）。设备验证：牛奶句 → 卡片到期日 2027-05-20。
- 两个并行批 2 实例的测试均未覆盖此接缝（引擎单测只测引擎、工具单测只测工具，接缝处无断言）——**接缝测试缺口**已由本缺陷补上。

### 裁定与观察项（非缺陷）

- 查询句/待办句在规则模式**如实拒识**（「理解不了」）：与 JS 权威一致（`parseVoiceText` 族边界外），非缺陷；完整问答走 LLM 通道。
- `lib/chat/prompts.dart:78` 引导文案「查到期」属**应用侧超承诺**（需求未含查询句式，代码也未实现）→ 登记**批 3 persona 文案轮**处理（改文案或实现，随批 3 定）。
- 横幅恢复口径（V5 观察）：网络恢复但**未成功请求**时横幅不消失——`reportRecovered()` 只在 Succeeded 后调用，属防假恢复设计；设备级「恢复→成功→消失」全链路受阻于 fake-key（无成功响应），逻辑层已由集成测试断言（横幅收起高度=0），设备级随 AF-2 真钥补验。
- G-02（批 1 登记）：冷启动**未自动定位到最新消息**（重启后视口停在固定偏移、「回到最新」带未读角标）——批 2 三次重启均复现，批 1 原排「批 2 widget 增补断言」未做，**顺延批 3 UI 轮**（现已有持久化历史，可做真断言）。

## 四、验证矩阵

| 层 | 结果 |
|---|---|
| `flutter analyze` | 0 问题 |
| `flutter test` | **207/207 绿**（含 D-B2-01/02 回归 5 例新增） |
| L1 金样本 | 10 模块 **1532 例逐值绿**（JS 权威 fixture 直读） |
| Node 权威侧 | 1051 绿（export_golden.mjs 重导出链） |
| integration_test（AVD 实跑） | chat_flow **2/2** + tool_flow **3/3**（tool_flow 首次设备实跑） |
| MCP 十步走查 ①-⑩ | 全过（证据 01-09）：无 key 冷启/记账卡/体重卡/todo 拒识/expiry 卡（D-B2-02 修复后）/删除确认门/删除执行卡/长按选择/草稿保留 |
| QA V 组（fake-key 包，dart-define 注入） | V4 ✓（断网失败标记+横幅+接管）/ V6 ✓（offline 规则句**执行落库**¥6 交通）/ V7 ✓（「密钥不被服务商接受，去设置页检查一下」Auth 可读原因，与 dio 单测 401 映射互证）/ V5 部分（见上裁定）；V2/V3/V9/V10 P2 可选未做 |
| 落盘核对（run-as） | 信封内容逐项核对：账本 3500fen、体重 67500g、items 删除后 0、chat 22→30+ 条、deviceId 持久 |
| 跨进程持久化 | 三次进程重启 + 一次 `adb install -r` 重装后**历史/数据全保留**（附带验证） |

证据截图：`docs/testing/cycles/2026-11-22-batch2/evidence/01-14`（10=V4 修复后断网态、11=恢复后横幅仍在口径证据、12=V7 鉴权失败、13=V6 offline 落库卡、14=收尾正常包态）。**均未做 L2 视觉目验**（与批 1 同欠账，留视觉席位）。

## 五、产物指纹

- debug 正常包：`build/app/outputs/flutter-apk/app-debug.apk`（212,737,795 B，sha256 `8e25b2cb…`，17:22，含全部修复，设备当前安装态）
- fake-key 联调包：同路径构建（`--dart-define=CC_HELPER_LLM_KEY=sk-invalid-qa`，仅联调用，密钥只在本机命令行）

## 六、遗留与移交

1. **AF-2 真 key 联调（BLOCKED 待用户）**：SSE+tool_calls 真连成功链路、V5 设备级「恢复→成功→横幅消失」、V11 排队连点时序、真实抓包导出复核。命令：`flutter run --profile --dart-define=CC_HELPER_LLM_KEY=sk-xxx -d emulator-5554`。
2. **批 3 入口（persona 文案轮）**：① prompts.dart「查到期」超承诺处理；② 规则模式文案审计（OV-2/OV-3 口径）；③ G-02 冷启动定位最新（widget 断言+实现）；④ 引导页/设置页按计划。
3. **L2 视觉欠账**：批 1 四图 + 批 2 十四图均待视觉席位目验。
4. 会话内中文注入已走通（剪贴板→长按→系统工具栏 Paste by ref）；type_keys CJK 不可用为 MCP/IME 环境限制，非应用缺陷。
5. 测试数据说明：AVD 应用数据含本批走查数据（账本 3 笔：16:24 正常/17:00 D-B2-01 实证/17:19 V6；体重 1 条；物品已删空；聊天 30+ 条）——**17:00 那笔为故意保留的缺陷证据**，如需干净环境可 `adb shell pm clear com.cchelper.app`。
6. 设备状态：AVD 收尾关停（见主理人最终报告）；无 Docker 栈/服务遗留。
