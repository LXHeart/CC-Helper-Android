# -*- coding: utf-8 -*-
"""第十一批：落地第九轮架构师报告（3🔴 + 5🟠 + 3🟡）。

原型 3 处：
  P1 🔴 存储损坏重置时 `fresh` 只有 7 个键，漏了 analytics/continuousMode/lastCategory/lastShelfByCat
       → 用户「关闭埋点」的选择被静默复位为开启（track() 的门是 `DB.analytics === false`，undefined ≠ false）
       → **一次存储损坏 = 用户在不知情下重新开始上报**。修法：加「偏好影子键」，
       主键写坏时从影子键恢复用户的 5 个选择；根对象键集合补齐到 §7.5 的 11 键。
  P2 🟡 导出注释写「7 键」，实际 8 键（漏 analytics）。
  P3 🟠 有效路径 load() 补 lastCategory/lastShelfByCat，使根对象键集合恒为 11 键。

PRD 11 处：§7.3 lastShelfByCat 结构 / §7.5 根对象契约+影子键 / §5.6 三层口径 F 定义 /
  §7.4 角标 notify 门槛 / invalid 排序 ×3 / §5.7 迁移表 11 类+补 3 个设置键 /
  §5.5 continuousMode 行+提醒开关措辞 / O5 三处已否决旧设计 / §7.4「两个位图」+invalid 成因 /
  §14.5 给 DoD 52–58 分层 / 新增 DoD 58。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PROTO = os.path.join(ROOT, "prototype", "index.html")
PRD = os.path.join(ROOT, "docs", "PRD.md")

PROTO_REPS = [
    # P1-a：save() 写偏好影子键
    (
        r"""function save(db){
  DB = db;
  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); return true; }""",
        r"""function save(db){
  DB = db;
  // ⚠️ **偏好影子键**（PRD §7.5）：主键整份写坏时，用户的关键选择（**尤其「关闭埋点」**）
  //   不该跟着一起作废。只存 5 个标量，体积可忽略；主键损坏 → 从影子键恢复 → 隐私选择不丢。
  //   没有它：一次存储损坏 = 用户在不知情下重新开始上报（`DB.analytics === false` 的门，undefined ≠ false → 继续上报）。
  try{ localStorage.setItem(LS_KEY + "_prefs", JSON.stringify({
    analytics: db.analytics !== false,
    continuousMode: db.continuousMode !== false,
    notify: db.notify !== false,
    dnd: !!db.dnd,
    threshold: db.threshold
  })); }catch(e){}
  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); return true; }""",
    ),
    # P1-b：load() 损坏路径从影子键恢复 + 补齐 11 键
    (
        r"""  const fresh = {
    schemaVersion: DEFAULTS.schemaVersion,
    threshold: DEFAULTS.threshold,
    notify: DEFAULTS.notify,
    dnd: DEFAULTS.dnd,
    deviceId: newDeviceId(),
    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),
    items: []
  };""",
        r"""  // ⚠️ **恢复用户的关键选择**（PRD §7.5 / DoD 58）—— 主键坏了不等于用户的选择作废。
  //   尤其 `analytics`：它是隐私开关，静默复位为「开启」= 用户在不知情下重新开始上报。
  let prefs = {};
  try{ prefs = JSON.parse(localStorage.getItem(LS_KEY + "_prefs") || "{}") || {}; }catch(e){}
  const fresh = {
    schemaVersion: DEFAULTS.schemaVersion,
    threshold: prefs.threshold !== undefined ? prefs.threshold : DEFAULTS.threshold,
    notify: prefs.notify !== undefined ? prefs.notify : DEFAULTS.notify,
    dnd: prefs.dnd !== undefined ? prefs.dnd : DEFAULTS.dnd,
    analytics: prefs.analytics !== undefined ? prefs.analytics : DEFAULTS.analytics,
    continuousMode: prefs.continuousMode !== undefined ? prefs.continuousMode : DEFAULTS.continuousMode,
    lastCategory: null,
    lastShelfByCat: {},
    deviceId: newDeviceId(),
    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),
    items: []
  };""",
    ),
    # P3：有效路径补 lastCategory / lastShelfByCat（键集合恒为 11 键）
    (
        r"""    const db = Object.assign({}, DEFAULTS, parsed, {
      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),
      items: parsed.items
    });""",
        r"""    const db = Object.assign({}, DEFAULTS, parsed, {
      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),
      items: parsed.items,
      // ⚠️ 这两个是**设备状态**、不在 DEFAULTS 里 → 不显式补齐就会缺键（§7.5 要求根对象恒为 11 键）
      lastCategory: parsed.lastCategory !== undefined ? parsed.lastCategory : null,
      lastShelfByCat: (parsed.lastShelfByCat && typeof parsed.lastShelfByCat === "object") ? parsed.lastShelfByCat : {}
    });""",
    ),
    # P2：导出注释 7 键 → 8 键
    (
        r""" * 导出产物（PRD §5.7 / §7.3）：顶层键集合**恰好**是
 * {schemaVersion, exportedAt, threshold, notify, dnd, categories, items}，与本地存储同构 → 可直接回导。""",
        r""" * 导出产物（PRD §5.7 / §7.3）：顶层键集合**恰好**是 8 键
 * {schemaVersion, exportedAt, threshold, notify, dnd, analytics, categories, items}，与本地存储同构 → 可直接回导。
 * ⚠️ 别把 `analytics` 漏掉（DoD 43）：漏了 → 备份恢复会把用户关闭的「使用数据」静默复位为开启。""",
    ),
]

PRD_REPS = [
    # B1 §7.3 lastShelfByCat 结构
    (
        r"""| lastShelfByCat | object | **按分类**记忆的上次保质期 `{ [分类ID]: { v: 数值, u: 单位 } }`（**只做来源可见的建议，不自动写入**，且**必须取自同一分类** —— 取全局最近一次会跨分类给错建议，§3.1 / §16.1 / DoD 49）。属**设备状态**，不进导出 |""",
        r"""| lastShelfByCat | object | **按分类**记忆的上次保质期 `{ [分类ID]: { v: 数值, u: 单位, name: 来源物品名, at: 记录时间戳 } }`（**只做来源可见的建议，不自动写入**，且**必须取自同一分类** —— 取全局最近一次会跨分类给错建议，§3.1 / §16.1 / DoD 49）。属**设备状态**，不进导出。<br>⚠️ **`name` / `at` 是「来源可见」三要素的一部分**（来源物品名 + 距今天数 + 单位）：缺了就只剩一个孤零零的数字，用户无从判断该不该采用 —— 而「来源可见」正是 §16.1「不提供保质期默认值」那条防线的后半段（只给数字 = 变相给默认值）。<br>⚠️ `name` 是**用户自填字符串**：**只落本地、不进导出、不进任何上报字段**（§12 字段白名单硬约束） |""",
    ),
    # B2 §7.5 根对象契约 + 影子键
    (
        r"""- v1.0 用 `wx.setStorage` 存**单 key**（key 名建议 `shelf-life-manager-v1`）的**整个根对象**
  `{schemaVersion, threshold, notify, dnd, analytics, categories, items, deviceId, lastCategory, lastShelfByCat}`，""",
        r"""- v1.0 用 `wx.setStorage` 存**主 key**（key 名建议 `shelf-life-manager-v1`）的**整个根对象**（**恰好 11 键**）
  `{schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, deviceId, lastCategory, lastShelfByCat}`，""",
    ),
    (
        r"""  上述索引在内存中通过 `Array.sort` / `filter` 实现，**无需真实建索引**。""",
        r"""  上述索引在内存中通过 `Array.sort` / `filter` 实现，**无需真实建索引**。
  > ⚠️ **根对象键集合必须恒为 11 键** —— 缺键不是「少存了点东西」，而是**开关被静默复位**：
  > 最典型的是 `analytics`（漏了 → `DB.analytics` 为 undefined → `track()` 的门 `=== false` 不成立 → **继续上报**，
  > 用户关闭埋点的选择在一次存储损坏后被静默作废）。`continuousMode` 同理（漏了 → 连续录入模式被静默关掉）。
  > **实现口径**：读取路径用 `Object.assign({}, DEFAULTS, parsed, {...})` 补齐；重置路径必须**显式列出全部 11 键**（DoD 58）。
  - **偏好影子键**（`shelf-life-manager-v1_prefs`）：另存 5 个标量
    `{analytics, continuousMode, notify, dnd, threshold}`，**每次 save 都同步写**。
    用途只有一个：**主键整份损坏时，从影子键恢复用户的关键选择** ——
    否则「关闭埋点」会随主键一起消失，用户在不知情下重新开始上报（隐私问题，不是体验问题）。
    影子键**不进导出**（导出侧靠 `analytics` 字段，DoD 43）、**不是数据模型的一部分**、可随时丢弃。""",
    ),
    # B3 §5.6 三层口径
    (
        r"""- **三者的真实关系**（设 `G` = 全局「已到期 ∪ 即将到期」且未归档的物品数，`A` = 其中已被用户「先别提醒」的物品数，
  `S` = 当前分类筛选内的同口径物品数，`F` = 筛选外的待处理件数 = `G − S`）：
  - **铃铛角标 = 提醒中心待处理条目数 = `G − A`**（恒等，同一集合）；
  - **统计卡 = `S`**；
  - **统计卡 − 提醒中心 = `A − F`**：
    - 筛选为「全部」（`F = 0`）→ 差值 = **A**（统计卡更大，差值就是已知晓数）；
    - 筛选为某一分类 → 差值 = **A − 其他分类待处理数**，**方向不定**。""",
        r"""- **三者的真实关系**（设 `G` = 全局「已到期 ∪ 即将到期」且未归档的物品数，`A` = 其中已被用户「先别提醒」的物品数，
  `S` = 当前分类筛选内的同口径物品数，`F` = **筛选外的全部**「已到期 ∪ 即将到期」件数（**含已被「先别提醒」的**）= `G − S`）：
  - **铃铛角标 = 提醒中心待处理条目数 = `G − A`**（恒等，同一集合）；
  - **统计卡 = `S`**；
  - **统计卡 − 提醒中心 = `A − F`**（推导：`S − (G − A) = A − (G − S)`）：
    - 筛选为「全部」（`F = 0`）→ 差值 = **A**（统计卡更大，差值就是已知晓数）；
    - 筛选为某一分类 → 差值 = **`A − (G − S)`**，**方向不定**。
  > ⚠️ **`F` 必须是「筛选外的全部临期/过期件数」，不能写成「筛选外的待处理（未 ack）件数」** ——
  > 两者相差恰好一个 `A`，用错会让 `A − F` 变成另一个数，
  > 于是「统计卡 − 提醒中心 = A − F」这条等式**在字面上成立、在算术上不成立**（实测：G=2、A=2、筛食品 → S=1、提醒中心=0、F=1，
  > 差值 1 = `A − F` ✓；但按括号里的「其他分类待处理数」=0 去读，会得到 `A − 0 = 2` ✗）。
  > 同理，**「待处理」这个词全篇只指「未 ack 的待办」**（角标 / 提醒中心口径），
  > 而 `F` 涉及的是**含 ack 的全部件数** —— 引用这两个符号时必须带上限定词。""",
    ),
    # B4 §7.4 角标 notify 门槛
    (
        r"""- **未读角标口径** = 状态非「时间充足」且非「日期无效」且非「已处理」+ 已到提醒档位 + **该物品尚未被「先别提醒」（`ackAt` 为空）**。""",
        r"""- **未读角标口径** = **提醒总开关开启** + 状态非「时间充足」且非「日期无效」且非「已处理」+ 已到提醒档位 + **该物品尚未被「先别提醒」（`ackAt` 为空）**。
  > ⚠️ **「提醒总开关开启」是前提条件，不能漏** —— 提醒总开关关闭时角标**归零**（§5.6 方案 B），
  > 而下一条「`alerted` 与提醒开关无关（关闭时仍记录）」只保证**重新开启不会补发历史提示**，
  > **不保证关闭时角标还有数**。两句话挨着放，最容易被读成后者推翻了前者。""",
    ),
    # B5 invalid 排序 ×3
    (
        r"""> 不计入任何统计卡、不参与排序、不进提醒中心、详情页显示「日期无效」（§7.1 派生字段）。""",
        r"""> 不计入任何统计卡、**在首页列表中排在全部有效物品之后**、不进提醒中心、详情页显示「日期无效」（§7.1 派生字段）。
  > ⚠️ **不要说「不参与排序」** —— 实现是**排末位**（`rank = {…, invalid: 3}`），不是剔除出列表。
  > 差别对用户是实质性的：「被排除」= 看不见；「排末位」= 看得见但排在最后。""",
    ),
    (
        r"""  - `invalid`：`effectiveExpiryDate` 为 `null`（到期日超出可表示范围）→ **不计入任何统计卡、不参与排序、不进提醒中心**，详情页显示「日期无效」。""",
        r"""  - `invalid`：`effectiveExpiryDate` 为 `null`（到期日超出可表示范围，**或生产组 / 开封组两组皆空**）→ **不计入任何统计卡、在首页列表中排在全部有效物品之后、不进提醒中心**，详情页显示「日期无效」。""",
    ),
    (
        r"""| status | `remainingDays` 与阈值比较得出；**`effectiveExpiryDate` 为 `null` → `invalid`**（不计入任何统计卡、不参与排序、不进提醒中心，详情页显示「日期无效」） |""",
        r"""| status | `remainingDays` 与阈值比较得出；**`effectiveExpiryDate` 为 `null` → `invalid`**（不计入任何统计卡、**在首页列表中排在全部有效物品之后**、不进提醒中心，详情页显示「日期无效」） |""",
    ),
    # B6 §5.7 迁移表
    (
        r"""- **v1 → v2 迁移规则**（结构改过 **8 类**，版本号必须同步 bump —— **不 bump，迁移脚本就是死代码**，""",
        r"""- **v1 → v2 迁移规则**（结构改过 **11 类**，版本号必须同步 bump —— **不 bump，迁移脚本就是死代码**，""",
    ),
    (
        r"""  | — | 根对象 `deviceId` | 新增，缺省首次启动生成的本地随机标识 |""",
        r"""  | — | 根对象 `deviceId` | 新增，缺省首次启动生成的本地随机标识 |
  | — | 根对象 `continuousMode` | 新增，缺省 `true`（连续录入模式默认开，§3.1 / §7.3） |
  | — | 根对象 `lastCategory` | 新增，缺省 `null`（连续录入的分类预填来源，§3.1 / §7.3） |
  | — | 根对象 `lastShelfByCat` | 新增，缺省 `{}`（按分类记忆的保质期建议来源，§3.1 / §7.3；**不得放进 DEFAULTS** —— 那是共享对象引用，会被写入路径就地改掉） |""",
    ),
    # B7 §5.5 表：continuousMode 行 + 提醒开关措辞统一
    (
        r"""| 提醒 | 即将到期提醒 | 开关 | 开 | 关闭后不生成任何提醒 |""",
        r"""| 提醒 | 即将到期提醒 | 开关 | 开 | 关闭后**不弹提示、角标归零、提醒中心显示「已关闭到期提醒」**（§5.6 方案 B）；**统计卡不受影响**（关提醒 ≠ 免打扰） |""",
    ),
    (
        r"""| 隐私 | 使用数据 | 开关 | 开 | 关闭后**不再上报任何功能使用统计**（§12），不影响其他功能；埋点透明度的唯一实质手段。""",
        r"""| 录入 | 连续录入模式 | 开关 | 开 | 保存后**不跳回首页**、停留在添加页并预填上次的分类；保质期**只给来源可见的建议、不自动填**（§3.1 / §7.3 / DoD 41 / DoD 49） |
