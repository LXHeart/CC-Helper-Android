# -*- coding: utf-8 -*-
"""第二十四批（续）：把 mutation-check.js 的 M45/M47/M48/M49 变异目标同步到新的纯函数位置。

【为什么单独一个脚本】
    patch64 的 SELF 部分已成功落地（8 条），但 MUT 部分因为**转义层数**不匹配而整体退出
    （MISS → sys.exit(1) → 文件未写盘）。为避免重跑 SELF 部分产生歧义，
    这里只处理 MUT，且用**逐条独立**的替换 + 明确的「期望计数」校验。

【转义层数 —— 这是本批踩坑的核心】
    · selfcheck.js 是 **JS 源码** → 正则里的 ``\\s`` 只有**一个**反斜杠；
    · mutation-check.js 是 **JS 字符串字面量** → 要写出「一个反斜杠 + s」必须写**两个**反斜杠 ``\\\\s``；
    · Python 侧用 r-string 写「文件里真实存在的字节」：
        selfcheck.js 里的 ``\\s``       → Python r-string 写 ``\\\\s``
        mutation-check.js 里的 ``\\\\s`` → Python r-string 写 ``\\\\\\\\s``
    本脚本不手写这些串，而是**直接从文件里读出旧串**再改 —— 彻底绕开手写转义。

【各变异目标的新位置】
    M45 → findTautAssertions 里的 `if (/assert...`（缩进从 6 空格变 4 空格）
    M47 → findTautAssertions 里的 `else if (/assert...`（同上）
    M48 → coverageGaps 里的 `if (registry[n].asserts === 0) weak.push(n);`
          （原来变异的是「assert(weak.length===0)」那行 —— 那是**消费方**，
            删它只会让「弱断言」检查消失，但**不会**让检测器本身变弱 → 负向对照抓不到。
            改成变弱**检测器本体**（asserts===0 → asserts===-1），负向对照才抓得住。）
    M49 → isExempt 里的 `return exempt.some(...)`（同上，从消费方挪到本体）
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")


def read(p):
    with io.open(p, encoding="utf-8") as f:
        return f.read()


def write(p, s):
    with io.open(p, "w", encoding="utf-8") as f:
        f.write(s)


def replace_once(src, old, new, label):
    """替换并强制校验：old 必须恰好出现 1 次，new 替换后必须恰好出现 1 次。"""
    co = src.count(old)
    if co != 1:
        sys.stderr.write("MISS %s: old 出现 %d 次（期望 1）\n" % (label, co))
        sys.exit(1)
    out = src.replace(old, new, 1)
    cn = out.count(new)
    if cn != 1:
        sys.stderr.write("MISS %s: new 替换后出现 %d 次（期望 1）\n" % (label, cn))
        sys.exit(1)
    print("  OK %-6s 1 replaced" % label)
    return out


src = read(MUT)
before = src

# ---------- M45：恒真正则只认 true ----------
# 旧目标串（6 空格缩进）→ 新目标串（4 空格缩进，纯函数内部）
old_m45 = '    from: "      if (/assert'      # 仅用于定位，避免手写整段转义
i = src.find(old_m45)
if i < 0:
    sys.stderr.write("MISS M45: 找不到定位串\n"); sys.exit(1)
# 取出整行（到行尾）
line_start = i
line_end = src.index("\n", i)
old_line = src[line_start:line_end]
new_line = old_line.replace(
    '"      if (/assert', '"    if (/assert'
).replace(
    '"      if (/assert\\s', '"    if (/assert\\s'
)
# 上面 replace 可能已生效或未生效，做一次断言式检查
if '"      if (/assert' not in new_line:
    new_line = old_line.replace('      if (/assert', '    if (/assert')
src = replace_once(src, old_line, new_line, "M45")

# to 行也要同步缩进
old_to = '    to:   "      if (/assert\\s*\\\\(\\\\s*\\\\(?\\\\s*true\\\\b/.test(out)) taut.push(i + 1);"'
new_to = '    to:   "    if (/assert\\s*\\\\(\\\\s*\\\\(?\\\\s*true\\\\b/.test(out)) taut.push(i + 1);"'
if old_to in src:
    src = replace_once(src, old_to, new_to, "M45-to")
else:
    # 兜底：按行找 to 行
    j = src.find('    to:   "      if (/assert', src.find('    id: "M45"'))
    if j < 0:
        sys.stderr.write("MISS M45-to: 找不到 to 行\n"); sys.exit(1)
    e = src.index("\n", j)
    ol = src[j:e]
    nl = ol.replace('      if (/assert', '    if (/assert')
    src = replace_once(src, ol, nl, "M45-to")

# ---------- M47：恒真字符串形态判据被删 ----------
j = src.find('    from: "      else if (/assert', src.find('    id: "M47"'))
if j < 0:
    sys.stderr.write("MISS M47: 找不到 from 行\n"); sys.exit(1)
e = src.index("\n", j)
ol = src[j:e]
nl = ol.replace('      else if (/assert', '    else if (/assert')
src = replace_once(src, ol, nl, "M47")

j = src.find('    to:   "      // （变异：字符串形态不再判恒真）"', src.find('    id: "M47"'))
if j < 0:
    sys.stderr.write("MISS M47-to: 找不到 to 行\n"); sys.exit(1)
e = src.index("\n", j)
ol = src[j:e]
nl = ol.replace('      // （变异', '    // （变异')
src = replace_once(src, ol, nl, "M47-to")

# ---------- M48：改成「不检出零成功断言」 ----------
old_m48_block_start = '    id: "M48",'
i = src.find(old_m48_block_start)
if i < 0:
    sys.stderr.write("MISS M48: 找不到 M48 块\n"); sys.exit(1)
blk_start = i
blk_end = src.index("  },", i)
old_block = src[blk_start:blk_end]
new_block = (
    '    id: "M48",\n'
    '    desc: "【机制侧】覆盖对账器不再检出「零成功断言」的 DoD（掏空断言也能算已覆盖）",\n'
    '    file: "tools/selfcheck.js",\n'
    '    from: "    if (registry[n].asserts === 0) weak.push(n);",\n'
    '    to:   "    if (registry[n].asserts === -1) weak.push(n);"\n'
)
src = replace_once(src, old_block, new_block, "M48")

# ---------- M49：改成前缀匹配 ----------
old_m49_block_start = '    id: "M49",'
i = src.find(old_m49_block_start)
if i < 0:
    sys.stderr.write("MISS M49: 找不到 M49 块\n"); sys.exit(1)
blk_start = i
blk_end = src.index("  },", i)
old_block = src[blk_start:blk_end]
new_block = (
    '    id: "M49",\n'
    '    desc: "【机制侧】热区 EXEMPT 改回前缀匹配（借豁免类名即可逃逸）",\n'
    '    file: "tools/selfcheck.js",\n'
    '    from: "  return exempt.some(x => sel === x || sel.indexOf(x + \\" \\") === 0);",\n'
    '    to:   "  return exempt.some(x => sel === x || sel.indexOf(x) === 0);"\n'
)
src = replace_once(src, old_block, new_block, "M49")

if src == before:
    sys.stderr.write("NO-OP: 没有任何改动\n"); sys.exit(1)

write(MUT, src)
print("OK MUT   5 blocks updated -> tools/mutation-check.js")
