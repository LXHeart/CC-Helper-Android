# -*- coding: utf-8 -*-
"""第十二批：落地第九轮 技术官（3🔴+3🟠+2🟡）+ 交互师（2🟠+5🟡）的报告。

原型 12 处：5 处描边色提到 ≥3:1、输入框焦点环、置灰色、daysParts 年份写法、详情页标记。
PRD 14 处：隐私四环节改写（buttonId / 覆盖式注册 / 注册位置）、DoD 52、§14.4 滚动容器与废弃类名、
  §14.5 L3 清单与 npm 构建产物、§8.2 描边色与输入框规格、§11 描边与置灰豁免、
  §3.1/DoD 41 建议文案逐字、详情页标记、§16.2 新增 #21、新增 DoD 59。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PROTO = os.path.join(ROOT, "prototype", "index.html")
PRD = os.path.join(ROOT, "docs", "PRD.md")

PROTO_REPS = [
    # ① 新增描边 token（≥3:1，作为控件识别线索的边界）
    (
        r"""  --line:#EEF2EF; --line-2:#E6ECE8;""",
        r"""  --line:#EEF2EF; --line-2:#E6ECE8;
  /* ⚠️ **输入控件边界专用 token**（白底 3.03:1，WCAG 1.4.11 非文本对比度 ≥3:1）：
     输入框/下划线是「用户只能靠它认出这是个可输入的东西」的唯一线索，必须 ≥3:1；
     纯装饰性分隔线（行分割线、Tab 上边框、pill 计数描边）不在此列 —— 那些控件本身有文字标签。 */
  --line-input:#7D9B8B;""",
    ),
    # ② 虚线 chip / 分类选择：1.85 → 3.05
    (
        r""".chip.dashed{border:1.5px dashed #9FC8B2;""",
        r""".chip.dashed{border:1.5px dashed #7E9A8C;""",
    ),
    (
        r""".cselect.dashed{border:1.5px dashed #9FC8B2;""",
        r""".cselect.dashed{border:1.5px dashed #7E9A8C;""",
    ),
    # ③ 危险按钮描边：1.44 → 3.14
    (
        r"""  border:1px solid #F3CFCA;background:#fff;color:var(--danger);""",
        r"""  border:1px solid #D4786B;background:#fff;color:var(--danger);""",
    ),
    # ④ 空态 CTA / 次级按钮描边：1.28 → 3.03
    (
        r"""  border:1px solid #DDE6E0;background:#fff;color:var(--primary-deep);font-family:inherit;font-size:14px;""",
        r"""  border:1px solid #7D9B8B;background:#fff;color:var(--primary-deep);font-family:inherit;font-size:14px;""",
    ),
    # ⑤ 弹窗输入框描边：1.20 → 3.03
    (
        r""".modal input{width:100%;border:1px solid var(--line-2);border-radius:12px;padding:12px 14px;font-size:15px;font-family:inherit;outline:none;margin-bottom:16px}""",
        r""".modal input{width:100%;border:1px solid var(--line-input);border-radius:12px;padding:12px 14px;font-size:15px;font-family:inherit;outline:none;margin-bottom:16px}""",
    ),
    # ⑥ 主表单下划线：1.13 → 3.03（空输入框的唯一识别线索）
    (
        r""".row{padding:15px 18px;border-bottom:1px solid var(--line);display:flex;align-items:center;gap:12px}""",
        r""".row{padding:15px 18px;border-bottom:1px solid var(--line-input);display:flex;align-items:center;gap:12px}""",
    ),
    # ⑦ 主表单焦点环（原来 outline:none 且主表单零 :focus 规则）
    (
        r""".row .val input::placeholder{color:#67756D}""",
        r""".row .val input::placeholder{color:#67756D}
/* ⚠️ **焦点必须可见**：`outline:none` 抹掉了浏览器默认焦点环，
   必须有等价的 `:focus` 补偿 —— 否则移动端用户不知道该点哪，外接键盘/低视力用户完全无法定位焦点。
   PRD §8.2 承诺「聚焦时主色边框 + 2px 外发光」，这里落地为 2px 主色 outline + 2px 偏移。 */
.row .val input:focus{outline:2px solid var(--primary);outline-offset:2px;border-radius:6px}""",
    ),
    # ⑧ 弹窗输入框焦点环
    (
        r""".modal input:focus{border-color:var(--primary)}""",
        r""".modal input:focus{border-color:var(--primary);outline:2px solid var(--primary);outline-offset:1px}""",
    ),
    # ⑨ 日历置灰色 1.46 → 1.85（disabled 豁免，但可辨性优先）
    (
        r""".cd-cell.dis{color:#CBD5CF;cursor:not-allowed}""",
        r""".cd-cell.dis{color:#B4C2BA;cursor:not-allowed}""",
    ),
    # ⑩ daysParts：≥365 写法与列表卡一致（PRD §6.3：详情大数字 X年Y天 / 副标题 X 年 Y 天）
    (
        r"""  if (d >= 365){ const y = Math.floor(d/365), r = d % 365; return { num:String(y), unit: r ? ("年 "+r+" 天") : "年" }; }""",
        r"""  if (d >= 365){ const y = Math.floor(d/365), r = d % 365; return { num:String(y), unit: r ? ("年"+r+"天") : "年" }; }""",
    ),
    # ⑪ 详情页补标记（示例 / 已停止提醒 / 已处理）
    (
        r"""      <p style="font-size:13px;color:var(--text-sub);margin:0">${escapeHTML(it.catName)}</p>
    </div>""",
        r"""      <p style="font-size:13px;color:var(--text-sub);margin:0">${escapeHTML(it.catName)}</p>
      <div class="metaline">
        ${it.demo ? '<span class="tagmark">示例</span>' : ""}
        ${it.ackAt && !it.handledAt ? '<span class="tagmark">已停止提醒</span>' : ""}
        ${it.handledAt ? '<span class="badge handled">已处理</span>' : ""}
      </div>
    </div>""",
    ),
    # ⑫ 标记行样式
    (
        r""".emptytxt{text-align:center;color:var(--text-sub);font-size:14px;padding:40px 20px}""",
        r""".metaline{margin-top:8px;display:flex;gap:8px;flex-wrap:wrap;align-items:center}
.emptytxt{text-align:center;color:var(--text-sub);font-size:14px;padding:40px 20px}""",
    ),
]

