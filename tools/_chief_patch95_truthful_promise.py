# -*- coding: utf-8 -*-
"""patch95 —— 清假话 + 隐私链路收尾

【本 patch 修的东西】
A. **用户之声第十一轮 🔴A：§1.2「临期主动提醒」是假话**（跨 r8/r10/r11 三版未落地）
   v1.0 无后台推送（§5.6 / §14.2）→ 「临期主动提醒」= 承诺后台推送。
   ⚠️ §1.2 是**商店介绍 / 推广文案的第一个取材处**，比 §1.3 更容易被整段抄走。
   → 修法：§1.2 改「打开即见临期提醒」；§2.2 S3 改「打开小程序，首页统计卡提示…」；
     §2.2 表下补一句「v1.0 无后台推送」；**DoD 51 扩一条 ④** 把这条锁住。
B. **交互师第十一轮 🟠1：§2.1 / §2.2 整段是秒数承诺区（DoD 54 扫描盲区）**
   ⚠️ 实测：秒数在 **§2.1 的 P3 画像**（不在 §2.2！）与 **§2.2 的 S1**。
   → 修法：两处去秒数；**DoD 54 的扫区间补 §2.1 + §2.2**（章内两个小节一起扫）。
C. **技术官第十一轮 🔴-1 残留③：DoD 32 仍要求「注册 `wx.onNeedPrivacyAuthorization`」**
   → 修法：DoD 32 改方案 A 口径；并在 DoD 52 的三处一致性断言里**加上 DoD 32**（第四处）。
D. **技术官第十一轮 🟠-2：§14.4 导出行仍指向 FileSystemManager/shareFileMessage**
   → 导出会**完全绕开剪贴板** → §14.3 整套隐私授权在 v1.0 根本不会被执行，
     而 DoD 52 与 §14.5 L3 清单仍在验收「隐私授权 · 同意/拒绝路径」→ **验的是一条不会被执行的路径**。
   → 修法：§5.7 方案 1 与 §14.4 导出行都改成「默认走剪贴板 + 导出按钮就是同意按钮」。
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRD = os.path.join(ROOT, "docs", "PRD.md")
SC = os.path.join(ROOT, "tools", "selfcheck.js")


def rep1(src, old, new, tag):
    c = src.count(old)
    if c == 0:
        return src
    if c > 1:
        sys.stderr.write("MISS %s：命中 %d 次（歧义）→ %s\n" % (tag, c, old[:60]))
        sys.exit(1)
    return src.replace(old, new, 1)


def post_prd(src):
    # --- A. §1.2 假话 ---
    src = rep1(
        src,
        "> 面向家庭与个人的**轻量保质期台账**：录入一次，自动倒计时，临期主动提醒。",
        "> 面向家庭与个人的**轻量保质期台账**：录入一次，自动倒计时，**打开即见临期提醒**"
        "（v1.0 无后台推送，订阅消息见 §14.2 方案 B）。",
        "PRD-§1.2",
    )
    # --- B. §2.1 P3 画像去秒数 ---
    src = rep1(
        src,
        "（**要求 ≤ 30 秒录完，但不含翻找包装的时间** —— 翻找包装实际约 40 秒–1 分钟，见 §1.6；\n"
        "§1.3 与首屏文案统一用「**包装在手边时** 30 秒」这一口径）。",
        "（**要求「包装在手边时一件很快就记完」** —— 翻找包装、回忆生产日期则更久，\n"
        "内部成本说明见 §1.6；**对外文案与首屏一律不写秒数**，见 DoD 54）。",
        "PRD-§2.1P3画像",
    )
    # --- B. §2.2 S1 去秒数 ---
    src = rep1(
        src,
        "| S1 | 超市买回一堆酸奶，临睡前花 2 分钟录入（≈ 8 件 × 15 秒，**前提是包装都还在手边**） |",
        "| S1 | 超市买回一堆酸奶，临睡前集中录入（**前提是包装都还在手边**） |",
        "PRD-§2.2S1",
    )
    # --- A. §2.2 S3 改写 ---
    src = rep1(
        src,
        '| S3 | 收到通知"欧莱雅眼霜还有 3 天到期" | 通知 → 打开小程序 → 详情 → 决定用掉/丢弃 |',
        '| S3 | 打开小程序，首页统计卡提示"欧莱雅眼霜还有 3 天到期" | '
        "首页统计卡 → 铃铛进入提醒中心 → 详情 → 决定用掉/丢弃 |",
        "PRD-§2.2S3",
    )
    # --- A. §2.2 表尾补一句 ---
    # ⚠️ **幂等守卫**：old 是「S5 行 + 换行」，插入后**它仍然存在**（note 是在它之后）
    #   → 若用「old 在不在」判幂等，重跑会**再插一遍**（old ⊂ new 型陷阱）。
    #   → 改用「note 本身在不在」判。
    NOTE22 = "> ⚠️ **v1.0 无后台推送，所有提醒都发生在用户打开时**（§5.6 / §14.2）——"
    if NOTE22 not in src:
        src = rep1(
            src,
            "| S5 | 分类不够用，自己加一个\"母婴\" | 添加页 → + 添加分类 → 命名 → 自动选中 |\n",
            "| S5 | 分类不够用，自己加一个\"母婴\" | 添加页 → + 添加分类 → 命名 → 自动选中 |\n"
            "\n"
            "> ⚠️ **v1.0 无后台推送，所有提醒都发生在用户打开时**（§5.6 / §14.2）——\n"
            "> 因此本表的每条提醒路径都从**打开小程序**开始，不存在「系统推送 → 打开」这种路径；\n"
            "> 临期提醒的形态是**打开即见**（首页统计卡 + 铃铛角标 + 提醒中心）。\n",
            "PRD-§2.2表尾",
        )
    # ⚠️ **表尾的说明句里不能引用被禁的短语** —— 判据扫的是整段，
    #   说明句里出现「收到通知」会让「§2 不得写『收到通知』」这条断言**自己把自己判红**。
    src = rep1(
        src,
        "> 因此本表不出现「收到通知」这类路径；临期提醒的形态是**打开即见**（首页统计卡 + 铃铛角标 + 提醒中心）。",
        "> 因此本表的每条提醒路径都从**打开小程序**开始，不存在「系统推送 → 打开」这种路径；\n"
        "> 临期提醒的形态是**打开即见**（首页统计卡 + 铃铛角标 + 提醒中心）。",
        "PRD-§2.2表尾措辞",
    )
    # --- A. DoD 51 扩一条 ④ ---
    src = rep1(
        src,
        "    ② §1.3「记得住」**不得**写成「被提醒才知道」（v1.0 无后台推送，只能写「打开就被提醒」）；\n",
        "    ② §1.3「记得住」**不得**写成「被提醒才知道」（v1.0 无后台推送，只能写「打开就被提醒」）；\n"
        "    ④ **§1.2 产品定位与 §2.1 / §2.2 不得承诺后台推送**（v1.0 无后台推送，§5.6 / §14.2）——\n"
        "       §1.2 不得写「临期**主动**提醒」（只能写「打开即见临期提醒」），\n"
        "       §2.2 的 S3 不得写「收到通知」（只能写「打开小程序，首页统计卡提示…」）——\n"
        "       ⚠️ **§1.2 是商店介绍 / 推广文案的第一个取材处**，比 §1.3 更容易被整段抄走；\n"
        "       「临期主动提醒」单独截图出去 = 承诺后台推送（用户之声第十一轮 🔴A）。\n",
        "PRD-DoD51④",
    )
    # --- C. DoD 32 改方案 A 口径 ---
    src = rep1(
        src,
        '    需配 `app.json` 的 `"__usePrivacyCheck__": true` 并注册 `wx.onNeedPrivacyAuthorization` 兜底（§14.3）。',
        '    需配 `app.json` 的 `"__usePrivacyCheck__": true` 并实现 `wx.requirePrivacyAuthorize` 兜底（§14.3）；\n'
        "    ⚠️ `wx.onNeedPrivacyAuthorization` 在 v1.0 **方案 A 下不注册**（注册属 v1.1 方案 B，见 DoD 52 的 v1.1 段）。",
        "PRD-DoD32",
    )
    # --- D. §5.7 方案 1：导出按钮就是同意按钮 ---
    src = rep1(
        src,
        "    1. **复制到剪贴板（默认，跨平台唯一可靠）**：`wx.setClipboardData(JSON.stringify(...))` —— 一键复制，用户自行粘贴保存。",
        "    1. **复制到剪贴板（默认，跨平台唯一可靠）**：`wx.setClipboardData(JSON.stringify(...))` —— 一键复制，用户自行粘贴保存。\n"
        "       ⚠️ **导出按钮就是隐私同意按钮**（v1.0 方案 A，§14.3）：它必须直接带 "
        "`open-type=\"agreePrivacyAuthorization\"` + `id=\"agree-btn\"` + `bindagreeprivacyauthorization`，\n"
        "       且**必须在调 `wx.setClipboardData` 之前 await `wx.requirePrivacyAuthorize`** ——\n"
        "       否则 §14.3 的整套隐私授权在 v1.0 **根本不会被执行**（而 DoD 52 / §14.5 L3 仍在验收「同意/拒绝路径」）。",
        "PRD-§5.7方案1",
    )
    # --- D. §14.4 导出行改 ---
    src = rep1(
        src,
        "| `Blob` + `URL.createObjectURL` 下载 | 无 `Blob`、无 `URL.createObjectURL` | "
        "改 `FileSystemManager.writeFile` + `wx.shareFileMessage`（见 §5.7） |",
        "| `Blob` + `URL.createObjectURL` 下载 | 无 `Blob`、无 `URL.createObjectURL` | "
        "**默认走剪贴板**（§5.7 方案 1）：`wx.setClipboardData` —— **导出按钮就是同意按钮**"
        "（带 `open-type=\"agreePrivacyAuthorization\"` + `id=\"agree-btn\"` + `bindagreeprivacyauthorization`），"
        "且必须 **await `wx.requirePrivacyAuthorize`** 后再调剪贴板；"
        "`FileSystemManager.writeFile` + `wx.shareFileMessage` 仅作 **Android 增强的次级按钮**"
        "（该按钮**不带** open-type —— 不碰剪贴板，多带会多弹一次隐私授权）；"
        "两条路都要有「失败自动回落剪贴板」 |",
        "PRD-§14.4导出行",
    )
    return src


# ======================================================================
# selfcheck
# ======================================================================
NEW_PUSH = r'''check("对外承诺句与实现一致：§1.2 与 §2 不得承诺后台推送【DoD 51】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec12 = prd.slice(prd.indexOf("### 1.2"), prd.indexOf("### 1.3"));
  const sec2  = prd.slice(prd.indexOf("### 2.1"), prd.indexOf("### 2.3"));
  // ⚠️ **v1.0 无后台推送**（§5.6 / §14.2）→「主动提醒」「收到通知」都是**假承诺**。
  //   实测这条跨 r8 / r10 / r11 三版未落地（用户之声第十一轮 🔴A）——
  //   原因：它不在「本轮已落地」清单里 → 每轮都因为「清单里列了别的项」而没被捡回来。
  //   → 这次**必须进 DoD**（DoD 51④）并配断言，否则它还会掉出去。
  assert(sec12.indexOf("主动提醒") < 0,
         "§1.2 产品定位不得写「临期主动提醒」—— v1.0 无后台推送（§1.2 是商店介绍第一个取材处）");
  assert(sec12.indexOf("打开即见") >= 0,
         "§1.2 必须写「打开即见临期提醒」");
  assert(sec2.indexOf("收到通知") < 0,
         "§2.1 / §2.2 不得写「收到通知」—— v1.0 没有后台推送");
  assert(sec2.indexOf("统计卡") >= 0,
         "§2.2 S3 必须改写为「打开小程序，首页统计卡提示…」");
  // 三处必须同义：§1.2 / §1.3 / §2.2 都只能说「打开就见」
  const sec13 = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));
  assert(sec13.indexOf("被提醒才知道") < 0, "§1.3 不得写「被提醒才知道」");
  assert(sec13.indexOf("打开就被提醒") >= 0,
         "§1.3 必须写「打开就被提醒」");
  // DoD 51④ 必须真的写进验收标准（否则这条又只是「文档里的一句话」）
  const sec13dod = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const d51 = (sec13dod.match(/^51\.[\s\S]*?(?=^52\.)/m) || [""])[0];
  assert(d51.length > 0, "§13 必须找得到 DoD 51");
  assert(d51.indexOf("主动提醒") >= 0 && d51.indexOf("收到通知") >= 0,
         "DoD 51④ 必须同时点名「主动提醒」与「收到通知」这两个假承诺");
});
'''


def post_sc(src):
    # --- A. 新增 DoD 51④ 断言 ---
    if "§1.2 与 §2 不得承诺后台推送" not in src:
        anchor = 'check("对外文案不承诺秒数：扫区间 + 模式匹配，换数字不能绕过【DoD 54】", () => {'
        if src.count(anchor) != 1:
            sys.stderr.write("MISS selfcheck：DoD 54 断言锚点命中 %d 次\n" % src.count(anchor))
            sys.exit(1)
        src = src.replace(anchor, NEW_PUSH + "\n" + anchor, 1)

    # --- B. DoD 54 扫区间补 §2.1 + §2.2 ---
    # ⚠️ **幂等守卫 + 去重**（old ⊂ new 型陷阱，实测踩了一次）：
    #   old（§1.6 注释行）**包含在 new 的末尾** → 应用一次后 old 仍在 → 重跑会**再插一遍**
    #   → 同一个 `const sec2` 声明两次 → **语法错误**（自检直接起不来）。
    #   → 修法：① 用「插入物本身在不在」判幂等；② 额外做一次去重（保证任何历史重复都被清掉）。
    SEC2_BLOCK = (
        '  // ⚠️ **§2.1 / §2.2 也是秒数承诺区**（交互师第十一轮 🟠1）——\n'
        '  //   实测：秒数在 **§2.1 的 P3 画像**（不是 §2.2！）与 **§2.2 的 S1**。\n'
        '  //   → 扫区间要覆盖 §2 整章的两个小节（画像 + 场景），不能只切 §2.2。\n'
        '  //   ⚠️ §2.1 与 §2.2 都**不是**允许区（允许区只有 §1.6），所以整段扫不会假红。\n'
        '  const sec2 = prd.slice(prd.indexOf("### 2.1"), prd.indexOf("### 2.3"));\n'
        '  assert(!TIME_FORM.test(sec2), "PRD §2.1 / §2.2 不得出现任何计时表述：" + sec2.match(TIME_FORM));\n'
    )
    # ① 去重：多于一份时只留一份
    n_sec2 = src.count(SEC2_BLOCK)
    if n_sec2 > 1:
        first = src.index(SEC2_BLOCK)
        head = src[:first + len(SEC2_BLOCK)]
        tail = src[first + len(SEC2_BLOCK):].replace(SEC2_BLOCK, "")
        src = head + tail
        sys.stderr.write("WARN selfcheck：sec2 扫区间块重复 %d 份 → 已去重为 1 份\n" % n_sec2)
    # ② 幂等：不存在才插
    if SEC2_BLOCK not in src:
        old = '  // ⚠️ §1.6 是**允许**出现秒数的地方（内部成本说明）→ 但必须带双重前提\n'
        new = (SEC2_BLOCK
               + '  // ⚠️ §1.6 是**允许**出现秒数的地方（内部成本说明）→ 但必须带双重前提\n')
        src = rep1(src, old, new, "SC-DoD54扫区间")

    # --- C. DoD 52 一致性断言加 DoD 32（第四处） ---
    # ⚠️ 同样踩了 **old ⊂ new**（old 是 new 末尾那行注释）→ 重跑会插两遍 →
    #   同一个 `const d32` 声明两次 → 语法错误。去重 + 幂等守卫同上一处。
    D32_BLOCK = (
        '  // ⚠️ **DoD 32（§11 隐私接口清单）也必须同义**（技术官第十一轮 🔴-1 残留③）——\n'
        '  //   修完 §14.3 / §11 / DoD 52 才发现 DoD 32 里还写着「注册 `wx.onNeedPrivacyAuthorization` 兜底」。\n'
        '  const d32 = (sec13.match(/^32\\.[\\s\\S]*?(?=^33\\.)/m) || [""])[0];\n'
        '  assert(d32.length > 0, "§13 必须找得到 DoD 32");\n'
        '  assert(d32.indexOf("onNeedPrivacyAuthorization") >= 0, "DoD 32 必须提到 `wx.onNeedPrivacyAuthorization`");\n'
        '  assert(/不注册/.test(d32) && !/注册 `wx\\.onNeedPrivacyAuthorization`/.test(d32),\n'
        '         "DoD 32 必须写明 v1.0 方案 A 下 `wx.onNeedPrivacyAuthorization` **不注册**"\n'
        '         + "（技术官第十一轮 🔴-1 残留③：它与 §14.3 / §11 / DoD 52 必须同义）");\n'
    )
    n_d32 = src.count(D32_BLOCK)
    if n_d32 > 1:
        first = src.index(D32_BLOCK)
        src = src[:first + len(D32_BLOCK)] + src[first + len(D32_BLOCK):].replace(D32_BLOCK, "")
        sys.stderr.write("WARN selfcheck：d32 断言块重复 %d 份 → 已去重为 1 份\n" % n_d32)
    if D32_BLOCK not in src:
        old32 = ('  // v1.1 段必须把方案 B 的硬要求写全（否则 v1.1 实现者无据可依）\n')
        new32 = (D32_BLOCK
                 + '  // v1.1 段必须把方案 B 的硬要求写全（否则 v1.1 实现者无据可依）\n')
        src = rep1(src, old32, new32, "SC-DoD52加DoD32")

    # --- 安全网：本 patch 引入的标识符不得重复声明（同作用域重复 = 语法错误） ---
    for name in ("sec2", "d32", "SEC2_BLOCK"):
        c = src.count("const %s = " % name)
        if c > 1:
            sys.stderr.write("MISS selfcheck：`const %s` 声明了 %d 次（同作用域重复 = 语法错误）\n" % (name, c))
            sys.exit(1)

    return src


if __name__ == "__main__":
    apply_with_dep(PRD, [], "patch95-prd", post=post_prd)
    apply_with_dep(SC, [], "patch95-self", post=post_sc)
    print("--- patch95 done ---")
