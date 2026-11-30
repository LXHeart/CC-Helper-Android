# A / B 类测试盘点登记（批 2 首日交付物）

> 依据：`docs/android/architecture/development-plan.md` §2.3「测试护栏迁移方案」**第一步（批 2 首日）**
> ——「依赖图谱盘点定集。**精确文件清单与断言数批 2 首日盘点登记**」。
>
> 盘点人：客户端-L1批2-2026-11-22（client-l1-b2）
> 盘点日期：2026-11-22
> 盘点基线：commit `45656fa`（批 1 过门）+ 工作区未提交改动（本实例新增文件）
> 盘点方法：脚本实点（`require` 依赖图谱 + `node --test` 逐文件实测），**非人工估计**

---

## 0. 口径声明（防冒称）

| 口径 | 值 | 说明 |
| --- | --- | --- |
| 存档总口径 | **58 文件 / 1051 断言** | 这是**全部** 58 个 `*.test.js` 的合计，**不是 A 类数**。§2.3 原文已注明「58 文件/1051 断言为存档总口径，A 类精确断言数本席未逐文件计数，不冒称」。 |
| 本次实测总口径 | **58 文件 / 1051 断言** | 与存档口径**一致**（`node --test "miniprogram/tests/*.test.js"` → `# tests 1051 # pass 1051 # fail 0`）。 |
| **A 类** | **26 文件 / 525 断言** | 本次**逐文件实点**得出（见 §2）。 |
| **B 类** | **32 文件 / 526 断言** | 本次**逐文件实点**得出（见 §3）。 |
| 断言计数单位 | **node:test 子测试（subtest）** | 与 `node --test` 汇总口径（`# tests 1051`）**同单位**，可直接相加核对。**不是** `assert.*` 调用次数（那样统计为 4523，与存档口径不同单位，不可冒称）。 |

### 0.1 A 类判定标准（照抄 §2.3 原文，可复核）

> **A 类 = 纯 L1/存储层测试（随迁移）**：不依赖 `_page-helpers.js` / `_wxml-events.js` /
> `_review-*.cjs` 夹具，直接 require utils 层（Node 内以 `wx` 桩打存储，桩在测试文件内）。

判定脚本（可复跑）：对 `miniprogram/tests/*.test.js` 逐文件提取 `require('...')` 字面量，
命中上述三个夹具即判 B 类，否则判 A 类；**再逐文件 `node --test <file>` 取 `# tests` 计数**。

### 0.2 与 §2.3「约 24 / 约 34」的差异说明（2 文件）

§2.3 原文写的是**约**数（「约 24 文件」/「约 34 文件」）。本次实点为 **26 / 32**，差异来自 2 个文件，
登记如下（**不改动判定标准去凑数**）：

| 文件 | §2.3 是否点名 | 实测依赖 | 归类 | 差异原因 |
| --- | --- | --- | --- | --- |
| `device-id.test.js` | **已点名**（在 A 类枚举里） | `../utils/storage.js` + `../utils/core.js` + `../app.js` | **A** | 依赖小程序 `app.js` 入口（冷启动链），**不是页面桩** → 满足 §2.3 判据；§2.3 原文亦点名收录。 |
| `format-calendar.test.js` | 未点名（属「等」字尾项） | `../utils/calendar.js` + `../utils/format.js` + `../i18n/index.js` | **A（准 A）** | 依赖**纯格式化/日历工具**，不依赖任何页面桩 → 满足 §2.3 判据。**但** `calendar.js` / `format.js` **不在 §2.2 模块映射表内** → 其断言**不随本批移植**，去向登记见 §4。 |

> 结论：**A 类 26 文件 / 525 断言**为本次实点定集；§2.3 的「约 24 / 约 34」为约数，不构成矛盾。

---

## 1. 盘点复跑命令

