# 体验规范（项目级 · 交互、状态与无障碍规则）

> **当前状态**：项目级体验规范当前稿（2026-11-06-3）；本轮单返回、设置、备注与保质期范围见文末C-014契约。内容基线 = Phase 2 体验定稿（2026-10-29）及其后 r35/r37/r38 落地时收敛的判据口径；施工期落地流水已移入 [`../history/prototype-changes.md`](../history/prototype-changes.md)「ux-spec 剥离记录」。原路径 `docs/design/03-体验规范.md`。
> **⚠️ 闸门运行时解析本文件**：`tools/minicheck.js` 读本文件抽取 §6.1 计算页模式属性名、§6.1 空态 emoji 码点区间、§2.4 末条（emoji 空态图标）「理由」行的字形清单，并检查 `85vh` 上限——**这些段落与 §6.1 表结构逐字不得改动**；要改先改断言（迁移方案 T03）。
>
> - 体检报告（[`../history/reviews/2026-10-28-体验体检报告.md`](../history/reviews/2026-10-28-体验体检报告.md)）回答「**哪里有问题、为什么**」→ 本文件回答「**改成什么、怎么改、改完怎么验收**」。
> - 每条规范都带**文件路径 + 类名 + 文案 + 判据**，可直接落码。
> - **本文件只管体验侧**：信息架构 / 交互流程 / 状态覆盖 / 无障碍 / 响应式 / 安全区 / 断言清单。
> - **视觉侧不在这里**：令牌值、色值表、字阶、间距、圆角、阴影 → 见 [`design-tokens.md`](design-tokens.md)（项目级令牌与组件规格唯一权威）；视觉方向见 [`design-direction.md`](design-direction.md)。
>   本文件凡涉及颜色，一律写成「**用哪个令牌 / 哪个语义**」，**不写具体色值**。
> - **唯一事实源**：[`../../expiry/prd.md`](../../expiry/prd.md)（原 `docs/PRD.md`；文中「PRD §x」均指它）。本规范与 PRD 冲突时，以 PRD 为准，并同步修 PRD。
> - 平台约束的风险登记（为什么这样写、谁守着、还差什么）见 [`../platform-risks.md`](../platform-risks.md)；本文件保留施工级规格正文。

> **既有IA决定与受管段落边界（D-186 / D-187 / D-185）**
> - **L0 外层壳 = 「今日总览」**（原「工具箱页」**退役**）：用户 2026-11-03 拍板「今日总览设为第一页」→ 工具箱页的全部职能（模块导航）由今日总览的**「模块入口」区**接管；导航栈「工具内返回 → 回今日总览」。当前层级见§1.1，设置与返回见文末C-014契约。
> - **D-187**：「设为默认工具」功能**全量移除** → 冷启动**恒定**落今日总览（本规范中与「默认工具 / 冷启动直达」相关的条款以本条为准）。
> - **D-185**：「倒计时」占位工具**移除**（⚠️ 与 expiry 的「物品倒计时 / 开封后倒计时」是保质期功能措辞，**不在本次范围**）。
> - ⚠️ **闸门锚定的段落逐字未动**：§6.1 UX-A 表、§2.1 / §3.2 / §3.3 / §3.6 / §4.2 等 `tools/minicheck.js` 运行时解析的段落**一字未改**；**详细改写随 ② 后统一轮**（改前先改断言）。

---

## 0. 使用说明

### 0.1 怎么读这份施工单

| 章节 | 内容 | 谁执行 |
| --- | --- | --- |
| **§1** | 交互与信息架构规范 + 4 类页面结构模板 + 35 页归位表 | 前端（重构 WXML 骨架） |
| **§2** | **状态覆盖规范**（最重要）—— 空态分叉 / 加载态判据 / 错误态 / 边界态 | 前端 + 闸门 |
| **§3** | 无障碍规范 —— 焦点环 / 可访问名称 / 热区 / 焦点顺序 | 前端 + 闸门 |
| **§4** | 响应式与安全区规范 | 前端 + 闸门 |
| **§5** | 彩色模块头部规范（6 个身份色扩散后的专项） | 前端 + 视觉侧对齐 |
| **§6** | **可验收清单** —— 新增断言清单（含「旧代码预期现象」） | 闸门（`tools/minicheck.js`） |
| **§7** | 施工顺序与依赖 | 全体 |
| **§8** | 附录：术语 / 判据速查 / 与其他文件的关系 | — |

### 0.2 三条铁律

1. **加载态 ≠ 空态。** 「读不出来」和「没有数据」是**两件完全不同的事**，界面不能说谎。
   → PRD F-01-AC-09 / F-07 异常表 / F-08 异常表 / DoD 47。
2. **状态不能只靠颜色。** 颜色 + 文字 / 颜色 + 形状 / 颜色 + 描边，**至少两条线索**。
   → PRD DoD 38。
3. **对比度按「实测底色」算，不按「我以为的底色」算。** 算错就是假达标。
   → §3.4 给了可执行算法。

### 0.3 平台事实基线（写规范前已核实，**不要凭印象改**）

| 事实 | 值 | 来源 |
| --- | --- | --- |
| 基础库版本 | **3.7.0**（`project.config.json`） | 本仓库实测 |
| 布局宽 | **恒为 750rpx**（= 屏宽）→ `1rpx = 屏宽/750 pt` | 小程序平台规则 |
| `aria-role` / `aria-label` | **支持**（基础库 ≥ 2.7.1；本项目 3.7.0 远超门槛） | 微信官方文档 |
| `aria-hidden` / `aria-disabled` / `aria-selected` | **不支持**（小程序仅支持 `aria-role` + `aria-label` 两个属性） | 微信官方社区文章 |
| `<switch>` 原生高度 | ≈ 31px（≈ 62rpx）→ **不足 44pt** | 实测 + 官方文档 |
| `<input>` 无高度声明时默认高 | ≈ 29px（≈ 58rpx）→ **不足 44pt** | 实测 |
| `focus-class` | **微信官方稳定支持** | 官方文档 |
| WXSS `:focus` | **支持度需实测**（PRD §14.4 已写明）→ 本规范**不依赖** `:focus` | PRD §14.4 |
| CSS 变量 `var()` | **官方未承诺展开** → 本工程走**构建期展开成字面量** | PRD §14.4 |

> ⚠️ **§3.3 有一条是本规范里唯一「官方列了但小程序不可靠」的属性的说明**：官方那份长 ARIA 属性表里列了 `aria-hidden` / `aria-disabled` / `aria-selected` 等，但官方社区文章明确说小程序**仅支持 `aria-role` 与 `aria-label`**。
> → **本规范不写任何依赖这些属性的硬性要求**，只写替代方案。

---

## 1. 改造后的交互与信息架构规范

### 1.1 总体信息层级（跨模块）

```
L0 今日总览（冷启动第一页；左侧五模块抽屉；四快捷新增）
 ├─ L1 保质期首页 → 添加 / 详情 / 分类 / 提醒
 ├─ L1 记账首页   → 录入 / 识别 / 详情 / 统计
 ├─ L1 待办首页   → 新增 / 识别 / 详情
 ├─ L1 瘦了么首页 → 录入 / 语音 / 记录 / 趋势 / 详情
 └─ L1 百宝箱目录 → 既有工具页
各模块设置入口 → 应用设置中心（定位对应分组）
                  ├─ 记账业务设置子页
                  └─ 瘦了么业务设置子页（含目标）
```

D-205/D-210：录入、统计、设置只留单返回；应用设置中心撤保质期底栏。中心回真实来源并恢复状态，业务子页先回中心对应分组；模块栈底仍可回今日总览。总览不增加设置入口。该信息架构用于2026-11-06-3需求与展示原型，生产路由未在本轮修改。

D-186/187/185的今日总览首页、移除默认工具与倒计时占位决定继续适用；暖纸导航与身份色使用范围按当前design-direction/design-tokens。迁移前层级图与旧IA说明归本轮设计快照，不作为现行导航。

### 1.2 每个模块的信息层级（先看到什么 → 再看到什么）

**保质期管家**（`home/index`）
```
① 品牌头（品牌图标 · 标题 · 铃铛角标；返回由原生导航栏承担 · D-213）
② 回访引导条（条件显示 · 可关闭）
③ 三态统计卡（已到期 / 即将到期 / 时间充足）          ← 全局第一信息层
④ 口径说明行（statnote：按开封后期限计算的件数 / 已停止提醒的件数）
⑤ 分类筛选 chips（横向 scroll-view）
⑥ 列表头（当前筛选说明）
⑦ 物品倒计时列表（分片 20 条）
⑧ 底部分片反馈条（上拉加载更多 / 已经到底）
```

**记账**（`ledger/index`）
```
① 顶部栏（标题 + 设置入口）
② 三个录入入口（手动 / 语音 / 识图）—— 未配密钥时置灰 + 给一句实话
③ 月度汇总卡（可点 → 统计页；当月无账目时整块不显示）
④ 列表头（本月）
⑤ 账目列表（本月）
⑥ 月内无数据提示（**不是空态**）
```

**待办**（`todo/index`）
```
① 顶部栏（标题 + 语音快捷入口）
② 聚合提示条（条件显示）
③ 一次性提示条（重复任务完成时）
④ 三个 tab（今天 / 以后 / 已完成）
⑤ 分段标题 + 任务列表
⑥ 当前 tab 空提示（**不是空态**）
⑦ 清除已完成按钮（仅「已完成」tab 且有内容时）
⑧ 悬浮「+」（读盘失败时不给）
⑨ 撤销条（5 秒窗口）
```

**瘦了么**（`weight/index`）
```
① 首启引导（一次性）
② 今日 / 上次记录卡（主数字 + 单位）
③ 趋势入口 → 记录入口 → 设置入口
④ 目标卡（未设目标时给引导）
⑤ 最近记录列表
```

**百宝箱**（`kit/index`）
```
① 搜索框
② 分类 chips（横向 scroll-view）
③ 推荐区（搜索时隐藏）
④ 目录列表（工具名 + 描述 + 状态徽标 + 进入箭头）
⑤ 搜索无结果空态（两个出口：清空搜索 / 看全部工具）
```

### 1.3 四类页面结构模板

> **模板是「骨架契约」，不是视觉稿。** 每页的类名沿用现有命名（模块前缀 + 语义），但**层级顺序、分支顺序、状态分支必须一致**。

---

#### 模板 L · 列表页

**9 页归位**：`home/index`、`alert/index`、`category/index`、`weight/index`、`weight/list`、`weight/stats`、`ledger/index`、`ledger/stats`、`todo/index`

```xml
<!-- ① 加载态（第一个分支，永远是第一个） -->
<view wx:if="{{loading}}" class="loading">{{L.common.loading}}</view>

<!-- ② 错误态（读盘失败等）—— 绝不能被空态吞掉 -->
<view wx:elif="{{loadError}}" class="card err-card">
  <view class="err-t">{{L.list.loadError}}</view>
  <view class="err-h">{{L.list.loadErrorHint}}</view>
  <button class="btn-ghost retry-btn" bindtap="onRetry">{{L.list.retry}}</button>
</view>

<!-- ③ 空态（分叉见 §2.3） -->
<view wx:elif="{{emptyKind === 'xxx'}}" class="card empty-card">
  <view class="empty-t">{{...}}</view>
  <view class="empty-hint">{{...}}</view>
  <button class="btn-primary empty-btn" bindtap="onAdd">{{...}}</button>
</view>

<!-- ④ 正常态：内容 -->
<block wx:else>
  <!-- 头部区（各页不同） -->
  <!-- 列表区 -->
  <!-- 列表尾：分片反馈条（仅首页需要） -->
</block>
```

**分支顺序铁律**：`loading` → `loadError` → `empty` → 内容。
**任何页面把 `empty` 排在 `loadError` 前面 → 判红**（§6 A-08）。

---

#### 模板 F · 表单页

**19 页归位**：`add/index`、`settings/index`、`weight/add`、`weight/voice`、`weight/settings`、`ledger/add`、`ledger/capture`、`ledger/settings`、`todo/add`、`todo/capture`、`kit/calc`、`kit/img`、`kit/collage`、`kit/photo`、`kit/beads`、`kit/devtool`、`kit/qrcode`、`kit/kinship`、`kit/lunar`

```xml
<!-- ① 页头 / 模块身份条（见 §5） -->
<view class="topbar"> ... </view>

<!-- ② 分段 / 模式切换器（若有） -->
<scroll-view class="chips-scroll" scroll-x enable-flex>
  <view class="seg-item {{on ? 'on' : ''}}" ...>...</view>
</scroll-view>

<!-- ③ 主体：字段区 -->
<!--   - 每个字段：label + 控件 + 行内错误提示（.err / .form-err） -->
<!--   - 控件必须带 focus-class（§3.2） -->

<!-- ④ 底部操作区（固定 · 带安全区 · 见 §4.2） -->
<view class="save-bar">
  <button class="btn-primary save-btn" bindtap="onSave">保存</button>
</view>

<!-- ⑤ 浮层（若有）：mask + sheet（sheet 必须有 max-height + 安全区，见 §4.3） -->
```

**表单页的分支顺序**：
```
页面级：loading（首屏读盘）→ loadError → notFound（编辑目标不存在）→ 内容
字段级：默认态 → 校验错误态（.err 就地显示）→ 提交中态（按钮 disabled + 文案变化）
```

---

#### 模板 T · 详情页

**5 页归位**：`detail/index`、`weight/detail`、`ledger/detail`、`todo/detail`、`todo/export`

```xml
<!-- ① 加载态 -->
<view wx:if="{{loading}}" class="loading">{{...}}</view>

<!-- ② 找不到（记录已被删除 / id 非法） -->
<view wx:elif="{{notFound}}" class="card err-card">
  <view class="err-t">{{...}}</view>
  <button class="btn-ghost" bindtap="onBack">返回</button>
</view>

<!-- ③ 正常态 -->
<block wx:else>
  <!-- 主标题区（大数字 / 名称 + 状态标记） -->
  <!-- 明细行区（label + value 成对） -->
  <!-- 原始来源区（语音/识别原文，带折叠） -->
  <!-- 操作区：主操作（编辑）+ 危险操作（删除，红边） -->
</block>
```

**详情页铁律**：
- **主操作是主按钮，危险操作是带红边的次级按钮** —— 两者**不可同为 `.btn-primary`**。
- 明细行的**键名**与**值**必须**同色系可辨**（键名不得低于 4.5:1，见 §3.4）。

---

#### 模板 D · 目录页

**2 页归位**：`overview/index`、`kit/index`

```xml
<!-- ① 页头（工具箱：标题 + 引导文案） -->
<!-- ② 筛选区（搜索 / 分类 chips） -->
<!-- ③ 结果区 -->
<block wx:if="{{empty}}">
  <!-- 空态：搜索无结果 → 至少 2 个出口 -->
</block>
<block wx:else>
  <!-- 目录项列表：整行可点 + 状态徽标 + 进入箭头 -->
</block>
```

**目录页铁律**：
- **占位项不可点**（点了没反应 = 用户眼中的故障）。
- 目录项整行可点 → **必须显式声明热区**（§3.5）。
- 空态的每个文字出口都是可点元素 → **必须有热区 + 可访问名称**。

---

### 1.4 35 页模板归位表

| # | 页面 | 模板 | 状态分支现状 | 本轮要改什么 |
| --- | --- | --- | --- | --- |
| 1 | `pages/overview/index` | **L** | loading / loadError | 今日总览：模块抽屉五入口 + 四快捷 + 四概览卡（D-193~D-198 · A8 断言） |
| 2 | `pages/home/index` | **L** | loading / empty 四分叉 | 补分片反馈条（P-07）+ 统计卡口径小字（P-19） |
| 3 | `pages/add/index` | **F** | loading / 字段级 err | 去 `overflow-y:auto`（P-13）+ 浮层加 `max-height`（P-14） |
| 4 | `pages/detail/index` | **T** | loading | 详情行键名对比度（§3.4） |
| 5 | `pages/settings/index` | **F** | loading | 统一设置中心（D-210）：分组 chips 焦点环 + 分组行与密钥输入框可访问名称 |
| 6 | `pages/category/index` | **L** | loading / **无空态** | **补空态**（§2.4 C-01） |
| 7 | `pages/alert/index` | **L** | loading / empty 三原因 | 补「读盘失败」独立态（§2.4 A-01） |
| 8 | `pages/kit/index` | **D** | empty（搜索无结果） | 热区 3 处 + 链接对比度（K-04 / K-05 / K-06） |
| 9 | `pages/kit/calc` | **F** | 字段级 err | **加模式切换器**（IA-2）+ 焦点环 |
| 10 | `pages/kit/img` | **F** | empty / err | 焦点环 + 禁用态线索（K-08） |
| 11 | `pages/kit/collage` | **F** | empty | 焦点环 + emoji 换 PNG（K-07） |
| 12 | `pages/kit/photo` | **F** | empty | 焦点环 |
| 13 | `pages/kit/beads` | **F** | empty | 焦点环 |
| 14 | `pages/kit/devtool` | **F** | 字段级 err（11 处） | **5 个 switch 补热区**（K-11）+ 焦点环 + tab 焦点语义 |
| 15 | `pages/kit/qrcode` | **F** | err | 焦点环 |
| 16 | `pages/kit/kinship` | **F** | err | 焦点环 |
| 17 | `pages/kit/lunar` | **F** | err | 焦点环 |
| 18 | `pages/weight/index` | **L** | loading / loadError / empty ✅ | 加身份色条（§5）+ 体重数字单位（W-08） |
| 19 | `pages/weight/add` | **F** | loading / notFound / 字段级 err | 浮层安全区 + `max-height`（D-05） |
| 20 | `pages/weight/voice` | **F** | 字段级 err | 浮层安全区 + `max-height`（D-05）+ 录音状态 `aria-live`（W-07） |
| 21 | `pages/weight/list` | **L** | loading / **单态 empty** | 🔴 **加 `loadError` 分支**（W-09，§2.4 A-02） |
| 22 | `pages/weight/stats` | **L** | loading / **单态 empty** | 🔴 **加 `loadError` 分支**（W-10，§2.4 A-03） |
| 23 | `pages/weight/detail` | **T** | loading | 隐私上下文（W-04）+ 焦点环 |
| 24 | `pages/weight/settings` | **F** | loading / err | 焦点环 |
| 25 | `pages/ledger/index` | **L** | loading / loadError / empty ✅ | 汇总卡热区（D-06）+ 身份色条 |
| 26 | `pages/ledger/add` | **F** | loading / notFound / 字段级 err | 浮层安全区 + `max-height`（D-04）+ 焦点环 |
| 27 | `pages/ledger/capture` | **F** | 字段级 err | 浮层安全区 + `max-height`（D-04）+ 焦点环 |
| 28 | `pages/ledger/stats` | **L** | loading / **neverUsed** | 🔴 **加 `loadError` 分支**（D-12，§2.4 A-04） |
| 29 | `pages/ledger/detail` | **T** | loading | 5 处对比度（D-07~D-11） |
| 30 | `pages/ledger/settings` | **F** | loading | 🔴 **同名分区拆键**（D-01）+ switch 热区（D-02） |
| 31 | `pages/todo/index` | **L** | loading / loadError / empty ✅ | FAB 安全区（T-02）+ 撤销条安全区（T-03）+ 勾选框对比度（T-04） |
| 32 | `pages/todo/add` | **F** | loading / formErr | 焦点环 + 禁用态线索（T-07） |
| 33 | `pages/todo/capture` | **F** | 字段级 err | 浮层安全区 + `max-height`（T-01） |
| 34 | `pages/todo/detail` | **T** | loading / 错误卡 | 焦点环 |
| 35 | `pages/todo/export` | **T** | loading / 错误卡 | 焦点环 |

**归位统计**：**列表页 10 / 表单页 19 / 详情页 5 / 目录页 1 = 35** ✅（② 换页：tools→overview，D-186/D-213）

---

## 2. 状态覆盖规范

> **本节是整份施工单的核心。** 每条给出：**在哪个文件 / 哪个类名 / 什么文案 / 什么判据**。

