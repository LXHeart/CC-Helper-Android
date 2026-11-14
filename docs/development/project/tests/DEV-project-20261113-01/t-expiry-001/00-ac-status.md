# T-expiry-001 · 首步核对：逐 AC 现状对照表（需求 AC vs 生产现状）

- 周期：DEV-project-20261113-01（WF2 批 3）　任务：T-expiry-001
- 输入基线：需求 `docs/requirements/expiry/requirements/F-01…F-04、F-06`（现行版 2026-11-06-3）＋ 原型 `prototype/index.html`（2026-11-06-4 修订1）＋ `docs/requirements/expiry/history/requirements-changes.md`（C-014 / D-205~D-211）
- 代码基线：git commit `b74b663`（工作区干净）
- 核对人：跑得顺（小程序前端工程师）　核对时点：本文件写入前（生产源码未改）
- 结论前置：**未发现需要自绘跨模块入口的需求项，也未发现与 D-205 / D-211 冲突项** → 按任务书继续实现（见 §5 D-205 边界核对）。

---

## 1. 现状口径来源（生产实测位置）

| 生产件 | 行数 | 关键位置 |
|---|---|---|
| `miniprogram/pages/home/index.js` | 474 | `filterTextValue()` `:349`；`render()` `:175`；`onTapChip` `:414`；`onTapStat` `:423`；`onClearFilter` `:437`；`weekStrip()` `:294`；`onToggleHandled` `:470` |
| `miniprogram/pages/home/index.wxml` | 149 | 统计卡 `:48`；7 日条 `:66`；分类 chip `:85`；列表头 `:93`；**已处理开关 `:139`（页面末尾）** |
| `miniprogram/pages/add/index.js` | 1319 | `init()` `:210`；`onCreateCat` `:1033`；`validate()` `:1059`；`onSave()` `:1169`；`backToExpiryHome()` `:49` |
| `miniprogram/pages/add/index.wxml` | 370 | 分类 chip `:17`；**新建分类内联卡片 `:35`**；名称行 `:49`；底部保存 `:183` |
| `miniprogram/pages/detail/index.js` | 231 | `render()` `:102`；`onEdit()` `:192`；`onDelete()` `:197`；`backToExpiryHome()` `:27` |
| `miniprogram/pages/detail/index.wxml` | 58 | 主卡 `:17`；信息列表 `:47`；操作区 `:55` |
| `miniprogram/pages/category/index.js` | 186 | `render()` `:64`；`onDelete()` `:148`（已清 `lastCategory` / `lastShelfByCat` `:175-179`） |
| `miniprogram/pages/alert/index.js` | 236 | `render()` `:77`；空态分叉 `:121-134` |
| `miniprogram/i18n/index.js` | 1493 | `home` `:775`；`add` `:904`；`detail` `:1104`；`category` `:1257`；`alert` `:1283` |

参考件：`prototype/index.html`（原型基线）—— `expiryPoint()/restoreExpiryPoint()` `:4132-4147`；首页渲染 `:3395-3490`；详情渲染 `:3884-3933`；提醒中心渲染 `:4040-4092`；新增/编辑保存 `:4900-4990`；分类删除 `:4648-4667`。

---

## 2. 逐 AC 现状对照表

图例：**已满足** = 生产现状即满足 AC 可观察结果；**需改** = 生产现状与 AC 可观察结果不符；**不适用** = 生产无此入口 / 本轮不在范围。

### 2.1 F-01 首页（`pages/home/`）