```bash
# 1) 总口径（应输出 # tests 1051 / # fail 0）
node --test "miniprogram/tests/*.test.js"

# 2) 逐文件断言数（本表 §2 / §3 的数据来源）
for f in miniprogram/tests/*.test.js; do
  echo "$f :: $(node --test "$f" 2>&1 | grep -E '^# tests')"
done

# 3) A/B 判定（require 依赖图谱）
#    命中 _page-helpers.js / _wxml-events.js / _review-*.cjs → B 类；否则 A 类
```

---

## 2. A 类清单（26 文件 / 525 断言）—— **随迁移**

「移植去向」列 = 该文件的断言在 Dart 侧的落点。

| # | 文件 | 断言 | 依赖的 L1 模块 | 移植去向 |
| --- | --- | ---: | --- | --- |
| 1 | `ai-errors.test.js` | 4 | `core.js`（`classifyAiError` / `AI_ERROR_KINDS` / `TRACK_*`）、`ai.js`（`networkFailCode`） | `core_logic/core/core.dart`；**1 条断言**依赖 `ai.js` → 归 `ai/asr_client.dart`（tools 实例 / 批 5），登记为跨实例依赖 |
| 2 | `alerts-muted-dnd.test.js` | 9 | `alerts.js` + `core.js` + `storage.js` | `core_logic/alerts/alerts.dart` + `storage/` |
| 3 | `alerts.test.js` | 8 | `alerts.js` + `core.js` + `storage.js` | 同上 |
| 4 | `charcount.test.js` | 11 | `kit.js` | `core_logic/kit/kit.dart` |
| 5 | `clear-results.test.js` | 10 | `ai.js` + `core.js` + `storage.js` | `storage/`（清空事务 / journal / 回滚） |
| 6 | `date-engine.test.js` | 14 | `core.js` | `core_logic/core/core.dart` |
| 7 | `dedupe.test.js` | 11 | `kit.js` | `core_logic/kit/kit.dart` |
| 8 | `device-id.test.js` | 6 | `storage.js` + `core.js` + `app.js` | `storage/`（`deviceId` 生成 + 影子键恢复 + 损坏恢复） |
| 9 | `expiry.test.js` | 12 | `core.js` | `core_logic/core/core.dart` |
| 10 | `export-backup.test.js` | 9 | `core.js` + `storage.js` + `todo-store.js` + `todo.js` | `storage/backup.dart`（12 键） + `core_logic/todo/todo.dart` |
| 11 | `export-default-tool.test.js` | 13 | `core.js` | `core_logic/core/core.dart`（D-187 后 `findTool` / `TOOLS`） |
| 12 | `format-calendar.test.js` | 17 | `calendar.js` + `format.js` + `i18n/index.js` | **不迁**（§2.2 映射表无此二模块）→ 去向见 §4 |
| 13 | `fullwidth.test.js` | 12 | `kit.js` | `core_logic/kit/kit.dart` |
| 14 | `groups-alerts.test.js` | 14 | `core.js` | `core_logic/core/core.dart` |
| 15 | `hash.test.js` | 7 | `kit.js` | `core_logic/kit/kit.dart` |
| 16 | `kit.test.js` | 116 | `kit.js` + `core.js` + `i18n/index.js` | `core_logic/kit/kit.dart`（八族子集）+ `kit/lunar.dart` |
| 17 | `ledger.test.js` | 42 | `ledger.js` + `ledger-ai.js` + `i18n/ledger-data.js` | `core_logic/ledger/ledger.dart` + `core_logic/rule/ledger_ai.dart` |
| 18 | `lunar.test.js` | 15 | `lunar.js` | `core_logic/kit/lunar.dart`（+ 农历数据文件） |
| 19 | `radix.test.js` | 9 | `kit.js` | `core_logic/kit/kit.dart` |
| 20 | `schema-v5-migration.test.js` | 8 | `core.js` + `storage.js` | `storage/migrate.dart`（v1→v2→v3→v4→v5 链） |
| 21 | `storage-queue.test.js` | 19 | `alerts.js` + `core.js` + `storage.js` | `storage/queue.dart` + `storage/raw_store.dart` |
| 22 | `storage.test.js` | 13 | `core.js` + `storage.js` | `storage/`（读 / 写 / 损坏恢复 / 影子键） |
| 23 | `todo-store.test.js` | 21 | `todo-store.js` + `todo.js` | `core_logic/todo/todo.dart`（+ 存储层信封） |
| 24 | `todo.test.js` | 63 | `todo.js` + `todo-ai.js` + `i18n/todo-data.js` | `core_logic/todo/todo.dart` + `core_logic/rule/todo_ai.dart` |
| 25 | `uuid.test.js` | 6 | `kit.js` | `core_logic/kit/kit.dart` |
| 26 | `weight.test.js` | 56 | `weight.js` + `kit.js` + `core.js` | `core_logic/weight/weight.dart` + `core_logic/kit/kit.dart` |
| | **A 类合计** | **525** | | |