### 2.1 加载态 ≠ 空态：判据（**可机械执行**）

> PRD F-01-AC-09 / F-07 异常表 / F-08 异常表 / DoD 47。

**判据 D-1（字段互斥）**
> 同一页面的数据状态字段，**任一时刻只允许有一个为真**。
> 允许的字段集：`loading` / `loadError` / `empty`（或 `emptyKind`）/ `neverUsed`。
> **禁止**：`loadError === true` 与 `empty === true` 同时为真；**禁止** `neverUsed` 由读盘失败置位。

**判据 D-2（渲染顺序）**
> WXML 的状态分支**必须按此顺序**：
> `loading` → `loadError` → `empty` → 内容。
> 判据：解析该页 WXML 的顶层状态分支，出现 `loadError` 分支时其 `wx:if`/`wx:elif` 序号**必须大于** `loading` 且**小于** 空态分支。

**判据 D-3（文案不同）**
> 加载态文案与空态文案**必须是两个不同的 i18n 键**。
> 判据：加载态与空态分支里出现的 i18n 路径集合**交集为空**。

**判据 D-4（读盘失败必须可恢复）**
> `loadError` 分支**必须**包含一个「重试」可点元素（`bindtap` + 类名含 `retry`）。
> 判据：出现 `loadError` 的页面，其 WXML 必须存在 class 含 `retry` 且带 `bindtap` 的元素。

**判据 D-5（`ready.then` 必须有 `.catch`）**
> 每一处 `globalData.ready.then(` 的语句，同一语句内必须出现 `.catch(`。
> **例外**：`app.js` 里那处（链的源头，由 §2.5 的根治方案兜底）。
> → **实测：12 处无 catch**（`home` 1 / `alert` 2 / `category` 2 / `detail` 2 / `settings` 2 / `tools` 2 / `add` 1）。

**判据 D-6（错误态不得断言「你还没有」）**
> 页面**不得**在读盘失败时渲染出任何含「还没有 / 从未 / 没记过 / 暂无记录」语义的文案。
> 判据：错误态分支渲染的文案集合与「空态文案集合」**交集为空**。

### 2.2 四类状态的标准渲染契约

| 状态 | 类名 | 必须包含 | 禁止 |
| --- | --- | --- | --- |
| **加载态** | `.loading` | 一句文案 | 任何「空」「没有」字样；任何可点元素 |
| **错误态** | `.card.err-card` + `.err-t` | 标题 + 说明 + 「重试」按钮 | 「还没有」类文案；自动跳页 |
| **空态** | `.card.empty-card` + `.empty-t` + `.empty-hint` | 标题 + 说明 + ≥1 个出口 | 塞示例数据；与错误态共用类名 |
| **找不到** | `.card.err-card` + `.err-t` | 标题 + 「返回」 | 「重试」（重试没有意义） |

> ⚠️ **类名统一**：全工程错误态统一用 `.err-card` / `.err-t` / `.err-h` / `.retry-btn`。
> 现状：`td-err-card`、`cap-err`、`voice-err`、`st-empty`（其实是错误态被写成空态）等**已存在 8 套不同命名** → **本轮统一**（§6 A-13 断言）。

### 2.3 三种空态分叉在**每个列表页**的落地要求

> **分叉的语义**：不是「有没有数据」，而是「**为什么没有数据**」。不同原因要给不同的标题 + 不同的出口。
> 已实现分叉的页：**首页（四分叉）**、**提醒中心（三原因）**、**待办首页（两级）**、**记账首页（两级）**。以下把其余列表页补齐。

#### 2.3.1 列表页空态分叉矩阵

| 列表页 | 分叉维度 | 分支标识 | 文案（i18n 键） | 出口 |
| --- | --- | --- | --- | --- |
| `home/index` ✅ | 筛选后为空 | `emptyKind='filtered'` | `emptyFilteredTitle` / `emptyFilteredDesc` | 「清除筛选」 |
| | 处理完后台账为空 | `emptyKind='handled'` | `emptyHandledTitle`（带 `{n}`） / `emptyHandledDesc` | 「记新的」 |
| | 手动删光 | `emptyKind='deleted'` | `emptyDeletedTitle` / `emptyDeletedDesc` / `emptyDeletedHint` | 「记新的」 |
| | 首次从未添加 | `emptyKind='none'` | `emptyTitle` / `emptyDesc` / `emptyHint` | 「添加第一件」 |
| `alert/index` ✅ | 通知已关闭 | `emptyKind='notifyOff'` | `emptyNotifyOff` | 「去开启通知」 |
| | 全部已静音 | `emptyKind='muted'` | `emptyMuted`（带 `{n}`） | 「恢复提醒」 |
| | 真的没有 | `emptyKind='normal'` | `emptyNormal` | — |
| `todo/index` ✅ | 一条都没有 | `empty=true` | `emptyTitle` / `emptyHint` | 语音 / 手动 |
| | 当前 tab 没有 | `sections.length===0` | `segEmpty`（`emptyToday`/`emptyLater`/`emptyDone`） | 切 tab |
| `ledger/index` ✅ | 整库为空 | `empty=true` | `emptyTitle` / `emptyHint` | 「记一笔」 |
| | 当月无数据 | `monthEmpty=true` | `monthEmptyTitle` / `monthEmptyHint` | 「记一笔」 |
| `weight/index` ✅ | 整库为空 | `empty=true` | `emptyTitle` / `emptyHint` | 「记一次」 |
| **`weight/list`** 🔴 | 整库为空 | `emptyKind='none'` | **复用** `weight.list.emptyTitle` | 「记一次」 |
| | 筛选后为空 | `emptyKind='filtered'` | **新增** `weight.list.emptyFilteredTitle` | 「清除筛选」 |
| | **读盘失败** | `loadError=true` | **新增** `weight.list.loadError` / `loadErrorHint` | 「重试」 |
| **`weight/stats`** 🔴 | 整库为空 | `emptyKind='none'` | **新增** `weight.stats.emptyTitle` | 「记一次」 |
| | 点数不足 2（画不出趋势） | `chartBlank=true` | **复用** `weight.stats.chartEmpty` | 「记一次」 |
| | **读盘失败** | `loadError=true` | **新增** `weight.stats.loadError` / `loadErrorHint` | 「重试」 |
| **`ledger/stats`** 🔴 | 从未记过账 | `neverUsed=true` | `emptyTitle` / `emptyHint` | 「记一笔」 |
| | 有账但本月无数据 | `monthEmpty=true` | **新增** `ledger.stats.monthEmptyTitle` | 「记一笔」 |
| | **读盘失败** | `loadError=true` | **新增** `ledger.stats.loadError` / `loadErrorHint` | 「重试」 |
| **`category/index`** 🔴 | 还没有自定义分类 | `empty=true` | **新增** `category.emptyTitle` | 「新建分类」 |
| | 默认分类被全部删光 | `emptyKind='defaultGone'` | **新增** `category.emptyDefaultGoneTitle` | 「恢复默认分类」 |

#### 2.3.2 空态分叉的实现契约

**契约 E-1**：空态分叉**只能由数据事实驱动**，禁止由「读盘失败」驱动。
**契约 E-2**：分叉标识用**一个**字段 `emptyKind`（字符串）或一组**互斥布尔**（`empty` / `monthEmpty` / `neverUsed`）—— 同一页**不得混用两种机制**。
**契约 E-3**：每个空态分支**必须**有：
- ① 标题（`.empty-t`）
- ② 说明（`.empty-hint`）—— 解释**为什么**是这种空
- ③ ≥1 个出口（可点元素，热区达标 + 有可访问名称）
**契约 E-4**：空态**不塞示例数据**（PRD F-02-AC-04 / DoD 26 精神）。
**契约 E-5**：**筛选项本身为空 ≠ 数据为空**。筛选器无结果时**不显示「数据为空」文案**，而是「该筛选下暂无 X」。

#### 2.3.3 状态不靠颜色单独表意（DoD 38）

| 状态 | 视觉线索 | 文本线索 | 形状/描边线索 |
| --- | --- | --- | --- |
| 已到期 | 红 | ✅ 状态胶囊文字 | 胶囊形状 |
| 即将到期 | 琥珀 | ✅ 状态胶囊文字 | 胶囊形状 |
| 时间充足 | 绿 | ✅ 状态胶囊文字 | 胶囊形状 |
| 日期无效 | 中性灰 | ✅ 状态胶囊文字 | 胶囊形状 |
| 分类标签 | 浅灰底 | ✅ 分类名 | **实心 + 小圆角**（区别于胶囊） |
| 标记类（示例 / 已停止提醒） | 无色 | ✅ 文字 | **虚线描边** |
| 勾选框 · 未完成 | 灰描边 | ❌ 无 | ⚠️ **仅靠描边 → 必须加 ≥3:1 描边 + 非颜色线索** |
| 勾选框 · 已完成 | 绿填充 | ✅ `.sr-only`「已完成」 | **对勾形状** |
| 禁用态 | 置灰 | ✅ 附近有说明文字 | 描边加粗 |

> **勾选框这一条是本轮必须修的**（体检 T-04：当前描边 1.72:1，且「未完成」时**既无文字也无形状差异**）。
> 改法见 §3.4 + §6 A-14。

### 2.4 每个页面的状态覆盖落地清单（逐页）

> **格式**：`文件` → 类名 / 文案 / 判据。**只列要改的**，已合规的不重复。

---

#### A. 保质期管家（7 页）

##### A-01 · `pages/alert/index` —— 补「读盘失败」独立态

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/alert/index.js`、`pages/alert/index.wxml` |
| JS | `data` 增 `loadError: false`；`ready.then(...).catch(...)` 里 `setData({ loading:false, loadError:true })`（**不是** `emptyKind`） |
| WXML | 在 `wx:if="{{loading}}"` 之后、`wx:else` 之前插入：<br>`<view wx:elif="{{loadError}}" class="card err-card"><view class="err-t">{{L.list.loadError}}</view><view class="err-h">{{L.list.loadErrorHint}}</view><button class="btn-ghost retry-btn" bindtap="onRetry">{{L.list.retry}}</button></view>` |
| 类名 | `.card.err-card` / `.err-t` / `.err-h` / `.btn-ghost.retry-btn` |
| 文案 | **新增 i18n**：`alert.list.loadError` = 「提醒数据读取失败」/ `alert.list.loadErrorHint` = 「数据可能已损坏。重试一下，或清空后重新开始」/ `alert.list.retry` = 「重试」（`retry` 已在 `todo-data.js` 存在，**复用**） |
| 判据 | D-1 / D-2 / D-4 全部满足；「读盘失败」分支不得命中 `emptyKind` 任一值 |

##### A-02 · `pages/weight/list` —— 读盘失败说成「还没有记录」（W-09）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/weight/list.js:72,81,88`（三处读盘失败）、`pages/weight/list.wxml:8` |
| JS | `data` 增 `loadError: false`；三处 `.catch` / 抛错分支**全部**改为 `setData({ loading:false, loadError:true })`，**删掉 `empty:true`** |
| WXML | 在 `wx:elif="{{empty}}"` **之前**插入 `loadError` 分支（顺序铁律） |
| 类名 | `.card.err-card` / `.err-t` / `.err-h` / `.btn-ghost.retry-btn` |
| 文案 | **新增 i18n**（`i18n/weight-data.js` 的 `list` 命名空间）：`list.loadError` = 「体重记录读取失败」/ `list.loadErrorHint` = 「数据可能已损坏。重试一下」/ `list.retry` = 「重试」 |
| 判据 | D-1 / D-2 / D-4 / D-6 |
| 抄谁的 | **`pages/weight/index.wxml:16-19` 是现成范式**（`loadError` + `retry-btn`）—— 逐字照抄结构 |

##### A-03 · `pages/weight/stats` —— 同 A-02（W-10）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/weight/stats.js:133,145,154`、`pages/weight/stats.wxml` |
| JS / WXML / 类名 / 判据 | **完全同 A-02** |
| 文案 | **新增** `stats.loadError` / `stats.loadErrorHint` / `stats.retry`（`stats` 命名空间） |
| ⚠️ 额外 | `stats.wxml` 的空态还有一个「点数不足 2 画不出趋势」分支（`.chart-blank`）→ **它与「整库为空」必须分开**，两者都不得由读盘失败触发 |

##### A-04 · `pages/ledger/stats` —— 读盘失败被断言成「从未记过账」（D-12）

> **本条是全工程最严重的状态问题**：它不是「读不出来」，而是**断言「你没记过账」** → 用户会重新记一遍，污染真数据。

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/ledger/stats.js:114,126`、`pages/ledger/stats.wxml:8` |
| JS | `data` 增 `loadError: false`；两处 `.catch` 改为 `setData({ loading:false, loadError:true })`，**禁止**置 `neverUsed:true` |
| **硬约束** | `neverUsed` **只允许**由 `entries.length === 0` 决定 → 判据 D-6 之外再加一条专用断言（§6 A-09） |
| WXML | 在 `wx:elif="{{neverUsed}}"` **之前**插入 `loadError` 分支 |
| 类名 | `.card.err-card` / `.err-t` / `.err-h` / `.btn-ghost.retry-btn` |
| 文案 | **新增 i18n**（`i18n/ledger-data.js` 的 `stats` 命名空间）：`stats.loadError` = 「账目读取失败」/ `stats.loadErrorHint` = 「数据可能已损坏，暂时读不出来」/ `stats.retry` = 「重试」 |
| 判据 | D-1 / D-2 / D-4 / D-6 + §6 A-09 |

##### A-05 · `pages/category/index` —— 补空态

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/category/index.js`、`pages/category/index.wxml` |
| JS | `data` 增 `empty: false`；渲染时 `cats.filter(c => !c.isDefault).length === 0` → `empty:true` |
| WXML | `<view wx:elif="{{empty}}" class="card empty-card">` + `.empty-t` + `.empty-hint` + 「新建分类」按钮 |
| 文案 | **新增 i18n**：`category.emptyTitle` = 「还没有自定义分类」/ `category.emptyHint` = 「默认分类一直在。你可以按房间或用途建自己的分类」 |
| 判据 | 契约 E-3（三件套齐） |

##### A-06 · `pages/home/index` —— 分片反馈条（P-07）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/home/index.wxml`（`.items` 之后）、`pages/home/index.js`（`hasMore` 已算好，**未被消费**） |
| WXML | `<view wx:if="{{hasMore}}" class="more-tip">上拉加载更多</view>` + `<view wx:elif="{{!hasMore}}" class="more-tip">— 已经到底 —</view>` |
| 类名 | `.more-tip`（**新增**，样式见视觉侧；语义：次级文字色） |
| 文案 | **新增 i18n**：`home.list.loadMore` = 「上拉加载更多」/ `home.list.listEnd` = 「已经到底」 |
| 判据 | `hasMore` 字段**必须**在 WXML 中被消费（判据 §6 A-10） |

##### A-07 · `pages/home/index` —— 三口径矛盾补一行小字（P-19）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/home/index.js:148-150`、`pages/home/index.wxml` |
| JS | 统计卡渲染时，若该状态存在 `ackAt` 的物品 → 额外算一个 `mutedCount` |
| WXML | 在对应统计卡**下方**加 `<view class="statnote">{{...}}</view>`（**复用现有 `.statnote` 类**，见 `home/index.wxss:62`） |
| 文案 | **新增 i18n**：`home.statMutedNote` = 「其中 {n} 件已停止提醒」 |
| ⚠️ 硬约束 | **不改任何口径**。角标仍用 `core.unreadAlerts()`（全局），统计卡仍用 `core.statCount(cat, status)`（跟随筛选）。本条**只加一行解释**，不换算法 |
| 判据 | `statCount` 与 `unreadAlerts` 的**调用点与参数保持不变**（§6 A-11） |

---

#### B. 记账（6 页）

##### B-01 · `pages/ledger/settings` —— 同名分区拆键（D-01）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/ledger/settings.wxml:28`、`:39`；`i18n/ledger-data.js` |
| 现状 | 两个分区都引用 `L.settings.dataTitle`（值 = 「数据」） |
| 改法 | i18n **新增两个键**：`settings.dataUsageTitle` = 「使用数据」/ `settings.clearTitle` = 「清空账目」；`:28` 改引 `dataUsageTitle`，`:39` 改引 `clearTitle`；`dataTitle` 保留给通用「数据」区 |
| 判据 | §6 A-12：同一页面内**两个分区标题的 i18n 值不得相同** |

##### B-02 · `pages/ledger/settings` —— switch 热区跨页失效（D-02 / D-03）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/ledger/settings.wxml:31`、`pages/ledger/settings.wxss` |
| 现状 | 用 `.switch-wrap`，但该类**只在 `pages/settings/index.wxss:25` 定义** → 页面级 WXSS 不跨页继承 → 记账页开关**完全没有热区扩展** |
| 改法 | ① 在 `pages/ledger/settings.wxss` 新增 `.lg-switch-wrap{ min-width:104rpx; min-height:88rpx; display:flex; align-items:center; justify-content:flex-end; }`<br>② `pages/ledger/settings.wxml:31` 改用 `class="lg-switch-wrap"`<br>③ **删掉** `pages/ledger/settings.wxss:6` 那条把 bug 当设计的注释 |
| 判据 | §6 A-15：`switch` 元素**或其祖先**必须有 ≥44pt 的高度声明（元素级判定） |

##### B-03 · `pages/ledger/settings` —— 安全提示对比度（D-10）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/ledger/settings.wxss:19`（`.lg-hint`） |
| 现状 | `#7C8A83` → 3.61:1；这句是**不可逆操作前的知情同意**，看不清最要命 |
| 改法 | 换成**已达标的次级文字色**（`--text-sub`；具体值见视觉定稿）→ 白底 5.39:1 |
| 判据 | §6 A-02 全量对比度扫描 |

---

#### C. 瘦了么（7 页）

##### C-01 · `pages/weight/voice` —— 录音状态要有读屏播报（W-07）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/weight/voice.wxml` |
| 改法 | 录音状态区加 `aria-live="polite"`（**标注：官方列了但小程序支持度需真机验** → 见 §3.6 的替代方案） |
| ⚠️ 替代方案（**优先用这个**） | 在录音状态变化的**同一元素**上挂可访问名称：`<view class="voice-state" aria-role="text" aria-label="{{stateText}}">`，其中 `stateText` 由 JS 随状态更新（`录音中` / `识别中` / `识别完成`）→ **不依赖 `aria-live`**，读屏聚焦到该元素时能听到当前状态 |
| 文案 | **新增 i18n**：`voice.stateRecording` = 「录音中」/ `voice.stateRecognizing` = 「识别中」/ `voice.stateDone` = 「识别完成」 |
| 判据 | §6 A-16：录音/识别状态元素必须有**动态更新的** `aria-label` |

##### C-02 · `pages/weight/detail` —— 隐私上下文不连续（W-04）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/weight/detail.wxml`、`pages/weight/voice.wxml` |
| 改法 | 页面顶部各加一行常驻小字：「数据只存在这台设备上」 |
| 文案 | **复用** `weight` 命名空间已有的 `emptyHint` = 「数据只存在这台设备上」（**不要新造键**） |
| 判据 | 人工走查（§7 L3-19） |

##### C-03 · `pages/weight/index` —— 体重数字无单位（W-08）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/weight/index.wxml`（主数字区） |
| 改法 | 数字容器加 `aria-label="{{valueText}} 公斤"`（`valueText` 由 JS 组装，含数值） |
| 判据 | §6 A-17：只含数字的可视文本容器必须有 `aria-label` 且**含单位** |

---

#### D. 待办（5 页）

