# -*- coding: utf-8 -*-
"""第十批 C-6：把覆盖对账器剩下的 9 条真/假问题分开处理。

【自检侧 · 4 处断言体或标题与承诺不符】
  1. 「导出结构与存储同构」只验了存储根对象 → 补上真的调 exportPayload（否则标题在吹牛）。
  2. 「写盘失败 → 不出现「已保存」…」的断言体从没观测 toast → 标题改成它真正验的东西
     （toast 逐字由另一条【DoD 19】断言负责，覆盖不丢）。
  3. 「本地数据损坏 → 提示「数据读取异常，已重置」」同理 → 标题改准确。
  4. 「0 件物品时首页为空态（首次打开场景）」其实没走冷启动路径 → 标题改准确
     （真冷启动由【DoD 11】【DoD 26】那条 load() 断言负责）。

【工具侧 · 2 条规则精度】
  5. R4 只认 `load(`，不认 `reload(` —— 而本项目 reload() 内部就是 load()，属误报。
  6. R8：字面量既在 toast 里、也在页面文案里时，断言体逐字断言了页面文案即算覆盖，
     不该再判「从未观测 toast 元素」的阻塞（降为提示级）。
"""
import io, os, sys

SC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools", "selfcheck.js")
DC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools", "dod_coverage_check.js")

SC_REPS = [
    (
        r"""  assert(saved.schemaVersion === 2, "schemaVersion 应为 2（结构变了必须 bump，否则迁移脚本是死代码）【DoD 27】");
  assert(typeof saved.notify === "boolean" && typeof saved.dnd === "boolean", "开关字段应为布尔");
});""",
        r"""  assert(saved.schemaVersion === 2, "schemaVersion 应为 2（结构变了必须 bump，否则迁移脚本是死代码）【DoD 27】");
  assert(typeof saved.notify === "boolean" && typeof saved.dnd === "boolean", "开关字段应为布尔");
  // ⚠️ 标题承诺「导出结构与存储同构」→ 必须**真的调导出逻辑**，
  //    否则这条验的是存储结构、不是导出结果（标题在吹牛）。
  const exported = JSON.parse(g.exportPayload());
  for (const k of ["threshold","notify","dnd","categories","items","schemaVersion","analytics"]){
    assert(k in exported, "导出产物缺字段 " + k);
  }
  assert(exported.items.length === g.DB.items.length, "导出物品数应与当前库一致");
  assert(exported.threshold === g.DB.threshold, "导出阈值应与当前库一致");
  assert(exported.analytics === g.DB.analytics, "导出的埋点开关应与当前库一致（否则备份恢复会静默复位）【DoD 43】");
});""",
    ),
    (
        r"""check("写盘失败 → 不出现「已保存」、表单保留、内存回滚、不跳首页", () => {""",
        r"""check("写盘失败 → 内存回滚、表单保留、不跳首页", () => {""",
    ),
    (
        r"""check("本地数据损坏 → 提示「数据读取异常，已重置」且保留损坏副本", () => {""",
        r"""check("本地数据损坏 → 降级为空列表且保留损坏副本", () => {""",
    ),
    (
        r"""check("0 件物品时首页为空态（首次打开场景）【DoD 26】", () => {""",
        r"""check("0 件物品时首页为空态（渲染层文案与按钮）【DoD 26】", () => {""",
    ),
]

DC_REPS = [
    (
        r"""  return /\bload\s*\(/.test(a.body) ? null
    : "标题说「首次/重进」，但断言体没有调用 load() → 测的不是首启路径";""",
        r"""  // ⚠️ 也要认 `reload(` —— 本项目的 reload() 内部就是 load() + render()，
  //    只认字面量 load() 会把「真的走了冷启动」的断言误判成没走。
  return /(^|[^A-Za-z])load\s*\(|(^|[^A-Za-z])reload\s*\(/.test(a.body) ? null
    : "标题说「首次/重进」，但断言体没有调用 load() / reload() → 测的不是首启路径";""",
    ),
    (
        r"""  if (toastLits.length) {
    return "标题承诺了提示文案逐字内容（" + toastLits.join("、") + "），但断言体从未观测 toast 元素";
  }""",
        r"""  if (toastLits.length) {
    // ⚠️ 字面量可能**同时**出现在 toast 与页面文案里（如「已关闭到期提醒」既是 toast 也是提醒中心空态）。
    //    此时断言体逐字断言了页面文案即算覆盖该措辞，不该判阻塞 —— 降为提示级。
    if (toastLits.every(lit => a.body.includes(lit))){
      return "[提示级] 标题承诺的文案已逐字断言，但未走 toast 通道（同一措辞在页面与 toast 中并存）";
    }
    return "标题承诺了提示文案逐字内容（" + toastLits.join("、") + "），但断言体从未观测 toast 元素";
  }""",
    ),
]


def apply(target, reps):
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    misses = []
    for old, new in reps:
        c = src.count(old)
        if c != 1:
            misses.append((c, old[:70]))
    if misses:
        for c, o in misses:
            sys.stderr.write("MISS(%d): %s\n" % (c, o))
        sys.exit(1)
    for old, new in reps:
        src = src.replace(old, new, 1)
    with io.open(target, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK: %d reps -> %s" % (len(reps), target))


if __name__ == "__main__":
    apply(SC, SC_REPS)
    apply(DC, DC_REPS)
