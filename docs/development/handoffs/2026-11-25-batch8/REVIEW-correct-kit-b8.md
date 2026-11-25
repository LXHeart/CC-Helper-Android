# REVIEW-correct-kit-b8 · 批 8 kit 补齐正确性审查（独立上下文 · 只读）

> 审查席：独立正确性审查（通用代理承载；独立上下文，**未读** REVIEW-correct-b8 /
> REVIEW-testing-b8 / REVIEW-security-b8 等其它审查结论）。
> 对象：AD-016 / TOOL-AC-20 的 `kit.lunar` + `kit.kinship` 补齐。
> 基线：`12a6591` + D-B7-02/03 修复 + 本补齐。
> 审查日期：2026-11-25。只读纪律：仅写本报告；业务源码 / 测试 / fixture / 其它 docs 未改；
> 未 git commit；未碰设备 / AVD / MCP；未自行委派；定向 `flutter test` 单文件串行执行（同一时刻 ≤1 进程）。

## 结论

**通过（无阻断项）**。两族实现与权威源逐语义一致，金样本 3082 条 100% 一致，
注册表 37 项且既有 35 个 id 不变，失败/追问/可复制卡语义成立，冻结区未发现本批污染，无新依赖。

- **P0（阻断）**：0
- **P1（严重）**：0
- **P2（一般 / 需裁定）**：1（`kit.lunar` 的「节气」字段只给当日或下一个，未给「所在节气」；
  且年末 `termNextIndex=-1` 时文案写成「表外没有节气」，与「在表内」的事实相悖）
- **P3（低 / 提示）**：5 + 1 项基线冻结过程项（见 §三、§四）

## 一、冻结基线核验（开始 / 结束各一次，均一致）

开始（审查前）与结束（全部读取、测试完成后）两次计算，结果完全相同：

| 项 | 值 | 结果 |
| --- | --- | --- |
| kit 子集 diff（5 文件：`lib/agent/l1_kit_service.dart`、`lib/agent/tools/kit_tools.dart`、`lib/agent/tools/tool_registry_impl.dart`、`test/agent/tool_registry_test.dart`、`tools/node_golden/export_golden.mjs`） | `3a82fc4c9615323a32762ac379595cf4adf821460d5b091d72ad3a2b71cba51c` | 与简报 `3a82fc4c…ca51c` 一致 |
| `lib/core_logic/kit/kinship.dart` | `269eb37c89c5f2a9e383b472927d3cdeee0a8908f29ce3e42fc0406904544f14` | 一致 |
| `lib/core_logic/kit/kinship_data.dart` | `dad85618b562c5c0d11be2af3748caeeebfa10e36ffcde50e7e055a3c30f93f4` | 一致 |
| `test/agent/kit_lunar_kinship_tools_test.dart` | `8de0928dee8f8890252930c4d6d62a331a720c0db5ad333a82ba83810e1a6497` | 一致 |
| `test/l1_golden/kinship_golden_test.dart` | `4df6bfee90db07eb2c3201282de61bca62e0bc82d9322b323da3240429b530c2` | 一致 |
| `test/l1_golden/kinship_runner.dart` | `d67fad286af51fc7ca8e4404518d154c165c5c21374422549f4ec16922350924` | 一致 |
| `tools/node_golden/cases/kinship_cases.mjs` | `2e6c506b739cbaa0c150d081f4fa054784cf5e85aa74fbaa079422544ae1c44a` | 一致 |
| `tools/node_golden/fixtures/kinship.json` | `5a5b0db7527e2f7c5cf6e3e52b36b108967091b7a5f52aa61a92b6a330157628` | 一致 |

冻结区（D-B7 的 `lib/storage/**`、`lib/data_center/**`、`lib/settings/**` 及对应测试）：
其未提交 diff 中 **没有任何** `lunar` / `kinship` / `kit.` 内容（逐文件 grep 为空）；
`cc_helper_app/pubspec.yaml`、`pubspec.lock`、`android/` `git status` 干净。
（过程说明：这些 D-B7 文件的 mtime 晚于 kit 文件，属其他席并发改动，不影响 kit 子集哈希稳定。）

