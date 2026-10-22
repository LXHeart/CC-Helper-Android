# -*- coding: utf-8 -*-
"""第三十五批：修 DoD 62 的三处落地问题。

【问题 1】`d-unknown` 断言查的是**源码**，但 patch73 把 `"d-unknown"` 留在了**注释**里
    （注释里要说明「原来是怎么错的」→ 合理）。查源码会**永远变红**。
    → 修法：**删掉源码级断言**，只留**运行期断言**（deviceId 为空时不上报）。
    ⚠️ 教训：断言「某个坏写法不存在」时，如果文档/代码里**需要**提到这个写法（比如在注释里
       解释它为什么错），源码级 grep 就必然假红 → **运行期断言**才是对的判据。

【问题 2】DoD 62 插到了 61 **之前** → 违反「编号升序且连续」（有断言守着，红得对）。
    → 把 62 移到 61 之后。

【问题 3】DoD 62 的断言失败导致「零条成功断言」→ 这是问题 1 的连带。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

# ---------- DoD 61 与 62 的整块（用于调换顺序） ----------
D61 = r"""61. **本地数据可恢复性必须如实告知**（§5.5 / §16）：三件用户必须知道的事，
    **必须出现在用户可见文案里**（设置页 + 对应确认框），不得只写在 PRD 里：
    ① **导出目前只能导出、暂不支持导回本应用**（v1.1 计划支持导入）——
       设置页「导出数据」行必须写明这一点；
    ② **微信的「清除缓存」不会删除这里的数据**（小程序 Storage 独立于文件缓存）——
       设置页「清空全部数据」行必须写明，否则用户以为清了其实没清，
       真正的隐私顾虑没被解决（清空本小程序或删除小程序才会）；
    ③ **删除是单向门**：删除物品与清空全部数据的确认框必须写明
       「不可恢复，**也暂时无法从备份找回**（v1.0 不支持导入）」。
    > ⚠️ **本条是「如实告知」而非「加功能」**：v1.0 不做回收站与导入（见 §16 风险表），
    > 但**不告知的成本远大于告知的成本** —— 用户对「数据在本地」的唯一安全感来源是导出，
    > 而导出不等于能导回这个事实从没出现在用户可见文案里 → 用户心理预期是「换手机能用」，
    > 实际不能 → 真正的恐惧（东西没了找不回来）没被回应。
    > ⚠️ 风险表「本地数据丢失」的对策必须同步写明「v1.0 导出不可导回」。"""

D62 = r"""62. **埋点上报必须携带真实设备标识，且开关旁路不得改动用户状态**（§12 / §5.5）：
    ① **`device_id` 不得使用兜底值**（如 `"d-unknown"`）—— 兜底值会让**所有设备**的该事件
       用同一个值上报 → 后台按 `device_id` 去重时被**聚合成一台** →
       北极星（§1.5）按 `device_id` 关联首次录入与 D+7 回访 → **分母被污染**（几十台设备算成 1 台）；
       → **数据未就绪（`device_id` 为空）时一律不上报**，宁可不报也不污染口径；
    ② 上报时 `device_id` 必须是**真实值**（等于本地存储里的设备标识）；
    ③ `analytics_toggle` 的上报必须走**旁路开关**（本次上报跳过「analytics 关闭则不上报」判断），
       **不得临时改写 `DB.analytics` 再改回来** ——
       临时改写 = **改用户的真实状态去凑一次上报**，中途异常或被别处读到 →
       用户莫名「被打开」了埋点 → **隐私承诺被自己弄假**。
       验收时必须监视 `DB.analytics` 的**赋值序列**（不能只看最终状态）：
       「先置 true 再置回 next」与「旁路开关」在**最终状态上完全一样** → 只看最终值永远抓不到。
    > ⚠️ 这三条此前**零自动覆盖**：改前改后自检都全绿（现有断言只看事件名与 `enabled` 值）。
    > **规则改了必须同批加断言**，否则「改了但没测」= 没改。"""

PRD_REPS = [
    (
        D62 + "\n" + D61,
        D61 + "\n" + D62,
    ),
]

SELF_REPS = [
    (
        r"""  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 源码层：不得存在兜底值
  assert(src.indexOf("d-unknown") < 0,
         "原型不得用「d-unknown」作为 device_id 兜底值（所有设备会聚合成一台 → 污染北极星分母）");
  // ② 运行期：正常态上报时 device_id 必须是真实值""",
        r"""  // ⚠️ **不查源码**（只查运行期）：注释里需要写明「原来是怎么错的」，
  //   那就会包含 `"d-unknown"` 这个串 → 源码级 grep 必然假红。
  //   → 判据是**行为**：deviceId 为空时**不得上报**。
  // ① 运行期：正常态上报时 device_id 必须是真实值""",
    ),
    (
        r"""  // ③ 运行期：deviceId 未就绪时**一律不上报**（宁可不报也不污染口径）""",
        r"""  // ② 运行期：deviceId 未就绪时**一律不上报**（宁可不报也不污染口径）""",
    ),
    (
        r"""  // ④ **监视 DB.analytics 的赋值序列**""",
        r"""  // ③ **监视 DB.analytics 的赋值序列**""",
    ),
]


def apply(target, reps, label):
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    misses = []
    done = 0
    skipped = 0
    for idx, (old, new) in enumerate(reps):
        co = src.count(old)
        cn = src.count(new)
        if cn == 1 and (co == 0 or old in new):
            skipped += 1
            continue
        if co == 1 and cn == 0:
            src = src.replace(old, new, 1)
            done += 1
            continue
        misses.append((idx, co, cn, old[:70]))
    if misses:
        for idx, co, cn, o in misses:
            sys.stderr.write("MISS %s rep#%d (old=%d new=%d): %s\n" % (label, idx, co, cn, o))
        sys.exit(1)
    with io.open(target, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK %-6s %d applied, %d already-applied(skipped) -> %s"
          % (label, done, skipped, os.path.relpath(target, ROOT)))


if __name__ == "__main__":
    apply(PRD, PRD_REPS, "PRD")
    apply(SELF, SELF_REPS, "SELF")