| AC-ID | 前置 → 操作 → 期望（需求原文摘要） | 生产现状（实测） | 判定 | 本轮动作 |
|---|---|---|---|---|
| F-01-AC-11 | 选中分类+状态筛选且列表有数据 → 编辑/删除使当前结果为空 → 留在首页；**摘要仍显示当前分类与状态**；出现筛选空态和清除筛选/查看全部出口 | ① 留在首页 ✓（`render()` 不跳页）；② 筛选空态 ✓（`emptyKind="filtered"` → `L.emptyFilteredTitle`）；③ 清除筛选出口 ✓（`onClearFilter`）；④ **摘要只显示分类或状态其一** ✗ —— `filterTextValue()` `:349-361` 是二选一（先判 status 再判 cat），分类+状态同时生效时看不到分类；原型 `:3397` 的口径是「分类 · 状态（· 含已处理）」 | **需改** | 摘要改为「分类 · 状态」，含已处理时追加「· 含已处理」；`emptyFilteredDesc` 同步用新摘要 |
| F-01-AC-12 | 选中自定义分类 → 删除该分类 → 分类筛选修正为全部、指向已删分类的 `lastCategory` 清为 null；**给出分类已删除说明**，不显示失效筛选 | ① `lastCategory` 清 null ✓（`pages/category/index.js:175`，CR-010 已做，含 `lastShelfByCat`）；② **首页筛选不回全部** ✗ —— 首页筛选是页面级 `this.catFilter`，分类删除后仍指向已删 id → chips 无该分类、列表按失效 id 过滤 → 落入「该筛选下暂无物品」假空态（原型 `:4143` 会回全部并提示）；③ 无「分类已删除」说明 ✗ | **需改** | 首页渲染前对账分类是否仍存在 → 失效则回「全部」并提示一次 |
| F-01-AC-13 | 有已处理物品且列表较长 → 查找已处理入口 → **入口在列表标题附近可见**；展开后只显示已处理灰态，不改变提醒角标 | ① 入口位置 ✗ —— `pages/home/index.wxml:139` 的「显示已处理（N）」开关在**整页末尾**（长列表要滑到底才看得到；原型 `:3477` 紧跟列表标题）；② 展开后只显示已处理灰态 ✓（`.item.handled{opacity:.72}` + 「已处理」胶囊）；③ 不改变提醒角标 ✓（角标 = `core.unreadAlerts()`，与筛选/展开无关） | **需改** | 已处理开关前置到列表标题旁 |
| （7 日条位置） | project F-01 C-2：7 日条在统计卡下方 | ✓ 统计卡 `:48` → `statnote` `:58` → 7 日条 `:66` | 已满足 | 仅核对位置，不改 |

### 2.2 F-02 添加与识别（`pages/add/`）

| AC-ID | 前置 → 操作 → 期望 | 生产现状（实测） | 判定 | 本轮动作 |
|---|---|---|---|---|
| F-02-AC-22 | 新建表单上次已填过日期/期限 → 退出后再次点新建 → 新表单三组日期/期限为空；不带上一笔值 | ✓ `init()` `:215` 用 `core.blankForm()`（三组日期/期限全空）；仅 `form.cat` 按 `lastCategory` 预填（分类预填是 AC-24 允许的）；`core.blankForm()` 三组字段全为 `""` | 已满足 | 不改（回归验证） |
| F-02-AC-23 | 已填名称、日期组，打开日历/分类/设置 → 返回辅助页 → 同一表单内容保留；未触发识别/保存 | ① 日历是**同页浮层**（`calOpen`），表单值在 `this.data.form` 不动 ✓；② 分类新建是**同页内联卡片**，表单值不动 ✓；③ 设置中心是 `navigateTo`（`pages/add/index.js:944`）→ 页面实例保活，返回后表单仍在 ✓；④ 返回不触发识别/保存 ✓（`onShow` 空实现 `:204`） | 已满足 | 不改（回归验证；分类新建改浮层后仍需保表单） |
| F-02-AC-24 | 连续录入开启且保存成功 → 停留添加页；三组日期/期限清空，仅分类预填；可点完成并返回首页 | ✓ `onSave()` `:1274-1289`：停留本页、`nf = blankForm()`、仅 `nf.cat = item.cat`、`mode` 同步；「完成并返回首页」按钮 `pages/add/index.wxml:186`（`!editing && continuousMode`）；`onFinish()` `:1315` | 已满足 | 不改（回归验证） |
| F-02-AC-25 | 当前筛选与新记录不匹配 → 保存成功 → **不静默消失**；给查看详情或清除筛选出口，原筛选保留 | ① 原筛选保留 ✓（首页筛选是页面级状态，`navigateBack` 回首页实例保活）；② **无「查看详情」出口** ✗ —— 保存后直接回首页，新物品不匹配筛选时用户看不到它，也无提示（原型 `:3478` 有「物品已保存，当前筛选未显示。查看刚保存的物品」） | **需改** | 首页渲染「刚保存但当前筛选未显示」的提示条 + 「查看刚保存的物品」入口；原筛选不动 |

