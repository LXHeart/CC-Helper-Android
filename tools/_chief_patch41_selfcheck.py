# -*- coding: utf-8 -*-
"""第十批 C-3：自检补 DoD 52-57 的断言（新增 6 条 DoD 必须同批有断言，否则对账红）。"""
import io, os, sys

TARGET = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools", "selfcheck.js")

ANCHOR = r"""console.log("\n【DoD → 断言 对账（防止「规则写了、验收没跟上」）】");"""

NEW_BLOCK = r"""console.log("\n【第十批：隐私链路 · 北极星第三类设备 · 首屏文案 · 空态分叉 · 工具选型 · 开关例外】");

check("隐私链路四环节写全 + 因果不写反 + 基础库门槛【DoD 52】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec143 = prd.slice(prd.indexOf("### 14.3"), prd.indexOf("### 14.4"));
  assert(sec143.length > 0, "未找到 §14.3 区间");
  // ① 在 App.onLaunch 里一次性注册
  assert(sec143.indexOf("App.onLaunch") >= 0, "§14.3 必须写明在 App.onLaunch 里注册");
  assert(sec143.indexOf("一次性") >= 0, "§14.3 必须写明一次性注册");
  // ② 回调第一个参数是 resolve 函数，必须主动调用
  assert(/resolve\(\{\s*event:\s*'agree'\s*\}\)/.test(sec143), "§14.3 必须写明 resolve({ event: 'agree' })");
  assert(/resolve\(\{\s*event:\s*'disagree'\s*\}\)/.test(sec143), "§14.3 必须写明 resolve({ event: 'disagree' })");
  // ③ 同意按钮
  assert(sec143.indexOf("open-type=\"agreePrivacyAuthorization\"") >= 0, "§14.3 必须写明 open-type=\"agreePrivacyAuthorization\"");
  assert(sec143.indexOf("bindagreeprivacyauthorization") >= 0, "§14.3 必须写明 bindagreeprivacyauthorization");
  // ④ 基础库 >= 2.32.3 + 后台指引先过审 + 声明剪切板
  assert(sec143.indexOf("2.32.3") >= 0, "§14.3 必须写明基础库 ≥ 2.32.3");
  assert(sec143.indexOf("审核通过") >= 0, "§14.3 必须写明后台指引先过审");
  assert(sec143.indexOf("剪切板") >= 0, "§14.3 必须写明指引要声明「剪切板」");
  // ⚠️ 因果不得写反：旧句「否则隐私校验生效后…直接不可用」必须消失
  assert(sec143.indexOf("否则隐私校验生效后") < 0, "§14.3 仍保留因果倒置的旧句（__usePrivacyCheck__ 不是开关）");
  assert(sec143.indexOf("不是开关") >= 0, "§14.3 必须写明 __usePrivacyCheck__ 不是开关");
  assert(sec143.indexOf("errno 112") >= 0, "§14.3 必须写明导出不可用的真正原因（errno 112）");
  // §11 兼容行必须同步门槛
  const sec11 = prd.slice(prd.indexOf("## 11."), prd.indexOf("## 12."));
  assert(/基础库\s*\*?\*?≥\s*2\.32\.3/.test(sec11), "§11 兼容行必须写明基础库 ≥ 2.32.3");
});

check("北极星分母排除「关闭埋点的设备」【DoD 53】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec15 = prd.slice(prd.indexOf("### 1.5"), prd.indexOf("### 1.6"));
  const sec13 = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const CANON = "关闭埋点的设备不计入分母";
  assert(sec15.indexOf(CANON) >= 0, "§1.5 分母必须写明「" + CANON + "」");
  assert(sec13.indexOf(CANON) >= 0, "§13 必须写明「" + CANON + "」");
  // 两处分母定义必须**逐字一致**（否则一处改了另一处没人发现）
  const d15 = (sec15.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  const d13 = (sec13.match(/分母\s*=\s*([^；|\n]+)/) || [])[1];
  assert(d15 !== undefined && d13 !== undefined, "两处都应写明分母");
  assert(d15.replace(/\s/g,"") === d13.replace(/\s/g,""), "§1.5 与 §13 的分母定义必须逐字一致：" + d15 + " vs " + d13);
  assert(d15.indexOf(CANON) >= 0, "分母定义本身必须含「" + CANON + "」");
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
  assert(/analytics_toggle[^\n]*不受/.test(sec12), "§12 必须写明 analytics_toggle 不受开关限制");
});

check("首屏文案不承诺「30 秒」【DoD 54】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec516 = prd.slice(prd.indexOf("### 5.1"), prd.indexOf("### 5.2"));
  assert(sec516.indexOf("首屏文案不要承诺") >= 0, "§5.1 必须写明首屏文案不得承诺 30 秒");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  assert(src.indexOf("记下家里东西的到期日") >= 0, "原型首屏应写「记下家里东西的到期日」");
  // ⚠️ 验**渲染层**，不验源码：删掉首屏文案、只留注释，源码 grep 照样绿
  g.DB.items = [];
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(viewport.innerHTML.indexOf("还没有物品") >= 0, "空态应显示「还没有物品」");
  assert(viewport.innerHTML.indexOf("30 秒") < 0, "空态首屏不得出现「30 秒」");
  assert(viewport.innerHTML.indexOf("记下家里东西的到期日") >= 0, "空态首屏应出现「记下家里东西的到期日」");
});

check("空态分叉为两种：处理过物品后必须换文案【DoD 55】", () => {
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
});

check("验收工具选型与 npm 三步前置【DoD 56】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec145 = prd.slice(prd.indexOf("### 14.5"), prd.indexOf("## 15."));
  assert(sec145.length > 0, "未找到 §14.5 区间");
  assert(sec145.indexOf("jest") >= 0, "§14.5 必须写明 L1 用 jest");
  assert(sec145.indexOf("uvu") >= 0, "§14.5 必须写明 L1 用 uvu");
  assert(sec145.indexOf("miniprogram-simulate") >= 0, "§14.5 必须提到 miniprogram-simulate");
  assert(sec145.indexOf("组件级") >= 0, "§14.5 必须写明 miniprogram-simulate 是组件级库");
  assert(sec145.indexOf("packNpmManually") >= 0, "§14.5 必须写明 packNpmManually");
  assert(sec145.indexOf("packNpmRelationList") >= 0, "§14.5 必须写明 packNpmRelationList");
  assert(sec145.indexOf("miniprogram_npm") >= 0, "§14.5 必须写明构建 npm 产出 miniprogram_npm");
  assert(sec145.indexOf("node_modules") >= 0, "§14.5 必须写明不得直接 require node_modules");
});

check("analytics_toggle 不受开关限制：关闭动作本身必须照发【DoD 57】", () => {
  // ① 关闭方向：开着 -> 关，这条必须发得出去
  g.DB.analytics = true;
  let n0 = g.EVENT_LOG.length;
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  let evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "analytics_toggle");
  assert(evs.length === 1, "关闭埋点时必须上报且仅上报 1 条 analytics_toggle，实际 " + evs.length);
  assert(evs[0].enabled === "false", "enabled 必须是字符型 'false'，实际 " + JSON.stringify(evs[0].enabled));
  assert(g.DB.analytics === false, "开关应处于关闭态");
  // ② 开启方向：关着 -> 开（此时 track() 首行会 return，必须靠「先上报后置位」绕开）
  n0 = g.EVENT_LOG.length;
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "analytics_toggle");
  assert(evs.length === 1, "从关闭态打开时也必须上报 analytics_toggle，实际 " + evs.length);
  assert(evs[0].enabled === "true", "enabled 必须是字符型 'true'，实际 " + JSON.stringify(evs[0].enabled));
  // ③ 关闭后其它事件一律不发
  g.DB.analytics = false;
  n0 = g.EVENT_LOG.length;
  g.track("probe_after_off", {});
  assert(g.EVENT_LOG.length === n0, "关闭后其它事件不得再上报");
  g.DB.analytics = true;
});

""" + ANCHOR


def main():
    with io.open(TARGET, encoding="utf-8") as f:
        src = f.read()

    c = src.count(ANCHOR)
    if c != 1:
        sys.stderr.write("ANCHOR MISS(%d)\n" % c)
        sys.exit(1)

    src = src.replace(ANCHOR, NEW_BLOCK, 1)

    with io.open(TARGET, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK: inserted DoD 52-57 assertions -> %s" % TARGET)


if __name__ == "__main__":
    main()
