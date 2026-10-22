#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r13 第一步：清理 r11 补丁「old ⊂ new 重复应用」留下的整块重复。

根因（Chief 第二十六批复盘）：
  幂等判据只靠「old 是否还在」→ 当 old ⊂ new 时，重跑一次就会**再插一遍**。
  r11 的一批补丁因此把 4 个区块分别插了 2/4/5 次：
    · PRD §5.7  「导出按钮就是隐私同意按钮」   ×4
    · PRD §6.4  「输入年上限 / v1.0 判据可达性」 ×5
    · PRD §6.5  「主键损坏 → 重置」表行          ×2
    · PRD §13   DoD 51 的「④ §1.2 不得承诺后台推送」×4
    · PRD §12   「device_id 的生命周期」          ×2
    · PRD §14.4 「本条此前只有 §14.4 写了」      ×2（第二处在 ⑤ 块内 = 错位）
    · PRD §14.4 「⑤ commit() 封装层」            ×2
    · 原型 CSS  「.kv .v.left」                   ×5
    · 原型 CSS  「.setrow .t .d.warn / .tall」    ×5
    · 原型导出对象 render 行                      ×2

判据（每条都必须是**结构化**的，不靠「文本是否还在」猜）：
  ① 重复单元必须**连续出现**且**间距恒定**；间距不等 → 报「结构异常」并退出，不改。
  ② 相邻两份单元的**正文必须逐字相同**；不同 → 报「不是重复」并退出，不改。
  ③ 保留**第一份**，删除其余。
  ⚠️ 不删除「跨章节的合法重复」（如 §5.6 与 DoD 55 各解释一次「第 ② 种空态」）——
     那些**间距不等**，会被 ① 直接挡掉。