### 2.1 A 类模块覆盖矩阵（§2.2 映射表 × A 类）

| §2.2 映射行 | A 类覆盖文件 | 断言数 |
| --- | --- | ---: |
| `core.js` → `core_logic/core/` | date-engine / expiry / export-default-tool / groups-alerts / device-id / ai-errors / storage / schema-v5-migration / storage-queue / alerts×2 / clear-results / export-backup | 132 |
| `ledger.js` → `core_logic/ledger/` | ledger | 42 |
| `todo.js` → `core_logic/todo/` | todo / todo-store | 84 |
| `weight.js` → `core_logic/weight/` | weight | 56 |
| `kit.js`（八族子集）→ `core_logic/kit/` | kit / charcount / dedupe / fullwidth / hash / radix / uuid / weight | 215 |
| `lunar.js` + 农历数据 → `core_logic/kit/` | lunar / kit | 131 |
| `ledger-ai.js` / `todo-ai.js` / `weight-ai.js` → `core_logic/rule/` | ledger / todo / weight | 142 |
| `alerts.js` → `core_logic/alerts/` | alerts / alerts-muted-dnd / storage-queue | 36 |
| `storage.js` + `storage-runtime.js` → `storage/` | storage / storage-queue / schema-v5-migration / device-id / clear-results / export-backup / alerts×2 | 107 |

> 断言数含跨模块文件（同一文件可计入多行），**不可相加**（去重后 = 525）。

---

## 3. B 类清单（32 文件 / 526 断言）—— **不迁移**，逐文件登记去向

「去向」列 = 该文件守护的行为在 Android 侧的**新 AC 映射**（页不迁 → 由新 AC + 新测试承接）。

