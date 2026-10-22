# -*- coding: utf-8 -*-
"""一次性排查：报告 patch52 每个 rep 在当前文件中的 old/new 命中数。"""
import io, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib.util

spec = importlib.util.spec_from_file_location(
    "p52", os.path.join(os.path.dirname(os.path.abspath(__file__)), "_chief_patch52_r9_voice.py"))
p52 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p52)

for label, target, reps in (("PROTO", p52.PROTO, p52.PROTO_REPS),
                            ("PRD", p52.PRD, p52.PRD_REPS)):
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    print("=== %s ===" % label)
    for i, (old, new) in enumerate(reps):
        co = src.count(old)
        cn = src.count(new)
        status = "APPLIED" if co == 0 and cn >= 1 else ("READY" if co == 1 else "??")
        if co > 1 or (co == 0 and cn == 0):
            status = "AMBIG"
        print("  %-2d old=%d new=%d  %s  | %s" % (i, co, cn, status, old.replace("\n", " ")[:60]))