### 2.3 F-03 详情（`pages/detail/`）

| AC-ID | 前置 → 操作 → 期望 | 生产现状（实测） | 判定 | 本轮动作 |
|---|---|---|---|---|
| F-03-AC-03 | 从首页或提醒中心进入详情 → 编辑取消/保存 → **先回同 id 详情**；再返回原首页筛选或提醒中心上下文 | ① 编辑取消 ✓（原生返回键回详情页，页面实例保活）；② **编辑保存不回同 id 详情** ✗ —— `pages/add/index.js:1290-1293` 保存成功后一律 `backToExpiryHome()` → 直接回首页，**详情页被跳过**（原型 `:4954` 是 `UI.detailId=editedId; UI.page='detail'`；需求 §4.2 `P2 -->\|"编辑保存/取消"\|> P3`）；③ 再返回原来源 ✓（详情页原生返回键回栈内上一页） | **需改** | 编辑保存 → 回同一 id 详情（`navigateBack` 回栈内详情页；不在栈内则 `reLaunch` 到该 id 详情） |
| F-03-AC-04 | 详情已有物品 → 删除取消或模拟写入失败 → 留在详情，数据/来源上下文不丢，不显示已删除 | ① 取消 ✓（`wx.showModal` 的 `res.confirm` 为假即返回）；② 写盘失败 ✓（`storage.commit` 的 `.then(ok)`：`if (!ok) return;` → 不跳页、不弹「已删除」；`storage.commit` 内部已回滚内存并弹失败 toast） | 已满足 | 不改（回归验证） |
| F-03-AC-05 | 详情已有物品 → 删除成功 → **回来源列表**，重新计算筛选和提醒角标 | ① 删除成功回**首页** ✓（但**恒定回首页**）—— 从提醒中心进入详情时删除成功会跳到首页而不是提醒中心 ✗（需求 §4.2 `P3 -->\|"删除成功/返回（提醒来源）"\|> P6`；原型 `:4494` 回 `UI.detailFrom`）；② 重算 ✓（首页/提醒中心的 `onShow` 都重算列表与角标） | **需改** | 详情页记录进入来源（栈内上一页路由）→ 删除成功回该来源；无来源时回首页兜底 |
| F-03-AC-06 | 日期无效物品 → 查看详情 → 显示「日期无效」和**修正入口**；**不新增提醒恢复按钮** | ① 「日期无效」可见 ✓（`fmt.remainSub(null)` → `unit.invalid`；状态胶囊 `statusInvalid`）；② 修正入口 ✓（编辑按钮 `pages/detail/index.wxml:55`）；③ 不显示虚构倒计时 ✓（`remainParts(null)` → 「—」+「日期无效」，环形 pct=0）；④ 无恢复提醒按钮 ✓（详情页只有编辑/删除，D-173 归 v1.1）；⑤ **缺显眼的「日期无效」提示行** ✗ —— 原型 `:3893` 有独立告警行「日期无效，无法计算剩余时间。请编辑物品修正日期。」，生产只有副标题小字 | **需改** | 补「日期无效」提示行 + 就近的「编辑修正」入口；不新增恢复提醒按钮 |
| （长内容层级 · D-211） | F-03「长名称与到期日分层展示」 | 名称行与到期日行分列 ✓；但 `.name`（`pages/detail/index.wxss:5`）无换行兜底（无 `overflow-wrap`）→ 超长连续字符串会溢出 | **需改** | 名称允许换行不溢出（`overflow-wrap:anywhere`）；到期日与名称保持分层 |

