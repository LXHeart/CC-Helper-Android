# T-weight-001 · 模拟器手点记录（跑得顺 · 微信开发者工具）

- 工具：`wechatide -c ZCode`（CLI，skill **v0.3.11**，内置路径 `/Applications/wechatwebdevtools.app/.../wechatide-skill`）
- 项目：`/Users/LXH/claude/CC Helper/miniprogram`　编译：`simulator_refresh`（每次改代码后刷新）
- 状态：`check_wechatide_status` → `loginExpired:false` / `loginUser:冲冲冲` / `versionRelation:agent_behind`（**按内置 skill 重新读取根入口与 automator 场景说明**后操作）
- 画布：截图 602×1300（设备 375×812 基准）　页面栈起点：`pages/overview/index`
- ⚠️ **选择器引擎不支持伪类**（`:nth-child` / `:last-child` 被忽略 → 一律按**首个匹配**命中）→ 本轮改用 **属性选择器**（`[data-iso="…"]` / `[data-field="…"]`）与 **id 选择器**（`#row-<id>` / `#f-target*`）；行 id 是本轮给列表行加的（`list.wxml` `id="row-{{rec.id}}"`）
- 结束状态：**已回到 `pages/overview/index`**（未 `quit`）

---

## 0. 夹具与恢复（**单列**）

| # | 夹具 | 用途 | 恢复 |
|---|---|---|---|
| F1 | `wx.setStorageSync("shelf-life-manager-v1_aikey", "sk-fixture-for-permission-branch")`（**假密钥**，仅让语音入口解灰） | 走到「权限被拒」分支 | ✅ `wx.removeStorageSync("shelf-life-manager-v1_aikey")`（已执行，`hasKey=false`） |
| F2 | `automation_wx_api --action mock --method authorize --result '{"errMsg":"authorize:fail auth deny"}'` | 让 `wx.authorize` 走 **fail** 分支（模拟器默认自动授权，真实「拒绝」点击不可驱动） | ✅ `--action restore --method authorize`（已执行） |
| F3 | `automation_wx_api --action mock --method showModal --result '{"confirm":false,"cancel":true}'` | 让二次确认弹窗**自动答**（原生弹窗不可点） | ✅ `--action restore --method showModal`（已执行） |
| F4 | 往 `weights` 里临时塞 1 条 **2026-10-05** 的旧记录 + 临时移走 3 条真实记录 | 造出「窗口为空」场景 | ✅ 已恢复成原来的 3 条（`67500@11-14` / `69000@11-12` / `67000@11-14`），旧记录已删 |
| F5 | `automation_page_action --action setData`（强制 `stage:"review"` + `review:{…}`） | 只为**看核对浮层的版式**（真实链路需真识别，见 U4） | 页面刷新即恢复（未持久化） |

> ⚠️ **F1~F5 只是夹具 / 强制态**，**不替代**真实点击：除它们之外的所有步骤都是**真实元素点击 / 输入 / 导航**。

---

## 1. 首页双通道与空态（F-01-AC-15 / AC-16 · D-204 · T-004 移交项）

| 步 | 动作（工具 / 选择器） | 观察结果 | 截图 |
|---|---|---|---|
| 1.1 | `simulator_refresh` → `automation_navigate --action navigateTo --url /pages/weight/index` | 首页渲染 | `01-home-empty.png` |
| 1.2 | 读版式 | **顶栏「设置」在空态下就在**（顶栏已移出状态分支）→ **空态设置入口缺口已修** | `01-home-empty.png` |
| 1.3 | 读版式 | 空态文案 + **「全部记录」**入口（0 条时也有去处） | 同上 |
| 1.4 | 读版式 | 底部固定双通道：**记一笔（主，深色）+ 说一句（次，带「需密钥」置灰）**，主次约 2:1 | 同上 |
| 1.5 | `tap .onboard-btn`（跳过首启引导） | 引导卡消失（`onboarded` 落盘） | — |
| 1.6 | `tap .wt-action-main` | 跳 `/pages/weight/add?from=home`（**带来源标记**） | `02-add-from-home.png` |
| 1.7 | `tap .save-cancel`（**取消**） | 回 `/pages/weight/index`（**按来源回**），**一条记录都没产生** | — |

## 2. 有记录态 · 趋势 / 记录次级（F-01-AC-15 / F-04-AC-18）

