/**
 * 变异检查器（mutation check）—— 断言本身是否**可证伪**
 *
 * 背景：第七轮技术/测试评审用「把原型改坏，看自检会不会变红」的方式，
 * 抓出了 5 条**活的假绿**（断言全绿但实现是坏的）和 1 条**活的假红**（实现是对的但断言判红）。
 * 光靠人工写反例，下一轮还会重犯 —— 所以把变异固化成脚本：
 *
 *   **每个变异都必须让自检变红**。任何「变异后仍然全绿」的变异 = 一条还活着的假绿。
 *
 * 用法：node tools/mutation-check.js
 * 只读主目录：所有变异都在临时副本上做，不碰项目文件。
 */
const fs = require("fs");
const os = require("os");
const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.join(__dirname, "..");

/* ============ 变异清单 ============
 * 每条：id / 描述 / 目标文件 / 旧串 / 新串
 * 旧串必须**精确匹配**当前源码（否则视为「变异没打上」，算失败而不是静默跳过）。
 */
const MUTATIONS = [
  {
    id: "M1",
    desc: "统计卡渲染数字 +1（数字与列表不一致，DoD 1）",
    file: "prototype/index.html",
    from: 'const nE = statCount(UI.catFilter,"expired")',
    to:   'const nE = statCount(UI.catFilter,"expired")+1'
  },
  {
    id: "M2",
    desc: "开关扩展热区四个 -8px 偏移删光（DoD 39）",
    file: "prototype/index.html",
    from: '.switch::after{content:"";position:absolute;left:-8px;right:-8px;top:-8px;bottom:-8px}',
    to:   '.switch::after{content:"";position:absolute}'
  },
  {
    id: "M3",
    desc: "统计卡 0 值改回 opacity:.45（对比度掉到 1.9:1）",
    file: "prototype/index.html",
    from: '.stat .n.zero{opacity:1;color:var(--text-sub)}',
    to:   '.stat .n.zero{opacity:.45}'
  },
  {
    id: "M4",
    desc: "日历类名改回 .cal-cell（与 HTML 的 cd-cell 脱钩 → 整块样式成死代码）",
    file: "prototype/index.html",
    from: ".cd-cell{\n  width:100%;min-height:44px;",
    to:   ".cal-cell{\n  width:100%;min-height:44px;",
  },
  {
    id: "M5",
    desc: "档位判读改回子串匹配 indexOf（T15 会误命中 1 档）",
    file: "prototype/index.html",
    from: 'return String(bits).split("|").includes(ch);',
    to:   'return String(bits).indexOf(ch) >= 0;'
  },
  {
    id: "M6",
    desc: "详情大数字 +10（三处过期文案数量不一致，DoD 25）",
    file: "prototype/index.html",
    from: 'if (d < 0) return { num:String(Math.abs(d)), unit:"天前" };',
    to:   'if (d < 0) return { num:String(Math.abs(d)+10), unit:"天前" };'
  },
  {
    id: "M7",
    desc: "上报通道改回已停止维护的 wx.reportAnalytics（DoD 46）",
    file: "prototype/index.html",
    from: "wx.reportEvent(name, payload)",
    to:   "wx.reportAnalytics(name, payload)"
  },
  {
    id: "M8",
    desc: "布尔上报改回真 boolean（后台属性类型只有字符/整数，DoD 46）",
    file: "prototype/index.html",
    from: "enabled: String(!!DB.notify)",
    to:   "enabled: DB.notify"
  },
  {
    id: "M9",
    desc: "连续录入建议改回「全局最近一次」（跨分类给错建议，DoD 49）",
    file: "prototype/index.html",
    from: "const ls = lastShelfOf(f.cat);",
    to:   "const ls = lastShelfOf(DB.lastCategory);"   // 不再按当前分类取
  },
  {
    id: "M10",
    desc: "半组判定放宽：非整数也当完整组（§7.1 单一判据）",
    file: "prototype/index.html",
    from: "return Number.isFinite(n) && Number.isInteger(n) && n > 0;   // §7.1：正整数",
    to:   "return Number.isFinite(n) && n > 0;"
  },
  {
    id: "M11",
    desc: "首页角标不再等于提醒中心条目数（DoD 17 恒等式）",
    file: "prototype/index.html",
    from: '${un>99?"99+":un}',
    to:   '${un>99?"99+":un+1}'   // 角标 +1 → 与提醒中心条目数不再恒等
  },
  {
    id: "M12",
    desc: "折叠态隐私摘要改回「只上报」（用户不展开就看不到「会上报」，DoD 51）",
    file: "prototype/index.html",
    from: "我们会上报功能使用次数、你的台账件数",
    to:   "我们只上报功能使用次数、你的台账件数"
  },
  {
    id: "M13",
    desc: "统计卡 .stat 去掉 min-height:44px（内容撑高但无显式声明，热区判据失守，DoD 39）",
    file: "prototype/index.html",
    from: "flex:1;min-height:44px;border-radius:18px;padding:16px 10px;",
    to:   "flex:1;border-radius:18px;padding:16px 10px;"
  },
  {
    id: "M14",
    desc: "handledCount 恒为 0（空态第二分叉消失，用户清完台账就说「你什么都没有」，DoD 55）",
    file: "prototype/index.html",
    from: "const handledCount = DB.items.filter(it => it.handledAt).length;",
    to:   "const handledCount = 0;"
  },
  {
    id: "M15",
    desc: "toggle-analytics 改回「先置位再上报」（关闭动作被自己的开关掐掉，DoD 57）",
    file: "prototype/index.html",
    from: "    DB.analytics = true;\n    track(\"analytics_toggle\", { enabled: String(next) });\n    DB.analytics = next;",
    to:   "    DB.analytics = next;\n    track(\"analytics_toggle\", { enabled: String(next) });"
  },
  {
    id: "M16",
    desc: "首屏空态文案改回「30 秒」（用户可见第一句话变成没兑现的承诺，DoD 54）",
    file: "prototype/index.html",
    from: "点下方 + 添加第一件<br>记下家里东西的到期日",
    to:   "点下方 + 添加第一件<br>包装在手边时 30 秒录完"
  },
  {
    id: "M17",
    desc: "PRD §1.5 分母去掉「关闭埋点的设备不计入分母」（正确隐私选择被算成流失，DoD 53）",
    file: "docs/PRD.md",
    from: "**分母 = 首次成功录入的设备数（观察窗内关闭过埋点的设备不计入分母）**；**分子 =",
    to:   "**分母 = 首次成功录入的设备数**；**分子 ="
  },
  {
    id: "M18",
    desc: "PRD §14.3 隐私回调只写 agree、不写 disagree（用户点不同意时弹窗永远挂着，DoD 52）",
    file: "docs/PRD.md",
    from: "或 `resolve({ event: 'disagree' })`",
    to:   "或 `resolve({ event: 'ignore' })`" 
  },
  {
    id: "M19",
    desc: "PRD §11 基础库门槛改回 2.20（隐私能力自 2.32.3 起才有，DoD 52）",
    file: "docs/PRD.md",
    from: "基础库 **≥ 2.32.3**",
    to:   "基础库 **≥ 2.20**"
  },
  {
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
  },
  {
    id: "M24",
    desc: "PRD §14.3 的 agree 写法去掉 buttonId（用户点了同意导出依然失败，DoD 52）",
    file: "docs/PRD.md",
    from: "resolve({ buttonId: 'agree-btn', event: 'agree' })` 或",
    to:   "resolve({ event: 'agree' })` 或"
  },
  {
    id: "M25",
    desc: "虚线 chip 描边改回 #9FC8B2（1.85:1，控件边界看不见，DoD 59）",
    file: "prototype/index.html",
    from: ".chip.dashed{border:1.5px dashed #7E9A8C;",
    to:   ".chip.dashed{border:1.5px dashed #9FC8B2;"
  },
  {
    id: "M26",
    desc: "删掉主表单 :focus 焦点环（焦点不可见，DoD 59）",
    file: "prototype/index.html",
    from: ".row .val input:focus{outline:2px solid var(--primary);outline-offset:2px;border-radius:6px}",
    to:   ".row .val input:focus{outline:none}"
  },
  {
    id: "M28",
    desc: "设置页可点行去掉 min-height（内联 cursor:pointer 的元素热区不达标，DoD 39）",
    file: "prototype/index.html",
    from: "font-size:14.5px;min-height:44px}",
    to:   "font-size:14.5px}"
  },
  {
    id: "M29",
    desc: "空态第三态文案改回「还没有物品」（删光台账与全新台账无法区分，DoD 55）",
    file: "prototype/index.html",
    from: '<p class="t1">台账空了</p>',
    to:   '<p class="t1">还没有物品</p>'
  },
  {
    id: "M30",
    desc: "损坏重置时不把 everAdded 归零（把用户没做过的删除说成他做过，DoD 55）",
    file: "prototype/index.html",
    from: "  // 损坏重置 / 首次启动：都不是「用户删光了」→ 第三种空态不适用\n  EVER_ADDED = 0;",
    to:   "  // 损坏重置 / 首次启动：都不是「用户删光了」→ 第三种空态不适用"
  },
  {
    id: "M31",
    desc: "PRD §5.7 出网口径漏掉「台账件数」（实现者会漏掉 item_count，DoD 51）",
    file: "docs/PRD.md",
    from: "  > **你的台账当前件数**与**一个本地随机设备内标识**（**三类，缺一不可**）；",
    to:   "  > **一个本地随机设备内标识**（**两类**）；"
  },
  {
    id: "M32",
    desc: "PRD §11 出网口径漏掉「台账件数」（DoD 51）",
    file: "docs/PRD.md",
    from: "只上报**不含内容的交互计数、你的台账当前件数、一个本地随机设备内标识**（**三类**）用于改进产品",
    to:   "只上报**不含内容的交互计数**（**一类**）用于改进产品"
  },
  {
    id: "M33",
    desc: "PRD §14.1 出网口径漏掉「台账件数」（DoD 51）",
    file: "docs/PRD.md",
    from: "仅埋点计数出网：交互计数 + 台账件数 + 设备内标识，§12",
    to:   "仅埋点计数出网：交互计数 + 设备内标识，§12"
  },
  {
    id: "M34",
    desc: "PRD §1.5 失败线 15% → 5%（判据只查字符串就发现不了，DoD 50）",
    file: "docs/PRD.md",
    from: "**失败线：D+7 活跃率 < 15% 且当期样本 ≥ 100 台设备**",
    to:   "**失败线：D+7 活跃率 < 5% 且当期样本 ≥ 100 台设备**"
  },
  {
    id: "M35",
    desc: "原型「怎么关」删掉例外说明（用户最敏感的那句承诺变成假的，DoD 51）",
    file: "prototype/index.html",
    from: "<b>唯一的例外</b>：你这次「关闭」这个动作本身会被记录一次",
    to:   "（没有例外）"
  },
  {
    id: "M27",
    desc: "PRD §14.4 迁移清单改回已废弃的 .cal-cell（照抄会写错选择器，DoD 59）",
    file: "docs/PRD.md",
    from: "`.modal input:focus` / `.cd-cell:hover`",
    to:   "`.modal input:focus` / `.cal-cell:hover`"
  }
];

