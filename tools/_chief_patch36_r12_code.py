# -*- coding: utf-8 -*-
"""
第十批落地 A · 原型（第八轮评审）

交互师量测 + 技术官 + 用户之声在快照上抓到的真缺陷，逐条修：

  🔴 A1 `.btn-ghost` **定义了两次**，后定义覆盖先定义 →
        「完成并返回首页」（连续录入模式**唯一的离开路径**）被渲染成**红色 50px 危险按钮**，
        用户以为点了会删东西而不敢点；`.btn-ghost.safe` 零使用也印证了原设计意图被覆盖。
        修法：拆成 `.btn-wide`（添加页次级大按钮）/ `.btn-ghost`（详情页删除，危险红 + #F3CFCA 描边）。
  🔴 A2 设置页「提醒阈值」整行**塌陷成 238px 高**：`.setrow` 是两列 flex，阈值分段控件的
        max-content 宽（282px）超过内容宽（290px）→ 自由空间为负 → `.t` 被压到 min-content，
        说明文字竖排成每行 2.6 个字。修法：给该行加 `stack` 类（说明独占一行、分段控件独占一行均分）。
  🔴 A3 「保质期」行的单位分段控件**溢出卡片 16px，右端被裁**：值列只剩 202px，而
        input 78 + gap 8 + seg 150 = 236px。修法：分段 padding 11px 16px→11px 10px、input 78→70。
  🔴 A4 日历格 `aspect-ratio:1` + `min-height:44px` 会把 44px 最小高度**传递到宽度轴**
        → 格子实为 44×44，7 列网格 320px 溢出容器 298px 达 22px，**最右一列被裁 8px**。
        （PRD §11 写的「宽 ≈40.9px」与实现不符，一并改。）
        修法：宽度交给轨道（`width:100%;aspect-ratio:auto`），圆角改 12px 避免 40.86×44 的椭圆。
  🔴 A5 详情页大数字与 PRD §6.3 不符：0 天渲染成「0天」、≥365 渲染成「420天」、过期渲染成「12天前到期」；
        列表卡的 `cdHTML()` 是对的。修法：抽 `daysParts()` 纯函数，两处共用同一套分支。
  🟠 A6 `item_delete` 在**删除未生效**时仍上报事件 + toast「已删除 1 件物品」
        → 界面说删了、实际没删、后台计数虚高。修法：找不到物品就中止，不上报、不提示成功。
  🟠 A7 `toggle-analytics` **先置位再 track**，而 `track()` 第一行是「关了就 return」
        → 「我关掉了」这条记录被自己的下一行掐死，后台永远不知道有设备关闭了埋点
        → 用户行使隐私权后被北极星判成「没回来」。修法：先上报再置位（两种方向都发得出去）。
  🟠 A8 六类高频可点元素热区 < 44px：`.chip` 34.8 / `.cselect` 40 / `.datebtn` 26 /
        `.textbtn` 43.2 / `.cal-today`+`.cal-cancel` 24.4 / `.hintlink` 15 → 统一补 min-height:44px。
  🟠 A9 首屏 30 秒文案是**用户可见的唯一一句话**，但它承诺的前提（包装在手边）在空态场景不成立。
        修法：用户可见文案改「记下家里东西的到期日，之后自动帮你倒计时」。
  🟠 A10 空态只有一种：台账会**自然变空**（用完→删除 / 到期→终局归档），此时显示「还没有物品」
        等于把产品的成功时刻显示成「你什么都没记过」。修法：补第二种空态。
"""
import io, sys

P = "prototype/index.html"
s = io.open(P, encoding="utf-8").read()
orig = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ==================================================================
# A1 · .btn-ghost 重复定义
# ==================================================================
rep(
    """.btn-ghost{display:block;width:calc(100% - 40px);margin:-14px 20px 26px;height:48px;border:none;background:transparent;
  color:var(--text-2);font-family:inherit;font-size:15px;font-weight:600;cursor:pointer}""",
    """/* ⚠️ 这个类**原来叫 .btn-ghost**，与下面「详情页删除按钮」的 .btn-ghost 重名 ——
   CSS 级联让后者全量覆盖前者，「完成并返回首页」被渲染成红色危险按钮。
   现在拆开：.btn-wide = 添加页次级大按钮；.btn-ghost = 详情页删除（危险）。 */
.btn-wide{display:block;width:calc(100% - 40px);margin:-14px 20px 26px;height:48px;border:none;background:transparent;
  color:var(--text-2);font-family:inherit;font-size:15px;font-weight:600;cursor:pointer}""",
)

