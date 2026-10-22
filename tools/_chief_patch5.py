# -*- coding: utf-8 -*-
"""Chief 第五批：录入路径两组二选一（放开「只填开封组」）+ 开封错误归属独立 + PRD 对齐。"""
import io, sys

def patch(path, req, opt=None):
    s = io.open(path, encoding="utf-8").read()
    bad = []
    for i, (old, new) in enumerate(req, 1):
        n = s.count(old)
        if n != 1:
            bad.append("%s 必需 %d 命中 %d 次" % (path, i, n)); continue
        s = s.replace(old, new, 1)
    for i, (old, new) in enumerate(opt or [], 1):
        n = s.count(old)
        if n != 1:
            bad.append("%s 可选 %d 命中 %d 次" % (path, i, n)); continue
        s = s.replace(old, new, 1)
    return s, bad

# ================= 原型 =================
proto, bad1 = patch("prototype/index.html", [
    # 表单：去掉生产日期 / 保质期的必填星号
    ("""        <div class="lab">生产日期<span class="req">*</span></div>""",
     """        <div class="lab">生产日期</div>"""),
    ("""        <div class="lab">保质期<span class="req">*</span></div>""",
     """        <div class="lab">保质期</div>"""),
    # 表单顶部提示两组二选一
    ("""    <div class="formcard">
      <div class="row ${f.errors.name?"active":""}">""",
     """    <div class="formcard">
      <div style="font-size:12.5px;color:var(--hint);padding:12px 18px 2px;line-height:1.5">请至少填写「生产日期 + 保质期」或「开封日期 + 开封后期限」其中一组</div>
      ${f.errors.form ? `<div class="err show">${f.errors.form}</div>` : ""}
      <div class="row ${f.errors.name?"active":""}">"""),
    # 开封组：错误挂自己的行 + 输入框上限
    ("""          <input type="number" id="openValInput" placeholder="请输入" value="${f.openVal}" style="width:90px">""",
     """          <input type="number" id="openValInput" placeholder="请输入" value="${f.openVal}" min="1" max="9999" step="1" style="width:90px">"""),
    ("""            <button class="${f.openUnit==="d"?"on":""}" data-act="open-unit" data-u="d">天</button>
          </div>
        </div></div>
    </div>`;""",
     """            <button class="${f.openUnit==="d"?"on":""}" data-act="open-unit" data-u="d">天</button>
          </div>
        </div></div>
      ${f.errors.open ? `<div class="err show">${f.errors.open}</div>` : ""}
    </div>`;"""),
    # 展开区说明按新规则改写
    ("""<div class="note">${ICON.warn}<span>同时填写后，最终到期日取「生产日期+保质期」与「开封后可用至」中的较早者。</span></div>""",
     """<div class="note">${ICON.warn}<span>两组都填时，最终到期日取「生产日期+保质期」与「开封后可用至」中的较早者；只填一组时按该组计算。</span></div>"""),
    # 保存校验：两组二选一 + 错误归属独立
    ("""  if (!f.prod) errs.prod = "请选择生产日期";
  else if (fromISO(f.prod) > today()) errs.prod = "生产日期不能晚于今天";
  const sv = Number(f.shelfVal);
  if (!f.shelfVal || !Number.isFinite(sv) || sv <= 0) errs.shelf = "请填写保质期";
  else if (!Number.isInteger(sv)) errs.shelf = "保质期需为整数";
  else if (sv > 9999) errs.shelf = "保质期不能超过 9999";
  const ov = Number(f.openVal);
  const hasOpenVal = f.openVal !== "" && f.openVal !== null && Number.isFinite(ov) && ov > 0;
  if ((f.openDate && !hasOpenVal) || (!f.openDate && hasOpenVal)) errs.shelf = errs.shelf || "请同时填写开封日期与开封后期限";""",
     """  // 两组二选一：「生产日期 + 保质期」与「开封日期 + 开封后期限」，至少填一组（PRD §6.1.4）
  const sv = Number(f.shelfVal);
  const hasShelfVal = f.shelfVal !== "" && f.shelfVal !== null && Number.isFinite(sv) && sv > 0;
  const ov = Number(f.openVal);
  const hasOpenVal = f.openVal !== "" && f.openVal !== null && Number.isFinite(ov) && ov > 0;
  // 组一：生产日期 + 保质期（同生共死）
  if (f.prod && fromISO(f.prod) > today()) errs.prod = "生产日期不能晚于今天";
  else if (f.prod && !hasShelfVal) errs.shelf = "已选生产日期，请同时填写保质期";
  else if (!f.prod && hasShelfVal) errs.prod = "已填写保质期，请同时选择生产日期";
  if (hasShelfVal && !Number.isInteger(sv)) errs.shelf = "保质期需为整数";
  else if (hasShelfVal && sv > 9999) errs.shelf = "保质期不能超过 9999";
  // 组二：开封日期 + 开封后期限（同生共死；错误挂自己的行，不复用保质期的错误键）
  if (f.openDate && fromISO(f.openDate) > today()) errs.open = "开封日期不能晚于今天";
  else if (f.openDate && !hasOpenVal) errs.open = "已选开封日期，请同时填写开封后期限";
  else if (!f.openDate && hasOpenVal) errs.open = "已填写开封后期限，请同时选择开封日期";
  if (hasOpenVal && !Number.isInteger(ov)) errs.open = "开封后期限需为整数";
  else if (hasOpenVal && ov > 9999) errs.open = "开封后期限不能超过 9999";
  // 至少填一组
  const hasShelfGroup = !!f.prod && hasShelfVal;
  const hasOpenGroup = !!f.openDate && hasOpenVal;
  if (!hasShelfGroup && !hasOpenGroup && !errs.prod && !errs.shelf && !errs.open){
    errs.form = "请至少填写「生产日期 + 保质期」或「开封日期 + 开封后期限」其中一组";
  }"""),
    # payload：未填的保质期不落 0
    ("""    shelfVal:sv, shelfUnit:f.shelfUnit,""",
     """    shelfVal: hasShelfVal ? sv : "", shelfUnit:f.shelfUnit,"""),
])