/* ============ 跑起来 ============ */
function copyTree(src, dst){
  fs.mkdirSync(dst, { recursive: true });
  for (const e of fs.readdirSync(src, { withFileTypes: true })){
    const s = path.join(src, e.name), d = path.join(dst, e.name);
    if (e.isDirectory()){
      if (e.name === "node_modules" || e.name === ".git") continue;
      copyTree(s, d);
    } else {
      fs.copyFileSync(s, d);
    }
  }
}
function runSelfcheck(dir){
  try{
    execFileSync(process.execPath, [path.join(dir, "tools", "selfcheck.js")],
                 { cwd: dir, stdio: "pipe", timeout: 60000 });
    return { ok: true, out: "" };
  }catch(e){
    return { ok: false, out: (e.stdout || "") + (e.stderr || "") };
  }
}

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "expiry-mutation-"));
console.log("变异检查器   " + new Date().toISOString().slice(0, 19).replace("T", " "));
console.log("工作副本     " + tmp + "\n");

// 0. 基线：未变异时必须全绿（否则下面的「变异后变红」没有意义）
copyTree(ROOT, path.join(tmp, "base"));
const base = runSelfcheck(path.join(tmp, "base"));
console.log(base.ok
  ? "✓ 基线自检全绿（未变异）"
  : "✗ 基线自检就是红的 —— 变异检查无意义，先修基线\n" + base.out.split("\n").slice(-8).join("\n"));
