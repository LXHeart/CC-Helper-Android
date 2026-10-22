# -*- coding: utf-8 -*-
"""一次性排查：比对 patch55 的 rep#1 / rep#7 old 串与文件实际内容的差异。"""
import io, os, difflib, importlib.util

spec = importlib.util.spec_from_file_location(
    "p55", os.path.join(os.path.dirname(os.path.abspath(__file__)), "_chief_patch55_r9_assertions.py"))
p55 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p55)

with io.open(p55.SELF, encoding="utf-8") as f:
    src = f.read()

for idx in (1, 7):
    old, new = p55.SELF_REPS[idx]
    print("=" * 60)
    print("rep#%d  old 长度 %d" % (idx, len(old)))
    # 找最相似的片段
    lines = src.split("\n")
    head = old.split("\n")[0]
    for i, ln in enumerate(lines):
        if head.strip() and head.strip() in ln:
            ctx = "\n".join(lines[max(0, i-1):i+8])
            print("--- 文件第 %d 行附近 ---" % (i+1))
            for d in difflib.unified_diff(old.split("\n"), ctx.split("\n"),
                                          "OLD(脚本)", "FILE(实际)", lineterm="", n=1):
                print(d)
            break
    else:
        print("!! 连首行都没找到：", head)
