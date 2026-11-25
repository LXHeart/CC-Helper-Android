# DELIVERY-kit-b8 · 批 8 补齐交付（client-kit-b8 · `kit.lunar` + `kit.kinship`）

> 交付席：客户端实现席 **client-kit-b8**（`fused-android-client`）· 2026-11-25。
> 基线：`12a6591`（批 7 收口）+ 工作区已有 D-B7-02/03 修复（**冻结，未碰**）。
> 范围：`docs/development/handoffs/2026-11-25-batch8/DISPATCH-kit-b8.md` §二 / §三 / §四
> （**只** `kit.lunar` + **只** `kit.kinship`；含金样本、工具级测试与变异台账）。
> 状态：**两族工具的实现 + 验收行为全部成立并有测试钉住**；全量 **665 测试绿**
> （基线 625 + 本席新增 40）；`flutter analyze` **0**；守卫**双绿**；
> 变异 **6 条逐条红 + 还原 0 残留**（首轮台账；**修复轮按审查要求未重跑**，锚点仍全部在位）。
> **审查回传修复轮**（正确性 PASS / 测试有效性 REVISE 限定）：A（节气口径 P2）·
> R1（成功值逐值）· R2（表内边界 + 2/29）· R3（中文词表值护栏）· E（P3 清理）
> **全部闭环**，逐条对照见 **§九**。
> **未做**：设备复验（按简报 §一「不碰设备」由主理人执行，步骤见 §七）；
> **不签独立 QA 结论**（本席只报实现 + 自测 + 变异证据）。

---

## 一、已完成范围与 AC 对照

| 项 | 状态 | 落点 |
| --- | --- | --- |
| **TOOL-AC-20**（「2 月 30 日换算农历」→ 表外 / 不存在日期如实报不支持，不猜） | ✅ 成立，**3 类失败各自有用例钉住** | `L1LunarService.lunar`（`lib/agent/l1_kit_service.dart:666`）+ `KitLunarTool`（`lib/agent/tools/kit_tools.dart:481`） |
| **`kit.lunar`**（农历 / 干支 / 生肖 / 节气 / 星座） | ✅ 已注册（注册表 **35 → 37**） | 同上 |
| **`kit.kinship`**（关系链 → 称呼 / 反查 / 关系链文字） | ✅ 已注册 | `L1KinshipService.kinship`（`lib/agent/l1_kit_service.dart:801`）+ `KitKinshipTool`（`lib/agent/tools/kit_tools.dart:568`） |
| **JS 权威金样本（kinship）** | ✅ **3082 条**逐值一致（100%） | `tools/node_golden/cases/kinship_cases.mjs` → `tools/node_golden/fixtures/kinship.json` → `test/l1_golden/kinship_golden_test.dart` |
| **L1 移植纪律**（零中文散落 / 词表一一对应 / 链必须被完整消费 / 算得出 id ≠ 算得出称呼） | ✅ 逐条移植 + 守卫用例 | `lib/core_logic/kit/kinship.dart`（941 行）+ `kinship_data.dart`（158 行） |

### AC-20 的三态落点（**这是本批最硬的验收口径**）

| 输入 | 行为 | 用例 |
| --- | --- | --- |
| `2026-02-30`（**格式合法、日期不存在**） | **failed**：「公历里没有 2026 年 2 月 30 日这一天，换个存在的日期再算。」→ **失败卡无任何成功文案**（`card.fields` 为空） | `kit_lunar_kinship_tools_test.dart`「**日期不存在**（2026-02-30）→ 如实失败，不猜（TOOL-AC-20）」 |
| `1800-01-01` / `2101-01-01`（**表外**） | **failed**：「农历数据表只覆盖 1900-01-31 ~ 2100-12-31，… 超范围了，算不了。」 | 同文件「**表外**（1800 / 2101）→ 如实报不支持，不猜（TOOL-AC-20）」 |
| `2026-2-2` / `二〇二六年` / `2026/02/02` / `abc`（**格式非法**） | **needsInput**（追问一次：「日期要写成 YYYY-MM-DD…」），**不猜** | 同文件「**格式非法** → 追问一次（needsInput），不猜」 |
| 缺省 / `2026-11-22` | ok，缺省取 **设备本地今天**（`ctx.todayIso()`，与 `lib/agent/date_utils.dart` 同源，**不另造时钟**） | 同文件「缺省日期 = 设备本地今天」 |

> ⚠️ **区分「格式非法」与「日期不存在」的口径**：`YYYY-MM-DD` **严格正则**（4 位年 / 2 位月 / 2 位日）
>   不匹配 → 格式非法 → 追问；匹配但**日历上不存在** → 如实失败。这条分界是本席的**实现裁定**
>   （简报只要求「格式非法 → needsInput；表外 / 不存在日期 → 如实失败」），**已在用例里钉死**。

---

## 二、改动文件清单（行号级）

> 全部改动**未提交**（工作区 diff；本席**不 git commit**，提交由主理人执行）。
> **未碰**：`lib/storage/**`、`lib/data_center/**`、`lib/settings/**`、
> `test/data_center/data_center_refresh_test.dart`、`test/settings/export_feedback_test.dart`、
> `android/`、`pubspec.*`、`miniprogram/`、原型、其它 docs。

### 2.1 `cc_helper_app/lib/core_logic/kit/kinship.dart`（**新增 · 941 行** · L1 纯移植）