## 二、必核项逐条结论

### 2.1 `kit.lunar` —— 复用引擎 / 日期边界 / 表外与不存在日期

| 必核点 | 结论 | 证据 |
| --- | --- | --- |
| 复用既有引擎，不重写/复制 | ✅ 通过 | `lib/agent/l1_kit_service.dart:715` 直接调 `lunarFromDate(y,m,d)`；`:701` 用引擎的 `lunarIsValidYmd`。`lib/core_logic/kit/lunar.dart` / `lunar_data.dart` 在 `git status` 中**未修改**（0 行 diff）。服务层只新增中文展示名表，不含农历算法/数据表 |
| 展示名与权威 i18n 一致 | ✅ 通过 | 机械对照 `miniprogram/i18n/lunar-data.js` 的 GANZHI(60)/ZODIAC(12)/TERMS(24)/MONTH_NAMES(13)/DAY_NAMES(31)/CONSTELLATIONS(12)：6 个数组 **0 处差异**（`l1_kit_service.dart:494-532`） |
| 日期解析 `YYYY-MM-DD` | ✅ 通过 | 严格正则 `^(\d{4})-(\d{2})-(\d{2})$`（`:537`）；`2026-2-2` / `2026/02/02` / `二〇二六年` / `abc` → needsInput（`:691-697`，工具用例 4 组） |
| 本地今天口径 | ✅ 通过 | 缺省 `ctx.todayIso()`（`kit_tools.dart:510`）→ `ToolContext.todayIso()`（`tool_registry.dart:73`）→ `date_utils.todayIso()`（设备本地日，不另造时钟）；工具用例用固定 `today='2026-11-22'` 钉住 |
| 闰年 2/29 | ✅ 通过 | `lunarIsValidYmd` → `lunarDaysInMonth`（`lunar.dart:28-39,66-70`）闰年感知；JS 侧 `2024-02-29` 与 Dart 引擎同表（既有 lunar 金样本含 `lunar/isValidYmd#24`） |
| 不存在日期（2/30）如实失败 | ✅ 通过 | `lunar.dart:701` 判假 → failed「公历里没有 2026 年 2 月 30 日这一天…」；用例「**日期不存在**（2026-02-30）→ 如实失败，不猜」断言 `status=failed` 且 `card.fields` 为空 |
| 表外如实失败 | ✅ 通过 | 引擎范围 `1900-01-31 ~ 2100-12-31`（`lunar.dart:251-255`，与 `miniprogram/utils/lunar.js:457-462` **逐字同口径**）；1800 / 2101 → failed，无近似值；`1900-01-01`、`1900-01-30` 亦 failed；`1900-01-31`、`2100-12-31` ok（node 实测） |
| 输出字段与引擎语义一致 | ✅ 通过 | 农历月/日/闰（`LunarResult.lunarText`，`:654-662`）、干支年/月/日（索引→名表，`:727-747`）、生肖（`%12`）、节气（`termIndex`/`nextTermIndex`）、星座（索引→名表）；索引与 i18n 表序一致 |
| 不猜、不回落 | ✅ 通过 | 所有失败分支只返回 `failed`，无 data；缺省日期仅在 **date 为空** 时取今天，格式非法/日期不存在/表外均不回落 |
| needsInput 仅在缺参/格式非法 | ✅ 通过 | 唯一 needsInput 分支是正则不匹配（`:691-697`）；缺参走 today；日期不存在/表外走 failed |
| 结果卡可复制 | ✅ 通过 | `successFieldsCard` → `copyAction(copyText)`，copyText 覆盖 6 个字段（`kit_tools.dart:539-546`）；用例断言 copy 动作 payload 含「农历」 |

### 2.2 `kit.kinship` —— 与 `miniprogram/utils/kit.js` 逐语义一致