rep(
    """.btn-ghost{
  display:block;width:calc(100% - 40px);margin:0 20px 12px;height:50px;border-radius:var(--r-pill);
  border:1px solid #DDE6E0;background:#fff;color:var(--danger);font-size:15.5px;font-weight:600;cursor:pointer;font-family:inherit;
}
.btn-ghost.safe{color:var(--primary-deep)}""",
    """/* 危险按钮：描边 #F3CFCA（PRD §8.2 原先只写了文字色，描边色在原型里压根不存在） */
.btn-ghost{
  display:block;width:calc(100% - 40px);margin:0 20px 12px;height:50px;border-radius:var(--r-pill);
  border:1px solid #F3CFCA;background:#fff;color:var(--danger);font-size:15.5px;font-weight:600;cursor:pointer;font-family:inherit;
}""",
)

rep(
    """    ${(!editing && DB.continuousMode !== false) ? `<button class="btn-ghost" data-act="finish-batch">完成并返回首页</button>` : ""}`;""",
    """    ${(!editing && DB.continuousMode !== false) ? `<button class="btn-wide" data-act="finish-batch">完成并返回首页</button>` : ""}`;""",
)

# ==================================================================
# A2 · 设置页阈值行堆叠
# ==================================================================
rep(
    """.setrow{display:flex;align-items:center;gap:12px;padding:15px 18px;border-bottom:1px solid var(--line)}""",
    """.setrow{display:flex;align-items:center;gap:12px;padding:15px 18px;border-bottom:1px solid var(--line)}
/* 标签 + 控件并排放不下时（如阈值分段控件 282px > 内容宽 290px-12px gap），
   自由空间为负 → .t 被压到 min-content，说明文字竖排成每行 2.6 个字、行高涨到 238px。
   .stack 让说明独占一行、控件独占一行均分。 */
.setrow.stack{flex-wrap:wrap}
.setrow.stack .t{flex:1 1 100%}
.setrow.stack .seg{width:100%;justify-content:space-between}
.setrow.stack .seg button{flex:1}""",
)

rep(
    """      <div class="setrow">
        <div class="t"><div class="n">提醒阈值</div><div class="d">剩余天数小于等于阈值时判定为即将到期</div></div>
        <div class="seg" data-seg="threshold">""",
    """      <div class="setrow stack">
        <div class="t"><div class="n">提醒阈值</div><div class="d">剩余 ≤ 阈值时判为即将到期</div></div>
        <div class="seg" data-seg="threshold">""",
)

# ==================================================================
# A3 · 保质期行分段控件压缩
# ==================================================================
rep(
    """.seg button{
  border:none;background:transparent;font-family:inherit;font-size:14px;color:var(--text-2);
  padding:11px 16px;border-radius:999px;cursor:pointer;transition:all .16s ease;
  min-height:44px;display:flex;align-items:center;justify-content:center;
}""",
    """/* padding 11px 16px 时，3 单位分段宽 150px + input 78px + gap 8px = 236px > 值列可用 202px
   → 溢出卡片 16px、右端被裁。压到 11px 10px（3 段 114px）+ input 70px = 192px ✓
   热区仍由 min-height:44px 保证不变。 */
.seg button{
  border:none;background:transparent;font-family:inherit;font-size:14px;color:var(--text-2);
  padding:11px 10px;border-radius:999px;cursor:pointer;transition:all .16s ease;
  min-height:44px;display:flex;align-items:center;justify-content:center;
}""",
)

rep(
    """          <input type="number" id="shelfInput" placeholder="请输入" value="${f.shelfVal}" min="1" max="9999" step="1" style="width:78px">""",
    """          <input type="number" id="shelfInput" placeholder="请输入" value="${f.shelfVal}" min="1" max="9999" step="1" style="width:70px">""",
)

# ==================================================================
# A4 · 日历格不溢出
# ==================================================================
rep(
    """.cd-cell{
  aspect-ratio:1;min-height:44px;border:none;background:transparent;font-family:inherit;font-size:13.5px;color:var(--text);
  border-radius:50%;cursor:pointer;display:flex;align-items:center;justify-content:center;
}""",
    """/* ⚠️ `aspect-ratio:1` + `min-height:44px` 会把 44px 最小高度**传递到宽度轴**（min-width:auto），
   格子实为 44×44 → 7 列 320px 溢出容器 298px 达 22px，最右一列被裁 8px。
   宽度交给网格轨道（40.86px），高度保 44px；圆角改 12px，避免 40.86×44 的椭圆。 */
.cd-cell{
  width:100%;min-height:44px;border:none;background:transparent;font-family:inherit;font-size:13.5px;color:var(--text);
  border-radius:12px;cursor:pointer;display:flex;align-items:center;justify-content:center;
}""",
)

