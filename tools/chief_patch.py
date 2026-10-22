# -*- coding: utf-8 -*-
"""统一补丁应用器 —— 修两个补丁框架缺陷。

【缺陷 1：rep 之间的顺序依赖】
    幂等判据是**逐 rep 独立**判定的：
        cn == 1 and (co == 0 or old in new)  → 跳过（已应用）
        co == 1 and cn == 0                   → 应用
        否则                                    → 歧义，报错退出
    但当 **rep B 的 old 只在 rep A 应用后才存在**时 → B 的 old 命中 0 次 → 判成「歧义」→ 整体退出。
    实测（patch62）：rep#2 的 old 是 `const nos = [];\\n  const nos = parseDoDNumbers(sec);`，
    它只在 rep#1 应用后才出现 → 第一次跑 MISS → **永不收敛**。
    → 修法：**预演 + 自动合并**：先在内存副本上试跑全部 rep；
      若某个 rep 的 old 只在**前序 rep 应用后**才出现，则把这一段
      合并成「整段前后状态」的一条 rep。

【缺陷 2：rep 之后的全局后处理会改写 rep 的 new 文本】
    若脚本在 reps 之后还有「全局后处理」（如 patch55 的 `global_replace`），
    后处理会改写 rep 写入的 new 文本 → 下次运行时该 rep 的 new 已不存在 →
    若用「new 是否存在」判幂等 → cn 变 0 → **重复应用**
    （patch55 曾造成 `visibleHTML()` 重复定义两份，被测试官抓到）。
    → 修法：幂等判据**只靠「old 是否还在」**：
        co == 0 → old 已被消费 → 已应用过 → 跳过；
        co == 1 → 需要应用；
        co >  1 → 歧义 → 报错退出。
      这样「rep + 后处理」的组合天然幂等。

【用法】
    from chief_patch import apply_with_dep
    apply_with_dep(target, reps, label, post=None)
    - reps: [(old, new), ...]
    - post: 可选，函数 (src) -> src，在**所有 rep 之后**执行
"""
import io
import os
import sys


def _read(p):
    with io.open(p, encoding="utf-8") as f:
        return f.read()


def _write(p, s):
    with io.open(p, "w", encoding="utf-8") as f:
        f.write(s)


def _diff_span(a, b):
    """求 a→b 的差异区间，返回 (lo, a[lo:hi_a], b[lo:hi_b])。"""
    lo = 0
    n = min(len(a), len(b))
    while lo < n and a[lo] == b[lo]:
        lo += 1
    hi_a, hi_b = len(a), len(b)
    while hi_a > lo and hi_b > lo and a[hi_a - 1] == b[hi_b - 1]:
        hi_a -= 1
        hi_b -= 1
    return lo, a[lo:hi_a], b[lo:hi_b]


def apply_with_dep(target, reps, label, post=None, root=None):
    """应用 reps（可带后处理 post），返回 (applied, skipped)。"""
    root = root or os.path.dirname(os.path.dirname(os.path.abspath(target)))
    src = _read(target)

    # ---- 预演：判断是否有顺序依赖 ----
    probe = src
    chain = []          # [(idx, pre_state, post_state)]
    miss_at = None
    for idx, (old, new) in enumerate(reps):
        co = probe.count(old)
        if co == 0:
            continue
        if co == 1:
            nxt = probe.replace(old, new, 1)
            chain.append((idx, probe, nxt))
            probe = nxt
            continue
        # co > 1 → 歧义；但也可能是因为 old 只在前序 rep 应用后才存在
        miss_at = idx
        break

    if miss_at is not None:
        # 看这个 rep 的 old 是否在**某个前序快照**里存在（即它依赖前序 rep）
        old = reps[miss_at][0]
        found = None
        for j, pold, pnew in chain:
            if old in pnew and old not in pold:
                found = j
                break
        if found is None:
            sys.stderr.write(
                "MISS %s rep#%d：old 命中 %d 次且无法自动合并（歧义）\n"
                % (label, miss_at, probe.count(old)))
            sys.exit(1)
        # 合并 found..miss_at 这一段：取「该段应用前」与「该段应用后」的差异区间
        pre_state = chain[found][1]        # found 应用后的文本
        post_state = probe                 # miss_at 之前的文本（该段尚未应用）
        lo, seg_old, seg_new = _diff_span(pre_state, post_state)
        if seg_old == "":
            # 纯插入：取一个可定位的锚点
            anchor = post_state[lo:lo + 1] if lo < len(post_state) else ""
            if anchor == "":
                sys.stderr.write("MISS %s rep#%d：无法为纯插入构造锚点\n" % (label, miss_at))
                sys.exit(1)
            merged_reps = (reps[:found]
                           + [(anchor, seg_new + anchor)]
                           + reps[miss_at + 1:])
        else:
            merged_reps = (reps[:found]
                           + [(seg_old, seg_new)]
                           + reps[miss_at + 1:])
        return _apply(target, merged_reps, label, post, root)

    return _apply(target, list(reps), label, post, root)


def _apply(target, reps, label, post, root):
    src = _read(target)
    applied, skipped = 0, 0
    out = src
    for idx, (old, new) in enumerate(reps):
        # ⚠️ 幂等判据**只靠「old 是否还在」**：
        #   post（全局后处理）会把 rep 写入的 new 改写掉 → new 再也找不回来
        #   → 若用 new 判断，下次运行 cn=0 → **重复应用**（缺陷 2 的成因）。
        co = out.count(old)
        if co == 0:
            skipped += 1
            continue
        if co > 1:
            sys.stderr.write("MISS %s rep#%d：old 命中 %d 次（歧义）\n" % (label, idx, co))
            sys.exit(1)
        out = out.replace(old, new, 1)
        applied += 1
    if post:
        out = post(out)
    if out != src:
        _write(target, out)
    print("OK %-6s %d applied, %d already-applied(skipped) -> %s"
          % (label, applied, skipped, os.path.relpath(target, root)))
    return applied, skipped