| 位置 | 内容 | 口径 |
| --- | --- | --- |
| 21-43 | `KinAtom`（性别 / 辈分差 / 长幼 / 是否配偶） | 照搬 `KIN_ATOMS` 12 个原子 |
| 44-74 | `kinAtoms` + `kinSibAtoms` / `kinUpAtoms` / `kinDownAtoms` / `kinSpouseAtoms` | 四个角色集 |
| 75-118 | `kinRoleChains`（**词表真相源**，75 条） | 照搬 `KIN_ROLE_CHAINS`；`K.SELF` 的规范链是**空串** |
| 120-133 | 四个错误码常量（`E_KIN_CHAIN` / `E_KIN_ATOM` / `E_KIN_DEPTH` / `E_KIN_UNSUPPORTED`）+ `kinMaxDepth = 4` | 错误码唯一真相源 |
| 138-186 | `KinDesc`（描述结构：`gen` / `line` / `sub` / `sex` / `ord` / `ups` / `base` / `baseOrd` / `baseSex`） | 与 JS 的 desc 对象同形 |
| 189-246 | `kinAncTermId` / `kinCollateralTermIds` / `kinCousinTermIds` / `kinSiblingTermIds` | 角色 → 词条 id |
| 247-507 | `kinDescribe`（链 → 描述） | 逐分支照搬；**链必须被完整消费**（各分支只认固定段数 → 更长的链**不许只答前缀**） |
| 508-638 | `kinTermIds`（描述 → 词条 id 列表） | **sex = -1（性别未知）→ 男女两档都列** |
| 639-644 | `kinInvOrd`（长幼取反） | 主答案恒取 E 档 → 反向取 Y 档 |
| 645-860 | `kinReverseDesc`（**对方叫我什么**） | 长幼未知 → **返回 2 个**（不漏「哥哥」那一档） |
| 861-940 | `kinResolve`（对外主入口） | 失败 → `{ok:false, err}`；成功 → 11 个键，**与 JS 同形** |
| 941 | `kinChainOfTerm` | 取不到给空串 |

> ⚠️ **零中文字面量**（中文只在 `kinship_data.dart`）→ 有守卫用例
>   （`test/core_logic/kinship_data_test.dart`「L1 层零中文字面量」）。

### 2.2 `cc_helper_app/lib/core_logic/kit/kinship_data.dart`（**新增 · 158 行** · 中文词表）

| 位置 | 内容 |
| --- | --- |
| 19-105 | `kinTerms`：**词条 id → 中文称谓**（75 条，与 `kinRoleChains` **同键集**） |
| 107-126 | `kinAtomNames`：原子 → 中文（拼「关系链」用：爸爸的哥哥 …） |
| 128-142 | `kinChainAliases`：**中文步进词 → 原子 id**（**对话入参的唯一映射处**，12 条，与 12 个原子一一对应） |
| 144-150 | `kinErrText`：错误码 → 中文 |
| 152-157 | `kinNoteAssumption` / `kinNoteScope`：家族假设与口径说明（**写进界面文案，不藏着**） |

### 2.3 `cc_helper_app/lib/agent/l1_kit_service.dart`（**改 · +416 行**）

| 位置 | 内容 | 说明 |
| --- | --- | --- |
| 29-36 | 新增 4 个 import（`kinship` / `kinship_data` / `lunar`） | 依赖方向：`agent → core_logic` |
| 497-540 | 农历的**中文名表**（干支 60 / 生肖 12 / 节气 24 / 月名 13 / 日名 31 / 星座 12） | **仅用于展示**；计算一律走 L1 的表（沿用本文件既有 `_unitNames` 先例） |
| 543-546 | `_isoDatePattern`（`^\d{4}-\d{2}-\d{2}$`） | 严格格式 → 非法即追问 |
| 549-550 | `KitComputeStatus` 枚举（ok / needsInput / failed） | **三态**（现有 `KitOutcome` 只有 ok/failed，够不着「追问」这一态） |
| 552-594 | `KitComputeOutcome<T>`（泛型三态结果） | 成功带结构化数据；追问带 `question` + `field`；失败带 `reason` |
| 596-658 | `LunarResult`（结构化农历结果 + `lunarText` getter） | 供卡片渲染 |
| 666-760 | **`L1LunarService.lunar`** | 缺省取 `todayIso`；格式非法 → needsInput；日期不存在 → failed；表外 → failed |
| 762-799 | `KinshipResult`（结构化亲戚关系结果） | 称呼 / 反向称呼 / 关系链 / 词条 id / `reverseSupported` |
| 801-886 | **`L1KinshipService.kinship`** | ① 中文步进词 → 原子（**映射只此一处**）→ ② 交 L1 → ③ 词表 id → 中文 |

> ⚠️ **为什么这两族不走 `KitService` 端口**：`lib/agent/data_repositories.dart` 的
>   `KitService` 端口**不在本席的可写范围**（简报 §一）→ 这两族是**无状态纯计算**，
>   直接调 `core_logic/kit/` 的 L1 实现（与其它六族**同源、同纪律**：查表、零出网、
>   不另造第二套算法）。**未改** `data_repositories.dart` / `kit_service.dart`。
>   → 若后续要把它们收进端口，需**端口 + 过渡期实现 + 绑定**三处同改，由整合人决定。

### 2.4 `cc_helper_app/lib/agent/tools/kit_tools.dart`（**改 · +244 行**）

