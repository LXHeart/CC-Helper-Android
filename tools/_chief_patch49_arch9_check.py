# -*- coding: utf-8 -*-
"""第十一批 C：给第九轮架构师的三条改动补断言（DoD 58 新增 / DoD 49 补 PRD 结构断言 / DoD 24 补排序断言），
并给变异清单补 M21 / M22 —— 断言必须能证伪，否则等于没写。"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SC = os.path.join(ROOT, "tools", "selfcheck.js")
MC = os.path.join(ROOT, "tools", "mutation-check.js")

ANCHOR = r"""console.log("\n【DoD → 断言 对账（防止「规则写了、验收没跟上」）】");"""

NEW_BLOCK = r"""check("§7.3 lastShelfByCat 结构写全：来源可见三要素【DoD 49】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec73 = prd.slice(prd.indexOf("### 7.3"), prd.indexOf("### 7.4"));
  assert(sec73.length > 0, "未找到 §7.3 区间");
  // ⚠️ 只写 {v, u} 就是「只给一个数字」—— 用户无从判断该不该采用，等于变相给默认值
  assert(sec73.indexOf("v: 数值") >= 0, "§7.3 必须写明 lastShelfByCat 含 v（数值）");
  assert(sec73.indexOf("u: 单位") >= 0, "§7.3 必须写明 lastShelfByCat 含 u（单位）");
  assert(sec73.indexOf("name: 来源物品名") >= 0, "§7.3 必须写明 lastShelfByCat 含 name（来源物品名）");
  assert(sec73.indexOf("at: 记录时间戳") >= 0, "§7.3 必须写明 lastShelfByCat 含 at（记录时间戳）");
  // name 是用户自填字符串 → 必须写明只落本地、不进导出、不进上报
  assert(sec73.indexOf("不进导出") >= 0, "§7.3 必须写明 lastShelfByCat 不进导出");
  assert(sec73.indexOf("不进任何上报字段") >= 0, "§7.3 必须写明 lastShelfByCat 的 name 不进任何上报字段（§12 白名单）");
});

check("invalid 件在列表中排在末位（不是被剔除出列表）【DoD 24】", () => {
  g.DB.items = [
    { id:"v1", name:"正常件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:30, shelfUnit:"d",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:1 },
    { id:"iv1", name:"无期限件", cat:"c_food", prod:"", shelfVal:"", shelfUnit:"m",
      openDate:"", openVal:"", openUnit:"m", note:"", createdAt:2 }
  ];
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  const html = viewport.innerHTML;
  const iV = html.indexOf("正常件"), iI = html.indexOf("无期限件");
  assert(iV >= 0 && iI >= 0, "valid 与 invalid 件都应出现在列表里（invalid 是排末位，不是被剔除）");
  assert(iI > iV, "invalid 件必须排在全部有效物品之后（PRD §6.2 / §7.1 口径）");
  g.DB.items = [];
});

check("损坏重置：根对象 11 键 + 隐私选择不被静默复位【DoD 58】", () => {
  const LS = "shelf-life-manager-v1";
  const backup = sandbox.localStorage.getItem(LS);
  const backupPrefs = sandbox.localStorage.getItem(LS + "_prefs");
  const backupCorrupted = sandbox.localStorage.getItem(LS + "_corrupted");
  const oldAnalytics = g.DB.analytics, oldContinuous = g.DB.continuousMode;
  // ① 先让用户「关闭埋点 + 关连续录入模式」并落盘（偏好影子键随之写入）
  g.DB.analytics = false;
  g.DB.continuousMode = false;
  g.save(g.DB);
  // ② 再把主键整份写坏
  sandbox.localStorage.setItem(LS, "{坏掉的 JSON");
  const db = g.load();
  const KEYS = ["schemaVersion","threshold","notify","dnd","analytics","continuousMode",
                "categories","items","deviceId","lastCategory","lastShelfByCat"];
  assert(JSON.stringify(Object.keys(db).sort()) === JSON.stringify(KEYS.slice().sort()),
         "损坏重置后根对象键集合应恰好是 §7.5 的 11 键，实际：" + Object.keys(db).sort().join(","));
  // ⚠️ 这是**隐私问题**不是体验问题：analytics 缺键 → undefined → track() 的门 `=== false` 不成立 → 继续上报
  assert(db.analytics === false, "损坏重置后不得把用户「关闭埋点」静默复位为开启（隐私问题）");
  assert(db.continuousMode === false, "损坏重置后不得把连续录入模式静默关掉");
  // 恢复现场
  g.DB.analytics = oldAnalytics; g.DB.continuousMode = oldContinuous;
  if (backup !== null) sandbox.localStorage.setItem(LS, backup); else sandbox.localStorage.removeItem(LS);
  if (backupPrefs !== null) sandbox.localStorage.setItem(LS + "_prefs", backupPrefs); else sandbox.localStorage.removeItem(LS + "_prefs");
  if (backupCorrupted !== null) sandbox.localStorage.setItem(LS + "_corrupted", backupCorrupted); else sandbox.localStorage.removeItem(LS + "_corrupted");
});

""" + ANCHOR

MC_REPS = [
    (
        r"""  {
    id: "M20",
    desc: "PRD §14.5 删掉 packNpmManually（npm 三步前置缺失，上线直接失败，DoD 56）",
    file: "docs/PRD.md",
    from: "setting.packNpmManually",
    to:   "setting.packNpmDisabled"
  }
];""",
        r"""  {
    id: "M20",
    desc: "PRD §14.5 删掉 packNpmManually（npm 三步前置缺失，上线直接失败，DoD 56）",
    file: "docs/PRD.md",
    from: "setting.packNpmManually",
    to:   "setting.packNpmDisabled"
  },
  {
    id: "M21",
    desc: "损坏重置时不再从偏好影子键恢复 analytics（用户的关闭埋点选择被静默复位，DoD 58）",
    file: "prototype/index.html",
    from: "analytics: prefs.analytics !== undefined ? prefs.analytics : DEFAULTS.analytics,",
    to:   "analytics: DEFAULTS.analytics,"
  },
  {
    id: "M22",
    desc: "PRD §7.3 删掉 lastShelfByCat 的 name/at（来源可见只剩一个数字，DoD 49）",
    file: "docs/PRD.md",
    from: "name: 来源物品名, at: 记录时间戳",
    to:   "name: 来源物品名"
  },
  {
    id: "M23",
    desc: "原型 fresh 补齐 lastShelfByCat / lastCategory（根对象键集合不再是 §7.5 的 11 键，DoD 58）",
    file: "prototype/index.html",
    from: "    lastCategory: null,\n    lastShelfByCat: {},",
    to:   "    // 变异：去掉这两个设备状态键"
  }
];""",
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
    with io.open(SC, encoding="utf-8") as f:
        src = f.read()
    if src.count(ANCHOR) != 1:
        sys.stderr.write("ANCHOR MISS\n"); sys.exit(1)
    src = src.replace(ANCHOR, NEW_BLOCK, 1)
    with io.open(SC, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK: inserted -> %s" % SC)
    apply(MC, MC_REPS)