| 必核点 | 结论 | 证据 |
| --- | --- | --- |
| 原子表 / 词表逐值一致 | ✅ 通过 | 机械对照：`KIN_ATOMS` 12 项 **0 差异**；`KIN_ROLE_CHAINS` 75 项 **0 差异**（键集与值全同）；`kinTerms` 75 项中文与 `miniprogram/i18n/kinship-data.js` TERMS **0 差异**；`kinAtomNames` 与 ATOMS **0 差异** |
| `describe` 分支 | ✅ 通过 | `kinship.dart:247-505` 与 JS `describe`（`kit.js:3056-3173`）逐分支对应：父母系 / 直系祖先 / 旁系 / 旁系配偶 / 堂表 / 同辈 / 侄甥 / 子女 / 孙辈 / 配偶 / 姻亲父母；**链必须被完整消费**（各分支 `length > N → null`，`:301,348,397,411,424,451,463,491`） |
| 空链 / self | ✅ 通过 | 空链 → `sub:self`（`kinship.dart:248-250`）→ `[K.SELF]`；词表判定用 `containsKey` 而非 falsy（`:902-905`），`K.SELF` 的空串规范链不会被误判 |
| 长度 1~4 / 超深 / 非法原子 | ✅ 通过 | 深度检查在原子校验之后（`:877-884`，与 JS `3366-3369` 同序）；5 层 → `E_KIN_DEPTH`；非法原子 → `E_KIN_ATOM` |
| 词表缺失（4 层祖先） | ✅ 通过 | `K.ANC_FFFF` / `K.ANC_MMMM` 算得出 id 但不在 `kinRoleChains` → `E_KIN_UNSUPPORTED`（`:896-906`），不渲染空白 |
| `termIdsOf` | ✅ 通过 | `kinship.dart:508-634` 与 JS `3181-3242` 一致；`sex=-1` 时男女两档都列（direct/anc/cousin/sib/nephew/child/grandchild/spouse/inlaw_*）；`inlaw_sib` 的 fem/unk 分支一致 |
| `reverseDesc` | ✅ 通过 | `kinship.dart:645-851` 与 JS `3258-3335` 一致；长幼未知返回 2 档（cousin/sib 的 ord null 分支，顺序 y/e 与 JS 同）；侄子辈 baseOrd 取反；曾祖辈反向返回 null（如实留空） |
| `kinshipResolve` 返回形状 | ✅ 通过 | 成功 11 键 `ok/gen/line/sub/sex/ord/termIds/reverseIds/reverseOk/chain/mySex`，失败 `{ok:false,err}`（`kinship.dart:861-938`）；`reverseIds` 去重且跳过词表外 id（`:908-920`） |
| 反查多档 / 性别语义 | ✅ 通过 | `mySex` 1/0/-1 与 JS 同口径（非 0/1 归一为 -1）；工具层 `male/female/any` → 1/0/-1（`kit_tools.dart:667-677`）；`reverseOk` 与 `reverseIds` 非空在可达域内等价（全链 ≤3 层 + 4 层抽样 node 实测 0 例外） |
| 中文只在 data 文件 | ✅ 通过 | `kinship.dart` 注释外 **0 个中文字面量**（`test/core_logic/kinship_data_test.dart`「L1 层零中文字面量」通过）；中文词表/原子名/别名/错误文案全部在 `kinship_data.dart` |
| 金样本 100% | ✅ 通过 | 定向跑 `test/l1_golden/kinship_golden_test.dart`：3/3 通过（3082 条逐值，含四个错误码）；另用 Node 内存重生成 fixture 与磁盘 **JSON 逐字节一致**（证明非手改） |

### 2.3 工具层

