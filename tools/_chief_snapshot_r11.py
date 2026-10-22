# -*- coding: utf-8 -*-
"""重建 r11 评审基线快照（嵌套布局 + 快照内实跑三闸）。

【为什么必须重建】
    r10 快照（2026-10-22 11:03）之后主目录持续演进了 40 余个补丁：
    §1.3 秒数撤销、空态文案收窄、可恢复性告知（DoD 61）、埋点 device_id 兜底（DoD 62）、
    写盘回滚在小程序端是死代码、日期输入合法性、逐底色对比度……
    → r10 快照已**落后于**主目录，评审基线不再成立。

【布局必须是嵌套的（docs/ prototype/ tools/）】
    快照目录内要能**直接跑三闸**：
      selfcheck.js 用 `path.join(__dirname, "..", "docs", "PRD.md")` 读 PRD
      → PRD 必须在 `快照根/docs/PRD.md`；
      mutation-check.js 用 `path.join(__dirname, "..")` 作为 ROOT → 快照根必须像主目录；
      → 扁平布局（所有文件平铺在快照根）会让三闸 **ENOENT** 报错（r9 就踩过）。

【本脚本只做「拷贝 + 实跑 + 生成 BASELINE/DELTA」，不改主目录】
"""
import io
import os
import shutil
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TS = "r11-20261022-1200"
SNAP = os.path.join(ROOT, "docs", "snapshots", TS)

FILES = [
    ("docs/PRD.md", "docs/PRD.md"),
    ("prototype/index.html", "prototype/index.html"),
    ("tools/selfcheck.js", "tools/selfcheck.js"),
    ("tools/mutation-check.js", "tools/mutation-check.js"),
    ("tools/dod_coverage_check.js", "tools/dod_coverage_check.js"),
    ("README.md", "README.md"),
]


def sh(cmd, cwd):
    return subprocess.run(cmd, cwd=cwd, shell=True, capture_output=True, text=True)


def main():
    if os.path.exists(SNAP):
        print("快照已存在：%s（请先处理）" % SNAP)
        return 1
    os.makedirs(SNAP, exist_ok=True)
    for src, dst in FILES:
        s = os.path.join(ROOT, src)
        d = os.path.join(SNAP, dst)
        os.makedirs(os.path.dirname(d), exist_ok=True)
        shutil.copy2(s, d)
        print("copy  %-32s -> %s" % (src, dst))

    # ---- 快照内实跑三闸 ----
    print("\n=== 快照内实跑三闸 ===")
    results = {}
    for name, cmd in (
        ("selfcheck", "node tools/selfcheck.js"),
        ("mutation", "node tools/mutation-check.js"),
        ("coverage", "node tools/dod_coverage_check.js"),
    ):
        r = sh(cmd, SNAP)
        out = (r.stdout or "") + (r.stderr or "")
        results[name] = (r.returncode, out)
        tail = [l for l in out.split("\n") if l.strip()][-3:]
        print("[%s] exit=%s" % (name, r.returncode))
        for l in tail:
            print("   " + l[:120])

    ok = all(rc == 0 for rc, _ in results.values())
    print("\n快照内三闸：%s" % ("全部通过" if ok else "存在失败"))

    # ---- 实测时间戳与行数（BASELINE 必须写实测值，不写声明值） ----
    stats = []
    for src, dst in FILES:
        p = os.path.join(SNAP, dst)
        st = os.stat(p)
        mt = time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(st.st_mtime))
        with io.open(p, encoding="utf-8") as f:
            lines = sum(1 for _ in f)
        stats.append((dst, mt, lines))
    return 0 if ok else 1, stats, results


if __name__ == "__main__":
    r = main()
    if isinstance(r, int):
        sys.exit(r)
    _, stats, results = r
    # 把实测数据写到临时 JSON，供后续脚本生成 BASELINE
    import json
    with io.open(os.path.join(SNAP, "_stats.json"), "w", encoding="utf-8") as f:
        json.dump({"stats": stats,
                   "gates": {k: {"rc": v[0], "tail": [l for l in v[1].split("\n") if l.strip()][-4:]}
                             for k, v in results.items()}},
                  f, ensure_ascii=False, indent=2)
    print("stats -> %s" % os.path.join(SNAP, "_stats.json"))