| 隐私 | 使用数据 | 开关 | 开 | 关闭后**不再上报任何功能使用统计**（§12），不影响其他功能；埋点透明度的唯一实质手段。""",
    ),
    # B8 O5：三处已否决的旧设计
    (
        r"""| S4 | 新开封一瓶精华，想记录开封后 12 个月期限 | 添加页 → 展开「添加开封日期和最佳使用期」→ 保存（到期日自动取更早者） |""",
        r"""| S4 | 新开封一瓶精华，想记录开封后 12 个月期限 | 添加页 → **切换到「按开封日期」** → 保存（到期日自动取更早者） |""",
    ),
    (
        r"""│  + 添加开封日期和最佳使用期（选填）│""",
        r"""│  + 开封日期和开封后期限（选填）│""",
    ),
    (
        r"""  A[读取生产日期 + 保质期（v1.0 必填）] --> B[到期日 = 日历加法]""",
        r"""  A[读取生产日期 + 保质期（或开封组，两组至少一组）] --> B[到期日 = 日历加法]""",
    ),
    # B9 §7.4「两个位图」+ invalid 成因
    (
        r"""**不做独立提醒表**——在 item 上挂两个位图字符串即可，省掉一张表和一次关联查询。""",
        r"""**不做独立提醒表**——在 item 上挂 3 个字段即可（`alerted` 位图串 + `ackAt` 时间戳 + `handledAt` 时间戳），省掉一张表和一次关联查询。""",
    ),
    # B10 §14.5 分层：给 DoD 52–58 分配验收层
    (
        r"""| **L3 真机** | 写盘失败、订阅消息、iOS 推送降级、隐私弹窗、真机布局与安全区 | **人工验收 + 真机**（DoD 30/32/33/34 已列入人工白名单） | 见 §13 的人工验收项 |""",
        r"""| **L3 真机** | 写盘失败、订阅消息、iOS 推送降级、**隐私授权弹窗（`onNeedPrivacyAuthorization` 四环节）**、真机布局与安全区 | **人工验收 + 真机**（DoD 30/32/33/34 已列入人工白名单） | 见 §13 的人工验收项 |