| 必核点 | 结论 | 证据 |
| --- | --- | --- |
| schema / description | ✅ 通过 | `kit.lunar`：`{date?: string}`、无 required（`kit_tools.dart:493-501`）；`kit.kinship`：`{chain: string[] required, mySex?: enum male/female/any}`（`:580-595`）；description 写明日期格式/缺省今天/表范围/最多 4 层/不猜 |
| `askableFields` | ✅ 通过 | lunar `['date']`（`:504`）；kinship `['chain']`（`:598`）。执行器对 askable 的必填缺失**不判校验失败**（`json_utils.dart:126-133`），交工具产出追问 |
| 中文步进词→原子键映射唯一 | ✅ 通过 | 唯一映射处 `kinChainAliases`（`kinship_data.dart:128-141`，12 词↔12 原子）；服务层只在此查表（`l1_kit_service.dart:822`），并同时接受原子键（`:827`）；全仓无第二处中文→原子映射 |
| 失败卡 | ✅ 通过 | 失败走 `failureCard`（无 `fields`、无成功文案、`failureReason` 独立成行，`card_helpers.dart:43-59`）；lunar/kinship 失败用例均断言 `card.fields` 为空 |
| needsInput 卡 | ✅ 通过 | `needsInputCard` 带 `status=needsInput` + `statusLabel='待补充'`，`MissingFieldFollowUp` 带 field/question（`kit_tools.dart:95-101,512-520,615-623`）；工具用例覆盖 lunar 格式非法、kinship 缺链 |
| 结果 data 键 | ✅ 通过 | 与既有六族同形：`{'module':'kit','result': <文本>}`（`kit_tools.dart:562,663`） |
| 结果卡可复制 | ✅ 通过 | 两族均 `successFieldsCard(..., copyText: ...)`，copy 动作复述整段（`:539-560,646-661`）；用例覆盖 |
| 中性语气 | ✅ 通过 | 卡片/文案无评价标签；kinship 披露含家族假设与词表范围（`kinNoteAssumption` / `kinNoteScope`） |

### 2.4 注册表 / 注释 / prompts

| 必核点 | 结论 | 证据 |
| --- | --- | --- |
| 注册表 37 项 | ✅ 通过 | `KitTools.specs()` 8 项（`kit_tools.dart:26-35`）；11+6+6+6+8=37；`tool_registry_test.dart`「全量注册 37 项」通过 |
| 既有 35 id 不变 | ✅ 通过 | 测试内 `_idsBeforeBatch8`（`tool_registry_test.dart:20-37`）与 HEAD 旧测试的 35 个 id **逐项一致**（独立脚本比对，0 差异）；「只增不改」断言集合差恰为 `{kit.lunar, kit.kinship}`，通过 |
| `KitTools.specs()` 与 `tool_registry_impl` 注释/计数同步 | ✅ 通过 | `tool_registry_impl.dart:7-22` 写 kit 8 项、合计 37；与 `specs()` 一致 |
| prompts 是否需要更新 | ✅ 不需要 | LLM 请求面由 `AgentLoop.toolSchemas(buildDefaultToolRegistry())` 动态投影（`agent_loop.dart:154`），系统提示/`chat/prompts.dart` 未静态枚举工具清单；`chat_controller.dart:139` 计数注释已改 37 |
| 注册表测试标题 | ⚠️ P3 | 「六个模块的工具族齐备」标题与实际的 5 个模块（expiry/ledger/todo/weight/kit）不符（`tool_registry_test.dart:47`），仅标题，无断言影响 |

### 2.5 冻结文件 / 依赖

- 未改 `lib/storage/**`、`lib/data_center/**`、`lib/settings/**` 及其测试（diff 中无 kit 内容；kit 子集哈希稳定）。
- 未改 `android/`、`pubspec.yaml` / `pubspec.lock`；新增 import 全部为包内 `core_logic` 模块（`l1_kit_service.dart:29-38`），**无新依赖**。
- 未改 `lib/core_logic/kit/lunar.dart` / `lunar_data.dart` / `kit.dart` / `dev_tools.dart`（`git status` 无这些文件）。

## 三、问题清单