| 步 | 动作 | 观察结果 | 截图 |
|---|---|---|---|
| 2.1 | `tap .wt-action-main` → `input .value-input "67.5"` → `tap .save-btn` | 落库 `67500 g @2026-11-14`（`source=manual`），**保存后回首页** | — |
| 2.2 | 同上（值 69 + `tap .qdate[data-iso="2026-11-12"]`） | 落库 `69000 g @2026-11-12` | — |
| 2.3 | 同上（值 67，默认今天） | 落库 `67000 g @2026-11-14`（**一天多条，不询问不覆盖**） | — |
| 2.4 | 读首页版式 | 主数据区 = **紧凑纸面**（无投影、只描边）+ **44px** 主数字 + 真实日期 + 「较上次 -0.5 公斤」；趋势 / 最近记录 = 两块次级卡 | `03-home-with-records.png` |
| 2.5 | 读首页趋势缩略 | **缺测断线**：11-12 的点是孤立点，11-14 的两点连成一段（中间不补点） | 同上 |
| 2.6 | `tap .card-more`（查看趋势） | 进 `/pages/weight/stats` | `04-stats-30d.png` |
| 2.7 | 读趋势页 | **缺测断线**同样成立（左侧孤立点 + 右侧一段）；标签写明口径：「当前体重（**全记录**）」「较上次（**全记录**）」「最近 7 次均值」「区间变化（**近 30 天**）」「**近 30 天记了 3 次**」 | 同上 |
| 2.8 | `tap .range[data-key="all"]` | 次数随窗口变「**全部记了 3 次**」 | `07-stats-all-after-recovery.png` |

## 3. 窗口空态一致化（F-04-AC-17 · D-203）

| 步 | 动作 | 观察结果 | 截图 |
|---|---|---|---|
| 3.1 | 夹具 F4（只剩 40 天前的一条）→ `simulator_refresh` → 进趋势页 | **「近 30 天没有记录」**（**不是**「还没有记录」——那是全库空的说法）+「换个区间，或去记录里看看。」+ **三个恢复出口**（查看全部 / 查看全部记录 / 记一笔） | `06-stats-window-empty.png` |
| 3.2 | `tap .cwe-btn`（查看全部） | 切到「全部」窗口 → 记录出现、次数变「全部记了 1 次」（**窗口空可恢复**） | `07-stats-all-after-recovery.png` |
| 3.3 | 夹具 F4 恢复 | 3 条记录回到原样，**记账的 1 条 38.50 餐饮未动** | — |

## 4. 设置往返与来源返回（F-07-AC-14 / AC-17 · D-210 · F-02-AC-22）

| 步 | 动作 | 观察结果 | 截图 |
|---|---|---|---|
| 4.1 | `tap .topbar-btn`（首页「设置」） | 进 `/pages/settings/index?focus=weight`，**中心直接落在「瘦了么」分组** | `08-settings-center-weight-group.png` |
| 4.2 | `tap .row.tap`（瘦了么设置） | 进 `/pages/weight/settings`（业务子页） | `09-weight-settings.png` |
| 4.3 | 读设置页 | 目标区 = **保存目标 / 取消** 成对 + **清除目标单独一行** | 同上 |
| 4.4 | `navigateBack` × 2 | 回到 `/pages/weight/index`（**回原来源、不跳 expiry**） | — |

## 5. 目标草稿隔离与清除确认（F-05-AC-15 / AC-16 · D-203）

| 步 | 动作 | 观察结果 | 截图 |
|---|---|---|---|
| 5.1 | `input #f-target "60"` → `input .num-input "170"`（身高）→ `tap .sec-btn`（存身高） | **目标草稿仍是 60**（改身高**没冲掉**目标草稿） | — |
| 5.2 | `input #f-target "55"` → `tap #f-target-cancel`（取消） | 回显回到已保存的 **60**；库里 `targetWeightG` 仍 **60000**（**取消绝不提交**） | — |
| 5.3 | `tap #f-target-clear`（清除目标） | 二次确认弹窗：「清除目标？」/「清除后不再显示进度，目标和目标日期都会删掉。确认清除？」/ 取消 · 清除目标 | `10-clear-target-confirm.png` |
| 5.4 | 夹具 F3（自动答**取消**）→ `tap #f-target-clear` | 目标仍在（60000）——**取消保目标** | — |
| 5.5 | 夹具 F3（自动答**确认**）→ `tap #f-target-clear` | `targetWeightG=null`、`targetDate=""`、草稿清空 —— **确认清值 / 日期 / 临时值** | — |

## 6. 语音：缺密钥分支 + 流程态保留（T-003 接线 · F-03）

| 步 | 动作 | 观察结果 | 截图 |
|---|---|---|---|
| 6.1 | `tap .quick-item`（首页「说一句」，未配密钥） | **不跳转**、只提示「还没配置识别密钥，先去设置里配置」（**通道不启动**） | — |
| 6.2 | `automation_navigate --action navigateTo --url /pages/weight/voice?from=home`（深链仅为**看缺密钥态**） | 示例前置 + 「还没配置识别密钥」卡 + **「去设置」** | `11-voice-no-key.png` |
| 6.3 | `tap .voice-nk-btn`（去设置） | 进 `/pages/settings/index?focus=common` | — |
| 6.4 | `navigateBack` | 回语音页，**仍停在示例态**（`.voice-ex-t` 在）→ **流程态保留**（不重置 `stage`） | — |

