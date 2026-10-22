# -*- coding: utf-8 -*-
"""
第八批落地 · 自检（第七轮用户之声报告）

新增：
  · 【DoD 51】**对外承诺句与实现一致** —— §1.3 两句绝对化承诺不得复活；
    设置页隐私行必须出现「会上报」且不得用「只统计」代替；开关说明必须写明「含台账件数与设备内标识」。
    （这类问题只在 PRD/原型文案层，自检读文本就能挡住回归，成本极低）
  · 【DoD 50】**北极星口径可判定** —— 分母、记 0、样本门槛、降级路径必须写死在 PRD 里
  · 【DoD 49】加强 —— 建议的**单位与分段控件一致**、带**来源物品名 + 距今天数**、超 30 天不再展示

DoD 对账扩到 **1–51 逐条**。
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. DoD 49 断言加强：单位同步 + 来源名 + 时效 + 过期不展示
# ------------------------------------------------------------------
rep(
    """  g.DB.lastShelfByCat = { c_food: { v: 6, u: "m" } };   // 只记了「食品」""",
    """  g.DB.lastShelfByCat = { c_food: { v: 6, u: "m", name:"纯牛奶", at: Date.now() - 3*86400000 } };   // 只记了「食品」""",
)

rep(
    """  assert(g.UI.form.lastShelfText.indexOf("6") >= 0, "建议应带上该分类的保质期值，实际：" + g.UI.form.lastShelfText);""",
    """  assert(g.UI.form.lastShelfText.indexOf("6") >= 0, "建议应带上该分类的保质期值，实际：" + g.UI.form.lastShelfText);
  // ⚠️ 值与单位必须同源：建议说「1 年」而分段控件选着「月」，来源可见只落实了一半
  assert(g.UI.form.shelfUnit === "m", "建议的单位应同步到分段控件选中态，实际：" + g.UI.form.shelfUnit);
  // ⚠️ 建议要标明来源物品名 + 距今天数（否则「上次」指向不明）
  assert(g.UI.form.lastShelfText.indexOf("纯牛奶") >= 0, "建议应标明来源物品名，实际：" + g.UI.form.lastShelfText);
  assert(g.UI.form.lastShelfText.indexOf("3 天前") >= 0, "建议应带时效，实际：" + g.UI.form.lastShelfText);""",
)

rep(
    """  assert(String(g.UI.form.shelfVal) === "6" && g.UI.form.shelfUnit === "m",
         "点击采用后应写入该分类的保质期，实际：" + g.UI.form.shelfVal + g.UI.form.shelfUnit);
  g.DB.lastShelfByCat = {};
  g.DB.items = [];
});""",
    """  assert(String(g.UI.form.shelfVal) === "6" && g.UI.form.shelfUnit === "m",
         "点击采用后应写入该分类的保质期，实际：" + g.UI.form.shelfVal + g.UI.form.shelfUnit);
  // 超过 30 天的记录不再展示建议（那一件可能早被处理掉了）
  g.UI.form.shelfVal = "";
  g.DB.lastShelfByCat = { c_food: { v: 6, u: "m", name:"纯牛奶", at: Date.now() - 40*86400000 } };
  g.handleAction("pick-cat", { dataset:{ id:"c_food" } }, {});
  assert(!g.UI.form.lastShelfText, "超过 30 天的建议不再展示，实际：" + g.UI.form.lastShelfText);
  g.DB.lastShelfByCat = {};
  g.DB.items = [];
});""",
)

# ------------------------------------------------------------------
# 2. 新增 DoD 50 / 51 断言
# ------------------------------------------------------------------
rep(
    """check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {""",
    """check("北极星 = D+7 活跃率：分母 / 记 0 / 样本门槛 / 降级路径都写死【DoD 50】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  assert(prd.indexOf("D+7 活跃率") >= 0, "北极星应改为 D+7 活跃率");
  assert(prd.indexOf("台账厚度中位数 ≥ 3 件") < 0,
         "北极星不得再用「台账厚度中位数 ≥ 3 件」—— 存量度量频次，且用户越成功台账越薄，指标与目标反向");
  assert(prd.indexOf("分母 = 首次成功录入的设备数") >= 0, "北极星必须写死分母（否则是幸存者偏差）");
  assert(prd.indexOf("没回来的设备一律记 0") >= 0, "北极星必须写死「没回来记 0，不算缺失」");
  assert(prd.indexOf("样本 ≥ 100 台设备") >= 0, "失败线必须带最小样本量门槛");
  assert(prd.indexOf("样本不足 100 台则该期不判定失败") >= 0, "样本不足时应不判定失败");
  assert(prd.indexOf("护栏") >= 0, "台账厚度应降为护栏指标");
  assert(prd.indexOf("降级为「日均 `home_view` 设备数」") >= 0, "北极星必须写明降级路径");
});

check("对外承诺句与实现一致：§1.3 两句承诺已范围划准 + 设置页隐私如实声明【DoD 51】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 「无隐私成本」不得再写「数据全部本地存储，不上传服务器」（与埋点实现矛盾）
  assert(prd.indexOf("数据全部本地存储，不上传服务器") < 0,
         "§1.3 仍写「数据全部本地存储，不上传服务器」—— 这句最容易被抄去做推广文案");
  assert(prd.indexOf("业务数据全部存在本机、不上传") >= 0, "§1.3 应写明「业务数据不上传」并划准范围");
  // ② 「记得住」不得再承诺推送
  assert(prd.indexOf("被提醒才知道") < 0, "§1.3「记得住」仍承诺推送（v1.0 无后台推送，用户当场可证伪）");
  assert(prd.indexOf("打开就被提醒") >= 0, "§1.3「记得住」应降级为「打开就被提醒」");
  // ③ 设置页隐私行必须出现「会上报」，且不得把上报说成「只统计」
  assert(src.indexOf("只统计功能使用次数") < 0, "设置页隐私行仍把「上报」写成「统计」（把透明度做成了模糊）");
  assert(src.indexOf("会上报") > 0, "设置页隐私行必须出现「会上报」三个字");
  assert(src.indexOf("你的台账件数") > 0, "隐私行必须如实列出台账件数这一类出网");
  assert(src.indexOf("随机设备内标识") > 0, "隐私行必须如实列出设备内标识这一类出网");
  // ④ 隐私详情必须可展开，且三段齐全
  assert(src.indexOf("toggle-privacy-detail") > 0, "隐私声明必须可展开（用户要能核对，不能只让用户信）");
  assert(src.indexOf("我们会上报什么") > 0 && src.indexOf("我们不会上报什么") > 0 && src.indexOf("怎么关") > 0,
         "隐私详情必须是「上报什么 / 不上报什么 / 怎么关」三段式");
  // ⑤ 开关说明必须写明关掉后连台账件数与设备内标识也不上报
  assert(src.indexOf("关闭后不再上报任何使用统计（含台账件数与设备内标识）") > 0,
         "开关说明必须写明「关闭后不再上报任何使用统计（含台账件数与设备内标识）」");
});

check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {""",
)

# ------------------------------------------------------------------
# 3. 对账扩到 1–51
# ------------------------------------------------------------------
rep(
    """check("DoD 1–49 逐条对账：除人工验收项外，每条都有对应断言标记", () => {""",
    """check("DoD 1–51 逐条对账：除人工验收项外，每条都有对应断言标记", () => {""",
)

rep(
    """  for (let n = 1; n <= 49; n++) if (MANUAL.indexOf(n) < 0) need.push(n);""",
    """  for (let n = 1; n <= 51; n++) if (MANUAL.indexOf(n) < 0) need.push(n);""",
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
print("✅ 自检（第八批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
