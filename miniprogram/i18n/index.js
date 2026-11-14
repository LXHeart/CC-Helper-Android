/**
 * i18n 文案层（PRD §8.4 文案纪律 / A5「用户可见文案全走 i18n 字典」）
 * ============================================================================
 * **为什么要有这一层**：
 *   小程序端没有「模板字符串自动转义」这回事之前，H5 原型把中文文案散落在
 *   `render*` 的模板串里 —— 想统计「用户可见文案」只能靠正则扒 HTML，**扒不全**。
 *   这里把**所有用户可见文案**收进一个字典：
 *   - 页面层（WXML）→ `ns("home")` 拿命名空间对象 → WXML 里 `{{L.title}}`；
 *   - 逻辑层（toast / 提示）→ `t("toast.saveFailed")`。
 *
 * ⚠️ **WXML 不支持在表达式里调用函数**（`{{t('x')}}` 是语法错误）→
 *   所以页面必须在 `setData` 之前把命名空间**整体注入 data**，WXML 只做属性取值。
 *
 * ⚠️ **纪律**：本文件之外**不允许出现中文字面量**（`tools/minicheck.js` 的 A5 断言会扫）→
 *   注释里的中文不算（断言剥注释后再扫）。
 *
 * ⚠️ **术语纪律（DoD 95）**：用户可见文案里**不得出现「台账」** → 统一用「物品 / 物品列表」。
 *
 * 字典结构：命名空间 → 键 → 文案。键名用英文（代码可读），值用中文（用户可读）。
 * 未来要多语言时，只需在这里加 `en` 平行结构，不动任何页面代码。
 */
"use strict";

/** r47 · 亲戚关系词表（**单独文件** → 见下方 `DICT.kit.kinship` 的合并处）。 */
var KIN_DATA = require("./kinship-data.js");

/** r48 · 农历 / 干支 / 节气 词表（**单独文件** → 见下方 `DICT.kit.lunar` 的合并处）。 */
var LUNAR_DATA = require("./lunar-data.js");

/** r55 · 瘦了么（体重记录）文案（**单独文件** → 见下方 `DICT.weight` 的合并处）。 */
var WEIGHT_DATA = require("./weight-data.js");

/** r62 · 记账（ledger）文案（**单独文件** → 见下方 `DICT.ledger` 的合并处）。 */
var LEDGER_DATA = require("./ledger-data.js");

/** r62 · 待办（todo）文案（**单独文件** → 见下方 `DICT.todo` 的合并处）。 */
var TODO_DATA = require("./todo-data.js");