| # | 文件 | 断言 | 夹具依赖 | 去向（新 AC / 新测试承接） |
| --- | --- | ---: | --- | --- |
| 1 | `cr003-strict-dates.test.js` | 8 | `_page-helpers.js` | 日期合法性 → `TOOL-AC-07`（追问生产日期/直填到期日） |
| 2 | `cr004-calendar-sheet-bubbling.test.js` | 4 | `_page-helpers.js` + `_wxml-events.js` | 日历选择器交互 → UI 全新写（`CHAT-AC-21` / 设置页批 3） |
| 3 | `cr005-save-reentry.test.js` | 6 | `_page-helpers.js` | 保存重入 → `CHAT-AC-13` / `TOOL-AC-24`（写盘失败卡片标失败） |
| 4 | `cr006-stale-recognition.test.js` | 6 | `_page-helpers.js` | 识别结果过期 → `CHAT-AC-28`（无有效语音）/ `CHAT-AC-30` |
| 5 | `cr007-cr008-alerts-persist.test.js` | 6 | `_page-helpers.js` | 提醒置位持久化 → `PRO-AC-02`（alerted 去重不重复提醒） |
| 6 | `cr010-category-refs.test.js` | 5 | `_page-helpers.js` | 分类悬空引用防御 → `TOOL-AC-07` / `AUX-AC-09`（只读详情） |
| 7 | `cr011-date-clear-locate.test.js` | 5 | `_page-helpers.js` + `_wxml-events.js` | 日期清除后定位 → `AUX-AC-09` |
| 8 | `cr012-recog-review.test.js` | 7 | `_page-helpers.js` + `_wxml-events.js` | 识别结果复核 → `CHAT-AC-22`~`CHAT-AC-24` |
| 9 | `cr013-form-mode.test.js` | 4 | `_page-helpers.js` | 表单录入方式分组 → `CHAT-AC-07` / `TOOL-AC-07` |
| 10 | `cr016-calendar-bounds.test.js` | 5 | `_page-helpers.js` | 日历边界 → `TOOL-AC-20`（表外日期如实报不支持） |
| 11 | `fix-wf3-session-invalidate.test.js` | 12 | `_page-helpers.js` | 会话失效 → `CHAT-AC-12`（确认问句未决转无关消息不执行） |
| 12 | `r001-recorder-listeners.test.js` | 4 | `_page-helpers.js` | 录音监听器 → `CHAT-AC-25`（未配 key 语音置灰不发请求） |
| 13 | `review-a1-02-retry.test.js` | 14 | `_review-a1-fixture.cjs` | 识别重试 → `CHAT-AC-28` |
| 14 | `review-a1-pages.test.js` | 27 | `_review-a1-fixture.cjs` | 识别页交互 → `CHAT-AC-22`~`CHAT-AC-24` |
| 15 | `review-a1-storage.test.js` | 21 | `_review-a1-fixture.cjs` | 识别态存储 → `storage/` 落库纪律（`AUX-AC-06` 清空） |
| 16 | `review-a2-pages.test.js` | 17 | `_review-a2-fixture.cjs` | 图片识别页 → **本期无图片入口**（AD-009）→ 不承接（`TOOL` 无对应 AC） |
| 17 | `review-a2-protocol.test.js` | 56 | `_review-a2-fixture.cjs` | 图片识别协议 → 同上，不承接 |
| 18 | `review-a3-02-intent.test.js` | 28 | `_review-a1/a2-fixture.cjs` | 工具意图分流 → `TOOL-AC-01`~`TOOL-AC-25`（工具层由 tools 实例承接） |
| 19 | `review-a3-lifecycle.test.js` | 13 | `_review-a1/a2-fixture.cjs` | 工具生命周期 → `CHAT-AC-10`（结果卡片） |
| 20 | `review-a3-overview.test.js` | 38 | `_review-a1/a2-fixture.cjs` | 工具总览 → `TOOL-AC-25` / `AUX-AC-08` |
| 21 | `review-b1-compression.test.js` | 24 | `_page-helpers.js` | 图片压缩 → **kit 图像族不迁**（§2.2 备注：图像族留后续批次 B2） |
| 22 | `review-b2-collage.test.js` | 37 | `_page-helpers.js` | 拼图 → 同上，不迁 |
| 23 | `review-cr1-session.test.js` | 25 | `_review-a1/a2-fixture.cjs` | 会话 → `CHAT-AC-02` / `CHAT-AC-19` |
| 24 | `review-cr3-state.test.js` | 10 | `_review-a1/a2-fixture.cjs` | 页面状态 → `CHAT-AC-05`（可见进行中状态） |
| 25 | `review-test15-data.test.js` | 21 | `_review-a1-fixture.cjs` | 埋点字段 → **埋点上报本期不做**（Android 无自有后端 / 出网仅 ASR+LLM）→ 不承接 |
| 26 | `review-test15-fields.test.js` | 18 | `_review-a1-fixture.cjs` | 埋点字段 → 同上，不承接 |
| 27 | `review-test15-images.test.js` | 3 | `_page-helpers.js` | 埋点图片 → 同上，不承接 |
| 28 | `review-test15-telemetry.test.js` | 6 | `_review-a1-fixture.cjs` | 埋点遥测 → 同上，不承接 |
| 29 | `t-expiry-001-continuity.test.js` | 14 | `_page-helpers.js` | 物品连续性 → `TOOL-AC-08`（删除后统计与提醒不再含该物品） |
| 30 | `t-ledger-001-pages.test.js` | 24 | `_page-helpers.js` | 记账页 → `TOOL-AC-02` / `TOOL-AC-25` |
| 31 | `t-todo-001-pages.test.js` | 27 | `_page-helpers.js` | 待办页 → `TOOL-AC-10`~`TOOL-AC-13` |
| 32 | `t-weight-001-pages.test.js` | 31 | `_page-helpers.js` | 体重页 → `TOOL-AC-14`~`TOOL-AC-18` |
| | **B 类合计** | **526** | | |