### 2.4 F-04 分类（`pages/category/` + 添加页分类新建）

| AC-ID | 前置 → 操作 → 期望 | 生产现状（实测） | 判定 | 本轮动作 |
|---|---|---|---|---|
| F-04-AC-03 | 来源物品表单已填，分类弹层输入名称 → 取消/遮罩/Escape；另测创建失败 → 取消后物品草稿/原分类不变；失败留分类名称可重试，不创建分类 | ① 取消 ✓（`onCancelNewCat` 只清 `newCatOpen/newCatName`，`form` 不动）；② 草稿/原分类不变 ✓；③ 失败留名称可重试 ✓（`onCreateCat` 的 `.then(ok)`：`if (!ok) return;` → `newCatOpen` 仍开、名称仍在，`storage.commit` 已弹失败 toast）；④ 不创建分类 ✓（`commit` 失败即回滚）；⑤ **无「遮罩」** ✗ —— 新建分类是**页内内联卡片**（`pages/add/index.wxml:35`），不是浮层 → 没有遮罩可点（需求 §4.2 `P2 -->\|"+ 添加分类"\|> P2B["分类新建浮层"]`；原型用模态） | **需改** | 分类新建改**遮罩浮层**（复用本页 `.mask`/`.sheet` 既有形态）：遮罩可关、取消可关、失败留名称 |
| F-04-AC-04 | 自定义分类下有物品 → 尝试删除 → 拒绝删除并显示物品数量；输入与筛选保持 | ✓ `onDelete` `:152-159`：`core.canDeleteCategory(id)` 判据 → 拒删并 toast「该分类下还有 {n} 件物品，无法删除」；输入/筛选不动 ✓ | 已满足 | 不改（回归验证） |
| F-04-AC-05 | 自定义分类为空且被当前筛选选中 → 删除成功 → 回分类列表/首页；**筛选改为全部**，不能引用已删 id | ① 删除成功留在分类列表 ✓（`.then(ok)` → `self.render()`）；② 悬空引用清理 ✓（`lastCategory` → null、`lastShelfByCat[id]` 删除，`:175-179`）；③ **首页筛选不改全部** ✗（同 F-01-AC-12，页面级 `catFilter` 仍指向已删 id） | **需改** | 复用 F-01-AC-12 的首页对账（同一处实现，两条 AC 共担） |

### 2.5 F-06 提醒（`pages/alert/`）

| AC-ID | 前置 → 操作 → 期望 | 生产现状（实测） | 判定 | 本轮动作 |
|---|---|---|---|---|
| F-06-AC-05 | 从提醒中心进入详情 → 返回 → 回提醒中心**原分区/滚动**；角标与队列按当前数据重算 | ① 回提醒中心 ✓（`navigateTo` 详情 → 原生返回 → 栈内提醒中心实例保活，`onShow` 重算）；② 分区（即将到期/已过期/已停止提醒）与滚动位置 ✓（同一页内分区 + 平台保留滚动）；③ 角标与队列重算 ✓（`render()` 每次重算 `core.unreadAlerts()`） | 已满足 | 不改（回归验证，重点验滚动位置） |
| F-06-AC-06 | 队列为空但存在已停止提醒物品 → 打开提醒中心 → 显示**当前没有待提醒物品**及已停止提醒数量；**不写「所有物品都有效」** | ① 静音分支 ✓（`emptyKind="muted"` → 「没有需要提醒的物品（{n} 件已停止提醒，可在下方恢复）」，带件数）；② **普通分支文案违规** ✗ —— `i18n/index.js:1294` `alert.emptyNormal = "所有物品都在保质期内，安心"` → 队列为空但库里存在日期无效/已归档物品时，这句话是**谎报**（需求 §5.6 空态表第 1 行 = 「当前没有待提醒物品」；原型 `:4082` 已是「当前没有待提醒物品」；`tools/selfcheck.js:1718` 对原型的断言正是这个口径） | **需改** | `alert.emptyNormal` 改「当前没有待提醒物品」；静音分支保留（带件数、不推断全部有效） |
| F-06-AC-07 | 已停止提醒物品 → 查看详情 → 详情**没有恢复提醒按钮**；只能从提醒中心恢复 | ✓ 详情页操作区只有「编辑」「删除物品」（`pages/detail/index.wxml:55-56`）；恢复入口只在提醒中心「已停止提醒」分区（`pages/alert/index.wxml:84`） | 已满足 | 不改（D-173 归 v1.1，本轮不得新增） |

