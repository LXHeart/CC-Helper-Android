# -*- coding: utf-8 -*-
"""第五十二批：修架构师第十一轮 🔴1 —— 「方案 A（不注册）」与三处「必须注册」互斥。

【问题（架构师第十一轮 🔴1，变异 M1–M4 证明三闸零覆盖）】
    四份文档给出三个答案：
      PRD:1707（§14.3 同一节）→ 「**必须实现** `wx.onNeedPrivacyAuthorization` / `wx.requirePrivacyAuthorize` 兜底」
      PRD:1205（§11 兼容行）    → 「必须用**这两个接口**兜底」
      PRD:1492（DoD 52①）      → 「**注册** `wx.onNeedPrivacyAuthorization(cb)` … 全局只注册一次」
      PRD:1745（§14.3 裁决表）  → 方案 A「需注册的监听」= **「不注册」**
    → 实现者照 DoD 52 + §11 做 = 方案 B（全局监听全套）；照 §14.3 方案 A 做 = **DoD 52① 无法满足**。
      两条路都有文档背书 → 二选一。

【裁决（Chief）】
    **v1.0 采用方案 A**（不注册全局监听）：
      官方明确「如果能保证在调用隐私接口之前，用户已经轻触过了 `<button open-type="agreePrivacyAuthorization">`
      按钮，那就不需要 `wx.onNeedPrivacyAuthorization`」——
      而 v1.0 的导出是**用户主动点按钮**触发的 → 该例外成立。
    → **必须实现** 的是 `wx.requirePrivacyAuthorize`（调用时机 / 顺序 / 失败提示），
      **不注册** 的是 `wx.onNeedPrivacyAuthorization`（v1.0）。
    → 方案 B（注册全局监听）归 **v1.1**，且「全局只注册一次」的约束**写进 v1.1 的说明**，
      v1.0 的 DoD 里**不再要求**它。

【本批要改的四处 + 一条断言】
    ① PRD:1707 → 只要求 `wx.requirePrivacyAuthorize`，并指向裁决表
    ② PRD:1205（§11 兼容行）→ 同步
    ③ PRD:1492（DoD 52）→ 拆成 v1.0（方案 A）与 v1.1（方案 B）两条；v1.0 那条不要求注册
    ④ PRD:1749 的 v1.1 注 → 明确标为 v1.1
    ⑤ **新增断言**：§14.3 / §11 / DoD 三处对「v1.0 是否注册 onNeedPrivacyAuthorization」必须给出**同一答案**
       —— 这正是 M1–M4 全绿时缺的那条断言。

【为什么必须加这条断言】
    架构师的 M1–M4 证明了：**只改其中任何一处、甚至三处同时改（矛盾彻底消除），
    自检都全绿** → 说明三闸对「同一件事在三处是否同义」**零覆盖**。
    → 新断言取三段文本各一个关键词比对，**任意一处改了都会红**。
"""
import io
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
COVER = os.path.join(ROOT, "tools", "dod_coverage_check.js")

PRD_REPS = [
    # ---- ① §14.3「必须实现」那行 ----
    (
        r"""  → **必须实现** `wx.onNeedPrivacyAuthorization` / `wx.requirePrivacyAuthorize` 兜底。""",
        r"""  → **必须实现 `wx.requirePrivacyAuthorize` 兜底**（调用时机见下方裁决）；
  → **`wx.onNeedPrivacyAuthorization` 在 v1.0 方案 A 下【不注册】**（见下方「方案 A / B 裁决」）。
  > ⚠️ 本行早前写的是「**必须实现** `wx.onNeedPrivacyAuthorization` / `wx.requirePrivacyAuthorize` 兜底」——
  > 与下方裁决表「方案 A 不注册」**直接互斥**（架构师第十一轮 🔴1，变异 M1–M4 证明三闸零覆盖）→ 已按裁决更正。
  > **同一个概念在三处（§11 兼容行 / 本节 / DoD 52）必须给出同一答案**，且该答案由**断言**守着。""",
    ),
    # ---- ② §11 兼容行 ----
    (
        r"""| 兼容 | 微信基础库 **≥ 2.32.3**（⚠️ 不是 2.20 —— **隐私相关能力（`wx.onNeedPrivacyAuthorization` / `wx.requirePrivacyAuthorize`）自 2.32.3 起提供**，而 v1.0 的默认导出走剪贴板，必须用这两个接口兜底，见 §14.3）；iOS 14+ / Android 9+；适配安全区（底部 Home Indicator） |""",
        r"""| 兼容 | 微信基础库 **≥ 2.32.3**（⚠️ 不是 2.20 —— **隐私相关能力（`wx.onNeedPrivacyAuthorization` / `wx.requirePrivacyAuthorize`）自 2.32.3 起提供**，而 v1.0 的默认导出走剪贴板，**必须用 `wx.requirePrivacyAuthorize` 兜底**；`wx.onNeedPrivacyAuthorization` 在 v1.0 方案 A 下**不注册**，见 §14.3「方案 A / B 裁决」）；iOS 14+ / Android 9+；适配安全区（底部 Home Indicator） |""",
    ),
    # ---- ③ DoD 52 拆成 v1.0 / v1.1 两条 ----
    (
        r"""52. **隐私链路可实现且因果不写反**（§14.3 / §11）：PRD 必须写清隐私授权链路的**五个环节** ——
    ① 注册 `wx.onNeedPrivacyAuthorization(cb)`，并写明它是**覆盖式注册**（重复注册只有最后一次生效 → **全局只注册一次**；
    **不得写「必须在 onLaunch、不能在页面注册」这种编造的硬约束**）；""",
        r"""52. **隐私链路可实现且因果不写反（v1.0 方案 A）**（§14.3 / §11）：v1.0 采用**方案 A**，
    导出按钮直接带 `open-type="agreePrivacyAuthorization"` + `id="agree-btn"`（用户主动点按钮 → 官方「已轻触即免注册」例外成立），
    因此 PRD 必须写清以下**四个环节** ——
    ① **`wx.onNeedPrivacyAuthorization` 在 v1.0 【不注册】**（方案 A；注册属 v1.1 方案 B，见 DoD 52 的 v1.1 条）——
       ⚠️ 本条此前要求「注册 + 全局只注册一次」，与 §14.3 的方案 A 裁决**直接互斥**
       （架构师第十一轮 🔴1）→ 已按裁决更正；
    ①' **`wx.requirePrivacyAuthorize` 必须实现**，且**调用时机**写死：在调用 `wx.setClipboardData` **之前**、
       必须 **await 其 resolve** 再调剪贴板接口；reject 时**必须给可读提示**（不得静默失败）；
    ①'' ② 回调**第一个参数是 resolve 函数**（方案 B 用，v1.0 不注册监听故不适用，但保留说明以免 v1.1 踩坑）——""",
    ),
    # ---- ④ §14.3 裁决表的 v1.1 注 ----
    (
        r"""  > ⚠️ **同时要写明「将来切到方案 B 时，监听必须全局只注册一次」**（覆盖式注册：重复注册只有最后一次生效）。""",
        r"""  > ⚠️ **方案 B（注册 `wx.onNeedPrivacyAuthorization`）归 v1.1**，v1.0 的验收标准**不要求**它。
  > 切到方案 B 时，监听必须**全局只注册一次**（覆盖式注册：重复注册只有最后一次生效）——
  > 且 `buttonId` / `resolve` 时序 / `id="agree-btn"` 那一整套**方案 B 专属**约束见 DoD 52 的 v1.1 条。""",
    ),
]

