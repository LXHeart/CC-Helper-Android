# -*- coding: utf-8 -*-
"""
第八批落地 · 原型（第七轮用户之声报告）

  🔴 B3 设置页隐私行：把「上报」写成「统计」+ 只说了三类出网里的一类（漏了台账件数与设备内标识）
       → 改成明写「**会上报**」三类；开关说明补「含台账件数与设备内标识」。
       → 隐私行做成**可展开详情**（上报什么 / 不上报什么 / 怎么关）—— 承诺句解决「用户信不信」，
         可展开详情解决「用户能不能核对」。
  🟡 A3-1 建议条显示「上次用：1 年」但单位分段控件选中「月」→ 值与单位不同源 = 来源可见只落实一半
       → 建议的单位**同步到分段控件选中态**（只改单位，不写数值）。
  🟡 A3-2 建议只说「上次用」，没说清是哪一件、多久以前
       → 建议带**来源物品名 + 距今天数**；超过 30 天不再展示（那一件可能早就被处理掉了）。

`lastShelfByCat` 的结构随之扩展为 `{ v, u, name, at }`。
"""
import io, sys

P = "prototype/index.html"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. UI 状态：加 privacyOpen
# ------------------------------------------------------------------
rep(
    """const UI = { page:"home", catFilter:"all", statusFilter:"all", editingId:null, form:null, categoryId:null,
             calOpen:null, cal:{}, showHandled:false };""",
    """const UI = { page:"home", catFilter:"all", statusFilter:"all", editingId:null, form:null, categoryId:null,
             calOpen:null, cal:{}, showHandled:false, privacyOpen:false };""",
)

# ------------------------------------------------------------------
# 2. CSS：隐私详情块
# ------------------------------------------------------------------
rep(
    """.kv .v{color:var(--text-2);font-weight:500;text-align:right}""",
    """.kv .v{color:var(--text-2);font-weight:500;text-align:right}
/* 隐私可展开详情：承诺句解决「用户信不信」，可展开详情解决「用户能不能核对」（§14.3 / DoD 51） */
.privacy-detail{padding:4px 18px 14px;border-bottom:1px solid var(--line)}
.pd{margin-top:10px}
.pd-t{font-size:13px;font-weight:700;color:var(--text);margin-bottom:3px}
.pd-b{font-size:12.5px;line-height:1.6;color:var(--text-2)}
.pd-b b{color:var(--text);font-weight:700}""",
)

# ------------------------------------------------------------------
# 3. 设置页隐私行改写 + 可展开详情 + 开关文案
# ------------------------------------------------------------------
rep(
    """      <div class="kv"><span class="k">隐私</span><span class="v">物品信息仅存本机，不上传；只统计功能使用次数</span></div>
      <div class="setrow"><div class="t"><div class="n">使用数据</div><div class="d">关闭后不再上报功能使用统计，不影响其他功能</div></div>""",
    """      <div class="kv" data-act="toggle-privacy-detail" style="cursor:pointer">
        <span class="k">隐私</span><span class="v">物品名称 / 日期 / 备注只存在本机，不会上传；我们只上报功能使用次数、你的台账件数和一个随机设备内标识（不含物品内容） ${UI.privacyOpen?"▴":"▾"}</span>
      </div>
      ${UI.privacyOpen ? `<div class="privacy-detail">
        <div class="pd"><div class="pd-t">我们会上报什么</div><div class="pd-b">功能使用次数（打开、点击、保存各一次）、你的台账当前件数、一个本地随机生成的设备内标识（用于把同一次上报归到一台设备）。<b>不含</b>物品名称、日期、备注、分类名。</div></div>
        <div class="pd"><div class="pd-t">我们不会上报什么</div><div class="pd-b">不采集位置、通讯录、相册；不需要注册登录；物品名称、日期、备注只存在你手机上。</div></div>
        <div class="pd"><div class="pd-t">怎么关</div><div class="pd-b">关掉下方「使用数据」开关后，以上统计全部不再上报，其他功能不受影响。</div></div>
      </div>` : ""}
      <div class="setrow"><div class="t"><div class="n">使用数据</div><div class="d">关闭后不再上报任何使用统计（含台账件数与设备内标识），不影响其他功能</div></div>""",
)

