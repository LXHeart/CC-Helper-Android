# -*- coding: utf-8 -*-
"""第三十三批：落地第十轮「技术官」的埋点类条目 + DoD 62。

【范围】
  技术官 🟡-3 `device_id` 兜底 `"d-unknown"` 会**跨设备聚合** → 「数据未就绪一律不上报」扩到所有事件。
  技术官 🟡-2 §12 埋点 3 处规格空白：
            ① `analytics_toggle` 需改「旁路 `force:true`」而非「临时改内存 DB」；
            ② 属性名与类型也须**后台预建**（不只是事件名）；
            ③ `home_view` 的 `filter` 与 `filter_clear` 的 `from_filter` **枚举未定义**。
  技术官 🔴-2 的**可验收化**：新增 DoD 62（写盘回滚在小程序端不得沿用同步布尔回滚）。

【🟡-3 的根因（这是本批最实的一条）】
  `device_id: (DB && DB.deviceId) || "d-unknown"` —— 当 `deviceId` 还没就绪时，
  **所有设备的这台事件都用同一个值 `"d-unknown"` 上报** →
  后台按 `device_id` 去重时，它们会被**聚合成一台设备** →
  北极星（§1.5）按 `device_id` 关联首次录入与 D+7 回访 → **分母被污染**（几十台设备算成 1 台）。
  → 正确做法：**数据未就绪就不上报**（`return`，不塞兜底值）。

【🟡-2① 的根因】
  报告指出实现里为了上报 `analytics_toggle`，做法是「临时把内存 DB 的 analytics 改成 true」。
  ⚠️ 那是**改用户的真实状态**去凑一次上报 —— 万一中途抛异常 / 被别处读到，
  用户就莫名「被打开」了埋点 → **隐私承诺被自己弄假**。
  → 正确做法：给 `track()` 加一个**旁路开关** `opts.force`，让本次上报跳过「analytics 关闭则不上报」的判断，
    **不动 DB**。

【🟡-2③ 的根因】
  `home_view` 的 `filter` 与 `filter_clear` 的 `from_filter` 写的是「枚举」但**没列出取值** ——
  实现者只能猜，后台属性预建时也无法确定类型 → 两种错法：① 传了非法值 → 后台属性类型对不上 → 数据丢失；
  ② 传分类名 → 与 DoD 35 的「上报值白名单」冲突。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")
PROTO = os.path.join(ROOT, "prototype", "index.html")

PRD_REPS = [
    # ========== ① §12 事件表：补枚举定义 + 属性预建 + force 旁路（技术官 🟡-2） ==========
    (
        r"""| `home_view` | 首页曝光 | item_count(number)、filter(**分类 ID**)、expired/expiring/normal(number) —— **四个计数均已剔除 `demo: true` 的示例物品** |""",
        r"""| `home_view` | 首页曝光 | item_count(number)、filter(**分类 ID**)、expired/expiring/normal(number) —— **四个计数均已剔除 `demo: true` 的示例物品**。<br>⚠️ **`filter` 的枚举必须写死**（技术官第十轮 🟡-2）：`all` / `c_cos` / `c_food` / `c_med` / `c_xxx`（自定义分类 ID）—— **绝不含分类名**；「全部」一律用 `all` |""",
    ),
    (
        r"""| `filter_clear` | 清除筛选 | from_filter(枚举) |""",
        r"""| `filter_clear` | 清除筛选 | from_filter(枚举 **`cat` / `status`** —— 清除的是分类筛选还是状态筛选；⚠️ 技术官第十轮 🟡-2：此前只写「枚举」没列取值，实现者只能猜） |""",
    ),
    (
        r"""> **前置条件**：需先在后台建好自定义分析事件（**元事件**）、拿到对应 **`eventId`** 再上报；
> 未建事件时上报**不报错、也没有数据**（fire-and-forget），失败**零通知**。""",
        r"""> **前置条件**：需先在后台建好自定义分析事件（**元事件**）、拿到对应 **`eventId`** 再上报；
> 未建事件时上报**不报错、也没有数据**（fire-and-forget），失败**零通知**。
> ⚠️ **不只事件名要预建，属性名与属性类型也要预建**（技术官第十轮 🟡-2）：
> 后台属性类型只有「**字符、整数**」两种 → 上报值与预建类型对不上时，该属性**被丢弃**（事件本身仍到）。
> → 发布前必须把本表 18 个事件的**全部属性名 + 类型**在后台建好，并用开发者工具的「自定义分析」面板
> **逐事件验证属性确实入库**（只看事件计数不算验证 —— 属性被静默丢弃时事件数仍正常）。""",
    ),
    # ========== ② §12 analytics_toggle：改「旁路 force」而非「临时改内存 DB」（技术官 🟡-2） ==========
    (
        r"""| `analytics_toggle` | 使用数据开关 | enabled(字符型布尔) —— ⚠️ **本事件不受「使用数据」开关限制**：关闭埋点时这条**必须照发**（否则后台无从知道该设备已退出，§1.5 北极星会把它判成「没回来」）。""",
        r"""| `analytics_toggle` | 使用数据开关 | enabled(字符型布尔) —— ⚠️ **本事件不受「使用数据」开关限制**：关闭埋点时这条**必须照发**（否则后台无从知道该设备已退出，§1.5 北极星会把它判成「没回来」）。<br>⚠️ **实现方式是「旁路开关」，不得临时改内存 DB**（技术官第十轮 🟡-2）：给 `track()` 加 `opts.force`（本次上报跳过「analytics 关闭则不上报」的判断），**DB 一律不动**。<br>⚠️ **为什么不能「临时把 DB.analytics 改成 true 再改回来」**：那是**改用户的真实状态**去凑一次上报 —— 万一中途抛异常或被别处读到，用户就莫名「被打开」了埋点 → **隐私承诺被自己弄假**。<br>⚠️ 关闭埋点时这条走 `opts.force` + `opts.omitItemCount`（§5.5：它是**唯一**不带 `item_count` 的事件）。""",
    ),
]

PROTO_REPS = [
    # ========== ③ device_id 兜底 → 数据未就绪一律不上报（技术官 🟡-3） ==========
    (
        r"""function track(name, data, opts){
  // 用户关闭「使用数据」→ 不上报任何事件（设置页可开关，隐私透明度的实质手段）
  if (DB && DB.analytics === false) return;
  const payload = Object.assign({
    session_id: SESSION_ID,
    device_id: (DB && DB.deviceId) || "d-unknown",   // ⚠️ 禁上报 null（后台属性类型只有字符/整数，§12）
    item_count: DB ? DB.items.filter(x => x.demo !== true).length : 0   // 剔除 demo（§1.5 北极星口径）
  }, data || {});""",
        r"""function track(name, data, opts){
  // 用户关闭「使用数据」→ 不上报任何事件（设置页可开关，隐私透明度的实质手段）
  // ⚠️ `analytics_toggle` 是**唯一例外**：它必须照发（否则后台无从知道该设备已退出，
  //   §1.5 北极星会把它判成「没回来」）→ 用**旁路开关** `opts.force` 跳过本判断，
  //   **绝不临时改 DB.analytics**（改用户的真实状态去凑一次上报 = 隐私承诺被自己弄假）。
  if (!(opts && opts.force) && DB && DB.analytics === false) return;
  // ⚠️ **数据未就绪一律不上报**（技术官第十轮 🟡-3）——
  //   原实现兜底成 `"d-unknown"`：**所有设备**的这条事件都用同一个值上报 →
  //   后台按 `device_id` 去重时它们被**聚合成一台设备** →
  //   北极星（§1.5）按 `device_id` 关联首次录入与 D+7 回访 → **分母被污染**（几十台设备算成 1 台）。
  //   → 宁可不报（少一条事件），也不污染口径。
  const devId = DB && DB.deviceId;
  if (!devId) return;
  const payload = Object.assign({
    session_id: SESSION_ID,
    device_id: devId,   // ⚠️ 禁上报 null（后台属性类型只有字符/整数，§12）
    item_count: DB ? DB.items.filter(x => x.demo !== true).length : 0   // 剔除 demo（§1.5 北极星口径）
  }, data || {});""",
    ),
    # ========== ④ analytics_toggle 的上报改用 opts.force 旁路，不再临时改 DB（技术官 🟡-2） ==========
    (
        r"""    // ⚠️ 必须**先上报再置位**：track() 第一行是「关了就 return」，
    // 先置位的话「我关掉了」这条记录会被自己的下一行掐死 —— 后台永远不知道有设备关闭了埋点，
    // 而北极星会把这些设备判成「没回来」（把最守隐私的用户判成流失用户）。
    // 临时放开开关，让「开关变更」这条记录在**两个方向**上都发得出去（§12：analytics_toggle 不受开关限制）。
    // ⚠️ 快照必须在**临时放开开关之前**取 —— 否则回滚会恢复成「开」而不是用户原来的选择
    const snap = JSON.stringify(DB);
    DB.analytics = true;
    track("analytics_toggle", { enabled: String(next) }, { omitItemCount: true });   // 不带台账件数（DoD 51）
    DB.analytics = next;""",
        r"""    // ⚠️ 必须**先上报再置位**：「关了就 return」这条判断在 track() 第一行，
    // 先置位的话「我关掉了」这条记录会被自己的下一行掐死 —— 后台永远不知道有设备关闭了埋点，
    // 而北极星会把这些设备判成「没回来」（把最守隐私的用户判成流失用户）。
    // ⚠️ **用 `opts.force` 旁路，不临时改 DB.analytics**（技术官第十轮 🟡-2）：
    //   临时把 `DB.analytics` 改成 true 再改回来 = **改用户的真实状态去凑一次上报** ——
    //   万一中途抛异常或被别处读到，用户就莫名「被打开」了埋点 → **隐私承诺被自己弄假**。
    //   旁路开关只影响**这一次上报**，DB 全程不动。
    // ⚠️ 快照在改动之前取 —— 回滚要恢复成用户原来的选择
    const snap = JSON.stringify(DB);
    track("analytics_toggle", { enabled: String(next) },
          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制
    DB.analytics = next;""",
    ),
]


def apply(target, reps, label):
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    misses = []
    done = 0
    skipped = 0
    for idx, (old, new) in enumerate(reps):
        co = src.count(old)
        cn = src.count(new)
        if cn == 1 and (co == 0 or old in new):
            skipped += 1
            continue
        if co == 1 and cn == 0:
            src = src.replace(old, new, 1)
            done += 1
            continue
        misses.append((idx, co, cn, old[:70]))
    if misses:
        for idx, co, cn, o in misses:
            sys.stderr.write("MISS %s rep#%d (old=%d new=%d): %s\n" % (label, idx, co, cn, o))
        sys.exit(1)
    with io.open(target, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK %-6s %d applied, %d already-applied(skipped) -> %s"
          % (label, done, skipped, os.path.relpath(target, ROOT)))


if __name__ == "__main__":
    apply(PRD, PRD_REPS, "PRD")
    apply(PROTO, PROTO_REPS, "PROTO")