SELF_REPS = [
    (
        r"""check("PRD §13 的 DoD 编号必须升序且连续（人读语义位置不得错位）", () => {""",
        r"""check("【一致性断言】v1.0 是否注册 onNeedPrivacyAuthorization，§14.3 / §11 / DoD 三处必须同义【DoD 52】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec143 = prd.slice(prd.indexOf("### 14.3"), prd.indexOf("### 14.4"));
  const sec11  = prd.slice(prd.indexOf("## 11."), prd.indexOf("## 12."));
  const sec13  = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  // ⚠️ **三处必须给出同一答案**（架构师第十一轮 🔴1）——
  //   变异 M1–M4 证明：只改其中任何一处、甚至三处同时改（矛盾彻底消除），自检**都全绿**
  //   → 说明此前对「同一件事在三处是否同义」**零覆盖**。
  // → 现在逐处取「v1.0 是否注册」的判据，三处必须一致。
  const saysNoRegister = (t) => /不注册/.test(t) && /onNeedPrivacyAuthorization/.test(t);
  const saysMustRegister = (t) => /必须注册/.test(t) || /注册\s*`wx\.onNeedPrivacyAuthorization/.test(t);
  // §14.3 裁决表：v1.0 = 方案 A = 不注册
  assert(saysNoRegister(sec143), "§14.3 必须写明「v1.0 方案 A 下 `wx.onNeedPrivacyAuthorization` 不注册」");
  // §11 兼容行：必须与 §14.3 同义
  assert(saysNoRegister(sec11), "§11 兼容行必须与 §14.3 一致：v1.0 不注册 `wx.onNeedPrivacyAuthorization`");
  assert(!saysMustRegister(sec11), "§11 兼容行不得再说「必须注册 onNeedPrivacyAuthorization」（与 §14.3 矛盾）");
  // DoD 52：v1.0 条必须写明不注册
  const dod52 = (sec13.match(/^52\.[\s\S]*?(?=^53\.)/m) || [""])[0];
  assert(dod52.length > 0, "§13 必须找得到 DoD 52");
  assert(saysNoRegister(dod52), "DoD 52（v1.0 方案 A）必须写明「不注册 `wx.onNeedPrivacyAuthorization`」");
  assert(dod52.indexOf("wx.requirePrivacyAuthorize") >= 0, "DoD 52 必须写明 `wx.requirePrivacyAuthorize` 必须实现");
  // ⚠️ 「全局只注册一次」是**方案 B（v1.1）**的约束 → 不得出现在 DoD 52 的 v1.0 条里
  assert(dod52.indexOf("全局只注册一次") < 0,
         "DoD 52（v1.0）不得要求「全局只注册一次」（那是 v1.1 方案 B 的约束）");
  // 三处都不得出现「v1.0 必须注册 onNeedPrivacyAuthorization」
  for (const [name, txt] of [["§14.3", sec143], ["§11", sec11], ["DoD 52", dod52]]){
    assert(!/必须实现[^。\n]*onNeedPrivacyAuthorization/.test(txt),
           name + " 不得说「必须实现 onNeedPrivacyAuthorization」（与方案 A 裁决矛盾）");
  }
});

check("PRD §13 的 DoD 编号必须升序且连续（人读语义位置不得错位）", () => {""",
    ),
]

COVER_REPS = [
    (
        r"""  61: ["本地数据可恢复性必须如实告知"],""",
        r"""  61: ["本地数据可恢复性必须如实告知"],
  52: ["隐私链路可实现且因果不写反", "v1.0 是否注册 onNeedPrivacyAuthorization"],""",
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
    apply(SELF, SELF_REPS, "SELF")
    apply(COVER, COVER_REPS, "COVER")