if (!base.ok) process.exit(1);

console.log("");
let caught = 0, missed = [];
for (const m of MUTATIONS){
  const dir = path.join(tmp, m.id);
  copyTree(ROOT, dir);
  const f = path.join(dir, m.file);
  const src = fs.readFileSync(f, "utf8");
  if (src.indexOf(m.from) < 0){
    console.log("✗ " + m.id + " 变异没打上（源码已变，锚点失配）：" + m.desc);
    missed.push(m.id + "（锚点失配）");
    continue;
  }
  // ⚠️ **锚点必须唯一** —— 同一串在文件里出现两次时，String.replace 只改第一处，
  //   变异会「打在被验章节之外的地方」，于是失败原因被误报成「断言没抓到」。
  //   实测 M18/M20 就是这样打歪的（PRD 里 DoD 文案与被验章节各有一份同串）。
  const hits = src.split(m.from).length - 1;
  if (hits > 1 && !m.all){
    console.log("✗ " + m.id + " 锚点不唯一（出现 " + hits + " 次，变异可能打在了错误位置）：" + m.desc);
    missed.push(m.id + "（锚点不唯一）");
    continue;
  }
  fs.writeFileSync(f, m.all ? src.split(m.from).join(m.to) : src.replace(m.from, m.to));
  const r = runSelfcheck(dir);
  if (!r.ok){
    caught++;
    const line = (r.out.split("\n").filter(l => l.trim().startsWith("✗"))[0] || "").trim();
    console.log("✓ " + m.id + " 变异被抓到：" + m.desc);
    if (line) console.log("    " + line.replace(/^✗\s*/, "").slice(0, 110));
  } else {
    console.log("✗ " + m.id + " 变异**没被抓到**（= 一条还活着的假绿）：" + m.desc);
    missed.push(m.id);
  }
}

console.log("\n" + "=".repeat(56));
console.log("变异 " + MUTATIONS.length + " 条 | 抓到 " + caught + " 条 | 漏网 " + missed.length + " 条");
if (missed.length){
  console.log("漏网的变异（= 断言写漏了，必须补断言）：" + missed.join(", "));
  process.exit(1);
}
console.log("✅ 全部变异都被自检抓到 —— 断言是可证伪的");
