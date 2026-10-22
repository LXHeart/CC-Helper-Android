# -*- coding: utf-8 -*-
"""第三十七批（修正版）：修 M15 被写坏的 `to` 行。

【背景】上一版脚本的 NEW 串少了一层转义（`\\"` 写成 `\"`）→ 写入后 M15 的 `to` 行变成
    `to:   "    DB.analytics = next;\n    track("analytics_toggle\", ...`
    → JS 字符串提前终止 → **整个 mutation-check.js 语法错误**。
    → 本脚本按**行**定位并整行替换，避免再次手写转义。

【⚠️ 本批的教训（值得记住）】
    在 Python 里拼「JS 字符串字面量」时，**转义层数极易错**（已踩 3 次：
    patch63 的 `\\"`、patch77 的 `\\"`、本次）。
    → **可靠做法**：不手写整串，而是**从目标文件里读出原文**再按行替换，
      或用「锚点 + 行首行尾」定位后整行重建。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

with io.open(MUT, encoding="utf-8") as f:
    src = f.read()

# 定位 M15 块里的 `to:` 行（含损坏的 track("analytics_toggle"）
# ⚠️ 用**行级**定位：M15 块内第一条以 `    to:   ` 开头的行就是损坏行
blk_start = src.find('    id: "M15",')
if blk_start < 0:
    sys.stderr.write("MISS: 未找到 M15 块\n")
    sys.exit(1)
blk_end = src.find("  },", blk_start)
block = src[blk_start:blk_end]

to_start = block.find("\n    to:   ")
if to_start < 0:
    sys.stderr.write("MISS: M15 块内未找到 to 行\n")
    sys.exit(1)
to_start += 1
to_end = block.index("\n", to_start)
old_line = block[to_start:to_end]

if 'analytics_toggle' not in old_line:
    sys.stderr.write("MISS: to 行不是 analytics_toggle 那行：%s\n" % old_line)
    sys.exit(1)

# 正确的行：JS 字符串里的双引号必须写成 \"（一个反斜杠）
new_line = (
    '    to:   "    DB.analytics = next;\\n'
    '    track(\\"analytics_toggle\\", { enabled: String(next) }, { omitItemCount: true, force: true });"'
)

src = src.replace(old_line, new_line, 1)

# 校验：整块必须是合法 JS 字符串（引号成对）
blk_start = src.find('    id: "M15",')
blk_end = src.find("  },", blk_start)
block = src[blk_start:blk_end]
if block.count('\\"') % 2 != 0:
    sys.stderr.write("M15 块内转义引号数量为奇数 → 仍不合法\n")
    sys.exit(1)

with io.open(MUT, "w", encoding="utf-8") as f:
    f.write(src)
print("OK MUT   1 line repaired -> tools/mutation-check.js")
print("   new:", new_line[:120])