| 位置 | 内容 |
| --- | --- |
| 1-23 | 文件头口径改写：「八族全部纳入首期」（原注释称 kinship / lunar「已裁定后移」，与 `decisions.md` 无对应 AD **不符**，按主理人裁定补齐） |
| 26-40 | `KitTools.specs()`：**8 项**（新增 `KitLunarTool()` / `KitKinshipTool()`） |
| 65-93 | `_KitTool.successFieldsCard`（**多字段**成功卡：字段区 + 复制动作复制整段文本） |
| 95-101 | `_KitTool.needsInputCard`（「还差一点信息」卡） |
| 481-566 | **`KitLunarTool`**：`jsonSchema` = `{date?: string}`；卡片字段 = 公历 / 农历 / 干支 / 生肖 / **节气** / **下一个节气** / 星座（修复轮新增「下一个节气」行，节气行改为「今日节气 / 所在节气」口径） |
| 568-678 | **`KitKinshipTool`**：`jsonSchema` = `{chain: string[]（required）, mySex?: "male"\|"female"\|"any"}`；卡片字段 = 我该叫他 / 他该叫我 / 关系链 |

### 2.5 其余改动

| 文件 | 改动 |
| --- | --- |
| `cc_helper_app/lib/agent/tools/tool_registry_impl.dart` | 注册范围注释改写：kit **6 → 8** 项、合计 **35 → 37**；并登记「批 8 补齐（主理人裁定）」的来由 |
| `cc_helper_app/lib/chat/chat_controller.dart` | **仅一行注释**：「批 2 = 35 项已注册工具」→「批 8 补齐后 = 37 项」（口径注释，防过期事实；**无逻辑改动**） |
| `cc_helper_app/test/agent/tool_registry_test.dart` | 35 → 37；新增「**只增不改**：既有 35 个 id 一个不少、一个不多」断言；「kinship / lunar 不注册」改为「在册」 |
| `cc_helper_app/test/agent/agent_loop_test.dart` | LLM 请求面的工具数 35 → 37 + 两个新 id 必须在册 |
| `cc_helper_app/test/agent/kit_tools_test.dart` | 仅文件头口径注释（原称 kinship / lunar 已后移） |
| `cc_helper_app/lib/agent/kit_service.dart` | **仅注释**（修复轮 P3）：「不注册 kit.kinship / kit.lunar（已裁定后移）」→ 「注册表已含 kit 纯计算**八族**；**本文件只保留六族过渡实现**，这两族实现在 `l1_kit_service.dart`」（**无逻辑改动**） |
| `tools/node_golden/export_golden.mjs` | `MODULES` 增加 `kinship`（`file: 'kit.js'`）与 **`kinship-terms`**（`file: '../i18n/kinship-data.js'`，`casesExport: 'kinshipTermsCases'`）——**注册文件**，否则两个模块都无法导出 |
| `tools/node_golden/README.md` | 新增「批 8 补齐」段（覆盖矩阵 / 导出命令 / JS 原型链怪癖的排除说明）；并订正「未覆盖模块」表里 `kit` / `lunar` 两行的过期状态（**原文与磁盘上的 fixture 不符**） |

> ⚠️ **关于简报里的「既有 33 id 不变」**：开工时注册表实为 **35** 项
>   （expiry 11 + ledger 6 + todo 6 + weight 6 + kit 6），其中 kinship / lunar
>   **本来就没注册**（故「33」与现场对不上）。本席按**可核的事实**执行：
>   断言**既有 35 个 id 逐个仍在册**，且**新集合与旧集合的差集恰好 = {kit.lunar,
>   kit.kinship}**（`test/agent/tool_registry_test.dart`「只增不改」一条同时钉死
>   「不少」与「不多」）→ 满足简报意图且不依赖那个对不上的数字。

### 2.6 新增测试

| 文件 | 条数 | 覆盖 |
| --- | --- | --- |
| `cc_helper_app/test/l1_golden/kinship_runner.dart` | — | 金样本路由（`kinshipResolve` / `kinshipChainOfTerm`） |
| `cc_helper_app/test/l1_golden/kinship_golden_test.dart` | **3** | 逐值对照 100% / 路由覆盖 100% / **含失败与边界用例**（四个错误码都要有金样本钉住） |
| `cc_helper_app/test/l1_golden/kinship_terms_runner.dart` | — | 中文词表金样本路由（`term` / `atom`） |
| `cc_helper_app/test/l1_golden/kinship_terms_golden_test.dart` | **3** | **逐值**对照 100% / 路由覆盖 100% / **数量钉住（75 + 12）**（修复轮 R3 新增） |
| `cc_helper_app/test/agent/kit_lunar_kinship_tools_test.dart` | **22**（修复轮 +5） | 两族的 ok / needsInput / failed / 边界 / 可复制 / 多档 / 性别影响 + **成功值逐值（R1）** + **表内边界与 2/29（R2）** + **年末无下一节气（P2）** + **老公老婆别名 / 空段忽略（E）** |
| `cc_helper_app/test/core_logic/kinship_data_test.dart` | **6** | 词表一一对应 / 原子名一致 / 别名表覆盖 12 个原子 / 错误码覆盖 / **L1 零中文字面量** |

---

## 三、工具 schema（进 LLM 请求面）

```jsonc
// kit.lunar
{
  "type": "object",
  "properties": {
    "date": { "type": "string", "description": "公历日期 YYYY-MM-DD（缺省 = 设备本地今天）。" }
  }
}

// kit.kinship
{
  "type": "object",
  "properties": {
    "chain": { "type": "array", "items": { "type": "string" },
               "description": "关系链，从我往外一层层写（如 [\"爸爸\",\"哥哥\"]）；空段会被忽略（[\"f\",\"\"] 按 [\"f\"] 算）。" },
    "mySex": { "type": "string", "enum": ["male", "female", "any"],
               "description": "我的性别（male 男 / female 女 / any 不限，缺省不限）。" }
  },
  "required": ["chain"]
}
```

