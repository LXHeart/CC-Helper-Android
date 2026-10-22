# -*- coding: utf-8 -*-
"""按行号区间打印文件内容（评审取证用）。用法：python3 tools/_chief_show.py <file> <a> <b> [a b ...]"""
import io
import sys

p = sys.argv[1]
L = io.open(p, encoding="utf-8").read().split("\n")
for i in range(2, len(sys.argv), 2):
    a = int(sys.argv[i]); b = int(sys.argv[i + 1])
    print("### %s lines %d-%d" % (p, a, b))
    for j in range(a - 1, min(b, len(L))):
        print(j + 1, repr(L[j][:240]))
    print()
