# -*- coding: utf-8 -*-
"""patch102 —— §14.4 迁移清单断言 + 新增断言的变异（M75–M78）

【本 patch 修的东西】
1. **补 §14.4 迁移清单的断言**（技术官第十一轮 🔴-3 的验收侧）：
   「全部 18 处调用点」「⑤ `commit()` 封装层」「计数回滚示例必须是 `EVER_ADDED -= 1`」
   这三条此前**只写在 PRD 里、零自动覆盖** → 改回去照样全绿。
2. **给 patch94/95/100 的新断言补变异**（M75–M78）—— 断言全绿 ≠ 断言有用。
"""
import io
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SC = os.path.join(ROOT, "tools", "selfcheck.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

NEW_CHECK = r'''check("§14.4 迁移清单必须写全 18 处调用点 + commit() 封装层【DoD 60】【DoD 63】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec144 = prd.slice(prd.indexOf("### 14.4"), prd.indexOf("### 14.5"));
  assert(sec144.length > 0, "PRD 必须有 §14.4 段（迁移硬约束清单）");
  // ① 影响面必须是「全部 18 处」，不是「两处」——
  //    只重写 2 处 = 其余 16 处在小程序端弹「已删除 / 已清空」而实际没落盘（技术官第十一轮 🔴-3）
  assert(/全部\s*`save\(DB\)`\s*调用点|全部\s*18\s*处|18\s*个调用点/.test(sec144),
         "§14.4 ① 必须写明「全部 18 处 `save(DB)` 调用点」（原文写「两处」→ 其余 16 处漏改）");
  assert(sec144.indexOf("两处回滚必须整体重写") < 0,
         "§14.4 ① 不得再写「两处回滚必须整体重写」—— 实测是 18 处调用点");
  // ② `commit()` 封装层必须在清单里（它是 r10 新增的结构，照抄会静默出错）
  assert(sec144.indexOf("`commit()` 封装层") >= 0,
         "§14.4 必须有「⑤ `commit()` 封装层」这一条（它是本轮新增结构，不在清单里 = 实施者不知道要改它）");
  assert(sec144.indexOf("okMsg") >= 0 && sec144.indexOf("fail") >= 0,
         "§14.4 ⑤ 必须写明「`okMsg` 只能在 success 分支弹、回滚必须在 fail 分支执行」");
  // ③ 计数回滚示例必须指向原型真实代码（原文写 `items.length -= 1`，原型里没有这段）
  assert(sec144.indexOf("EVER_ADDED -= 1") >= 0,
         "§14.4 的计数回滚示例必须是原型真实代码 `EVER_ADDED -= 1`（`items.length -= 1` 在原型里不存在）");
  assert(sec144.indexOf("items.length -= 1") < 0,
         "§14.4 不得再拿 `items.length -= 1` 当示例（照字面找不到要改的代码）");
  assert(sec144.indexOf("`EVER_ADDED` 不在 `DB` 里") >= 0,
         "§14.4 必须写明「`EVER_ADDED` 不在 `DB` 里 → `commit()` 的快照覆盖不到它」");
});
'''

MUTATIONS = '''  {
    id: "M75",
    desc: "DoD 63：原型「清空全部数据」成功后不删 _corrupted 副本（隐私承诺的漏洞）",
    file: "prototype/index.html",
    from: "    if (ok){ try{ localStorage.removeItem(LS_KEY + \\"_corrupted\\"); }catch(e){} }",
    to:   "    // 变异：不删损坏副本"
  },
  {
    id: "M76",
    desc: "DoD 64：原型损坏重置改回重新生成 deviceId（同一台设备在后台变成新设备）",
    file: "prototype/index.html",
    from: "    deviceId: prefs.deviceId || newDeviceId(),",
    to:   "    deviceId: newDeviceId(),"
  },
  {
    id: "M77",
    desc: "DoD 60：§14.4 ① 把「全部 18 处调用点」改回「两处回滚」",
    file: "docs/PRD.md",
    from: "→ **全部 `save(DB)` 调用点都必须重写为 success/fail 双分支**，不得沿用 `if (!save())`：",
    to:   "→ **两处回滚必须整体重写为 success/fail 双分支**，不得沿用 `if (!save())`："
  },
  {
    id: "M78",
    desc: "DoD 63：PRD 的 DoD 63① 删掉「落盘成功后」（顺序不得反的约束消失）",
    file: "docs/PRD.md",
    from: "    ① 用户执行「清空全部数据」并**落盘成功后**，`shelf-life-manager-v1_corrupted` 必须**不存在**；",
    to:   "    ① 用户执行「清空全部数据」后，`shelf-life-manager-v1_corrupted` 必须**不存在**；"
  }
}'''


def post_sc(src):
    import re
    m = re.search(r'check\("§14\.4 迁移清单必须写全 18 处调用点.*?\n\}\);\n', src, re.S)
    if m:
        src = src[:m.start()] + NEW_CHECK + src[m.end():]
    else:
        anchor = 'check("清空必须删除损坏副本 + device_id 必须稳定【DoD 63】【DoD 64】", () => {'
        if src.count(anchor) != 1:
            sys.stderr.write("MISS selfcheck：DoD 63 断言锚点命中 %d 次\n" % src.count(anchor))
            sys.exit(1)
        src = src.replace(anchor, NEW_CHECK + "\n" + anchor, 1)
    return src


def post_mut(src):
    if 'id: "M75"' in src:
        return src
    TAIL = 'console.log("变异 " + MUTATIONS.length + " 条 | 抓到 " + caught + " 条 | 漏网 " + missed.length + " 条");'
    if TAIL not in src:
        sys.stderr.write("MISS mutation：文件缺少结尾统计行（主循环可能已被截断）\n")
        sys.exit(1)
    # ⚠️ **`];` 不是数组结尾的可靠标记** —— 运行时代码里也有（`let caught = 0, missed = [];`）
    #   → 用**内容锚点**：`];` + 紧跟的「跑起来」注释块（唯一）。
    ARR_END = "];\n\n/* ============ 跑起来 ============ */"
    idx = src.find(ARR_END)
    if idx < 0:
        sys.stderr.write("MISS mutation：找不到 MUTATIONS 数组结尾\n")
        sys.exit(1)
    out = src[:idx].rstrip("\n") + "\n" + MUTATIONS + "\n" + src[idx:]
    if TAIL not in out:
        sys.stderr.write("MISS mutation：拼接后结尾统计行丢失 → 拒绝写盘\n")
        sys.exit(1)
    return out


if __name__ == "__main__":
    apply_with_dep(SC, [], "patch102-self", post=post_sc)
    apply_with_dep(MUT, [], "patch102-mut", post=post_mut)
    print("--- patch102 done ---")