- `kit.lunar`：**无必填**（缺日期 = 设备本地今天）；`date` 在 `askableFields` 里 → 格式非法走**追问一次**而不是参数校验失败。
- `kit.kinship`：`chain` 必填且在 `askableFields` 里 → 缺链走**追问一次**；`mySex` 缺省 = **不限**（-1）。
- 入参的**中文步进词**（爸爸/妈妈/哥哥/弟弟/姐姐/妹妹/兄弟/姐妹/丈夫/妻子/**老公/老婆**/
  儿子/女儿）与**原子键**（f/m/ob/lb/os/ls/xb/xs/h/w/s/d）**都收**；映射**只一处**
  （`kinship_data.dart` 的 `kinChainAliases`）→ **一个词只对应一个原子**；
  **同一个原子可以有多个词**（`丈夫`/`老公` → `h`，`妻子`/`老婆` → `w`）。
- ⚠️ **空段忽略是有意的归一化**（**不改行为**）：链里的空串 / 纯空白段跳过
  （`["f",""]` 按 `["f"]` 算）→ 与 JS 的串入参口径一致
  （`split(',').map(trim).filter(Boolean)` 也会过滤空段）；空段**不报错**，
  **非空且不认识**的词才如实失败。

---

## 四、金样本（JS 权威 → fixture → Dart 逐值）

### 4.1 生成命令

```bash
node tools/node_golden/export_golden.mjs --module kinship        # 重新导出（**禁止手改 fixture**）
node tools/node_golden/export_golden.mjs --module kinship-terms  # 中文词表（i18n 词表 → 逐值）
cd cc_helper_app && flutter test test/l1_golden                  # Dart 侧逐值对照
```

### 4.2 覆盖矩阵与条数

| 维度 | 覆盖 | 条数 |
| --- | --- | --- |
| 全部原子单步 | 12 原子 × 3 性别（男 1 / 女 0 / 不限 -1） | 36 |
| 长度 2 | **全组合** 12² × 3 性别 | 432 |
| 长度 3 | **全量链** 12³（性别按序轮转 1/0/-1） | 1728 |
| 长度 3 性别轮扫 | 每 12 条链再补齐另两种性别 | 432 |
| 长度 4 | **抽样**（20736 条链里每 173 条取 1）× 3 性别 | 360 |
| 边界 / 失败 | 空链 / 非法原子（5 种）/ 链中混入非法原子 / **超深（5 层）** / **词表外（4 层祖先、4 层母系祖先）** / 入参非数组非串 / 串入参（3 种） | 16 |
| 反查 | `kinshipChainOfTerm`（词表全部 75 个 id + 3 个词表外 id） | 78 |
| **合计** | | **3082** |

- fixture：`tools/node_golden/fixtures/kinship.json`（**949 KB**，由脚本生成；
  **可复现**：重跑导出命令后 `sha256` 逐字节一致
  `5a5b0db7527e2f7c5cf6e3e52b36b108967091b7a5f52aa61a92b6a330157628`）。
- Dart 消费：`test/l1_golden/kinship_runner.dart` + `kinship_golden_test.dart` →
  **3082 / 3082 逐值一致（100%）**，**一次通过**（未改过一个 fixture 值）。
- 构成：`kinshipResolve` **成功 425 条** + `kinshipResolve` **失败 2579 条**
  （`E_KIN_UNSUPPORTED` 2571 / `E_KIN_ATOM` 6 / `E_KIN_DEPTH` 1 / `E_KIN_CHAIN` 1）
  + `kinshipChainOfTerm` **78 条**（词表全部 id + 词表外 id）= 3082。
  → **失败占比高是 JS 语义使然**（「链必须被完整消费」+「词表只到曾祖辈」），
  不是用例没设计好。

### 4.3 ⚠️ 故意排除的输入（**不是漏测，是 JS 的原型链 bug**）

`KIN_ATOMS` 是**普通对象字面量** → `KIN_ATOMS["toString"]` 会命中
`Object.prototype` 上的方法（**真值**）→ JS 会把 `toString` 当成合法原子并算出
「妈妈」。这是 JS 的**原型链 bug**，不是亲属语义；Dart 侧按「必须是 12 个原子之一」
判定 → 报 `E_KIN_ATOM`。**本金样本不收录这类输入**（收录会把 JS 的 bug 固化成契约）。
→ 这是本批**唯一**一处「JS 与 Dart 口径不同」的地方，已在
`tools/node_golden/cases/kinship_cases.mjs` 与 README 里写明。

### 4.4 中文词表金样本（修复轮 R3 · **钉住「中文值漂移」盲区**）

| 项 | 内容 |
| --- | --- |
| 权威源 | **小程序 i18n 词表** `miniprogram/i18n/kinship-data.js`（`TERMS` 75 条 + `ATOMS` 12 条） |
| 用例生成器 | `tools/node_golden/cases/kinship-terms_cases.mjs`（**脚本生成**，禁止手写 fixture） |
| fixture | `tools/node_golden/fixtures/kinship-terms.json`（**87 条** = 75 词条 + 12 原子） |
| Dart 消费 | `test/l1_golden/kinship_terms_runner.dart` + `kinship_terms_golden_test.dart` → **87 / 87 逐值一致** |
| 覆盖的盲区 | 原守卫只查**键集合** → 「把 `K.ANC_MMM` 的中文改错」仍会绿；本份把**值**也钉死 |

