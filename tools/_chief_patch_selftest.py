# -*- coding: utf-8 -*-
"""chief_patch.apply_with_dep 的自测：验证两个缺陷都被修掉。

【缺陷 1】rep 顺序依赖 → 预演 + 自动合并
【缺陷 2】rep 之后的全局后处理改写 new 文本 → 幂等判据在 post 之后判定

⚠️ 本自测必须在**临时目录**里跑，不得碰项目文件。
"""
import os
import shutil
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__))))
from chief_patch import apply_with_dep   # noqa: E402

TMP = tempfile.mkdtemp(prefix="chief-patch-selftest-")


def case(name, fn):
    d = os.path.join(TMP, name)
    os.makedirs(d, exist_ok=True)
    try:
        fn(d)
        print("  PASS  %s" % name)
        return True
    except AssertionError as e:
        print("  FAIL  %s → %s" % (name, e))
        return False


def p(d, content):
    f = os.path.join(d, "f.txt")
    with open(f, "w", encoding="utf-8") as fh:
        fh.write(content)
    return f


ok = True

# ============================================================
# 缺陷 1：rep 顺序依赖
# ============================================================
def t_dep(d):
    f = p(d, "AAA\nBBB\n")
    reps = [
        ("AAA\n", "AAA2\n"),
        # rep#2 的 old 只在 rep#1 应用后才存在
        ("AAA2\nBBB\n", "AAA2\nBBB2\n"),
    ]
    apply_with_dep(f, reps, "T1")
    got = open(f, encoding="utf-8").read()
    assert got == "AAA2\nBBB2\n", "第一次应用结果不对：%r" % got
    # 第二次必须完全跳过（幂等）
    a, s = apply_with_dep(f, reps, "T1")
    assert a == 0 and s == 2, "第二次应全部跳过，实际 applied=%d skipped=%d" % (a, s)
    got2 = open(f, encoding="utf-8").read()
    assert got2 == "AAA2\nBBB2\n", "第二次内容被改动了：%r" % got2


ok = case("缺陷1-rep顺序依赖", t_dep) and ok


# ============================================================
# 缺陷 2：后处理改写 new 文本
# ============================================================
def t_post(d):
    f = p(d, "KEEP\n")

    def post(s):
        # 全局后处理：把所有 "X" 改成 "Y"
        return s.replace("X", "Y")

    reps = [("KEEP\n", "KEEPX\n")]
    apply_with_dep(f, reps, "T2", post=post)
    got = open(f, encoding="utf-8").read()
    assert got == "KEEPY\n", "第一次结果不对：%r" % got
    # 关键：第二次必须跳过（若判据在 post 之前判 → new='KEEPX' 不存在 → 会重复应用）
    a, s = apply_with_dep(f, reps, "T2", post=post)
    assert a == 0, "第二次不应再应用，实际 applied=%d" % a
    got2 = open(f, encoding="utf-8").read()
    assert got2 == "KEEPY\n", "第二次内容被改动了（重复应用）：%r" % got2


ok = case("缺陷2-后处理改写new文本", t_post) and ok


# ============================================================
# 回归：普通 rep 仍然幂等
# ============================================================
def t_plain(d):
    f = p(d, "X\nY\n")
    reps = [("X\n", "Z\n")]
    apply_with_dep(f, reps, "T3")
    apply_with_dep(f, reps, "T3")
    apply_with_dep(f, reps, "T3")
    got = open(f, encoding="utf-8").read()
    assert got == "Z\nY\n", "普通 rep 不幂等：%r" % got


ok = case("回归-普通rep幂等", t_plain) and ok

# ============================================================
# 回归：歧义必须报错而不是静默通过
# ============================================================
def t_ambig(d):
    f = p(d, "X\nX\n")   # old 出现 2 次 → 歧义
    reps = [("X\n", "Z\n")]
    try:
        apply_with_dep(f, reps, "T4")
    except SystemExit:
        return
    raise AssertionError("歧义情况应当报错退出，而不是静默通过")


ok = case("回归-歧义必须报错", t_ambig) and ok

shutil.rmtree(TMP, ignore_errors=True)
print("")
print("chief_patch 自测：%s" % ("全部通过" if ok else "存在失败"))
sys.exit(0 if ok else 1)
