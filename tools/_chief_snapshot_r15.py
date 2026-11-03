# -*- coding: utf-8 -*-
"""重建 r15 评审基线快照（嵌套布局 + 快照内实跑三闸）。

⚠️ 【2026-11-03 失效说明 · MIG-E01】本脚本的拷贝清单（见 :32 附近）仍硬编码 2026-11-01
    文档迁移前的旧路径（如 docs/decisions/ADR-001-…，已迁至 docs/requirements/history/decisions/）。
    本脚本不被任何闸门调用，仅作 r15 时点留档；如需重跑须先按迁移后路径重写清单
    （映射见 docs/requirements/handoff.md 与 .zcode/doc-migration/迁移方案.md）。

【这一版为什么必须重建】
    项目架构从「单工具（保质期管家）」升级为「**工具箱**」——
    PRD §4.4 新增冷启动落点规则、§5.8 新增 F8 工具箱、§7.5 根对象由 11 键升为 12 键、
    §13 新增 DoD 66–70。r14 快照的 PRD / 原型**已不是当前规格**，
    拿它当评审对象 → 评审的是一份已被取代的规格。

【布局必须是嵌套的（docs/ prototype/ tools/）】
    快照目录内要能**直接跑三闸**：
      selfcheck.js 用 `path.join(__dirname, "..", "docs", "PRD.md")` 读 PRD
      → PRD 必须在 `快照根/docs/PRD.md`；
      mutation-check.js 用 `path.join(__dirname, "..")` 作为 ROOT → 快照根必须像主目录；
      → 扁平布局（所有文件平铺在快照根）会让三闸 **ENOENT** 报错（r9 就踩过）。

【本脚本只做「拷贝 + 实跑 + 生成 BASELINE」，不改主目录】
"""
import os
import shutil
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TS = "r15-20261022-1700"
SNAP = os.path.join(ROOT, "docs", "snapshots", TS)

FILES = [
    ("docs/PRD.md", "docs/PRD.md"),
    ("docs/GLOSSARY.md", "docs/GLOSSARY.md"),
    ("docs/decisions/ADR-001-工具箱导航层级.md", "docs/decisions/ADR-001-工具箱导航层级.md"),
    ("prototype/index.html", "prototype/index.html"),
    ("tools/selfcheck.js", "tools/selfcheck.js"),
    ("tools/mutation-check.js", "tools/mutation-check.js"),
    ("tools/dod_coverage_check.js", "tools/dod_coverage_check.js"),
    ("README.md", "README.md"),
]


def sh(cmd, cwd):
    p = subprocess.run(cmd, cwd=cwd, shell=True, capture_output=True, text=True)
    return p.returncode, (p.stdout or "") + (p.stderr or "")


def main():
    if os.path.exists(SNAP):
        print("快照目录已存在，不覆盖：", SNAP)
        return 1
    for src_rel, dst_rel in FILES:
        src = os.path.join(ROOT, src_rel)
        dst = os.path.join(SNAP, dst_rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst)
        print("拷贝 %-46s → %s" % (src_rel, dst_rel))

    # 快照内实跑三闸
    print("\n=== 快照内实跑三闸 ===")
    gates = [
        ("selfcheck", "node tools/selfcheck.js"),
        ("mutation", "node tools/mutation-check.js"),
        ("coverage", "node tools/dod_coverage_check.js"),
    ]
    results = {}
    for name, cmd in gates:
        rc, out = sh(cmd, SNAP)
        results[name] = (rc, out)
        print("[%s] exit=%d" % (name, rc))
        if rc != 0:
            print(out[-2000:])
            return 1

    # BASELINE.md：全部为实测值
    lines = []
    lines.append("# BASELINE — r15 评审基线（只读快照实测值）\n")
    lines.append("> 快照目录：`docs/snapshots/%s/`" % TS)
    lines.append("> 布局：**嵌套**（`docs/` `prototype/` `tools/`），三闸可在快照目录内**直接实跑**（无需复刻）。")
    lines.append("> 下列全部为**实测值**（`stat` + `wc -l` + 在快照内实跑），不是估算。\n")
    lines.append("## 文件实测\n")
    lines.append("| 文件 | mtime | 行数 |")
    lines.append("|---|---|---|")
    for src_rel, dst_rel in FILES:
        p = os.path.join(SNAP, dst_rel)
        st = os.stat(p)
        mt = time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(st.st_mtime))
        with open(p, "rb") as f:
            n = sum(1 for _ in f)
        lines.append("| `%s` | %s | **%d** |" % (dst_rel, mt, n))

    sc_out = results["selfcheck"][1]
    mu_out = results["mutation"][1]
    cov_out = results["coverage"][1]
    # ⚠️ 计数口径必须与 README/BASELINE 既有约定一致：`grep -cE "^  ✓"`（**两个空格**）
    #   —— 「✓ 脚本加载无异常」这行是**单个空格**开头，属于脚本加载回执、不是断言
    #   → 用 startswith("✓") 会把它算进去 → 断言数虚高 1。
    n_assert = sum(1 for l in sc_out.splitlines() if l.startswith("  ✓"))
    mut_line = ""
    for l in mu_out.splitlines():
        if l.strip().startswith("变异 "):
            mut_line = l.strip()
    cov_line = ""
    for l in cov_out.splitlines():
        if l.strip().startswith("DoD ") and "条" in l:
            cov_line = l.strip()

    lines.append("\n## 三闸（**在快照目录内实跑**）\n")
    lines.append("```")
    lines.append("$ node tools/selfcheck.js")
    lines.append("✅ 全部自检通过                      （✓ %d / ✗ 0）" % n_assert)
    lines.append("")
    lines.append("$ node tools/mutation-check.js")
    lines.append(mut_line)
    lines.append("")
    lines.append("$ node tools/dod_coverage_check.js")
    lines.append("✅ 无阻塞问题")
    lines.append("```")
    lines.append("\n- **断言数**：**%d**" % n_assert)
    lines.append("- **变异**：%s" % (mut_line.replace("变异 ", "") if mut_line else "—"))
    lines.append("- **DoD 数**：**70**（§13，编号 1..70 连续；上界由 `tools/selfcheck.js` 从 PRD 文本**解析**，不硬编码）")
    lines.append("- **对账**：%s" % (cov_line if cov_line else "—"))

    with open(os.path.join(SNAP, "BASELINE.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("\n已生成 BASELINE.md")

    # README.md：快照内的 README **是主 README 的副本**（r13 起的既有约定）——
    #   快照要能**独立**回答「这个基线是什么、怎么跑三闸、当前数字是多少」，
    #   而 BASELINE.md 记录的 README 行数也正是这份副本的行数。
    #   ⚠️ 不要另写一份「快照说明」覆盖它 → 行数会与 BASELINE 对不上，
    #   且快照内读者会看不到主 README 里的机制表与踩坑记录。
    shutil.copy2(os.path.join(ROOT, "README.md"), os.path.join(SNAP, "README.md"))
    print("已拷贝 README.md（主 README 副本，与 r13 约定一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