> ⚠️ **独立性证明（不靠变异实验）**：fixture 的 87 条**逐条**等于
>   `miniprogram/i18n/kinship-data.js` 的 `TERMS` / `ATOMS`（Node 侧比对
>   **不一致 0 条**）→ fixture **不含任何 Dart 派生值** → Dart 表一旦漂移，
>   Dart 侧逐值断言即红。

### 4.5 JS 语义分歧的处理（简报 §五的停止条件）

**未触发**：本批**没有**出现「无法用金样本钉住的 JS 语义分歧」。
原实现已把两处**有歧义**的地方**显式留空**（而不是猜）：
① 曾祖辈（3 层以上）的**反向**称呼 → `reverseOk = false`（原注释：「两份独立实现对
「外」挂在「曾」前还是后互相矛盾 → 如实留空，不猜」）；
② 4 层祖先 → **词表里没有这一条** → `E_KIN_UNSUPPORTED`（原注释：「算得出 id ≠ 算得出称呼」）。
两处都由金样本逐值钉死（`reverseOk:false` / `err:"E_KIN_UNSUPPORTED"`）。
→ **不需要主理人裁定口径，本席没有自创任何口径。**

---

## 五、测试 / 守卫输出（**实测**）

| 项 | 命令 | 结果 |
| --- | --- | --- |
| **全量测试** | `flutter test` | ✅ **665 测试全绿**（基线 **625** + 本席新增 **40**；首轮 652 → 修复轮 665，**+13**） |
| **静态检查** | `flutter analyze` | ✅ **No issues found!**（0） |
| **令牌守卫** | `dart run tool/check_tokens.dart` | ✅ 71×2 = 142 项逐名逐值一致（exit 0） |
| **裸色守卫** | `dart run tool/scan_bare_colors.dart` | ✅ 0 违规（exit 0） |
| **金样本自检** | `node tools/node_golden/export_golden.mjs --selfcheck` | ✅ 11 个模块全部 ok（含新增 `kinship`） |

> ⚠️ **基线口径**：本席开工时的基线是 **625**（`12a6591` 的 607 + 工作区 D-B7-02/03
>   修复带来的 18 条）。全量跑到 **652**，差额 **+27** = 金样本 3 + 工具级 17 +
>   词表守卫 6 + 注册表 1。
> ⚠️ 期间发现并修了**一处连带断言**：`test/agent/agent_loop_test.dart` 的
>   「工具 schema 投影到 LLM 请求」原写死 **35** → 改成 **37** 并补两个新 id 断言
>   （否则全量红；**已修，非遗留**）。

---

## 六、变异台账（**6 条 · 逐条红 · 还原 0 残留**）

> 执行器：`/tmp/cc_b8_mut_kit/run_mutations.py`（**备份 → 变异 → 跑定向用例 → 还原 →
> sha256 双校验**）。每条变异只在工作区临时改、跑完立即还原；日志留在
> `/tmp/cc_b8_mut_kit/`。**变异目标文件全部是本席自己的文件**。

| # | 变异 | 改哪 | 期望 | 实测 | 红了哪条用例 |
| --- | --- | --- | --- | --- | --- |
| **M1** | lunar **表外日期回落到「猜一个」**（拿表内最后一天顶替） | `l1_kit_service.dart` `_lunarOf` | 红 | **红** | `kit.lunar **表外**（1800 / 2101）→ 如实报不支持，不猜（TOOL-AC-20）` |
| **M2** | lunar **不存在的日期回落到「猜一个」**（滚进下一个月） | `l1_kit_service.dart` `lunar()` | 红 | **红** | `kit.lunar **日期不存在**（2026-02-30）→ 如实失败，不猜（TOOL-AC-20）` |
| **M3** | kinship **词表外返回空白词**（不再报错） | `kinship.dart` `kinResolve` | 红 | **红**（2 条） | `kit.kinship **词表外**（4 层祖先）→ 如实失败，不给空白` + `kinship 金样本：全部用例逐值一致（100%）` |
| **M4** | kinship **超深不报错**（深度守卫失效） | `kinship.dart` `kinResolve` | 红 | **红**（2 条） | `kit.kinship **超 4 层** → 如实失败，不给空白` + `kinship 金样本：全部用例逐值一致（100%）` |
| **M5** | **注册表漏注册**（去掉 `KitLunarTool()` → 36 项） | `kit_tools.dart` `specs()` | 红 | **红**（5 条） | 注册表 4 条（总数 / 族齐备 / 只增不改 / 在册）+ `工具 schema 投影到 LLM 请求` |
| **M6** | kinship **链未完整消费 → 答前缀**（给一个不对应的称呼） | `kinship.dart` `kinDescribe` | 红 | **红** | `kinship 金样本：全部用例逐值一致（100%）` |

**还原校验（0 残留）**：每条变异还原后 `sha256` 与变异前一致（脚本输出
`已还原：sha 一致 = True`）；还原态定向测试**全绿**；最终 `git diff` 只含本席的
预期改动，**无任何变异残留**。

> ⚠️ **修复轮未重跑变异**（按审查回传要求「不要跑变异实验，避免并发」）：
>   本轮**没有**再动这 6 个变异点；已逐条核对**六个变异锚点在当前代码里仍各命中
>   1 次**（M1/M2 在 `l1_kit_service.dart`、M3/M4/M6 在 `kinship.dart`、
>   M5 在 `kit_tools.dart`）→ **首轮台账对当前代码仍然适用**。

---

## 七、影响范围与未做项

### 7.1 影响范围（消费者）

