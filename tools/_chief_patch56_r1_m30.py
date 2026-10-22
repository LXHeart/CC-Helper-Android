# -*- coding: utf-8 -*-
"""第十七批：修两处**验收机制自身**的缺陷。

A. dod_coverage_check.js 的 R1 误报（假红）：
   `maskLiterals()` 只屏蔽字符串/正则字面量，**不屏蔽注释** →
   注释里写着「掏空成 assert(true) 仍计数 1」这句说明，被 R1 当成真恒真断言 → 误报。
   实测：DoD 逐条对账 这条断言被判「恒真形态」，而它其实有 4 条真断言。
   → 修法：给 maskLiterals 加**注释屏蔽**（行注释 + 块注释），
     顺带修掉「注释里的花括号把断言体提前截断」这个老问题。
   ⚠️ 屏蔽注释不能误伤正则字面量：必须先判字符串、再判注释、最后才判正则。

B. M30 变异漏网（假绿）：
   「损坏重置不把 everAdded 归零」这条变异抓不住 —— 因为断言的前置状态 everAdded 本来就是 0，
   变异删掉 `EVER_ADDED = 0;` 之后值仍是 0 → 断言照样通过。
   → 修法：断言前**先把 everAdded 设成非 0**（模拟「用户确实有过 7 件」的现场），
     再验证损坏重置把它归零。
   教训：**变异体要破坏「前置状态 + 后置结果」这一对，只动后置结果可能测不出任何东西。**
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
DODC = os.path.join(ROOT, "tools", "dod_coverage_check.js")

DODC_REPS = [
    # A. maskLiterals 增加注释屏蔽
    (
        r"""    if (c === "/" && isRegexStart(prev)){""",
        r"""    // ⚠️ 必须屏蔽**注释** —— 否则注释里写着「掏空成 assert(true) 仍计数 1」这句说明，
    //   会被 R1 当成真的恒真断言 → **假红**（实测：DoD 逐条对账被误判为恒真，而它有 4 条真断言）。
    //   顺带修掉「注释里的花括号把断言体提前截断」这个老问题。
    //   ⚠️ 顺序必须是：字符串 → 注释 → 正则。否则 "http://x" 里的 // 会被当注释、
    //   /\/\/.*$/ 里的 // 会被当行注释。
    if (c === "/" && src[i+1] === "/"){
      let j = i;
      while (j < src.length && src[j] !== "\n"){ out[j] = " "; j++; }
      i = j; prev = "x"; continue;
    }
    if (c === "/" && src[i+1] === "*"){
      let j = i + 2;
      while (j < src.length && !(src[j] === "*" && src[j+1] === "/")){
        if (src[j] !== "\n") out[j] = " ";
        j++;
      }
      if (j < src.length){
        if (out[j] !== "\n") out[j] = " ";
        if (out[j+1] !== "\n") out[j+1] = " ";
        j += 2;
      }
      i = j; prev = "x"; continue;
    }
    if (c === "/" && isRegexStart(prev)){""",
    ),
]

SELF_REPS = [
    # B. M30 的前置状态：先把 everAdded 设成非 0
    (
        r"""  const orig = sandbox.localStorage.getItem;
  // 影子键里有「曾录入 3 件」的痕迹，但主键是坏的 -> 走损坏重置路径""",
        r"""  const orig = sandbox.localStorage.getItem;
  // ⚠️ 前置状态必须是**非 0** —— 否则变异「删掉 EVER_ADDED = 0」之后值仍然是 0，
  //   断言照样通过 → 变异漏网（假绿）。先造出「用户确实有过 7 件」的现场再验证它被归零。
  g.everAdded = 7;
  // 影子键里有「曾录入 3 件」的痕迹，但主键是坏的 -> 走损坏重置路径""",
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
    apply(DODC, DODC_REPS, "DODC")
    apply(SELF, SELF_REPS, "SELF")