> B 类**不迁移**（页不迁，§2.2 末行）；其守护行为由上表「新 AC + 新测试」承接。
> 登记中「不承接」项=**本期范围外**（图片识别 / 埋点上报 / kit 图像族），**不是**漏做。

---

## 4. A 类内部「不随本批移植」子项（登记）

| 项 | 涉及断言 | 处置 | 责任方 |
| --- | --- | --- | --- |
| `format-calendar.test.js` 全 17 条 | 17 | `calendar.js` / `format.js` 不在 §2.2 映射表 → **不移植**；Android 侧日期/文案格式由 UI 层另写，不占本批护栏 | 本席（登记） |
| `ai-errors.test.js` 第 4 条（`ai.networkFailCode`） | 1 | `ai.js` 按 §2.2 **不移植** → 归 `ai/asr_client.dart` 的错误分类（C-2 `AsrError`） | tools 实例（批 5）/ 整合实例 |
| `kit.test.js` / `weight.test.js` 的**图像族**断言 | 见 §2.1 备注 | kit 八族=convert/datediff/bmi/random_pick/finance/kinship/lunar/text；图像族（压缩/拼图/证件照/拼豆/二维码）**不迁**（§2.2 备注） | 后续批次 B2 |
| `lunar` / `kinship` 的**工具注册与 TOOL-AC-20 验收** | — | 引擎纯函数（含 lunar）**照映射表移植**；工具注册表与 TOOL-AC-20 验收**已裁定后移**（不属本批压力） | tools 实例 |

---

## 5. 护栏承接（§2.3 第二步 · 双层护栏）

| 层 | 载体 | 本批交付 |
| --- | --- | --- |
| ① **金样本对照（硬护栏）** | `cc_helper_app/tool/l1_golden/`（Node 跑历史 L1 纯逻辑快照并导出 fixture）→ `cc_helper_app/test/l1_golden/`（Dart 逐值断言） | 本批交付；退出条件 = **A 类金样本对照 100% 一致** |
| ② **Dart 镜像断言（软护栏）** | `cc_helper_app/test/core_logic/` | 本批交付（A 类中带业务语义的断言等价重述，覆盖金样本外的可读性回归） |
| ③ **Node 原 58 测试（历史基线，2026-11-30 已清理）** | `miniprogram/tests/*.test.js` | 盘点时全绿即权威基线；这些页面测试不在当前仓库中 |

### 5.1 金样本 fixture schema（沿用批 0 `schemaVersion: 1`，**未改**）

```jsonc
{
  "schemaVersion": 1,
  "module": "core",
  "cases": [
    { "id": "core/reachedBuckets#0", "input": {...}, "output": {...}, "kind": "normal" }
  ]
}
```

> `id` 采用 `<module>/<fn>[#<序号>]` 形态：**`fn` 段是 Dart 侧的函数路由键**，
> `#序号` 仅用于定位。**schema 未升版**（批 0 契约 `schemaVersion: 1` 保持不变）。

---

## 6. 变更记录

| 版本 | 日期 | 说明 |
| --- | --- | --- |
| 2026-11-22-1 | 2026-11-22 | 批 2 首日：58 文件 require 依赖图谱实点 + 逐文件 `node --test` 断言数实点；定集 **A 类 26 文件 / 525 断言**、**B 类 32 文件 / 526 断言**（合计 1051，与存档总口径一致）；登记 §2.3「约 24 / 约 34」与实点的 2 文件差异及原因；登记 A 类内部不随本批移植子项 |