| # | 级别 | 位置 | 问题 | 建议 |
| --- | --- | --- | --- | --- |
| 1 | **P2 · 需裁定** | `lib/agent/tools/kit_tools.dart:529-533`；`lib/agent/l1_kit_service.dart:608-612` | lunar 卡的「节气」字段：当日是节气 → 显示当日；否则显示**下一个**节气；`termNextIndex=-1`（每年 12/23–12/31，如 2026-12-25、2100-12-31）时显示「**表外没有节气**」——该日期在表内，`prevTermIndex=23`（冬至）明明可用，「表外」表述与事实相悖。同时「所在节气」（当前所处节气段）从未展示，而 dispatch 的表述是「当日/所在节气」 | 建议把引擎已有的 `prevTermIndex` / `prevTermDays` 纳入 `LunarResult`，非节气日展示「所在节气 · 小雪（已过 N 天）」，并把「下一个节气」作为附加行；`-1` 时文案改为「本年节气已到冬至」或「下一个节气在明年」，不要用「表外」。**不含任何错值，不阻断** |
| 2 | P3 | `lib/agent/kit_service.dart:8-10` | 过渡期实现头部仍写「**不注册**：kit.kinship / kit.lunar（已裁定后移…）」，与现注册表 37 项、`tool_registry_impl` 的 8 族注释直接矛盾（本批未改该文件） | 后续把该段改为「八族已注册；本文件仅保留六族过渡实现」，避免读者被误导 |
| 3 | P3 | `test/agent/kit_lunar_kinship_tools_test.dart:79` | 注释称 `2026-11-22 → 农历十月十三（丙午年 乙卯月 丙戌日）`；权威引擎与 Dart 实现均为 **十月十四 / 丙午年 己亥月 庚子日**（JS node 实测 `lunarDay=14, ganzhiMonth=35, ganzhiDay=36`）。断言只依赖「十月」「丙午」，故测试仍有效，但注释错值会误导维护者 | 更正注释；可顺带断言 `己亥`/`庚子` 提高强度 |
| 4 | P3 | `test/agent/tool_registry_test.dart:47` | 测试标题「六个模块」与实际 5 个模块不符 | 改回「五个模块」或按族表述 |
| 5 | P3 | `lib/agent/tools/kit_tools.dart:604-614`；`lib/agent/l1_kit_service.dart:819-821` | 适配层对 `chain` 中的空段做过滤（`["f",""]` → 按 `f` 计算）；JS `kinshipResolve(["f",""])` 返回 `E_KIN_ATOM`。L1 `kinResolve` 本身与 JS 一致且被金样本钉死，分歧只在适配层 | 若要求工具层与 JS 数组入参逐语义一致，去掉空段过滤（或明确记录「空段=忽略」为有意归一化） |
| 6 | P3 · UX | `lib/core_logic/kit/kinship_data.dart:128-141` vs `:107-120` | 入参别名只收「丈夫/妻子」，不收「老公/老婆」；而后者是本项目 `kinAtomNames` 与小程序 ATOMS 的展示名，用户说「老婆的爸爸」会被判「不认识」。dispatch 只列举了 12 词（含丈夫/妻子），实现按令执行，故不判缺陷 | 建议同时收「老公/老婆」为别名（映射仍唯一，不影响 L1/金样本），减少一次改口 |

### 基线冻结范围（过程项，不阻断）

DELIVERY-kit-b8 §2.5 / §2.6 声称本批还改了 `lib/chat/chat_controller.dart`、
`test/agent/agent_loop_test.dart`、`test/agent/kit_tools_test.dart`、`tools/node_golden/README.md`，
并新增 `test/core_logic/kinship_data_test.dart`（6 条）；但这 4 个已跟踪文件与 1 个新增测试
**不在**简报的 5 文件子集哈希 + 7 个新增文件哈希内 → 其内容无法由给定基线证明未漂移。
本席已逐文件人工复核：改动均与「35→37 / 两族已注册」一致，未发现异常；
建议主理人后续把「交付声称改动的全部文件」纳入冻结清单，避免冻结面小于交付面。

## 四、独立验证证据（可复现）