# ==================================================================
# A5 · 详情大数字复用 daysParts
# ==================================================================
rep(
    """function cdHTML(d, st, muted){""",
    """/**
 * 剩余天数的呈现分支 —— **列表卡与详情大数字共用**（PRD §6.3 要求两处语义一致）。
 * 此前详情页另写了一套：0 天→「0天」、≥365→「420天」、过期→「12天前到期」，
 * 与列表卡和 PRD §6.3 的表都不一致（同一件物品列表显示「2年45天」、详情显示「420天」）。
 */
function daysParts(d){
  if (d === null || d === undefined) return { num:"—", unit:"日期无效" };
  if (d < 0) return { num:String(Math.abs(d)), unit:"天前" };
  if (d === 0) return { num:"今天", unit:"到期" };
  if (d >= 365){ const y = Math.floor(d/365), r = d % 365; return { num:String(y), unit: r ? ("年 "+r+" 天") : "年" }; }
  return { num:String(d), unit:"天" };
}
function cdHTML(d, st, muted){""",
)

rep(
    """          <div class="big num ${cdClass(it.status)}">${it.days===null?"—":(it.days<0?Math.abs(it.days):it.days)}<small>${it.days===null?"日期无效":(it.days<0?"天前到期":"天")}</small></div>""",
    """          <div class="big num ${cdClass(it.status)}">${(()=>{ const dp = daysParts(it.days); return dp.num+"<small>"+dp.unit+"</small>"; })()}</div>""",
)

# ==================================================================
# A6 · 删除未生效时不上报、不提示成功
# ==================================================================
rep(
    """    const del = DB.items.find(x=>x.id===id);
    DB.items = DB.items.filter(x=>x.id!==id);
    save(DB); closeModal(); UI.page = "home"; UI.catFilter="all"; UI.statusFilter="all";
    render();
    // ⚠️ 禁上报 null：找不到该物品（删除失败）时不上报 status 字段，而不是上报 null（§12）
    const delp = { item_id: id, age_days: del && del.createdAt ? Math.round((Date.now()-del.createdAt)/86400000) : 0 };
    if (del) delp.status = del.status;
    track("item_delete", delp);
    toast("已删除 1 件物品"); return;""",
    """    const del = DB.items.find(x=>x.id===id);
    // ⚠️ 删除**未生效**时：不上报整个事件（后台「删除数」不能虚高）、不弹「已删除」——
    // 此前哪怕物品早已不在库里，仍然上报并 toast「已删除 1 件物品」＝界面说删了、实际没删。
    if (!del){ closeModal(); toast("未找到该物品，未删除"); return; }
    DB.items = DB.items.filter(x=>x.id!==id);
    save(DB); closeModal(); UI.page = "home"; UI.catFilter="all"; UI.statusFilter="all";
    render();
    track("item_delete", { item_id: id, status: del.status, age_days: del.createdAt ? Math.round((Date.now()-del.createdAt)/86400000) : 0 });
    toast("已删除 1 件物品"); return;""",
)

# ==================================================================
# A7 · toggle-analytics：先上报再置位
# ==================================================================
rep(
    """  if (act === "toggle-analytics"){ DB.analytics = !(DB.analytics !== false); save(DB); render(); track("analytics_toggle", { enabled: String(DB.analytics !== false) }); toast(DB.analytics!==false?"已开启使用数据统计":"已关闭使用数据统计"); return; }""",
    """  if (act === "toggle-analytics"){
    const next = !(DB.analytics !== false);
    // ⚠️ 必须**先上报再置位**：track() 第一行是「关了就 return」，
    // 先置位的话「我关掉了」这条记录会被自己的下一行掐死 —— 后台永远不知道有设备关闭了埋点，
    // 而北极星会把这些设备判成「没回来」（把最守隐私的用户判成流失用户）。
    // 临时放开开关，让「开关变更」这条记录在**两个方向**上都发得出去（§12：analytics_toggle 不受开关限制）。
    DB.analytics = true;
    track("analytics_toggle", { enabled: String(next) });
    DB.analytics = next; save(DB); render();
    toast(next?"已开启使用数据统计":"已关闭使用数据统计"); return;
  }""",
)