/** 文案字典（中文）。**加文案只改这里** —— 页面层不写中文字面量。 */
var DICT = {
  /* ---------------- 内置名称（**内置常量不在 L1 层 → 展示名一律走这里**） ----------------
   * ⚠️ `core.TOOLS` / `core.DEFAULTS.categories` 里也有一份中文（那是 **L1 纯逻辑层**，
   *   被 A2 钉死为「零改动的副本」，不能改）→ **页面层渲染时用这里的版本**，
   *   保证「用户可见文案全走 i18n 字典」这条纪律不被 L1 层破掉。
   *   → `miniprogram/tests/` 有一条断言守着：这里的文案与 L1 里的**逐字一致**（防漂移）。 */
  builtin: {
    toolExpiry: { name: "保质期管家", desc: "记下家里东西的到期日，之后自动帮你倒计时" },
    toolLedger: { name: "记账", desc: "随手记一笔，月底知道钱都去哪了" },
    /* ⚠️ **r62 · 待办**（待办模块 PRD F-08）：进 `core.TOOLS` → 工具箱卡片走注册表 → 展示名放这里。 */
    toolTodo: { name: "待办", desc: "记下要做的事，打开就知道今天该做什么" },
    toolCountdown: { name: "倒计时", desc: "给重要的日子倒数" },
    catCos: "化妆品",
    catFood: "食品",
    catMed: "药品",
    unclassified: "未分类",
    /* ⚠️ **百宝箱的工具名不进 `core.TOOLS`**（KIT-B1：目录项 ≠ 工具注册项）→ 展示名放这里。 */
    toolKit: { name: "百宝箱", desc: "一堆用得上的小工具，搜一下就能找到" }
  },

  /* ---------------- 百宝箱 · 目录页 ---------------- */
  kit: {
    title: "百宝箱",
    hint: "搜一下，或者按分类挑",
    searchPlaceholder: "搜工具，如：压缩 / 换算 / 切图",
    catAll: "全部",
    cats: {
      image: "图片",
      collage: "拼图",
      calc: "计算",
      other: "其他",
      dev: "开发"
    },
    recommendTitle: "推荐",
    listTitle: "全部工具",
    emptyTitle: "没找到",
    emptyAction: "清空搜索",
    emptyAll: "看全部工具",
    /**
     * ⚠️ **无障碍 · 空态插画的可访问名称**（体验规范 §3.3.2 · UX-A-04）。
     *   ⚠️ 空态插画是**装饰图** → 小程序**不支持 `aria-hidden`** → **躲不掉** → 必须给个名称。
     *   ⚠️ **放在 `kit` 顶层而不是 `kit.img` / `kit.photo` / `kit.beads` 里**
     *     → 三个工具页的插画是**同一种图形位**（同一个含义）→ 单一事实源在 `kit` 顶层。
     */
    emptyImgLabel: "空状态插画",
    plannedBadge: "开发中",
    plannedToast: "{name} 正在开发中",
    /** 目录项：`kw` = 搜索关键词（也走 i18n → 逻辑层零中文）。 */
    items: {
      compress:  { name: "图片压缩",   desc: "压到你要的大小",   kw: ["压缩", "压", "体积", "大小"] },
      resize:    { name: "尺寸格式",   desc: "改宽高与输出格式", kw: ["尺寸", "宽高", "格式", "证件照", "一寸", "二寸"] },
      watermark: { name: "加水印",     desc: "给证件和材料加用途水印", kw: ["水印", "文字水印", "证件", "用途"] },
      grid:      { name: "九宫格切图", desc: "一键切朋友圈九宫格", kw: ["切图", "九宫格", "切分", "朋友圈"] },
      stitch:    { name: "长图拼接",   desc: "聊天记录拼成一张长图", kw: ["拼接", "长图", "合并", "截图", "聊天记录"] },
      unit:      { name: "单位换算",   desc: "长度面积体积温度",   kw: ["换算", "单位", "米", "厘米", "斤", "公斤"] },
      datediff:  { name: "日期间隔",   desc: "差多少天 / 工作日",  kw: ["日期", "间隔", "天数", "工作日", "倒计时", "差多少"] },
      choose:    { name: "选择困难",   desc: "纠结就让它替您选",   kw: ["选择", "纠结", "决定", "随机", "帮我选"] },
      bmi:       { name: "BMI",        desc: "体重指数与中国标准分级", kw: ["bmi", "体重", "身高", "肥胖", "超重", "胖瘦"] },
      /* —— 二期第一批（r41）：两个纯公式计算器 —— */
      mortgage:  { name: "房贷计算",   desc: "月供多少 · 总利息多少", kw: ["房贷", "月供", "贷款", "利息", "还款", "等额本息", "等额本金"] },
      invest:    { name: "复利定投",   desc: "每月投多少能到目标",   kw: ["定投", "复利", "理财", "储蓄", "目标", "每月投"] },
      /* —— 二期第二批（r42）：证件照族（**独立页面**，靠 mode 切换）—— */
      photo:     { name: "证件照换底色", desc: "纯色背景换成证件底色", kw: ["证件照", "换底色", "底色", "蓝底", "白底", "红底", "换背景"] },
      printsheet:{ name: "相纸排版",   desc: "排到相纸上打印",       kw: ["排版", "相纸", "打印", "五寸", "六寸", "a4", "裁切线", "冲印"] },
      /* —— 二期第三批（r43）：拼豆图纸（**独立页面**，Mard 221 色色号）—— */
      beads:     { name: "拼豆图纸",   desc: "照片转拼豆图纸与用料清单", kw: ["拼豆", "拼豆图纸", "图纸", "色号", "用料", "豆子", "拼图纸", "拼"] },
      /* —— 二期第四批（r45）：开发者工具族（**独立页面**，靠 mode 切换）—— */
      jsonfmt:   { name: "JSON 格式化", desc: "排版 JSON 并定位语法错误", kw: ["json", "格式化", "美化", "缩进", "美化工具", "转义", "校验"] },
      base64:    { name: "Base64",     desc: "文本与 Base64 互转", kw: ["base64", "编码", "解码", "转码", "url safe", "加密", "base64编码"] },
      urlcode:   { name: "URL 编解码", desc: "转义链接并拆出参数", kw: ["url", "链接", "编码", "解码", "转义", "参数", "query", "百分号"] },
      timestamp: { name: "时间戳",     desc: "时间戳与日期互转", kw: ["时间戳", "timestamp", "unix", "毫秒", "秒", "时间", "日期转换", "相对时间"] },
      cron:      { name: "Cron 解析",  desc: "算出下几次运行时间", kw: ["cron", "定时", "计划任务", "调度", "crontab", "表达式", "下次运行"] },
      colorconv: { name: "颜色转换",   desc: "HEX / RGB / HSL 与拼豆色号", kw: ["颜色", "色值", "hex", "rgb", "hsl", "取色", "调色", "色号", "对比色", "配色"] },
      qr:        { name: "二维码生成", desc: "文本一键生成二维码", kw: ["二维码", "qr", "条码", "链接"] },
      /* —— 二期第六批（r47）：亲戚关系计算器 —— */
      kinship:   { name: "亲戚关系", desc: "算清楚该叫什么", kw: ["亲戚", "称呼", "关系", "辈分", "伯父", "叔叔", "姑姑", "舅舅", "姨妈", "堂", "表", "七大姑八大姨"] },
      /* —— 二期第七批（r48）：农历 / 干支生肖 / 节气 / 星座 —— */
      lunar:     { name: "农历干支", desc: "查农历、干支、节气与星座", kw: ["农历", "干支", "生肖", "属相", "节气", "星座", "阴历", "黄历", "立春", "八字", "属马", "属狗"] },
      /* —— 二期第九批（r50）：开发者工具族扩容（**并入开发者工具页**，靠 mode 切换）——
       * ⚠️ **关键词不许与既有项撞车** —— 「校验」归 jsonfmt、「随机」归 choose（选择困难）
       *   → 这里只放**本族独有**的词，避免搜索「随机」被 UUID 抢走。 */
      hash:      { name: "哈希校验", desc: "算 MD5 / SHA-1 / SHA-256", kw: ["哈希", "hash", "md5", "sha1", "sha256", "sha-256", "摘要", "指纹", "散列", "checksum"] },
      uuid:      { name: "UUID",     desc: "生成随机唯一标识", kw: ["uuid", "guid", "唯一标识", "唯一id", "标识符", "v4"] },
      radix:     { name: "进制转换", desc: "二进制 / 八进制 / 十六进制互转", kw: ["进制", "进制转换", "二进制", "八进制", "十进制", "十六进制", "hex", "binary", "octal", "radix", "整型"] },
      /* —— 二期第十批（r51）：文本工具族（**并入开发者工具页**，靠 mode 切换）——
       * ⚠️ **关键词不许与既有项撞车** —— 「字符」「统计」这类通用词不放在这里，
       *   免得抢走 jsonfmt / choose 的搜索结果；只放本族独有的说法。 */
      fullwidth: { name: "全角半角", desc: "全角与半角互转", kw: ["全角", "半角", "全角半角", "全角转半角", "半角转全角", "全角空格", "fullwidth", "halfwidth"] },
      dedupe:    { name: "去重排序", desc: "按行去重并排序", kw: ["去重", "去重排序", "重复行", "行去重", "dedupe", "去重复"] },
      charcount: { name: "字数统计", desc: "字、词、行、字节一次数清", kw: ["字数", "字数统计", "字符数", "字符统计", "词数", "字数计算", "charcount"] }
    },
    /* 单位名（逻辑层只有倍率） */
    unitCats: {
      length: "长度",
      weight: "重量",
      area: "面积",
      volume: "体积",
      storage: "存储",
      time: "时间"
    },
    units: {
      length:  { mm: "毫米", cm: "厘米", m: "米", km: "千米", in: "英寸", ft: "英尺", li: "市尺", chi: "市寸" },
      weight:  { g: "克", kg: "千克", t: "吨", jin: "斤", liang: "两", lb: "磅", oz: "盎司" },
      area:    { mm2: "平方毫米", cm2: "平方厘米", m2: "平方米", km2: "平方千米", mu: "亩", ft2: "平方英尺" },
      volume:  { ml: "毫升", l: "升", m3: "立方米", gal: "加仑", cup: "杯" },
      storage: { b: "字节", kb: "KB", mb: "MB", gb: "GB", tb: "TB" },
      time:    { ms: "毫秒", s: "秒", min: "分钟", h: "小时", d: "天", wk: "周" }
    },
    /* 常用尺寸预设名 */
    sizePresets: {
      p1: "一寸照", p2: "二寸照", av: "头像", wall: "手机壁纸"
    },
    /* BMI 分级（WS/T 428-2013 中国成人标准） */
    bmiLevels: {
      light: "体重过轻",
      normal: "正常",
      heavy: "超重",
      obese: "肥胖"
    },
    bmiStandard: "中国成人标准 WS/T 428-2013",
    bmiWaistNote: "腰围标准（男 ≥ 90cm / 女 ≥ 85cm 为中心型肥胖）一期未做。",

    /* —— 计算类 —— */
    calc: {
      catLabel: "类别",
      valueLabel: "数值",
      fromLabel: "从",
      toLabel: "到",
      noFxNote: "换算表在本地常量表里；一期不含汇率（汇率要联网）。",
      startLabel: "开始",
      endLabel: "结束",
      daysUnit: "天",
      daysCaption: "相差自然日（结束日 − 开始日，不含开始日、含结束日）",
      workdaysUnit: "个工作日",
      workdaysCaption: "只算周一~周五，不含法定节假日",
      birthdayLabel: "生日",
      birthdayCaption: "距离生日还有 {n} 天",
      invalidDate: "日期不合法。",
      candidatesLabel: "候选项",
      candidatesPlaceholder: "用空格或逗号分开",
      candidatesEmpty: "先加几个选项吧（最多 20 个）。",
      pickIndex: "{i} / {n} · 种子 {seed}（同种子同结果）",
      repick: "换一个",
      /* —— r49：种子可输入 + 三条口径（DoD 115）——
       * ⚠️ **种子必须能填回去** —— v1.0 只有显示、没有输入框 → 「同种子同结果」对用户不可达。 */
      seedLabel: "种子（可留空 · 同样的数字 → 同样的结果）",
      seedPlaceholder: "留空 = 随机",
      seedInvalid: "种子得是 0 ~ 4294967295 的数字。",
      randomSeed: "随机种子",
      pickOnlyOne: "只有一个选项，换不了。",
      pickCapped: "超过 20 个，已按前 20 个抽取（去重后共 {n} 个）。",
      pickNote1: "同种子 + 同一批候选 → 同一个结果（可复现）。",
      pickNote2: "候选 ≥ 2 时，「换一个」保证换得掉。",
      pickNote3: "可复现 ≠ 防作弊：种子就写在上面，谁都能算出同一个结果。",
      copy: "复制结果",
      copied: "已复制",
      copyFailed: "复制失败",
      copyUnsupported: "当前环境不支持剪贴板",
      kgLabel: "体重(kg)",
      cmLabel: "身高(cm)",
      bmiTitle: "BMI 体重指数",
      bmiInvalid: "身高需在 {min}–{max} cm 之间。",
      /* —— 房贷（二期第一批 · r41）—— */
      principalLabel: "贷款总额(元)",
      yearsLabel: "年限(年)",
      rateLabel: "年利率(%)",
      methodLabel: "还款方式",
      methodEqual: "等额本息",
      methodPrincipal: "等额本金",
      monthlyPayLabel: "每月还款",
      firstPayLabel: "首月还款",
      lastPayLabel: "末月还款",
      totalPayLabel: "总还款",
      totalInterestLabel: "总利息",
      equalNote: "每月还款固定；最后一期一次性结清尾差。",
      principalNote: "每月本金固定，利息逐月递减。",
      mortgageInvalid: "贷款额需大于 0，年限 {min}–{max} 年，年利率 0–{rate}%。",
      /* —— 复利定投（二期第一批 · r41）—— */
      investMonthlyLabel: "每月投入(元)",
      investRateLabel: "年化收益率(%)",
      futureLabel: "期末总额",
      contributedLabel: "累计投入",
      gainLabel: "累计收益",
      targetLabel: "目标金额(元)",
      targetMonthlyLabel: "每月需存",
      yearlyTitle: "逐年余额",
      investInvalid: "年限需 1–{max} 年，年化 0–{rate}%。",
      targetInvalid: "目标金额需大于 0。"
    },

    /* —— 开发者工具族（二期第四批 · r45）—— */
    devtool: {
      copy: "复制",
      copied: "已复制",
      copyFailed: "复制失败",
      errUnknown: "处理失败",
      errPos: "第 {line} 行第 {col} 列",
      json: {
        inputLabel: "粘贴 JSON",
        spaces2: "2 空格",
        spaces4: "4 空格",
        minified: "压成一行",
        note: "解析不了就告诉你第几行第几列，不会给你半成品。"
      },
      base64: {
        inputLabel: "粘贴文本",
        urlSafeLabel: "URL 安全（- _ 且不带补位）",
        note: "按 UTF-8 处理，中文不会乱码；解码遇到非法字符会直接报错。"
      },
      url: {
        inputLabel: "粘贴 URL 或文本",
        decodeLabel: "解码（否则编码）",
        queryLabel: "拆出参数",
        note: "参数按出现顺序列出，同名参数会保留多个。"
      },
      time: {
        tsLabel: "时间戳",
        dtLabel: "日期时间",
        tzLabel: "时区偏移",
        tzHint: "留空 = 用手机当前时区；东为正（480 = UTC+8，-300 = UTC-5）",
        tzUsed: "按时区 {tz} 计算",
        now: "就是现在",
        ago: "{n}{u}前",
        later: "{n}{u}后",
        note: "10 位按秒、13 位按毫秒；日期按你手机当前的时区解释。",
        units: {
          second: "秒",
          minute: "分钟",
          hour: "小时",
          day: "天",
          month: "个月",
          year: "年"
        }
      },
      cron: {
        exprLabel: "Cron 表达式（分 时 日 月 周）",
        countLabel: "算几次",
        note: "只支持 5 段（分钟级）。",
        orNote: "日和星期同时被限定时按「或」算（crontab 标准语义）。"
      },
      color: {
        inputLabel: "颜色值",
        compLabel: "对比色",
        beadLabel: "最接近的拼豆色号",
        deltaLabel: "色差（Lab ΔE76）",
        note: "色差用的是拼豆那套 Lab ΔE76，数值越小越接近。"
      },
      /* —— r50：哈希族（MD5 / SHA-1 / SHA-256）—— */
      hash: {
        inputLabel: "粘贴文本",
        md5Label: "MD5",
        sha1Label: "SHA-1",
        sha256Label: "SHA-256",
        bytesLabel: "按 UTF-8 编码，共 {n} 字节",
        note: "只做校验和内容指纹，不做安全用途：MD5 / SHA-1 都能被造出碰撞，别拿来当签名。"
      },
      /* —— r50：UUID v4 —— */
      uuid: {
        countLabel: "生成几个",
        countNames: ["1 个", "5 个", "10 个"],
        generateLabel: "生成 UUID",
        copyLabel: "复制",
        sourcePending: "还没生成：生成时会优先用平台的密码学安全随机（wx.getRandomValues）；当前环境没有它时会回落到 Math.random —— 那不是密码学强度。",
        sourceStrong: "随机源：平台的密码学安全随机（wx.getRandomValues）。",
        sourceWeak: "当前环境没有 wx.getRandomValues，已回落到 Math.random —— 那不是密码学强度，别拿它当密钥。",
        note: "UUID v4 的版本位与变体位已按 RFC 9562 钉死；随机值没法逐字节对拍，只能验结构。"
      },
      /* —— r50：进制转换 —— */
      radix: {
        inputLabel: "要转换的数",
        fromLabel: "它是",
        bases: ["二进制", "八进制", "十进制", "十六进制", "三十二进制", "三十六进制"],
        digitsLabel: "共 {n} 位十进制",
        note: "只做整数；超过 2^53 也一位不差（内部按十进制字符串算，不走 Number）。字母一律大写。"
      },
      /* —— r51：全角 / 半角 —— */
      fullwidth: {
        inputLabel: "粘贴文本",
        dirLabel: "转换方向",
        /* ⚠️ **下标必须与 `kit.DEV_FW_DIRS` 同序**（0 = 转半角，1 = 转全角）→ 顺序反了界面就反了 */
        dirs: ["全角 → 半角", "半角 → 全角"],
        changedLabel: "改了 {n} 处",
        note: "只转 U+FF01–FF5E（！～）和表意空格（　→ 空格）；全角假名、中文标点、℃ ㎡ 这类一律不动。转全角时 ASCII 字母数字也会变成全角（跟中文输入法一个习惯）。"
      },
      /* —— r51：去重排序 —— */
      dedupe: {
        inputLabel: "粘贴多行文本（一行一条）",
        ignoreCaseLabel: "忽略大小写",
        trimLabel: "去首尾空白",
        statLabel: "共 {total} 行 → 保留 {unique} 行（去掉重复 {dup} 条、空行 {blank} 条）",
        note: "按 Unicode 码位序排，不是本地化排序（中文不按拼音排）；去重保留第一次出现的那一行，空行会被丢掉。"
      },
      /* —— r51：字数统计 —— */
      charcount: {
        inputLabel: "粘贴文本",
        codePoints: "字数（Unicode 码点）",
        utf16: "UTF-16 长度",
        chars: "不含空白的字数",
        spaces: "空白字符数",
        words: "词数",
        han: "汉字数",
        lines: "行数",
        bytes: "UTF-8 字节数",
        note: "「字数」按 Unicode 码点算：emoji 算 1 个；UTF-16 长度里 emoji 算 2。「汉字」只算表意文字，不算部首、々、〇。中文没有空格，所以「词数」按空格分段算，不是按词。"
      },
      err: {
        E_JSON: "JSON 格式有误",
        E_B64: "不是合法的 Base64",
        E_B64_UTF8: "解码结果不是合法 UTF-8",
        E_URL: "URL 编码有误",
        E_TS: "时间或日期写错了",
        E_CRON: "Cron 表达式不合法",
        E_CRON_NONE: "四年内没有匹配的时间",
        E_COLOR: "颜色值不合法",
        E_HASH_ALG: "不认识这个哈希算法",
        E_UUID: "随机字节不合法，生成不了 UUID",
        E_RADIX: "这个数不合法（只做整数，且不能带小数点）",
        E_TEXT: "文本太长，处理不了"
      }
    },

    /* —— 图片类 —— */
    img: {
      pickOne: "选择一张图片",
      pickMany: "选择多张图片（最多 20 张）",
      pickHint: "原型里选本机图片；真机走系统选择器（不申请相册读取权限）",
      manyHint: "典型场景：把聊天记录、订单截图拼成一张长图",
      original: "原图：{w} × {h} px",
      shrunk: "（长边超 {max}，已按比例降采样）",
      targetLabel: "目标大小",
      kbUnit: "KB",
      tryCompress: "试压一次",
      compressHint: "最多迭代 {n} 次；压不到就如实告诉你最接近多少。",
      compressActual: "实测：{actual} KB / 目标 {target} KB",
      compressOk: "✓ 已压到目标以内",
      compressFail: "✗ 压不到 {target} KB",
      compressClosest: "最接近 {actual} KB。建议：把长边从 {w} 调到 {w2} px 左右，或裁掉多余画面。",
      compressTries: "迭代 {n} 次（已按 JPG 输出，降画质也压不动了）。",
      widthLabel: "宽(px)",
      heightLabel: "高(px)",
      fmtLabel: "输出格式",
      presetsLabel: "常用尺寸",
      keepLabel: "保持比例",
      keepOn: "开",
      keepOff: "关",
      jpgAlphaNote: "输出为 JPG 时透明区域会自动填白（否则会变黑）。",
      watermarkText: "水印文字",
      posLabel: "位置",
      opacityLabel: "透明度",
      sizeLabel: "字号",
      opacityUnit: "%",
      sizeUnit: "%（相对图宽）",
      tileNote: "位置选「平铺」时会错位排布，不呆板对齐。",
      save: "保存到相册",
      export: "导出图片",
      chainNote: "处理链路：选图 → 解码（必要时降采样）→ 变换 → 体积控制 → 预览 → 导出。",
      noOutNote: "不调用任何识别通道，图片不出网。"
    },

    /* —— 拼图类 —— */
    collage: {
      splitLabel: "切分",
      splitHint: "等分切分，余数像素分给靠前的格子；预览里能看到序号。",
      gapLabel: "间距",
      widthLabel: "统一宽度",
      widthHint: "等比缩放到统一宽度，不裁切、不变形。",
      count: "共 {n} 张",
      overflow: "图太长了，请分批拼接。",
      moveUp: "上移",
      moveDown: "下移",
      remove: "删除",
      tile: "平铺"
    },

    /* —— 证件照族（二期第二批 · r42）—— */
    photo: {
      pickOne: "选择一张照片",
      pickHint: "在纯色墙或布前拍，背景越干净越好换；照片全程留在本机。",
      pickAgain: "换一张",
      sizeLabel: "证件照尺寸",
      colorLabel: "底色",
      paperLabel: "相纸",
      toleranceLabel: "容差",
      toleranceUnit: "/255",
      toleranceHint: "容差越大越容易把人像也换掉；背景不干净时调小。",
      bgLabel: "自动估计的背景色",
      bgText: "估算背景色：RGB({r}, {g}, {b})",
      outText: "输出 {mmw} × {mmh} mm（{w} × {h} px，{dpi} dpi）",
      runLabel: "换底色",
      ratioText: "已换掉 {pct}% 的画面（{replaced} / {total} 像素）",
      okText: "背景已换成 {color}。",
      lowRatio: "换上的比例偏低 —— 背景可能不是纯色，换出来的效果可能不干净。",
      paperText: "{paper} 可排 {cols} × {rows} = {count} 张",
      dpiText: "相纸导出按 {dpi} dpi（照片尺寸仍按标准毫米换算）。",
      cutNote: "已画好裁切线，打印后沿线裁开即可。",
      needImg: "先选一张照片",
      save: "保存到相册",
      noOutNote: "不调用任何识别通道，照片不出网。",
      /* —— 证件照标准尺寸名（**只放名字**，毫米数在 L1 的 PHOTO_SIZES）—— */
      sizes: {
        p1: "一寸照", p15: "小一寸", p2: "二寸照", p25: "小二寸",
        idcard: "身份证", visa: "签证照", dl: "驾照照"
      },
      /* —— 相纸名 —— */
      papers: { p5: "五寸", p6: "六寸", a4: "A4" },
      /* —— 底色名 —— */
      colors: { white: "白底", blue: "蓝底", red: "红底", gray: "灰底" }
    },

    /* —— 二期第三批（r43）：拼豆图纸（Mard 221 色色号）——
     * ⚠️ **色号是 Mard 的**：拼豆色号**跟品牌走**（Perler 用 P…、Hama 用 H…）→
     *   界面**必须说清是哪家的色号**，否则用户照着 Mard 色号去买 Perler 豆 → 买不到。
     * ⚠️ **221 个色名不进字典**（太长且没必要）→ 界面展示**色号 + 色块**，
     *   只有**色系名**（9 个）走字典。 */
    beads: {
      pickOne: "选择一张照片",
      pickHint: "照片全程留在本机，不上传；越接近正方形的照片，成品越接近原图比例。",
      pickAgain: "换一张",
      boardLabel: "豆板格数",
      boardHint: "按你手里那块板的格数选。这里只决定图纸能画多大，不同品牌的板孔距可能不一样。",
      colorsLabel: "用色上限",
      colorsUnit: "色",
      colorsHint: "色太多会难拼也难买；超限的颜色会尽量并成肉眼几乎看不出差别的相近色。",
      runLabel: "生成图纸",
      sizeText: "图纸 {cols} × {rows} 格 · 共 {total} 颗",
      colorText: "用色 {n} 色",
      mergedText: "已把 {n} 种相近色并掉（色差肉眼几乎看不出）",
      excessText: "还有 {n} 种色差太大，没法并 —— 想要更少颜色就把上限调高，或换一张图",
      legendTitle: "用料清单",
      legendItem: "{code} · {n} 颗",
      legendSeries: "{code} {series} · {n} 颗",
      brandNote: "色号是 Mard 的（A~M 九系共 221 色）。Perler / Hama 是另一套色号，别照着这个买。",
      deltaNote: "配色按 Lab ΔE76 取最近色（不是 CIEDE2000）—— 两种算法会选到不同色号。",
      printNote: "打印后按格子数对照豆板；想要一格对一豆，请按你豆子的实际直径调整打印比例。",
      needImg: "先选一张照片",
      save: "保存图纸到相册",
      noOutNote: "不联网、不上传，色卡与换算都在本机。",
      /* —— 色系名（9 个）—— */
      series: {
        A: "黄橙", B: "绿", C: "蓝青", D: "蓝紫", E: "粉玫",
        F: "红", G: "棕肤", H: "黑白", M: "大地"
      }
    },

    /* —— 二期第五批（r46）：二维码生成（**只生成，不解码**）——
     * ⚠️ **只做生成不做识别**：解码要相机 + 图像识别 → 真机不可验（F10-B1）。
     * ⚠️ **口径要写明**：用户拿到一张扫不出东西的二维码，比没有这个工具更糟。 */
    qrcode: {
      inputLabel: "内容（文字或链接）",
      eccLabel: "纠错等级",
      eccL: "L（容错约 7%）",
      eccM: "M（容错约 15%）",
      emptyHint: "先在上面写点内容",
      save: "保存到相册",
      infoText: "版本 {version} · {size}×{size} · 掩模 {mask} · 内容 {bytes} 字节（本版最多 {cap} 字节）",
      eccNote: "等级越高越耐污损，但同样的内容要占更多格子。",
      modeNote: "内容按 UTF-8 字节编码（中文一个字算 3 字节）；只生成，不做识别。",
      maxNote: "最多到版本 {max}（{maxSize}×{maxSize}）；超出的内容会直接报错，不会偷偷截断。",
      noOutNote: "不联网、不上传，生成与保存都在本机。",
      err: {
        E_QR_EMPTY: "内容是空的",
        E_QR_TOO_LONG: "内容太长，这一版放不下"
      }
    },

    /* —— 通用提示 —— */
    toast: {
      pickFailed: "这张图片读不出来",
      unsupported: "暂不支持这种格式",
      saveFailed: "保存失败，请重试",
      noPermission: "未授权相册",
      goSetting: "去设置",
      exportFailed: "导出失败，请重试",
      nothingToSave: "还没有可导出的结果"
    }
  },

  /* ---------------- 单位 / 剩余天数文案 ---------------- */
  unit: {
    day: "天",
    year: "年",
    month: "月",
    daysAgo: "天前",
    dueToday: "到期",
    today: "今天",
    invalid: "日期无效",
    dash: "—",
    /**
     * 详情页**副标题**（对应 L1 的 `fmtRemain`；PRD DoD 25② / §5.3）。
     * ⚠️ **必须与 L1 `fmtRemain` 逐字一致（含空格）**：
     *   过期 →「已过期 N 天」；今天到期 →「今天到期」；
     *   ≥365 天 →「N 年 M 天」/（整年）「N 年」；否则 →「N 天」。
     *   ⚠️ **空格是规格的一部分**（原型 `fmtRemain` = `"已过期 " + n + " 天"`）——
     *   少一个空格就是「第四种措辞」（DoD 25：出现第四种措辞即判不通过）。
     *   （PRD §5.3 写的是「中心文案『已过期 N 天』」，原型把它放在**环形下方那行**——
     *   DoD 25 更精确：**副标题 = 已过期 N 天 / 大数字 = N 天前**，两边都以原型为准。）
     */
    subExpired: "已过期 {n} 天",
    subToday: "今天到期",
    subDays: "{n} 天",
    subYears: "{y} 年 {d} 天",
    subYearsOnly: "{y} 年"
  },

  /* ---------------- 全局 / 通用 ---------------- */
  common: {
    confirm: "确定",
    cancel: "取消",
    save: "保存",
    saving: "保存中…",
    back: "返回",
    edit: "编辑",
    delete: "删除",
    loading: "加载中…",
    retry: "重试",
    more: "查看更多",
    days: "天",
    today: "今天",
    all: "全部",
    none: "无",
    close: "关闭",
    confirmDeleteTitle: "确认删除",
    confirmDeleteBody: "删除后不可恢复，也暂时无法从导出的文件找回（v1.0 不支持导入）。确定要删除吗？",
    confirmClearTitle: "确认清空全部数据",
    // ⚠️ **T-project-004（D-208 / D-210）**：全量清空现在覆盖**四模块 + 共享密钥 + 会话临时态**
    //   （`storage.clearAll()` 的扩展语义 · IF-project-03）→ 确认文案**必须逐项列明范围**
    //   （expiry F-07-AC-11：「确认文案列出全量范围」）→ 不列 = 用户不知道自己清掉了什么。
    // ⚠️ **DoD 61③ 的两句原文一个字没动**（「不可恢复」+「无法从导出的文件找回」）→ 第四闸仍逐字判。
    // ⚠️ **本键的唯一消费者是 `pages/settings/index.js`**（全仓只有那一处引用）→ 改它不影响别的页。
    confirmClearBody: "清空后不可恢复，也暂时无法从导出的文件找回（v1.0 不支持导入）。建议先复制导出留一份再清空。本次清空覆盖：保质期物品与分类、记账账目、待办、体重记录、识别密钥，以及本次会话里的草稿与语音临时结果。你的识别密钥也会一起被清掉。确定要清空吗？",
    weekdays: "日,一,二,三,四,五,六"
  },

  /* ---------------- 工具箱（P7） ---------------- */
  tools: {
    title: "工具箱",
    /** ⚠️ **DoD 94 原文**（PRD §5.8 F8.1）—— 逐字不得改，且**设 / 未设默认两种状态下都显示**。 */
    hint: "挑一个开始用。设为默认后，下次打开就直接进它。",
    enter: "进入",
    setDefault: "设为默认",
    cancelDefault: "取消默认",
    defaultBadge: "默认",
    plannedBadge: "开发中",
    plannedDesc: "这个工具还在开发，先用别的吧",
    empty: "暂时没有可用工具",
    /** ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 · 判据 D-1/D-4/D-6）—— 不许复用空态文案。 */
    loadError: "工具箱读取失败",
    loadErrorHint: "数据可能已损坏，暂时读不出来",
    retry: "重试",

    /* ---------------- r67 · 4 段结构（PRD §5.8 F8.1 r66 + 需求摘要 B-1）----------------
     * ⚠️ **分组标题必须与原型端 `TOOL_GROUPS` 逐字一致**（`prototype/index.html`）：
     *   「记着你的东西」/「记着你的日常」/「随手用的工具」。
     * ⚠️ **分组标题恒显**（不因该组只有 1 个工具就隐藏 · 需求摘要 B-4）。
     */
    groupThings: "记着你的东西",
    groupDaily: "记着你的日常",
    groupTools: "随手用的工具",

    /* —— 品牌头（段①）—— */
    brandName: "CC Helper",
    brandMark: "CC",
    brandTagline: "生活有迹可循",

    /* —— 今日总览入口卡（段② · PRD §5.8 F8.6）—— */
    overviewTitle: "今日总览",
    overviewGo: "看看今天 →",
    /** 一句话现状：**无待处理**时的口径（原型 `overviewNowLine()` 的第一分支）。 */
    overviewCalm: "都还新鲜，今天没有要处理的",
    /** 一句话现状：**有已过期**时的口径（「{expired} 件已过期 · {expiring} 件即将到期」）。 */
    overviewMixed: "{expired} 件已过期 · {expiring} 件即将到期",
    /** 一句话现状：**只有即将到期**时的口径（「{expiring} 件即将到期」）。 */
    overviewExpiring: "{expiring} 件即将到期",

    /* —— 工具卡描述（**工具箱页专用** · 以原型端 `TOOL_GROUPS` 为准）——
     * ⚠️ **既有键一律不动**：`builtin.toolKit.desc`（「一堆用得上的小工具，搜一下就能找到」）
     *   与 `weight.subTitle`（「记下体重，看见变化」）**保留原样**（可能被别处引用）
     *   → 这里只提供**工具箱页专用**的覆盖文案，原型端口径：
     *     百宝箱 =「搜一下，或者按分类挑」/ 瘦了么 =「记体重、看趋势，BMI 一目了然」。
     * ⚠️ 其余 4 个工具的描述（保质期管家 / 记账 / 待办 / 倒计时）在原型端与
     *   小程序端既有 `builtin` 字典**逐字相同** → 不在这里重复抄一份（免得各自漂移）。
     */
    descKit: "搜一下，或者按分类挑",
    descWeight: "记体重、看趋势，BMI 一目了然"
  },

  /* ---------------- 今日总览（P36 · PRD §5.9） ----------------
   * ⚠️ **这是一个新命名空间**（r68）：总览页是**项目外壳层**的聚合视图（不是某个工具的页面）
   *   → 它的文案既不属于 `home`（保质期管家），也不属于 `tools`（工具箱）
   *   → 必须**独立成命名空间**，否则它的键会混进别的命名空间 → i18n 作用域断言判红。
   *
   * ⚠️ **口径与原型端 `prototype/index.html` 的 `renderOverview()` 逐字一致**：
   *   「快速开始」四格的标题 / 副标题、「即将过期」区的文案、7 日条的标题与副标题
   *   都与原型同款（原型侧的中文是硬编码的 → 小程序端必须走字典 · A5 零中文硬编码）。
   */
  /* ---------------- 今日总览（P36 · project prd §5.9 F9 · D-191~D-198）----------------
   * ⚠️ **T-project-003 · 整块重写**（D-186 / D-213）：
   *   ① **撤除**：评分卡与评分环、即将过期明细列表、7 日条、本月收支、全部物品出口、底栏引入；
   *   ② **新增**：页头（模块按钮 + 标题 + 设备本地日期）、左侧五模块抽屉、独立四快捷、
   *      四模块概览（物品 / 今日记账 / 待办 / 瘦了么）与**单卡失败态**；
   *   ③ **不渲染「演示数据」标记**（原型侧 A32 是**原型验收项** → 生产读本机真实数据）。
   *   ④ **失败不伪装为 0**（F9.5）：单卡读盘失败 → 该卡显示失败态，其余卡照常。
   */
  overview: {
    /** 导航标题（与原型 `renderOverview()` 的 `<h1>今日总览</h1>` 一致）。 */
    title: "今日总览",
    /** 页头日期行（`{m}月{d}日 · {w}` · **设备本地日历日**，不用 UTC 前 10 位）。 */
    dateLine: "{m}月{d}日 · {w}",
    /** 记录日期（同年 · `{m}月{d}日`）。 */
    dateMonthDay: "{m}月{d}日",
    /**
     * ⚠️ **星期名**（页头日期行用 · **设备本地日历日**）。
     *   ⚠️ **不许用 UTC 字符串前 10 位代替本地日期**（F9.3）→ 星期也按本地 `getDay()` 取。
     */
    weekNames: ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"],
    /** 记录日期（跨年 · `{y}年{m}月{d}日`）。 */
    dateYearMonthDay: "{y}年{m}月{d}日",

    /** 加载态（读盘未就绪 **≠** 空态）。 */
    loading: "正在读取…",
    /** 读盘失败标题。 */
    loadError: "数据读取失败",
    /** 读盘失败说明。 */
    loadErrorHint: "数据可能已损坏。重试一下，或清空后重新开始",
    /** 重试按钮。 */
    retry: "重试",

    /* —— 页头：模块按钮（F9.8）—— */
    /** 模块按钮的可见文字（页头左上）。 */
    moduleBtn: "模块",

    /* —— 左侧五模块抽屉（F9.8 · §4.4.1 的顺序）—— */
    /** 抽屉标题。 */
    drawerTitle: "全部模块",
    /** 抽屉关闭按钮的无障碍名。 */
    drawerClose: "关闭",
    /** 五个模块入口的副标题（名称取自注册表 `core.TOOLS` / `weight.WT_TOOL` / `kit.TOOL`）。 */
    modDescExpiry: "查看物品与到期提醒",
    modDescLedger: "查看账目与收支统计",
    modDescTodo: "查看待办与日程提醒",
    modDescWeight: "查看记录与体重趋势",
    modDescKit: "按分类寻找实用小工具",

    /* —— 独立四快捷（D-195 · F9.7）—— */
    /** 分区标题。 */
    quickTitle: "快捷记录",
    /** 记物品 → `/pages/add/index`（新增态）。 */
    quickAdd: "记物品",
    /** 记一笔 → `/pages/ledger/add`（新增态）。 */
    quickLedger: "记一笔",
    /** 加待办 → `/pages/todo/add`（新增态）。 */
    quickTodo: "加待办",
    /** 记体重 → `/pages/weight/add`（新增态）。 */
    quickWeight: "记体重",

    /* —— 物品概况（整宽 · F9.3）—— */
    /** 卡片标题。 */
    itemTitle: "物品概况",
    /** 已过期（未处理且 status = expired）。 */
    itemExpiredLabel: "已过期",
    /** 即将到期（未处理且 status = expiring）。 */
    itemExpiringLabel: "即将到期",
    /** 管理中（`handledAt` 为空的物品总数，含时间充足与日期无效）。 */
    itemActiveLabel: "管理中",
    /** 件数单位。 */
    itemUnit: "件",
    /** 本机一件物品都没有。 */
    itemEmpty: "还没有物品记录",
    /** 有物品但没有待处理的（**不说「都还新鲜」** —— 日期无效的物品也算管理中）。 */
    itemNone: "当前没有待处理的物品",
    /** 下钻按钮（进 P1 完整未处理列表）。 */
    viewItems: "查看物品 →",

    /* —— 今日记账（整宽 · F9.3）—— */
    /** 卡片标题。 */
    ledgerTitle: "今日记账",
    /** 今日支出（**整数分累加后格式化**，不抵成净额）。 */
    ledgerExpenseLabel: "今日支出",
    /** 今日支出金额（`¥{amount}`）。 */
    ledgerExpenseValue: "¥{amount}",
    /** 今日收入（次行 · `今日收入 ¥{amount}`）。 */
    ledgerIncomeLine: "今日收入 ¥{amount}",
    /** 今日笔数（`今日 {n} 笔` · 含收入与支出）。 */
    ledgerCount: "今日 {n} 笔",
    /** 今天没有账目（但本机有历史）。 */
    ledgerEmptyToday: "今天还没有账目",
    /** 本机一笔账都没有。 */
    ledgerEmptyAll: "还没有账目",
    /** 下钻按钮（进记账首页）。 */
    viewLedger: "查看记账 →",

    /* —— 待办（紧凑 · F9.3）—— */
    /** 卡片标题。 */
    todoTitle: "待办",
    /** 主数标签（今日到期）。 */
    todoDueLabel: "今日到期",
    /** 主数单位（项）。 */
    todoUnit: "项",
    /** 次行（`已逾期 {n} 项`）。 */
    todoOverdue: "已逾期 {n} 项",
    /** 本机一条待办都没有。 */
    todoEmptyAll: "还没有待办",
    /** 有待办但今天没有到期（**不说「没有待办」**）。 */
    todoEmptyToday: "今日无到期",
    /** 下钻按钮（进待办列表的「今天」tab）。 */
    viewTodo: "查看待办 →",

    /* —— 瘦了么（紧凑 · F9.3）—— */
    /** 卡片标题。 */
    weightTitle: "瘦了么",
    /** 今日有记录时的标签。 */
    weightToday: "今日体重",
    /** 只有历史记录时的标签（**不把历史数字标成今日**）。 */
    weightLast: "上次记录",
    /** 有历史但今天没记（明确说）。 */
    weightNoToday: "今天还没记",
    /** 较上次（`较上次 {delta}` · delta 由 weight 模块按显示单位算好）。 */
    weightDelta: "较上次 {delta}",
    /** 本机一条体重记录都没有。 */
    weightEmpty: "还没有体重记录",
    /** 下钻按钮（进瘦了么首页）。 */
    viewWeight: "查看体重 →",

    /* —— 单卡失败态（F9.5 · **数字不伪装为 0**）—— */
    /** 物品卡失败。 */
    itemErr: "物品概览读取失败",
    /** 记账卡失败。 */
    ledgerErr: "记账概览读取失败",
    /** 待办卡失败。 */
    todoErr: "待办概览读取失败",
    /** 体重卡失败。 */
    weightErr: "体重概览读取失败"
  },

  /* ---------------- 首页（P1） ---------------- */
  home: {
    title: "保质期管家",
    backToTools: "返回工具箱",
    bell: "提醒中心",
    /**
     * ⚠️ **无障碍 · 铃铛的可访问名称**（体验规范 §3.3.1 #2 · UX-A-03）。
     *   ⚠️ **角标件数必须进无障碍名** —— 角标对读屏完全无效
     *     → 用户聚焦到铃铛时必须听到「有几条待处理」。
     *   ⚠️ **`{n}` 由页面 JS 用 `i18n.fmt()` 算好** → 作为**普通 data 字段**传下去
     *     （字典里的 `{n}` 不会被 WXML 替换）。
     */
    bellLabel: "提醒中心，{n} 条待处理",
    /** 空态插画的可访问名称（装饰图也躲不掉 → 小程序不支持 aria-hidden）。 */
    emptyIcoLabel: "空状态插画",
    /** 品牌图标的可访问名称（装饰图 → 仍需给个名称 · §3.3.2）。 */
    logoLabel: "品牌图标",
    statsTitle: "",
    statExpired: "已到期",
    statExpiring: "即将到期",
    statNormal: "时间充足",
    /**
     * 「其中 N 件按开封后期限计算」（PRD DoD 85 / §16.2 #18 / §8.3）。
     * ⚠️ **N 的口径**：当前分类筛选 + 剔除已处理（与三张统计卡一致），
     *    且 N **必须等于**列表里显示「开封后倒计时」的卡片数（DoD 85②）→ N=0 时**不得**出现这行。
     */
    statNoteOpen: "其中 {n} 件按开封后期限计算",
    catTitle: "物品分类",
    catHint: "点击分类可筛选",
    listTitle: "物品倒计时",
    /** 「全部」分类 chip 的标签 **兼** 筛选说明里的分类名（原型：`chips = [{id:"all",name:"全部"}]`）。 */
    all: "全部",
    filterAll: "当前筛选：全部",
    filterPrefix: "当前筛选：",
    /**
     * ⚠️ **D-211 · 筛选摘要修正**（F-01-AC-11 / F1.4「当前筛选：{分类名或全部} · {状态或全部状态}」）：
     *   摘要**同时**显示分类与状态 —— 只显示其一 = 用户看不出当前到底筛了什么。
     *   口径与原型 `prototype/index.html:3397` 的 `statusFilterText` 逐字一致。
     */
    /** 筛选摘要里的「未按状态筛选」用词（原型：全部状态）。 */
    filterStatusAll: "全部状态",
    /** 筛选摘要里的「含已处理」后缀（展开已处理归档时追加）。 */
    filterHandledOn: "含已处理",
    /**
     * ⚠️ **D-211 · 失效引用清理**（F-01-AC-12 / F-04-AC-05）：
     *   分类被删（或全量清空后分类回默认）→ 首页的分类筛选回「全部」并**说明原因**，
     *   不显示失效筛选（原型 `restoreExpiryPoint()` 同口径）。
     */
    catDeletedNotice: "原分类已删除，已显示全部分类",
    /**
     * ⚠️ **F-02-AC-25**：新记录与当前筛选不匹配时**不许静默消失** →
     *   给一条可见提示 + 「查看刚保存的物品」入口；**原筛选保持不动**。
     */
    savedNotShown: "物品已保存，当前筛选未显示。",
    savedNotShownBtn: "查看刚保存的物品",
    /**
     * ⚠️ **r70 新增 · 分片提示（§14.4 · UX-A-10）**：列表按 20 条一片渲染
     *   （`setData` 单次 ≤1024kB），**还有更多时必须让用户知道**
     *   —— 否则用户以为列表就这么长（翻不到底 = 以为东西丢了）。
     *   ⚠️ **必须带件数**（`{n}` = 还剩多少件没渲染）→ 用户知道往下滑还有多少。
     *   ⚠️ **`{n}` 由页面 JS 用 `i18n.fmt()` 算好**（字典里的 `{n}` 不会被 WXML 替换）。
     */
    moreHint: "还有 {n} 件，往下滑查看更多",
    addItem: "添加物品",
    favHint: "添加到「我的小程序」，下次回来查看更方便",
    favClose: "关闭提示",
    emptyTitle: "还没有物品",
    emptyDesc: "记下家里东西的到期日，之后自动帮你倒计时",
    emptyHint: "点下方 + 添加第一件",
    emptyDeletedTitle: "你删掉物品了",
    emptyDeletedDesc: "要不要记点新的？",
    emptyDeletedHint: "删掉的物品无法恢复",
    emptyHandledTitle: "你已经处理掉 {n} 件物品了",
    emptyHandledDesc: "要不要记点新的？",
    emptyFilteredTitle: "该筛选下暂无物品",
    emptyFilteredDesc: "当前筛选：{x}",
    clearFilter: "清除筛选",
    showHandled: "显示已处理（{n}）",
    hideHandled: "收起已处理",
    handledBadge: "已处理",
    demoBadge: "示例",
    /**
     * 「已停止提醒」标记（DoD 38 / §5.6）：用户点过「先别提醒」的物品
     * **必须看得见**（否则用户只会以为提醒没弹）→ 标记类信息 = **虚线描边**（与分类标签形状不同）。
     */
    mutedBadge: "已停止提醒",
    sourceShelf: "保质期倒计时",
    sourceOpen: "开封后倒计时",
    sourceDirect: "到期日直填",
    statusExpired: "已过期",
    statusExpiring: "即将到期",
    statusNormal: "时间充足",
    statusInvalid: "日期无效",
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 改法 2 / 判据 D-1 D-4 D-6）：
     *   读盘失败**不许**显示空态（「还没有物品」）—— 用户会以为是自己没记过
     *   → 实际是「读不出来」→ 独立错误态 + 可点的「重试」。
     *   ⚠️ **文案纪律**：这三个键**不得**含「还没有 / 从未 / 没记过 / 暂无」语义
     *     （判据 D-6：错误态与空态的文案集合必须为空交集）。
     */
    loadError: "数据读取失败",
    loadErrorHint: "数据可能已损坏。重试一下，或清空后重新开始",
    retry: "重试",

    /* ---------------- 7 日日历条（PRD §5.9 F9.2 块④ · 与原型 `weekStripHTML()` 同源） ----------------
     * ⚠️ **口径必须与原型端逐字一致**（`prototype/index.html` 的 `weekStripHTML()`）：
     *   「今天」/「已过」/「将至」三个状态词 + 计数行的「N 件」/「已过」/「—」。
     * ⚠️ **「已过」是过去的非颜色文字线索**（DoD 38 / UX-A-28）：
     *   虚线描边与删除线对读屏完全无效 → 状态词必须同时进 `aria-label`。
     */
    /** 分区标题（与原型 `前后 7 天` 逐字一致 —— **不是「近 7 日」**：
     *  口径是「过去 3 天 + 今天 + 未来 3 天」→ 「近」字与实际窗口不符 → 标题必须写「前后」。 */
    weekTitle: "前后 7 天",
    /** 分区副标题（与原型 `每天有多少东西到期` 逐字一致）。 */
    weekHint: "每天有多少东西到期",
    /** 星期几（单字）—— 索引 0 = 周日（与原型 `WD = ["日","一",…]` 逐字一致）。 */
    weekDays: ["日", "一", "二", "三", "四", "五", "六"],
    /** 计数行：有到期件数时的写法（「N 件」）。 */
    weekCount: "{n} 件",
    /** 计数行：今天没有到期件数时显示（反白块上的状态词）。 */
    weekTodayEmpty: "今天",
    /** 计数行：过去日期没有到期件数时显示（**非颜色文字线索**）。 */
    weekPastEmpty: "已过",
    /** 计数行：未来日期没有到期件数时显示（占位符，无语义）。 */
    weekFutureEmpty: "—",
    /** 状态词：今天（进 `aria-label`）。 */
    weekHintToday: "今天",
    /** 状态词：过去（进 `aria-label`）。 */
    weekHintPast: "已过",
    /** 状态词：未来（进 `aria-label`）。 */
    weekHintFuture: "将至",
    /** `aria-label`：M月D日 + 状态词 + 到期件数 / 无到期（与原型逐字同构：`10月29日 今天 到期 3 件`）。 */
    weekAria: "{m}月{d}日 {hint} {cnt}",
    /** `aria-label` 的「到期 N 件」片段。 */
    weekAriaCount: "到期 {n} 件",
    /** `aria-label` 的「无到期」片段。 */
    weekAriaNone: "无到期",
    /** 点非今天的那一格时的提示（**只有今天可以筛选** —— 与原型逐字一致）。 */
    weekOnlyToday: "只有今天可以筛选",
    /**
     * ⚠️ **r69 新增 · 记账连续性的分子文案**（`近 7 天记了 {n} 天账`）。
     *   ⚠️ **为什么放在 `home` 而不是 `overview`**：记账是**保质期管家之外的独立工具**，
     *     但它的记账数据存在**同一个主库根对象**里（`db.ledgerEntries`）→
     *     → 总览页与首页读的是**同一份数据** → 文案也共用同一个键（**单一事实源**）。
     *   ⚠️ **这个键有真实调用点**（`pages/overview/index.js` 的 `scoreInfo()`）——
     *     第四闸的「占位符纪律」要求每个 `{n}` 都必须有调用点使用它。
     */
    ledgerDays: "近 7 天记了 {n} 天账"
  },

  /* ---------------- 添加物品（P2） ---------------- */
  add: {
    title: "添加物品",
    titleEdit: "编辑物品",
    /**
     * **保质期 / 开封后期限的单位选择器**（年 / 月 / 天）。
     * ⚠️ 这三个键**曾经缺席** → 添加页的单位选择器**整排渲染成空白** →
     *    用户**看不到「年/月/天」**，也就无法选择单位 → 录入主流程不可用。
     *    （L2 的 C4 用 `setData` 灌字段、不点单位选择器 → **测不到**；只有真机与
     *    「WXML 键归属」那条守卫能抓到。）
     */
    unitYear: "年",
    unitMonth: "月",
    unitDay: "天",
    basicTitle: "基础信息",
    catTitle: "物品分类",
    addCat: "+ 添加分类",
    /** 新建分类浮层的标题（需求 §4.2「分类新建浮层」）。 */
    newCatTitle: "新建分类",
    newCatPlaceholder: "分类名称",
    createBtn: "创建",
    cancelBtn: "取消",
    closeBtn: "关闭",
    saveBtn: "保存物品",
    saveBtnEdit: "保存修改",
    /** 编辑保存成功的提示（**编辑**与**新建**是两条提示 · PRD §5.2 F2.5）。 */
    saveDoneEdit: "已保存修改",
    finishBtn: "完成并返回首页",
    numPlaceholder: "请输入",
    pickDirect: "请选择到期日（有效期至）",
    voiceResultTitle: "语音识别结果",
    voicePoint1: "说清是什么东西 + 怎么算到期（生产 / 开封 / 有效期至，说法不限）",
    voicePoint2: "可以照着说，也可以用自己的话说 —— 不用逐字照念",
    voicePoint3: "说不全没关系：只说名称也行，日期和期限可以之后手填",
    nameLabel: "物品名称",
    namePlaceholder: "例如：纯牛奶",
    modeTitle: "到期日怎么算",
    modeShelf: "按生产日期",
    modeOpen: "按开封日期",
    modeDirect: "直填到期日",
    modeSwitchHint: "其他组已填内容会保留",
    prodLabel: "生产日期",
    shelfLabel: "保质期",
    openLabel: "开封日期",
    openShelfLabel: "开封后期限",
    directLabel: "到期日",
    pickDate: "请选择生产日期",
    pickOpenDate: "请选择开封日期",
    /**
     * ⚠️ **无障碍 · 日历翻页按钮的可访问名称**（体验规范 §3.3.1 #11 / #12 · UX-A-03）。
     *   ⚠️ 翻页按钮是**纯图标**（`<image>` 是背箭头 / 旋转箭头）→ 读屏只会读到「图片」。
     *   ⚠️ **「不可选」态也要有名字** → 名字里说明「已到最早/最晚月份」
     *     （`.cal-nav.off` 的置灰态必须说明不可选 · UX-A-28 的 aria 分支）。
     */
    prevMonthLabel: "上一月",
    nextMonthLabel: "下一月",
    /** 翻页按钮到边界的说明（`.cal-nav.off` · 不可选）。 */
    prevMonthOffLabel: "已到最早月份，不可选",
    nextMonthOffLabel: "已到最晚月份，不可选",
    /** 日历里「选中日期」勾选图标的可访问名称（装饰图 → 小程序不支持 aria-hidden → 躲不掉）。 */
    tickIcoLabel: "已选中",
    /** 日期旁的时钟图标（功能图 → 描述它的动作：打开日历）。 */
    calIcoLabel: "打开日历",
    /** 语音入口图标的可访问名称（功能图）。 */
    voiceIcoLabel: "语音输入入口图标",
    /** 图片识别入口图标的可访问名称（功能图）。 */
    ocrIcoLabel: "拍照识别入口图标",
    /** 日期的「清除」与整组的「清空这一组」（2026-10-25 审查 CR-011：
     *  `clearDate` 此前只在字典里、没绑到任何 UI → 误选的日期无法清空；
     *  编辑多组同填的物品也需要能移除不再适用的一组）。 */
    clearDate: "清除",
    clearGroup: "清空这一组",
    /* ---------------- 识别结果的结构化核对清单（2026-10-25 审查 CR-012 · PRD §5.2 F2.7.8 ⑥）----------------
     * ⚠️ 浮层**不得只展示识别原文**：原文只证明「听到了什么」，证明不了「理解成了什么」→
     *   逐字段给出「理解成 / 实际填了 / 没填的原因 / 填到哪一组」，且**每行可点去改**。
     * ⚠️ **没有「分类建议」一行**（F2.7.8 ④：语音不碰分类，连建议都不给）。 */
    reviewTitle: "理解成",
    reviewGroup: "填到",
    reviewGroupChanged: "已切到这一组",
    reviewGroupKept: "保持当前分组",
    reviewFilled: "已填入",
    reviewKept: "理解成「{v}」，表单里已有值，未覆盖",
    reviewCompound: "组合期限，无法自动换算，已留空",
    reviewNotFound: "未识别到，已留空",
    reviewBlank: "（空）",
    reviewTapHint: "点一行可直接去修改",
    voiceEntry: "说一句话",
    voiceSheetTitle: "这样说话",
    voiceSheetDesc: "先看一眼示例句，再开始说",
    voiceExample1: "纯牛奶，生产日期是 2026 年 10 月 1 日，保质期 6 个月",
    voiceExample2: "这瓶面霜，10 月 1 号开封的，开封后还能用 12 个月",
    voiceExample3: "牛奶，有效期到 2027 年 3 月 31 号",
    voiceSkip: "跳过示例",
    voiceStart: "开始录音",
    voiceStop: "结束录音",
    voiceListening: "识别中…",
    voicePermissionDenied: "没有麦克风权限",
    voicePermissionGuide: "可以继续手动填写；如需语音录入，请在设置里允许使用麦克风。",
    goSetting: "去设置",
    voiceResultEmptyTitle: "没听清",
    voiceResultErrorTitle: "识别失败",
    voiceAgain: "再录一次",
    voiceResultFilled: "已填入 {n} 项，未识别到的字段请手填",
    voiceResultNoField: "识别到的内容表单里已经有了，请核对",
    // ⚠️ **r36 新增**（PRD §5.2 F2.7.3 / DoD 106）：「听到了但一个字段都没抽到」
    //   → **必须与 `no_field` 分开**：对这一类说「表单里已经有了」是**谎报**（用户会以为重复录入 → 不重录）
    voiceResultNotExtracted: "没听出物品信息，请换个说法或手填",
    voiceResultEmpty: "没听清，请手填",
    voiceResultError: "识别失败，请手填",
    voiceResultDisabled: "语音识别未启用，请手动填写",
    /* ---------------- 识别失败的可诊断文案（r33 · PRD §5.2 F2.7.3 · DoD 104）----------------
     * ⚠️ **按失败原因分类给因 + 给下一步动作** ——
     *   此前一律「识别失败，请手填」→ 用户**分不清该重录、该查网络、还是该查密钥**。
     * ⚠️ **键名必须与 `core.AI_ERROR_KINDS` 逐名一致**（11 个）——
     *   少一个 → 该原因落回兜底文案（= 又变回「不可诊断」）；多一个 → 死条目。
     *   （第四闸有一条断言守着「两处键集合必须一致」。）
     * ⚠️ **每条都带「手填一直可用」** —— 识别是**可选通道**，
     *   它的失败永远不该让人以为「这个功能用不了了」（§5.2 F2.7.6）。
     */
    aiErrTitle: {
      no_key: "还没配置识别密钥",
      domain_blocked: "请求被小程序拦下了",
      network: "网络不通",
      auth: "密钥不可用",
      rate_limit: "请求太频繁",
      server: "识别服务暂时不可用",
      client: "请求被拒绝",
      bad_response: "识别服务返回异常",
      upstream: "识别失败",
      no_image: "没读到图片",
      unknown: "识别失败"
    },
    aiErrHint: {
      no_key: "请到设置页填写 MiniMax 密钥后再试；在那之前手填一直可用。",
      domain_blocked: "这是应用侧的域名白名单没配好（后台需要把 api.minimaxi.com 加进 request 合法域名），请把这条反馈给开发者；手填一直可用。",
      network: "检查一下手机网络后重试；手填一直可用。",
      auth: "请到设置页检查密钥是否填对或已过期；手填一直可用。",
      rate_limit: "等一会儿再试，别连着点；手填一直可用。",
      server: "识别服务暂时不可用，过一会儿再试；手填一直可用。",
      client: "这次请求被上游拒绝了，过一会儿再试；手填一直可用。",
      bad_response: "识别服务返回了看不懂的内容，过一会儿再试；手填一直可用。",
      upstream: "识别服务返回了错误，过一会儿再试；手填一直可用。",
      no_image: "重新拍一张试试；手填一直可用。",
      unknown: "再试一次；手填一直可用。"
    },
    /** 需要把用户**带到设置页**去处理的原因（其余原因留在原地重试即可）。 */
    aiErrNeedSetting: ["no_key", "auth"],
    /* ---------------- 图片识别 / OCR（PRD §5.2 F2.8 · r27）---------------- */
    ocrEntry: "拍一张包装",
    ocrEntryHint: "拍包装上的生产日期和保质期",
    ocrSheetTitle: "这样拍",
    ocrSheetDesc: "把包装正面拍清楚，识别后仍需你核对",
    ocrRecognizing: "识别中…",
    ocrResultTitle: "图片识别结果",
    ocrResultEmptyTitle: "没识别出文字",
    ocrResultErrorTitle: "识别失败",
    ocrAgain: "再拍一张",
    ocrResultFilled: "已填入 {n} 项，未识别到的字段请手填",
    ocrResultNoField: "识别到的内容表单里已经有了，请核对",
    // ⚠️ **r36 新增**（与语音同一口径）：「识别到文字但一个字段都没抽到」
    ocrResultNotExtracted: "没读出包装上的保质期信息，请手填",
    ocrResultEmpty: "没识别出文字，请手填",
    ocrResultError: "识别失败，请手填",
    ocrResultDisabled: "图片识别未启用，请手动填写",
    ocrCompound: "组合期限（两年三个月）无法自动换算，该字段已留空，请手填",
    voiceCompound: "组合期限（两年三个月）无法自动换算，该字段已留空，请手填",
    fromVoice: "来自语音",
    /** ⚠️ **识别原文必须展示给用户核对**（§5.2 F2.7.4 ⑤ / F2.8.3）。 */
    voiceHeardLabel: "听到",
    ocrReadLabel: "读到",
    /** ⚠️ **来源是「这一次动作」的属性**（PRD §5.2 F2.8.3）—— 图片识别填的字段标这个。 */
    fromImage: "来自图片",
    suggestTemplate: "上次用（{item}）：{shelf} · {rel}（点击采用）",
    multiGroupHint: "该物品同时填写了开封/直填信息，切换录入方式可查看/修改",
    directMonthHint: "包装只印到月？选该月最后一天（如「有效期至 2027.03」→ 2027-03-31）",
    errCat: "请选择物品分类",
    errName: "请填写物品名称",
    errShelfHalf: "已选生产日期，请同时填写保质期",
    errShelfHalf2: "已填写保质期，请同时选择生产日期",
    errOpenHalf: "已选开封日期，请同时填写开封后期限",
    errOpenHalf2: "已填写开封后期限，请同时选择开封日期",
    errAllEmpty: "请至少填写「生产日期 + 保质期」「开封日期 + 开封后期限」或「直填到期日」其中一组",
    errShelfRange: "保质期不能超过 9999",
    errShelfRangeLow: "保质期需为 1–9999 的整数",
    errOpenRange: "开封后期限不能超过 9999",
    errOpenRangeLow: "开封后期限需为 1–9999 的整数",
    errShelfInt: "保质期需为整数",
    errOpenInt: "开封后期限需为整数",
    /** 生产日期 / 开封日期**各有一条**（PRD §6.4 表：两者不得共用一条文案）。 */
    errProdFuture: "生产日期不能晚于今天",
    errOpenFuture: "开封日期不能晚于今天",
    /** 三组日期的「该日期不存在」（PRD §6.4「日期输入合法性」逐字登记：
     *  闰年 2/29 接受，2/30、4/31、非闰 2/29 拒绝。识别回填路径让它在 v1.0 也可达 —— CR-003）。 */
    errProdInvalid: "该日期不存在",
    errOpenInvalid: "该日期不存在",
    /** 直填到期日：只能是「日期不存在」这一种（未来日期是允许的，§6.1.6）。 */
    errDirectInvalid: "该日期不存在",
    errNameLong: "物品名称最多 30 字",
    /**
     * ⚠️ **D-211 · 缺项帮助文案**（PRD §5.2 F2.5）：
     *   **提交前**给中性帮助（不是错误、也不是「保存键禁用原因」这类实现术语），
     *   **提交失败后**才显示对应行错误 + 一条总提示。
     *   口径与原型 `prototype/index.html:3845 / 3865` 的中性提示逐字一致。
     */
    /** 缺项中性帮助 · 分类（尚未选择时）。 */
    helpCat: "先选择物品分类",
    /** 缺项中性帮助 · 名称（尚未填写时）。 */
    helpName: "填写物品名称，方便下次查找",
    /** 保存校验未过的总提示（**提交后**才给）。 */
    saveIncomplete: "请完善必填信息",
    /** 表单引用的分类已被删除（失效引用清理 · F-04 入口与连续操作）。 */
    errCatDeleted: "原分类已删除，请重新选择物品分类",
    /** ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 · 判据 D-1/D-4/D-6）—— 不许复用空态文案。 */
    loadError: "数据读取失败",
    loadErrorHint: "数据可能已损坏，暂时读不出来",
    retry: "重试"
  },

  /* ---------------- 物品详情（P3） ---------------- */
  detail: {
    title: "物品详情",
    catLabel: "分类",
    prodLabel: "生产日期",
    shelfLabel: "保质期",
    expiryLabel: "到期日",
    openDateLabel: "开封日期",
    openShelfLabel: "开封后期限",
    directLabel: "直填到期日",
    createdLabel: "创建时间",
    openWins: "当前以开封后期限为准",
    directWins: "到期日为直接填写",
    editBtn: "编辑",
    deleteBtn: "删除物品",
    notFound: "找不到这件物品",
    /**
     * ⚠️ **F-03-AC-06 · 日期无效**：不显示虚构倒计时，且**给得出修正入口**。
     *   口径与原型 `prototype/index.html:3893` 的告警行逐字一致。
     */
    invalidDate: "日期无效，无法计算剩余时间。请编辑物品修正日期。",
    /** 日期无效时就近的修正入口（**不新增**「恢复提醒」—— D-173 归 v1.1）。 */
    invalidFixBtn: "编辑修正",
    /**
     * 标记类信息（示例 / 已停止提醒）—— DoD 38：**用虚线描边**，
     * 与「实体内容」（分类标签）语义相反 → 形状必须不同。
     * ⚠️ 这两个键**曾经缺席** → 详情页的「示例」「已处理」标记**渲染成空白**。
     */
    demoBadge: "示例",
    handledBadge: "已处理",
    mutedBadge: "已停止提醒",
    /** ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 · 判据 D-1/D-4/D-6）—— 不许复用空态文案。 */
    loadError: "物品数据读取失败",
    loadErrorHint: "数据可能已损坏，暂时读不出来",
    retry: "重试"
  },

  /* ---------------- 设置（P4） ---------------- */
  settings: {
    title: "设置",
    groupAlert: "提醒",
    notifyLabel: "即将到期提醒",
    notifyOffHint: "已关闭到期提醒，角标与提醒中心都不再提示",
    thresholdLabel: "提醒阈值",
    thresholdUnit: "天",
    dndLabel: "免打扰时段",
    dndHint: "22:00–08:00 打开应用不弹提示，只静默计入角标",
    groupData: "数据",
    categoryEntry: "分类管理",
    exportBtn: "导出数据",
    // ⚠️ **DoD 61①：必须写明「导不出」** —— 用户对「数据在本地」的唯一安全感来源是导出，
    //   而「导出不等于能导回」这个事实从没出现在用户可见文案里 → 用户以为「换手机能用」。
    // ⚠️ **T-project-004（D-208 / D-210）**：导出内容已扩到**四模块 + 共享设置**（12 键信封 ·
    //   `storage.exportBackup()` · T-project-002 / D-214）→ 提示文案同步改成实情；
    //   「可以留作换机前的备份」= **现在真的有备份了**（v1.0 组合备份导出已落地），
    //   但**仍然导不回来**（下面那句「暂不支持导回」一个字没删）。
    exportHint: "导出为 JSON，含物品 / 分类 / 设置 / 账目 / 待办 / 体重记录，可以留作换机前的备份。目前只能导出，暂不支持导回本应用（v1.1 计划支持）—— 建议先复制一份留档。复制后请存到备忘录或收藏，不要发到聊天里",
    exportDone: "已复制到剪贴板",
    exportFail: "导出失败，请重试",
    // ⚠️ **T-project-004**：组合备份的**两种失败形态**（`storage.exportBackup()` 的 `reason`）——
    //   「待办读不出来」**不许**当成功（那会让用户拿着一份「备份里没有待办」的文件去换机）。
    exportFailTodo: "待办数据读取失败，这次没有导出。请先到待办工具确认数据能读出来，再回来导出。",
    exportDoneNoTodo: "已复制到剪贴板（本机没有待办）",
    // ⚠️ **DoD 52①'：隐私授权被拒时必须给「可读提示」，不得静默失败**。
    //   ⚠️ **不得写「请重试」** —— 真实原因是后台《小程序用户隐私保护指引》**未声明「剪切板」**
    //   （`wx.setClipboardData` fail，errno 112，§14.3）→ **重试没有用**，写「请重试」是骗用户。
    privacyRejected: "未获得剪切板授权，无法导出",
    clearBtn: "清空全部数据",
    // ⚠️ **DoD 61② + ③**：①「清除缓存」不会删数据（否则用户以为清了其实没清）；
    //   ③ 删除是**单向门**（不可恢复，也暂时无法从导出的文件找回）→ 两句都要在。
    clearHint: "不可恢复，也暂时无法从导出的文件找回（v1.0 不支持导入）。微信的「清除缓存」不会删除这里的数据，只有清空本小程序或删除小程序才会",
    demoLoadBtn: "载入示例数据",
    demoRemoveBtn: "移除示例数据",
    demoConfirm: "示例数据会**追加**到现有物品之后，不会删除你已有的数据。确定载入吗？",
    demoRemoveConfirm: "只会移除示例物品，你自己录入的物品不受影响。确定移除吗？",
    demoLoaded: "已追加 {n} 件示例数据",
    demoRemoved: "已移除 {n} 件示例数据",
    demoNone: "没有可移除的示例数据",
    groupInput: "录入",
    continuousLabel: "连续录入模式",
    continuousHint: "保存后停留在添加页，方便连续录入",
    /* ---------------- 统一应用设置中心（D-208 / D-210 · T-project-004）---------------- */
    /** 分组 chips 的五个分组名（**同时是 `?focus=` 的合法值** · IF-project-02）。 */
    groupExpiry: "保质期",
    groupLedger: "记账",
    groupTodo: "待办",
    groupWeight: "瘦了么",
    groupCommon: "通用",
    /** 分组说明（让用户看懂「为什么分这么多组、为什么共用项只有一份」）。 */
    groupHint: "按模块分组。识别密钥、使用数据、隐私与全量数据只此一份，各模块不再各设一份。",
    /* —— 保质期组 —— */
    groupExpiryTitle: "保质期管家",
    /* —— 记账组（业务子页入口） —— */
    ledgerEntry: "记账设置",
    ledgerEntryHint: "账目清空、识别状态与账目隐私说明（共用设置在中心的「通用」组）",
    /* —— 待办组（D-167 · view-id `mp-todo-export`） —— */
    todoCount: "本机有 {n} 条待办",
    todoCountWithDone: "本机有 {n} 条待办（{m} 条已完成）",
    todoExportEntry: "导出待办 JSON",
    todoExportHint: "进待办导出页复制到剪贴板；内容与本机存储同构，不含识别密钥",
    todoClearEntry: "清空待办",
    todoClearHint: "只清待办与本次会话的待办草稿、语音临时结果；不动其他工具的数据，也不动识别密钥",
    todoClearTitle: "确认清空待办",
    // ⚠️ **文案必须与「清空全部数据」区分开范围**（todo F-07「清空粒度」行）：
    //   这里写明**只清待办**（含会话草稿 / 语音临时态），**不动**其他工具的数据与识别密钥。
    todoClearBody: "确定清空本机全部 {n} 条待办吗？只清待办范围：待办记录、本次会话的待办草稿与语音临时结果都会清掉；其他工具的数据和识别密钥都不受影响。清空后不可恢复。",
    todoCleared: "已清空待办",
    todoClearFailed: "清空待办失败，请重试",
    todoLoading: "正在读取本机待办…",
    // ⚠️ **读盘失败态**（F-07 异常表）：**不得**复用「本机没有待办」那一句 —— 说「没有」= 谎报。
    todoReadFailed: "待办数据读取失败",
    todoReadFailedHint: "条数暂时读不出来（数据可能已损坏）。这不等于「本机没有待办」；请到待办工具确认，或用「清空全部数据」重来。",
    /* —— 瘦了么组（业务子页入口） —— */
    weightEntry: "瘦了么设置",
    weightEntryHint: "身高、显示单位与目标体重",
    /* —— 通用组 · 全量清空的结果 —— */
    /** 成功后的完成状态（原型 `settings-complete`）。 */
    clearDone: "已清空全部数据：保质期物品与分类、记账账目、待办、体重记录、识别密钥，以及本次会话的草稿与语音临时结果，都已清掉。",
    /** 有失败项时的标题（**此时不得显示完成状态**）。 */
    clearFailedTitle: "部分数据未能清除",
    clearFailedHint: "下面这些还留在设备上。再点一次「清空全部数据」重试即可。",
    /** 失败项的人话标签（键名 → 人话；**只给键名，不给任何数据内容**）。 */
    clearFailMain: "物品数据与设置",
    clearFailPrefs: "偏好设置",
    clearFailCorrupted: "数据损坏副本",
    clearFailKey: "识别密钥",
    clearFailTodo: "待办",
    /* ---------------- AI 能力（PRD §5.5 / §14.6 · r27）---------------- */
    groupAi: "AI 能力",
    aiKeyLabel: "识别密钥（语音 + 图片识别共用）",
    aiKeyHint: "由你自己填写 MiniMax API Key，存在这台设备上。⚠️ 明文存本机：设备丢失或手机被人拿到就可能泄露，并被用来消耗你的额度 —— 建议单独申请一个 key 专用于本应用。",
    aiKeyPlaceholder: "粘贴 MiniMax API Key（sk- 开头）",
    aiKeySave: "保存",
    aiKeyClear: "清除",
    aiKeyConfigured: "已配置（{mask}）· 语音与图片识别可用",
    aiKeyNotConfigured: "未配置 · 语音与图片识别不可用，请手动填写",
    aiChannelLabel: "识别通道状态",
    aiChannelOn: "语音识别与图片识别均已启用（只在你主动使用时才发出请求）",
    aiChannelOff: "未启用（请先配置密钥）· 未配置时不会发请求，语音也不会申请麦克风",
    groupPrivacy: "隐私",
    analyticsLabel: "使用数据",
    analyticsHint: "关掉后不再上报功能使用统计；唯独「关掉」这一次会记一条（只带设备内标识，不记物品件数和物品内容）",
    groupAbout: "关于",
    versionLabel: "版本",
    versionValue: "v1.0",
    privacyLabel: "隐私说明",
    privacySummary: "数据只存在这台设备上。只有你主动用语音或图片识别时，才会把当次录音或照片发给识别服务商。我们会上报功能使用次数、物品件数和一个设备内标识，不会上报物品名称、日期和备注。如果你关掉「使用数据」开关，那一次会记一条（只记设备标识，不记物品件数和物品内容）。",
    privacyMore: "查看详情",
    privacyDetailTitle: "我们会上报什么",
    privacyDetail1: "功能使用次数、当前物品件数、一个设备内随机标识",
    privacyDetailTitle2: "我们不会上报什么",
    privacyDetail2: "物品名称、分类名、日期、备注、语音文本、识别出的文字。平时不读取相册 —— 只有你主动用图片识别时，才读取你选中的那一张图，识别完立即丢弃。",
    privacyDetailTitle3: "怎么关",
    privacyDetail3: "在「使用数据」里关掉；关掉这一次本身会记一条（只带设备内标识）。关掉统计不影响语音和图片识别 —— 不想用识别，就在上面「AI 能力」里清掉识别密钥。",
    /** ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 · 判据 D-1/D-4/D-6）—— 不许复用空态文案。 */
    loadError: "设置读取失败",
    loadErrorHint: "数据可能已损坏，暂时读不出来",
    retry: "重试"
  },

  /* ---------------- 分类管理（P5） ---------------- */
  category: {
    title: "分类管理",
    countSuffix: "{n} 件",
    defBadge: "默认",
    newBtn: "+ 新建分类",
    inputPlaceholder: "分类名称",
    cancelBtn: "取消",
    confirmBtn: "确定",
    renameBtn: "重命名",
    deleteBtn: "删除",
    defCannotDelete: "默认分类不可删除",
    defCannotRename: "默认分类名称不可修改",
    hasItems: "该分类下还有 {n} 件物品，无法删除",
    created: "已创建分类：{name}",
    renamed: "已重命名为「{name}」",
    deleted: "已删除分类「{name}」",
    nameEmpty: "请输入分类名称",
    nameTooLong: "分类名称不能超过 10 个字",
    nameDup: "分类名称已存在",
    /** ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 · 判据 D-1/D-4/D-6）—— 不许复用空态文案。 */
    loadError: "分类数据读取失败",
    loadErrorHint: "数据可能已损坏，暂时读不出来",
    retry: "重试"
  },

  /* ---------------- 提醒中心（P6） ---------------- */
  alert: {
    title: "提醒中心",
    expiringTitle: "即将到期",
    expiredTitle: "已过期",
    ackBtn: "先别提醒",
    ackAllBtn: "全部停止提醒",
    ackDone: "已停止提醒 {n} 件",
    restoreBtn: "恢复提醒",
    restoreDone: "已恢复提醒",
    mutedTitle: "已停止提醒（{n} 件）",
    mutedDesc: "这些物品在到期前不会再打扰你",
    /**
     * ⚠️ **F-06-AC-06 · 队列空态必须如实**（D-211「不误称全部未过期」）：
     *   「当前无待处理提醒」**可以**是空库 / 日期无效 / 已归档 —— 三种都**不等于**
     *   「所有物品都有效」（还有已过期、已归档、日期无效的物品）。
     *   → 口径与 PRD §5.6 空态表第 1 行、原型 `prototype/index.html:4082` 一致；
     *   **不得**写回「所有物品都在保质期内，安心」（那是谎报）。
     */
    emptyNormal: "当前没有待提醒物品",
    emptyMuted: "没有需要提醒的物品（{n} 件已停止提醒，可在下方恢复）",
    emptyNotifyOff: "已关闭到期提醒",
    /** 空态插画的可访问名称（装饰图 → 小程序不支持 aria-hidden → 躲不掉）。 */
    emptyIcoLabel: "空状态插画",
    /** ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 改法 2 · 判据 D-1/D-4/D-6）—— 不许复用空态文案。 */
    loadError: "提醒数据读取失败",
    loadErrorHint: "数据可能已损坏。重试一下，或清空后重新开始",
    retry: "重试",
    finalTitle: "终局提示",
    finalBody: "你 {days} 天前停止提醒的「{name}」已过期",
    handledBadge: "已处理",
    dayUnit: "天前"
  },

  /* ---------------- 自定义 TabBar ---------------- */
  tab: {
    home: "首页",
    settings: "设置",
    add: "添加",
    /**
     * ⚠️ **无障碍 · 中央悬浮「+」的可访问名称**（体验规范 §3.3.1 #24 · UX-A-03）。
     *   ⚠️ **与 `tab.add` 刻意不同名** —— 同名会让「字典覆盖」那条断言的
     *     「按作用域绑定命名空间」正则把页面的 `this.add` 误配成命名空间里的 `add` 键 → 假红。
     *   → 键名带 `Label` 后缀 → 与页面 data 字段不可能撞名。
     */
    addLabel: "添加物品",
    /**
     * ⚠️ **r69 新增 · 「今日总览」页的底部导航首项标签**（PRD §4.3 / §5.9 F9.1）。
     *   总览页渲染底部导航，且**首项是「总览」本身**（不是「首页」）
     *   → 否则用户在总览页点「首页」会莫名跳进保质期管家（层级说谎）。
     *   ⚠️ **放在 `tab` 命名空间而不是 `overview`**：这个标签是**底部导航的槽位标签**
     *     （属于 TabBar 组件），不是总览页自己的内容文案 → 单一事实源在 TabBar 侧。
     */
    overview: "总览"
  },

  /* ---------------- Toast（唯一一条动作一条提示，§8.4） ---------------- */
  toast: {
    saveFailed: "保存失败，请重试",
    saved: "已保存",
    savedContinue: "已保存，继续录入下一件",
    deleted: "已删除 {n} 件物品",
    cleared: "已清空全部数据",
    /* ---------------- 清空结果如实上报（CR-009）----------------
     * 主键删成但附属键（偏好影子键 / 损坏副本 / 识别密钥）有残留 → 明说「部分」，
     * 并把「再次点击清空」作为重试入口；主键删除失败 → 原数据都在，只说失败。 */
    clearFailed: "清空失败，请重试",
    clearPartial: "部分数据未能清除，请再次点击清空",
    notifyOn: "已开启到期提醒",
    notifyOff: "已关闭到期提醒",
    analyticsOn: "已开启使用数据统计",
    analyticsOff: "已关闭使用数据统计",
    dndOn: "已开启免打扰时段",
    dndOff: "已关闭免打扰时段",
    continuousOn: "已开启连续录入模式",
    continuousOff: "已关闭连续录入模式",
    thresholdChanged: "提醒阈值已改为 {n} 天",
    setDefault: "已设为默认工具",
    cancelDefault: "已取消默认工具",
    dataCorrupted: "数据读取异常，已重置",
    ackItem: "已停止提醒这件物品",
    restored: "已恢复提醒",
    finalExpired: "「{name}」已过期",
    finalExpiredMore: "「{name}」已过期，另有 {n} 件也已过期",
    alertsN: "{n} 件物品即将到期，点右上角铃铛查看",
    alertsExpiredN: "{n} 件物品已过期或即将到期，点右上角铃铛查看",
    /** ⚠️ **一次最多聚合 5 条**（§10.2）—— 超出部分进提醒中心，文案必须说清「还有多少件在提醒中心」。 */
    alertsNMore: "{n} 件物品即将到期，另有 {m} 件在提醒中心，点右上角铃铛查看",
    alertsExpiredNMore: "{n} 件物品已过期或即将到期，另有 {m} 件在提醒中心，点右上角铃铛查看",
    /* ---------------- 识别密钥（r27 · DoD 98）---------------- */
    /* ---------------- 识别结果浮层关闭后的反馈（与原型逐字一致）---------------- */
    voiceFilledToast: "已填入 {n} 项，请核对后再保存",
    voiceNoFieldToast: "识别到的内容表单里已经有了",
    voiceNotExtractedToast: "没听出物品信息，请手填",
    voiceEmptyToast: "没听清，请手填",
    voiceErrorToast: "识别失败，请手填",
    ocrFilledToast: "已填入 {n} 项，请核对后再保存",
    ocrNoFieldToast: "识别到的内容表单里已经有了",
    ocrNotExtractedToast: "没读出包装上的保质期信息，请手填",
    ocrEmptyToast: "没识别出文字，请手填",
    ocrErrorToast: "识别失败，请手填",
    /* ---------------- 识别密钥（r27 · DoD 98）---------------- */
    aiKeySaved: "已保存识别密钥",
    aiKeyCleared: "已清除识别密钥",
    aiKeyClearFailed: "密钥清除失败，请重试",
    aiKeyNone: "还没有配置密钥",
    aiKeyEmpty: "请先粘贴 API Key",
    aiKeyInvalid: "密钥格式不对（应以 sk- 开头）",
    aiKeyWriteFailed: "密钥保存失败，请重试"
  }
};