| 验证 | 命令 / 方法 | 结果 |
| --- | --- | --- |
| fixture 非手改 | Node 内存重跑 `kinshipCases(kit)` + `buildFixtureV1`，与磁盘 JSON `JSON.stringify` 比对 | **3082/3082 逐字节一致**（`identical JSON: true`） |
| 原子/词表一致性 | Node 加载 `miniprogram/utils/kit.js` + 正则解析 Dart 表 | `KIN_ATOMS` 12/12、`KIN_ROLE_CHAINS` 75/75、`kinTerms` 75/75、`kinAtomNames` 12/12，**0 差异** |
| lunar 展示名 | Node 加载 `miniprogram/i18n/lunar-data.js` 对比 6 个 Dart 常量数组 | 60/12/24/13/31/12，**0 差异** |
| lunar 边界 | Node `lunarFromDate` | 2026-02-30 → `E_LUNAR_DATE`；1800/2101/1900-01-30/1899-12-31 → `E_LUNAR_RANGE`；1900-01-31、2100-12-31、2024-02-29 → ok；2026-01-01 → `lunarYear=2025`（正月初一为界） |
| 金样本 | `flutter test test/l1_golden/kinship_golden_test.dart` | **3/3 通过**（3082 条 100%） |
| 工具级 | `flutter test test/agent/kit_lunar_kinship_tools_test.dart` | **17/17 通过**（ok / needsInput / failed / 闰月 / 边界 / 多档 / 性别 / 复制） |
| 注册表 | `flutter test test/agent/tool_registry_test.dart` | **9/9 通过**（37 项、35 id 只增不改、id 唯一、schema 齐全） |
| LLM 投影 | `flutter test test/agent/agent_loop_test.dart` | **3/3 通过**（37 项 + 两新 id 在请求面） |
| 词表守卫 | `flutter test test/core_logic/kinship_data_test.dart` | **6/6 通过**（含 L1 零中文） |
| 既有六族回归 | `flutter test test/agent/kit_tools_test.dart` | **14/14 通过** |

> 说明：未跑全量 `flutter test` / `flutter analyze`（属测试席与本席边界外）；
> 上述定向单文件均串行执行，开始前确认另一会话的 `flutter test` 已退出，未并行叠加。

## 五、复核记录（2026-11-25 · 修复轮 P2 定向复核）

> 范围：**只核 A · P2「节气」修复**；B（R1 逐值）/ C（R2 边界）/ D（R3 词表护栏）/ E（P3）
> 未在本节复核。业务源码 / 测试只读；未 commit；未碰设备；未跑变异；
> 定向 `flutter test` 单文件执行，同一时刻 ≤1 进程。
> 说明：修复轮已改 `lib/agent/l1_kit_service.dart`、`lib/agent/tools/kit_tools.dart`
> 与其测试，§一 的旧 kit 子集哈希**不再适用于这两个文件**（属预期）；本次复核时：
> `l1_kit_service.dart` = `965ba7df342040b9cfc216cec04a4baf8a1bd4d67f4edfd9c14842660941b4bf`、
> `kit_tools.dart` = `20d76cde992c448fdb1ef0fa4ada131e9c1f9672c63dae92e5240d9ea3ed821c`、
> `test/agent/kit_lunar_kinship_tools_test.dart` = `752e521dd634bf6dd6a8232478ccd8cce1b8ce4d5274200857f8c88d0f28c0ca`。
> `kinship.dart`（`269eb37c…`）与 `fixtures/kinship.json`（`5a5b0db7…`）未变。

### 5.1 引擎原值 / 不外推

- `LunarResult` 新增 `termPrev` / `termPrevDays`（`l1_kit_service.dart:609-610,646-653`）。
- `_lunarOf` **直接取引擎返回值**：`prevTermIndex = raw['prevTermIndex']`、
  `prevTermDays = raw['prevTermDays']`（`:742-743`）；`termPrev = prevTermIndex >= 0 ?
  _lunarTermNames[prevTermIndex] : ''`、`termPrevDays = prevTermDays`（`:765-766`）。
  **无任何推算、无跨年回填、无近似**。
- 年初 `prevTermIndex = -1` 时 `termPrev = ''` → 卡片写「跨年」而不是编一个「去年冬至」，
  符合「不外推」；该文案只作说明，不冒充节气名。