## 7. 语音：权限被拒三件套（D-168 · F-03-AC-17）

| 步 | 动作 | 观察结果 | 截图 |
|---|---|---|---|
| 7.1 | 夹具 F1（假密钥）+ 夹具 F2（`authorize` 走 fail）→ `tap .voice-main-btn`（开始录音） | 页面进入**权限被拒态** | `12-voice-permission-denied.png` |
| 7.1b | （对照证据）`debug_clear_cache --action clearAuth` 后真点一次 → 模拟器弹出**原生麦克风权限框**（「拒绝 / 允许」） | **原生弹窗的「拒绝」在 CLI 下不可点**（`automation_element_action` 只认 WXML 选择器、无坐标点击）→ 拒权限分支改用夹具 F2 驱动，**真机路径归 QA（U2）** | `19-voice-native-permission-dialog.png` |
| 7.2 | 读版式 | **原因**「麦克风权限被拒。可以到设置里打开，也可以改用手动填。」+ **「去设置」** + **「改用手动填」**；**「开始录音」入口消失**（被拒后不再申请） | 同上 |
| 7.3 | `tap .voice-nk-btn2`（改用手动填） | 进 `/pages/weight/add`（**手动出口不被权限挡**） | — |
| 7.4 | 回语音页 → `tap .voice-nk-btn1`（去设置） | `wx.openSetting` 打开**小程序原生设置页**（麦克风权限开关可见）；console 无 error | `13-voice-open-setting.png` |
| 7.5 | 夹具 F1 / F2 恢复 | 假密钥删除、`authorize` 恢复 | — |

## 8. 语音：核对浮层与两条提交路径（D-204 · F-03-AC-17 / AC-18）

| 步 | 动作 | 观察结果 | 截图 |
|---|---|---|---|
| 8.1 | 夹具 F5（强制 `stage:"review"`） | 「听到：昨天 135 斤」+ 体重 **67.5 公斤** + 换算说明「听到「135 斤」→ 记为 67.5 公斤」+ 日期 + 备注，**每行右侧可见「修改」** | `17-voice-review.png` |
| 8.2 | `?from=add` + 夹具 F5 | 确认按钮 = **「确认回填」**（表单路径） | `18-voice-review-from-add.png` |
| 8.3 | `?from=home` + 夹具 F5 | 确认按钮 = **「确认并保存」**（首页路径）→ **两条业务路径文案不同** | `17-voice-review.png` |

## 9. 列表 / 详情 / 改期定位（F-06-AC-14 / AC-15 · D-204）

| 步 | 动作 | 观察结果 | 截图 |
|---|---|---|---|
| 9.1 | `automation_navigate --action navigateTo --url /pages/weight/list` | 日期分组（今天 / 昨天 / 11 月 12 日）+ 双单位 + 「没有更多了」 | `14-list.png` |
| 9.2 | `tap #row-w_1794642970416_hoi54j` | 进 `/pages/weight/detail?id=…` | `15-detail.png` |
| 9.3 | 读详情 | 体重 / 日期 / 备注**按阅读顺序**，**每行右侧「修改」**；来源行无修改入口；**删除在下方独立区域**（红边按钮 + 「删除后不可恢复。」） | 同上 |
| 9.4 | `tap .detail-mod[data-field="note"]` | 进 `/pages/weight/add?id=…&**focus=note**`（**同一套表单 + 定位到那一项**） | — |
| 9.5 | `tap .qdate[data-iso="2026-11-13"]` → `tap .save-btn` | 保存 → **回详情页**；该条 `date` 改到 11-13、`edited=true`、`source/createdAt` 保留 | — |
| 9.6 | `navigateBack`（回列表） | 列表里该条落到「昨天」组、标「已修改」；**toast「已移到 11 月 14 日」**（定位 + 说清去了哪） | `16-list-after-move.png` |

---

## 10. 收尾

- `simulator_refresh` 后回到 **`pages/overview/index`**（route 核对 = `/pages/overview/index`，title「今日总览」）。
- `get_simulator_console --command 'grep -i error'` → **空**（全程零 error）。
- **未 `quit`**（按交接纪律保留窗口给后续 QA）。
- 遗留数据：本轮为验证新增 **3 条体重记录**（其中一条带「已修改」标记）+ 身高 170；**记账的 1 条 38.50 餐饮未动**。
