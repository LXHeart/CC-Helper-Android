# -*- coding: utf-8 -*-
"""一次性排查：逐行比对 rep#1 的 old 与文件实际文本，打印 repr 级别的差异。"""
import io, os, importlib.util

spec = importlib.util.spec_from_file_location(
    "p55", os.path.join(os.path.dirname(os.path.abspath(__file__)), "_chief_patch55_r9_assertions.py"))
p55 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p55)

with io.open(p55.SELF, encoding="utf-8") as f:
    src = f.read()

old, new = p55.SELF_REPS[1]
old_lines = old.split("\n")
print("rep#1 old 行数 =", len(old_lines))
for i, l in enumerate(old_lines):
    print("  OLD[%2d] %r" % (i, l))

# 在文件里找每行（按顺序）
pos = 0
for i, l in enumerate(old_lines):
    j = src.find(l, pos)
    if j < 0:
        # 找文件里最接近的一行
        cand = [k for k, fl in enumerate(src.split("\n")) if fl.strip() and fl.strip() in l.strip()][:3]
        print("  !! OLD[%2d] 在文件中找不到；文件中相近的行号: %s" % (i, cand))
        for k in cand:
            print("       FILE[%d] %r" % (k, src.split("\n")[k]))
        break
    else:
        pos = j + len(l)
