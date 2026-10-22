# -*- coding: utf-8 -*-
"""patch104 —— 修 patch100 的「old ⊂ new」重复插入（原型 confirm-clear 块被插了两遍）

【问题】patch100 的 confirm-clear rep 的 **old 包含在 new 的开头**
    （old = `const ok = commit(...);`，new = old + 删副本那几行）→
    patch100 跑了两次 → **删副本的代码被插了两遍**（而且第二遍在第一遍之后，
    实际执行时会删两次 —— 行为上无害，但代码重复、且变异锚点撞车 → M75 报「锚点不唯一」）。
    ⚠️ 与 DoD 63/64 那次是**同一个根因**（old ⊂ new → 重跑必重复应用），
       这次是我在 patch100 里给 DoD 63/64 加了守卫，却忘了给原型这三个 rep 加。

【修法】
1. 去重：原型里 `removeItem(LS_KEY + "_corrupted")` 只保留一份（连同其注释块）；
2. 给 patch100 的三个原型 rep 加**幂等守卫**（用「新代码在不在」判，不用「old 在不在」）。
"""
import io
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROTO = os.path.join(ROOT, "prototype", "index.html")
P100 = os.path.join(ROOT, "tools", "_chief_patch100_write_points.py")

BLOCK = (
    "    // ⚠️ **落盘成功后**才删损坏副本（技术官第十一轮 🟠-1 / DoD 63）——\n"
    "    //   `_corrupted` 里是主键原文（物品名称 / 日期 / 备注）→ 用户以为清空了，\n"
    "    //   设备上还留着完整台账副本 → **隐私承诺的漏洞**。\n"
    "    //   顺序不得反：先删副本再落盘失败 → 副本没了、数据也没清 → 比不删更糟。\n"
    "    if (ok){ try{ localStorage.removeItem(LS_KEY + \"_corrupted\"); }catch(e){} }\n"
)


def post_proto(src):
    n = src.count(BLOCK)
    if n > 1:
        first = src.find(BLOCK)
        src = src[:first + len(BLOCK)] + src[first + len(BLOCK):].replace(BLOCK, "")
        sys.stderr.write("WARN PROTO：_corrupted 删除块重复 %d 份 → 已去重为 1 份\n" % n)
    return src


def post_p100(src):
    """给 patch100 的三个原型 rep 加幂等守卫。"""
    guards = [
        # ① 影子键 deviceId
        ('    src = rep1(\n        src,\n        "    threshold: db.threshold,\\n    everAdded: EVER_ADDED\\n  })); }catch(e){}",',
         '    if ("deviceId: db.deviceId" not in src):\n      src = rep1(\n        src,\n        "    threshold: db.threshold,\\n    everAdded: EVER_ADDED\\n  })); }catch(e){}",'),
        # ② fresh.deviceId
        ('    src = rep1(\n        src,\n        "    deviceId: newDeviceId(),\\n    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),",',
         '    if ("deviceId: prefs.deviceId || newDeviceId()" not in src):\n      src = rep1(\n        src,\n        "    deviceId: newDeviceId(),\\n    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),",'),
        # ③ confirm-clear 删副本
        ('    src = rep1(\n        src,\n        "    const ok = commit(() => { DB.items = []; DB.categories = DB.categories.filter(c=>c.def); return save(DB); },\\n'
         '                      \\"已清空全部数据\\");\\n",',
         '    if (\\"removeItem(LS_KEY + \\"_corrupted\\")\\" not in src):\n      src = rep1(\n        src,\n        "    const ok = commit(() => { DB.items = []; DB.categories = DB.categories.filter(c=>c.def); return save(DB); },\\n'
         '                      \\"已清空全部数据\\");\\n",'),
    ]
    for old, new in guards:
        if old in src:
            src = src.replace(old, new, 1)
    return src


if __name__ == "__main__":
    apply_with_dep(PROTO, [], "patch104-proto", post=post_proto)
    apply_with_dep(P100, [], "patch104-p100guard", post=post_p100)
    print("--- patch104 done ---")