# ------------------------------------------------------------------
# 4. 隐私详情展开/收起
# ------------------------------------------------------------------
rep(
    """  if (act === "toggle-analytics"){""",
    """  if (act === "toggle-privacy-detail"){ UI.privacyOpen = !UI.privacyOpen; render(); return; }
  if (act === "toggle-analytics"){""",
)

# ------------------------------------------------------------------
# 5. 建议：按分类 + 来源名 + 时效 + 单位同步
# ------------------------------------------------------------------
rep(
    """function lastShelfOf(catId){
  if (!DB || !catId) return null;
  const m = DB.lastShelfByCat;
  if (!m || !m[catId]) return null;
  const v = Number(m[catId].v);
  if (!Number.isFinite(v) || v <= 0) return null;
  return { v: v, u: m[catId].u || "m" };
}""",
    """const SUGGEST_MAX_AGE = 30 * 86400000;   // 超过 30 天不再展示建议（那一件可能早被处理掉了）
function relDays(ts){
  const d = Math.floor((Date.now() - ts) / 86400000);
  if (d <= 0) return "今天";
  if (d === 1) return "昨天";
  return d + " 天前";
}
function lastShelfOf(catId){
  if (!DB || !catId) return null;
  const m = DB.lastShelfByCat;
  if (!m || !m[catId]) return null;
  const v = Number(m[catId].v);
  if (!Number.isFinite(v) || v <= 0) return null;
  if (m[catId].at && (Date.now() - m[catId].at) > SUGGEST_MAX_AGE) return null;   // 过期不展示
  return { v: v, u: m[catId].u || "m", name: m[catId].name || "", at: m[catId].at || 0 };
}""",
)

rep(
    """  const ls = lastShelfOf(f.cat);
  if (ls){
    const cn = (DB.categories.find(c => c.id === f.cat) || {}).name || "该分类";
    f.lastShelfText = "上次用（" + cn + "）：" + fmtShelf(ls.v, ls.u) + "（点击采用）";
  } else {
    f.lastShelfText = "";
  }
  return f;
}""",
    """  const ls = lastShelfOf(f.cat);
  if (ls){
    const cn = (DB.categories.find(c => c.id === f.cat) || {}).name || "该分类";
    // ⚠️ 建议要带**来源物品名 + 距今天数** —— 只说「上次用」时，批量录 5 种商品时「上次」指向不明
    const src = ls.name ? (" · 来自「" + ls.name + "」" + (ls.at ? (" · " + relDays(ls.at)) : "")) : "";
    f.lastShelfText = "上次用（" + cn + "）：" + fmtShelf(ls.v, ls.u) + src + "（点击采用）";
    // ⚠️ 单位必须与分段控件选中态一致 —— 建议说「1 年」而控件选着「月」，来源可见只落实了一半
    //（只改单位选中态，不写数值，不违反 §3.1「保质期不做默认值预填」）
    f.shelfUnit = ls.u;
  } else {
    f.lastShelfText = "";
  }
  return f;
}""",
)

# ------------------------------------------------------------------
# 6. 保存时记下来源物品名与时间
# ------------------------------------------------------------------
rep(
    """      DB.lastShelfByCat[payload.cat] = { v: sv, u: payload.shelfUnit };   // 按分类记住（DoD 49）""",
    """      DB.lastShelfByCat[payload.cat] = { v: sv, u: payload.shelfUnit, name: payload.name, at: Date.now() };   // 按分类记住 + 来源名 + 时间（DoD 49）""",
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
print("✅ 原型（第八批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
