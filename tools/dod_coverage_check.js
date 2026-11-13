#!/usr/bin/env node
/**
 * DoD 覆盖对账器（只读，不修改任何文件）
 * ---------------------------------------------------------------
 * 背景：CC Helper 项目连续四轮评审反复出现同一个根因 ——
 *   ①「规则条目进了落地脚本，验收条目（DoD）没进」；
 *   ②「断言标题承诺的东西，断言体里根本没验」（假绿）。
 *   人工事后核对必然漏，本工具把这两件事变成机器可检的。
 *
 * 用法：
 *   node tools/dod_coverage_check.js           # 完整报告
 *   node tools/dod_coverage_check.js --quiet   # 只输出问题
 *   node tools/dod_coverage_check.js --strict  # 把 ℹ️ 级也计入退出码
 *
 * 退出码：0 = 无阻塞问题；1 = 有阻塞问题（可挂在落地脚本末尾）
 *
 * 本工具只读 PRD.md / tools/selfcheck.js / prototype/index.html，不写任何文件。
 */
const fs = require("fs");
const path = require("path");

const ROOT = path.join(__dirname, "..");
const PRD = path.join(ROOT, "docs", "requirements", "expiry", "prd.md");   // 2026-11-02 迁移
const SC = path.join(ROOT, "tools", "selfcheck.js");
const PROTO = path.join(ROOT, "prototype", "index.html");
const QUIET = process.argv.includes("--quiet");
const STRICT = process.argv.includes("--strict");

const prd = fs.readFileSync(PRD, "utf8");
const sc = fs.readFileSync(SC, "utf8");
const proto = fs.readFileSync(PROTO, "utf8");

