# T-ledger-001 · 模拟器冒烟记录（wechatide CLI · 真实点击 + 截图）

- 工具：`wechatide` skill-cli v0.3.11（`/usr/local/bin/wechatide`）· client=`ZCode` · skill 版本关系 `equal` · `loginExpired:false`
- 工程：`/Users/LXH/claude/CC Helper/miniprogram`（已导入列表，AppID `wxf4ae013f03f2847c`）
- 窗口：`open_project_window` → `winId: s1`（`type: newopen`）→ 首屏 `pages/overview/index`（标题「今日总览」）
- 运行态读取：`automation_evaluate --fn-source`（只读 `getCurrentPages()` 的 `data`）；操作：`automation_element_action`（tap / input / trigger）；页面跳转：`automation_navigate --action navigateTo`；截图：`simulator_screenshot`
- ⚠️ **本记录只写实际跑过的步骤**；未跑的一律列在 §4「未验证项」。

---

## 1. 首页（`pages/ledger/index`）—— 新布局与摘要口径

| # | 步骤 | 观察（运行态 `data` / 截图） | 判定 |
|---|---|---|---|
| 1 | `navigateTo /pages/ledger/index`（空库） | 截图 `smoke-01-home-empty.png`：**整宽主按钮「记一笔」** → 两个等宽次级「说一句」「拍一张」→ 「配置 AI 密钥后可用语音和识图」+ 可点「去设置 ›」→ **「本月明细 · 0 笔」+「查看往月 ›」在列表之前** → 空态「还没有账目」；**无摘要卡**（全库空 → 不显示月摘要，F-01-AC-02） | ✅ |
| 2 | tap `.quick-primary`（记一笔） | 进 `pages/ledger/add` | ✅ |
| 3 | 新增一笔后回首页（38.50 / 餐饮 / 今天 / 备注「午饭」） | 截图 `smoke-08-home-one-entry.png`：摘要卡头「**2026 年 11 月** · 1 笔」+ 右上「**查看统计 ›**」；主值「本月支出 **¥38.50**」；次值两格「收入 ¥0.00」「结余 -¥38.50」；辅助行「**结余 = 收入 − 支出，不代表账户余额**」；列表头「本月明细 · 1 笔」+「查看往月 ›」**在列表之前**；条目「今天 / 支出 ¥38.50 / 1 笔 / 餐饮 / 午饭 / ¥38.50」 | ✅ |
| 4 | 摘要卡**整卡不绑跳转** | 静态核对（`index.wxml:38` 的 `.card sum-card` 无 `bindtap`，只有 `.card-more` 有）＋ 单测 `首页 · 摘要卡不绑跳转` | ✅ |

## 2. 记一笔（`pages/ledger/add`）—— 缺项原因与备注弹窗（D-206）

| # | 步骤 | 观察 | 判定 |
|---|---|---|---|
| 5 | 进录入页（空表单） | 截图 `smoke-02-add-empty.png`：阅读顺序 收支分段 → 金额 → 分类(**必填**) → 日期 → 备注(**选填**，入口行显示「加备注」) → 识别次级；吸底区「**请输入金额**」+「**保存账目**」（禁用态） | ✅ F-02-AC-16 |
| 6 | 输入金额 38.50 | `data.saveReason` = 「**请选择分类**」，`data.form.err` = 同，`canSave=false` | ✅ 先金额后分类 |
| 7 | 选分类（`.cat-pick` → 首个 `.cat-opt`「餐饮」） | `data.saveReason` = 「**确认金额、分类和日期后保存**」，`canSave=true`，`form.err=""` | ✅ |
| 8 | tap `.note-row` | 截图 `smoke-03-note-dialog.png`：**居中纸白弹窗**（`mp-ledger-note-dialog` 形态）—— 标题「添加备注」+「选填，最多 50 字」+ textarea（占位「最多 50 字」）+ 计数「**0/50**」+ 「取消」「确定」+ 遮罩变暗；**页面上没有内联备注输入框** | ✅ D-206 |
| 9 | 输入「测试备注A」 | 计数变「**5/50**」；`data.form.note` 仍为 `""`（**临时值不进表单**） | ✅ |
| 10 | tap 「取消」 | `noteDialogOpen=false`、`noteDraft=""`、**`form.note=""`**（未写表单） | ✅ F-02-AC-22 |
| 11 | 重新打开弹窗 | `noteDraft=""`（**不残留上一次的 B/A**） | ✅ F-02-AC-22 |
| 12 | 输入「备注B」→ tap 「确定」 | `form.note="备注B"`、`noteSummary="备注B"`、**主库 `ledgerEntries.length=0`**（确定只写表单、**不落库**） | ✅ F-02-AC-23 |
| 13 | 重新打开 → 清空（trigger input `{"value":""}`）→ tap 「确定」 | `form.note=""`、`noteSummary=""`、主库仍 0 条（**确定空文本 = 清备注**） | ✅ F-02-AC-23 |
| 14 | 重新打开 → 输入 60 字 | 截图 `smoke-05-note-truncate.png`：textarea 只剩 **50** 字、计数「**50/50**」；`form.note` 仍 `""` | ✅ F-02-AC-14 |
| 15 | 同上并立即截图 | 截图 `smoke-06-note-toast.png`：**居中浮出提示「备注最多 50 字」** | ✅ 截断**并提示** |
| 16 | 弹窗开着时 tap 遮罩（`.note-mask`） | `noteDialogOpen=false`、`noteDraft=""`、**`form.note=""`**（50 字草稿**未写表单**） | ✅ 遮罩语义 = 取消 |
| 17 | 补备注「午饭」→ tap `.save-btn` | 回 `pages/ledger/index`，列表出现该条（见步骤 3） | ✅ |

