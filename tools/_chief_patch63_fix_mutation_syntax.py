# -*- coding: utf-8 -*-
"""第二十三批：修 mutation-check.js 的语法错误（patch60 引入）。

【症状】`node tools/mutation-check.js` 直接 SyntaxError 起不来：
    tools/mutation-check.js:328
        desc: "【机制侧】恒真正则只认 true（放行 assert(1) 与 assert(\\"占位\\")，…）",
                                                     ^^^
        SyntaxError: Invalid or unexpected token

【根因】JS 双引号字符串里，`\\` 是**转义后的一个反斜杠**，
后面的 `"` 就**终止了字符串** → 后面内容被当成语法错误。
想在双引号字符串里放一个 `"` 字面量，必须写 `\"`（**一个**反斜杠）。

⚠️ 这个错误在 patch60 落地时就存在，但当时只跑了 selfcheck 没跑变异闸 →
   **变异闸本身坏着，第十轮的 5 条机制侧变异（M45–M49）一次都没真正跑过**。
   → 教训：补丁落地后必须**三闸全跑**，且「闸起不来」和「闸全绿」要分开报告，
      不能因为「跑通了两个」就说「三闸通过」。

【修法】`\\"` → `\"`（两处 desc）。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

REPS = [
    (
        r'''    desc: "【机制侧】恒真正则只认 true（放行 assert(1) 与 assert(\\"占位\\")，DoD 覆盖被掏空）",''',
        r'''    desc: "【机制侧】恒真正则只认 true（放行 assert(1) 与 assert(\"占位\")，DoD 覆盖被掏空）",''',
    ),
    (
        r'''    desc: "【机制侧】恒真扫描的字符串形态判据被删（assert(\\"占位\\") 能骗过对账）",''',
        r'''    desc: "【机制侧】恒真扫描的字符串形态判据被删（assert(\"占位\") 能骗过对账）",''',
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
    apply(MUT, REPS, "MUT")
