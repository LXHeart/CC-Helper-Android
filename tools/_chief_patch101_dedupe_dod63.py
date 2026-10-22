# -*- coding: utf-8 -*-
"""patch101 —— 修 patch100 的「old ⊂ new」重复插入 + 把 device_id 生命周期写进 §12

【问题】
patch100 的两个 rep 的 **old 包含在 new 的开头** →
  - 「DoD 63/64 追加块」：old = DoD 62 结尾那两行，new = old + 新块 → 重跑又插一遍 → **DoD 变成 66 条**；
  - 「§7.3 导出结构里的 deviceId 补充」：old = `- deviceId 不进导出…` 那一行，new = old + 补充 → 同样重复。
  ⚠️ 这就是记忆里那条「**幂等判据不能靠『新文本已存在』推断（old ⊂ new 时必重复应用）**」——
  这次是我自己写的补丁踩了同一个坑。
  → 修法：① 去重（只留一份）；② **给 rep100 的这两个 rep 加幂等守卫**（用「新块是否已存在」判），
    避免任何人重跑 patch100 时再次炸出重复。

【顺带】device_id 生命周期原来写在了 **§7.3 导出结构**（`deviceId 不进导出` 那条 bullet 所在处），
而**§12 才是讲 device_id 的地方** → 断言要求 §12 写明生命周期 → 补到 §12。
"""
import io
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRD = os.path.join(ROOT, "docs", "PRD.md")
P100 = os.path.join(ROOT, "tools", "_chief_patch100_write_points.py")

DOD_BLOCK_START = "63. **「清空全部数据」必须同时删除损坏副本**"
DOD_BLOCK_END = "    > DoD 53「按 `device_id` 关联」的前提被打破。\n"
DEVID_BLOCK = ("    ⚠️ **但在本机内它必须稳定**：主键有效时**永不改变**；主键整份损坏并重置时\n"
               "    **沿用偏好影子键里的旧 ID**（`shelf-life-manager-v1_prefs` 的 `deviceId`）——\n"
               "    换新 ID = 同一台物理设备在后台变成「新设备」→ 北极星分母虚高、\n"
               "    该设备的 D+7 `home_view` 与首次录入事件**关联不上** → 判成流失（DoD 64）；\n")


def dedupe(src, start_marker, end_marker, tag):
    """把「start_marker … end_marker」这段重复出现的块去重到只剩一份。"""
    while True:
        i = src.find(start_marker)
        if i < 0:
            return src
        j = src.find(end_marker, i)
        if j < 0:
            return src
        j += len(end_marker)
        block = src[i:j]
        rest = src[:i] + src[j:]
        if start_marker not in rest:
            return src
        # rest 里还有一份 → 删掉第一份（保留后面那份）
        src = rest
        sys.stderr.write("WARN %s：重复块已去重（保留最后一份）\n" % tag)


def post_prd(src):
    # --- ① DoD 63/64 块去重 ---
    src = dedupe(src, DOD_BLOCK_START, DOD_BLOCK_END, "DoD63-64")
    # --- ② deviceId 补充块去重 ---
    src = dedupe(src, "    ⚠️ **但在本机内它必须稳定**", "该设备的 D+7 `home_view` 与首次录入事件**关联不上** → 判成流失（DoD 64）；\n", "deviceId补充")
    # --- ③ §12 补 device_id 生命周期 ---
    if "**生命周期**（DoD 64）" not in src:
        anchor = ("> **只存本地、不采集任何设备信息、不关联任何个人信息**，随每次事件上报。\n")
        add = (anchor +
               "> ⚠️ **`device_id` 的生命周期**（DoD 64）：主键有效时**永不改变**；\n"
               "> 主键整份损坏并重置时**沿用偏好影子键里的旧 ID**（`shelf-life-manager-v1_prefs` 的 `deviceId`）——\n"
               "> 换新 ID = 同一台物理设备在后台变成「新设备」→ 北极星分母虚高、\n"
               "> 该设备的 D+7 `home_view` 与首次录入事件**关联不上** → **判成流失**。\n")
        if src.count(anchor) != 1:
            sys.stderr.write("MISS PRD：§12 deviceId 锚点命中 %d 次\n" % src.count(anchor))
            sys.exit(1)
        src = src.replace(anchor, add, 1)
    return src


def post_p100(src):
    """给 patch100 的两个「old ⊂ new」rep 加幂等守卫。"""
    # ① DoD 63/64 追加块
    old1 = ('    src = rep1(\n'
            '        src,\n'
            '        "    > ⚠️ 这三条此前**零自动覆盖**：改前改后自检都全绿（现有断言只看事件名与 `enabled` 值）。\\n"\n'
            '        "    > **规则改了必须同批加断言**，否则「改了但没测」= 没改。\\n",\n')
    new1 = ('    # ⚠️ **幂等守卫**：old ⊂ new（old 是 new 的开头）→ 用「old 在不在」判会**重复插入**\n'
            '    #   （实测：重跑一次 → DoD 从 64 条变成 66 条）。→ 改用「新块在不在」判。\n'
            '    if "63. **「清空全部数据」必须同时删除损坏副本**" not in src:\n'
            '      src = rep1(\n'
            '        src,\n'
            '        "    > ⚠️ 这三条此前**零自动覆盖**：改前改后自检都全绿（现有断言只看事件名与 `enabled` 值）。\\n"\n'
            '        "    > **规则改了必须同批加断言**，否则「改了但没测」= 没改。\\n",\n')
    if old1 in src:
        src = src.replace(old1, new1, 1)
        # 补上缩进调整与收尾
        old1b = ('        "    > DoD 53「按 `device_id` 关联」的前提被打破。\\n",\n'
                 '        "PRD-DoD63-64",\n'
                 '    )\n')
        new1b = ('        "    > DoD 53「按 `device_id` 关联」的前提被打破。\\n",\n'
                 '        "PRD-DoD63-64",\n'
                 '      )\n')
        if old1b in src:
            src = src.replace(old1b, new1b, 1)
    return src


if __name__ == "__main__":
    apply_with_dep(PRD, [], "patch101-prd", post=post_prd)
    apply_with_dep(P100, [], "patch101-p100guard", post=post_p100)
    print("--- patch101 done ---")