| 受影响面 | 影响 |
| --- | --- |
| 工具注册表 | **35 → 37**（只增 `kit.lunar` / `kit.kinship`；**既有 35 个 id 逐个不变**，有用例钉死） |
| LLM 请求面 | `AgentLoop.toolSchemas` 多 2 项（`agent_loop_test.dart` 已更新断言） |
| `lib/agent/l1_kit_service.dart` | **纯新增**（+416 行）→ 既有六族实现**一行未改** |
| `lib/agent/tools/kit_tools.dart` | 新增 2 个工具类 + 2 个卡片辅助方法；既有六族**一行未改**（仅文件头注释改写） |
| `lib/core_logic/kit/` | **新增 2 个文件**（`kinship.dart` / `kinship_data.dart`），既有 `lunar.dart` / `lunar_data.dart` / `kit.dart` / `dev_tools.dart` **一行未改** |
| 存储 / 数据中心 / 设置 | **零改动**（D-B7-02/03 冻结区未碰） |
| 修复轮 · `kit.lunar` 卡片 | **新增一行**「下一个节气」；「节气」行改为「今日节气 X」/「所在节气 X（已过 N 天）」口径（**旧文案「表外没有节气」已删除**） |
| 修复轮 · `LunarResult` | **新增** `termPrev` / `termPrevDays` 两字段（引擎 `prevTermIndex` / `prevTermDays`）；**既有字段一个未删** |
| 修复轮 · `kinChainAliases` | **新增**「老公」/「老婆」两个别名（→ `h` / `w`）；**其余 12 条未变**；映射仍唯一 |
| 修复轮 · `kit_service.dart` | **仅注释**（无逻辑改动） |
| 修复轮 · node_golden | **新增模块** `kinship-terms`（+1 个 fixture 文件、+1 个用例生成器）；**既有 11 个模块的 fixture 未重生成、未改动** |

### 7.2 未做 / 待主理人决定

| 项 | 状态 | 说明 |
| --- | --- | --- |
| **设备复验（Android 界面走查）** | **NOT-RUN** | 简报 §一明确「不碰设备 / AVD / MCP」→ 由主理人或 QA 执行。建议走查：「今天农历是什么」「2 月 30 日换算农历」「爸爸的哥哥叫什么」「爸爸的爸爸的爸爸的爸爸算什么」四条 |
| **`KitService` 端口是否收编这两族** | **未做** | 端口文件不在本席可写范围（见 §2.3 说明）；若要收编需**端口 + 过渡期实现 + 绑定**三处同改 |
| **Android 构建产物（APK）** | **未构建** | 简报未要求、且不碰设备；本批为纯 Dart 逻辑 + 工具层改动，`flutter analyze` + 全量测试已覆盖编译面 |
| **独立 QA 结论** | **不签** | 本席是实现席；验收结论由 QA / 裁决席出 |
| **`docs/android/history/decisions.md` 等需求/架构文档** | **未改** | 简报禁止改「其它 docs」；`decisions.md` 里「AD-009 定格 kit 纯计算八族」与本批实现一致，**无冲突需消解** |

### 7.3 风险

| 风险 | 等级 | 说明 |
| --- | --- | --- |
| JS 原型链怪癖导致 1 处口径差（`toString` 等 `Object.prototype` 键被 JS 当合法原子） | **低** | 已在 §4.3 写明并**故意排除**；Dart 侧更安全（只认 12 个原子）。**若 QA 要求与 JS 逐位一致（含 bug），需主理人裁定** |
| 中文步进词只收简报列举的 12 个（不含「老公 / 老婆」「伯伯」「姑妈」等别名） | **低** | 简报明确列举 → 本席不扩表（「不得自创口径」）。未知词**如实失败并列出可用词** |
| 「丈夫 / 妻子」是**输入用词**，「老公 / 老婆」是**关系链展示名**（沿用小程序 i18n 的 ATOMS） | **低** | 两张表不同源（`kinChainAliases` vs `kinAtomNames`），已在代码注释里写明；不影响功能 |
| 农历表外边界（1900-01-31 ~ 2100-12-31）与用户直觉的「1901–2100」 | **低** | 用的是**原 JS 表的真实边界**（权威口径），文案已写明范围 |
| 修复轮 · **年初几天**（还没到本年第一个节气「小寒」，如 2026-01-01）引擎表内**没有**上一个节气 | **低** | 引擎按**公历年**逐张存 24 个节气 → 年初表内无前值（**与 JS 权威实现同口径**）。卡片如实写「所在节气 · 跨年（还没到本年第一个节气）」，**不外推、不写「表外」**；**未改引擎**（不改 = 不破坏与 JS 的逐值一致） |
| 修复轮 · 「老公 / 老婆」与「丈夫 / 妻子」并存 | **低** | 一个词只对应一个原子；同一原子允许多词；`kinAtomNames`（展示名）仍按小程序 i18n 的 ATOMS（老公/老婆）；**两表不同源已写明** |

---

## 八、产物路径