/* ---------------------------------------------------------------------------
 * r47 · 亲戚关系计算器：**词表单独成文件**（`./kinship-data.js`）
 * ---------------------------------------------------------------------------
 * ⚠️ **为什么单独一个文件**：`miniprogram/i18n/` 是 A5「零中文字面量」断言的
 *   **豁免目录** → 60+ 条亲属称谓只能放这儿；而塞进本文件会让这个**共享文件**
 *   撑大、每次改动都要跟并发工作区做 hunk 级暂存 → 独立成文件 = 零冲突面。
 * ⚠️ **合并时机**：必须在下面 `FLAT` 展平**之前**合并 → 否则 `t("kit.kinship.…")`
 *   取不到（FLAT 是启动时算一次的）。
 */
DICT.kit.kinship = KIN_DATA.ui;
DICT.kit.kinship.terms = KIN_DATA.terms;
DICT.kit.kinship.aliases = KIN_DATA.aliases;
DICT.kit.kinship.atoms = KIN_DATA.atoms;

/* ---------------------------------------------------------------------------
 * r48 · 农历 / 干支生肖 / 节气 / 星座：**词表单独成文件**（`./lunar-data.js`）
 * ---------------------------------------------------------------------------
 * ⚠️ 与 r47 同理：`miniprogram/i18n/` 是 A5 的**豁免目录** → 干支 60 / 生肖 12 /
 *   节气 24 / 月名 12 / 日名 30 / 星座 12 这些中文只能放那儿；
 *   塞进本文件会让这个**共享文件**撑大、每次改动都要跟并发工作区做 hunk 级暂存。
 * ⚠️ **合并时机**：同样必须在下面 `FLAT` 展平**之前**。
 */
