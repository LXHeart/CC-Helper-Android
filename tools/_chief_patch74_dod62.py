# -*- coding: utf-8 -*-
"""第三十四批：新增 DoD 62「埋点上报必须携带真实设备标识，且开关旁路不得改动用户状态」+ 断言。

【为什么需要新 DoD】
  patch73 改了两条**此前零自动覆盖**的规则：
    ① `device_id` 兜底 `"d-unknown"` → 改为「数据未就绪一律不上报」；
    ② `analytics_toggle` 的上报方式 → 改为 `opts.force` 旁路，不再临时改 `DB.analytics`。
  这两条**改完自检照样全绿** —— 因为现有断言只看「事件名 + enabled 值」，
  根本不看 `device_id` 是不是真实值、也不看上报过程中 DB 有没有被动过。
  → 规则改了必须同批加断言，否则「改了但没测」= 没改。

【本 DoD 的三条断言各自抓什么】
  ① `device_id` **不得出现兜底值** `"d-unknown"`：
     兜底值会让所有设备聚合成一台 → 污染北极星分母（§1.5）。
     断言方式：**运行期**把 `DB.deviceId` 置空 → 上报**不得发生**（宁可不报，不污染口径）。
  ② `device_id` 必须是**真实值**：正常态上报时 `payload.device_id === DB.deviceId`。
  ③ `analytics_toggle` 的上报**不得改动用户状态**：
     上报前后 `DB.analytics` 必须**只被设置一次**（关→关、开→开），
     且**不得出现「先置 true 再置回 next」的中间态**。
     断言方式：**在 track 调用期间**监视 DB.analytics 的取值 —— 用一个 getter 记录所有被赋的值。
     ⚠️ 「临时改 DB 再改回来」在**最终状态**上与「旁路开关」**完全一样** →
     **只看最终状态永远抓不到** → 必须监视**赋值序列**。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
COVER = os.path.join(ROOT, "tools", "dod_coverage_check.js")

PRD_REPS = [
    (
        r"""> **验收要在三种数据状态下各走一遍**：① 0 件物品（首次打开的空态）—— 走通空态引导、首次录入、无提醒；
> ② 有数据（≥ 40 件，含临期 / 过期 / 开封后期限样品）—— 走通统计口径、提醒去重、已知晓、编辑重置；
> ③ **含「已先别提醒」与「已处理」样品**—— 走通终局提示、撤销恢复、已处理物品不计入统计卡。
> 只在「有数据」下验收会漏掉首次打开这个最关键的场景；只在「空态」下验收则统计口径无从校验；
> 缺第三种状态则「已知晓 = 永久静音」这个缺陷不会被发现。""",
        r"""> **验收要在三种数据状态下各走一遍**：① 0 件物品（首次打开的空态）—— 走通空态引导、首次录入、无提醒；
> ② 有数据（≥ 40 件，含临期 / 过期 / 开封后期限样品）—— 走通统计口径、提醒去重、已知晓、编辑重置；
> ③ **含「已先别提醒」与「已处理」样品**—— 走通终局提示、撤销恢复、已处理物品不计入统计卡。
> 只在「有数据」下验收会漏掉首次打开这个最关键的场景；只在「空态」下验收则统计口径无从校验；
> 缺第三种状态则「已知晓 = 永久静音」这个缺陷不会被发现。
62. **埋点上报必须携带真实设备标识，且开关旁路不得改动用户状态**（§12 / §5.5）：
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
    > **规则改了必须同批加断言**，否则「改了但没测」= 没改。""",
    ),
]

SELF_REPS = [
    (
        r"""check("§7.3 lastShelfByCat 结构写全：来源可见三要素【DoD 49】", () => {""",
        r"""check("埋点必须携带真实 device_id，且开关旁路不得改动用户状态【DoD 62】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 源码层：不得存在兜底值
  assert(src.indexOf("d-unknown") < 0,
         "原型不得用「d-unknown」作为 device_id 兜底值（所有设备会聚合成一台 → 污染北极星分母）");
  // ② 运行期：正常态上报时 device_id 必须是真实值
  g.DB.deviceId = "d-test-001";
  let n0 = g.EVENT_LOG.length;
  g.track("probe_devid", {});
  const evs = g.EVENT_LOG.slice(n0);
  assert(evs.length === 1, "deviceId 就绪时必须正常上报，实际 " + evs.length + " 条");
  assert(evs[0].device_id === "d-test-001", "device_id 必须是真实值，实际 " + JSON.stringify(evs[0].device_id));
  // ③ 运行期：deviceId 未就绪时**一律不上报**（宁可不报也不污染口径）
  const savedId = g.DB.deviceId;
  g.DB.deviceId = "";
  n0 = g.EVENT_LOG.length;
  g.track("probe_no_device", {});
  assert(g.EVENT_LOG.length === n0,
         "device_id 未就绪时不得上报（兜底值会聚合成一台设备 → 污染北极星分母），实际新增 " +
         (g.EVENT_LOG.length - n0) + " 条");
  g.DB.deviceId = savedId;
  // ④ **监视 DB.analytics 的赋值序列** —— 只看最终状态抓不到「先置 true 再置回」
  //    （临时改 DB 与旁路开关在最终状态上完全一样）
  const seq = [];
  const origDesc = Object.getOwnPropertyDescriptor(g.DB, "analytics");
  let cur = g.DB.analytics;
  Object.defineProperty(g.DB, "analytics", {
    configurable: true,
    get(){ return cur; },
    set(v){ seq.push(v); cur = v; }
  });
  try{
    g.DB.analytics = true;
    seq.length = 0;               // 只看「切换动作期间」的赋值序列
    g.handleAction("toggle-analytics", { dataset:{} }, {});
  } finally {
    delete g.DB.analytics;
    if (origDesc) Object.defineProperty(g.DB, "analytics", origDesc);
    g.DB.analytics = true;
  }
  // 关闭埋点的正确赋值序列应该是 **只有一次**（true → false，即最终值）；
  // 「临时放开开关」的实现会出现 **两次**（true → false → true 里的中间态 true）
  const badSeq = seq.filter(v => v === true && seq.length > 1);
  assert(seq.length <= 1,
         "上报 analytics_toggle 时不得临时改写 DB.analytics（先置 true 再置回 = 改用户状态去凑上报），" +
         "实际赋值序列：" + JSON.stringify(seq));
  assert(badSeq.length === 0, "不得出现中间态 true");
});

check("§7.3 lastShelfByCat 结构写全：来源可见三要素【DoD 49】", () => {""",
    ),
]

COVER_REPS = [
    (
        r"""  61: ["本地数据可恢复性必须如实告知"],
};""",
        r"""  61: ["本地数据可恢复性必须如实告知"],
  62: ["埋点必须携带真实 device_id"],
};""",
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
    apply(COVER, COVER_REPS, "COVER")
