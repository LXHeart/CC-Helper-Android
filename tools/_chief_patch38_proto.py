# -*- coding: utf-8 -*-
"""第十批 A-2：原型补 2 处（第八轮 交互师 + 用户之声 指控）。

原子性：任一 old 串未唯一命中 -> 不写盘，exit 1。
"""
import io, os, sys

TARGET = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "prototype", "index.html")

REPS = [
    # ① DoD 51：折叠态摘要行必须出现「会上报」。
    #    原型写的是「我们只上报功能使用次数…」—— PRD §14.3 与 DoD 51 都要求隐私行出现「会上报」三个字。
    #    注意：不能改成「只统计」（PRD 明令禁止把上报说成统计）。
    (
        "我们只上报功能使用次数、你的台账件数和一个随机设备内标识（不含物品内容）",
        "我们会上报功能使用次数、你的台账件数和一个随机设备内标识（不含物品内容）",
    ),
    # ② DoD 39 热区全集扫描：.stat / .expand 是内容撑高的元素，
    #    没有显式高度声明 -> 自动化判据无法确认 ≥44px -> 补 min-height:44px（不改变实际渲染高度）。
    (
        """.stat{
  flex:1;border-radius:18px;padding:16px 10px;text-align:center;cursor:pointer;border:2px solid transparent;""",
        """.stat{
  flex:1;min-height:44px;border-radius:18px;padding:16px 10px;text-align:center;cursor:pointer;border:2px solid transparent;""",
    ),
    (
        """.expand{
  margin:0 20px 18px;border-radius:16px;background:var(--tag-bg);padding:16px 18px;cursor:pointer;""",
        """.expand{
  margin:0 20px 18px;min-height:44px;border-radius:16px;background:var(--tag-bg);padding:16px 18px;cursor:pointer;""",
    ),
]


def main():
    with io.open(TARGET, encoding="utf-8") as f:
        src = f.read()

    misses = []
    for old, new in REPS:
        c = src.count(old)
        if c != 1:
            misses.append((c, old[:70]))
    if misses:
        for c, o in misses:
            sys.stderr.write("MISS(%d): %s\n" % (c, o))
        sys.exit(1)

    for old, new in REPS:
        src = src.replace(old, new, 1)

    with io.open(TARGET, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK: %d reps applied -> %s" % (len(REPS), TARGET))


if __name__ == "__main__":
    main()