DICT.kit.lunar = LUNAR_DATA.ui;
DICT.kit.lunar.ganzhi = LUNAR_DATA.ganzhi;
DICT.kit.lunar.zodiac = LUNAR_DATA.zodiac;
DICT.kit.lunar.terms = LUNAR_DATA.terms;
DICT.kit.lunar.monthNames = LUNAR_DATA.monthNames;
DICT.kit.lunar.dayNames = LUNAR_DATA.dayNames;
DICT.kit.lunar.constellations = LUNAR_DATA.constellations;
DICT.kit.lunar.weekdays = LUNAR_DATA.weekdays;

/* ---------------------------------------------------------------------------
 * r55 · 瘦了么（体重记录）：**文案单独成文件**（`./weight-data.js`）
 * ---------------------------------------------------------------------------
 * ⚠️ 与 r47 / r48 同理：`miniprogram/i18n/` 是 A5「零中文字面量」断言的**豁免目录**
 *   → 瘦了么的 200+ 条中文只能放那儿；塞进本文件会让这个**共享文件**撑大、
 *   每次改动都要跟并发工作区做 hunk 级暂存 → 独立成文件 = 零冲突面。
 * ⚠️ **合并时机**：必须在下面 `FLAT` 展平**之前** → 否则 `t("weight.…")` 取不到。
 */