PRD_REPS = [
    # P1 §14.3 隐私四环节：buttonId / 覆盖式注册 / 注册位置纠正
    (
        r"""- ⚠️ **`wx.onNeedPrivacyAuthorization` 的四个环节，缺一个就静默失效**（本节是实现者照抄清单）：
  1. **注册**：`App.onLaunch` 里**一次性**注册 `wx.onNeedPrivacyAuthorization(cb)`
     （小程序要求在 `onLaunch` 注册，**不能在页面里注册**）。
  2. **回调参数**：回调**第一个参数是 resolve 函数**（不是事件对象）—— 必须**主动调用**
     `resolve({ event: 'agree' })` 或 `resolve({ event: 'disagree' })`；**不调用则授权弹窗永远挂着**。
  3. **同意按钮**：按钮写 `open-type="agreePrivacyAuthorization"` + `bindagreeprivacyauthorization`
     （**全小写、无横线**）。
  4. **基础库 ≥ 2.32.3** + **后台指引已过审**；否则 `wx.requirePrivacyAuthorize` 直接 reject。""",
        r"""- ⚠️ **`wx.onNeedPrivacyAuthorization` 的五个环节，缺一个就静默失效**（本节是实现者照抄清单）：
  1. **注册**：`wx.onNeedPrivacyAuthorization(cb)`。
     ⚠️ **它是「覆盖式注册」** —— 官方原文：「若重复注册监听，则**只有最后一次注册会生效**」。
     → 因此**必须保证全局只注册一次**（建议放在 `App.onLaunch`）。
     ⚠️ **早前版本写的「小程序要求在 `onLaunch` 注册，不能在页面里注册」是错误表述** ——
     官方文档**没有**这个要求，官方示例就是在 `page.js` 的 `onLoad` 里注册的（demo2 / demo4 演示多页面注册）。
     真正的约束不是「只能在 onLaunch」，而是「**只能有一次有效注册**」。
  2. **回调参数**：回调**第一个参数是 resolve 函数**（不是事件对象）—— 必须**主动调用**
     `resolve({ buttonId: 'agree-btn', event: 'agree' })` 或 `resolve({ event: 'disagree' })`；
     **不调用则授权弹窗永远挂着**（官方原文：注册了监听就**一定要**调用 resolve）。
  3. **`buttonId` 在 agree 时必填**（官方「resolve 接口参数」表：`buttonId | string | 是 | 同意授权按钮的id（**仅 event=agree 时必填**）」）：
     基础库会**检查对应的同意按钮是否被点击过**，没点过就拒绝。
     ⚠️ 早前版本写的是 `resolve({ event: 'agree' })`（**缺 buttonId**）—— 照此实现，用户点了同意**导出依然失败**
     （`wx.setClipboardData` fail，errno 112），症状是「用户明明点了同意还是不让导出」，极难归因。
     `disagree` 分支**不带** `buttonId`（官方示例即如此），两条必须分开写。
  4. **同意按钮**：按钮写 `open-type="agreePrivacyAuthorization"` + `bindagreeprivacyauthorization`
     （**全小写、无横线**），且**必须有 `id="agree-btn"`** —— `buttonId` 传的就是它。
     官方提示：**要在 `bindagreeprivacyauthorization` 事件触发后再调用 resolve**。
  5. **基础库 ≥ 2.32.3** + **后台指引已过审**；否则 `wx.requirePrivacyAuthorize` 直接 reject。
  - **可选**：弹窗曝光时先调 `resolve({ event: 'exposureAuthorization' })` 告知平台（官方支持）。
  > 💡 **本产品其实可以不注册这个监听**：官方明确「如果能保证在调用隐私接口之前，用户已经轻触过了
  > `<button open-type="agreePrivacyAuthorization">` 按钮，那就不需要 `wx.onNeedPrivacyAuthorization`」。
  > v1.0 的导出是**用户主动点按钮**触发的 → **方案 A（按钮直接带 `open-type="agreePrivacyAuthorization"` + `id="agree-btn"`）更简单**，
  > 不必弹自定义隐私弹窗。**方案 B**（自定义弹窗 + `onNeedPrivacyAuthorization`）留作 v1.1 需要自定义措辞时再用。
  > 两条路的硬要求相同：`id="agree-btn"` + `open-type` + `bindagreeprivacyauthorization` + 后台指引已声明「剪切板」。""",
    ),
    # P2 DoD 52 改写
    (
        r"""52. **隐私链路可实现且因果不写反**（§14.3 / §11）：PRD 必须写清 `wx.onNeedPrivacyAuthorization` 的**四个环节** ——
    ① 在 **`App.onLaunch`** 里**一次性**注册；② 回调**第一个参数是 resolve 函数**，必须**主动调用**
    `resolve({ event: 'agree' })` / `resolve({ event: 'disagree' })`；③ 同意按钮写
    `open-type="agreePrivacyAuthorization"` + `bindagreeprivacyauthorization`（**全小写、无横线**）；
    ④ **基础库 ≥ 2.32.3** 且**后台《小程序用户隐私保护指引》已提交并审核通过**（且**声明「剪切板」**）。""",
        r"""52. **隐私链路可实现且因果不写反**（§14.3 / §11）：PRD 必须写清隐私授权链路的**五个环节** ——
    ① 注册 `wx.onNeedPrivacyAuthorization(cb)`，并写明它是**覆盖式注册**（重复注册只有最后一次生效 → **全局只注册一次**；
    **不得写「必须在 onLaunch、不能在页面注册」这种编造的硬约束**）；
    ② 回调**第一个参数是 resolve 函数**，必须**主动调用**；
    ③ **agree 分支必须带 `buttonId`**：`resolve({ buttonId: 'agree-btn', event: 'agree' })`
       （官方标注 `buttonId` 在 agree 时**必填**，基础库会校验同意按钮是否被点击过），
       **disagree 分支不带** `buttonId`：`resolve({ event: 'disagree' })` —— **两条必须分开写**；
    ④ 同意按钮写 `open-type="agreePrivacyAuthorization"` + `bindagreeprivacyauthorization`（**全小写、无横线**）**且必须有 `id="agree-btn"`**；
    ⑤ **基础库 ≥ 2.32.3** 且**后台《小程序用户隐私保护指引》已提交并审核通过**（且**声明「剪切板」**）。""",
    ),
    # P3 §14.4 补「整页滚动模型变了」
    (
        r"""| `position: sticky` / `backdrop-filter` / flex `gap` / `aspect-ratio` / `:hover` | WXSS 支持度与浏览器不同 | **逐项实测**，不支持的改用等效写法 |""",
        r"""| `position: sticky` / `backdrop-filter` / flex `gap` / `aspect-ratio` / `:hover` | WXSS 支持度与浏览器不同 | **逐项实测**，不支持的改用等效写法 |
| **内嵌滚动容器 + sticky 顶栏 + 横向滚动 chips** | 小程序是**页面级滚动**（`page` 容器），**没有** H5 那种内部滚动层 | ⚠️ **这是布局级返工，不是样式微调**：原型 `.viewport{overflow-y:auto}` + 顶栏 `position:sticky` **依附于该容器** —— 照搬会让内容区变成固定高度不滚动、sticky 顶栏失去吸附参照。<br>做法：顶栏改 `position: fixed`（或用原生 navigationBar）并给内容加 `padding-top`；分类 chips 的横向滚动改 `<scroll-view scroll-x>`；**不要在 WXML 里写 `overflow:auto` 造滚动层** |""",
    ),
    # P4 §14.4 废弃类名
    (
        r"""| `.modal input:focus` / `.cal-cell:hover` | WXSS `:focus` 支持度**需实测**；移动端无 hover 态 | 逐项实测，不支持则改用组件 focus 态 class |""",
        r"""| `.modal input:focus` / `.cd-cell:hover` | WXSS `:focus` 支持度**需实测**；移动端无 hover 态 | 逐项实测，不支持则改用组件 focus 态 class。<br>⚠️ **类名必须与原型一致**：日历格是 **`.cd-cell`**（不是 `.cal-cell` —— 那是第八轮修掉的脱钩旧名，见 DoD 48） |""",
    ),
    # P5 §14.4 分片渲染判据 + getWindowInfo 门槛
    (
        r"""| `innerHTML = ...` 整页渲染 | 无 DOM、无 `innerHTML` | 改为 WXML + `setData`；**单次 `setData` ≤ 1024kB**，长列表分片渲染 |""",
        r"""| `innerHTML = ...` 整页渲染 | 无 DOM、无 `innerHTML` | 改为 WXML + `setData`；**单次 `setData` ≤ 1024kB**，长列表分片渲染。<br>**分片的可执行判据**：用页面 `onReachBottom` 追加，首屏 **N=20**、每片 **N=20**；**不要一次性 `setData` 1000 条**（1024kB 是硬上限，但 1000 条会卡渲染线程）；1000 件时首页只渲染前 N 条 + 显示总件数 |""",
    ),
    (
        r"""| CSS `vh` / `vw` | **不可用** | 改 `wx.getWindowInfo()` 的 `windowHeight/windowWidth` 或 rpx |""",
        r"""| CSS `vh` / `vw` | **不可用** | 改 `wx.getWindowInfo()` 的 `windowHeight/windowWidth` 或 rpx（`wx.getWindowInfo` 需**基础库 ≥ 2.20.1**；§11 的 2.32.3 已覆盖，**别把 §11 门槛下调**） |""",
    ),
    # P6 §14.5 L3 清单（原来指向不存在的「§13 的人工验收项」）
    (
        r"""| **L3 真机** | 写盘失败、订阅消息、iOS 推送降级、**隐私授权弹窗（`onNeedPrivacyAuthorization` 四环节）**、真机布局与安全区 | **人工验收 + 真机**（DoD 30/32/33/34 已列入人工白名单） | 见 §13 的人工验收项 |""",
        r"""| **L3 真机** | 写盘失败、订阅消息、iOS 推送降级、**隐私授权弹窗**、真机布局与安全区 | **人工验收 + 真机** | 见下方 **L3 清单** |""",
    ),
    (
        r"""| **L4 文档自检** | PRD 自身的口径一致性（隐私声明内容与实际出网一致、北极星分母两处逐字一致、§14.3 四环节写全、§14.5 工具选型与 npm 前置） | **读 PRD 文本断言**（`tools/selfcheck.js` 里的文档类断言），无需运行任何代码 | DoD 50/52/53/56 |""",
        r"""| **L4 文档自检** | PRD 自身的口径一致性（隐私声明内容与实际出网一致、北极星分母两处逐字一致、§14.3 环节写全、§14.5 工具选型与 npm 前置、描边色与焦点规格） | **读 PRD 文本断言**（`tools/selfcheck.js` 里的文档类断言），无需运行任何代码 | DoD 50/52/53/56/59 |

**L3 真机清单**（**这 7 条只能人工验**，§13 里没有任何地方列出它 —— 早前版本此处写「见 §13 的人工验收项」，
而 §13 **没有**这份清单，指向空气 = 零对策）：

| # | 验收项 | 怎么验 | 相关 DoD |
| --- | --- | --- | --- |
| 1 | **写盘失败** | 把存储写满 / 断网后保存 → 提示「保存失败，请重试」、停留当前页、表单不清空、无「已保存」 | DoD 19 |
| 2 | **隐私授权 · 同意路径** | 后台指引已声明「剪切板」→ 点导出 → 同意 → `wx.setClipboardData` 成功（**带 `buttonId`**） | DoD 52 / 21 |
| 3 | **隐私授权 · 拒绝路径** | 同样流程点拒绝 → 隐私接口 fail，界面给出可理解的兜底（不静默卡死） | DoD 52 |
| 4 | **订阅授权弹窗** | v1.1 接订阅消息后：必须由用户点击直接触发 | DoD 33 |
| 5 | **iOS 推送降级** | iOS 上订阅消息不保证准点 → 应用内提醒仍可用 | DoD 33 |
| 6 | **布局与安全区** | iOS 14+ / Android 9+ 各一台：底部 Home Indicator 不遮挡 TabBar 与 FAB | DoD 34 |
| 7 | **剪贴板导出真机** | 真机导出 → 粘贴到聊天 → 内容完整、字段齐全 | DoD 21 / 22 |""",
    ),
    # P7 §14.5 npm 三步：构建产物
    (
        r"""> ⚠️ **在源码里直接 `require('node_modules/xxx')` 会让线上包报错** —— 只能 require `miniprogram_npm/` 下的产物。""",
        r"""> ⚠️ **在源码里直接 `require('node_modules/xxx')` 会让线上包报错** —— 只能 require `miniprogram_npm/` 下的产物。
> ⚠️ **`miniprogram_npm/` 是构建产物，不是源码**：`packNpmManually: true` 时**不会自动生成**。
> → **每次拉取代码 / 切分支 / CI 构建后都必须重跑第③步**，否则线上包因模块缺失而**白屏**；
> `.gitignore` 需含 `miniprogram_npm/`（除非团队约定把它提交进仓库）。""",
    ),
    # P8 §11 无障碍：描边 ≥3:1 + 置灰豁免
    (
        r"""| 无障碍 | 可点击区域**热区** ≥ 44×44；正文对比度 ≥ 4.5:1；支持系统字体放大；状态不只靠颜色区分（同时有文字）<br>""",
        r"""| 无障碍 | 可点击区域**热区** ≥ 44×44；正文对比度 ≥ 4.5:1；**作为控件唯一识别线索的边界（描边 / 下划线）≥ 3:1**（WCAG 1.4.11 非文本对比度）；**禁用 / 置灰态豁免对比度要求**（WCAG 1.4.3 明文豁免 disabled 控件），但必须提供**非颜色线索**（不可点、无下划线等）；**焦点必须可见**（不得只写 `outline:none` 而不给 `:focus` 补偿）；支持系统字体放大；状态不只靠颜色区分（同时有文字）<br>""",
    ),
    # P9 §8.2 输入框规格拆分 + 焦点
    (
        r"""| 输入框 | 无边框，下划线式，聚焦时主色边框 + 2px 外发光 |""",
        r"""| 输入框（主表单） | 无边框，下划线式；下划线 **`#7D9B8B`（白底 3.03:1** —— 它是空输入框**唯一**的识别线索，必须 ≥3:1）；**聚焦时必须有可见焦点环**：`outline: 2px solid 主色` + 2px 偏移（**不得只写 `outline:none` 而不给补偿**） |
| 输入框（弹窗） | 1px 描边 **`#7D9B8B`（3.03:1）**，聚焦时描边转主色**并**加可见焦点环 |""",
    ),
    # P10 §8.2 次级 / 危险按钮描边
    (
        r"""| 次级按钮 | 高 44px，圆角 999，白底 + 1px 描边 #DDE6E0，文字 #2F7350 |
| 危险按钮 | 同次级，文字 #C0392B，描边 #F3CFCA |""",
        r"""| 次级按钮 | 高 44px，圆角 999，白底 + 1px 描边 **#7D9B8B**（白底 **3.03:1**），文字 #2F7350 |
| 危险按钮 | 同次级，文字 #C0392B，描边 **#D4786B**（白底 **3.14:1**） |""",
    ),
    # P11 §8.2 对比度表补描边色审计
    (
        r"""| **统计卡 0 值数字**（中性灰 `#5E6E65`） | **4.68 / 4.87 / 4.74**（已到期 / 即将到期 / 时间充足卡底） | 虚线标记描边 #7E9A8C on 白底 | 3.05 |""",
        r"""| **统计卡 0 值数字**（中性灰 `#5E6E65`） | **4.68 / 4.87 / 4.74**（已到期 / 即将到期 / 时间充足卡底） | 虚线标记描边 #7E9A8C on 白底 | 3.05 |

> **描边色也进对比度审计**（第九轮补 —— 描边**从未**被纳入上表的 29 项）：
> WCAG 1.4.11 要求**作为控件识别线索的边界 ≥ 3:1**，而 9 处描边实测低于 3:1（最低 1.13，几乎不可见）：
>
> | 描边 | 原值 | 原对比度 | 新值 | 新对比度 |
> | --- | --- | --- | --- | --- |
> | 虚线 chip / 分类选择（`.chip.dashed` / `.cselect.dashed`） | `#9FC8B2` | 1.85 | `#7E9A8C` | **3.05** |
> | 危险按钮描边（`.btn-ghost`） | `#F3CFCA` | 1.44 | `#D4786B` | **3.14** |
> | 空态 CTA / 次级按钮描边 | `#DDE6E0` | 1.28 | `#7D9B8B` | **3.03** |
> | 弹窗输入框描边 | `#E6ECE8` | 1.20 | `#7D9B8B` | **3.03** |
> | 表单输入框下划线 | `#EEF2EF` | 1.13 | `#7D9B8B` | **3.03** |
>
> ⚠️ **判断口径**：这条边界是不是「用户**只能**靠它认出这是个可点 / 可输入的东西」？
> 是 → ≥3:1；否（控件本身有文字标签，边框纯装饰）→ 豁免。
> 故**行分割线、Tab 上边框、pill 计数描边**（`--line` / `--line-2`）不在受管表内。""",
    ),
    # P12 §8.2 详情页标记
    (
        r"""| 状态胶囊 | 12px 字，圆角 999，内边距 4px 12px |""",
        r"""| 状态胶囊 | 12px 字，圆角 999，内边距 4px 12px |
| 详情页标记 | 物品名下方必须显示 **示例 / 已停止提醒 / 已处理** 三类标记（复用列表卡的 `.tagmark` / `.badge.handled`）。<br>⚠️ 缺了它，用户点进详情只看到正常倒计时 + 绿色「编辑物品」+ 红色「删除物品」，**看不出这件物品已被归档或已静音**（首页看得到、详情页看不到 = 同一事实两个界面两个说法） |""",
    ),
    # P13 §3.1 建议文案逐字对齐实现
    (
        r"""    **预填上次的分类**，保质期旁显示来源可见的建议「上次用：6 个月（点击采用）」；页面提供「完成并返回首页」出口。""",
        r"""    **预填上次的分类**，保质期旁显示来源可见的建议「上次用（牛奶）：6 个月 · 3 天前（点击采用）」
    （**含来源分类名 + 来源物品名 + 距今天数 + 单位**；超过 30 天不再展示）；页面提供「完成并返回首页」出口。""",
    ),
    (
        r"""    **保质期输入框为空**，旁显示来源可见的建议「上次用：6 个月（点击采用）」，**点击才填入、不得自动写入**；""",
        r"""    **保质期输入框为空**，旁显示来源可见的建议「上次用（牛奶）：6 个月 · 3 天前（点击采用）」
    （**含来源分类名 + 来源物品名 + 距今天数 + 单位**），**点击才填入、不得自动写入**；""",
    ),
    (
        r"""    保存后不跳回首页；**分类可预填**（猜错代价小）；**保质期不预填默认值**，改为来源可见的「上次用：6 个月（点击采用）」建议 ——
    盲填进输入框的默认值用户分不清是系统猜的，会直接采纳，到期日算错比不录入更糟（§16.1 已裁决「不提供保质期默认值」）""",
        r"""    保存后不跳回首页；**分类可预填**（猜错代价小）；**保质期不预填默认值**，改为来源可见的「上次用（牛奶）：6 个月 · 3 天前（点击采用）」建议 ——
    盲填进输入框的默认值用户分不清是系统猜的，会直接采纳，到期日算错比不录入更糟（§16.1 已裁决「不提供保质期默认值」）""",
    ),
    # P14 §16.2 新增 #21
    (
        r"""20. ~~「名称最近使用 / 输入历史」成本多高、收益多高？~~ → **已决：v1.0 不做**。""",
        r"""20. ~~「名称最近使用 / 输入历史」成本多高、收益多高？~~ → **已决：v1.0 不做**。
21. 详情页要不要给「**恢复提醒**」入口？（第九轮交互师提出）→ **v1.0 不做**：v1.0 的「先别提醒」是**可撤销**的（提醒中心有「恢复提醒」分区），
    详情页再加一个入口属重复；等 v1.1 决定是否把提醒中心并入详情页时再统一处理。**v1.0 详情页只补标记（示例 / 已停止提醒 / 已处理）**。""",
    ),
    # P15 新增 DoD 59
    (
        r"""58. **损坏重置不得静默复位用户的隐私选择**（§7.5 / §5.7）：""",
        r"""59. **描边色与焦点可见性**（§8.2 / §11）：
    ① **作为控件唯一识别线索的边界（描边 / 下划线）≥ 3:1**（白底实测），受管色值至少包括：
    `#7E9A8C`（虚线 chip / 分类选择）、`#D4786B`（危险按钮）、`#7D9B8B`（次级按钮 / 空态 CTA / 弹窗输入框 / 表单下划线）；
    ② **主表单必须有可见焦点环**（`.row .val input:focus` 声明 `outline:`），**且不得存在没有 `:focus` 补偿的裸 `outline:none`**；
    ③ PRD §14.4 的迁移清单**不得再出现已废弃的 `.cal-cell`**（正确名是 `.cd-cell`，DoD 48）。
    > ⚠️ 这三条在第九轮之前**零自动覆盖**：把 `.chip.dashed` 描边改成 `#E6ECE8`、把 `.btn-ghost` 描边改成 `#FFFFFF`、
    > 或者删掉 `:focus` 规则，自检与变异检查**全部照绿**。
58. **损坏重置不得静默复位用户的隐私选择**（§7.5 / §5.7）：""",
    ),
]


def apply(target, reps):
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    misses = []
    for old, new in reps:
        c = src.count(old)
        if c != 1:
            misses.append((c, old[:70]))
    if misses:
        for c, o in misses:
            sys.stderr.write("MISS(%d): %s\n" % (c, o))
        sys.exit(1)
    for old, new in reps:
        src = src.replace(old, new, 1)
    with io.open(target, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK: %d reps -> %s" % (len(reps), target))


if __name__ == "__main__":
    apply(PROTO, PROTO_REPS)
    apply(PRD, PRD_REPS)