##### D-01 · `pages/todo/index` —— 勾选框的无障碍语义（T-09 / T-10）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/todo/index.wxml:57-59` |
| 改法 1 | `<view class="task-tick {{row.done ? 'task-tick-done' : ''}}" aria-role="checkbox" aria-label="{{row.title}}" data-id="{{row.id}}" catchtap="onToggle">` |
| 改法 2 | 在 `.task-tick` 内加 `<view wx:if="{{row.done}}" class="sr-only">已完成</view>`（**`.sr-only` 已在 `app.wxss:156` 定义但零使用** → 本条是它的第一处使用） |
| ⚠️ 限制说明 | `aria-checked` 在小程序**不受支持** → 「是否已勾选」只能靠**文字**表达（`.sr-only`）或**形状**（对勾），**不能**靠 `aria-checked` |
| 文案 | **新增 i18n**：`todo.list.doneSr` = 「已完成」 |
| 判据 | §6 A-18：可勾选元素必须有 `aria-role="checkbox"` + `.sr-only` 状态文本 |

##### D-02 · `pages/todo/index` —— 勾选框描边对比度（T-04）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/todo/index.wxss:58` |
| 现状 | `border:2rpx solid #B9C9C0` → 白底 **1.72:1** / 页面底 **1.61:1**；而「未完成」状态下**没有文字线索** |
| 改法 1 | 描边换成**已达标的输入控件边界色**（`--line-input`；具体值见视觉定稿）→ **≥3:1** |
| 改法 2 | **同时**保留「已完成」时的对勾**形状**差异（不靠颜色单独表意，DoD 38） |
| ⚠️ 硬约束 | DoD 59 受管矩阵**必须同步扩充底色**（新增「页面底色」这一项）→ 属于**改规格** |
| 判据 | §6 A-02 + §6 A-14 |

##### D-03 · `pages/todo/index` —— 悬浮「+」与撤销条的安全区（T-02 / T-03）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/todo/index.wxss:103`（`.fab`）、`:113`（`.undo-bar`） |
| 改法 | `.fab{ bottom:calc(48rpx + env(safe-area-inset-bottom)); }`<br>`.undo-bar{ bottom:calc(32rpx + env(safe-area-inset-bottom)); }` |
| 判据 | §6 A-19：所有 `position:fixed` 且 `bottom ≠ 0` 的规则必须含 `env(safe-area-inset-bottom)` |

##### D-04 · `pages/todo/index` —— FAB 的可访问名称

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/todo/index.wxml:87` |
| 改法 | `<button class="fab ..." aria-role="button" aria-label="添加待办" bindtap="onAdd">+</button>` |
| 文案 | **新增 i18n**：`todo.list.fabLabel` = 「添加待办」 |
| 判据 | §6 A-03（纯符号可点元素必须有 `aria-label`） |

---

#### E. 百宝箱（10 页）

##### E-01 · `pages/kit/index` —— 搜索无结果空态的两个出口（K-04）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/kit/index.wxml:34,36`（`.link` ×2） |
| 改法 | `.link` 补 `min-height`（§3.5）+ 补 `aria-role="button"` + `aria-label` |
| 文案 | 现有 `L.emptyAction` = 「清空搜索」/ `L.emptyAll` = 「看全部工具」→ **直接作为 `aria-label`** |
| 判据 | §6 A-03 + §6 A-04 |

##### E-02 · `pages/kit/index` —— 搜索清除按钮（K-05）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/kit/index.wxml:7`（`.search-clear`，纯符号 `✕`） |
| 改法 | 补 `min-width` / `min-height` ≥ 44pt + `aria-role="button"` + `aria-label` |
| 文案 | **新增 i18n**：`kit.searchClearLabel` = 「清空搜索」 |
| 判据 | §6 A-03 + §6 A-04 |

##### E-03 · `pages/kit/devtool` —— 5 个裸 `<switch>` 的热区（K-11）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/kit/devtool.wxml:40,44,64,271,275` |
| 现状 | `.sw{ transform:scale(1.1); }` → 原生 switch 高 ≈ 31px ≈ 62rpx → **不足 44pt** |
| 改法 | 每个 `<switch class="sw">` 外面套 `<view class="switch-wrap">`（**新建** `pages/kit/devtool.wxss` 的 `.switch-wrap{ min-width:104rpx; min-height:88rpx; display:flex; align-items:center; justify-content:flex-end; }`）<br>⚠️ **不要跨页复用 `pages/settings/index.wxss` 的 `.switch-wrap`**（页面级 WXSS 不跨页继承，见 B-02） |
| 判据 | §6 A-15（元素级判定） |

##### E-04 · `pages/kit/devtool` —— tab 的焦点语义与当前项可辨识（K-03 / K-10）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/kit/devtool.wxml:6` |
| 改法 1 | 每个 tab 加 `aria-role="tab"` + `aria-label="{{item.name}}"` |
| 改法 2 | **当前项加一个非颜色线索**（前置 `✓` 或加粗 + 下划线）→ 不靠「深绿底 + 白字」单独表意 |
| ⚠️ 限制 | `aria-selected` **不受支持** → 「当前是哪个」只能靠**文字/形状**表达 |
| 判据 | §6 A-18（tab 元素必须有 `aria-role="tab"`） |

##### E-05 · `pages/kit/calc` —— 6 模式共用一页，加模式切换器（K-01 / K-02）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/kit/calc.wxml`（页首）、`pages/kit/calc.js` |
| 改法 | 页首加 `<scroll-view class="chips-scroll" scroll-x enable-flex>`，内含 6 个 `.seg-item`（形态复用 `devtool` 的 `.tab`），`bindtap` 切 `mode`<br>⚠️ **不得新增路由**（PRD 已定：二期模式挂在既有计算页，DoD 108） |
| 文案 | 复用 `kit.calc` 命名空间已有的各模式名（**不新造文案**） |
| 判据 | §6 A-20：`calc` 页必须存在模式切换元素且 `mode` 可变（断言：页内存在带 `bindtap` 且 `data-mode` 的元素 ≥2 个） |

##### E-06 · `pages/kit/calc` —— 禁用态的非颜色线索（K-08）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/kit/calc.wxss:41`（`.btn-ghost.off`） |
| 现状 | 文字对比度 2.47:1，且**既无图标变化也无文案变化** |
| 改法 | ① 文字换成**已达标的次级色**（`--text-sub`）<br>② **加一条非颜色线索**：描边加粗到 4rpx **或** 按钮文案里带「（不可用）」 |
| ⚠️ 豁免说明 | WCAG 1.4.3 明文豁免 disabled 控件的对比度要求 → **但必须提供非颜色线索**，PRD §11 也这么写 |
| 判据 | §6 A-02（豁免 disabled，但 §6 A-21 单独断言「禁用态必须有非颜色线索」） |

##### E-07 · `pages/kit/*` —— emoji 空态图标（K-07）

| 项 | 内容 |
| --- | --- |
| 文件 | `pages/kit/img.wxml:6`、`collage.wxml:6,14`、`photo.wxml:6`、`beads.wxml:6` |
| 改法 | 换成 `assets/icons/` 里的 PNG，或用 CSS 绘制的简单图形 |
| 理由 | emoji 渲染跨系统不一致、不可访问（读屏读作「图片」）、`⊞`/`⇕` 在部分 Android 上是方框 |
| 判据 | §6 A-22：空态主图形**不得**使用 emoji 码点（U+1F300–U+1FAFF / U+2B00–U+2BFF 等） |

---

### 2.5 读盘失败的根治方案（源头兜底）

> **改法 1（根治，一处）**：`miniprogram/app.js` 的 `globalData.ready` 链加 `.catch`，让**所有 34 条链都不会再 reject**：

```js
this.globalData.ready = storage.load().then(/* 原有逻辑 */).catch(function (err) {
  console.error("读盘失败:", err);
  self.globalData.loadError = true;
  return { db: /* 空库 */, landing: "/pages/tools/index", corrupted: false, loadError: true };
});
```

> **改法 2（兜底，每页）**：12 处无 catch 的链各补
> `ready.then(...).catch(function(){ self.setData({ loading:false, loadError:true }); })`
> —— **照抄记账 / 瘦了么 / 待办的现成范式**。

> **⚠️ 两步必须一起做**：只做第 1 步 → 页面仍不知道「这是错误不是空」→ A-02 / A-03 / A-04 依然存在。
> 只做第 2 步 → `app.js` 的 reject 仍会传染到其他 22 条已有 catch 的链 → 那些页面的 `loadError` 可能永远不被置位。

### 2.6 边界态清单（各页必查）

| # | 边界 | 现状 | 规范 |
| --- | --- | --- | --- |
| B-01 | 日期无效（到期日不可算） | ✅ 中性灰 + 状态胶囊「日期无效」 | **保持**（`docs/requirements/handoff.md`〔原 `docs/现状梳理.md`〕§3.4 第 1 条，第四闸钉住） |
| B-02 | 三态判定 | ✅ `days < 0 ? expired : days <= threshold ? expiring : normal` | **保持**（`utils/core.js`） |
| B-03 | 提醒档位 `T{阈值}` + `\|` 分隔 | ✅ `String(bits).split("\|").includes(ch)` | **保持** —— ⚠️ **不得**改成 `indexOf` / 正则 |
| B-04 | 语音五类结果 | ✅ `filled / no_field / not_extracted / empty / error` 分开 | **保持**（DoD 106） |
| B-05 | 编辑时提醒状态重置 | ✅ 仅到期日变化才重走档位 | 逻辑保持；**补一条 toast 说明**（P-06，见下） |
| B-06 | 分类删除被物品阻止 | ⚠️ 只有 toast，无后续出口 | toast `duration:2500` + 增加「去查看」次级入口（跳首页并预置分类筛选）（P-08） |
| B-07 | 编辑时到期日变化 | ⚠️ 无任何 UI 提示 | 保存成功 toast 加条件文案：「到期日已修改，提醒状态已重新计算」；到期日未变时**保持静默**（P-06） |
| B-08 | 首页列表分片 | ⚠️ `hasMore` 算好但未消费 | 见 A-06（P-07） |
| B-09 | 识别结果五类浮层 | ✅ 标题按结果分 + 有重试入口 | **保持** |
| B-10 | 「已停止提醒」三口径矛盾 | ⚠️ 统计卡 1 / 角标 0 | 见 A-07（P-19） |
| B-11 | 组合期限「如实说明留空」 | ✅ | **保持** |
| B-12 | 写盘失败 | ✅ 不跳页 / 不清空 / 不谎报成功 | **保持**（DoD 19 / 60，有闸门） |
| B-13 | **自绘日历的不可选格**（`utils/calendar.js` 的 `monthCells()`） | ⚠️ `disabled` 口径 = **年份越界 ∪ 未来规则**（CR-016）→ 越界补位格（如 `1899-12-31` / `10000-01-01`）也属 disabled；但 UI 上**只靠 `opacity:.28` 变淡**表达不可选 | **逻辑保持**（口径已是 CR-016 的正解，**不要改回「仅未来」**）；<br>**UI 必须补非颜色线索**（DoD 38 / §2.3.3）：不可选格加**置灰描边**或前置 `—`；翻页按钮到边界（`.cal-nav.off`）除变淡外加**描边置灰**或图标换成「已达边界」形态；<br>→ 另需 `aria-label` 说明「不可选」（不用 `aria-disabled`，小程序不支持）<br>→ 判据见 §3.4.6 的 **C-13** |

---

## 3. 无障碍规范

### 3.1 分层说明（**必落地层** vs **平台限制层**）

| 层 | 内容 | 本轮处置 |
| --- | --- | --- |
| ✅ **能落地必做层** | `aria-role` + `aria-label` + 可访问名称 + 焦点环 + `.sr-only` + 热区 | **本轮全部实现** |
| ⚠️ **平台不支持 / 需真机验层** | `aria-hidden` / `aria-disabled` / `aria-selected` / `aria-live` / `aria-current` / `aria-expanded` | **不写硬性要求**，给替代方案（§3.6） |

> **官方口径（已核实，非凭印象）**：
> - 基础库 **≥ 2.7.1** 支持部分 ARIA → 本项目 **3.7.0** ✅ 远超门槛。
> - **小程序仅支持 `aria-role` 与 `aria-label` 两个属性**（官方社区文章明确）。
> - **无 `aria-hidden`** → 忽略元素**只能靠「不输出 DOM」**。
> - **无语义标签**（无 `<section>` / `<aside>`）→ 整块点击的元素**只能**加 `aria-role="button"`。
> - 官方实践要点：「读屏无法聚焦」主要出现在 **icon 与 image** → 给 `<image>` 加 `aria-label` 即可解决大部分聚焦问题。
> - 官方实践要点：「应用浮动/固定控件却没有按正常文档流书写」会造成**聚焦顺序错误** → 见 §3.7。

### 3.2 聚焦焦点环规格（**58 个输入框，零聚焦样式**）

> 体检实测：`<input>` / `<textarea>` 共 **58 个**（20 个页面）；`focus-class` **0 处**；`bindfocus` **0 处**；`outline` **0 处**；`:focus` **0 处**。

**写法铁律**：小程序端**一律用 `focus-class`**，**不依赖 `:focus`**（PRD §14.4 已写明 WXSS `:focus` 支持度需实测）。

**写法 A（推荐，全工程统一）**

```xml
<input class="val name-in" focus-class="val-focus" ... />
```

```css
/* app.wxss —— 全局焦点环基座（一次定义，全站继承） */
.val-focus{
  border-color:var(--primary);
  box-shadow:0 0 0 4rpx rgba(63,130,101,.22);
}
```

**写法 B（仅当需要动态样式时）**

```xml
<input class="val name-in" bindfocus="onFocus" bindblur="onBlur" ... />
```

#### 3.2.1 每类输入框的焦点样式规格

> **单位说明**：PRD §11 / §8.2 / DoD 39 的原始表述是 **44×44（px）**；§14.5 的「88rpx」是转换时的近似值，**在 320pt 窄屏上只有 37.5pt**（体检 §7.10）。→ **焦点环与热区一律用 `px`**。

| 输入框类型 | 出现位置 | 数量 | 基座类 | 焦点环规格 | 备注 |
| --- | --- | --- | --- | --- | --- |
| **主表单文本** | `add/index:26` `.input`、`:41` `.val.name-in`、`category/index:24` | 3 | `.val` / `.input` | `border-color` → 主色；`box-shadow:0 0 0 4rpx rgba(主色,.22)`；**同时**保留原下划线/描边（不可移除） | `.name-in` **必须**补 `min-height:44px`（当前**零高度声明** → 实际 ≈29pt） |
| **数字输入** | `add/index:73,105` `.num-in`、`weight/add:15` `.value-input`、`ledger/add:29` `.value-input` | 5 | `.num-in` / `.value-input` | 同上 + 数字等宽（`font-variant-numeric:tabular-nums`） | 键盘类型 `number` / `digit` |
| **下划线式输入**（主表单弹窗/行内） | `ledger/capture:194` `.vr-input`、`todo/capture:107,108` `.td-input`、`weight/add` 日期值 | 5 | `.vr-input` / `.td-input` | 同上 | ⚠️ **下划线是「唯一识别线索」→ 描边 ≥3:1**（`--line-input`），聚焦时**加深而非移除** |
| **搜索框** | `kit/index:5` `.search-input` | 1 | `.search-input` | 同上 + 父容器 `.search` 已有 `height:88rpx` ✅ 但**输入框自身无声明** → 补 `min-height:44px` | `type="search"` |
| **密钥输入** | `settings/index:95` `.ai-key-input` | 1 | `.ai-key-input` | 同上 + `type="password"` → **必须**有 `aria-label="识别密钥"`（密码框读屏默认不朗读内容） | ⚠️ **绝不**明文回显（DoD 98） |
| **多行文本** | `kit/devtool` ×9 `.area` | 9 | `.area` | 同上；`min-height` 按业务行数给，但**不低于 44px** | |
| **开发者工具批量输入** | `kit/devtool` ×8 `.input`、`kit/calc` ×9 `.input`、`kit/img` ×4 `.input`、`kit/beads` ×1、`kit/collage` ×1、`todo/capture` ×3、`kit/index` ×1 | 27 | `.input` | 同上 | 其中 **17 个 `type=digit` / `type=number` 无 placeholder** → 必须有 `aria-label`（§3.3） |

> **合计 58** = 3 + 5 + 5 + 1 + 1 + 9 + 27 + （其余 7 个零散 `type=text` 带 placeholder）

#### 3.2.2 焦点环的硬性判据

| # | 判据 |
| --- | --- |
| F-1 | 每个 `<input>` / `<textarea>` **必须**带 `focus-class` 属性 **或** `bindfocus` 事件（二者至少其一） |
| F-2 | `focus-class` 指向的类**必须**在某个 WXSS 中被定义，且其声明块**至少含一项**可见变化：`border-color` / `box-shadow` / `outline` / `background` |
| F-3 | **禁止** WXSS 中出现 `outline:none` 且**无同选择器的补偿规则** |
| F-4 | 焦点环**不得**移除原有的边界线索（下划线 / 描边）—— 那是「唯一识别线索」 |
| F-5 | 焦点环的**偏移与宽度**必须让焦点态与常态**可区分**（WCAG 2.4.11 / 2.4.13 精神）：环外扩 ≥ 2px，与底色对比 ≥ 3:1 |

### 3.3 可访问名称（`aria-label` 逐元素清单）

> **实测**：`aria-label` **0 处**、`aria-role` **0 处**、`.sr-only` **0 处使用**（已定义于 `app.wxss:156`）。
> 官方口径：「读屏无法聚焦到某个控件……主要出现在 **icon 和 image** 2 个方面，为 image 和 icon 添加 `aria-label` 即可解决大部分聚焦问题。」

#### 3.3.1 纯图标 / 纯符号可点元素（**必须**有 `aria-role="button"` + `aria-label`）

| # | 文件:行 | 元素 | 建议 `aria-label` | 文案来源 |
| --- | --- | --- | --- | --- |
| 1 | `pages/home/index.wxml` | `.iconbtn.bell`（铃铛） | 「提醒中心，{n} 条待处理」 | **新增** `home.bellLabel`（`{n}` = `badge`） |
| 2 | `pages/home/index.wxml` | `.fav-close`（关闭引导条） | 「关闭提示」 | **新增** `home.favCloseLabel` |
| 3 | `pages/todo/index.wxml` | `.fab`（+） | 「添加待办」 | **新增** `todo.list.fabLabel` |
| 4 | `pages/kit/index.wxml` | `.search-clear`（✕） | 「清空搜索」 | **新增** `kit.searchClearLabel` |（原 #1 自绘「返回工具箱」按钮已随 D-213 删除）
| 6 | `pages/kit/index.wxml:34` | `.link`（清空搜索） | 「清空搜索」 | **复用** `kit.emptyAction` |
| 7 | `pages/kit/index.wxml:36` | `.link`（看全部工具） | 「看全部工具」 | **复用** `kit.emptyAll` |
| 8 | `pages/kit/collage.wxml:50` | `.op-btn`（↑） | 「上移」 | **新增** `kit.collage.moveUpLabel` |
| 9 | `pages/kit/collage.wxml:51` | `.op-btn`（↓） | 「下移」 | **新增** `kit.collage.moveDownLabel` |
| 10 | `pages/kit/collage.wxml:52` | `.op-btn.danger`（✕） | 「删除」 | **新增** `kit.collage.deleteLabel` |
| 11 | `pages/add/index.wxml:167` | `.cal-nav`（上月） | 「上一月」 | **新增** `add.prevMonthLabel` |
| 12 | `pages/add/index.wxml:171` | `.cal-nav`（下月） | 「下一月」 | **新增** `add.nextMonthLabel` |
| 13 | `pages/ledger/stats.wxml:17` | `.st-nav`（上月） | 「上一月」 | **新增** `ledger.stats.prevMonthLabel` |
| 14 | `pages/ledger/stats.wxml:19` | `.st-nav`（下月） | 「下一月」 | **新增** `ledger.stats.nextMonthLabel` |
| 15 | `pages/category/index.wxml:16` | `.op-btn`（编辑） | 「编辑分类」 | **新增** `category.editLabel` |
| 16 | `pages/category/index.wxml:17` | `.op-btn.danger`（删除） | 「删除分类」 | **新增** `category.deleteLabel` |
| 17 | `pages/weight/detail.wxml:39` | `.btn-ghost.op-btn` | 「编辑记录」 | **新增** `weight.detail.editLabel` |
| 18 | `pages/weight/detail.wxml:40` | `.btn-danger.op-btn` | 「删除记录」 | **新增** `weight.detail.deleteLabel` |
| 19 | `pages/weight/settings.wxml:52` | `.btn-ghost.op-btn` | 按钮原文 | 复用按钮自身文案 |
| 20 | `pages/weight/settings.wxml:53` | `.btn-ghost.op-btn` | 按钮原文 | 复用按钮自身文案 |
| 21 | `pages/ledger/detail.wxml:57` | `.btn-ghost.lg-act.lg-del` | 按钮原文 | 复用按钮自身文案 |
| 22 | `pages/todo/detail.wxml:55` | `.btn-danger.td-op` | 按钮原文 | 复用按钮自身文案 |
| 23 | `pages/todo/export.wxml:27` | `.btn-danger.td-btn-full` | 按钮原文 | 复用按钮自身文案 |
| 24 | `custom-tab-bar/index.wxml:10` | `.fab`（中央 +） | 「添加物品」 | **新增** `tabbar.addLabel` |
| 25 | `custom-tab-bar/index.wxml:3` | `.slot`（首页） | 「首页」 | **复用** `tabbar.home` |
| 26 | `custom-tab-bar/index.wxml:15` | `.slot`（设置） | 「设置」 | **复用** `tabbar.settings` |
| 27 | `pages/add/index.wxml:164` | `.mask`（遮罩） | **不需要**（纯容器，见 §3.3.4） | — |
| 28 | `pages/add/index.wxml:165` | `.sheet.cal`（日历浮层容器） | **不需要**（浮层容器，见 §3.3.4） | — |

