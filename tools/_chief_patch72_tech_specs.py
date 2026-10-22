# -*- coding: utf-8 -*-
"""第三十二批：落地第十轮「技术官」的架构类条目。

【范围】
  技术官 🔴-2 `if (!save(db))` 同步布尔回滚在小程序端是**死代码**（`wx.setStorage` 异步）
           → §14.4 必须点名 `index.html` 两处回滚**整体重写为 success/fail 双分支**，
             且计数回滚改**快照式**（禁用 `-= 1` 自减）。
  技术官 🟠-3 §14.3 方案 A/B **未裁决** + `wx.requirePrivacyAuthorize` **调用时机缺失**。
  技术官 🟠-4 §14.4 迁移清单漏 4 类原型结构。
  技术官 🟡-2 §12 埋点 3 处规格空白。
  技术官 🟡-3 `device_id` 兜底 `"d-unknown"` 会跨设备聚合 → 「数据未就绪一律不上报」扩到所有事件。

【🔴-2 的根因（这是本批最重要的一条）】
  原型的 `save(db)` 用 `localStorage.setItem`（**同步**）→ 返回布尔 → `if (!save(db))` 能回滚。
  但小程序端 `wx.setStorage` 是**异步**的：
    · 同步写法 `wx.setStorageSync` 才返回成功/失败；
    · `wx.setStorage` 立即返回「已受理」，**真正的失败在回调里**才出现（配额满等）。
  → 于是「照抄原型」的 `if (!save(db))` 在小程序端是**死代码**：布尔值恒真 → 永不回滚 →
     界面说「已保存」、实际没存 → **用户最敏感的那句承诺变成假的**。
  → 而且计数类回滚用 `-= 1` 自减是**基于「操作只影响一个计数」**的假设：
     写盘失败时 `items.length` 到底该回到几，要靠快照，不能靠自减。

【§14.4 迁移清单漏的 4 类结构（技术官 🟠-4）】
  照抄原型的实现者会漏掉这 4 类 —— 它们都不是「一行能抄」的样式/结构：
    ① 模块级可变状态（`EVER_ADDED` 等）—— 跨用例/跨会话常驻，迁移时必须决定是保留还是重算；
    ② 两步写盘顺序（主键先写、影子键后写）—— 顺序反了会让隐私选择在重启后被静默丢弃；
    ③ `if (!save())` 回滚结构 —— 小程序端必须整体重写（见上）；
    ④ `_corrupted` 副本的生命周期 —— 用户以为清空了，设备上却还留着**完整台账**副本。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")

PRD_REPS = [
    # ========== ① §14.3：方案 A/B 裁决 + requirePrivacyAuthorize 调用时机（技术官 🟠-3） ==========
    (
        r"""  > 💡 **本产品其实可以不注册这个监听**：官方明确「如果能保证在调用隐私接口之前，用户已经轻触过了
  > `<button open-type="agreePrivacyAuthorization">` 按钮，那就不需要 `wx.onNeedPrivacyAuthorization`」。
  > v1.0 的导出是**用户主动点按钮**触发的 → **方案 A（按钮直接带 `open-type="agreePrivacyAuthorization"` + `id="agree-btn"`）更简单**，
  > 不必弹自定义隐私弹窗。**方案 B**（自定义弹窗 + `onNeedPrivacyAuthorization`）留作 v1.1 需要自定义措辞时再用。
  > 两条路的硬要求相同：`id="agree-btn"` + `open-type` + `bindagreeprivacyauthorization` + 后台指引已声明「剪切板」。""",
        r"""  > 💡 **本产品其实可以不注册这个监听**：官方明确「如果能保证在调用隐私接口之前，用户已经轻触过了
  > `<button open-type="agreePrivacyAuthorization">` 按钮，那就不需要 `wx.onNeedPrivacyAuthorization`」。
  > v1.0 的导出是**用户主动点按钮**触发的 → **方案 A（按钮直接带 `open-type="agreePrivacyAuthorization"` + `id="agree-btn"`）更简单**，
  > 不必弹自定义隐私弹窗。**方案 B**（自定义弹窗 + `onNeedPrivacyAuthorization`）留作 v1.1 需要自定义措辞时再用。
  > 两条路的硬要求相同：`id="agree-btn"` + `open-type` + `bindagreeprivacyauthorization` + 后台指引已声明「剪切板」。
- ⚠️ **方案 A / B 必须裁决，v1.0 明确选 A**（技术官第十轮 🟠-3）：
  | | 方案 A（v1.0 采用） | 方案 B（v1.1 再议） |
  | --- | --- | --- |
  | 交互 | 导出按钮直接带 `open-type="agreePrivacyAuthorization"` + `id="agree-btn"` | 自定义隐私弹窗 + `wx.onNeedPrivacyAuthorization` 回调 |
  | 需注册的监听 | **不注册**（官方明确：用户已轻触过同意按钮时不需要） | 必须注册，且**全局只注册一次** |
  | 适用 | v1.0 导出（用户主动点按钮触发） | 需要自定义措辞时 |
  > ⚠️ **裁决理由**：v1.0 的导出是用户主动点按钮 → 官方「已轻触即免注册」的例外成立 →
  > 方案 A **更简单**（少一个全局监听、少一处「只注册一次」的坑）且硬要求相同。
  > ⚠️ **同时要写明「将来切到方案 B 时，监听必须全局只注册一次」**（覆盖式注册：重复注册只有最后一次生效）。