## 3. 统计（`pages/ledger/stats`）

| # | 步骤 | 观察 | 判定 |
|---|---|---|---|
| 18 | tap 摘要卡「查看统计 ›」 | 进 `pages/ledger/stats`；截图 `smoke-09-stats-before-fix.png` | ⚠️ 见 §3 缺陷① |
| 19 | 观察月导航 | `‹`/`›` **都是禁用态**（`.off` 描边）：当前月既是最早有账月、也不能翻到未来月 → 与 D-201 边界一致 | ✅ |
| 20 | 观察收支分段 | 「支出 / 收入」两段**可见**（有账时） | ✅ |

### 3 冒烟抓到的两个真缺陷（本轮已修，未复验）

| 缺陷 | 现象（`smoke-09-stats-before-fix.png`） | 根因 | 修法 |
|---|---|---|---|
| ① **分类占比卡不渲染** | 有账时只有摘要卡 + 趋势卡，**「分类占比」卡（环形图 + 排行榜）整块消失** | `stats.wxml` 把摘要卡 `wx:if`、月空态 `wx:elif`、占比区 `wx:else` 放在**同一条 if/elif/else 链**上 → 摘要存在时 `wx:else` 整段被跳过 | 摘要卡与占比区**拆成两段独立判断**（`wx:if="{{summary}}"` … `wx:if="{{monthEmpty}}"` … `wx:else`），占比区不再挂在摘要的 else 分支上 |
| ② **趋势标题占位符未替换** | 页面上出现字面量「近 6 个月**{type}**趋势」 | `L.stats.trendTitle` 带 `{type}` 占位符却**直接渲染**在 WXML | 页面层先 `i18n.fmt` → 新增 `trendTitleText`（`stats.js`）渲染 |

> 两个缺陷都在**模拟器真实画面**里被看见（不是静态推断）。修复后单测 22/22、minicheck 绿；**模拟器复验因环境阻塞未做**（见 §4）。

## 4. 未验证项（**环境阻塞，如实登记**）

| 项 | 阻塞原因 | 现状 |
|---|---|---|
| 统计页修复后的**画面复验**（占比卡 + 趋势标题 + 环心金额长文本 `VIS-WALK-⑤R`） | 开发者工具**项目会话要求重新登录**：`simulator_refresh` / `simulator_screenshot` / `automation_*` 全部返回 `需要重新登录`（`code: APPID_ERROR`）；`check_wechatide_status` 显示 skill 侧 `loginExpired:false`（是**开发者工具账号**侧过期） | 已执行 `wechatide login` → 登录窗口已弹出，`taskId=login_d9ed9a8f-0940-4a15-8b7a-bfcd36c611c3` 持续 `pending`（**需用户在开发者工具扫码**） |
| **D-201 边界三情形**（最早月 / 相邻月不可达 / 「查看有账月份」显式恢复）手点 | 同上 | 逻辑已由单测覆盖（`统计 · D-201 情形①②③` 三条），**模拟器手点未做** |
| `capture` 缺密钥「去设置」往返保活（F-02-AC-21 / F-06-AC-11） | 同上 | 代码核对通过（`capture.js:onGoSetting` → `?focus=common`；`onShow` 只重读密钥、不动表单、不自动录音/选图），**未手点** |
| console 零 error 核对 | 同上 | 未取（`get_simulator_console` 走同一失效会话） |
| 375×812 窄屏下的横溢核对 | 模拟器机型固定 375×810，本轮未换机型 | 静态侧：新增可点元素全部 ≥44px（px 单位），第四闸 UX-A-01/A-05/A-06 通过 |

> ⚠️ **未做不等于通过**：以上四项按「未验证」登记，交 QA 批次复核；本回执**不冒领**这几项。