> **其中 #1~#5 是体检 P-03 / P-04 的直接修复**（读屏用户听到「图片」而非「返回工具箱」）。

#### 3.3.2 纯 `<image>` 元素（官方口径：必须能聚焦 → 加 `aria-label`）

| 文件 | 元素 | 说明 |
| --- | --- | --- |
| `pages/home/index.wxml:10` | `.ico`（返回箭头） | 父级 `.iconbtn` 已有 `aria-label` → **`<image>` 不重复加** |
| `pages/home/index.wxml:13` | `.logo`（时钟） | 装饰性 → **不加**（加 `aria-hidden` 无效，改为「不作为可聚焦目标」） |
| `pages/home/index.wxml:17` | `.ico`（铃铛） | 父级已有 |
| `pages/home/index.wxml:26` | `.ico-s`（关闭） | 父级已有 |
| `custom-tab-bar/index.wxml:4,11,16` | `.ico` / `.fab-ico` | 父级 `.slot` / `.fab` 已有 |

> **规则**：**`<image>` 的可访问名称由父级可点元素承担**，不重复标注。
> **判据**：`<image>` 若**不在**任何带 `aria-label` 的可点祖先内 → **必须**自己带 `aria-label` 或 `aria-role="img"`。

#### 3.3.3 `.sr-only` 逐处清单（读屏专用文本，视觉不可见）

| # | 文件:位置 | `.sr-only` 文本 | 目的 |
| --- | --- | --- | --- |
| 1 | `pages/todo/index.wxml:59`（`.task-tick` 内） | 「已完成」 | 表达勾选状态（`aria-checked` 不受支持 → 只能靠文字） |
| 2 | `pages/home/index.wxml`（三张统计卡内，`wx:if="{{item.n > 0}}"`) | 「共 {n} 件{状态}」 | 状态不靠颜色单独表意（DoD 38 的读屏侧） |
| 3 | `pages/alert/index.wxml`（`.alertrow` 内） | 「{状态}」 | 同上（提醒中心的胶囊已有文字 → 冗余可不加） |
| 4 | `pages/weight/index.wxml`（主数字区） | 「{n} 公斤」 | 单位（与 §2.4 C-03 的 `aria-label` 二选一，**不同时用**） |
| 5 | `pages/weight/stats.wxml`（图表容器） | 「{n} 条记录，从 {a} 到 {b}」 | 图表对读屏用户不可读 → 给一句摘要 |

> **`.sr-only` 的既有定义**（`app.wxss:156`）：
> `.sr-only{ position:absolute; width:1px; height:1px; overflow:hidden; clip:rect(0 0 0 0); }`
> ⚠️ **它缺少 `white-space:nowrap` 与 `border:0`** → 建议补齐（视觉侧同步）。
> ⚠️ **判据**：`.sr-only` 至少被使用 **1 处**（证明机制存在且被用）。

#### 3.3.4 **不**需要 `aria-label` 的元素（避免过度标注）

| 类别 | 例子 | 理由 |
| --- | --- | --- |
| 纯容器 / 遮罩 | `.mask`、`.sheet-mask`、`.td-mask`、`.sheet`、`.cap-sheet` | 不是点击目标（它们有 `bindtap` 只是为了「点外面关闭」） |
| 有可见文字的按钮 | `.btn-primary` / `.btn-ghost` / `.btn-danger` | 文字本身就是可访问名称 |
| 有可见文字的 chip / tab | `.chip`、`.seg-item` | 同上（tab 例外：需 `aria-role="tab"`，见 §3.3.5） |
| 纯展示文本 | `.empty-t`、`.err-t`、`.sec-title` | 会被读屏自然朗读 |

> **⚠️ 官方限制提醒**：小程序**不支持 `aria-hidden`** → 「想让某元素不被读屏读」**做不到**。
> → **唯一手段是「不输出 DOM」**：用 `wx:if` / `wx:else` 把不相关的内容从渲染树里拿掉，而不是加 `aria-hidden`。
> → **本规范因此要求：浮层打开时，底层内容用 `wx:if` 卸载**（§3.7）。

#### 3.3.5 `aria-role` 逐处清单

| # | 文件:位置 | `aria-role` | 理由 |
| --- | --- | --- | --- |
| 1 | 全部纯图标可点元素（§3.3.1 的 #1~#26） | `button` | 小程序无语义标签 → 整块点击只能加 `button` |
| 2 | `pages/todo/index.wxml:45,46,47`（3 个 tab） | `tab` | 官方举例 `aria-role="tablist"` / `tab` |
| 3 | `pages/todo/index.wxml:44`（`.tabs` 容器） | `tablist` | 同上 |
| 4 | `pages/kit/devtool.wxml:5`（`.tabs` 容器） | `tablist` | 同上 |
| 5 | `pages/kit/devtool.wxml:6`（12 个 tab） | `tab` | 同上 |
| 6 | `pages/todo/index.wxml:57`（`.task-tick`） | `checkbox` | 可勾选控件 |
| 7 | `pages/add/index.wxml:48`（`.seg` 容器） | `tablist` | 三种录入方式切换 |
| 8 | `pages/add/index.wxml:49,50,51`（`.seg-item`） | `tab` | 同上 |
| 9 | `pages/ledger/add.wxml:15,16,18`（`.seg` / `.seg-item`） | `tablist` / `tab` | 支出/收入切换 |
| 10 | `pages/kit/img.wxml:67,83`（`.seg` / `.seg-item`） | `tablist` / `tab` | |
| 11 | `pages/kit/collage.wxml:28,59`、`.seg-item` | `tablist` / `tab` | |
| 12 | `pages/weight/settings.wxml:26,27`（`.seg` / `.seg-i`） | `tablist` / `tab` | |

> **`aria-selected` 不受支持** → 「当前选中哪一项」只能靠**文字 / 形状 / 加粗**表达（DoD 38）。
> → **本规范要求**：所有 tab 的当前态**必须**有一个非颜色线索（加粗 + 前置 `✓` 或下划线）。
> → **现状风险**：`kit/devtool` 的 tab 当前态**只靠「深绿底 + 白字」**（K-03）→ **本轮必须补**。

#### 3.3.6 无 placeholder 的输入框（**17 个**，必须补 `aria-label`）

> **实测**：58 个输入框中 **17 个既无 `placeholder` 也无可见 label 关联**（`type=digit` 12 个 + `type=number` 5 个中的一部分）。

**规则**：
- 有可见 label 且与控件同行的（如 `.row` 的 `<view class="label">`）→ **可不加** `aria-label`（读屏会读到邻近文本）。
- **既无 placeholder 又无可见 label** → **必须**加 `aria-label`。
- `type="password"` → **必须**加 `aria-label`。

**落地方式**：在 `pages/kit/devtool.wxml`、`pages/kit/calc.wxml`、`pages/kit/img.wxml`、`pages/kit/beads.wxml`、`pages/kit/collage.wxml` 中，为无 placeholder 的输入框补 `aria-label`，文案**取该行已有的 `.label` 文案**（不新造）。

### 3.4 对比度计算规则（**可执行**，不是「≥4.5:1」）

> **本节是「对比度怎么算」的固化口径**（体检时自己发现、这里写死）。前端不再需要「凭感觉判断底色」。

#### 3.4.1 底色怎么取（**祖先底色链**）

> **算法**：对一个文字元素，从它在 WXML 中的**父元素**向上遍历，**找到第一个**声明了背景色的祖先 → 该背景色就是底色。

| 优先级 | 情况 | 底色取法 |
| --- | --- | --- |
| 1 | 元素自身规则里声明了 `background` / `background-color` | **取自身**（覆盖祖先） |
| 2 | 元素自身没有，但**最近祖先**声明了背景 | 取该祖先的背景 |
| 3 | 一路到 `<view class="page">` 都没有 | 取**页面底色**（`app.wxss` 的 `page{ --bg }` 对应的 `#F4F8F5`，具体值见视觉定稿） |
| 4 | 祖先里有**多张卡片 / 彩色头部** | **按实际渲染分支分别计算**（一个 `.err-t` 在白卡片里算一次，在彩色头部里算一次） |

**已知必须按「实际分支」分别计算的 3 类**：
- **彩色模块头部**（§5）→ 标题/副标题在**该模块自己的身份色底**上算，**不是**白底。
- **状态胶囊**（`.pill.expired` 等）→ 文字在**自己的胶囊底色**上算。
- **卡片内文字** → 在**白底**（`--surface`）上算。

#### 3.4.2 渐变怎么取（**渐变终点色**）

> **规则**：若底色是 `linear-gradient(a, b)`，**取最后一个色标 `b` 作为底色**。

**理由**：渐变从 `a` 渐变到 `b`，**最不利的一端是 `b`**（深色端）→ 用 `b` 算，若 `b` 达标则整条渐变都达标；反之若用 `a`（浅色端）算会**假达标**。

**本工程的实例**：
| 元素 | 渐变 | 底色取 | 结果 |
| --- | --- | --- | --- |
| `.btn-primary`（`app.wxss:73`） | `linear-gradient(135deg, #3F8265, #2F7350)` | `#2F7350`（终点） | 白字 **6.05:1** ✅ |
| `custom-tab-bar/.fab`（`:42`） | `linear-gradient(135deg,#3F8265,#2F7350)` | `#2F7350` | 白图标（图形）≥3:1 ✅ |

> ⚠️ **不得**只取起点色。`#3F8265` 上白字 4.57:1、`#2F7350` 上 6.05:1 —— 取哪个决定判红与否，**必须取终点**。

#### 3.4.3 覆盖层怎么取（**alpha 合成**）

> **规则**：若底色是半透明色（`rgba()` 或带 `opacity`），**先与下层底色合成出实色**，再用合成结果算。

**合成公式**：`C = α × C_fg + (1 − α) × C_bg`（逐通道，0–255 四舍五入）

**本工程的实例**：
| 元素 | 半透明层 | 下层 | 合成实色 | 对比度 |
| --- | --- | --- | --- | --- |
| `.mask` | `rgba(24,48,38,.42)` | 页面底 | — | 遮罩本身无文字 → **不适用** |
| `.btn-primary.disabled` | `opacity:.4` | `#2F7350`（渐变终点） | `#9DB3A8` | ⚠️ **WCAG 1.4.3 豁免 disabled 控件** → 但必须有非颜色线索（§2.3.3） |
| `.ico`（TabBar 未选中） | `opacity:.55` | `#FFFFFF` | `#8FA093` | ⚠️ **2.25:1 → 不达标**（用户拍板：全修） |

**TabBar 图标修复要求**：
- 未选中态**不得**用 `opacity` 压暗图标 → 改用**实色**（次级文字色令牌），或在图标**下方**加一条可区分的形状线索。
- **同时**：`custom-tab-bar/index.wxss:24` 的 `.ico{ width:44rpx; height:44rpx; opacity:.55; }` → **尺寸也偏小**（44rpx = 22pt），热区靠 `.slot`（112rpx = 56pt）兜住，但**图形本身**过小 → 建议图标尺寸提到 48rpx。

#### 3.4.4 **不**覆盖的情况（**明确边界，避免假达标**）

| 情况 | 处置 |
| --- | --- |
| **图片背景** | ❌ **不覆盖**。文字压在图片上 → **静态闸门不判**，改为**人工验收项**（L3-20）→ **规则**：任何文字压在 `<image>` 上，必须在图片与文字之间加一层**实色蒙版**（`rgba` 需合成到实色）或改用不压图的布局 |
| **`opacity` 混合（元素级）** | ⚠️ **不覆盖**：`<view style="opacity:.5">` 会让**整棵子树**变淡 → 静态闸门**不判**，列为人工验收项 |
| **`opacity` 混合（背景色级）** | ✅ **覆盖**：见 §3.4.3 的合成公式 |
| **半透明遮罩上的文字** | ✅ **覆盖**：合成到下层实色后算 |
| **渐变** | ✅ **取终点色**（§3.4.2） |
| **`box-shadow` / `text-shadow`** | ❌ **不覆盖**（不构成底色） |
| **`filter: opacity()` / `backdrop-filter`** | ❌ **不覆盖** → 人工验收 |

> **一句话口径**：**静态闸门只判「实色底 + 实色字」**；凡是底色**不是实色**（图片、元素级 opacity、filter），**静态闸门一律放行**，改由**人工验收项**兜底，并在断言里**显式登记为「需真机验」**。

#### 3.4.5 阈值（按 WCAG）

| 类别 | 阈值 | 备注 |
| --- | --- | --- |
| 正文文字 | **≥ 4.5:1** | 任何字号 |
| 大字（≥ 18pt / ≥ 14pt 粗体） | ≥ 3:1 | 本工程**统一按 4.5:1 判**（更严，避免争议） |
| 图形边界 / 描边 / 下划线（作为控件唯一识别线索） | **≥ 3:1** | WCAG 1.4.11 |
| 焦点环 vs 相邻底色 | ≥ 3:1 | WCAG 2.4.11 |
| **禁用 / 置灰态** | **豁免**（WCAG 1.4.3 明文） | ⚠️ **但必须提供非颜色线索** → 单独断言（§6 A-21） |

#### 3.4.6 本轮要修的对比度清单（**全部改实现 + 同步规格**）

> 改动会动色值 → **必须同步**：PRD §8.1 令牌表（与 [`design-tokens.md`](design-tokens.md) §2 同步） + `tools/minicheck.js` 的 `PAIRS` 第四列 + DoD 59 受管矩阵（**新增底色时必须扩充矩阵** —— PRD 已写死这条硬要求）。

| # | 位置 | 选择器 | 现状 | 修法（语义级） | 严重度 |
| --- | --- | --- | --- | --- | --- |
| C-01 | `pages/ledger/detail.wxss:30` | `.lg-raw-hint` | 2.47:1 | → 次级文字色 | 严重 |
| C-02 | `pages/ledger/settings.wxss:39` | `.lg-off` | 2.34:1 | → 次级文字色 | 严重 |
| C-03 | `pages/todo/add.wxss:61` | `.td-off` | 2.47:1 | → 次级文字色 + 加粗描边 + 文案线索 | 一般 |
| C-04 | `pages/kit/calc.wxss:41` | `.btn-ghost.off` | 2.47:1 | → 次级文字色 + 非颜色线索 | 一般 |
| C-05 | `pages/weight/list.wxss:31` | `.no-more` | 2.74:1 | → 次级文字色 | 一般 |
| C-06 | `pages/ledger/detail.wxss:24,28` + `pages/ledger/settings.wxss:17,19` | `.lg-row-k` / `.lg-raw-title` / `.lg-hint` | 3.61:1 | → 次级文字色 | 一般（**D-10 严重**） |
| C-07 | `pages/todo/add.wxss:17` | `.td-hint` | 3.61:1 | → 次级文字色 | 一般 |
| C-08 | `pages/todo/index.wxss:58` | 勾选框描边 | **1.72:1** | → 输入控件边界色（≥3:1） | **严重** |
| C-09 | `custom-tab-bar/index.wxss:24` | `.ico` 未选中（`opacity:.55`） | **2.25:1** | → 实色次级色，不用 opacity | **严重**（用户拍板全修） |
| C-10 | `pages/weight/index.wxss` / `pages/ledger/index.wxss` / `pages/weight/add.wxss` / `pages/ledger/add.wxss` | `.quick-off` / `.voice-off` | 2.85:1 | → 次级文字色 | 一般 |
| C-11 | `pages/todo/index.wxss:72` | `.task-done .t` | 2.93:1 | → 次级文字色（删除线已提供非颜色线索 ✅） | 一般 |
| C-12 | `pages/kit/index.wxss:30` | `.link` | 4.27:1（页面底上） | → 主色深阶（`--primary-deep`） | 一般 |
| C-13 | `pages/add/index.wxss:116` + `:115` + `:99` | `.cd-cell.disabled`（`opacity:.28`）/ `.cd-cell.out`（`opacity:.45`）/ `.cal-nav.off`（`opacity:.3`） | 合成后 **1.45:1** / **1.88:1** / **1.70:1** | → 不用 opacity 单独表达「不可选 / 非本月」；改**实色 + 置灰描边**（≥3:1）+ 前置 `—`（不可选格）/ 非本月格用**不透明但降饱和**的实色 + 保留可点提示<br>⚠️ **两个必须分清的状态**：`.cd-cell.disabled` = **不可选**（`disabled = 年份越界 ∪ 未来规则`，CR-016）；`.cd-cell.out` = **非本月但可选** → 二者**不能只靠深浅区分**<br>⚠️ **口径依据**：`utils/calendar.js` 的 `monthCells()` 里 `disabled = 年份越界 ∪ 未来规则`（CR-016）→ **越界补位格也是 disabled** | **严重**（不可选 / 可选属「控件唯一识别线索」） |

> **达标项不得降级**（改动时不能碰）：`#3E5148` 8.48:1、`#5E6E65` 5.39:1 / 页面底 5.03:1、`#7D9B8B` 3.03:1、`#D4786B` 3.14:1、`#7E9A8C` 3.05:1（这三条是 DoD 59 受管描边色，**恰好压线**）。

### 3.5 热区规格

#### 3.5.1 单位口径（**这是规格级缺陷，本轮要改规格**）

> **PRD §11 / §8.2 / DoD 39 的原始表述是 `44×44`（px = pt，与机型无关）**；
> **PRD §14.5 的「88rpx」是转换时的近似值 —— 在 320pt 屏上只有 37.5pt**（比 44pt 少 15%）。

| 机型 | 屏宽 | **88rpx 的实际 pt** | 判定 |
| --- | --- | --- | --- |
| iPhone SE2/SE3 | 375pt | 44.0pt | ✅ 恰好达标 |
| iPhone 14 | 390pt | 45.8pt | ✅ |
| iPhone 14 Pro Max | 430pt | 50.5pt | ✅ |
| **iPhone SE1/SE5/5s** | **320pt** | **37.5pt** | 🔴 **不达标** |

**规范 R-0（单位铁律）**：
> **小程序端的「热区尺寸属性」（`height` / `min-height` / `min-width` / `width`，当选择器属于可点类）一律用 `px`，不用 `rpx`。**
> → 理由：热区是**与机型无关的硬约束** → 必须用绝对单位。
> → **影响面**：`app.wxss` 全局热区基座（`.btn-primary` 112rpx / `.btn-ghost` 88rpx / `.btn-danger` 100rpx / `.chip` 88rpx）+ 各页显式声明（约 60~80 处）→ **一次机械替换 + 视觉 diff 复核**。
> → ⚠️ **必须排在 B1（令牌化）之后、视觉重设计之前**，否则会和 B1 的构建期展开打架。

