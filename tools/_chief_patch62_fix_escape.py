# -*- coding: utf-8 -*-
"""第二十二批：修 selfcheck.js 里剩余的转义层级错误 + 加自指防线。

【根因】JS 里「正则字面量」和「字符串」里的转义层级**不一样**：
  - 正则字面量 /.../  —— 想要 ``\\d``（匹配数字）必须写**一个**反斜杠：``/\\d+/``；
  - 字符串（喂给 RegExp 构造器）—— 想要 ``\\d`` 必须写**两个**反斜杠：``"\\\\d+"``；
  - 字符串（喂给 split，表示换行）—— 必须写 ``"\\n"``（一个反斜杠），写 ``"\\\\n"`` 得到的是「反斜杠+n」两字符。

【本次三处】前两处（split 的 ``\\\\.`` 与 RegExp 的 ``\\\\\\\\s``）已在 patch61 修掉；
剩下两处是**同一个断言里的同一类错误**：
  - ``sec.split("\\\\n")``   → 拆的是「反斜杠+n」，整段 PRD 变成 1 行 → 一条 DoD 都解析不出；
  - ``line.match(/^(\\\\d+)\\\\.\\\\s+(.+)$/)`` → 正则字面量里多了一层 → 匹配不到数字 → 同上。

【为什么不再只靠真实 PRD】真实 PRD 解析不出 DoD 时，症状是「未解析到任何 DoD」，
看起来像**数据坏了**，实际是**代码的转义层级错了** —— 定位成本极高（本次就是）。
所以把解析逻辑抽成独立函数 ``parseDoDNumbers(text)``，并用**合成样本**单独钉死它的语义：
合成样本里放一条「第 1 条 / 第 2 条 / 一行非编号 / 第 4 条」，
一旦转义层级再错，**不依赖真实 PRD** 就会立刻红，且报错信息直指「解析器本身不可用」。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

SELF_REPS = [
    # ① 抽出解析器 + 新增合成样本自检（插在 DoD 编号断言之前）
    (
        r"""check("PRD §13 的 DoD 编号必须升序且连续（人读语义位置不得错位）", () => {""",
        r"""/**
 * 解析 PRD §13 的 DoD 条目 → [{no, title}]。
 * ⚠️ 为什么单独抽成函数 + 另配**合成样本**断言（Chief 第二十二批）：
 *   这段解析曾因**转义层级写错**而整体失效 ——
 *     · 正则字面量里写 `\\d` → 正则引擎收到的是「字面反斜杠 + d」→ 匹配不到数字；
 *     · 字符串里写 `"\\n"` 传给 split → 拆的是「反斜杠 + n」两个字符 → 整段 PRD 变成 1 行。
 *   两种错法症状**完全一样**：一条 DoD 都解析不出来。
 *   而当时只有真实 PRD 一个输入 → 报错信息是「未解析到任何 DoD」，
 *   看起来像**数据坏了**，实际是**代码错了** —— 定位成本极高。
 *   现在合成样本独立钉死语义：转义层级再错，**不依赖真实 PRD** 就红，且报错直指「解析器本身不可用」。
 * ⚠️ 转义层级规则（写这类代码时对着抄）：
 *   · 正则字面量 /.../ 要匹配数字 → 写**一个**反斜杠 `/^(\d+)\./`；
 *   · 字符串喂给 RegExp 构造器要匹配数字 → 写**两个**反斜杠 `"^(\\d+)\\."`；
 *   · 字符串喂给 split 表示换行 → 写 `"\\n"`（**一个**反斜杠）。
 */
function parseDoDNumbers(text){
  const nos = [];
  text.split("\n").forEach((line) => {
    const m = line.match(/^(\d+)\.\s+(.+)$/);
    if (m) nos.push({ no: Number(m[1]), title: m[2].trim() });
  });
  return nos;
}

check("DoD 编号解析器本身可用（合成样本自检，不依赖真实 PRD）", () => {
  const sample = "1. 第一条\n2. 第二条：带冒号\n3. 第三条\nx. 这行不是编号\n4. 第四条";
  const nos = parseDoDNumbers(sample);
  assert(nos.length === 4, "合成样本应解析出 4 条，实际 " + nos.length +
         " 条（转义层级错时为 0 条；非编号行误命中时会 > 4）");
  assert(nos[0].no === 1 && nos[0].title === "第一条", "第 1 条解析错误：" + JSON.stringify(nos[0]));
  assert(nos[1].no === 2 && nos[1].title === "第二条：带冒号", "第 2 条解析错误：" + JSON.stringify(nos[1]));
  assert(nos[2].no === 3 && nos[2].title === "第三条", "第 3 条解析错误：" + JSON.stringify(nos[2]));
  assert(nos[3].no === 4 && nos[3].title === "第四条", "第 4 条解析错误：" + JSON.stringify(nos[3]));
});

check("PRD §13 的 DoD 编号必须升序且连续（人读语义位置不得错位）", () => {""",
    ),
    # ②③ 合并为一个原子 rep：删掉旧的内联解析（`const nos = []` + split + match），
    #      换成 parseDoDNumbers(sec)。
    #      ⚠️ 必须合并成一条：若拆成两条，第二条的 old（"const nos = [];\n  const nos = ..."）
    #      只在第一条生效后才存在 → 幂等判据会把它判成「歧义」而整体退出。
    (
        r"""  const nos = [];
  sec.split("\\n").forEach((line) => {
    const m = line.match(/^(\\d+)\\.\\s+(.+)$/);
    if (m) nos.push({ no: Number(m[1]), title: m[2].trim() });
  });""",
        r"""  const nos = parseDoDNumbers(sec);""",
    ),
    # ④ 关键标识清单加入 parseDoDNumbers（重复定义检查）
    (
        r"""  for (const fn of ["visibleHTML", "resetEmptyLedger", "toastSeq", "lastToast", "clearToasts"]){""",
        r"""  for (const fn of ["visibleHTML", "resetEmptyLedger", "toastSeq", "lastToast", "clearToasts", "parseDoDNumbers"]){""",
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
