# -*- coding: utf-8 -*-
"""第二十七批（原型侧）：落地第十轮「交互师 + 用户之声」的用户可见文案改动。

【范围】
  交互师 🟡-1 第二种空态主文案「台账空了」→ 「你删掉 N 件物品了」（DoD 55 已改，本批改原型）
  用户之声 🟠B 第三种空态的用户可见文案**去掉历史累计 N**（`everAdded` 只增不减，用户无从核对）
  用户之声 🟠F 导出文案补「目前只能导出、暂不支持导回」；清空文案补「微信的『清除缓存』不会删除这里的数据」
  用户之声 🟡7 隐私详情里 device_id 的作用表述改准（「把同一次上报归到一台设备」→「把你这台设备的多次使用记在一起」）

【关于用户之声 🟠B 的裁决：N 到底去不去掉】
  报告建议是「用户可见文案不带 N，N 留给埋点」。本批按此执行，理由：
    · `everAdded` 是**只增不减**的历史累计，用户改名重录都会让它虚高；
    · 数字与用户记忆不符 → 用户的反应是「我什么时候删了 23 件」→ **怀疑数据错乱**；
    · 这个数字在纯本地产品里**不告诉用户任何能行动的事**，只增加疑虑。
  → 用户可见文案改为「你删掉物品了」+「要不要记点新的？」；N 只留在埋点。
  ⚠️ 注意 DoD 55 的 ② 已经改写成「你删掉 N 件物品了」——
     那里说的是**分叉形态**用哪句主文案，而本批进一步收窄为**不显示历史累计 N**。
     两者的关系：DoD 55 描述「用户删光了」这个**状态**的第二种空态，
     本批决定这个状态的用户可见文案里**不带数字**。DoD 55 的表述需要同步收窄（在 patch68 统一改）。

【关于 device_id 表述】
  原文「用于把同一次上报归到一台设备」是**反的** ——
  device_id 的作用是「把**同一台设备的多次上报**聚在一起」，不是「把一次上报归到一台设备」。
  用户读不懂「归到」这个词。改成大白话：「用来把你这台设备的多次使用记在一起，不关联你的任何个人信息」。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PROTO = os.path.join(ROOT, "prototype", "index.html")

PROTO_REPS = [
    # ========== ① 空态第二种：去掉「台账空了」与历史累计 N（交互师 🟡-1 + 用户之声 🟠B） ==========
    (
        r"""            : EVER_ADDED > 0
            ? `<p class="t1">台账空了</p>
               <p class="t2">你删掉了 ${EVER_ADDED} 件物品<br>要不要记点新的？</p>`""",
        r"""            : EVER_ADDED > 0
            // ⚠️ 主文案不用「台账空了」（内部术语，用户不知道自己的物品列表叫「台账」）→
            //   直接说「你删掉物品了」（交互师第十轮 🟡-1）。
            // ⚠️ **不带历史累计的 N**（用户之声第十轮 🟠B）：`EVER_ADDED` 是**只增不减**的累计值，
            //   用户改名、重录、删了又加都会让它虚高 → 「你删掉了 23 件」与用户记忆不符 →
            //   用户的反应是「我什么时候删了 23 件」→ **怀疑数据错乱**（恰好是这个分叉要消除的困惑）。
            //   而这个数字在纯本地产品里**不告诉用户任何能行动的事** → 只增加疑虑。
            //   → N 只留在埋点（`item_delete` / `data_clear`）里。
            ? `<p class="t1">你删掉物品了</p>
               <p class="t2">要不要记点新的？<br>记下家里东西的到期日，之后自动帮你倒计时</p>`""",
    ),
    # ========== ② 隐私详情：device_id 表述改准（用户之声 🟡7） ==========
    (
        r"""        <div class="pd"><div class="pd-t">我们会上报什么</div><div class="pd-b">功能使用次数（打开、点击、保存各一次）、你的台账当前件数、一个本地随机生成的设备内标识（用于把同一次上报归到一台设备）。<b>不含</b>物品名称、日期、备注、分类名。<br>另外，关掉「使用数据」这个动作本身也会被记录一次 —— 详见「怎么关」。</div></div>""",
        r"""        <div class="pd"><div class="pd-t">我们会上报什么</div><div class="pd-b">功能使用次数（打开、点击、保存各一次）、你的台账当前件数、一个本地随机生成的设备内标识（用来把你这台设备的多次使用记在一起，不关联你的任何个人信息）。<b>不含</b>物品名称、日期、备注、分类名。<br>另外，关掉「使用数据」这个动作本身也会被记录一次 —— 详见「怎么关」。</div></div>""",
    ),
    # ========== ③ 导出数据：如实说明「目前只能导出、暂不支持导回」（用户之声 🟠F） ==========
    (
        r"""      <div class="setrow"><div class="t"><div class="n">导出数据</div><div class="d">导出为 JSON，含物品 / 分类 / 设置</div></div>""",
        r"""      <div class="setrow"><div class="t"><div class="n">导出数据</div><div class="d">导出为 JSON，含物品 / 分类 / 设置<br>目前只能导出，暂不支持导回本应用（v1.1 计划支持）</div></div>""",
    ),
    # ========== ④ 清空全部数据：如实说明「微信的清除缓存不会删这里的数据」（用户之声 🟠F） ==========
    (
        r"""      <div class="setrow"><div class="t"><div class="n">清空全部数据</div><div class="d">不可恢复</div></div>""",
        r"""      <div class="setrow"><div class="t"><div class="n">清空全部数据</div><div class="d">不可恢复<br>微信的「清除缓存」不会删除这里的数据，只有清空本小程序或删除小程序才会</div></div>""",
    ),
    # ========== ⑤ 删除确认框：补「删掉后无法恢复，也暂时无法从备份找回」（用户之声 🟠E） ==========
    # ⚠️ **单件删除**才是用户之声 🟠E 的直接对象（「手滑删错 → 永久丢失 → v1.0 没有可用备份」）；
    #   「清空全部数据」是另一条路径，一并补上（两处的用户预期都是「删了就没了」）。
    (
        r"""    openModal(`<h3>删除物品</h3><p>确定删除「${escapeHTML(it.name)}」吗？删除后不可恢复。</p>""",
        r"""    openModal(`<h3>删除物品</h3><p>确定删除「${escapeHTML(it.name)}」吗？删除后<b>不可恢复</b>，也<b>暂时无法从备份找回</b>（v1.0 不支持导入）。</p>""",
    ),
    (
        r"""    openModal(`<h3>清空全部数据</h3><p>将删除全部 ${DB.items.length} 件物品与自定义分类，操作<b>不可恢复</b>。确认继续？</p>""",
        r"""    openModal(`<h3>清空全部数据</h3><p>将删除全部 ${DB.items.length} 件物品与自定义分类，操作<b>不可恢复</b>，也<b>暂时无法从备份找回</b>（v1.0 不支持导入）。确认继续？</p>""",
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
    apply(PROTO, PROTO_REPS, "PROTO")