| 产物 | 路径 |
| --- | --- |
| L1 亲戚关系移植 | `cc_helper_app/lib/core_logic/kit/kinship.dart`（941 行 · 新增） |
| 亲戚关系中文词表 | `cc_helper_app/lib/core_logic/kit/kinship_data.dart`（158 行 · 新增） |
| 服务层（两族） | `cc_helper_app/lib/agent/l1_kit_service.dart`（+416 行） |
| 工具层（两族） | `cc_helper_app/lib/agent/tools/kit_tools.dart`（+244 行） |
| 注册表 | `cc_helper_app/lib/agent/tools/tool_registry_impl.dart`（+16 / -12） |
| 金样本用例生成器 | `tools/node_golden/cases/kinship_cases.mjs`（新增） |
| 金样本 fixture | `tools/node_golden/fixtures/kinship.json`（新增 · 3082 条 · 949 KB · **脚本生成，禁止手改**） |
| Dart 金样本消费者 | `cc_helper_app/test/l1_golden/kinship_runner.dart` + `kinship_golden_test.dart`（新增） |
| 工具级测试 | `cc_helper_app/test/agent/kit_lunar_kinship_tools_test.dart`（新增 · 17 条） |
| 词表守卫测试 | `cc_helper_app/test/core_logic/kinship_data_test.dart`（新增 · 6 条） |
| 变异执行器（临时） | `/tmp/cc_b8_mut_kit/run_mutations.py` + 日志 |
| **修复轮** · 中文词表用例生成器 | `tools/node_golden/cases/kinship-terms_cases.mjs`（新增） |
| **修复轮** · 中文词表 fixture | `tools/node_golden/fixtures/kinship-terms.json`（新增 · **87 条** · **脚本生成，禁止手改**） |
| **修复轮** · 中文词表 Dart 消费 | `cc_helper_app/test/l1_golden/kinship_terms_runner.dart` + `kinship_terms_golden_test.dart`（新增） |

---

## 九、审查回传修复轮（正确性 PASS / 测试有效性 REVISE 限定 · 逐条闭环）

> 审查席回传：正确性 **PASS 无阻断**（P2×1 + P3×5）；测试有效性 **REVISE（限定）**，
> 补 **R1 / R2** 后可 PASS。本轮按回传逐条修复，**只改 kit 范围 + 本报告**，
> **未碰 data-b8 冻结区**，**未跑变异实验**（按回传要求）。

| # | 回传项 | 要求 | 本轮落点 | 验证 |
| --- | --- | --- | --- | --- |
| **A**（P2 正确性） | lunar **节气口径** | ① `LunarResult` 纳入 `prevTermIndex/prevTermDays`；② 卡片：当日是节气 →「今日节气 X」；非节气日 →「所在节气 X（已过 N 天）」+「下一个节气 Y（N 天后）」附行；③ `nextTerm=-1` → 不得写「表外没有节气」 | `lib/agent/l1_kit_service.dart`：`LunarResult` 新增 `termPrev` / `termPrevDays`（**引擎 `prevTerm*` 原值，不外推**）；`lib/agent/tools/kit_tools.dart`：`term` / `nextTerm` 两行新文案，**「表外没有节气」整句删除** | 工具级用例：2026-11-22 →「今日节气 · 小雪」+「下一个节气 · 大雪（15 天后）」；2025-08-01 →「所在节气 · 大暑（已过 10 天）」；2026-12-25 →「所在节气 · 冬至（已过 3 天）」+「下一个节气…明年」，**全文不含「表外」** |
| **B**（R1 测试有效性·必须） | lunar **成功值逐值断言** | 2026-11-22 → 十月十四 / 丙午年 己亥月 庚子日 / 马 / 小雪 / 天蝎；订正 `kit_lunar_kinship_tools_test.dart:79` 的错注释；闰月用例改精确 | ① 订正注释（十三/乙卯/丙戌 → **十四/己亥/庚子**）；② 新增「**逐值断言**」用例（逐字段 `field(label)` 精确相等）；③ 闰月用例改精确（2025-08-01 → **闰六月初八**） | 新增用例「**逐值断言**（2026-11-22 → 十月十四 / 丙午年 己亥月 庚子日 / 马 / 小雪 / 天蝎）」等 3 条，**全绿**；权威值经 **Node 侧原 JS**（`miniprogram/utils/lunar.js`）逐条复核一致 |
| **C**（R2 必须） | lunar **表内边界与 2/29** | 2024-02-29 → 正月二十；1900-01-31 → 正月初一；2100-12-31 → 腊月初一；1900-01-30 → failed 且原因含范围；逐条断言 `status` + 精确 `lunarText`；失败卡 `card.fields` 为空 | 新增用例「**表内边界 + 2/29**（2024-02-29 / 1900-01-31 / 2100-12-31 / 1900-01-30）」 | 4 条逐条断言（`status` + 精确 `lunarText`）；失败卡 `card.fields` 为空；权威值经 Node 侧原 JS 复核一致 |
| **D**（R3 建议·请做） | **中文词表值护栏** | 由 `miniprogram/i18n/kinship-data.js` **脚本生成** 75 条 `id→中文` + 12 条原子名 fixture；Dart 断言逐值一致；覆盖「`K.ANC_MMM` 改错仍绿」盲区 | 新增用例生成器 `tools/node_golden/cases/kinship-terms_cases.mjs` + 新模块注册（`export_golden.mjs` `MODULES` 加 `kinship-terms`，`file: '../i18n/kinship-data.js'`）+ 脚本生成 `fixtures/kinship-terms.json`（**87 条**）+ Dart 消费 `kinship_terms_runner.dart` / `kinship_terms_golden_test.dart` | **87 / 87 逐值一致**；**独立性证明**：Node 侧比对「fixture 逐条 == JS i18n 词表」→ **不一致 0 条**（fixture 不含 Dart 派生值 → Dart 漂移即红） |
| **E**（P3 清理） | ① `kit_service.dart` 过期注释；② 注册表用例标题「六个模块」→「五个模块」；③ **空段忽略**写明为有意归一化；④（可选）补「老公/老婆」别名 + 1 条用例 | ① `lib/agent/kit_service.dart` 注释改为「注册表已含**八族**；本文件**只保留六族过渡实现**」；② `test/agent/tool_registry_test.dart` 标题改「**五个模块**的工具族齐备」；③ 工具层 `jsonSchema.description` + `kit_tools.dart` / `l1_kit_service.dart` 注释 + 工具描述**三处写明**「空段忽略（有意归一化，不改行为）」；④ `kinship_data.dart` 别名表补「老公」/「老婆」→ `h` / `w`（**映射仍唯一**） | ①~④ 逐项落地；新增用例「**老公 / 老婆**与**丈夫 / 妻子**同口径」+「**空段忽略**（`["爸爸","","  "]` 按 `["爸爸"]` 算）」→ **2 条新用例全绿**；别名守卫断言由「别名条数 = 原子数」放宽为「**覆盖 12 个原子 + 词不重复**」 |