> **R-0 的落地判据口径（收窄版 · 第四闸 UX-A-05 / UX-A-06 按此实现）**：
> **只有「在 320pt 最窄屏上会跌破 44pt」的 rpx 尺寸，才是热区缺陷，才必须 px 化**；布局尺寸不受 R-0 约束。
>
> | 类别 | 320pt 屏上的实际 pt | 处理 |
> | --- | --- | --- |
> | 热区尺寸（`.btn-primary` 112rpx、`.chip` 88rpx、`.iconbtn` 88rpx …） | 37.5 ~ 47.8pt | **折半改 px**（88rpx→44px / 112rpx→56px / 100rpx→50px / 116rpx→58px）；折半后仍 <44px 的（72rpx）**抬到 44px** |
> | 布局尺寸（`.rec` 260rpx、`.area` 320rpx、`.num-in` 160rpx …） | 68 ~ 136pt | **保留 rpx**（视觉尺寸随屏宽等比缩放才对；折成 px 会让它们在宽屏上不再等比缩放） |
>
> → **换算基准**：`750rpx = 375px`（设计稿基准屏）→ `1px = 2rpx`。
> → **与原型侧逐值吻合**：原型本来就是 px（`.chip{min-height:44px}` / `.btn-primary{56px}` / `.fab{58px}` / 危险按钮 `50px`）→ 两端一致，不产生跨端视觉漂移。
> → **`line-height` 必须同步**：同块内 `line-height` 的 rpx 值 == 被改的 `height` 值 → 一并改，否则按钮文字垂直偏移。
> → **落地脚本**：`tools/fix_hotzone_units.js`（`--dry` 干跑；口径与第四闸一致）。

> ✅ **PRD 侧口径**：热区「44×44」用 `px`，在 320pt 窄屏上实测不低于 44pt（PRD 已按此改写，见其「原表述写『88rpx』」一段）。
> ⚠️ **原型侧**：H5 原型本来就是 px → 只有小程序端受 R-0 约束，两端一致。

#### 3.5.2 元素级热区缺口逐条清单（**10 处真缺口 + 5 处 switch + 2 处 input**）

> **判定方法（闸门要用的）**：对一个带 `bindtap` / `catchtap` 的元素，取它**所有 class 组成的并集**；
> 若**没有任何一个** class 声明了 `height` / `min-height` ≥ 44px → **判红**。
> **例外白名单**：纯遮罩（`mask` / `sheet-mask` / `td-mask`）与纯容器（`sheet` / `cap-sheet` / `voice-sheet` / `td-sheet`）。

**A 组 · 完全无高度声明（10 处）**

| # | 文件:行 | 元素 | 现状 | 应补声明 |
| --- | --- | --- | --- | --- |
| H-01 | `pages/add/index.wxml:139` | `.card.voice-entry`（语音入口卡） | 靠 `padding` 撑 | `min-height:44px` |
| H-02 | `pages/add/index.wxml:147` | `.card.voice-entry`（图片入口卡） | 靠 `padding` 撑 | `min-height:44px` |
| H-03 | `pages/home/index.wxml:32` | `.stat`（统计卡） | 靠 `padding` 撑 | `min-height:44px` |
| H-04 | `pages/home/index.wxml:61` | `.item`（物品行） | 靠 `padding` 撑 | `min-height:44px` |
| H-05 | `pages/kit/index.wxml:7` | `.search-clear` | **≈14pt**（`font-size:28rpx; padding:0 8rpx`） | `min-width:44px; min-height:44px; display:flex; align-items:center; justify-content:center` |
| H-06 | `pages/kit/index.wxml:20` | `.rec`（推荐卡） | 靠 `padding` 撑 | `min-height:44px` |
| H-07 | `pages/kit/index.wxml:34` | `.link` | **≈14pt** | `display:inline-block; min-height:44px; line-height:44px; padding:0 12rpx` |
| H-08 | `pages/kit/index.wxml:36` | `.link` | **≈14pt** | 同上 |
| H-09 | `pages/kit/index.wxml:41` | `.card.item`（目录条目整行） | 靠 `padding` 撑 | `min-height:44px` |
| H-10 | `pages/ledger/index.wxml:38` | `.card.sum-card`（月度汇总卡） | 靠 `padding` 撑（≈100rpx+） | `min-height:44px` |

**B 组 · 原生 `<switch>` 高度不足（5 处）**

| # | 文件:行 | 元素 | 现状 | 应补声明 |
| --- | --- | --- | --- | --- |
| H-11 | `pages/kit/devtool.wxml:40` | `<switch class="sw">` | 原生高 ≈62rpx ≈ **31pt** | 套 `.switch-wrap{ min-width:104rpx; min-height:88rpx; ... }`（**本页新建**） |
| H-12 | `pages/kit/devtool.wxml:44` | 同上 | 同上 | 同上 |
| H-13 | `pages/kit/devtool.wxml:64` | 同上 | 同上 | 同上 |
| H-14 | `pages/kit/devtool.wxml:271` | 同上 | 同上 | 同上 |
| H-15 | `pages/kit/devtool.wxml:275` | 同上 | 同上 | 同上 |

> **`.switch-wrap` 的正确来源**：`pages/settings/index.wxml:13,29,80,118` 的 4 个 switch **已经套了** `.switch-wrap`（定义在 `pages/settings/index.wxss:25`，`min-width:104rpx; min-height:88rpx`）→ **它们达标**。
> ⚠️ **记账页的 switch 没套**（`pages/ledger/settings.wxml:31`）→ 见 §2.4 B-02。
> ⚠️ **`.switch-wrap` 是页面级样式 → 不能跨页复用** → `kit/devtool` 与 `ledger/settings` **各建各的**。

**C 组 · `<input>` 无高度声明（2 处）**

| # | 文件:行 | 元素 | 现状 | 应补声明 |
| --- | --- | --- | --- | --- |
| H-16 | `pages/add/index.wxml:41` | `.val.name-in` | **≈29pt**（默认 58rpx） | `min-height:44px` |
| H-17 | `pages/kit/index.wxml:5` | `.search-input` | 父容器 `.search` 有 88rpx ✅ 但输入框自身无声明 | `min-height:44px` |

**D 组 · 依赖父类达标（**当前达标，但删父类就静默跌破** → 补独立声明）**

| # | 位置 | 元素 | 依赖 | 应补声明 |
| --- | --- | --- | --- | --- |
| H-18 | `pages/kit/photo.wxml:39` | `.chip.sm.sw` | `.chip` 的 `min-height:88rpx` | `.chip` 已有 → **可不动**，但断言要区分「继承」与「裸 switch」 |
| H-19 | `pages/kit/kinship.wxml:33,34,82` | `.btn-ghost.mini` / `.mini.search-btn` | `.btn-ghost` 的 `height:88rpx` | `.mini{ min-height:44px; }` |
| H-20 | `pages/todo/index.wxml` | `.empty-btn` / `.empty-btn2` | `.btn-primary` / `.btn-ghost` | `.empty-btn{ min-height:44px; }` |
| H-21 | `pages/weight/settings.wxss:13` | `.row-tap` | `.row` 的 `height:88rpx` | `.row-tap{ min-height:44px; }` |

#### 3.5.3 判据

| # | 判据 |
| --- | --- |
| HZ-1 | 每个带 `bindtap`/`catchtap` 的元素，**所有 class 并集**中至少一个声明了 `height`/`min-height` ≥ **44px** → 否则判红（白名单：遮罩 + 浮层容器） |
| HZ-2 | **原生 `<switch>`** 元素（或其祖先）必须有 ≥44px 的高度声明 |
| HZ-3 | 每个 `<input>`/`<textarea>` 必须有 `height`/`min-height` ≥ 44px 的声明 |
| HZ-4 | **热区尺寸属性禁止使用 `rpx`** → 机型矩阵（320 / 375 / 390 / 430pt）下任一屏宽都必须 ≥44pt |

### 3.6 平台不支持的 ARIA 属性 —— 替代方案

| 官方列出但小程序**不支持** | 本工程的真实需求 | **替代方案**（本轮采用） |
| --- | --- | --- |
| `aria-hidden` | 「不让读屏读这个元素」 | ❌ **做不到** → **用 `wx:if` 把不相关内容从 DOM 卸载**（尤其浮层打开时卸载底层） |
| `aria-disabled` | 「这个按钮不可用」 | ① `aria-label` 里带上状态：「删除（不可用）」<br>② 附近给一句可见说明文字（现有 `.quick-note` / `.off` 已有此范式）<br>③ **不可用时干脆不渲染**（占位工具已是此做法 ✅） |
| `aria-selected` | 「这个 tab 是当前项」 | ① 当前项**加粗** + ② 前置 `✓` 或下划线 → **非颜色线索** |
| `aria-current` | 「当前筛选项」 | 同上：加粗 / 下划线 / 前置符号 |
| `aria-live` | 「状态变化要播报」 | **把状态写进元素的 `aria-label`** 并随状态更新 → 聚焦到该元素时能听到当前状态（见 §2.4 C-01） |
| `aria-expanded` | 「这个按钮能展开」 | ① 按钮 `aria-label` 带上目标（如「展开更多分类」）<br>② 展开状态用**可见文字**表达 |
| `aria-checked` | 「勾选框勾了没」 | 用**形状**（对勾）+ **`.sr-only` 文字**（见 §3.3.3 #1） |
| `aria-describedby` / `aria-labelledby` | 关联说明文字 | 用**可见 label + 相邻说明文字**；需要时把说明**并入 `aria-label`** |
| `aria-valuenow` / `aria-valuetext` | 滑块 / 进度条 | 本工程无滑块；体重数字用 `aria-label="62.4 公斤"` |
| `aria-modal` | 浮层是模态 | 浮层**用 `wx:if` 卸载底层内容**（§3.7）+ 打开时把焦点移到浮层首个可聚焦元素 |
| `aria-busy` | 加载中 | 加载态本身是一句可读文字（「加载中…」）→ 读屏能读到 |

> **判据（§6 A-23）**：**禁止**在 WXML 里使用 `aria-hidden` / `aria-disabled` / `aria-selected` / `aria-live` / `aria-checked` / `aria-current` / `aria-expanded` —— 它们在小程序端**不生效**，写了就是**假规范**（比不写更糟）。

### 3.7 焦点顺序（DOM 顺序要求）

> 官方口径：「应用浮动 / 固定控件却没有按照正常文档流书写容易造成这个问题（聚焦顺序错误）」。

#### 3.7.1 每类页面的 DOM 顺序要求

| 模板 | DOM 顺序（**必须**） |
| --- | --- |
| **列表页 L** | ① 加载/错误/空态 → ② 头部（返回 · 标题 · 铃铛 · 筛选）→ ③ 列表项（自上而下）→ ④ **分片反馈条** → ⑤ **底部固定元素（FAB / 撤销条 / TabBar）** |
| **表单页 F** | ① 加载/错误 → ② 页头 → ③ **模式切换器** → ④ 字段（自上而下，视觉顺序 = DOM 顺序）→ ⑤ **底部操作条** → ⑥ 浮层（若开） |
| **详情页 T** | ① 加载/找不到 → ② 主标题 → ③ 明细行 → ④ 原始来源区 → ⑤ 操作区（编辑 → 删除） |
| **目录页 D** | ① 搜索 → ② 筛选 chips → ③ 推荐区 → ④ 目录列表 |
| **浮层（sheet）** | 浮层元素**在 DOM 中必须位于遮罩之后、页面内容之后**；打开时**底层内容用 `wx:if` 卸载** |

#### 3.7.2 固定 / 浮动元素在 DOM 里的位置（**明确答案**）

| 元素 | 当前位置 | 规范 |
| --- | --- | --- |
| `custom-tab-bar` | **框架级**（不在页面 DOM 里） | ✅ 天然在最外层 → 聚焦顺序在最后 → 符合「底部导航」惯例 |
| `pages/todo/index.wxml:87` `.fab` | **页面内容之后**（`:87`，在 `</block>` 之后） | ✅ 位置正确 → **保持** |
| `pages/todo/index.wxml:90` `.undo-bar` | **在 `.fab` 之后** | ⚠️ **建议改为 `.undo-bar` 在 `.fab` 之前**（撤销条比 FAB 更常用，且出现时 FAB 上移 `.fab-up`）→ 聚焦顺序：撤销条 → FAB → 内容？**不对**：应「内容 → 撤销条 → FAB」→ **`.undo-bar` 放 `.fab` 之前** |
| `pages/add/index.wxml` `.save-bar` | 页面内容之后 | ✅ |
| `pages/ledger/add.wxss` `.save-bar` | 页面内容之后 | ✅ |
| `pages/todo/add.wxss` `.td-actions` | 页面内容之后 | ✅ |
| 各页 `.mask` / `.sheet` | **在页面内容之后** | ✅ 现状已符合 |

#### 3.7.3 浮层的已知限制（**必须如实告知，不能装作解决**）

| 限制 | 官方口径 | 本工程的处置 |
| --- | --- | --- |
| **浮层弹出后，弹出层与底层均能被聚焦** | 官方建议用 `aria-hidden` | ⚠️ **小程序不支持 `aria-hidden`** → **只能靠「底层用 `wx:if` 卸载」** |
| **降级方案（当 `wx:if` 卸载代价太大时）** | — | **明确记录为已知限制**：浮层打开时底层内容仍可被聚焦 → 列入人工验收项 L3-19 的观察点 |

**「底层用 `wx:if` 卸载」的具体做法**：
> 浮层打开时，在页面最外层加一个 `wx:if="{{!sheetOpen}}"` 包裹住主内容块。
> ⚠️ **代价**：主内容会被销毁重建（滚动位置丢失）→ **只对「长列表页 + 浮层」的组合启用**（`add/index` 的日历浮层、`ledger/add` 的分类浮层、`weight/add` 的单位浮层）→ 这三页的主内容都是**表单**，重建代价可接受。

### 3.8 本地可验证手段（**这条能落地，不是空话**）

> **微信开发者工具内置「无障碍访问模式」插件**
> 路径：**设置 → 扩展设置 → 模拟器插件 → 无障碍访问模式 0.0.2**
>
> **本项目已实测开发者工具 CLI 可用**（`tools/l2-smoke.js` 走 CLI + `miniprogram-automator`）→ 因此这条是**可落地的验收路径**。
> → **本规范要求把「无障碍访问模式」接入 L2 冒烟**：新增一条 L2 检查项「用无障碍模式遍历 4 类页面，断言：可访问名称非空、焦点环可见、tab 语义正确」。

---

## 4. 响应式与安全区规范

### 4.1 小程序布局的基本事实（写规范前先钉死）

| 事实 | 结论 |
| --- | --- |
| 布局宽 | **恒为 750rpx** = 屏宽 → `1rpx = 屏宽/750 pt` |
| `rpx` vs `px` | `rpx` 是**相对**单位（随屏宽缩放），`px` 是**绝对**单位 |
| 结论 | **与机型无关的硬约束**（热区 44pt、对比度阈值）→ 用 `px`；**与视觉比例相关**（字号、间距、圆角）→ 用 `rpx` |

### 4.2 安全区统一规格

#### 4.2.1 规则

| 元素类型 | 写法 | 现状 |
| --- | --- | --- |
| **底部固定条**（`position:fixed` 且 `bottom ≠ 0`） | `bottom: calc(<原值> + env(safe-area-inset-bottom));` | ✅ **已合规**（`.fab` / `.fab-up` / `.undo-bar`） |
| **底部固定条（贴底 `bottom:0`）** | `padding-bottom: calc(<原值> + env(safe-area-inset-bottom));` | ✅ 3 处已合规（`.save-bar` ×2、`.td-actions`） |
| **底部浮层**（`position:fixed; bottom:0`） | `padding-bottom: calc(<原值> + env(safe-area-inset-bottom));` **且** 必须有 `max-height` | ✅ **已合规**（6 个浮层全部 `max-height:78vh`） |
| **底部导航 TabBar** | `padding-bottom: env(safe-area-inset-bottom);` | ✅ 已合规（`custom-tab-bar/index.wxss:6`） |
| **全屏遮罩**（`top:0` 且 `bottom:0`） | **不需要**安全区 | ✅ 9 处遮罩属**误报**，不需改 |

#### 4.2.2 逐条落地（**6 个浮层同一条规则**）

```css
/* 统一模板：所有底部浮层照抄 */
.sheet{
  position:fixed; left:0; right:0; bottom:0; z-index:31;
  background:#FFFFFF; border-radius:40rpx 40rpx 0 0;
  padding:32rpx 32rpx calc(32rpx + env(safe-area-inset-bottom));
  max-height:78vh;
  display:flex; flex-direction:column;      /* ← flex 三段式 */
}
/* 内容区包一层（`flex:1;min-height:0`）→ 底部按钮不被推出屏幕 */
.sheet-body{ flex:1; min-height:0; min-width:0; overflow:hidden; }
/* 底部按钮区 */
.sheet-actions{ flex:0 0 auto; }
```

| # | 文件 | 选择器 | 落地状态 |
| --- | --- | --- | --- |
| SA-01 | `pages/todo/capture.wxss` | `.td-sheet` | ✅ `env()` + `max-height:78vh` + flex 三段式 + `.td-sheet-body` |
| SA-02 | `pages/ledger/capture.wxss` | `.cap-sheet` | ✅ `env()` + `max-height:78vh` + flex 三段式 + `.cap-sheet-body` |
| SA-03 | `pages/ledger/add.wxss` | `.sheet` | ✅ `env()` + `max-height:78vh` + flex 三段式 + `.sheet-body` |
| SA-04 | `pages/weight/add.wxss` | `.sheet` | ✅ `env()` + `max-height:78vh` + flex 三段式 + `.sheet-body` |
| SA-05 | `pages/weight/voice.wxss` | `.voice-sheet` | ✅ `env()` + `max-height:78vh` + flex 三段式 + `.voice-sheet-body` |
| SA-06 | `pages/todo/index.wxss` | `.fab` **+ `.fab-up`** | ✅ `bottom: calc(48rpx + env(...))`；**`.fab-up` 也必须自己叠加**（它覆盖 `.fab` 的 `bottom` → 否则撤销条出现时「+」掉回安全区） |
| SA-07 | `pages/todo/index.wxss` | `.undo-bar` | ✅ `bottom: calc(32rpx + env(...))` |
| SA-08 | `pages/add/index.wxss` | `.sheet` | ✅ `position:fixed` + `max-height:78vh` + flex 三段式 + `.sheet-body`；不含 `.sheet.voice{ overflow-y:auto; }`（**本页有 6 个浮层实例**：`.sheet.cal` ×1 + `.sheet.voice` ×5 → 共用同一套类名，一次改全中） |

> ✅ **`max-height` 统一为 `78vh`**：6 个浮层（5 个 + `add/index`）全部一致。
> ✅ **`z-index` 统一为 `31`**；`add/index` 的 `.sheet` 必须是 `position:fixed`（`position:absolute` 在 `position:fixed` 的 `.mask` 里定位会错）。
> ⚠️ **浮层必须做 flex 三段式**（`display:flex;flex-direction:column` + 内容区 `flex:1;min-height:0;min-width:0` + 底部按钮 `flex:0 0 auto`）
> → 否则内容一多就把底部按钮顶出屏幕（§4.3「底部按钮必须始终可见」）。
> ⚠️ **`.fab-up` 这类「覆盖型修饰类」也要自己叠加 `env()`** —— 覆写 `bottom` 的类不会继承被覆写类的 `bottom` 值。
>
> ⚠️ **按实例数核对，不按选择器数**：`add/index` 的 `.sheet` **一个类名对应 6 个浮层实例**（WXML 里 `cal` ×1 / `voice` ×5）
> → 「改了一个浮层」≠「这页改完了」；其中**语音结果**与**图片识别结果**两个浮层内容最长（原文 + 6 行核对清单 + 2 个按钮）→ **每个都要包 `.sheet-body`**。

#### 4.2.3 判据