# ==================================================================
# A8 · 六类热区补 min-height
# ==================================================================
rep(
    """.textbtn{
  border:none;background:transparent;color:var(--primary-deep);font-size:16px;font-weight:600;
  cursor:pointer;padding:12px 8px;font-family:inherit;
}""",
    """.textbtn{
  border:none;background:transparent;color:var(--primary-deep);font-size:16px;font-weight:600;
  cursor:pointer;padding:12px 8px;font-family:inherit;min-height:44px;
}""",
)

rep(
    """.chip{
  border:1px solid var(--line-2);background:#fff;color:var(--text-2);border-radius:var(--r-chip);
  padding:9px 17px;font-size:14px;white-space:nowrap;cursor:pointer;font-family:inherit;
  transition:all .16s ease;""",
    """.chip{
  border:1px solid var(--line-2);background:#fff;color:var(--text-2);border-radius:var(--r-chip);
  padding:9px 17px;font-size:14px;white-space:nowrap;cursor:pointer;font-family:inherit;
  transition:all .16s ease;min-height:44px;display:flex;align-items:center;""",
)

rep(
    """.datebtn{
  border:none;background:transparent;font-family:inherit;font-size:15px;color:var(--text);
  cursor:pointer;padding:4px 0;text-align:right;
}""",
    """.datebtn{
  border:none;background:transparent;font-family:inherit;font-size:15px;color:var(--text);
  cursor:pointer;padding:4px 0;text-align:right;min-height:44px;
}""",
)

rep(
    """.cal-today,.cal-cancel{
  border:none;background:transparent;font-family:inherit;font-size:13.5px;cursor:pointer;padding:4px 8px;border-radius:8px;
}""",
    """.cal-today,.cal-cancel{
  border:none;background:transparent;font-family:inherit;font-size:13.5px;cursor:pointer;padding:4px 8px;border-radius:8px;
  min-height:44px;display:flex;align-items:center;justify-content:center;
}""",
)

rep(
    """.cselect{
  border:1.5px solid var(--line-2);background:#fff;border-radius:14px;padding:11px 20px;font-size:15px;
  color:var(--text-2);cursor:pointer;font-family:inherit;position:relative;transition:all .16s ease;
}""",
    """.cselect{
  border:1.5px solid var(--line-2);background:#fff;border-radius:14px;padding:11px 20px;font-size:15px;
  color:var(--text-2);cursor:pointer;font-family:inherit;position:relative;transition:all .16s ease;
  min-height:44px;display:flex;align-items:center;
}""",
)

rep(
    """.hintlink{display:block;background:transparent;border:none;padding:0 0 10px;font-family:inherit;font-size:12.5px;
  color:var(--primary-deep);cursor:pointer;text-align:left;text-decoration:underline}""",
    """.hintlink{display:block;background:transparent;border:none;padding:0 0 10px;font-family:inherit;font-size:12.5px;
  color:var(--primary-deep);cursor:pointer;text-align:left;text-decoration:underline;min-height:44px}""",
)

# ==================================================================
# A9 + A10 · 首屏文案 + 第二种空态
# ==================================================================
rep(
    """      : `<div class="emptytxt">
          <div class="big">${ICON.box}</div>
          <p class="t1">还没有物品</p>
          <p class="t2">点下方 + 添加第一件<br>包装在手边时 30 秒录完，之后自动帮你倒计时</p>
          <button class="go" data-act="go" data-page="add">${ICON.plusSm} 添加物品</button>
        </div>`;""",
    """      : `<div class="emptytxt">
          <div class="big">${ICON.box}</div>
          ${handledCount > 0
            ? `<p class="t1">你已经处理掉 ${handledCount} 件物品了</p>
               <p class="t2">要不要记点新的？<br>记下家里东西的到期日，之后自动帮你倒计时</p>`
            : `<p class="t1">还没有物品</p>
               <p class="t2">点下方 + 添加第一件<br>记下家里东西的到期日，之后自动帮你倒计时</p>`}
          <button class="go" data-act="go" data-page="add">${ICON.plusSm} 添加物品</button>
        </div>`;""",
)

missing = []
for old, new in REPS:
    c = s.count(old)
    if c != 1:
        missing.append("x%d :: %s" % (c, old[:78].replace("\n", "\\n")))
    else:
        s = s.replace(old, new, 1)

if missing:
    print("❌ 未命中 %d 项，未写盘：" % len(missing))
    for m in missing:
        print("   - " + m)
    sys.exit(1)

io.open(P, "w", encoding="utf-8").write(s)
print("✅ 原型（第十批A）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig, s.count("\n") + 1))