# ================= PRD =================
prd, bad2 = patch("docs/PRD.md", [
    ("""- v1.0 的录入组合只有一种：**生产日期 + 保质期 必填**，**开封日期 + 开封后期限 成对选填**。
  - 只填生产日期与保质期 → 最终到期日 = 生产日期 + 保质期。
  - 两组都填 → 取较早者；详情页标注「当前以开封后期限为准」。
  - 「只填开封日期与开封后期限、不填生产日期」在 v1.0 **不支持**（见 §3.2 与 §16.2 #10），v1.2 评估；这样保证到期日口径唯一、可排序、不会出现「缺生产日期」的半残数据。""",
     """- v1.0 的录入组合为**两组二选一**：「生产日期 + 保质期」与「开封日期 + 开封后期限」，**至少填一组**。
  - 只填「生产日期 + 保质期」→ 最终到期日 = 生产日期 + 保质期。
  - 只填「开封日期 + 开封后期限」→ 最终到期日 = 开封后可用至，详情页标注「当前以开封后期限为准」。
  - 两组都填 → 取较早者；详情页标注「当前以开封后期限为准」。
  - **每组内部同生共死**：填了生产日期就必须填保质期，填了开封日期就必须填开封后期限；半组数据一律拦截。
  - 放开「只填开封组」的理由：§1.1 指出的核心痛点就是化妆品用户「只记得开封日期」，
    若强制生产日期必填，**最需要帮助的用户反而被卡在第一步**（见 §16.1 风险表）。
  - 「**直接填到期日**」（药盒只印「有效期至 2027-03」时的第三条路）列入 **v1.1**，见 §16.2。"""),
    ("""| 生产日期 | 生产日期 * | 日期选择器（日历图标） | 是 | 不得晚于今天 | 请选择生产日期 |
| 保质期 | 保质期 * | 数字输入 + 单位分段（年/月/天） | 是 | 大于 0 | 请输入 |""",
     """| 生产日期 | 生产日期 | 日期选择器（日历图标） | 与保质期**同生共死** | 不得晚于今天 | 请选择生产日期 |
| 保质期 | 保质期 | 数字输入 + 单位分段（年/月/天） | 与生产日期**同生共死** | 1–9999 的整数 | 请输入 |"""),
    ("""| 生产日期 | 必填，≤ 今天 | 请选择生产日期 / 生产日期不能晚于今天 |
| 保质期 | 必填，**1–9999 的整数** | 请填写保质期 / 保质期需为整数 / 保质期不能超过 9999 |
| 开封日期 | 选填，≤ 今天 | 开封日期不能晚于今天 |
| 开封后期限 | 与开封日期**同生共死**（填一个补齐另一个） | 请同时填写开封日期与开封后期限 |""",
     """| 生产日期 | 与保质期**同生共死**；≤ 今天 | 请选择生产日期 / 生产日期不能晚于今天 / 已填写保质期，请同时选择生产日期 |
| 保质期 | 与生产日期**同生共死**；**1–9999 的整数** | 请填写保质期 / 已选生产日期，请同时填写保质期 / 保质期需为整数 / 保质期不能超过 9999 |
| 开封日期 | 与开封后期限**同生共死**；≤ 今天 | 开封日期不能晚于今天 / 已填写开封后期限，请同时选择开封日期 |
| 开封后期限 | 与开封日期**同生共死**；**1–9999 的整数** | 请同时填写开封日期与开封后期限 / 已选开封日期，请同时填写开封后期限 / 开封后期限需为整数 |
| 录入组合 | 「生产日期 + 保质期」与「开封日期 + 开封后期限」**至少填一组** | 请至少填写「生产日期 + 保质期」或「开封日期 + 开封后期限」其中一组 |"""),
    ("""> v1.0 生产日期与保质期**必填**，所以「只填了开封项」这一分支不存在（见 §6.1.4、§3.2）。""",
     """> v1.0 录入为「生产日期 + 保质期」与「开封日期 + 开封后期限」两组二选一（见 §6.1.4）。"""),
])

