# -*- coding: utf-8 -*-
"""第二十一批：修正 patch60 的三处落地错误（假红自纠）。

① DoD 39 内联光标扫描用「按标签切」后，**CSS 注释里的 `< 44px` 被当成了标签起点** →
   匹配到一条假标签（class 为空）→ 断言判红。修法：先剥掉 `<style>` 块（纯 CSS），
   且要求标签必须以字母开头（`< 44px` 不是标签）。

② DoD 编号升序断言的 `split(/^## 13\\./m)` —— Python 原始字符串里的 `\\.` 落到 JS 源码仍是 `\\.`，
   正则变成「匹配一个字面反斜杠 + 任意字符」→ 切不出 §13 → 「未解析到任何 DoD」。
   修法：JS 源码里应写 `\.`（Python r-string 里也写 `\.`）。

③ 重复定义断言的 `new RegExp("function\\\\s+" …)` —— 多转义了一层，
   RegExp 收到的是 `\\s`（字面反斜杠 + s）→ 正则语法错误。
   修法：Python r-string 里写 `\\s`（JS 源码里就是 `\\s`，字符串里表示 `\s`）。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

SELF_REPS = [
    # ① 内联光标：剥 <style> 块 + 标签必须以字母开头
    (
        r"""  // ⚠️ 必须**先按标签切**，再在标签内独立取 class= —— 原来的正则要求 class 在 style **之前**，
  //   而 HTML 属性顺序没有语义约束（写前面完全合法）→ 一改顺序整类脱检（测试官第十轮 🔴R4）。
  const inlinePtr = src.match(/<[^>]*cursor\s*:\s*pointer[^>]*>/g) || [];""",
        r"""  // ⚠️ 必须**先按标签切**，再在标签内独立取 class= —— 原来的正则要求 class 在 style **之前**，
  //   而 HTML 属性顺序没有语义约束（写前面完全合法）→ 一改顺序整类脱检（测试官第十轮 🔴R4）。
  // ⚠️ 且必须**先剥掉 <style> 块**（纯 CSS）：CSS 注释里写着「撑到 44px」这种 `< 44px`
  //   会被「按标签切」的 `<[^>]*` 当成标签起点 → 匹配出一条 class 为空的假标签。
  //   标签还必须**以字母开头**（`< 44px` 不是标签）。
  const htmlOnly = src.replace(/<style>[\s\S]*?<\/style>/g, "");
  const inlinePtr = htmlOnly.match(/<[a-zA-Z][^>]*cursor\s*:\s*pointer[^>]*>/g) || [];""",
    ),
    # ② DoD 编号升序断言的 split 正则
    (
        r"""  const sec = prd.split(/^## 13\\./m)[1] ? prd.split(/^## 13\\./m)[1].split(/^## 14\\./m)[0] : "";""",
        r"""  const sec = prd.split(/^## 13\./m)[1] ? prd.split(/^## 13\./m)[1].split(/^## 14\./m)[0] : "";""",
    ),
    # ③ 重复定义断言的 RegExp 转义
    (
        r"""    const n = (self.match(new RegExp("function\\\\s+" + fn + "\\\\s*\\\\(", "g")) || []).length;""",
        r"""    const n = (self.match(new RegExp("function\\s+" + fn + "\\s*\\(", "g")) || []).length;""",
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
        old_in_new = old in new
        if cn == 1 and (co == 0 or old_in_new):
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