| **L4 文档自检** | PRD 自身的口径一致性（隐私声明内容与实际出网一致、北极星分母两处逐字一致、§14.3 四环节写全、§14.5 工具选型与 npm 前置） | **读 PRD 文本断言**（`tools/selfcheck.js` 里的文档类断言），无需运行任何代码 | DoD 50/52/53/56 |""",
    ),
    # B11 新增 DoD 58
    (
        r"""> **验收要在三种数据状态下各走一遍**：""",
        r"""58. **损坏重置不得静默复位用户的隐私选择**（§7.5 / §5.7）：
    存储损坏后重置出的根对象**必须恰好是 §7.5 的 11 键**
    `{schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, deviceId, lastCategory, lastShelfByCat}`；
    且 **`analytics` 与 `continuousMode` 必须与损坏前一致**（从偏好影子键 `shelf-life-manager-v1_prefs` 恢复）。
    > ⚠️ **为什么这是隐私问题而不是体验问题**：`analytics` 缺键 → `DB.analytics` 为 undefined →
    > `track()` 的门 `DB.analytics === false` 不成立 → **继续上报** ——
    > 用户做过「关闭埋点」的选择，一次存储损坏就让他在**不知情下重新开始上报**。
    > `continuousMode` 缺键同理（连续录入模式被静默关掉）。
    > **因此「根对象键集合」不是格式洁癖，而是开关正确性的前提。**
> **验收要在三种数据状态下各走一遍**：""",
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