# ================= 自检 =================
chk, bad3 = patch("tools/selfcheck.js", [
    ("""check("保存校验：缺分类 / 缺名称 / 缺生产日期 / 缺保质期 全部被拦截", () => {
  const before = g.DB.items.length;
  g.UI.form = { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before, "校验未通过却写入了数据");
  assert(g.UI.form.errors.cat, "缺少分类错误");
  g.UI.form.cat = "c_food"; g.UI.form.name = "测试";
  g.doSave();
  assert(g.UI.form.errors.prod, "缺少生产日期错误");
  g.UI.form.prod = g.toISO(g.today());
  g.doSave();
  assert(g.UI.form.errors.shelf, "缺少保质期错误");
});""",
     """check("保存校验：缺分类 / 缺名称 / 两组都没填，全部被拦截", () => {
  const before = g.DB.items.length;
  g.UI.form = { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before, "校验未通过却写入了数据");
  assert(g.UI.form.errors.cat, "缺少分类错误");
  assert(g.UI.form.errors.name, "缺少名称错误");
  g.UI.form.cat = "c_food"; g.UI.form.name = "测试";
  g.doSave();
  assert(g.UI.form.errors.form, "缺少「至少填一组」提示");
  assert(g.DB.items.length === before, "两组都没填却被保存");
});"""),
])

NEW = """
check("录入路径二选一：只填「开封日期 + 开封后期限」也能保存并以开封期限为准", () => {
  g.DB.items = [];
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_cos", name:"只填开封的精华", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:g.toISO(g.addDays(g.today(), -10)), openVal:"12", openUnit:"m",
                note:"", expanded:true, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before + 1, "只填开封组应能保存");
  const it = g.decorate(g.DB.items[0]);
  assert(it.openBased === true, "应以开封后期限为准");
  assert(it.days > 300 && it.days < 400, "剩余天数应约 11 个月，实际 " + it.days);
});
check("录入路径二选一：半组数据被拦截（只填生产日期不填保质期）", () => {
  g.DB.items = [];
  const before = g.DB.items.length;
  g.UI.form = { cat:"c_food", name:"半组件", prod:g.toISO(g.today()), shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.DB.items.length === before, "半组数据不应被保存");
  assert(g.UI.form.errors.shelf, "应提示同时填写保质期");
});
check("开封组错误挂在自己的行上，不复用保质期的错误键", () => {
  g.DB.items = [];
  g.UI.form = { cat:"c_cos", name:"开封半组", prod:"", shelfVal:"", shelfUnit:"m",
                openDate:g.toISO(g.today()), openVal:"", openUnit:"m",
                note:"", expanded:true, errors:{} };
  g.doSave();
  assert(g.UI.form.errors.open, "缺少开封组错误提示");
  assert(!g.UI.form.errors.shelf, "开封错误不应挂到保质期行上");
});
"""

ANCHOR = 'console.log("\\n" + "=".repeat(46));'
chk2 = chk
if chk2.count(ANCHOR) != 1:
    bad3.append("自检锚点未命中")
else:
    chk2 = chk2.replace(ANCHOR, NEW.strip() + "\n\n" + ANCHOR, 1)

allbad = bad1 + bad2 + bad3
if allbad:
    print("❌ 有替换未命中，未写入：")
    for b in allbad:
        print("   - " + b)
    sys.exit(1)

io.open("prototype/index.html", "w", encoding="utf-8").write(proto)
io.open("docs/PRD.md", "w", encoding="utf-8").write(prd)
io.open("tools/selfcheck.js", "w", encoding="utf-8").write(chk2)
print("✅ 第五批已应用：原型 %d + PRD %d + 自检 %d + 新增断言 3 条"
      % (7, 5, 1))