"""
import sys, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def collapse_run(lines, marker, unit_len, label, expect_run=None):
    """删除 marker 引导的**连续**重复单元，只留第一份。

    ⚠️ 单元之间的**分隔行**可能不同（`>` 与空行）→ 因此**不按固定窗口比较**，
       而是逐份**只比单元正文**（unit_len 行）；分隔行单独处理：
       删除第 2..N 份时，**连带删掉它前面那一行纯 `>` 的分隔行**（若存在）。
       → 保留：首份前面的分隔行 + 末份后面的分隔行（空行 / 下一节标题前的空行）。
    """
    hits = [i for i, l in enumerate(lines) if l.strip() == marker.strip()]
    if not hits:
        print("  [SKIP] %s：未找到标记行（视为已清理）" % label)
        return lines, 0
    if len(hits) == 1:
        print("  [SKIP] %s：只有 1 份（已清理）" % label)
        return lines, 0
    # ① 间距必须恒定，且 ≥ unit_len（多出来的行 = 单元之间的分隔行）
    gaps = {hits[i + 1] - hits[i] for i in range(len(hits) - 1)}
    if len(gaps) != 1 or min(gaps) < unit_len:
        print("  [ERROR] %s：重复单元间距不恒定 %s（期望恒定且 ≥ %d）→ 结构异常，不改" % (label, sorted(gaps), unit_len))
        sys.exit(1)
    gap = min(gaps)
    # ①b 各份之间的**分隔行**必须逐字相同（否则结构不规整，不动）
    seps = [tuple(lines[hits[i] + unit_len:hits[i + 1]]) for i in range(len(hits) - 1)]
    if len(set(seps)) != 1:
        print("  [ERROR] %s：各份之间的分隔行不一致 → 不是同一种重复，不改" % label)
        sys.exit(1)
    # ② 相邻两份**正文**必须逐字相同
    for i in range(len(hits) - 1):
        a = lines[hits[i]:hits[i] + unit_len]
        b = lines[hits[i + 1]:hits[i + 1] + unit_len]
        if a != b:
            print("  [ERROR] %s：第 %d 与第 %d 份正文不同 → 不是重复，不改" % (label, i + 1, i + 2))
            sys.exit(1)
    if expect_run is not None and len(hits) != expect_run:
        print("  [ERROR] %s：份数 %d ≠ 预期 %d → 不改" % (label, len(hits), expect_run))
        sys.exit(1)
    drop = set()
    for i in hits[1:]:
        for k in range(i, i + unit_len):
            drop.add(k)
        # 连带删掉它**前面**那一行纯 `>` 的分隔行（首份前面的分隔行必须保留）
        if i - 1 >= 0 and lines[i - 1].strip() == ">" and (i - 1) not in drop:
            drop.add(i - 1)
    out = [l for i, l in enumerate(lines) if i not in drop]
    print("  [OK] %s：%d 份 → 1 份（删除 %d 行）" % (label, len(hits), len(drop)))
    return out, len(drop)


def drop_nth(lines, marker, unit_len, nth, label):
    """删除第 nth 份（1-based）marker 引导的单元。"""
    hits = [i for i, l in enumerate(lines) if l.strip() == marker.strip()]
    if len(hits) < nth:
        print("  [SKIP] %s：只有 %d 份（已清理）" % (label, len(hits)))
        return lines, 0
    start = hits[nth - 1]
    drop = set(range(start, start + unit_len))
    out = [l for i, l in enumerate(lines) if i not in drop]
    print("  [OK] %s：删除第 %d 份（%d 行）" % (label, nth, len(drop)))
    return out, len(drop)


def dedup_prd(path):
    lines = open(path, encoding="utf8").read().split("\n")
    print("PRD.md %d 行 →" % len(lines))
    lines, n1 = collapse_run(lines,
        "⚠️ **导出按钮就是隐私同意按钮**（v1.0 方案 A，§14.3）：它必须直接带 `open-type=\"agreePrivacyAuthorization\"` + `id=\"agree-btn\"` + `bindagreeprivacyauthorization`，",
        3, "§5.7 导出按钮=同意按钮", expect_run=4)
    lines, n2 = collapse_run(lines,
        "> ⚠️ **「输入年上限」与「到期日年上限」是两个量**（架构师第十一轮 🟠-2）：",
        10, "§6.4 输入年上限/可达性", expect_run=5)
    lines, n3 = collapse_run(lines,
        "| 主键损坏 → 重置 | 原始内容另存为 `shelf-life-manager-v1_corrupted` 供事后诊断，并提示「数据读取异常，已重置」（§11）。⚠️ **保留期必须写死**：该副本**保留到下一次成功写入主键，或用户执行「清空全部数据」为止**；在此之前它**带着完整的物品名称 / 日期 / 备注**留在设备上（DoD 63） |",
        1, "§6.5 主键损坏表行", expect_run=2)
    lines, n4 = collapse_run(lines,
        "④ **§1.2 产品定位与 §2.1 / §2.2 不得承诺后台推送**（v1.0 无后台推送，§5.6 / §14.2）——",
        5, "§13 DoD 51 的 ④ 块", expect_run=4)
    lines, n5 = collapse_run(lines,
        "> ⚠️ **`device_id` 的生命周期**（DoD 64）：主键有效时**永不改变**；",
        4, "§12 device_id 生命周期", expect_run=2)
    # §14.4：「本条此前只有 §14.4 写了」共 2 份，**第二份在 ⑤ 块内**（错位）→ 删第二份
    lines, n6 = drop_nth(lines,
        "⚠️ **本条此前只有 §14.4 写了** → §5.7「清空」与 §6.5 都没写、DoD 60/61/62 也不覆盖 →",
        2, 2, "§14.4 「本条此前」错位副本")
    # §14.4：「⑤ commit() 封装层」整块 ×2 → 删第二份
    lines, n7 = drop_nth(lines,
        "**⑤ `commit()` 封装层本身依赖同步布尔（🔴 与 ① 同源，优先级相同）**",
        11, 2, "§14.4 ⑤ commit() 块")
    total = n1 + n2 + n3 + n4 + n5 + n6 + n7
    open(path, "w", encoding="utf8").write("\n".join(lines))
    print("  共删除 %d 行 → %d 行" % (total, len(lines)))
    return total


def dedup_proto(path):
    lines = open(path, encoding="utf8").read().split("\n")
    print("prototype/index.html %d 行 →" % len(lines))
    lines, n1 = collapse_run(lines,
        "/* ⚠️ 折叠态隐私摘要是**长文本**：右对齐 + 6 行 = 极难读（交互师第十一轮 🟠-3）→ 改左对齐 */",
        2, "CSS .kv .v.left", expect_run=5)
    lines, n2 = collapse_run(lines,
        "/* ⚠️ **如实告知**的三条说明用 12.5px 灰字 → 视觉权重过低、读不到（交互师第十一轮 🟡-1）",
        6, "CSS .setrow .t .d.warn / .tall", expect_run=5)
    lines, n3 = collapse_run(lines,
        "render, renderHome, renderAdd, renderDetail, renderSettings, renderCategories, renderAlerts,",
        1, "导出对象 render 行", expect_run=2)
    total = n1 + n2 + n3
    open(path, "w", encoding="utf8").write("\n".join(lines))
    print("  共删除 %d 行 → %d 行" % (total, len(lines)))
    return total


if __name__ == "__main__":
    a = dedup_prd(os.path.join(ROOT, "docs", "PRD.md"))
    b = dedup_proto(os.path.join(ROOT, "prototype", "index.html"))
    print("合计删除 %d 行" % (a + b))