| # | 判据 |
| --- | --- |
| SA-J1 | 所有 `position:fixed` 且 `bottom ≠ 0` 的 WXSS 规则 → 声明块必须含 `env(safe-area-inset-bottom)`<br>**白名单判定**：「同时含 `top:0` 且 `bottom:0`」→ 视为全屏遮罩，放行 |
| SA-J2 | 所有底部浮层（选择器含 `sheet` 且 `position:fixed`）→ 必须声明 `max-height`（≤ 85vh） |
| SA-J3 | 底部固定条（`bottom:0` 的 fixed 条）→ 必须有 `padding-bottom` 含 `env()`（`box-sizing` 已是 `border-box` 则 `padding-bottom` 不影响总高 ✅） |

### 4.3 浮层 `max-height` 统一规格

| 项 | 规格 | 理由 |
| --- | --- | --- |
| **最大高度** | **`max-height: 78vh`** | 78vh 在 iPhone SE（568pt 高）上 = 443pt → 减去页头与底部按钮（≈200pt）→ 还能放 ≈240pt 内容 → 够放 6~8 行核对清单 |
| **上限** | 不得超过 **85vh** | 超过 85vh 会盖住页面头部，用户失去上下文 |
| **超长内容怎么办** | **禁止 `overflow-y:auto`**（PRD §14.4：不得造内层滚动容器）→ 改为：<br>① 内容区**用 flex 布局**：`.sheet{ display:flex; flex-direction:column; }` + 内容区 `flex:1; min-height:0; min-width:0;` + 底部按钮 `flex:0 0 auto;`<br>② **整页滚动**：浮层内容超长时，让浮层**跟随页面滚动**（不 `position:fixed` 锁死）→ 或者<br>③ **分页 / 折叠**：核对清单超过 N 行时折叠（「查看全部 12 条」） |
| **底部按钮** | 必须**始终可见**（不被内容推出屏幕）→ 用 `flex:0 0 auto`（⚠️ **小程序不支持 `position:sticky`** → 靠 flex 三段式实现，不要写 sticky） | |
| **不造内层滚动容器** | `pages/add/index.wxss:153` 的 `.sheet.voice{ overflow-y:auto; }` **必须删掉** | 违反 PRD §14.4；iOS 上会滚动穿透到底层页面 |

> **判据**：§6 A-24（浮层 `max-height`）+ §6 A-25（禁 `overflow:auto` 全量扫描）。

##### 落地状态与已知未闭环

> 6 个底部浮层的 `max-height:78vh`、`env()` 安全区、flex 三段式、内容层包裹与「禁 `overflow:auto`」均已落地（逐项落地明细见 [`../history/prototype-changes.md`](../history/prototype-changes.md)「ux-spec 剥离记录」）；闸门侧由 §6.1 的 UX-A-19 / UX-A-24 / UX-A-25 守着。
>
> ⚠️ **已知未闭环**：浮层内容在 iPhone SE（568pt）上若**仍然过长**（超过 ≈8 行核对清单），`overflow:hidden` 只会**裁切**内容 → 用户看不到下半部分 → 本节方案③「分页 / 折叠」**尚未落地**。
> → 真机验收项：[`docs/testing/L3真机验收清单.md`](../../../testing/L3真机验收清单.md) 基线表 #16 与 §20 的 **L65-1 ~ L65-3**（长浮层可达性 + 安全区）。
> → **不要**用「加 `overflow-y:auto`」来掩盖这个问题（那正是 PRD §14.4 禁止的）。

### 4.4 小屏（375pt / 320pt）最小可容纳宽度与降级规则

#### 4.4.1 各类页面的最小可容纳宽度

| 模板 | 最小可容纳宽度（**320pt 屏**） | 超窄时的降级 |
| --- | --- | --- |
| **列表页 L** | 主体内容区 ≥ **288pt**（= 320 − 左右各 16pt 内边距） | 条目行改为**两行**（标题一行 + 元信息一行） |
| **表单页 F** | label + 值 ≥ 288pt | `.lbl` 由固定 `192rpx` 改为 `width:auto; min-width:140rpx; max-width:200rpx`（P-11） |
| **详情页 T** | 明细行键值对 ≥ 288pt | 键值对改为**上下排列**（键在上、值在下） |
| **目录页 D** | 目录项（图标 + 名称 + 描述 + 箭头）≥ 288pt | 描述文字最多 2 行（`overflow:hidden` + 省略号） |
| **统计卡组**（首页三张卡） | 3 × 卡宽 ≥ 288pt → 每卡 ≥ 96pt | 数字 `64rpx`（≈25.6pt）放得下；「时间充足」4 字标签 + 内边距**极易换行** → 加 `min-width:0` + `white-space:nowrap`；若仍溢出 → 小屏改**横向滚动** |
| **横向 chip 组** | 用 `<scroll-view scroll-x>` → 无限宽 ✅ | 已合规 |
| **快捷日期组**（`.quick-dates`） | 4~5 个 chip | 🔴 **不换行 + 不可滚动 → 右侧选项被截断** → `flex-wrap:wrap` 或改 `scroll-view`（W-01） |

#### 4.4.2 溢出降级规则（**统一口径**）

| 溢出类型 | 降级规则 | 判据 |
| --- | --- | --- |
| **长文本**（物品名 / 分类名 / 标题） | `min-width:0` + `text-overflow:ellipsis` + `overflow:hidden` + `white-space:nowrap`（**单行**）<br>⚠️ **承载文字的 `flex:1` 容器必须加 `min-width:0`**（否则 flex item 不会收缩 → 撑破容器） | §6 A-26 |
| **带标记的容器**（首页 `.n-row`：名称 + 「示例」/「已停止提醒」标记） | `flex-wrap:wrap` → 标记允许换行到第二行；名称改 `flex:1 1 auto; min-width:0` | §6 A-27 |
| **大数字**（统计卡、汇总卡） | `white-space:nowrap` + `min-width:0` + 容器 `overflow:hidden` | §6 A-26 |
| **多标签容器**（`.quick-dates`、`.cat-list`） | `flex-wrap:wrap` **或** `<scroll-view scroll-x>` | §6 A-27 |
| **表格 / 图表** | 趋势图加 `min-width` + 横向滚动，或按点数**自适应抽稀** | 人工验收 |
| **键盘弹出**（表单页） | 输入框**不要**放在页面最底部；底部固定操作条用 `position:fixed` + 键盘顶起时靠 `adjust-position` | 人工验收 |

> **⚠️ 必改的两条**（体检 P-09 / W-01）：
> - `.n-row`（`pages/home/index.wxss:90-93`）：`flex-wrap:wrap` + 名称 `min-width:0; flex:1 1 auto`
> - `.quick-dates`（`pages/weight/add.wxss:43-46` / `pages/ledger/add.wxss:47-50`）：`flex-wrap:wrap`

#### 4.4.3 机型矩阵（**热区**）

| 屏宽 | 对应机型 | 热区下限（用 `px` 后） | 备注 |
| --- | --- | --- | --- |
| **320pt** | iPhone SE1 / SE5 / 5s | **44.0pt** ✅ | 用 `px` 后与 375pt 屏**完全一致** |
| 375pt | iPhone SE2 / SE3 / X / 13 mini | 44.0pt ✅ | |
| 390pt | iPhone 14 / 13 / 15 | 44.0pt ✅ | |
| 430pt | iPhone 14 Pro Max / 15 Pro Max | 44.0pt ✅ | |

> → **这是 §3.5.1 单位铁律的根本理由**：用 `px` 后，**机型矩阵全部达标**，不再需要机型相关阈值。

### 4.5 响应式判据

| # | 判据 |
| --- | --- |
| RS-1 | 承载文本的 `flex:1` 容器**必须**声明 `min-width:0` |
| RS-2 | 标记类容器（同时容纳「可省略文本」+「不可省略标记」）**必须**声明 `flex-wrap:wrap` |
| RS-3 | 多个同尺寸 chip 并排的容器**必须** `flex-wrap:wrap` **或** 位于 `<scroll-view scroll-x>` 内 |
| RS-4 | 全工程**禁止** `overflow:auto` / `overflow-y:auto` / `overflow-x:auto`（PRD §14.4）→ **从「逐页点名 7 页」改为全量扫描** |
| RS-5 | 大数字 / 统计数字容器**必须** `white-space:nowrap` + 父级 `min-width:0` |

---

## 5. 彩色模块头部规范（6 个身份色扩散后的专项）

> **背景**：用户拍板「A + B 全面版」→ **6 个工具各有一个身份色，且身份色跨页扩散到工具内页的模块头部**。
> → 模块头部会变成**彩色区域** → 本节给出**明确答案**，前端不再各写各的。
>
> **色值不在本文件**：身份色的具体值与令牌名见 [`design-tokens.md`](design-tokens.md) §10（身份色规范）。
> 本节只规定**规则**：谁能用、用在哪、怎么算对比度、和全局绿主色的层级关系。

### 5.1 层级关系（**必须给明确答案**）

> **答案：模块头部是「身份标识层」，按钮是「操作层」。两者不冲突，因为它们承载的语义不同。**

| 层级 | 元素 | 用什么 | 理由 |
| --- | --- | --- | --- |
| **L0 身份层** | 模块头部（页头条 / 工具卡图标底） | **该模块的身份色** | 「这是哪个模块」= 归属感 |
| **L1 导航层** | TabBar 选中态、返回按钮 | **全局绿主色**（`--primary`） | 「我在哪 / 怎么回去」= 全局一致 |
| **L2 操作层** | 主按钮（`.btn-primary`） | **全局绿主色**（渐变 `--primary-grad`） | ⚠️ **全站主操作永远绿** → 用户形成「绿色 = 可以点」的条件反射 |
| **L3 状态层** | 已到期 / 即将到期 / 时间充足 | **状态色三件套**（钉死不动） | ⚠️ **身份色绝不可进入这一层** |
| **L4 内容层** | 正文、标签、次级文字 | **中性文字色** | |

**三条硬规则**：
1. **身份色不改主按钮。** `.btn-primary` 全站统一绿 → 用户知道「绿色 = 可以点」。
2. **身份色不改导航。** TabBar / 返回按钮统一绿 → 用户知道「绿色 = 我在这里」。
3. **身份色只在「该模块自己的页面」里出现。** 出了模块 → 立刻回绿。

### 5.2 身份色的三个允许位置（**封闭清单**）

| # | 位置 | 用法 | 禁止 |
| --- | --- | --- | --- |
| 1 | **模块内页的页头条**（`.topbar` 的背景 / 左侧色条 / 标题旁的标识块） | 身份色**作背景**，白字 | ❌ 不得作按钮底、不得作状态底 |
| 2 | **工具箱页的工具卡图标底 + 图标** | 身份色浅底 + 身份色图标 | ❌ 不得扩散到工具卡的其他部位 |
| 3 | **页头的「身份标识块」**（一个小色块 / 一条色条） | 身份色作块 | ❌ 不得大于标题字号 |

> **身份色一律不用于正文文字**（除非该色本身 ≥ 4.5:1 且是标题级 —— 但本规范统一走「白色文字 + 身份色底」，不用身份色作文字，更安全）。

### 5.3 对比度：头部文字要在**该模块自己的身份色底**上算

> **这是本节最关键的一条。** 现有 4 道闸门对比度断言（`minicheck.js` PAIRS）算的是「令牌色 vs 白底」→ **彩色头部会全部落到断言之外**。

#### 5.3.1 头部文字规格

| 元素 | 字号/字重 | 颜色 | 对比度要求 |
| --- | --- | --- | --- |
| **头部标题**（模块名） | `--fs-h1` / 700 | **白色** | **≥ 4.5:1**（在**该模块的身份色底**上） |
| **头部副标题** | 次级字号 / 400 | **白色**（或白字 80% 透明度） | **≥ 4.5:1**（同上） |
| **头部内的次级操作**（如「设置」入口） | 次级字号 / 600 | **白色 + 1px 白色半透明描边** | 文字 ≥4.5:1，描边 ≥3:1 |

> ⚠️ **半透明白字必须合成后算**（§3.4.3）：

| 模块 | 身份色 | **纯白字** | 80% 白字（合成后） | 70% 白字（合成后） |
| --- | --- | --- | --- | --- |
| 保质期管家 | 绿 | **4.57:1** ✅ | 3.56:1 ❌ | 3.12:1 ❌ |
| 百宝箱 | 蓝 | **5.49:1** ✅ | 4.18:1 ❌ | 3.62:1 ❌ |
| 瘦了么 | 紫灰 | **6.21:1** ✅ | 4.66:1 ✅ | 4.00:1 ❌ |
| 记账 | 琥珀 | **5.02:1** ✅ | 3.86:1 ❌ | 3.35:1 ❌ |
| 待办 | 紫 | **6.37:1** ✅ | 4.76:1 ✅ | 4.06:1 ❌ |
| 开发者工具 | 青 | **4.69:1** ✅ | 3.64:1 ❌ | 3.19:1 ❌ |

> **结论（可直接落码）**：
> - **头部文字一律用纯白 `#FFFFFF`** → 6 个模块**全部 ≥ 4.5:1** ✅
> - **禁止**在头部用半透明白字（80% / 70%）→ **5 个模块会不达标**
> - **副标题若必须弱化** → 改用**纯白 + 较小字号**（弱化靠字号不靠透明度）

> ⚠️ **上表是本规范实测值**（按 §3.4.2 的「渐变取终点色」与 §3.4.3 的「alpha 合成」口径算出）。视觉侧若调整身份色值，**必须重算本表**。

#### 5.3.2 身份色作为**图形/图标**时

| 元素 | 底色 | 要求 |
| --- | --- | --- |
| 工具箱页的工具卡图标 | 该模块的**身份色浅底** | 图标色 vs 浅底 **≥ 3:1**（图形边界） |
| 头部内的纯色标识块 | 该模块的身份色**浅底** | 块 vs 页面底 ≥ 3:1 |

### 5.4 身份色不得单独承载状态语义

> **DoD 38 在彩色头部上同样成立。** 三条具体规则：

| # | 规则 | 落地 |
| --- | --- | --- |
| **CS-1** | **身份色绝不可表示任何业务状态。** 红色仍只表示「已到期」；琥珀只表示「即将到期」；绿（`--primary` 系）只表示「时间充足 / 可交互」 | 彩色头部**不得**出现状态胶囊；状态胶囊只在**内容区**出现 |
| **CS-2** | **头部里不放状态信息。** 若头部需要显示「本月 3 笔」这类数量 → 用**中性色**文字或白字，**不用**状态色 | |
| **CS-3** | **状态表达永远是「颜色 + 文字」两条线索。** 任何在彩色头部附近的状态标记，必须带**可见文字**（如「已到期」）→ 颜色只是强化，不是唯一线索 | |

> ⚠️ **具体风险点**：百宝箱「开发者工具」的身份色是青（`#4E7A8A`）→ 与 `--primary` 的绿、状态色的红/琥珀**色相都不同** ✅ → 不会撞。
> 但 **记账的身份色是琥珀（`#8A6A2F`）→ 与「即将到期」的警告色同色相！** → **必须靠形状与位置区分**：
> - 琥珀色**只出现在模块头部**（一个固定位置的色条 / 标识块）；
> - 状态琥珀**只出现在内容区的状态胶囊**（胶囊形状 + 文字）。
> - → **两者形状不同、位置不同、且都有文字** → 满足 CS-3。

### 5.5 彩色头部的结构规范

```xml
<!-- 模块内页的彩色页头（以记账为例） -->
<view class="topbar lg-topbar">
  <view class="lg-topbar-id"></view>          <!-- 身份标识块：身份色浅底 + 身份色 -->
  <view class="topbar-l">
    <view class="topbar-t">记账</view>          <!-- 白字 → 在身份色底上算对比度 -->
    <view class="topbar-s">随手记一笔…</view>  <!-- 白字 -->
  </view>
  <view class="topbar-btn">设置</view>          <!-- 白字 + 半透明白描边 -->
</view>
```

```css
/* 身份色底：整条页头铺身份色（唯一允许身份色大面积出现的位置） */
.lg-topbar{
  background:var(--accent-ledger);             /* 令牌名以视觉定稿为准 */
  padding:24rpx 32rpx calc(24rpx + env(safe-area-inset-bottom)); /* ← 安全区也要在头部 */
}
/* 身份标识块：浅底 + 身份色 */
.lg-topbar-id{
  width:56rpx; height:56rpx; border-radius:16rpx;
  background:var(--accent-bg-ledger);
  flex:0 0 auto;
}
/* 头部文字：纯白（禁止半透明） */
.lg-topbar .topbar-t{ color:#FFFFFF; }
.lg-topbar .topbar-s{ color:#FFFFFF; }
/* 头部内次级操作：白字 + 半透明白描边 */
.lg-topbar .topbar-btn{
  color:#FFFFFF;
  border:2rpx solid rgba(255,255,255,.72);       /* 描边合成后 ≥3:1 */
}
```

#### 5.5.1 各模块的头部归属

| 模块 | 哪些页用彩色头部 | 哪些页**不用**（保持中性） |
| --- | --- | --- |
| **保质期管家** | `home/index` | `add/index`、`detail/index`、`category/index`、`alert/index`、`settings/index` |
| **百宝箱** | `kit/index`（工具卡图标） | `kit/*` 的 9 个工具页（工具内部**只有一件事** → 不需要第二套颜色） |
| **瘦了么** | `weight/index` | `weight/*` 其余 6 页 |
| **记账** | `ledger/index`、`ledger/stats` | `ledger/add`、`ledger/capture`、`ledger/detail`、`ledger/settings` |
| **待办** | `todo/index` | `todo/add`、`todo/capture`、`todo/detail`、`todo/export` |
| **开发者工具** | `kit/devtool` | — |

> **规则**：**每个模块只有「模块首页」有彩色头部** → 用户进到子页就知道「我在模块内部」，回到首页才看到身份色。
> → 这也符合「身份色不外溢」的原始约束：身份色表达的是**模块归属**，不是**页面归属**。

### 5.6 彩色头部的判据

| # | 判据 |
| --- | --- |
| AC-1 | 彩色头部里的**文字颜色**必须是**纯白**（不得是半透明白 / 不得是身份色本身） |
| AC-2 | 每个模块身份色上的**纯白字对比度必须 ≥ 4.5:1** → 6 个身份色**当前全部达标**（4.57 ~ 6.37:1）；身份色值改动后**必须重算** |
| AC-3 | 彩色头部**不得出现状态色**（`--danger` / `--warn` / `--ok` 及其底色） |
| AC-4 | 身份色的**浅底**只用于图标底 / 标识块，不得用作大面积背景 |
| AC-5 | 模块身份色**只出现在该模块的模块首页**（§5.5.1 表）→ 越界使用判红 |

---

## 6. 可验收清单（新增断言）

> **⚠️ 关键纪律（README「变异检查」一节）**：
> **每条新断言必须先在旧代码上判红**（证明有区分力），改造后判绿。
> → 下表每条都标注了**「旧代码下的预期现象」**。
> → **判绿 = 没有区分力 = 这条断言是废的** → 必须改判据。

### 6.1 断言清单（**29 条**，编号 `UX-A-01` ~ `UX-A-29`）

> **编号与正文一致**：正文各条的「判据」列直接引用 `§6 A-NN` → **本表编号即正文引用编号**，不需要二次映射。
>
> **编号约定**：**`UX-A-01` ~ `UX-A-27` 为 Phase 2 已锁定的主干**（评审通过，编号不得变动）；
> **`UX-A-28` / `UX-A-29` 为 Phase 2 收尾阶段补入的两条**（见下方脚注）—— 均为**追加在末尾**，不改动既有编号 → **下游引用不会被打乱**。

