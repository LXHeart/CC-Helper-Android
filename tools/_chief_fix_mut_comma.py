#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
通用修复器：变异清单里「上一条末尾缺逗号」的语法错误。

**成因**：往 JS 数组字面量尾部插入条目时，若锚点只取闭合符 `];`，
新条目与上一条之间就没有逗号 → `node --check` 报 `Unexpected token '{'`。
（保质期管家 r13 同一轮内连续踩 5 次：M79 / M82 / M85 / M88 / M94）

**修法**：在 `  }` 与下一行 `  {` 之间补一个逗号（只在该文件里出现这种模式时才改）。
"""
import re, sys, subprocess, os

def repair(path):
    src = open(path, encoding="utf8").read()
    # 模式：`  }` 紧跟 `  {`（对象数组里少一个逗号）
    fixed, n = re.subn(r"\n  \}\n  \{", "\n  },\n  {", src)
    if n == 0:
        print("  [SKIP] 无需修复")
        return 0
    open(path, "w", encoding="utf8").write(fixed)
    print("  [OK] 补了 %d 处逗号" % n)
    return n

if __name__ == "__main__":
    for p in sys.argv[1:]:
        print(p)
        repair(p)
        r = subprocess.run(["node", "--check", p], capture_output=True, text=True)
        print("  node --check:", "OK" if r.returncode == 0 else r.stderr.strip()[:200])