DICT.weight = WEIGHT_DATA;

/* ---------------------------------------------------------------------------
 * r62 · 记账（ledger）与待办（todo）：**文案各自单独成文件**
 *   （`./ledger-data.js` / `./todo-data.js`）
 * ---------------------------------------------------------------------------
 * ⚠️ 与 r47 / r48 / r55 同理：`miniprogram/i18n/` 是 A5「零中文字面量」断言的**豁免目录**
 *   → 记账 / 待办的几百条中文只能放那儿；塞进本文件会让这个**共享文件**撑大、
 *   每次改动都要跟并发工作区做 hunk 级暂存 → 独立成文件 = 零冲突面。
 * ⚠️ **合并时机**：必须在下面 `FLAT` 展平**之前** → 否则 `t("ledger.…")` 取不到。
 */
DICT.ledger = LEDGER_DATA;
DICT.todo = TODO_DATA;

/** 展平：把命名空间字典摊成 "ns.key" → 文案（`t()` 用）。 */
var FLAT = {};
(function flatten(ns, prefix){
  for (var k in ns){
    if (!Object.prototype.hasOwnProperty.call(ns, k)) continue;
    var v = ns[k];
    var key = prefix ? prefix + "." + k : k;
    if (v && typeof v === "object") flatten(v, key);
    else FLAT[key] = v;
  }
})(DICT, "");