| # | 断言名 | 判据（可机械执行） | 所在闸门 | **旧代码下的预期现象** |
| --- | --- | --- | --- | --- |
| **UX-A-01** | **元素级热区判定（≥44px）** | 对每个带 `bindtap`/`catchtap` 的元素 → 取其**所有 class 并集** → 若无任一 class 声明了 `height`/`min-height` ≥ **44px** → 判红<br>白名单：`mask` / `sheet-mask` / `td-mask` / `sheet` / `cap-sheet` / `voice-sheet` / `td-sheet` | `tools/minicheck.js`（升级 `tapClasses()`） | 🔴 **判红 10 处**（§3.5.2 的 H-01~H-10） |
| **UX-A-02** | **全量文本对比度扫描（4.5:1）** | 扫描 `miniprogram/**/*.wxss`：每条声明了 `color` 的规则 → 按 §3.4.1 取底色（自身 → 祖先链 → 页面底）→ 若底色是 `linear-gradient` 取**终点色**；若底色含 `alpha` 先按 §3.4.3 合成 → 对比度 < 4.5:1 且该规则**不属于 disabled 豁免名单** → 判红<br>⚠️ 底色为图片 / 元素级 `opacity` / `filter` → **放行**并登记为「需真机验」 | `minicheck.js`（扩 `PAIRS`） | 🔴 **判红 13 条规则**（§3.4.6 的 **C-01~C-13**，按「规则」计而非按「实例」计：`.lg-row-k` 出现 2 次、`.lg-hint` 2 次、`.cd-cell.disabled` 1 条规则覆盖 2 种状态）<br>📌 **实测依据**：按 §3.4.1~§3.4.3 口径重跑全量扫描 → 低于 4.5:1 的**唯一类名集合**共 12 类，其中 `.seg-item` 等 3 条为**脚本假阳性**（把 `.seg-item.on` 的底色误归给 `.seg-item`）已剔除 → 净 **C-01~C-13** |
| **UX-A-03** | **纯图标 / 纯符号可点元素必须有可访问名称** | 元素满足「带 `bindtap`/`catchtap` **且**（内含 `<image>` **或**可视文本只有 1~4 个非 CJK 符号）」→ 必须带 `aria-label` → 否则判红<br>白名单：纯遮罩 / 纯浮层容器 | `minicheck.js` | 🔴 **判红 14 处**（§3.3.1 的 #1~#14） |
| **UX-A-04** | **`<image>` 必须可被聚焦（可访问名称）** | `<image>` 若不在任何带 `aria-label` 的可点祖先内 → 必须自带 `aria-label` 或 `aria-role="img"` → 否则判红<br>⚠️ 装饰性图片（品牌 logo）同样判红 → **解法是让它落在有名称的祖先内**，不是加 `aria-hidden`（小程序不支持） | `minicheck.js` | 🔴 **判红 ~6 处**（`home/index.wxml:13` 的 `.logo`、`custom-tab-bar` 的 3 个图标等） |
| **UX-A-05** | **热区单位断言（禁 `rpx`，改 `px`）** | 扫描 `miniprogram/**/*.wxss` 的可点类规则 → 其 `height`/`min-height`/`min-width`/`width` 属性**不得**使用 `rpx` 单位 → 判红<br>⚠️ **与 UX-A-01 有先后依赖**：先做本条（改 px），再让 A-01 按 px 判 → 否则会出现「按 88rpx 判绿、按 44px 判红」的双口径 | `minicheck.js` | 🔴 **判红大量**（`app.wxss` 4 处基座 + 各页约 60~80 处） |
| **UX-A-06** | **机型矩阵热区校验** | 对 320 / 375 / 390 / 430pt 四个屏宽分别换算每个热区 → 任一屏宽下 < 44pt → 判红 | `minicheck.js` | 🔴 **判红**（320pt 下所有 `rpx` 热区）→ A-05 落地后判绿 |
| **UX-A-07** | **`<input>` / `<textarea>` 焦点样式存在** | 每个 `<input>` / `<textarea>` 必须带 `focus-class` **或** `bindfocus`；且 `focus-class` 指向的类在 WXSS 中被定义、其声明块含 `border-color`/`box-shadow`/`outline`/`background` 至少一项 → 否则判红 | `minicheck.js` | 🔴 **判红 58 处**（全部输入框） |
| **UX-A-08** | **状态分支顺序（loading → loadError → empty）** | 解析页面 WXML 顶层状态分支 → `loadError` 分支的序号必须 > `loading` 且 < 空态分支 → 否则判红<br>无 `loadError` 分支的页面不判 | `minicheck.js` | 🟢 **判绿**（现有 4 页顺序都对：todo / ledger / weight / export）→ ⚠️ **防退化断言**，不判红但必须加 |
| **UX-A-09** | **`neverUsed` 只由「数据为空」决定** | `neverUsed` 的赋值点必须与 `entries.length === 0`（或等价空判断）绑定；与读盘失败路径（`.catch` / `try-catch` / `ready` reject）绑定 → 判红 | `minicheck.js` | 🔴 **判红 2 处**（`pages/ledger/stats.js:114,126`） |
| **UX-A-10** | **分片字段必须被消费** | 页面 JS 里算出的 `hasMore`（或等价「还有更多」布尔）**必须**在对应 WXML 中出现 → 否则判红（防止「算好了但没渲染」） | `minicheck.js` | 🔴 **判红 1 处**（`pages/home/index.js` 的 `hasMore`） |
| **UX-A-11** | **统计口径调用点不得被改动** | `core.statCount(` 的调用点必须仍带**分类筛选参数**；`core.unreadAlerts()` 的调用点必须**不带**筛选参数 → 判红<br>（锁住「统计卡跟随筛选、角标不跟随」的既有约定，防止被「顺手统一」改掉） | `minicheck.js` | 🟢 **判绿**（现状正确）→ ⚠️ **防退化断言** |
| **UX-A-12** | **同页分区标题不得同名** | 同一页面内两个分区标题的 **i18n 解析值**必须不同 → 否则判红 | `minicheck.js` | 🔴 **判红 1 处**（`pages/ledger/settings.wxml:28` 与 `:39` 都引 `L.settings.dataTitle` = 「数据」） |
| **UX-A-13** | **错误态类名统一** | 错误态必须使用 `.err-card` / `.err-t` / `.err-h` / `.retry-btn`（不得再出现 `td-err-card` / `cap-err` / `voice-err` 等私有名）→ 判红 | `minicheck.js` | 🔴 **判红 8 处**（现存在 8 套不同命名） |
| **UX-A-14** | **图形边界对比度（3:1）** | 扫描所有作为「控件唯一识别线索」的描边（下划线 / 边框）：`border` / `border-bottom` / `border-top` 的颜色 vs 其底色 < 3:1 → 判红<br>白名单：装饰性边框（非控件线索） | `minicheck.js` | 🔴 **判红 2 条**（`pages/todo/index.wxss:58` 勾选框 1.72:1 + `pages/todo/index.wxss` 的 `.fav-close` 相关描边） |
| **UX-A-15** | **`<switch>` 必须有扩展热区** | 每个 `<switch>` 元素**或其祖先**必须有 ≥ 44px 的高度声明 → 否则判红 | `minicheck.js` | 🔴 **判红 6 处**（`kit/devtool` ×5 + `ledger/settings` ×1；`settings/index` 的 4 个已套 `.switch-wrap` → 达标） |
| **UX-A-16** | **动态状态元素必须有动态 `aria-label`** | 存在状态切换逻辑（录音中/识别中/识别完成 等 `state` 字段驱动）的元素 → 必须带 `aria-label="{{...}}"` 且其值来自该状态字段 → 否则判红<br>⚠️ **不用 `aria-live`**（小程序不支持） | `minicheck.js` | 🔴 **判红 1 处**（`pages/weight/voice.wxml` 的录音状态区） |
| **UX-A-17** | **纯数字可视图必须有单位说明** | 只含数字（可含小数点与负号）的可视文本容器 → 必须带 `aria-label` 且其中**含单位词** → 否则判红 | `minicheck.js` | 🔴 **判红 1 处**（`pages/weight/index.wxml` 的主体重数字） |
| **UX-A-18** | **可勾选 / 可切换控件必须有无障碍语义** | ① 勾选框类元素必须带 `aria-role="checkbox"` **且** 附近有 `.sr-only` 状态文本<br>② tab 类元素必须带 `aria-role="tab"`（容器 `tablist`）<br>③ 当前选中态必须有**非颜色线索**（加粗 / 前置 `✓` / 下划线）<br>⚠️ **不用 `aria-selected` / `aria-checked`**（小程序不支持） | `minicheck.js` | 🔴 **判红 4 处**（`todo/index` 的勾选框 + 3 个 tab；`kit/devtool` 的 12 个 tab 与 `add/index` 的 3 个 `seg-item` 等另红） |
| **UX-A-19** | **底部固定元素的安全区** | `position:fixed` 且 `bottom ≠ 0` 的规则 → 声明块必须含 `env(safe-area-inset-bottom)`<br>白名单：同时含 `top:0` 且 `bottom:0`（全屏遮罩，9 处属误报） | `minicheck.js` | 🔴 **判红 2 处**（`pages/todo/index.wxss:103` 的 `.fab` / `:113` 的 `.undo-bar`） |
| **UX-A-20** | **计算页必须有模式切换器** | `pages/kit/calc.wxml` 必须存在 ≥ 2 个带 `bindtap` 且带模式标识属性（`data-mode`）的元素 → 否则判红<br>⚠️ **不得**新增路由（PRD DoD 108 已定：模式挂在既有计算页） | `minicheck.js` | 🔴 **判红 1 处**（当前 6 模式共用一页、无页内切换器） |
| **UX-A-21** | **禁用态必须有非颜色线索** | 存在 `disabled` 属性 **或** `.off` / `.disabled` / `.quick-off` / `.voice-off` / `.lg-off` / `.td-off` 的元素 → 附近（同一父容器内）必须有：可见说明文字 / 图标变化 / 描边加粗（≥3rpx）/ 文字装饰（删除线）至少一项 → 否则判红 | `minicheck.js` | 🔴 **判红 4 处**（`.btn-ghost.off` / `.td-off` / `.quick-off` ×2 / `.voice-off`）<br>🟢 **判绿 10 处**（`disabled` 属性实例：`add/index:241,286` / `ledger/add:88` / `ledger/settings:40` / `todo/add:71` / `todo/export:26,27` / `tools/index:26` / `weight/add:72` / `weight/voice:127` —— 靠 `.btn-primary` 置灰 + 按钮文案已不同 → **属防退化断言**） |
| **UX-A-22** | **空态主图形不得用 emoji** | 空态主图形位置不得出现 emoji 码点（U+1F300–U+1FAFF / U+2600–U+27BF / U+2B00–U+2BFF）→ 判红 | `minicheck.js` | 🔴 **判红 5 处**（`kit/img:6`、`kit/collage:6,14`、`kit/photo:6`、`kit/beads:6`） |
| **UX-A-23** | **禁用在 WXML 中使用小程序不支持的 ARIA 属性** | WXML 中出现 `aria-hidden` / `aria-disabled` / `aria-selected` / `aria-live` / `aria-checked` / `aria-current` / `aria-expanded` → 判红<br>（这些属性在小程序端**不生效** → 写了就是假规范，比不写更糟） | `minicheck.js` | 🟢 **判绿**（当前 0 处）→ ⚠️ **防退化断言**，防止有人照搬 Web 规范 |

| **UX-A-24** | **底部浮层必须有 `max-height`** | 选择器名含 `sheet` 且 `position:fixed` 的规则 → 必须声明 `max-height`（≤ 85vh）→ 否则判红<br>⚠️ `pages/add/index.wxss` 的 `.sheet` 是 `position:absolute` → 需一并改为 `fixed` | `minicheck.js` | 🟢 **现状判绿**：6 个底部浮层（`add` / `ledger.add` / `ledger.capture` / `todo.capture` / `weight.add` / `weight.voice`）全部 `position:fixed` + `max-height:78vh`<br>⚠️ **判据加了 3 条防恒真自检**：扫到的 WXSS 文件数 ≥30 / 认出底部浮层 ≥6 / 认出带 `max-height` 的浮层 ≥6（**数识别到的实例，不数违规数** → 识别器坏了会自己判红）<br>⚠️ **识别口径**：① 类名含 `sheet` ② `position:fixed` ③ `bottom:0` 且**无** `top:0`（第三条排除 `.sheet-mask` 全屏遮罩 → 否则假红） |
| **UX-A-25** | **禁 `overflow:auto`（全量）** | 扫描 `miniprogram/**/*.wxss` → 出现 `overflow:auto` / `overflow-y:auto` / `overflow-x:auto` → 判红 | `minicheck.js`（**从逐页点名 7 页改为全量**） | 🟢 **现状判绿**：全工程 **37 个 WXSS、0 处** `overflow:auto/scroll`（`SA-08` 已把 `add/index.wxss` 的 `.sheet.voice{ overflow-y:auto }` 删掉）<br>⚠️ **必须剥注释**：WXSS 里有 **10 处注释**写着「不许加 `overflow-y:auto`」→ 那是**规范说明**不是代码 → 不剥会把 10 处注释当 10 处违规（假红）<br>⚠️ **判据自检**：除「违规数为 0」外，另加 3 条 —— WXSS 文件数 ≥30 / 解析出的规则数 ≥300 / **注释里确有 ≥5 处 `overflow:auto` 字样**（第三条专门检验「剥注释」这条口径真的生效了 → 注释被删光时也会判红，不会假绿） |
| **UX-A-26** | **文本承载型 `flex:1` 必须有 `min-width:0`** | 规则声明了 `flex:1`（或 `flex:1 1 auto`）**且** 该容器内含文本子元素 → 必须同时声明 `min-width:0` → 否则判红 | `minicheck.js` | 🔴 **判红 49 处**（脚本实测：全工程 `flex:1` 且容器**直接承载数据插值**、同时缺 `min-width:0` 的规则共 **49** 条；其中真正会被长文本撑破的是「名称/标题/数值」类容器，如 `pages/home/index.wxss:88` 的 `.left`、`:18` 的 `.title`、`pages/category/index.wxss:7` 的 `.left`、`pages/alert/index.wxss:12` 的 `.left`、`pages/settings/index.wxss:11` 的 `.lbl`、`pages/weight/detail.wxss:12` 的 `.detail-val`、`pages/todo/detail.wxss:16` 的 `.td-v` 等） |
| **UX-A-27** | **标记类 / 多标签容器必须可换行** | ① 同时容纳「可省略文本」+「不可省略标记」的容器必须声明 `flex-wrap:wrap`<br>② 多个同尺寸 chip 并排的容器必须 `flex-wrap:wrap` **或** 位于 `<scroll-view scroll-x>` 内 → 否则判红 | `minicheck.js` | 🔴 **判红 4 处**（`pages/home/index.wxss:90` 的 `.n-row`（名称 + 「示例」/「已停止提醒」双标记）+ `pages/weight/add.wxss:43` 与 `pages/ledger/add.wxss:47` 的 `.quick-dates`（4~5 个 `.qdate` 且**不换行、不可滚动** → 右侧选项被截断）+ `pages/category/index.wxss:9` 的 `.n-row`（同款双标记）） |
| **UX-A-28** | **日历「不可选」状态必须有非颜色线索** | `pages/add/index.wxml` 的日历格子 class 含 `disabled` → 该格的样式规则**不得只靠 `opacity` 表达不可选**；必须同时具备：置灰描边（≥3:1）/ 前置符号（`—`）/ `aria-label` 内说明「不可选」**至少一项**<br>⚠️ 同理适用于翻页按钮的 `.cal-nav.off`（到边界）<br>⚠️ **必须与 `.cd-cell.out`（非本月但可选）区分开** —— 两者不可只靠深浅区分 | `minicheck.js` | 🔴 **判红 2 处**（`pages/add/index.wxss:116` 的 `.cd-cell.disabled`（`opacity:.28` → 合成后 **1.45:1**，无非颜色线索）+ `:99` 的 `.cal-nav.off`（`opacity:.3` → **1.70:1**，仅图标变淡）） |
| **UX-A-29** | **`ready.then` 链必须有 `.catch`** | 扫描 `miniprogram/**/*.js`：每一处 `globalData.ready.then(` → **同一语句内**必须出现 `.catch(` → 否则判红<br>白名单：`app.js` 源头那 1 处（由 §2.5 的根治方案在源头兜底） | `minicheck.js` | 🔴 **判红 10 处**（实测：`add/index:121` / `alert/index:45,53` / `category/index:33,41` / `detail/index:50,58` / `home/index:81` / `settings/index:59,67`；原 `tools/index:43,52` 已随 P7 退役消失〔② 复核 2026-11-15〕） |

> **📌 追加两条的来由（Phase 2 收尾）**
>
> | 新编号 | 为什么补 | 依据 |
> | --- | --- | --- |
> | **UX-A-28** | 主理人实测确认 `utils/calendar.js` 的 `monthCells()` 里 `disabled` 已扩为「**年份越界 ∪ 未来规则**」（CR-016）→ **越界补位格也属不可选**。而 UI 上这类格**只靠 `opacity:.28` 变淡**表达 → 合成后仅 1.45:1，且**没有任何非颜色线索** → 违反 DoD 38 | §2.6 的 **B-13** + §3.4.6 的 **C-13** |
> | **UX-A-29** | §2.1 的**判据 D-5**（「每一处 `globalData.ready.then(` 同一语句内必须有 `.catch(`」）原本只有正文判据、**没有编号** → 补上编号，否则 Phase 3 实现时会漏 | §2.1 的 D-5 + 实测 12 处无 catch |


### 6.2 需要新增/修改的 L2 冒烟检查（`tools/l2-smoke.js`）

| # | 检查项 | 怎么验 | 旧代码下的预期现象 |
| --- | --- | --- | --- |
| **UX-L2-01** | **无障碍访问模式遍历** | 开发者工具「设置 → 扩展设置 → 模拟器插件 → 无障碍访问模式 0.0.2」→ 遍历 4 类页面各 1 页 → 断言：可访问名称非空 / 焦点环可见 / tab 语义正确 | 🔴 **判红**（当前无任何可访问名称、零焦点环） |
| **UX-L2-02** | **底部固定元素不被遮挡** | 打开 `todo/index` → 触发撤销条 → 断言撤销按钮可点 | 🔴 **判红**（Home Indicator 遮挡） |
| **UX-L2-03** | **浮层主按钮可达** | 打开 `add/index` 的语音浮层 → 断言「确认」按钮在可视区内 | 🔴 **判红**（iPhone SE 模拟下按钮出屏） |

### 6.3 需要补进 L3 真机验收清单（`docs/testing/L3真机验收清单.md`）的项（**静态不可验**）

> **新增编号 L3-23 ~ L3-30**（接在体检报告建议的 L3-16~L3-22 之后）。
>
> ⚠️ **编号对照（2026-11-02 核对 L3 清单现稿）**：L3-23 ~ L3-30 是本规范提出时的**建议编号**，L3 清单未采用这套编号。其中 L3-28（长浮层可达性）已收录为 L3 清单基线表 **#16** 与 **§20 的 L65-1 ~ L65-3**（另含安全区两项）；其余 7 项（L3-23 ~ L3-27、L3-29、L3-30）在 L3 清单中**未见收录**（关键词「彩色 / 读屏 / VoiceOver / 无障碍访问模式 / 聚焦隔离 / 身份色」均 0 命中）——是否补录由 L3 清单责任方定，本规范不代改。

