# T-todo-001 · 模拟器冒烟记录（wechatide CLI · 真实点击 + 截图 + 运行时测量）

- 工具：`wechatide` skill-cli **v0.3.11**（`/usr/local/bin/wechatide`）· client=`ZCode` · skill 版本关系 `equal`
- 工程：`/Users/LXH/claude/CC Helper/miniprogram`（AppID `wxf4ae013f03f2847c`）· 窗口 `open_project_window` → `winId: s1`
- 设备：**iPhone 12/13 (Pro)** · `windowWidth=390` / `windowHeight=753` · `pixelRatio=3`
- 操作：`automation_element_action`（tap / input）、`automation_navigate`（navigateTo / navigateBack）、`automation_evaluate`（只读 `getCurrentPages()` 的 data + `createSelectorQuery` 测量 + `wx.getClipboardData`）、`simulator_screenshot`、`get_simulator_console`
- ⚠️ **登录阻塞与恢复**：本席开工时 `check_wechatide_status` 报 `loginExpired:true`；
  ① 首次 `wechatide login --type window` 弹扫码窗 → 用户扫码 → `polling_task_result` 转 `success`；
  ② 冒烟中途开发者工具**再次过期**（`automation_*` 返 `需要重新登录 / APPID_ERROR`）→ 再次 `login` → 恢复；
  ③ 证据均在登录有效窗口内取得（两次登录之间无重复抓取）。
- ⚠️ **本记录只写实际跑过的步骤**；未跑的一律列在 §4「未验证项」。

---

## 1. 真实入口进待办（D-204 / F-08-AC-11 的入口可达性）

| # | 步骤 | 观察 | 判定 |
|---|---|---|---|
| 1 | 今日总览 → tap `.modbtn`（模块抽屉）→ tap `.drawer-row[data-id="todo"]` | `currentPage` = **`pages/todo/index`**（**从真实入口进入**，未用深链跳过待测链路） | ✅ |
| 2 | 读列表页运行态 | `tab="today"`、`sections=[]`、`segGo=""`；截图 `smoke-01-todo-list.png`：顶栏「待办 / 打开就能看到今天该做什么」+「说一句话」+**「设置」**；空态卡「还没有待办」+「说一句话」「手动添加」；**底部固定「新建待办」** | ✅ |
| 3 | 读 `.td-bottom` / `.td-add-btn` 的 `boundingClientRect` | 底栏 left 0 / right 390；按钮 left **103** / right **287** / width 184 → **左右留白各 103px（相等）**、盒中心 195px = 内容区中心 195px | ✅ **D-207 达成**（详见 `static-visual-math.txt`） |

> ⚠️ **平台实测发现（重要）**：小程序 `<button>` **不认页面级的 `width`**（把 `width` 改成 `340px` 实测也不变）
> → 按钮按平台固定宽度渲染（184px，与文字长度无关：2 字与 4 字同宽），由平台默认 `button{margin-left:auto;margin-right:auto}` 摆正。
> → 本轮据此把两处按钮的横边距口径改成 **`margin:0 auto`**（自己声明居中，不依赖平台默认值）；
>   若平台将来认 `width:100%` → 满宽 + 自动外边距=0 → 仍是内容区宽、仍然居中。
> → **容器同时从 flex 改为块级**（块级容器里按钮的自动外边距才按「内容区居中」解析）。

## 2. 录入页（D-207 保存键 / F-01-AC-15 草稿 / F-01-AC-17）

| # | 步骤 | 观察 | 判定 |
|---|---|---|---|
| 4 | tap `.td-add-btn` → `currentPage` = `pages/todo/add`；截图 `smoke-02-todo-add.png` | 表单：标题 / 到期日（**只有日期选择器 + 不设日期**）/ 重复（不重复 + 四档）/ 备注；**次要动作行「说一句话」「取消」**；**吸底行只有「保存」**（居中胶囊，left 103 / right 287） | ✅ F-01-AC-21 |
| 5 | `.td-input` 输入「交周报」→ 读运行态 | `draft.title="交周报"`、`hasDraft=false` | ✅ |
| 6 | tap `.td-save` → 回列表 | `currentPage` = `pages/todo/index`；`tasks=1`；截图 `smoke-03-todo-list-one.png`：「没定日期 (1)」段出现「交周报」+ 勾选框；**底部固定「新建待办」** | ✅ F-01-AC-01 |
| 7 | 再点「新建待办」→ 输入「买牛奶」→ tap `.td-cancel`（取消）→ 回列表 → 再点「新建待办」 | 运行态：`hasDraft=**true**`、`draft.title="买牛奶"`；截图 `smoke-04-todo-add-draft.png`：**琥珀块「继续上一笔草稿」+「重新开始」按钮**，标题框里是「买牛奶」 | ✅ **F-01-AC-15 / AC-16**（显式继续 + 重新开始入口在） |
| 8 | 读「重新开始」的文案 | `L.add.draftContinue="继续上一笔草稿"`（i18n 命名空间实读） | ✅ |

## 3. 设置中心往返（D-210 / F-08-AC-11 / F-07-AC-09）