- `termPrevDays` 在 `termPrev` 为空时保留引擎 `-1`，但卡片不使用（不显示 `-1 天`）。

### 5.2 四态文案（引擎值 + 卡片值）

引擎值由 Node `lunar.lunarFromDate` 独立核对；卡片值由定向测试实测（§5.4）。

| 态 | 抽验日期 | 引擎值 | 卡片文案 | 结论 |
| --- | --- | --- | --- | --- |
| 当日是节气 | 2026-11-22 | term=21 小雪；next=22 大雪（15 天） | 「今日节气 · 小雪」；「下一个节气 · 大雪（15 天后）」 | ✅ |
| 非节气日 | 2025-08-01 | term=-1；prev=13 大暑（已过 10 天）；next=14 立秋（6 天） | 「所在节气 · 大暑（已过 10 天）」；「下一个节气 · 立秋（6 天后）」 | ✅ |
| 年初跨年 | 2026-01-02 | term=-1；prev=-1；next=0 小寒（3 天） | 「所在节气 · 跨年（还没到本年第一个节气）」；「下一个节气 · 小寒（3 天后）」 | ✅（按代码 + 引擎值核，无独立用例） |
| 年末无下一节气 | 2026-12-25 | term=-1；prev=23 冬至（已过 3 天）；next=-1 | 「所在节气 · 冬至（已过 3 天）」；「下一个节气在明年（本年节气已到冬至）」 | ✅ |
| 表末日（附加） | 2100-12-31 | prev=23 冬至（已过 9 天）；next=-1 | 同上；「明年」不落具体日期（不外推） | ✅ |

- `1900` / `2026` / `2100` 的 `gregYearTerms` 均为 **24 条**（Node 实测），故 `next=-1`
  必然已过「冬至」，「本年节气已到冬至」成立。
- 当日恰为「冬至」（本年最后一个节气）时：term 行给「今日节气 · 冬至」、next 行给
  「下一个节气在明年」，两行不冲突。

### 5.3 「表外没有节气」全文检查

- **渲染文本**（`card.fields` + `disclosures` + `copyText`）：**0 处**。
  2026-12-25 用例断言 `textOf` 不含「表外」「没有节气」，通过（`kit_lunar_kinship_tools_test.dart:190-192`）。
- **`cc_helper_app/lib` 字面 grep**：仅 `kit_tools.dart:536` **一处注释**，且是否定式说明
  （「不写『表外没有节气』」），**不是渲染文本**。若门禁按全文字面 grep，建议把这句注释
  改成「不写『表外』」之类，避免误命中。

### 5.4 三条日期抽验（定向工具测试实测）

`flutter test test/agent/kit_lunar_kinship_tools_test.dart` → **22/22 通过**。相关断言：

- 2026-11-22（`:89-104`）：逐值 `公历/农历 十月十四/干支 丙午·己亥·庚子/生肖 马/星座 天蝎`；
  `节气 = 今日节气 · 小雪`；`下一个节气 = 下一个节气 · 大雪（15 天后）`。
- 2025-08-01（`:145-154`）：`农历 = 闰六月初八（2025 年）`；
  `节气 = 所在节气 · 大暑（已过 10 天）`；`下一个节气 = 下一个节气 · 立秋（6 天后）`。
- 2026-12-25（`:184-197`）：`节气 = 所在节气 · 冬至（已过 3 天）`；
  `下一个节气` 含「明年」；`textOf` 不含「表外」/「没有节气」。

### 5.5 AC-20 三态未被破坏

定向测试同名用例全部通过（修复只改成功卡，失败/追问分支未动）：

- `2026-02-30` → `failed`，`card.fields` 为空（`:112-121`）。
- `1800-01-01` / `2101-01-01` → `failed`，原因含 `1900-01-31` / `2100-12-31`，fields 为空（`:123-131`）。
- 格式非法（`2026-2-2` / `二〇二六年` / `2026/02/02` / `abc`）→ `needsInput` + `MissingFieldFollowUp`（`:133-143`）。
- 新增边界用例：`1900-01-30` 表外失败；`1900-01-31` / `2100-12-31` / `2024-02-29` 表内成功（`:156-182`）。