### 2.6 设置相关（D-211 第 6 项：全量清空后清理失效状态）

| 口径 | 生产现状（实测） | 判定 | 本轮动作 |
|---|---|---|---|
| 清空后筛选状态不复活 | `storage.clearAll()` `utils/storage.js:579-601` 重置 `items:[]`、`categories` 回默认、`lastCategory:null`、`lastShelfByCat:{}` ✓；但首页页面级 `catFilter` 仍可能指向**已删的自定义分类** → 失效筛选复活 ✗ | **需改** | 同 F-01-AC-12 的对账（清空后必然命中） |
| 清空后详情引用不复活 | 详情页按 id 查不到即 `notFound` → 显示「找不到这件物品」 ✓ | 已满足 | 不改 |
| 清空后提醒队列状态不复活 | 提醒中心 `render()` 每次从库重算 → 空 ✓ | 已满足 | 不改 |

---

## 3. 汇总

| 判定 | 数量 | AC 清单 |
|---|---|---|
| 已满足 | 8 | F-01-AC-13（后半：灰态/角标）、F-02-AC-22、F-02-AC-23、F-02-AC-24、F-03-AC-04、F-04-AC-04、F-06-AC-05、F-06-AC-07 |
| 需改 | 12 | F-01-AC-11、F-01-AC-12、F-01-AC-13（入口位置）、F-02-AC-25、F-03-AC-03、F-03-AC-05、F-03-AC-06、F-04-AC-03、F-04-AC-05、F-06-AC-06、+ 长内容层级 + 全量清空后筛选失效 |
| 不适用 | 0 | 本轮无「生产无此入口」的 AC（F-05 设置组内容已由 T-project-004 迁入设置中心；F-07 数据契约归 T-project-004/001/002） |

**结论**：本轮 expiry 需要改的项**全部落在**「筛选/来源上下文修正、返程链路、失效引用清理、空态如实、入口可达性与文案层级」六类，**没有一项要求自绘跨模块入口**，也没有与 D-211「不改到期计算/阈值/免打扰/ack/handled 业务规则」或 D-205「单返回」冲突的项 → **可按任务书继续实现**。

---

## 4. D-205 边界核对（保质期页面不得自绘总览/工具箱/其他模块入口）

生产实测（`grep -rn "navigateTo\|navigateBack\|reLaunch\|redirectTo\|switchTab" pages/{home,add,detail,category,alert}/`）：

| 页面 | 全部出向跳转 | 是否跨模块/自绘总览入口 |
|---|---|---|
| `pages/home/index.js` | `/pages/detail/index?id=` `:448`、`/pages/alert/index` `:454`、`/pages/add/index?from=fab` `:459` | 否（expiry 模块内） |
| `pages/add/index.js` | `/pages/settings/index?focus=common` `:944`（识别密钥配置）、回保质期首页 `:57-59` | 否（设置中心是统一应用设置中心，T-004 既有形态，非模块入口） |
| `pages/detail/index.js` | `/pages/add/index?id=&from=edit` `:193`、回首页 `:37` | 否 |
| `pages/category/index.js` | 无出向跳转 | 否 |
| `pages/alert/index.js` | `/pages/detail/index?id=` `:234` | 否 |
| `pages/home/index.wxml:148` `ov-tabbar` | 组件内只有「首页（无操作）/ 中央 + / 设置」三槽（`custom-tab-bar/index.js`） | 否（**无**记账/待办/瘦了么/百宝箱/总览/工具箱入口） |

