# -*- coding: utf-8 -*-
"""第四十六批：修 DoD 50④ 的时间限定断言（注释里的同短语救活了被删的正文）。

【现象】M56（删掉 DoD 50④ 的「在 D+7 观察窗内」）没被抓到。
    → 原因：断言用 `d50.indexOf("D+7 观察窗内") >= 0`，而 DoD 50 里这个短语出现**两次**：
        ① 第 ④ 条正文：「④ **在 D+7 观察窗内**关闭了「使用数据」的设备必须…」
        ② 紧跟其后的**注释**：「⚠️ **「在 D+7 观察窗内」这个时间限定是判据的一部分**」
       变异删掉 ①，② 还在 → `indexOf` 仍命中 → 断言通过 → **变异漏网**。

【根因 —— 「全文里出现过」≠「规则本身带着它」】
    这与记忆里「源码 grep 验用户可见文案 → 注释骗过」是**同一个坑的文档侧版本**：
    **注释能救活一条被删掉的规则**。
    → 断言必须**定位到规则所在的那一句**，而不是全文。

【修法】断言改为「在 DoD 50 的第 ④ 条**正文行**里查」：
    - 先按编号切出 DoD 50；
    - 再切出以「④」开头的那一行（该条的第 4 个子项）；
    - 只在这一行里查「D+7 观察窗内」。
    ⚠️ 同时把注释里的那句也改写成**不复述规则原文**（避免注释再次充当救命稻草）——
       但更根本的是断言要**只查那一行**，这样即使注释里留着同样的字也不影响判定。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

SELF_REPS = [
    (
        r"""  // ⚠️ DoD 50④ 必须带「在 D+7 观察窗内」这个时间限定（架构师第十轮 🟠-2）
  assert(d50.indexOf("D+7 观察窗内") >= 0,
         "DoD 50④ 必须写明「在 D+7 观察窗内」（时间限定是判据的一部分）");""",
        r"""  // ⚠️ DoD 50④ 必须带「在 D+7 观察窗内」这个时间限定（架构师第十轮 🟠-2）
  // ⚠️ **必须只查「④ 那一条正文行」，不能全文 indexOf** ——
  //   DoD 50 里这个短语出现两次（④ 正文 + 紧跟其后的注释），
  //   变异删掉 ④ 正文后**注释里的那次仍命中** → 断言照样通过 → 变异漏网。
  //   → 与「源码 grep 验用户可见文案 → 注释骗过」是同一个坑的**文档侧版本**：
  //   **注释能救活一条被删掉的规则**。
  const item4 = (d50.match(/^\s*④[^\n]*$/m) || [])[0];
  assert(item4 !== undefined, "DoD 50 必须有第 ④ 个子项（关闭埋点的设备要剔除）");
  assert(item4.indexOf("D+7 观察窗内") >= 0,
         "DoD 50④ 的**正文**必须写明「在 D+7 观察窗内」（时间限定是判据的一部分），实际该行：" + item4);""",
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
    apply(SELF, SELF_REPS, "SELF")