/* ============ 1. 解析 §13 DoD ============ */
const dodItems = [];
{
  const sec = prd.split(/^## 13\./m)[1] ? prd.split(/^## 13\./m)[1].split(/^## 14\./m)[0] : "";
  sec.split("\n").forEach((line) => {
    const m = line.match(/^(\d+)\.\s+(.+)$/);
    if (m) dodItems.push({ no: Number(m[1]), text: m[2].trim() });
  });
}

/* ============ 2. 解析 selfcheck 断言 ============ */
/** 把字符串字面量 / 正则字面量替换成等长空格（保留换行与下标对齐）。
 *  为什么必须屏蔽：断言体里有 `/\.stat \.n\.zero\{([^}]*)\}/` 这类正则，
 *  字符类里的 `}` 会被朴素的花括号计数当成「函数体结束」→ 断言体被提前截断
 *  → 后面的 assert() 看不见 → 误报「恒真断言」。实测这条误报造成了大半的假阻塞。 */
function maskLiterals(src){
  const out = src.split("");
  let i = 0, prev = "";
  const REGEX_PREV = "(,=:[!&|?{};+-*%~^<>";
  const isRegexStart = (p) => p === "" || REGEX_PREV.indexOf(p) >= 0;
  while (i < src.length){
    const c = src[i];
    if (c === '"' || c === "'" || c === "`"){
      const q = c; let j = i + 1;
      while (j < src.length){
        if (src[j] === "\\"){ j += 2; continue; }
        if (src[j] === q) break;
        j++;
      }
      for (let k = i; k <= Math.min(j, src.length - 1); k++) if (out[k] !== "\n") out[k] = " ";
      i = j + 1; prev = "x"; continue;
    }
    // ⚠️ 必须屏蔽**注释** —— 否则注释里写着「掏空成 assert(true) 仍计数 1」这句说明，
    //   会被 R1 当成真的恒真断言 → **假红**（实测：DoD 逐条对账被误判为恒真，而它有 4 条真断言）。
    //   顺带修掉「注释里的花括号把断言体提前截断」这个老问题。
    //   ⚠️ 顺序必须是：字符串 → 注释 → 正则。否则 "http://x" 里的 // 会被当注释、
    //   /\/\/.*$/ 里的 // 会被当行注释。
    if (c === "/" && src[i+1] === "/"){
      let j = i;
      while (j < src.length && src[j] !== "\n"){ out[j] = " "; j++; }
      i = j; prev = "x"; continue;
    }
    if (c === "/" && src[i+1] === "*"){
      let j = i + 2;
      while (j < src.length && !(src[j] === "*" && src[j+1] === "/")){
        if (src[j] !== "\n") out[j] = " ";
        j++;
      }
      if (j < src.length){
        if (out[j] !== "\n") out[j] = " ";
        if (out[j+1] !== "\n") out[j+1] = " ";
        j += 2;
      }
      i = j; prev = "x"; continue;
    }
    if (c === "/" && isRegexStart(prev)){
      let j = i + 1, inClass = false, ok = false;
      while (j < src.length){
        const d = src[j];
        if (d === "\\"){ j += 2; continue; }
        if (d === "\n") break;
        if (d === "[") inClass = true;
        else if (d === "]") inClass = false;
        else if (d === "/" && !inClass){ ok = true; break; }
        j++;
      }
      if (ok){
        for (let k = i; k <= j; k++) if (out[k] !== "\n") out[k] = " ";
        i = j + 1; prev = "x"; continue;
      }
    }
    if (!/\s/.test(c)) prev = c;
    i++;
  }
  return out.join("");
}
const maskedSc = maskLiterals(sc);
const assertions = [];
{
  // 名字参数可能是拼接表达式（check("页面 " + p + " 渲染…")），按参数边界切分而非按字面量
  const re = /check\(([\s\S]{0,300}?),\s*(?:\(\s*\)\s*=>\s*\{|function\s*\(\)\s*\{)/g;
  let m;
  while ((m = re.exec(sc))) {
    const start = m.index + m[0].length;
    // ⚠️ 花括号计数必须走**屏蔽后**的文本，否则正则/字符串里的花括号会截断断言体
    let depth = 1, i = start;
    while (i < maskedSc.length && depth > 0) {
      const c = maskedSc[i];
      if (c === "{") depth++;
      else if (c === "}") depth--;
      i++;
    }
    const expr = m[1];
    const lit = expr.match(/"((?:[^"\\]|\\.)*)"/);
    assertions.push({ name: lit ? lit[1] : expr.trim(), expr, body: sc.slice(start, i),
                      maskedBody: maskedSc.slice(start, i) });   // 屏蔽字面量后的断言体
  }
}

/* 运行时真实断言数：静态解析只能数到「断言块」，循环里的 check() 会被重复执行。
   以真实执行输出为准，避免用静态计数低报覆盖面。 */
let runtime = { pass: 0, fail: 0, total: 0, exit: null };
try {
  const { execFileSync } = require("child_process");
  const out = execFileSync(process.execPath, [path.join(__dirname, "selfcheck.js")], {
    encoding: "utf8", cwd: path.join(__dirname, "..")
  });
  runtime.exit = 0;
  runtime.pass = (out.match(/^ {2}✓ /gm) || []).length;
  runtime.fail = (out.match(/^ {2}✗ /gm) || []).length;
  runtime.total = runtime.pass + runtime.fail;
} catch (e) {
  // 自检失败时退出码非 0，但仍要统计已打印的 ✓/✗ 行
  const out = (e && e.stdout) || "";
  runtime.exit = (e && e.status !== undefined) ? e.status : -1;
  runtime.pass = (out.match(/^ {2}✓ /gm) || []).length;
  runtime.fail = (out.match(/^ {2}✗ /gm) || []).length;
  runtime.total = runtime.pass + runtime.fail;
}

/* ============ 3. 原型导出的 API 符号表（判定「标题提到的 API 是否真被调用」） ============ */
const API = new Set();
{
  // 用括号配对提取对象体：对象里含 `get DB(){...}`，正则会被内层 } 提前截断
  const anchor = proto.indexOf("__APP__ = {");
  if (anchor >= 0) {
    const open = proto.indexOf("{", anchor);
    let depth = 0, end = -1;
    for (let j = open; j < proto.length; j++) {
      if (proto[j] === "{") depth++;
      else if (proto[j] === "}") { depth--; if (depth === 0) { end = j; break; } }
    }
    if (end > open) {
      proto.slice(open + 1, end)
        .replace(/([A-Za-z_][A-Za-z0-9_]*)\s*[,;]/g, (_, w) => { API.add(w); return _; });
    }
  }
}

/* ============ 4. 客观假绿检测 ============ */

/** R1 恒真：断言体必须至少调用一次 assert() */
const R1 = (a) => {
  if (!/\bassert\s*\(/.test(a.body)) return "断言体没有任何 assert() 调用 → 恒真断言";
  // ⚠️ 恒真**形态**也要拦：assert(true) / assert((true)) / assert( ( true ) ) 全是恒真，
  //   只查「有没有 assert(」把它们全放了过去（测试官 🔴-2）。
  //   判的是**屏蔽字面量后**的断言体 —— 否则 message 里的 "assert(true)" 字样会造成假红。
  const body = a.maskedBody || a.body;
  if (/assert\s*\(\s*\(?\s*(?:true|1)\s*\)?\b/.test(body)) return "断言体是恒真形态 assert(true) / assert((true))";
  return null;
};

/** R2 承诺字面量：标题里「不出现X / 提示X / 逐字为X / 文案X」承诺过的字符串，体内必须出现 */
const PROMISE = /(不出现|不包含|包含|提示|逐字|文案|显示|标为|等于)[^「『【]{0,12}[「『【]([^」』】]{2,30})[」』】]/g;
const R2 = (a) => {
  const miss = [];
  let m;
  const re = new RegExp(PROMISE.source, "g");
  while ((m = re.exec(a.name))) {
    const lit = m[2];
    if (/^DoD\s*\d+$/i.test(lit)) continue;           // 【DoD N】是条款交叉引用，不是界面字面量
    if (/[+\s]{2,}/.test(lit)) continue;              // 描述性短语（"分类 + 状态"）不是字面量
    if (/[NX×*任意占位]/.test(lit)) continue;         // 「N天前」是占位符模式，不是字面量（改由 R7 覆盖）
    const frag = lit.replace(/[NX]/g, " ").split(/\s+/).filter((f) => f.length >= 2);
    if (!frag.length) continue;
    // 该字面量必须真的是原型里出现过的界面文案，否则不要求
    const real = frag.some((f) => proto.includes(f));
    if (!real) continue;
    if (!frag.every((f) => a.body.includes(f))) miss.push(lit);
  }
  return miss.length ? "标题承诺的字面量未在断言体出现：" + miss.map((x) => `「${x}」`).join("、") : null;
};

/** R3 API 调用：标题提到的原型 API，体内必须真的调用
 *  ⚠️ 定级说明：未直接调用 ≠ 假绿。断言可能靠前序用例的副作用间接覆盖
 *     （实测「save 后 localStorage 有可解析数据」虽未调 save，但能捕获写盘失败与损坏数据）。
 *     故 R3 只作「提示」不计阻塞，需人工确认间接覆盖是否成立。 */
const R3 = (a) => {
  const miss = [...API].filter((w) => a.name.includes(w) && !a.body.includes(w));
  return miss.length ? "标题提到的 API 未在断言体直接调用（需人工确认是否有间接覆盖）：" + miss.join("、") : null;
};

/** R4 首启：标题含「首次/首启/冷启动/重进」时，断言体必须走一遍初始化 */
const R4 = (a) => {
  if (!/首次|首启|启动|冷启动|重进|重新进入/.test(a.name)) return null;
  // ⚠️ 也要认 `reload(` —— 本项目的 reload() 内部就是 load() + render()，
  //    只认字面量 load() 会把「真的走了冷启动」的断言误判成没走。
  return /(^|[^A-Za-z])load\s*\(|(^|[^A-Za-z])reload\s*\(/.test(a.body) ? null
    : "标题说「首次/重进」，但断言体没有调用 load() / reload() → 测的不是首启路径";
};

/** R5 导出：标题说「导出产物如何」时，体内必须真的调导出逻辑 */
const R5 = (a) => {
  if (!/导出/.test(a.name)) return null;
  if (!/同构|可解析|包含全部字段|紧凑|体积|字段/.test(a.name)) return null;
  return /export|Blob|createObjectURL/.test(a.body)
    ? null
    : "标题说「导出产物」，但断言体没有调用导出逻辑 → 实际验的是存储结构，不是导出结果";
};

/** R6 界面数字：标题涉及角标/提醒中心的数量，体内必须取到来源 */
const R6 = (a) => {
  if (!/角标|提醒中心/.test(a.name)) return null;
  if (!/数|条|条目|恒等|归零|一致|减/.test(a.name)) return null;
  return /unreadAlerts|renderAlerts|alertrow/.test(a.body)
    ? null
    : "标题涉及界面数量，但断言体没有取到界面数字来源";
};

/** R7 界面位置：标题承诺「列表卡 / 详情页 / 首页」上呈现什么，体内必须真的渲染那一处
 *  注意：自检用 renderPage("home") 这个辅助函数统一渲染，正文里不会出现 renderHome 字样 */
const R7 = (a) => {
  const need = [];
  // 列表内容若已在数据层断言（items/length），列表渲染要求视为覆盖
  const dataLevel = /items|\.length/.test(a.body);
  // 「不跳首页」是行为约束，不是「首页呈现」，先剔除
  const nm = a.name.replace(/不跳(回)?首页|留在/g, "");
  if (/列表卡/.test(nm)) need.push("列表卡");
  if (/详情页|详情页副标题|详情页大数字/.test(nm)) need.push("详情页");
  if (/首页/.test(nm)) need.push("首页");
  if (/列表中|列表里/.test(nm) && !dataLevel) need.push("首页列表");
  if (!need.length) return null;
  const rendered = /renderPage\s*\(|render(Home|Detail)\s*\(/.test(a.body);
  return rendered ? null : "标题承诺界面上的呈现，但断言体没有渲染对应页面：" + need.join("、");
};

/** R8 提示文案：标题承诺的提示语必须是原型里真实的 toast 文案，且断言体必须观测 toast 元素
 *  依据：DoD 17 / DoD 18 要求逐字文案；若断言从不读取 toast，提示文案等于零覆盖。
 *  判定方式：原型中确实以 toast(...) 形式出现的字面量才算提示语，页面文案不算。 */
const isToastLiteral = (lit) => {
  const esc = lit.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp("toast\\([^)]{0,400}\"" + esc + "\"").test(proto)
      || new RegExp("toast\\([^)]{0,400}'" + esc + "'").test(proto);
};
const R8 = (a) => {
  const lits = [];
  let m;
  const re = /[「『]([^」』]{2,30})[」』]/g;
  while ((m = re.exec(a.name))) lits.push(m[1]);
  const toastLits = lits.filter(isToastLiteral);
  const bareToast = /toast|弹提示|提示条|弹窗/.test(a.name);
  if (!toastLits.length && !bareToast) return null;
  if (/toast/i.test(a.body)) return null;
  // 分级：承诺了「逐字文案」→ 阻塞（文案无法从上游条件推出）；
  //       仅承诺「不弹/弹提示」这一二元行为 → 提示（上游条件可间接覆盖，但正向路径未验）
  if (toastLits.length) {
    // ⚠️ 字面量可能**同时**出现在 toast 与页面文案里（如「已关闭到期提醒」既是 toast 也是提醒中心空态）。
    //    此时断言体逐字断言了页面文案即算覆盖该措辞，不该判阻塞 —— 降为提示级。
    if (toastLits.every(lit => a.body.includes(lit))){
      return "[提示级] 标题承诺的文案已逐字断言，但未走 toast 通道（同一措辞在页面与 toast 中并存）";
    }
    return "标题承诺了提示文案逐字内容（" + toastLits.join("、") + "），但断言体从未观测 toast 元素";
  }
  return "[提示级] 标题承诺了 toast 行为，但断言体从未观测 toast 元素（上游条件可间接覆盖，正向路径未验证）";
};

const CHECKS = [
  ["R1 恒真", R1],
  ["R2 承诺字面量", R2],
  ["R3 API 调用", R3, "info"],
  ["R4 首启路径", R4],
  ["R5 导出产物", R5],
  ["R6 界面数字", R6],
  ["R7 界面位置", R7],
  ["R8 提示文案", R8],
];

/* ============ 5. DoD ↔ 断言 映射表（人工维护；缺失即报） ============
   2026-10-22 02:20 更新至第三批 §13（24 条 → 34 条）。
   值为「能真正验收该 DoD 的断言名片段」；空数组 = 无自动断言（人工/真机验收）。
   ⚠️ 此表只登记「有效覆盖」，假绿断言（断言名在但断言体不验承诺）一律不登记，
      由 B2「零有效覆盖」复核自动检出。 */
const MAP = {
  1:  ["统计卡随分类筛选联动", "三张统计卡的**渲染数字**"],
  2:  ["首页渲染含关键元素", "完整保存成功"],
  3:  ["开封后期限优先", "开封期限晚于保质期时", "只填开封组"],
  4:  ["生产日期不能晚于今天", "开封日期不能晚于今天", "未来日期被禁用", "pick-date 拒绝未来日期"],
  5:  ["保存校验", "半组数据被拦截", "开封组错误挂在自己的行", "录入组半组拦截"],
  6:  ["录入方式切换", "切换录入方式后保存"],
  7:  ["保质期上限校验", "到期日越界被拦截"],
  8:  ["有物品的分类不可删除", "分类删除守卫", "重复分类名被拒绝", "分类重命名"],
  9:  ["阈值改动后，统计与状态立即重算", "阈值动作", "阈值联动：阈值改 30"],
  10: ["删除物品 → 走产品删除流程"],
  11: ["save 后 localStorage 中存在可解析的完整数据", "冷启动（load）首次打开为空态"],
  12: ["提醒档位判定", "扫描：同一物品同一档位只触发一次", "位集合判读", "阈值档带值", "跨档打开不漏提醒", "一次扫描只发一条提醒"],
  13: ["提醒总开关关闭 → 不弹提示"],
  14: ["「已知晓」是物品级"],   // 仅覆盖「到期前不再冒泡」；「仍留在统计卡」无断言
  15: ["提醒中心：每条有「先别提醒」按钮"],
  16: ["到期终局提示"],
  17: ["铃铛角标是全局口径", "三层口径可判定", "「先别提醒」是物品级临时抑制"],
  18: ["空状态：无物品时显示引导文案", "提醒中心空态按原因分叉"],
  19: ["写盘失败"],
  20: ["本地数据损坏", "数据损坏两分支都兜住"],
  21: ["导出结构与存储同构", "导出产物：顶层键集合恰好等于约定集合"],
  22: ["§7.1 组判据唯一且正确", "导出产物可被原样读回"],
  23: ["清空数据后 items 归零、默认分类保留", "清空数据：confirm-clear"],
  24: ["「日期无效」的物品不计入任何统计卡"],
  25: ["过期文案两处语义一致", "过期文案三处一致"],
  26: ["首次打开为 0 件空态", "0 件物品时首页为空态", "载入示例数据是追加而非覆盖", "示例数据追加时计数正确", "示例数据双向门", "冷启动（load）首次打开为空态"],
  27: ["v1 → v2 迁移", "冷启动后老「已知晓」件不计入角标"],
  28: ["埋点：事件进入日志", "埋点：此前从未上报的"],
  29: ["添加页不渲染 TabBar"],
  30: ["除埋点外不产生任何网络请求"],
  31: ["备注字段收口", "save 后 localStorage 中存在可解析的完整数据"],
  32: ["除埋点外不产生任何网络请求"],
  33: [],   // iOS 推送降级（人工/平台）
  34: [],   // 真机布局：人工验收
  35: ["上报字段白名单"],
  36: ["「使用数据」开关：关闭后不再上报"],
  37: ["到期终局提示"],
  38: ["统计卡 0 值数字对比度", "标记类信息用虚线描边"],
  39: ["可点区域 ≥ 44×44"],
  40: ["详情页环形进度"],
  41: ["连续录入模式：保存后停留添加页"],
  42: ["埋点口径剔除示例数据"],
  43: ["「使用数据」开关可随备份往返"],
  44: ["提醒总开关关闭：角标归零"],
  45: ["迁移：半组四种组合"],
  46: ["上报通道与形态"],
  47: [],   // 加载态 ≠ 空态（原型无加载态，人工/真机）
  48: ["日历格子样式真实生效"],
  49: ["连续录入的保质期建议按分类取"],
  50: ["北极星 = D+7 活跃率"],
  51: ["对外承诺句与实现一致", "折叠态隐私摘要的字数上限"],
  52: ["隐私链路四环节写全", "v1.0 是否注册 onNeedPrivacyAuthorization"],
  53: ["北极星分母排除"],
  54: ["对外文案不承诺秒数"],
  55: ["空态分叉为三种", "损坏重置不冒充"],
  56: ["验收工具选型与 npm 三步前置"],
  57: ["analytics_toggle 不受开关限制"],
  58: ["损坏重置：根对象键集合与 §7.5 一致"],
  59: ["描边色 ≥3:1 + 焦点可见"],
  60: ["写盘失败不得谎报成功", "影子键恢复的 threshold"],
  61: ["本地数据可恢复性必须如实告知"],
  62: ["埋点必须携带真实 device_id"],
  63: ["清空必须删除损坏副本"],
  64: ["device_id 必须稳定"],
  65: ["连续载入两次示例数据后 id 仍全库唯一"],
  66: ["今日总览：模块收进默认关闭抽屉，五行可达且不平铺总览内容"],
  67: ["「设为默认工具」已全量移除"],
  68: ["冷启动固定落今日总览"],
  69: ["返回分两层"],
  70: ["defaultTool 字段已移除"],
  71: ["主色与状态色是已决值"],
  72: ["同名物品各录一条"],
  73: ["录音前必须先展示示例"],
  74: ["语音只填空字段"],
  75: ["语音解析必须支持中文数字"],
  76: ["语音失败不阻塞手填"],
  77: ["密钥不得进仓库"],
  78: ["识别文本与录音不得外传"],
  79: ["临期阈值：默认 7 天、可选闭集"],
  80: ["导出只能是 JSON"],
  81: ["存储不得分片"],
  82: ["物品表不得有数量 / 库存字段"],
  83: ["语音组合期限整组留空"],
  84: ["组合期限的留空原因必须如实说明"],
  85: ["首页必须说明「按开封后期限计算」的件数"],
  86: ["首页列表排序：状态分组"],
  87: ["迁移清单覆盖度：§14.4 每一行都能在原型里找到出处",
       "迁移清单里关于小程序端的事实陈述必须与官方文档口径一致"],
  88: ["L1 纯逻辑层必须能在 Node 里裸 require",
       "L1 模块正文不得出现 DOM / 平台 API / 定时器",
       "§14.5.1 的 L1 成员清单必须与 core.js 的导出集合逐名一致",
       "L1 与页面层的职责边界不得越界"],
  89: ["官方口径台账与 §14.4 必须双向一致"],
  90: ["本地 ASR 代理必须守住密钥边界"],
  91: ["交接文档 `docs/requirements/handoff.md` 的实测基线与代码一致"],
  92: ["直填到期日（L1）：单字段成组参与取 min",
       "直填到期日的表单路径",
       "直填胜出时详情页标注",
       "直填目标的日历可选未来日期"],
  93: ["「添加到我的小程序」引导条"],
  94: ["无「设为默认」引导文案"],
  95: ["用户可见文案不得出现「台账」"],
  96: ["L3 真机清单的条数在正文 / 表格 / 交接文档三处一致"],
  // ⚠️ **r27 新增 5 条**（零云函数 / 密钥自配 / 图片识别 / 名称抽取 / 端点模型写死）
  97: ["零云函数：PRD 必须把"],
  98: ["识别密钥由**用户在设置页自配**"],
  99: ["图片识别（OCR）：原型必须有入口与结果浮层"],
  100: ["名称抽取必须能在「名称与关键字之间"],
  101: ["识别的端点与模型必须**写死**"],
  // ⚠️ **r30**：DoD 102 = 白名单下沉共享层 + 两端运行时强制。
  //   ⚠️ **本表只登记 selfcheck 侧能查到的断言名**（本工具只扫 `tools/selfcheck.js`）——
  //     与 DoD 35 的既有惯例一致（那条跨端，登记的也是 selfcheck 侧那条）。
  //   ① selfcheck 的「原型 track() 必须**运行时丢弃**白名单外的字段」（原型侧运行时强制）
  //   ② selfcheck 的「PRD §12 与**共享层 core.js 的 TRACK_ALLOWED** 必须**双向**一致」（单一事实源 ↔ 规格）
  //   ③ selfcheck 的「原型 track() **未在 §12 登记的事件不得发出**」（未登记事件不发）
  //   → 「两端**物理同源**」（track.js 不得私藏副本）由**第四闸**的
  //     「埋点白名单必须来自共享层 core.js」守（`tools/minicheck.js`，本工具不扫那个文件）。
  102: ["原型 track() 必须**运行时丢弃**白名单外的字段",
        "PRD §12 与**共享层 core.js 的 TRACK_ALLOWED** 必须**双向**一致",
        "原型 track() **未在 §12 登记的事件不得发出**"],
  // ⚠️ **只登记 selfcheck 侧的那条**（本工具只扫 `tools/selfcheck.js`）：
  //   第四闸里还有一条同名的 DoD 103 守卫（做**全量**核对，含第四闸自己的断言数）
  //   → 它在 `tools/minicheck.js` 里，本工具扫不到 → 不登记（否则会报「MAP 里的断言名找不到」）。
  103: ["文档里的**实测规模数字**必须与实测一致"],
  // ⚠️ **DoD 104 拆成了三条断言**（分类映射 / 闭集单一事实源 / 规格↔代码逐名一致）→
  //   MAP 是「任一命中即可」，所以三条都列上（漏列一条 → 那条断言不受覆盖复核保护）。
  104: ["classifyAiError 必须把底层错误码映射成",
        "识别错误分类闭集必须是**单一事实源**",
        "错误分类表必须与 `AI_ERROR_KINDS` **逐名一致**"],
  // ⚠️ **DoD 105**（r34）：§8.2 组件规格三方对账 —— 期望值从 PRD 抽，比原型 CSS 与小程序 WXSS。
  //   第四闸那三条（`.tag` 类别 / 详情页按钮 / 提醒中心类名）在本工具扫不到 → 只登记自检这条。
  105: ["§8.2 组件规格必须三方对账"],
  // ⚠️ **DoD 106**（r36）：语音抽取 = 大模型语义抽取 + 规则保底（三条底线 + 五类结果 + 不碰分类）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记 selfcheck 侧那条（第四闸那条本工具扫不到）
  106: ["语音抽取的规格必须自洽"],
  // ⚠️ **DoD 107**（r39）：百宝箱 = 第三个工具 + 一张 12 项目录
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  107: ["百宝箱【DoD 107】"],
  // ⚠️ **DoD 108**（r41）：二期第一批 = 房贷 / 复利定投（纯公式、几何月率、末期结清、边界常量共用）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  108: ["二期第一批【DoD 108】"],
  // ⚠️ **DoD 109**（r42）：二期第二批 = 证件照族（换底色 / 相纸排版）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  109: ["二期第二批【DoD 109】"],
  // ⚠️ **DoD 110**（r43）：二期第三批 = 拼豆图纸（色号真实 / 说清品牌 / 不编尺寸 / 判据走 L1 / 如实上报）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  110: ["二期第三批【DoD 110】"],
  // ⚠️ **DoD 111**（r45）：二期第四批 = 开发者工具族（JSON / Base64 / URL / 时间戳 / Cron / 颜色）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  111: ["二期第四批【DoD 111】"],
  // ⚠️ **DoD 112**（r46）：二期第五批 = 二维码生成（只生成 / 可扫 / 不截断 / 判据走 L1）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  112: ["二期第五批【DoD 112】"],
  // ⚠️ **DoD 113**（r47）：二期第六批 = 亲戚关系计算器（生成式 / 零中文 / 通称优先 / 不猜）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  113: ["二期第六批【DoD 113】"],
  // ⚠️ **DoD 114**（r48）：二期第七批 = 农历 / 干支生肖 / 节气 / 星座（查表不自己算天文 / 零中文 / 口径写明 / 三方交叉）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  114: ["二期第七批【DoD 114】"],
  // ⚠️ **DoD 115**（r49）：二期第八批 = 选择困难助手「做实」（必换得掉 / 种子可填回 / 口径写明 / 上限如实）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  115: ["二期第八批【DoD 115】"],
  // ⚠️ **DoD 116**（r50）：二期第九批 = 开发者工具族扩容（参照物是一手标准文本 / 与独立裁判对拍 / 口径写明 / 边界如实）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  116: ["二期第九批【DoD 116】"],
  // ⚠️ **DoD 117**（r50 补加）：页面层子模式分发必须落到真实存在的方法 / 界面不许提前宣称
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  117: ["二期第九批补加【DoD 117】"],
  // ⚠️ **DoD 118**（r51）：二期第十批 = 文本工具族（全角半角 / 去重排序 / 字数统计）
  //   （映射表逐条钉死 / 排序按码位序 / 多口径字数 / 与独立裁判对拍 / 边界如实）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  118: ["二期第十批【DoD 118】"],
  // ⚠️ **DoD 119**（r57）：瘦了么阶段二（体重记录 · 手动闭环）
  //   （六个页面齐备 / 存储层 14 键 + v2→v3 / 一切走 L1 / 语音恒置灰 / 埋点不报体重 / BMI 不给标签）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  119: ["瘦了么阶段二【DoD 119】"],
  // ⚠️ **DoD 120**（r59）：瘦了么阶段三（体重记录 · 语音记一次 S3）
  //   （语音页齐备 / 示例前置 + 未配密钥不启动 / 换算与相对日期在客户端 / 核对浮层 /
  //    越界与未来日期丢弃 / 兜底 ≠ 识别失败 + 恰好上报 1 次 / 两个入口）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那条（第四闸那条本工具扫不到）
  120: ["瘦了么阶段三【DoD 120】"],
  // ⚠️ **DoD 121**（r62）：记账（ledger · 手动/语音/识图 + 统计三件套）
  //   （注册表里 live + 有落点 / H5 原型里不可点不标开发中 / 账目随备份往返不丢）
  //   → **本工具只扫 `tools/selfcheck.js`** → 只登记自检侧那几条（第四闸那条本工具扫不到）
  121: ["记账与待办转正：注册表里两个工具都是 live", "今日总览模块抽屉里记账 / 待办可点",
        "账目随现有导出备份一起带走"],
  // ⚠️ **DoD 122**（r62）：待办（todo · 三段分组 + 重复任务 + 应用内提醒）
  //   （注册表里 live + 有落点 / H5 原型里不可点不标开发中；L1 与存储层在**第四闸**）
  122: ["记账与待办转正：注册表里两个工具都是 live", "今日总览模块抽屉里记账 / 待办可点"],
};

/* ============ 6. PRD 强规范句：所在章节未被 §13 任何一条引用 ============ */
const NORM = /(必须|不得|禁止|应当|统一为|逐字|一律|唯一|强制)/;
const orphanNorms = [];
{
  const lines = prd.split("\n");
  let sec = "";
  const seen = new Set();
  for (const line of lines) {
    const sm = line.match(/^#{2,4}\s+(\d+(?:\.\d+)*)\s*(.*)$/);
    if (sm) { sec = sm[1]; continue; }
    if (!sec || sec.split(".")[0] === "13") continue;
    if (!NORM.test(line)) continue;
    let content = line;
    if (/^\|/.test(line)) {
      const cells = line.split("|").map((c) => c.trim()).filter(Boolean);
      if (cells.length < 2) continue;
      if (/^(字段|场景|档位|事件|旧字段|新字段|分组|阶段|风险|项|类别|位置|层|卡片|状态|作用|类别)$/.test(cells[0])) continue;
      content = cells.slice(1).join(" / ");
    } else if (/^\s*[-*]\s+/.test(line)) {
      content = line.replace(/^\s*[-*]\s+/, "");
    } else continue;
    content = content.replace(/\*\*/g, "").replace(/`/g, "").trim();
    if (content.length < 8) continue;
    if (/^[❌✅⚠️]/.test(content)) continue;
    if (seen.has(sec)) continue;
    seen.add(sec);
    orphanNorms.push({ sec, line: content.slice(0, 56) });
  }
}
const dodText = dodItems.map((d) => d.text).join(" ");
const secTop = new Set([...dodText.matchAll(/§(\d+)/g)].map((m) => m[1]));
const trulyOrphan = orphanNorms.filter((n) => !secTop.has(n.sec.split(".")[0]));

/* ============ 7. 输出 ============ */
const problems = [];
const info = [];
const say = (s) => { if (!QUIET) console.log(s); };

console.log("=".repeat(72));
console.log("DoD 覆盖对账器   " + new Date().toISOString().slice(0, 19).replace("T", " "));
console.log(`DoD ${dodItems.length} 条 | 断言块 ${assertions.length} 条 | 运行时断言 ${runtime.total} 条（✓${runtime.pass} / ✗${runtime.fail}，自检退出码 ${runtime.exit}） | 原型导出 API ${API.size} 个`);
console.log("=".repeat(72));

say("\n【A. 断言自身的假绿检测】");
const aProblems = [];
const aNotes = [];
for (const a of assertions) {
  for (const [label, fn, defLevel] of CHECKS) {
    let msg = fn(a);
    if (!msg) continue;
    let level = defLevel;
    // 规则自行标注定级（[提示级] 前缀）优先于 CHECKS 表里的默认定级
    if (msg.startsWith("[提示级]")) { msg = msg.replace("[提示级] ", ""); level = "info"; }
    if (level === "info") aNotes.push({ label, name: a.name, msg });
    else aProblems.push({ label, name: a.name, msg });
  }
}
if (aProblems.length) aProblems.forEach((p) => console.log(`  ⚠️  [${p.label}] ${p.name}\n        → ${p.msg}`));
else console.log("  ✅ 全部断言通过客观检查");
aNotes.forEach((p) => console.log(`  ℹ️  [${p.label}] ${p.name}\n        → ${p.msg}`));
problems.push(...aProblems.map((p) => `[${p.label}] ${p.name} → ${p.msg}`));

say("\n【B. DoD → 断言 对账】");
const bProblems = [];
for (const d of dodItems) {
  const keys = MAP[d.no];
  if (keys === undefined) { bProblems.push(`DoD ${d.no}：映射表未登记`); continue; }
  if (!keys.length) { info.push(`DoD ${d.no}：登记为「无自动断言（人工/真机验收）」`); continue; }
  const miss = keys.filter((k) => !assertions.some((a) => a.name.includes(k)));
  if (miss.length) bProblems.push(`DoD ${d.no}：映射的断言不存在 → ${miss.join(" / ")}`);
}
// ⚠️ **重复 key 检测**（实测 bug）：JS 对象字面量里写了两遍同一个 key 时，
//   **后写的会静默覆盖先写的** → 映射表少登记一条，工具却报「全部通过」。
//   实测：patch92 误写 `52:` 两遍 → 有效 MAP[52] 指向一个**不存在的断言名** → 实际报了阻塞，
//   但「先写的那条」登记的断言**永远查不到**，而工具自己看不出来。
//   → 只能从**源码文本**里数 key 出现次数（对象字面量已折叠，信息不可恢复）。
{
  const selfSrc = fs.readFileSync(__filename, "utf8");
  const mapBlock = (selfSrc.match(/const MAP = \{[\s\S]*?\n\};/) || [""])[0];
  const keyCounts = {};
  (mapBlock.match(/^\s*(\d+)\s*:/gm) || []).forEach((m2) => {
    const n = Number(m2.match(/\d+/)[0]);
    keyCounts[n] = (keyCounts[n] || 0) + 1;
  });
  const dupKeys = Object.keys(keyCounts).filter((k) => keyCounts[k] > 1);
  if (dupKeys.length){
    bProblems.push("映射表存在**重复 key**：" + dupKeys.join(", ") +
      "（JS 对象字面量里后写的会静默覆盖先写的 → 先写的那条登记的断言**永远查不到**）");
  }
}
// ⚠️ **双向集合比对** —— 只做「DoD → 断言」单向核对时，
//   **整条删除一个 DoD 也不会被发现**：对账器把条数从 59 顺滑变成 58 并报「无阻塞」。
//   映射表的 key 集合必须与 PRD §13 解析出的编号集合**完全相等**（任一方向不等即阻塞）。
//   ⚠️ 上界**不得硬编码**（硬编码正是「PRD 一增长就静默漏掉」的旧坑）。
{
  const mapNos = Object.keys(MAP).map(Number).sort((a, b) => a - b);
  const prdNos = dodItems.map((d) => d.no).sort((a, b) => a - b);
  const onlyMap = mapNos.filter((n) => prdNos.indexOf(n) < 0);
  const onlyPrd = prdNos.filter((n) => mapNos.indexOf(n) < 0);
  if (onlyMap.length) bProblems.push(`映射表登记了 PRD §13 里**不存在**的 DoD：${onlyMap.join(", ")}（PRD §13 共 ${prdNos.length} 条）`);
  if (onlyPrd.length) bProblems.push(`PRD §13 的这些 DoD 在映射表里**缺失**：${onlyPrd.join(", ")}`);
}
console.log(bProblems.length ? bProblems.map((s) => "  ⚠️  " + s).join("\n") : "  ✅ 每条 DoD 都映射到存在的断言");
info.forEach((s) => console.log("  ℹ️  " + s));
problems.push(...bProblems.map((s) => "[DoD→断言] " + s));

// 交叉检查：映射到「存在」≠ 断言有效。若某条 DoD 的全部映射断言都被 A 区判为假绿，
// 则该 DoD 实际处于「零有效自动覆盖」状态——这正是 B 区表面全绿掩盖的问题。
say("\n【B2. DoD 有效覆盖复核（映射存在 ≠ 断言有效）】");
const fakeNames = new Set(aProblems.map((p) => p.name));
const zeroCover = [];
for (const d of dodItems) {
  const keys = MAP[d.no] || [];
  if (!keys.length) continue;
  const hit = assertions.filter((a) => keys.some((k) => a.name.includes(k)));
  if (!hit.length) continue;
  const allFake = hit.every((a) => fakeNames.has(a.name));
  if (allFake) {
    zeroCover.push({ no: d.no, names: hit.map((a) => a.name) });
  }
}
if (zeroCover.length) {
  zeroCover.forEach((z) => {
    const msg = `DoD ${z.no} 的全部映射断言均被检出假绿 → 该 DoD 实际零有效自动覆盖`;
    console.log(`  ⚠️  ${msg}`);
    console.log(`        ↳ ${z.names.join(" / ")}`);
    problems.push("[DoD 零有效覆盖] " + msg);
  });
} else {
  console.log("  ✅ 没有「有断言名但断言无效」的 DoD");
}

say("\n【C. PRD 强规范句：所在章节未被 §13 任何一条引用】");
if (trulyOrphan.length) {
  trulyOrphan.forEach((n) => console.log(`  ⚠️  §${n.sec}  ${n.line}…`));
  problems.push(...trulyOrphan.map((n) => `[强规范无 DoD 引用] §${n.sec} ${n.line}`));
} else console.log("  ✅ 含强规范词的章节都能在 §13 里找到引用");

say("\n【D. 结论】");
const total = problems.length + (STRICT ? info.length : 0);
const hitAssertions = new Set(aProblems.map((p) => p.name));
console.log(total
  ? `  ❌ ${problems.length} 处阻塞（涉及 ${hitAssertions.size} 条断言 + ${trulyOrphan.length} 条 PRD 强规范）` +
    (STRICT ? ` + ${info.length} 处提示` : "")
  : "  ✅ 无阻塞问题");
if (problems.length) {
  console.log("\n明细：");
  problems.forEach((p, i) => console.log(`  ${i + 1}. ${p}`));
}
console.log("");
process.exit(total ? 1 : 0);