| # | 步骤 | 观察 | 判定 |
|---|---|---|---|
| 9 | 列表页 tap `.td-set-btn`（顶栏「设置」） | `currentPage` = **`pages/settings/index`**；运行态 **`focus="todo"`**（**直达待办分组**）、`todoCountText="本机有 1 条待办"`；截图 `smoke-05-settings-todo-group.png`：分组 chips（保质期/记账/**待办**/瘦了么/通用，待办高亮）+ 待办组「本机有 1 条待办」+「**导出待办 JSON ›**」+「**清空待办 ›**」（危险色） | ✅ **F-08-AC-11 / F-07-AC-01 两动作口径** |
| 10 | tap 待办组的 `.row.tap`（导出待办 JSON） | `currentPage` = `pages/todo/export`；`countText="本机有 1 条待办"`、`hasTasks=true`、`loadError=false`；截图 `smoke-06-todo-export.png`：标题「导出待办」+ 条数 + 说明 + **「复制到剪贴板」+「分享文件」两个动作**，**页内没有「清除已完成 / 清空待办」** | ✅ F-07 两动作口径（导出页定形） |
| 11 | tap `.btn-primary`（复制到剪贴板）→ `wx.getClipboardData` 读回 | 剪贴板内容 = `{"version":1,"updatedAt":1794633826896,"tasks":[{id,title,dueISO,repeat,note,source,done,doneAt,createdAt}],"exportedAt":1794635838001}` → 键集**恰为** `{version, updatedAt, tasks, exportedAt}`；**`updatedAt` = 存储信封原值（≠ null）**、`exportedAt` = 导出时刻 | ✅ **移交核对 a 修复已在真机验证**（旧形状会给出 `updatedAt=null`） |
| 12 | 返回（navigateBack ×2）回列表 | 回 `pages/todo/index`（来源页保活） | ✅ |

## 4. 筛选空态（F-02-AC-13 / D-203）

| # | 步骤 | 观察 | 判定 |
|---|---|---|---|
| 13 | 造夹具：`wx.setStorageSync` 写入一条**到期日在以后**的待办（2026-12-20「取快递」）+ 先把「交周报」点勾选完成（真实点击） | 存储 = 2 条（1 条已完成 + 1 条以后） | ✅ 造夹具（数据经真实存储 API 写入） |
| 14 | 离开列表再回来（overview → navigateBack，触发 `onShow` 重读） | `tab="today"`、`sections=[]`、`segEmpty="今天没有待办"`、**`segGo="later"`**；截图 `smoke-07-todo-filter-empty.png`：「今天没有待办」+ **「查看以后 ›」按钮** | ✅ **F-02-AC-13**（筛选空态给出路，且**不谎称全库空**） |
| 15 | tap `.empty-seg-go`（查看以后 ›） | `tab="later"`、`segGo=""`（以后 tab 有内容 → 不给空态出路） | ✅ |
| 16 | 在「以后」tab 点勾选完成最后一条 → 读几何 + 运行态 | 撤销条 `top=578 / bottom=636`；底栏 `top=646 / bottom=753` → **重叠 0px（不遮撤销条 ✓）**；`segEmpty="以后还没有安排"`、**`segGo="done"`**；截图 `smoke-08-todo-undo-and-bottom.png`：「以后还没有安排」+ **「查看已完成 ›」** | ✅ F-02-AC-17「不遮撤销条」+ F-02-AC-13「查看已完成」 |

## 5. 控制台

| # | 步骤 | 观察 | 判定 |
|---|---|---|---|
| 17 | `get_simulator_console --command "grep -i error"` | **无命中**（页面无报错） | ✅ |

---

## 6. 未验证项（**如实登记**）

| 项 | 原因 | 现状 |
|---|---|---|
| **375×812 画布的真机/模拟器画面** | 开发者工具的**机型切换没有 CLI 接口**（`wechatide` 的工具清单里无「切换设备」能力），本机模拟器固定 iPhone 12/13 Pro（390×753） | 375 画布用**同一套口径静态换算**（1rpx=0.5px → 内容区 343px、左右留白各 16px、盒中心 171.5px = 内容区中心）留证于 `static-visual-math.txt`；**真机 375 画面未验** |
| **键盘弹出时吸底保存键的可见性**（F-01-AC-21 的「键盘出现」） | 模拟器不弹系统软键盘 | 依赖平台 `adjust-position` 默认行为（页面被顶起 → 吸底行随之上移）；**真机项**，归 L3 验收清单 |
| **语音 / 麦克风权限被拒三件套的实机链路** | 需真机麦克风 + 已在设置里配好识别密钥 | 逻辑由单测覆盖（`D-168 · 麦克风权限被拒三件套`）；模拟器**未点**（本机未配密钥 → 语音入口按既有口径置灰） |
| **「分享文件」的真机链路**（`wx.shareFileMessage`） | 会拉起系统分享面板 | 页面已定形并截图；**分享动作未点**；失败路径由单测覆盖（不提示「已分享」） |
| **「重新开始」的确认弹窗手点** | 弹窗需人工裁决 | 逻辑与两条分支（取消保原值 / 确认空表）由单测覆盖；模拟器未点确认框 |
| **清空待办后的会话态失效（撤销不复活 / 草稿清空）** | 清空是**破坏性**动作，会清掉本机待办夹具 | 由单测覆盖（`移交核对 b` 两条）；模拟器**未清**（保留夹具供后续验收） |

> **说明**：模拟器里写入的「取快递」等夹具数据留在本机模拟器存储中，**未清理**（供 QA 复核时直接看到「以后 tab 有安排 + 筛选空态出路」的画面）；正式数据不受影响（模拟器存储与真机分离）。