- 退役项复核：`pages/tools/index`（工具箱页）在生产**已删除**（T-project-003），expiry 五页**零引用**；`switchTab` 在 expiry 五页**零命中**。
- 结论：**expiry 五页不存在自绘的重复总览 / 工具箱 / 其他模块入口**，D-205 红线满足 → 无需停下回传主理人。

---

## 5. C-010~C-011 变更在本任务落地的 AC 清单

依据 `docs/requirements/expiry/history/requirements-changes.md`（C-014 = 2026-11-06 导航、设置与保质期优化；C-010 = 首页重设计后的调用数对账，**不含功能 AC**）：

| 变更条目 | 落到 expiry 的 AC | 本任务是否承接 |
|---|---|---|
| C-014 · F1 分类/状态/已处理筛选与空态 | F-01-AC-11 / AC-12 / AC-13 | 是（home） |
| C-014 · F2 新建/辅助往返/连续保存/取消 | F-02-AC-22 / AC-23 / AC-24 / AC-25 | 是（add） |
| C-014 · F3 同 id 详情返程与删除成败 | F-03-AC-03 / AC-04 / AC-05 / AC-06 | 是（detail） |
| C-014 · F4 分类取消/失败/失效引用 | F-04-AC-03 / AC-04 / AC-05 | 是（category + add 的分类浮层） |
| C-014 · F6 队列空态与 D-173 | F-06-AC-05 / AC-06 / AC-07 | 是（alert） |
| C-014 · 统一应用设置（F5）、全量数据（F7） | F-05-AC-10~13 / F-07-AC-12~14 | **否**（T-project-004 已交付；本任务仅配合「清空后失效状态不复活」，见 §2.6） |
| C-010（`escapeHTML` 调用数 23→22 对账） | 无功能 AC | 否（原型/PRD 口径与闸门数字，不在本任务写范围） |

---

## 6. 本轮实现清单（文件级，待实现后回填结果）

| # | 文件 | 改动 |
|---|---|---|
| 1 | `miniprogram/i18n/index.js`（`home`/`add`/`detail`/`alert` 命名空间） | 新增/改写文案键（筛选摘要、分类已删除、刚保存未显示、日期无效、缺项中性帮助、提醒空态） |
| 2 | `miniprogram/pages/home/index.js` | 筛选摘要（分类·状态·含已处理）、失效分类对账回全部、刚保存未显示提示 |
| 3 | `miniprogram/pages/home/index.wxml` / `.wxss` | 已处理开关前置到列表标题旁；新增提示条与入口 |
| 4 | `miniprogram/pages/add/index.js` | 编辑保存回同 id 详情；非连续新建回填「刚保存 id」给首页；分类新建改遮罩浮层；缺项中性帮助与「请完善必填信息」；表单分类失效对账 |
| 5 | `miniprogram/pages/add/index.wxml` / `.wxss` | 分类新建浮层；中性帮助行 |
| 6 | `miniprogram/pages/detail/index.js` | 记录进入来源；删除成功回来源 |
| 7 | `miniprogram/pages/detail/index.wxml` / `.wxss` | 日期无效提示行 + 就近修正入口；长名称换行 |
| 8 | `miniprogram/pages/category/index.js` | 删除成功后提示筛选已复位（与首页对账同源） |
| 9 | `miniprogram/pages/alert/index.js` | 空态文案改用字典新键（行为不变） |
| 10 | `miniprogram/tests/*.test.js` | 新增/调整 expiry 相关用例 |
| 11 | `tools/minicheck.js` / `tools/mutation-check.js` | **仅**实跑失配的锚，逐项记录处置 |

> 结果与证据见同目录 `01-implementation.md`、`02-smoke.md`、`03-gates.md`、`04-anchors.md`。