| # | 验收项 | 怎么验 | 相关 |
| --- | --- | --- | --- |
| **L3-23** | **彩色模块头部对比度** | 6 个模块首页各看一眼 → 标题/副标题在**该模块身份色底**上清晰可读（≥4.5:1）；**特别看「记账」的琥珀色**（与「即将到期」警告色同色相 → 确认没混淆） | §5.3 / §5.4 |
| **L3-24** | **彩色头部不承载状态** | 在彩色头部附近找状态标记 → 确认状态只出现在内容区，且状态标记**带文字** | CS-1~CS-3 |
| **L3-25** | **读屏走查（VoiceOver / TalkBack）** | 逐页滑动 → 首页铃铛、返回按钮、待办勾选框、tab 切换器 → 断言听到正确名称与状态；**所有 58 个输入框聚焦时有可见焦点环** | §3.2 / §3.3 |
| **L3-26** | **无障碍访问模式全量走查** | 开发者工具插件走完 35 页 → 无「未命名元素」 | §3.8 |
| **L3-27** | **窄屏热区实测** | **320pt 屏**量 `.search-clear` / `.link` / `.sw` / `.name-in` 四个代表元素的实际 pt → 全部 ≥44pt | §3.5 |
| **L3-28** | **长浮层可达性** | iPhone SE（568pt）：`add/index` 语音浮层 / `todo/capture` 核对浮层 / `ledger/capture` 核对浮层 → 核对清单可完整滚动且「确认」按钮可点 | §4.3 |
| **L3-29** | **浮层聚焦隔离** | 打开浮层 → 确认底层内容**不再被聚焦**（若仍被聚焦 → 记录为已知限制并登记进 `docs/requirements/handoff.md`〔原 `docs/现状梳理.md`〕§3.4） | §3.7.3 |
| **L3-30** | **日历不可选格可辨识** | 打开 `pages/add` 的日历浮层 → ① 翻到 **1900-01** 与 **9999-12** → 断言越界补位格**明显不可选**（有描边 / `—`，不只是变淡）；② 翻到未来日期（生产 / 开封目标）→ 断言未来格不可选且与「非本月但可选」的格子**能区分**；③ 翻页到边界 → 断言翻页按钮除变淡外另有线索 | §2.6 B-13 / §3.4.6 C-13 / §6.1 UX-A-28 |

### 6.4 「已有闸门守着」vs「本轮新增」

| 类别 | 内容 | 本轮动作 |
| --- | --- | --- |
| ✅ **已有闸门守着**（改完即受保护） | ① 提醒档位 `split("\|").includes()`<br>② 语音五类结果<br>③ 写盘失败不谎报成功（DoD 19/60）<br>④ 首页四分叉空态（DoD 55）<br>⑤ 提醒中心三原因空态（DoD 18/44）<br>⑥ 跳 TabBar 页必须 `wx.switchTab`<br>⑦ 占位工具不可点 / 不可设为默认（DoD 66）<br>⑧ §8.2 三方对账<br>⑨ 第四闸钉住的 4 项「有意分歧」<br>⑩ 埋点载荷与字段名白名单 | **不改**，只在本规范里引用 |
| 🔴 **本轮新增断言**（原来没有，改完会退化） | **UX-A-01 ~ UX-A-29**（**29 条**）→ 逐条对应 §6.1：<br>**热区与尺寸** ① A-01 元素级热区 ≥44px / ② A-05 热区单位禁 `rpx` / ③ A-06 机型矩阵热区 / ④ A-15 `<switch>` 须有扩展热区<br>**对比度** ⑤ A-02 全量文本对比度 4.5:1 / ⑥ A-14 图形边界 3:1<br>**无障碍** ⑦ A-03 纯图标可点元素须有可访问名称 / ⑧ A-04 `<image>` 须可聚焦 / ⑨ A-07 输入框焦点样式存在 / ⑩ A-16 动态状态元素须有动态 `aria-label` / ⑪ A-17 纯数字须带单位说明 / ⑫ A-18 勾选框与 tab 须有无障碍语义 / ⑬ A-23 禁用小程序不支持的 ARIA 属性<br>**状态覆盖** ⑭ A-08 状态分支顺序 / ⑮ A-09 `neverUsed` 只由「数据为空」决定 / ⑯ A-10 分片字段必须被消费 / ⑰ A-11 统计口径调用点不得被改动 / ⑱ A-12 同页分区标题不得同名 / ⑲ A-13 错误态类名统一 / ⑳ A-29 `ready.then` 链须有 `.catch`<br>**响应式与安全区** ㉑ A-19 底部固定元素的安全区 / ㉒ A-24 底部浮层必须有 `max-height` / ㉓ A-25 禁 `overflow:auto`（全量）/ ㉔ A-26 文本承载型 `flex:1` 须有 `min-width:0` / ㉕ A-27 标记类与多标签容器须可换行<br>**交互与 IA** ㉖ A-20 计算页须有模式切换器 / ㉗ A-21 禁用态须有非颜色线索 / ㉘ A-22 空态主图形不得用 emoji / ㉙ A-28 日历「不可选」须有非颜色线索 | **必须全部落地** |
| 🟡 **需真机验**（静态闸门放行） | 图片背景上的文字 / 元素级 `opacity` / `filter` / 彩色头部实际渲染 / 读屏实际表现 / 浮层聚焦隔离 / 日历不可选格的实际渲染 | §6.3 的 L3-23~L3-30 |

---

## 7. 施工顺序与依赖

> **顺序铁律：先加断言，再改实现。** 否则改完无法证明改对了。

| 步 | 内容 | 依赖 | 验收（**编号见 §6.1**） |
| --- | --- | --- | --- |
| **S0** | **令牌化（B1）** —— 纯重构、零行为变更、视觉零变化 | ❌ 不依赖视觉方向 | 视觉 diff = 0 |
| **S1** | **热区单位改 `px`**（§3.5.1 规范 R-0）+ 补 §3.5.2 的 **21 处**热区声明（A 组 10 + B 组 5 + C 组 2 + D 组 4） | 必须在 S0 之后（否则和构建期展开打架） | **UX-A-05**（单位禁 `rpx`）/ **UX-A-01**（元素级 ≥44px）/ **UX-A-06**（320~430pt 机型矩阵）/ **UX-A-15**（`<switch>` 扩展热区）判绿 |
| **S2** | **安全区 + 浮层 `max-height`**（§4.2.2 的 SA-01~SA-08 + §4.3 统一 `78vh`） | 无 | **UX-A-19**（`position:fixed` 且 `bottom ≠ 0` 须含 `env()`）/ **UX-A-24**（底部浮层须有 `max-height`）判绿<br>⚠️ **已知残留**：§4.3 方案③「分页 / 折叠」未落地 → 浮层内容过长仍会被裁切 → 真机项 = L3 清单基线表 #16 与 §20 的 **L65-1 ~ L65-3**（即 §6.3 L3-28 在 L3 清单中的实际编号） |
| **S3** | **读盘失败三页修复**（§2.4 A-02 / A-03 / A-04）+ §2.5 的 `app.js` 源头兜底 + 12 处 `ready.then` 补 `.catch` | 无 | **UX-A-09**（`neverUsed` 只由「数据为空」决定）/ **UX-A-13**（错误态类名统一为 `.err-card` / `.err-t` / `.err-h` / `.retry-btn`）/ **UX-A-29**（`ready.then` 链须有 `.catch`，实测判红 12 处）判绿 |
| **S4** | **对比度全修**（§3.4.6 的 **C-01~C-13**，含 TabBar 图标 2.25:1、4 个置灰色、日历不可选格 1.45:1）+ 同步 PRD §8.1 + `minicheck` PAIRS + DoD 59 受管矩阵 | S0（色值已是令牌） | **UX-A-02**（全量文本 4.5:1）/ **UX-A-14**（图形边界 3:1）判绿<br>（`UX-A-21` 同步判绿：置灰/禁用态须有非颜色线索；`UX-A-28` 同步判绿：日历不可选格须有非颜色线索） |
| **S5** | **无障碍**：焦点环（§3.2 的 58 个输入框）+ 可访问名称（§3.3.1 的 26 项 + §3.3.2 的 `<image>`）+ `.sr-only`（§3.3.3 的 5 处）+ tab/checkbox 语义（§3.3.5） | 无 | **UX-A-07**（焦点样式存在）/ **UX-A-03**（纯图标可点元素须有名称）/ **UX-A-04**（`<image>` 须可聚焦）/ **UX-A-16**（动态 `aria-label`）/ **UX-A-17**（纯数字须带单位）/ **UX-A-18**（勾选框与 tab 语义）/ **UX-A-23**（禁不支持的 ARIA 属性）判绿 |
| **S6** | **彩色模块头部**（§5 全部规则）+ 头部对比度重算（§5.3.1 表） | 依赖视觉侧的 6 个身份色定稿 | **UX-A-02** 判绿（**头部身份色底必须纳入祖先底色链扫描**）+ §5.6 的 **AC-1~AC-5** + L3-23 |
| **S7** | **IA 微调**：计算页模式切换器（§2.4 E-05）、分片反馈条（A-06）、分类空态（A-05）、三口径小字（A-07）、编辑提示（B-07）、禁用态线索（E-06）、emoji 空态图标（E-07） | 无 | **UX-A-20**（计算页模式切换器）/ **UX-A-10**（`hasMore` 被消费）/ **UX-A-21**（禁用态非颜色线索）/ **UX-A-22**（禁 emoji）判绿 + 人工走查 |
| **S8** | **响应式**：`.n-row` / `.quick-dates`（§4.4.2）/ `.lbl` / 文本承载型 `flex:1` 的 `min-width:0` / 全量禁 `overflow:auto` | 无 | **UX-A-26**（`min-width:0`）/ **UX-A-27**（`flex-wrap`）/ **UX-A-25**（禁 `overflow:auto`）判绿 |
| **S9** | **L2 冒烟 + L3 清单补齐**（§6.2 的 UX-L2-01~03 + §6.3 的 L3-23~L3-30） | S1~S8 | 真机验收 |

> ⚠️ **S1 与 UX-A-01 有先后依赖**：先做 S1（把热区尺寸从 `rpx` 改成 `px`），再让 **UX-A-01** 按 px 判定 → 否则会出现「按 88rpx 判绿、按 44px 判红」的双口径。（`UX-A-05` 自身的判据里也写明了这条依赖。）
> ⚠️ **S4 与视觉重设计分账**：S4 是「**把不合格的灰换成已达标的灰**」，属**修正**不属重设计 → 可与视觉定稿**并行**，但**动色值** → 必须同步 PRD §8.1 + PAIRS + 受管矩阵。
> ⚠️ **S6 必须等视觉侧定稿**：身份色值变了 → §5.3.1 的表必须重算。

> **📌 编号锁定说明**：**`UX-A-01` ~ `UX-A-27` 为 Phase 2 评审已锁定的主干**，下游（Phase 3 的 `tools/minicheck.js` 实现、§7 的验收列）**按此编号引用，不得变动**。
> **`UX-A-28` / `UX-A-29` 为收尾阶段追加**（见 §6.1 末尾的「追加两条的来由」）→ **只追加在末尾，不重排既有编号**，因此**已按 27 条建立的引用不会被打乱**。

---

## 8. 附录

### 8.1 术语

| 术语 | 含义 |
| --- | --- |
| **祖先底色链** | 从文字元素向上遍历 WXML 父元素，取**第一个**声明了背景色的祖先；到 `page` 都没有则取页面底色（§3.4.1） |
| **渐变终点色** | `linear-gradient(a,b)` 的底色按 **`b`** 计算（最不利端，§3.4.2） |
| **alpha 合成** | 半透明底色先与下层实色合成出实色再算对比度：`C = α·C_fg + (1−α)·C_bg`（§3.4.3） |
| **元素级热区判定** | 看**元素上所有 class 的并集**是否有任一 class 声明了 ≥44px 的高度（§3.5.2） |
| **热区单位铁律** | 热区尺寸属性一律用 `px`（与机型无关），不用 `rpx`（§3.5.1） |
| **三字段互斥** | `loading` / `loadError` / `empty`（或 `neverUsed`）任一时刻只允许一个为真（§2.1 判据 D-1） |
| **空态分叉** | 按「**为什么没有数据**」分叉，而不是按「有没有数据」（§2.3） |
| **身份色** | 6 个模块各自的归属色，只在模块首页头部 + 工具箱图标底出现（§5） |
| **能落地必做层** | 小程序**确实支持**的 ARIA / 焦点 / 名称能力（§3.1） |
| **平台限制层** | 官方列出但小程序**不支持**的能力（§3.6），只能给替代方案 |

### 8.2 判据速查（**写代码时对照**）

| 场景 | 查哪条 |
| --- | --- |
| 我要写一个列表页 | §1.3 模板 L + §2.2 契约 + §2.3.1 分叉矩阵 |
| 我要写一个表单页 | §1.3 模板 F + §3.2.1 焦点环 + §3.3.6 `aria-label` |
| 我要加一个可点元素 | §3.5 热区 + §3.3.1 可访问名称 + §3.7 焦点顺序 |
| 我要加一个输入框 | §3.2.1 焦点环规格 + §3.2.2 判据 F-1~F-5 + §3.3.6 `aria-label` |
| 我要加一个底部浮层 | §4.2.2 统一模板 + §4.3 `max-height` |
| 我要加一个固定底栏 | §4.2.1 安全区 + §4.2.3 判据 |
| 我要算对比度 | §3.4（底色 / 渐变 / 覆盖层 / 不覆盖） + §3.4.5 阈值 |
| 我要改一个颜色 | §3.4.6 清单 + **同步 PRD §8.1 + PAIRS + 受管矩阵** |
| 我要给头部上身份色 | §5.2 允许位置 + §5.3 对比度 + §5.4 状态隔离 |
| 我要加一条断言 | §6.1 格式（判据 + 闸门 + **旧代码预期现象**） |

### 8.3 与其他文件的关系

| 文件 | 关系 |
| --- | --- |
| `docs/requirements/expiry/prd.md`（原 `docs/PRD.md`） | **唯一事实源**。本规范与 PRD 冲突 → 以 PRD 为准，并**同步修 PRD**（本规范涉及的 PRD 落点：§14.5 热区单位、§8.1 令牌表、DoD 59 受管矩阵） |
| [`../history/reviews/2026-10-28-体验体检报告.md`](../history/reviews/2026-10-28-体验体检报告.md)（原 `docs/design/02-体验体检报告.md`） | 本规范的**来源**（问题清单与论证）；本文件是它的**施工化转化** → **不重复论证** |
| [`design-tokens.md`](design-tokens.md)（合并自原 `docs/design/03-视觉定稿规范.md` 与 `docs/requirements/optimize/设计系统-暖纸调性.md`） | **视觉侧**（令牌值 / 色值表 / 字阶 / 间距 / 圆角 / 阴影 / 组件视觉）→ 本文件凡涉及颜色只写**语义**（「用哪个令牌」），具体值以 design-tokens 为准 |
| [`../history/snapshots/2026-10-29-施工地图.md`](../history/snapshots/2026-10-29-施工地图.md)（原 `docs/design/00-施工地图.md`，历史快照） | 令牌化（B1）的执行地图 → 本规范 S0 步引用 |
| `docs/testing/L3真机验收清单.md`（原 `docs/L3真机验收清单.md`） | §6.3 的 8 条建议项需补进该文件（实际收录情况见 §6.3「编号对照」） |
| `docs/requirements/handoff.md`（原 `docs/现状梳理.md`） | §3.7.3 与 §2.4 A-07 的「已知限制 / 有意分歧」需登记进 §3.4 |
| `tools/minicheck.js` | 第四闸 → §6.1 的 **29 条**断言落地处 |
| `tools/selfcheck.js` | §8.2 三方对账 → S4 改色值时需同步 |
| `tools/l2-smoke.js` | §6.2 的 3 条 L2 检查落地处 |

### 8.4 本规范**没有**覆盖的内容（**明确边界，避免越界**）

| 内容 | 归属 |
| --- | --- |
| 令牌值、色值表、字阶、间距、圆角、阴影、组件视觉 | [`design-tokens.md`](design-tokens.md) |
| 令牌化（B1）的执行脚本与映射表 | `../history/snapshots/2026-10-29-施工地图.md`（历史快照）+ `tools/tokenize.py` |
| 闸门断言的**代码实现** | Phase 3（`tools/minicheck.js`）—— 本规范只给**判据** |
| 具体路由与 `app.json` 顺序 | 不改（PRD §4.1 已定，第四闸钉住） |
| 业务逻辑（三态判定 / 提醒档位 / 语音解析） | **不改**（PRD 已定，有闸门） |
| 埋点事件与字段 | 不改（DoD 35 / 102 有闸门） |

---

## 9. 交付说明

| 项 | 说明 |
| --- | --- |
| **交付物** | `docs/requirements/project/prototypes/ux-spec.md`（本文件，唯一；原 `docs/design/03-体验规范.md`） |
| **结论性质** | 全部基于**静态审计 + 脚本实测**；标注「需真机验」的项见 §6.3 |
| **给 Phase 3 的交付** | ① §6.1 的 **29 条新断言**（判据 + 闸门 + 旧代码预期现象）<br>② §6.2 的 **3 条 L2 检查**<br>③ §6.3 的 **8 条 L3 真机项**（L3-23~L3-30）<br>④ §2.3.1 的**空态分叉矩阵**（逐页 → 类名 → 文案 → 判据）<br>⑤ §3.3 的 **可访问名称逐元素清单**（26 个纯图标 + 5 处 `.sr-only`）<br>⑥ §3.5.2 的 **21 处热区逐条清单**<br>⑦ §5 的**彩色头部完整规则**（含 6 身份色的实测对比度表）<br>⑧ §7 的 **S0~S9 施工顺序 + 依赖**（含「先加断言、再改实现」纪律） |
| **可直接复用的现成范式** | ① 读盘失败错误态：`pages/weight/index.wxml:16-19`<br>② 底部浮层安全写法：`pages/add/index.wxss:89-93`<br>③ 热区扩展容器：`pages/settings/index.wxss:25`（**仅 settings 页有效**）<br>④ 首页四分叉空态：`pages/home/index.js:176-196`<br>⑤ 提醒中心三原因空态：`pages/alert/index.js:100-113`<br>⑥ 底部固定条安全区写法：`pages/ledger/add.wxss:86-91`<br>⑦ 分段控件 tab 形态：`pages/kit/devtool.wxml:5-8` |
| **与视觉侧的接口** | §5 的**身份色令牌名**（`--accent-*` / `--accent-bg-*`）以视觉定稿为准；§5.3.1 的对比度表**在身份色值变动后必须重算** |

---

## C-014 / 2026-11-06-3 导航、设置与连续操作增量契约

本节为当前体验规范的追加契约，不改前文供 `minicheck.js` 解析的锚定段落，也不改变既有业务规则。

### 单返回与来源恢复

- 记账录入、设置中心、统计/业务设置子页各只保留一个返回动作；移除重复的“总览/首页”同义按钮。
- 进入设置时保存真实来源 view、来源分组、筛选/月份/分页和滚动位置。中心返回来源；子页先回中心对应分组，再由中心返回来源。
- 保存成功、取消、遮罩关闭、Escape/系统返回按各自既有落点处理；返回动作不得静默跳到保质期或固定首页。
- 通过设置入口进入的页面必须在当前展示入口中可见来源恢复反馈；静态路由存在不能替代实际操作证据。

### 记账备注弹窗

- 仅ledger录入“加备注”改用弹窗；待办、瘦了么既有备注保持原规则，保质期仍不开放备注。
- 375/390 画布弹窗左右16px，最大宽360px；textarea约112px，可多行；计数为 `N/50`。
- 打开时复制当前表单备注到临时值，完成才把临时值写回表单草稿。取消、遮罩、Escape/系统返回不写入，并将焦点归还“加备注”入口；保存账目仍由原表单完成。
- 输入中的键盘与弹窗动作区不能遮挡；超出50字按既有限制反馈，不能截断后伪装已完成。

### 底部按钮居中

- 待办新增页保存按钮和待办主页新建按钮共用底栏几何：容器左右16px；子按钮 `margin:0`、`width:100%`、`box-sizing:border-box`、最小高度48px。
- 文字中心与按钮盒中心均须对齐；项目主按钮受管高度56px继续有效。撤销条/安全区仍按已有动态高度规则留出空间。
- 该契约只修正布局偏移，不新增操作或改变业务状态。

### 保质期定向检查

七个既有功能继续沿用当前需求与状态口径，按入口、完成/取消、来源恢复、筛选后空态、读盘失败、长内容和入口可发现性逐页核对。全库空与筛选空必须分开；删除/编辑导致当前筛选失效时给出合法恢复出口；提醒队列空不得推断所有物品均有效；统一数据设置覆盖既有模块范围并清理失效详情/草稿状态。没有新增业务能力或新提醒入口。

本版真实交互与视觉均 **NOT-VERIFIED**；未取得当前截图或实际点击证据。静态规范检查不能代替375/390画布下的焦点、弹窗、底栏、安全区及来源恢复走查。
