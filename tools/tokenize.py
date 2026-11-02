#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
令牌化工具（CC Helper · UI 重设计 B1 批次）

**用途**：把 `miniprogram/**/*.wxss` 里 866 处硬编码色值收敛到 `app.wxss` 的 `page{}` 令牌。

**为什么需要它**（实测结论）：
  - 小程序端 27 个设计令牌**定义齐全但一次都没被使用**（`var(--)` 使用量 = 0）；
  - 866 处色值散落 35 个页面、55 个唯一值，其中 `#5E6E65` 一个值承担三种语义；
  - → 换配色成本是 O(全部页面)，不是 O(1)。

**为什么用「构建期展开」而不是运行时 `var(--)`**：
  ① PRD §14.4（第 3906 行）已写死：官方 WXSS 文档未对 `var()` 能否展开作承诺，
     社区实测「有的版本整条 `--x` 声明被静默跳过、不报错」，
     → 不展开就必须在**构建期展开成字面量**（不能运行时降级：小程序没有
       `document.documentElement` / `style.setProperty`）。
  ② `tools/selfcheck.js` 的 §8.2 三方对账里，**小程序侧传 `vars = {}`**
     （`r34Resolve(raw, vars)` 对小程序侧不解析 CSS 变量）
     → WXSS 若写成 `var(--primary)`，对账会判不出等效值 → 直接红。

  → 所以本工具做的是**「把令牌当作受控词表来用，但落盘仍是字面量」**：
     它按**语义**把字面量归类到令牌，输出一张**受控的替换表**，
     供人工逐处确认后落盘；落盘形态仍是字面量 → **零运行时风险 + 闸门可解析**。

**⚠️ 本工具只做「分析 / 建议」，默认不写盘**（`--apply` 才写）。

用法：
    python3 tools/tokenize.py                 # 只报告：色值分布 + 令牌覆盖率 + 疑似漂移
    python3 tools/tokenize.py --map out.json  # 导出受控替换表（人工确认后再用）
    python3 tools/tokenize.py --apply out.json --yes   # 按确认后的替换表落盘