### 9.1 修复轮改动清单

| 文件 | 改动 |
| --- | --- |
| `cc_helper_app/lib/agent/l1_kit_service.dart` | `LunarResult` +`termPrev` / `termPrevDays`（引擎 `prevTerm*` 原值）；`_lunarOf` 填充这两个字段 |
| `cc_helper_app/lib/agent/tools/kit_tools.dart` | lunar 卡片：**「节气」行改口径 + 新增「下一个节气」行**；`kit.lunar` 描述补节气口径；`kit.kinship` 描述补「老公 / 老婆」+「空段会被忽略」；`chain` 的 schema description 补「空段会被忽略」；空段归一化注释 |
| `cc_helper_app/lib/core_logic/kit/kinship_data.dart` | `kinChainAliases` +「老公」/「老婆」（→ `h` / `w`）；注释写明「一个词只对应一个原子 / 同一原子可多个词」 |
| `cc_helper_app/lib/agent/kit_service.dart` | **仅注释**（八族已注册 / 本文件只保留六族过渡实现） |
| `cc_helper_app/test/agent/kit_lunar_kinship_tools_test.dart` | **+5 条**（R1 逐值 / R2 表内边界 / P2 年末 / 老公老婆 / 空段忽略）；订正错注释；新增 `fieldValue(label)` 辅助 |
| `cc_helper_app/test/agent/tool_registry_test.dart` | 标题「六个模块」→「**五个模块**」 |
| `cc_helper_app/test/core_logic/kinship_data_test.dart` | 别名守卫断言放宽（覆盖 12 个原子 + 词不重复） |
| `cc_helper_app/test/l1_golden/kinship_terms_runner.dart` + `kinship_terms_golden_test.dart` | **新增**（R3：87 条逐值 + 数量钉住） |
| `tools/node_golden/cases/kinship-terms_cases.mjs` | **新增**（R3 用例生成器） |
| `tools/node_golden/export_golden.mjs` | `MODULES` +`kinship-terms`（注册文件） |
| `tools/node_golden/fixtures/kinship-terms.json` | **新增**（87 条 · **脚本生成**） |
| `tools/node_golden/README.md` | 补 `kinship-terms` 模块说明 + 导出命令 + 「权威源不在 utils/ 下」的路径说明 |

### 9.2 修复轮验证

| 项 | 命令 | 结果 |
| --- | --- | --- |
| **定向**（工具 22 + kinship 金样本 3 + 词表金样本 3 + 词表守卫 6 + 注册表 8） | `flutter test test/agent/kit_lunar_kinship_tools_test.dart test/l1_golden/kinship_golden_test.dart test/l1_golden/kinship_terms_golden_test.dart test/core_logic/kinship_data_test.dart test/agent/tool_registry_test.dart` | ✅ **43 条全绿** |
| **全量** | `flutter test` | ✅ **665 条全绿**（首轮 652 → **+13**） |
| **静态检查** | `flutter analyze` | ✅ **No issues found!**（0） |
| **令牌守卫** | `dart run tool/check_tokens.dart` | ✅ 71×2 = 142 项逐名逐值一致（exit 0） |
| **裸色守卫** | `dart run tool/scan_bare_colors.dart` | ✅ 0 违规（exit 0） |
| **金样本自检** | `node tools/node_golden/export_golden.mjs --selfcheck` | ✅ 12 个模块全部 ok（含新增 `kinship-terms`） |
| **变异实验** | — | ⛔ **按回传要求未跑**（首轮 6 条台账的**锚点全部在位**，对当前代码仍适用） |

> ⚠️ **一次并发噪声的说明（如实登记）**：修复轮首跑全量时出现 **1 条红**
>   —— `test/data_center/data_center_refresh_test.dart` 的 R12（**data-b8 席的
>   冻结区**）。取证：该文件在**我这次全量跑的过程中**被并发席改过
>   （`data_center_controller.dart` mtime 05:01:15 = 我跑完那一刻）；
>   **单独重跑该文件 16 条全绿**；**重跑全量 665 条全绿**。
>   → **不是本席改动引起**，本席**一行未碰**该冻结区。

---

## 十、交接与回传

- **未 git commit**（简报 §一）；提交由主理人执行。
- **工作区与其它席并存**：`lib/storage/**`、`lib/data_center/**`、`lib/settings/**`、
  `test/data_center/data_center_refresh_test.dart`、`test/settings/export_feedback_test.dart`
  的改动**全部来自 D-B7-02/03 席**，本席**一行未碰**。
- 本席**没有**改动 `docs/android/history/decisions.md`（该文件在开工期间被其它实例改动，
  本席**未读改**、不主张、不回滚）。
- 本席**不签独立 QA 结论**；§五 / §六 均为**本席自测证据**。