- ⚠️ **`wx.requirePrivacyAuthorize` 的调用时机必须写死**（技术官第十轮 🟠-3 —— 本节此前完全缺失）：
  > **时机**：在**调用剪贴板接口（`wx.setClipboardData`）之前**调用，
  > 且**必须 await 其 resolve** 再调剪贴板接口 —— 顺序反了就是 errno 112。
  > **顺序**：`wx.requirePrivacyAuthorize()` →（用户已授权）→ `wx.setClipboardData()`。
  > **失败/拒绝的处理**：`requirePrivacyAuthorize` reject（指引未过审 / 用户拒绝 / 基础库 < 2.32.3）→
  > **必须给出可读的提示**（如「需要隐私授权才能导出，请到设置里开启」），
  > **不得**静默失败（静默失败 = 用户点了导出什么都没发生 → 「这应用坏了」）。
  > **与方案 A 的关系**：方案 A 下用户已通过按钮轻触完成授权，`requirePrivacyAuthorize` 通常直接 resolve；
  > 但**仍要写上调用**（作为兜底：用户轻触前若因其他路径触发了剪贴板接口，则仍需过这道校验）。
  > **与「导出不可用」的因果保持一致**：真正的根因是**后台指引未声明「剪切板」**，
  > `requirePrivacyAuthorize` 只是把这个前置条件在**运行时**显性化，不会替代后台过审。""",
    ),
    # ========== ② §14.4 迁移清单：补 4 类原型结构（技术官 🟠-4） ==========
    (
        r"""### 14.4 从本原型迁移到小程序的硬约束清单""",
        r"""### 14.4 从本原型迁移到小程序的硬约束清单

> ⚠️ **本节必须覆盖「不是一行能抄」的结构性差异**（技术官第十轮 🟠-4）：
> 下面 4 类原型结构照抄会**静默出错**，且都不会在真机上立刻报错 ——
> 它们必须**逐条显式处理**，而不是「看着差不多就抄」。

**① `if (!save(db))` 的同步布尔回滚，在小程序端是死代码（🔴 最高优先级）**

| | 原型（H5） | 小程序端 |
| --- | --- | --- |
| 写盘 API | `localStorage.setItem` —— **同步**，抛异常即失败 | `wx.setStorage` —— **异步**，立即返回「已受理」，**真失败在回调里** |
| 能否同步拿到成功/失败 | 能 | `wx.setStorage` **不能**；要同步语义必须用 `wx.setStorageSync` |
| `if (!save(db))` | **活代码**（能回滚） | **死代码**（布尔恒真 → 永不回滚） |

→ **两处回滚必须整体重写为 success/fail 双分支**，不得沿用 `if (!save())`：
   1. `index.html` 的**表单保存路径**（`if (!save(DB)){ … }`）；
   2. `index.html` 的**写盘失败 toast 路径**（`save()` 内部 `catch` 分支）。
   - **推荐写法**：统一走一个 `saveAsync(db)` → `Promise<boolean>`，
     在 `then(ok => …)` / `catch(err => …)` 里分别处理「成功提示」与「回滚 + 失败提示」；
     或改用 `wx.setStorageSync` 保住同步语义（简单，但要确认单 key ≤ 1MB 的约束）。
   - ⚠️ **计数回滚必须改「快照式」**：`items.length -= 1` 这类**自减**是基于
     「本次操作恰好只影响一个计数」的假设 —— 写盘失败时正确的回退值必须来自
     **操作前的快照**（`const before = DB.items.length`），不能靠自减。
   > ⚠️ **这条的代价是「用户最敏感的那句承诺变成假的」**：界面说「已保存」、实际没存 →
   > 用户下次打开发现东西没了 → 对「数据在本地」的信任一次性崩塌。
   > ⚠️ 迁移时**必须**把这条与 DoD 60（写盘失败不得谎报成功）**一起**落地，
   > 否则原型上的绿色断言在真机上失效 —— 且**不会报错**。

**② 模块级可变状态**（如 `EVER_ADDED`）：原型里它是**模块级变量、跨用例常驻**。
   迁移到小程序时要逐个确认它是「模块级」还是「页面级」——
   页面级变量在页面切换后被重置，会让「曾录入件数」归零 → 空态分叉错误。

**③ 两步写盘顺序**（主键先写、影子键后写，§7.5）：顺序反了会让隐私选择在重启后被**静默丢弃**。

**④ `_corrupted` 副本的生命周期**：原型在检测到主键损坏时会把原始内容备份到 `LS_KEY + "_corrupted"`。
   ⚠️ **用户以为「清空了全部数据」，设备上却还留着完整台账的副本** —— 这是**隐私承诺的漏洞**，
   不是单纯的清理问题。
   → 「清空全部数据」必须**同时删除 `_corrupted` 副本**；且这个副本的保留期/清理时机必须写死。""",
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