### 5.6 结论

- **P2 已关闭**：所在节气取引擎 `prevTermIndex/prevTermDays` 原值、发散为四态文案；
  年末/年初不再出现「表外」；三条抽验日期断言正确；AC-20 三态未被破坏。
- **新问题（1 项 P3，非阻断）**：`kit_tools.dart:545-547,559,572` 的「下一个节气」
  **标签与值/复制行重复**——卡片行会显示「下一个节气：下一个节气 · 大雪（15 天后）」，
  `copyText` 行为「下一个节气 下一个节气 · 大雪…」；「节气」字段也有轻度重复
  （标签「节气」+ 值「今日节气/所在节气」）。建议 label 保留「下一个节气」，
  value 只写「大雪（15 天后）」/「在明年（本年节气已到冬至）」，`copyText` 同步去掉值前缀。
  仅文案冗余，不影响数据与 AC-20。
- 除上述外，**未发现新问题**（无引擎值外推、无 P2 相关回归、无 AC-20 破坏）。

## 六、接受的偏差（非缺陷，建议主理人知悉）

1. **JS 原型链怪癖**：`KIN_ATOMS["toString"]` 在 JS 中因 `Object.prototype` 为真值而被当作合法原子；
   Dart `containsKey` 只认 12 原子 → 报 `E_KIN_ATOM`。这是**更安全**的行为，金样本已明确排除该类输入
   （`kinship_cases.mjs` 头注释）。若要求与 JS 逐位一致（含 bug），需主理人裁定；本席不建议复刻。
2. **表范围口径**：简报写「范围外（<1901 / >2100）」，引擎真实表范围是 **1900-01-31 ~ 2100-12-31**
   （JS 与 Dart 逐字一致）。`1900-02-01` 会正常返回农历，不属「猜值」；`1900-01-01` 等仍如实失败。
   这是权威表边界，不算缺陷，但验收文案应与真边界对齐。
3. **工具层空链**：L1/JS 空链 = 「自己」；工具层把 `chain: []` 视为缺参 → needsInput
   （dispatch 要求 `chain` 必填且在 askable）。L1 语义未被破坏，仅工具入口选择追问。
4. **`ganzhi` 复制文本**：闰月日期复制文本出现「闰」与「· 闰月」两处（`kit_tools.dart:541`），
   仅冗余，不误报。

## 七、边界遵守声明

- 只写了本报告；未修改任何业务源码、测试、fixture、其它 docs；未 git commit。
- 未碰设备 / AVD / MCP；未自行委派；`flutter test` 单文件串行，同一时刻 ≤1 进程。
- 独立上下文：未读取 REVIEW-correct-b8.md / REVIEW-testing-b8.md / REVIEW-security-b8.md 的结论；
  仅读取了 DISPATCH / DELIVERY（DELIVERY 仅作线索，不采信其结论）与权威源/源码/测试。
- fixture 未手改；所有对照均以 `miniprogram/utils/kit.js`、`miniprogram/utils/lunar.js`、
  `miniprogram/i18n/*.js` 为权威。

## 八、总评

`kit.kinship` 是**逐语义忠实**的 L1 移植：词表/原子/反向/错误码/词表外不空白全部与 JS 一致，
3082 条 JS 权威金样本 100% 通过，且 fixture 可由脚本原样重生成。`kit.lunar` **复用**既有引擎，
表外/不存在日期不猜，失败卡无成功文案，AC-20 三态成立。注册表 37 项、既有 35 id 不变、
工具 schema/askable/卡片/复制均符合既有约定，冻结区与依赖面干净。

**无阻断项**，建议修正 1 项 P2（节气「所在/下一个」与年末「表外」文案）与 5 项 P3；
其中 P2 属口径/展示完整性问题，不影响数据正确性与 AC-20。
