# -*- coding: utf-8 -*-
"""诊断：M46 变异打上后，负向对照为什么没红？直接跑变异后的 selfcheck 并看那条对照的输出。"""
import io, os, shutil, subprocess, sys, tempfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

tmp = tempfile.mkdtemp(prefix="m46-")
shutil.copytree(ROOT, os.path.join(tmp, "base"), ignore=shutil.ignore_patterns("node_modules", ".git"))

f = os.path.join(tmp, "base", "tools", "selfcheck.js")
src = io.open(f, encoding="utf-8").read()
old = '    .replace(/<!--[\\s\\S]*?-->/g, "")'
new = '    .replace(/NOTHING/g, "")'
assert src.count(old) == 1, src.count(old)
io.open(f, "w", encoding="utf-8").write(src.replace(old, new, 1))

r = subprocess.run([sys.executable and "node", "tools/selfcheck.js"],
                   cwd=os.path.join(tmp, "base"), capture_output=True, text=True)
out = r.stdout + r.stderr
print("=== 变异后自检中与 visibleHTMLOf 相关的行 ===")
for ln in out.split("\n"):
    if "visibleHTMLOf" in ln or "剥掉注释" in ln:
        print(ln)
print("=== 是否整体失败 ===")
print("FAIL" if "自检失败" in out else "PASS (全绿 → 变异确实漏网)")
print("=== 尾�� ===")
print("\n".join(out.split("\n")[-6:]))