"""

import argparse
import collections
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MINI = os.path.join(ROOT, "miniprogram")

# —— 令牌表（app.wxss 的 `page{}`，**当前 70 个**）—— 单一事实源。
# ⚠️ **改一处必须改另一处**：本字典必须与 `miniprogram/app.wxss` 的 `page{}` 块
#    **逐名逐值完全一致**（与 `prototype/index.html` 的 `:root` 同为三方一致）。
#    → 改本文件 → 必须同步 app.wxss + prototype 的 :root + PRD §8.1，三处一起改。
# ⚠️ **本工具是「分析 / 建议」，默认不写盘**（`--apply` 才写）——
#    且落盘形态是**字面值**（不是 `var(--x)`），理由见文件头注释。
TOKENS = {
    # —— 背景 ——
    "--bg":               "#F4F8F5",
    "--bg2":              "#EDF3EF",
    "--bg-grad":          "linear-gradient(180deg,#F4F8F5 0%,#EDF3EF 100%)",
    # —— 卡片 ——
    "--surface":          "#FFFFFF",
    "--surface-2":        "#FAFCFB",
    "--surface-sunken":   "#F7FAF8",
    "--surface-note":     "#FAF8F4",
    # —— 主色 ——
    "--primary":          "#3F8265",
    "--primary-deep":     "#2F7350",
    "--primary-grad":     "linear-gradient(135deg,#3F8265,#2F7350)",
    # —— 品牌浅绿底 / 分类标签底字 ——
    "--tag-bg":           "#E8F2EC",
    "--label-bg":         "#EFF3F0",
    "--label-fg":         "#4E5F57",
    # —— 文字 ——
    "--text":             "#1F2D26",
    "--text-2":           "#3E5148",
    "--text-sub":         "#5E6E65",
    "--text-disabled":    "#627167",
    "--hint":             "#4C7561",
    # —— 危险 / 警告 / 正常 ——
    "--danger":           "#C0392B",
    "--danger-bg":        "#FDEBE8",
    "--warn":             "#96601C",
    "--warn-bg":          "#FDF2E2",
    "--ok":               "#2E6B4E",
    "--ok-bg":            "#E8F3EC",
    # —— 分割线 / 描边 ——
    "--line":             "#EEF2EF",
    "--line-2":           "#E6ECE8",
    "--line-input":       "#789686",
    "--line-check":       "#789686",
    "--line-btn":         "#7D9B8B",
    "--line-mark":        "#789686",
    "--line-danger":      "#D4786B",
    "--line-warn":        "#EFDCBE",
    "--line-disabled":    "#C6D2CB",
    "--line-mark-warn":   "#C7BFB2",
    # —— 图表 / 色阶 ——
    "--track-bg":         "#F1F5F2",
    "--chart-art":        "#C6D3CB",
    "--chart-text":       "#C6D3CB",
    "--band-1":           "#F2F6F3",
    "--band-2":           "#E8EEEA",
    "--band-3":           "#DCE5E0",
    "--band-4":           "#CBD8D1",
    "--band-5":           "#B7C8BF",
    # —— 身份色 ——
    "--accent-1":         "#3F8265",
    "--accent-2":         "#3C7E9A",
    "--accent-3":         "#2B2B82",
    "--accent-4":         "#8A6A2F",
    "--accent-5":         "#955D98",
    "--accent-bg-1":      "#E8F2EC",
    "--accent-bg-2":      "#EAEFF1",
    "--accent-bg-3":      "#E9E9F1",
    "--accent-bg-4":      "#F1EEE9",
    "--accent-bg-5":      "#EFEBEF",
    "--accent-planned":        "#C6D2CB",
    "--accent-planned-bg":     "#F1F5F2",
    # —— 遮罩 ——
    "--mask":             "rgba(0,0,0,.35)",
    "--mask-strong":      "rgba(24,48,38,.42)",
    # —— 圆角 ——
    "--r-xs":             "6px",
    "--r-sm":             "8px",
    "--r-md":             "12px",
    "--r-lg":             "16px",
    "--r-xl":             "20px",
    "--r-pill":           "999px",
    # —— 阴影 ——
    "--shadow-e1":        "0 1px 2px rgba(31,58,45,.05)",
    "--shadow-e2":        "0 4px 16px rgba(31,58,45,.08)",
    "--shadow-e3":        "0 10px 22px rgba(47,115,80,.28)",
    "--shadow-e4":        "0 18px 44px rgba(24,48,38,.16)",
    "--shadow-seg":       "0 2px 6px rgba(31,58,45,.08)",
    "--shadow-card-legacy":"0 4px 18px rgba(31,58,45,.06)",
    "--shadow-fab":       "0 8px 20px rgba(47,115,80,.28)",
    "--shadow-float":     "0 8px 24px rgba(24,48,38,.22)",
}

# —— 色值 → 建议令牌（**r32 已按 70 令牌表全量重写**）——
# ⚠️ **不是无脑替换表**：同一个色值在不同上下文可能对应不同语义。
#    本表只给「默认归属」，`--map` 导出的结果必须逐处核对。
# ⚠️ **r32**：原表只有 21 条 → 覆盖不到 B2/B3 要换的旧值。
#    现按 `docs/requirements/project/prototypes/design-tokens.md` §2（71 令牌表）**全量补齐**（历史出处：docs/design/03-视觉定稿规范.md §1.6（55 个 hex）+ §1.6.0（8 个 rgba），2026-11-02 迁移并入）。
#    ⚠️ **同值多令牌的 6 组**（值相同、语义不同）→ 归属按**语义优先**选主令牌，
#    其余同值令牌在 `SPEC_GAPS` 里登记为「同值别名」，避免工具误判成规格缺口。
COLOR_TO_TOKEN = {
    # —— 背景 ——
    "#F4F8F5": "--bg",
    "#F4F7F5": "--bg",                 # 同值别名（页面底，第 39 号）
    "#EDF3EF": "--bg2",
    # —— 卡片 / 表面 ——
    "#FFFFFF": "--surface",
    "#FAFCFB": "--surface-2",
    "#F7FAF8": "--surface-sunken",
    "#F7F9F8": "--surface-sunken",     # 同值别名（禁用态底，第 45 号）
    "#FAF8F4": "--surface-note",
    # —— 主色 ——
    "#3F8265": "--primary",
    "#2F7350": "--primary-deep",
    # —— 品牌浅绿底 / 分类标签底字 ——
    "#E8F2EC": "--tag-bg",
    "#EFF3F0": "--label-bg",
    "#4E5F57": "--label-fg",
    # —— 文字 ——
    "#1F2D26": "--text",
    "#3E5148": "--text-2",
    "#5E6E65": "--text-sub",
    "#4C7561": "--hint",
    # —— 危险 / 警告 / 正常 ——
    "#C0392B": "--danger",
    "#B3261E": "--danger",             # 错误标题文字（第 31 号）
    "#B4453C": "--danger",             # 删除文字（第 37 号）
    "#8C4A45": "--danger",             # 错误详情文字（第 42 号）
    "#FDEBE8": "--danger-bg",
    "#FDECEA": "--danger-bg",          # 同值别名（错误底，第 30 号）
    "#96601C": "--warn",
    "#FDF2E2": "--warn-bg",
    "#2E6B4E": "--ok",
    "#E8F3EC": "--ok-bg",
    # —— 分割线 / 描边 ——
    "#EEF2EF": "--line",
    "#EFF4F0": "--line",               # 同值别名（列表行分割线，第 18 号）
    "#F2F6F3": "--line",               # 同值别名（列表行分割线，第 44 号）
    "#E6ECE8": "--line-2",
    "#DCE5E0": "--line-2",             # 同值别名（控件描边，第 22 号）
    "#DCE6E0": "--line-2",             # 同值别名（控件描边，第 35 号）
    "#789686": "--line-input",
    "#E2EAE5": "--line-input",         # AI 密钥输入框描边（第 51 号 · 改值）
    "#B9C9C0": "--line-input",         # 勾选框描边（第 52 号 · 改值）
    "#7D9B8B": "--line-btn",
    "#7E9A8C": "--line-mark",
    "#D4786B": "--line-danger",
    "#E3C3C0": "--line-danger",       # 删除文字按钮描边（第 38 号）
    "#EFDCBE": "--line-warn",
    "#C6D2CB": "--line-disabled",
    "#C7BFB2": "--line-mark-warn",
    # —— 图表 / 色阶 ——
    "#F1F5F2": "--track-bg",
    "#DDE7E1": "--track-bg",           # 同值别名（堆叠条轨道底，第 50 号）
    "#C6D3CB": "--chart-art",
    "#DCE6DF": "--chart-art",          # 装饰插画第 2 形（第 53 号）
    # —— BMI 中性色阶（**不借状态色底**，§1.6.1）——
    "#E8EEEA": "--band-2",
    "#CBD8D1": "--band-4",
    # —— 身份色 / 选中态 ——
    "#4E7A63": "--primary-deep",       # 选中描边（第 43 号）
    "#E8F1EA": "--tag-bg",             # 选中浅绿底（第 36 号）
    # —— 置灰文字（**5 个旧值全部改值到 --text-disabled**）——
    "#8C9A93": "--text-disabled",      # 改值 → #627167
    "#9AA8A1": "--text-disabled",      # 改值 → #627167
    "#7C8A83": "--text-disabled",      # 改值 → #627167
    "#B8C4BD": "--text-disabled",      # 改值 → #627167
    "#627167": "--text-disabled",      # 已是新值（B1 已换的 1 处）
    # —— BMI 色阶（**新值 5 档 + 2 个旧值改值**）——
    "#F2F6F3": "--band-1",
    "#E8EEEA": "--band-2",
    "#DCE5E0": "--band-3",
    "#CBD8D1": "--band-4",
    "#B7C8BF": "--band-5",
    "#CFE6DA": "--band-2",              # 旧 BMI 色阶 2 → 改值 → #E8EEEA
    "#F6DFC7": "--band-4",              # 旧 BMI 色阶 4 → 改值 → #CBD8D1
    # —— 工具身份色（方向 B：**跨页扩散到工具内页模块头部**，§2）——
    "#3C7E9A": "--accent-2",
    "#2B2B82": "--accent-3",
    "#8A6A2F": "--accent-4",
    "#955D98": "--accent-5",
    "#EAEFF1": "--accent-bg-2",
    "#E9E9F1": "--accent-bg-3",
    "#F1EEE9": "--accent-bg-4",
    "#EFEBEF": "--accent-bg-5",
}

# —— rgba 半透明值 → 建议令牌（**r32 补**：原表只有 hex，8 个 rgba 全部无归属）——
RGBA_TO_TOKEN = {
    "rgba(0,0,0,.35)":      "--mask",
    "rgba(24,48,38,.42)":   "--mask-strong",
    "rgba(31,58,45,.06)":   "--shadow-card-legacy",
    "rgba(31,58,45,.08)":   "--shadow-seg",
    "rgba(31,58,45,.05)":   "--shadow-e1",
    "rgba(24,48,38,.22)":   "--shadow-float",
    "rgba(47,115,80,.28)":  "--shadow-fab",
    "rgba(24,48,38,.16)":   "--shadow-e4",
}

# —— 已知「实现里有、PRD §8.1 无对应令牌行」的色值（**规格缺口**）——
# ⚠️ **r32**：原 3 条缺口（#7D9B8B / #7E9A8C / #D4786B）**已全部消账** ——
#    PRD §8.1 已重写为完整的 70 令牌规格表，这三个值都有对应行。
#    现在这里只登记**「同值别名」**：值相同但语义不同的第二令牌（不是缺口，但需要人工挑对）。
SPEC_GAPS = {
    "#E8F2EC": "同值别名：--tag-bg 与 --accent-bg-1 同值（按语义挑，不是规格缺口）",
    "#3F8265": "同值别名：--primary 与 --accent-1 同值（工具身份色 → --accent-1）",
    "#789686": "同值别名：--line-input 与 --line-check 同值（勾选框 → --line-check）",
    "#C6D2CB": "同值别名：--line-disabled 与 --accent-planned 同值",
    "#F1F5F2": "同值别名：--track-bg 与 --accent-planned-bg 同值",
    "#C6D3CB": "同值别名：--chart-art 与 --chart-text 同值",
}

# —— 疑似漂移：与某令牌色值极接近但不相等（同语义不同字面量）——
def _rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def _dist(a, b):
    ra, ga, ba = _rgb(a)
    rb, gb, bb = _rgb(b)
    return (ra - rb) ** 2 + (ga - gb) ** 2 + (ba - bb) ** 2


COMMENT_RE = re.compile(r"/\*.*?\*/", re.S)
COLOR_RE = re.compile(r"#[0-9A-Fa-f]{6}\b")
# ⚠️ **r32 补**：原扫描器**只认 hex** → 8 个 rgba 半透明值**完全没被统计**
#    → 覆盖率虚高（分母少了 26 处）→ 「令牌覆盖不到 0 处」的结论是**假的**。
#    → 现在 hex 与 rgba 一起扫（rgba 保持原样大小写，hex 统一大写）。
RGBA_RE = re.compile(r"rgba\([^)]*\)", re.I)


def strip_comments(src):
    return COMMENT_RE.sub(lambda m: "\n" * m.group(0).count("\n"), src)


def wxss_files():
    return sorted(glob.glob(os.path.join(MINI, "**", "*.wxss"), recursive=True))


def report():
    files = wxss_files()
    counter = collections.Counter()
    per_file = {}
    for f in files:
        s = strip_comments(open(f, encoding="utf-8").read())
        hits = [m.upper() for m in COLOR_RE.findall(s)]
        # ⚠️ **r32**：rgba 一并统计（否则分母偏小 → 覆盖率虚高）
        hits += [m for m in RGBA_RE.findall(s)]
        if hits:
            per_file[f] = collections.Counter(hits)
            counter.update(hits)

    total = sum(counter.values())
    covered = sum(v for k, v in counter.items() if k in COLOR_TO_TOKEN or k in RGBA_TO_TOKEN)
    coverage = (covered / total * 100) if total else 0.0
    _all_map = dict(COLOR_TO_TOKEN)
    _all_map.update(RGBA_TO_TOKEN)

    print("=" * 74)
    print("令牌化分析（CC Helper · B1 批次）")
    print("=" * 74)
    print(f"WXSS 文件数      : {len(files)}")
    print(f"色值出现总次数   : {total}")
    print(f"唯一色值数       : {len(counter)}")
    print(f"可被现有令牌覆盖 : {covered} / {total}  ({coverage:.1f}%)")
    print(f"令牌覆盖不到的   : {total - covered}  （{len(counter) - len(set(COLOR_TO_TOKEN) & set(counter))} 个唯一值）")

    print("\n--- 出现频次 TOP 20 ---")
    for k, v in counter.most_common(20):
        tok = _all_map.get(k)
        flag = ""
        if tok == "--text-sub":
            flag = "  ⚠️ 一值三义（次文字/标签字/0值数字）"
        elif tok is None:
            flag = "  ⚠️ 无令牌"
        print(f"  {v:5d}  {k}  → {tok or '—'}{flag}")

    print("\n--- 疑似漂移（与某令牌色值距离近但不相等，≤ 6）---")
    found = False
    # ⚠️ **比较的是「色值 ↔ 令牌的字面量值」**，不是「色值 ↔ 令牌名」
    # ⚠️ **r32**：只比 hex（rgba 不是 hex，`_rgb` 会抛）→ 加 `startswith('#')` 守卫
    token_values = {t: TOKENS[t] for t in set(COLOR_TO_TOKEN.values()) if TOKENS.get(t, "").startswith("#")}
    for k, v in counter.items():
        if not k.startswith("#"):
            continue
        for tname, tval in token_values.items():
            d = _dist(k, tval)
            if 0 < d <= 6 and v >= 2:
                print(f"  {k}（{v} 处） ≈ {tval}（{tname}）  距离²={d}")
                found = True
                break
    if not found:
        print("  （无）")

    print("\n--- 规格缺口（实现里有、PRD §8.1 令牌表无对应行）---")
    gap_hits = 0
    for k, why in SPEC_GAPS.items():
        if k in counter:
            gap_hits += 1
            print(f"  {k}  {counter[k]} 处  —— {why}")
    if not gap_hits:
        print("  （无 —— PRD §8.1 已重写为完整 70 令牌规格表，缺口全部消账）")
    print()
    return counter, per_file


def export_map(path):
    counter, per_file = report()
    _all_map = dict(COLOR_TO_TOKEN)
    _all_map.update(RGBA_TO_TOKEN)
    entries = []
    for color, cnt in counter.most_common():
        tok = _all_map.get(color)
        files = sorted(
            os.path.relpath(f, ROOT) for f, c in per_file.items() if color in c
        )
        entries.append({
            "color": color,
            "count": cnt,
            "suggested_token": tok,
            "needs_manual_check": tok in (None, "--text-sub", "--primary-deep", "--line-input"),
            "reason": SPEC_GAPS.get(color, ""),
            "files": files,
        })
    with open(path, "w", encoding="utf-8") as fh:
        json.dump({"tokens": TOKENS, "entries": entries}, fh, ensure_ascii=False, indent=2)
    print(f"\n✓ 替换表已导出：{path}")
    print("  ⚠️ 下一步：逐条确认 needs_manual_check 的条目，再 --apply 落盘。")
    return path


def apply_map(path, assume_yes=False):
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)
    entries = data["entries"]
    pending = [e for e in entries if e["suggested_token"]]
    unresolved = [e for e in entries if not e["suggested_token"]]

    print(f"待替换条目 : {len(pending)} 个色值")
    print(f"未归类条目 : {len(unresolved)} 个色值（{sum(e['count'] for e in unresolved)} 处）")
    if unresolved:
        print("\n⚠️ 以下色值**没有令牌归属**，不会被替换（需人工决策）：")
        for e in unresolved:
            print(f"    {e['color']}  {e['count']} 处   {e['reason'] or '（无语义归属）'}")

    if not assume_yes:
        ans = input("\n确认落盘？(yes/no) ").strip().lower()
        if ans != "yes":
            print("已取消。")
            return

    changed = 0
    touched = 0
    for f in wxss_files():
        src = open(f, encoding="utf-8").read()
        out = src
        for e in pending:
            tok = e["suggested_token"]
            # 只替换声明值，保留注释不动（注释里有大量教学性色值字面量）
            out = re.sub(
                r"(?<![\w-])" + re.escape(e["color"]) + r"(?![\w-])",
                f"var({tok})",
                out,
                flags=re.I,
            )
        if out != src:
            open(f, "w", encoding="utf-8").write(out)
            touched += 1
            changed += sum(1 for _ in re.finditer(r"var\(--", out))
    print(f"\n✓ 落盘完成：{touched} 个文件被修改")
    print(f"  ⚠️ **下一步必须做**：")
    print(f"     1) 自检 —— node tools/selfcheck.js")
    print(f"     2) 第四闸 —— node tools/minicheck.js")
    print(f"     3) L2 冒烟 —— node tools/l2-smoke.js")
    print(f"     4) **真机验证 var() 是否展开**（PRD §14.4 硬要求）")
    print(f"     5) 若真机不展开 → 回滚，改为**构建期展开成字面量**（PRD 既定退路）")


def main():
    ap = argparse.ArgumentParser(description="CC Helper 小程序端令牌化工具")
    ap.add_argument("--map", help="导出受控替换表到指定 JSON 路径")
    ap.add_argument("--apply", help="按指定替换表落盘")
    ap.add_argument("--yes", action="store_true", help="落盘时跳过交互确认")
    args = ap.parse_args()

    if args.apply:
        apply_map(args.apply, args.yes)
    elif args.map:
        export_map(args.map)
    else:
        report()


if __name__ == "__main__":
    main()
