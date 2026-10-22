# -*- coding: utf-8 -*-
"""第十批 C-2：自检判据自身的两个假红（第八轮 测试官 + 交互师）。

1) DoD 39 热区判据：字面量 `4[4-9]px` 把 height:66px / 58px / 56px 全判成「不达标」-> 改为数值比较 ≥44。
2) DoD→断言 对账里的「禁恒真断言」：它扫到了**自己**（注释里的 assert(true) + 断言 message）-> 改为逐行剥注释/字符串后再匹配。
"""
import io, os, sys

TARGET = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools", "selfcheck.js")

REPS = [
    (
        """  const tooSmall = rules.filter(r => {
    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x) === 0)) return false;
    return !/min-height\\s*:\\s*4[4-9]px/.test(r.body) && !/height\\s*:\\s*4[4-9]px/.test(r.body);
  });""",
        """  const tooSmall = rules.filter(r => {
    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x) === 0)) return false;
    // ⚠️ 判据必须**按数值比较 ≥44**，不能写字面量 `4[4-9]px` ——
    //   `.tab{height:66px}` / `.fab{height:58px}` / `.btn-primary{height:56px}` 全被判成「不达标」，
    //   而它们本来就超过 44px —— 这是**判据自身的假红**（假红比假绿更危险：会把正确实现当成缺陷去改）。
    //   CSS 语义上 min-height 与 height 取较大者，故「任一 ≥44 即达标」。
    //   正则用 `(?:^|[;{\\s])` 前缀，避免把 `line-height` / `max-height` 误当成高度声明。
    const hs = [];
    let m; const hre = /(?:^|[;{\\s])(?:min-height|height)\\s*:\\s*(\\d+(?:\\.\\d+)?)px/g;
    while ((m = hre.exec(r.body)) !== null) hs.push(parseFloat(m[1]));
    return !hs.some(n => n >= 44);
  });""",
    ),
    (
        """  const self = fs.readFileSync(__filename, "utf8");
  const taut = self.match(/assert\\(\\s*(true|1)\\b/g) || [];
  assert(taut.length === 0, "自检里不得出现恒真断言 assert(true) / assert(1)：" + taut.length + " 处");""",
        """  const self = fs.readFileSync(__filename, "utf8");
  // ⚠️ 必须**逐行剥掉注释与字符串**再匹配 ——
  //   否则这条检查会扫到**它自己**：上面的注释里写了 assert(true)、断言 message 里也写着 assert(true)，
  //   自己把自己判红（实测 3 处，全部是假阳性）。这类「检查器自指」是最容易被误当成真缺陷的一类假红。
  const taut = [];
  self.split("\\n").forEach((ln, i) => {
    const t = ln.trim();
    if (t.startsWith("//") || t.startsWith("*") || t.startsWith("/*")) return;   // 整行注释
    let code = ln.replace(/"(?:[^"\\\\]|\\\\.)*"/g, '""')
                 .replace(/'(?:[^'\\\\]|\\\\.)*'/g, "''")
                 .replace(/`(?:[^`\\\\]|\\\\.)*`/g, "``");
    code = code.replace(/\\/\\/.*$/, "");                                        // 行尾注释
    if (/assert\\(\\s*(true|1)\\b/.test(code)) taut.push(i + 1);
  });
  assert(taut.length === 0, "自检里不得出现恒真断言 assert(true) / assert(1)，行号：" + taut.join(","));""",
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
