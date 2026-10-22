# -*- coding: utf-8 -*-
"""第十五批：修「第三种空态」引入后的一致性问题（原型 + PRD + 自检同批落地）。

背景：第十三批把空态从 2 种扩到 3 种（`everAdded > 0` → 「台账空了」），
自检随即 5 条红。逐条归因后发现**三类不同性质的问题**，必须分别修，不能一律改断言：

1. **真·测试污染（假红）**：`EVER_ADDED` 是原型的**模块级变量**，跨用例常驻。
   早前用例调过 `doSave()` → `EVER_ADDED` 变正 → 后续用例把 `DB.items` 清空后
   渲染出的是「台账空了」而不是「还没有物品」。
   → 修法：给 `__APP__` 开一条**测试缝**（`everAdded` getter/setter）+ 自检加 `resetEmptyLedger()`。
   **不是**把断言改松（那样就再也测不出「第三态误触发」了）。

2. **真·产品 bug（不是假红）**：`load()` 原先在**两条路径**都从影子键恢复 `everAdded`。
   但「数据损坏被重置」（§6.5 / DoD 20）**不是「用户删光了」** ——
   此时对用户说「你删掉了 N 件物品」是**把用户没做过的事说成他做过**。
   → 修法：`everAdded` **只在主键有效时恢复**；损坏重置 / 首次启动一律归零。

3. **真·规则改了断言没同批改**（DoD 55 写「分叉为两种」、§5.1 表格只有 2 行）。
   → 修法：先改 §5.1 表格为 3 行 + DoD 55 措辞，再改断言（顺序不能反）。

另修：冷启动用例只清了主键、没清**偏好影子键** → 全新安装却带着「曾录入件数」，
     首启就显示「台账空了 / 你删掉了 N 件物品」。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PROTO = os.path.join(ROOT, "prototype", "index.html")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

# ---------------------------------------------------------------- 原型
PROTO_REPS = [
    # ① load()：everAdded 只在「主键有效」路径恢复
    (
        r"""  // 读偏好影子键（PRD §7.5）：恢复用户的隐私选择 + 曾录入件数（两条路径都要读）
  let prefs = {};
  try{ prefs = JSON.parse(localStorage.getItem(LS_KEY + "_prefs") || "{}") || {}; }catch(e){}
  EVER_ADDED = Number(prefs.everAdded) || 0;""",
        r"""  // 读偏好影子键（PRD §7.5）：恢复用户的隐私选择（**两条路径都要读**）
  let prefs = {};
  try{ prefs = JSON.parse(localStorage.getItem(LS_KEY + "_prefs") || "{}") || {}; }catch(e){}""",
    ),
    (
        r"""  if (!corrupted && parsed && Array.isArray(parsed.items)){
    const db = Object.assign({}, DEFAULTS, parsed, {""",
        r"""  if (!corrupted && parsed && Array.isArray(parsed.items)){
    // 「曾录入件数」**只在主键有效时恢复**：数据损坏被重置（§6.5 / DoD 20）≠「用户删光了」——
    //   此时对用户说「你删掉了 N 件物品」，是**把用户没做过的事说成他做过**。
    EVER_ADDED = Number(prefs.everAdded) || 0;
    const db = Object.assign({}, DEFAULTS, parsed, {""",
    ),
    (
        r"""  const fresh = {
    schemaVersion: DEFAULTS.schemaVersion,""",
        r"""  // 损坏重置 / 首次启动：都不是「用户删光了」→ 第三种空态不适用
  EVER_ADDED = 0;
  const fresh = {
    schemaVersion: DEFAULTS.schemaVersion,""",
    ),
    # ② __APP__ 开测试缝：让自检能确定性地驱动三种空态
    (
        r"""    /** 测试缝：模拟冷启动（重新 load + 重渲染），用于断言「冷启动后界面长什么样」 */
    reload(){ DB = load(); render(); return DB; },""",
        r"""    /** 测试缝：模拟冷启动（重新 load + 重渲染），用于断言「冷启动后界面长什么样」 */
    reload(){ DB = load(); render(); return DB; },
    /**
     * 测试缝：读写「曾成功录入件数」。
     * ⚠️ 它是**模块级变量**、跨用例常驻 —— 早前用例调过 doSave() 就会变正，
     *   后续「清空台账」的用例会渲染出「台账空了」而不是「还没有物品」→ 假红。
     *   自检必须显式复位（resetEmptyLedger），否则测的是**残留**不是**规则**。
     */
    get everAdded(){ return EVER_ADDED; },
    set everAdded(v){ EVER_ADDED = Number(v) || 0; },""",
    ),
]

# ---------------------------------------------------------------- PRD
PRD_REPS = [
    # P1 §5.1 空态表：2 行 → 3 行
    (
        r"""- **空态必须分叉为两种**（原型按 `handledCount > 0` 分叉）：

  | 条件 | 主文案 | 说明文案 |
  | --- | --- | --- |
  | 台账为空且**从未处理过任何物品**（`handledCount === 0`） | 「还没有物品」 | 「点下方 + 添加第一件」/「记下家里东西的到期日，之后自动帮你倒计时」 |
  | 台账为空但**处理掉过 N 件**（`handledCount > 0`） | 「你已经处理掉 N 件物品了」 | 「要不要记点新的？」/「记下家里东西的到期日，之后自动帮你倒计时」 |

  > ⚠️ **只有一种空态是缺陷**：用户清理完过期物品后台账自然变空，
  > 若仍显示「你什么都没有」，用户会以为自己把数据删错了 —— **恰恰在他刚刚做对了事情的时候**。""",
        r"""- **空态必须分叉为三种**（原型按 `handledCount > 0` → `everAdded > 0` → 兜底 的顺序分叉）：

  | 条件 | 主文案 | 说明文案 |
  | --- | --- | --- |
  | 台账为空但**处理掉过 N 件**（`handledCount > 0`） | 「你已经处理掉 N 件物品了」 | 「要不要记点新的？」/「记下家里东西的到期日，之后自动帮你倒计时」 |
  | 台账为空、**曾录入过但被删光**（`handledCount === 0` 且 `everAdded > 0`） | 「台账空了」 | 「你删掉了 N 件物品」/「要不要记点新的？」 |
  | 台账为空且**从未有过物品**（`handledCount === 0` 且 `everAdded === 0`） | 「还没有物品」 | 「点下方 + 添加第一件」/「记下家里东西的到期日，之后自动帮你倒计时」 |

  > ⚠️ **只有一种空态是缺陷**：用户清理完过期物品后台账自然变空，
  > 若仍显示「你什么都没有」，用户会以为自己把数据删错了 —— **恰恰在他刚刚做对了事情的时候**。
  > ⚠️ **第 ② 种是最常见的一种**：v1.0 无「标记已用完」，用户清理台账的主路径就是**手动删除**
  > （§1.5「删除 ≠ 处理」）。若一律显示「你什么都没有」，用户会在**刚刚做对了事情**的时候怀疑自己删错了数据。
  > - `everAdded` = **曾成功录入的件数（只增不减）**，由 §7.5 偏好影子键的 `everAdded` 承载；
  > - ⚠️ **只在主键有效时恢复**：数据损坏被重置（§6.5 / DoD 20）**不是「用户删光了」**，
  >   此时 `everAdded` 归零 —— 否则会对用户说「你删掉了 N 件物品」，**那是用户没做过的事**。""",
    ),
    # P2 DoD 55：补「只在主键有效时恢复」
    (
        r"""    > ⚠️ **第 ② 种是最常见的一种**：v1.0 无「标记已用完」，用户清理台账的主路径就是**手动删除**
    > （§1.5「删除 ≠ 处理」）。若一律显示「你什么都没有」，用户会在**刚刚做对了事情**的时候怀疑自己删错了数据。""",
        r"""    > ⚠️ **第 ② 种是最常见的一种**：v1.0 无「标记已用完」，用户清理台账的主路径就是**手动删除**
    > （§1.5「删除 ≠ 处理」）。若一律显示「你什么都没有」，用户会在**刚刚做对了事情**的时候怀疑自己删错了数据。
    > ⚠️ **`everAdded` 只在主键有效时恢复**：数据损坏被重置（§6.5 / DoD 20）**不是「用户删光了」** → 归零。""",
    ),
]

# ---------------------------------------------------------------- 自检
SELF_REPS = [
    # ① 加复位助手
    (
        r"""/* ---------- 断言 ---------- */
console.log("【日期与算法】");
const g = ctx.__APP__;""",
        r"""/* ---------- 断言 ---------- */
console.log("【日期与算法】");
const g = ctx.__APP__;

/**
 * 空态复位：清空台账 + 把「曾录入件数」归零。
 * ⚠️ 第三种空态（台账空了）由 `everAdded` 驱动，而它在原型里是**模块级变量、跨用例常驻**：
 *    早前用例调过 doSave() 就会变正 → 后续「清空台账」的用例渲染出「台账空了」而非「还没有物品」→ 假红。
 *    **这里复位的是状态，不是把断言改松** —— 「第三态不该在从未录入时误触发」仍然被真实断言。
 */
function resetEmptyLedger(){ g.DB.items = []; g.everAdded = 0; }""",
    ),
    # ② DoD 23
    (
        r"""  g.DB.items = []; g.DB.categories = g.DB.categories.filter(c => c.def);
  g.save(g.DB);
  assert(g.DB.items.length === 0);""",
        r"""  resetEmptyLedger(); g.DB.categories = g.DB.categories.filter(c => c.def);
  g.save(g.DB);
  assert(g.DB.items.length === 0);""",
    ),
    # ③ DoD 26
    (
        r"""  g.DB.items = [];
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const html = viewport.innerHTML;
  assert(html.includes("还没有物品"), "空态主文案缺失");""",
        r"""  resetEmptyLedger();
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  const html = viewport.innerHTML;
  assert(html.includes("还没有物品"), "空态主文案缺失");""",
    ),
    # ④ DoD 54
    (
        r"""  g.DB.items = [];
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("还没有物品") >= 0, "空态应显示「还没有物品」");""",
        r"""  resetEmptyLedger();
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("还没有物品") >= 0, "空态应显示「还没有物品」");""",
    ),
    # ⑤ 冷启动：偏好影子键也要一起清 + 一起还原
    (
        r"""  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.removeItem("shelf-life-manager-v1");
  const db = g.load();""",
        r"""  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  const backupPrefs = sandbox.localStorage.getItem("shelf-life-manager-v1_prefs");
  sandbox.localStorage.removeItem("shelf-life-manager-v1");
  // ⚠️ 冷启动 = **全新安装**：偏好影子键必须一起清 —— 否则「曾录入件数」被恢复成非 0，
  //    全新用户首启就看到「台账空了 / 你删掉了 N 件物品」（他压根没删过任何东西）
  sandbox.localStorage.removeItem("shelf-life-manager-v1_prefs");
  g.everAdded = 0;
  const db = g.load();""",
    ),
    (
        # ⚠️ 锚点必须唯一：同样的「还原 backup + reload」在迁移用例里也出现一次
        r"""  assert(viewport.innerHTML.indexOf("藿香正气口服液") < 0, "首启不应出现任何演示物品");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  g.reload();""",
        r"""  assert(viewport.innerHTML.indexOf("藿香正气口服液") < 0, "首启不应出现任何演示物品");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
  if (backupPrefs !== null) sandbox.localStorage.setItem("shelf-life-manager-v1_prefs", backupPrefs);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1_prefs");
  g.reload();""",
    ),
    # ⑥ DoD 55：两种 → 三种（规则已改，断言必须同批改）
    (
        r"""check("空态分叉为两种：处理过物品后必须换文案【DoD 55】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec516 = prd.slice(prd.indexOf("### 5.1"), prd.indexOf("### 5.2"));
  assert(sec516.indexOf("空态必须分叉为两种") >= 0, "§5.1 必须写明空态分叉为两种");
  assert(sec516.indexOf("你已经处理掉 N 件物品了") >= 0, "§5.1 必须写明第二种空态文案");
  const sec17 = prd.slice(prd.indexOf("### 1.7"), prd.indexOf("## 2."));
  assert(sec17.indexOf("空态有两种") >= 0, "§1.7 必须写明空态有两种");
  // ① 从未处理过 -> 「还没有物品」
  g.DB.items = [];
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("还没有物品") >= 0, "从未处理过时应显示「还没有物品」");
  assert(viewport.innerHTML.indexOf("你已经处理掉") < 0, "从未处理过时不应显示「你已经处理掉」");
  // ② 处理过 1 件 -> 必须换文案（渲染层验证）
  g.DB.items = [{ id:"hd1", name:"过期牛奶", cat:"c_food", prod:"2020-01-01", shelfVal:1, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now(), handledAt:Date.now() }];
  g.renderHome();
  assert(viewport.innerHTML.indexOf("你已经处理掉 1 件物品了") >= 0, "处理过物品后必须显示「你已经处理掉 1 件物品了」");
  assert(viewport.innerHTML.indexOf("还没有物品") < 0, "处理过物品后不应再显示「还没有物品」");
  g.DB.items = [];
});""",
        r"""check("空态分叉为三种：处理过 / 曾有过但删光 / 从未有过【DoD 55】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec516 = prd.slice(prd.indexOf("### 5.1"), prd.indexOf("### 5.2"));
  assert(sec516.indexOf("空态必须分叉为三种") >= 0, "§5.1 必须写明空态分叉为三种");
  assert(sec516.indexOf("你已经处理掉 N 件物品了") >= 0, "§5.1 必须写明第一种空态文案");
  assert(sec516.indexOf("台账空了") >= 0, "§5.1 必须写明第二种空态文案");
  const sec17 = prd.slice(prd.indexOf("### 1.7"), prd.indexOf("## 2."));
  assert(sec17.indexOf("空态有三种") >= 0, "§1.7 必须写明空态有三种");
  // ③ 从未有过物品 -> 「还没有物品」
  resetEmptyLedger();
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("还没有物品") >= 0, "从未有过物品时应显示「还没有物品」");
  assert(viewport.innerHTML.indexOf("你已经处理掉") < 0, "从未有过物品时不应显示「你已经处理掉」");
  assert(viewport.innerHTML.indexOf("台账空了") < 0, "从未有过物品时不应显示「台账空了」");
  // ① 处理过 1 件 -> 必须换文案（渲染层验证）
  g.DB.items = [{ id:"hd1", name:"过期牛奶", cat:"c_food", prod:"2020-01-01", shelfVal:1, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now(), handledAt:Date.now() }];
  g.renderHome();
  assert(viewport.innerHTML.indexOf("你已经处理掉 1 件物品了") >= 0, "处理过物品后必须显示「你已经处理掉 1 件物品了」");
  assert(viewport.innerHTML.indexOf("还没有物品") < 0, "处理过物品后不应再显示「还没有物品」");
  // ② 曾录入过、但被删光 -> 「台账空了 / 你删掉了 N 件物品」
  g.DB.items = [];
  g.everAdded = 3;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("台账空了") >= 0, "曾录入过但删光时应显示「台账空了」");
  assert(viewport.innerHTML.indexOf("你删掉了 3 件物品") >= 0, "应显示「你删掉了 3 件物品」");
  assert(viewport.innerHTML.indexOf("还没有物品") < 0, "曾录入过但删光时不应显示「还没有物品」");
  assert(viewport.innerHTML.indexOf("你已经处理掉") < 0, "曾录入过但删光时不应显示「你已经处理掉」");
  resetEmptyLedger();
});

check("损坏重置不冒充「用户删光了」：everAdded 只在主键有效时恢复【DoD 55】", () => {
  const orig = sandbox.localStorage.getItem;
  // 影子键里有「曾录入 3 件」的痕迹，但主键是坏的 -> 走损坏重置路径
  sandbox.localStorage.getItem = (k) => {
    if (k === "shelf-life-manager-v1_prefs") return JSON.stringify({ analytics:true, everAdded:3 });
    if (k === "shelf-life-manager-v1") return "{ broken json";
    return orig.call(sandbox.localStorage, k);
  };
  g.load();
  sandbox.localStorage.getItem = orig;
  assert(g.everAdded === 0, "损坏重置时 everAdded 应归零，实际 " + g.everAdded);
  // 主键有效时，才从影子键恢复
  sandbox.localStorage.setItem("shelf-life-manager-v1_prefs", JSON.stringify({ analytics:true, everAdded:4 }));
  g.load();
  assert(g.everAdded === 4, "主键有效时应从影子键恢复 everAdded，实际 " + g.everAdded);
  resetEmptyLedger();
});""",
    ),
]


def apply(target, reps, label):
    """确定性幂等 apply（与 patch53 同一判据：显式区分「old 仍在」与「old ⊂ new」）。"""
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    misses = []
    done = 0
    skipped = 0
    for idx, (old, new) in enumerate(reps):
        co = src.count(old)
        cn = src.count(new)
        old_in_new = old in new
        if cn == 1 and (co == 0 or old_in_new):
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
    apply(PRD, PRD_REPS, "PRD")
    apply(SELF, SELF_REPS, "SELF")
