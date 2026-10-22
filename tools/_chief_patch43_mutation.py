# -*- coding: utf-8 -*-
"""第十批 C-5：变异清单修锚点（M18/M20 打歪）+ 给变异器加「锚点唯一性守卫」。

背景：M18/M20 的锚点串在 PRD 里出现两次（一次在 §13 的 DoD 文案、一次在被验章节），
`String.replace` 只改第一处 → 变异「打在了错误的位置」→ 报告成「断言没抓到」，
**这是误导性的失败原因**。修锚点 + 加守卫（锚点不唯一直接报错，不再冒充「漏网」）。
"""
import io, os, sys

TARGET = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools", "mutation-check.js")

REPS = [
    # M18：锚点必须唯一到 §14.3（§13 的 DoD 52 里也有一份同串）
    (
        r"""    from: "resolve({ event: 'disagree' })",
    to:   "resolve({ event: 'ignore' })" """.rstrip(" "),
        r"""    from: "或 `resolve({ event: 'disagree' })`",
    to:   "或 `resolve({ event: 'ignore' })`" """,
    ),
    # M20：锚点必须唯一到 §14.5（§13 的 DoD 56 里也有一份同串）
    (
        r"""    from: "packNpmManually",
    to:   "packNpmDisabled" """.rstrip(" "),
        r"""    from: "setting.packNpmManually",
    to:   "setting.packNpmDisabled" """,
    ),
    # 守卫：锚点不唯一 -> 明确报「打歪了」，不冒充「漏网」
    (
        r"""  const src = fs.readFileSync(f, "utf8");
  if (src.indexOf(m.from) < 0){
    console.log("✗ " + m.id + " 变异没打上（源码已变，锚点失配）：" + m.desc);
    missed.push(m.id + "（锚点失配）");
    continue;
  }
  fs.writeFileSync(f, src.replace(m.from, m.to));""",
        r"""  const src = fs.readFileSync(f, "utf8");
  if (src.indexOf(m.from) < 0){
    console.log("✗ " + m.id + " 变异没打上（源码已变，锚点失配）：" + m.desc);
    missed.push(m.id + "（锚点失配）");
    continue;
  }
  // ⚠️ **锚点必须唯一** —— 同一串在文件里出现两次时，String.replace 只改第一处，
  //   变异会「打在被验章节之外的地方」，于是失败原因被误报成「断言没抓到」。
  //   实测 M18/M20 就是这样打歪的（PRD 里 DoD 文案与被验章节各有一份同串）。
  const hits = src.split(m.from).length - 1;
  if (hits > 1 && !m.all){
    console.log("✗ " + m.id + " 锚点不唯一（出现 " + hits + " 次，变异可能打在了错误位置）：" + m.desc);
    missed.push(m.id + "（锚点不唯一）");
    continue;
  }
  fs.writeFileSync(f, m.all ? src.split(m.from).join(m.to) : src.replace(m.from, m.to));""",
    ),
]


def main():
    with io.open(TARGET, encoding="utf-8") as f:
        src = f.read()

    misses = []
    for old, new in REPS:
        c = src.count(old)
        if c != 1:
            misses.append((c, old[:80]))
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