/**
 * 取文案（点号路径）。
 * @param {string} key  如 "toast.saveFailed" / "home.title"
 * @param {string} [fallback] 取不到时的兜底（**不要用它兜业务文案** —— 兜底会让缺失静默）
 */
function t(key, fallback){
  if (Object.prototype.hasOwnProperty.call(FLAT, key)) return FLAT[key];
  if (typeof fallback === "string") return fallback;
  return key;
}

/**
 * 取命名空间（给 WXML 用）。
 * ⚠️ 返回的是**深拷贝** —— 页面把它塞进 `data` 后若被误改，会污染全局字典。
 */
function ns(name){
  var src = DICT[name];
  if (!src) return {};
  return JSON.parse(JSON.stringify(src));
}

/**
 * 把文案里的 `{n}` / `{name}` 之类占位符替换掉。
 * ⚠️ **占位符缺失不报错**（返回原串）—— 但**校验**在 `tools/minicheck.js` 里做
 *   （每个占位符必须至少有一个文案用到它，且用到的文案必须都提供该键）。
 */
function fmt(str, vars){
  if (typeof str !== "string") return str;
  if (!vars) return str;
  return str.replace(/\{(\w+)\}/g, function(m, k){
    return Object.prototype.hasOwnProperty.call(vars, k) ? String(vars[k]) : m;
  });
}

module.exports = {
  t: t,
  ns: ns,
  fmt: fmt,
  DICT: DICT,
  KEYS: Object.keys(FLAT),
  FLAT: FLAT
};
