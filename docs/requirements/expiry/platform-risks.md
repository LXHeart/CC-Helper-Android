# 小程序端官方口径台账（PRD §14.4 的核实底账）

> **模块定位**：本文件即保质期管家（expiry）模块的 `platform-risks.md`（三团规范路径）。项目外壳与跨模块平台约束另见 [`../project/platform-risks.md`](../project/platform-risks.md)；口径修订流水与更正链见 [`history/platform-changes.md`](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/expiry/history/platform-changes.md)。原路径 `docs/官方口径台账.md`（2026-11-02 迁入，迁移记录见 `../../history/conversations/2026-11-01-doc-migration.md`）。
>
> **这份台账回答一个问题：PRD §14.4「小程序里的事实」那一列，凭什么这么说？**
>
> §14.4 是实施者照着写小程序时**唯一能看的对照表**。里面每一条关于小程序端的**事实陈述**，
> 如果写错，**不会报任何错** —— 开发者工具不红、真机不炸，只是行为与预期不符，
> 直到用户投诉才发现。所以这些事实必须**逐条核实**，并把核实结果**钉在这里**。
>
> **核实方式**：直接抓取微信官方文档（`developers.weixin.qq.com`）正文，取其原文；
> 抓不到的（官方页已下线 / 正文由客户端渲染）**如实标注状态**，不假装已核实。
>
> **台账与 §14.4 的绑定是双向的**（由 `tools/selfcheck.js` 的 **DoD 89** 断言自动对账）：
> - **台账 → §14.4**：每条台账都必须在 §14.4 有落点，且其「关键值」必须**逐字出现在**该落点处；
> - **§14.4 → 台账**：§14.4 里引用的每个编号（`〔OF-xx〕` / `〔U-xx〕`）都必须在台账里；
> - **数字不得漂移**：关键值里的数字若在 §14.4 对应位置被改成别的值 → 断言变红。
>
> ⚠️ **改动 §14.4 的事实列时，必须同批改这份台账**（反之亦然）—— 否则自检立刻红。

**核实日期**：2026-10-22（全部条目同一轮核实）
**条目总数**：17 条 —— `OF-01`–`OF-14`（已抓到官方一手正文）+ `U-01`–`U-03`（未取到一手原文，已写明兜底）

---

## 已核实（抓到官方一手正文）

### OF-01 `wx.setStorage` 是异步接口，失败走 fail 回调
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/storage/wx.setStorage.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：参数表为 `success` / `fail` / `complete` 三回调；接口为**异步**写入，**不抛同步异常**，真失败在 `fail` 回调里返回。
- **PRD 落点**：表格行「localStorage.setItem 同步 try/catch 捕获配额异常」
- **关键值**：异步 API、fail 回调

### OF-02 存储配额：单 key 1MB / 总计 10MB
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/storage/wx.setStorage.html ；https://developers.weixin.qq.com/miniprogram/dev/api/storage/wx.setStorageSync.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：「单个 key 允许存储的最大数据长度为 1MB，所有数据存储上限为 10MB。」（`setStorage` 与 `setStorageSync` 同一措辞）；另注明开启 `encrypt` 时因数据膨胀 1.4 倍，降为单 key 0.7MB / 总计 7.1MB。
- **PRD 落点**：正文「统一走一个 saveAsync(db)」
- **关键值**：单 key ≤ 1MB、总存储 ≤ 10MB

### OF-03 `wx.setStorage` 现已支持 Promise 风格调用
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/storage/wx.setStorage.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：页面标题下标注「以 Promise 风格 调用：支持」。
- **PRD 落点**：正文「统一走一个 saveAsync(db)」
- **关键值**：Promise 风格

### OF-04 `tabBar.list` 最少 2 个、最多 5 个
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/reference/configuration/app.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：「list Array 是 tab 的列表，详见 list 属性说明，**最少 2 个、最多 5 个**」；正文另述「list 接受一个数组，**只能配置最少 2 个、最多 5 个** tab」。
- **PRD 落点**：表格行「原生 TabBar + 中间悬浮 +」
- **关键值**：2–5 项、最少 2 个、最多 5 个

### OF-05 初始页面 = `pages` 第一项；`entryPagePath` 是固定首页
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/reference/configuration/app.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：「未指定 entryPagePath 时，**数组的第一项代表小程序的初始页面（首页）**」；`entryPagePath` 说明为「指定小程序的默认启动路径（首页）……**如果不填，将默认为 pages 列表的第一项**」「**不支持带页面路径参数**」。
- **PRD 落点**：表格行「**今日总览架构：冷启动落总览 + 模块入口直达**（§4.4 / §5.9 / D-186）」（原「工具箱架构：冷启动直达默认工具 + 跨工具切换」行随 D-186/D-187 重写，落点指向 2026-11-03 同步）
- **关键值**：未指定 entryPagePath 时，数组的第一项代表小程序的初始页面

### OF-06 `wx.switchTab` 的路径后不能带参数
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/route/wx.switchTab.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：`url` 参数说明「需要跳转的 tabBar 页面的路径 (代码包路径)（需在 app.json 的 tabBar 字段定义的页面），**路径后不能带参数**」；功能描述为「跳转到 tabBar 页面，并关闭其他所有非 tabBar 页面」。
- **PRD 落点**：表格行「**今日总览架构：冷启动落总览 + 模块入口直达**（§4.4 / §5.9 / D-186）」（原「工具箱架构：冷启动直达默认工具 + 跨工具切换」行随 D-186/D-187 重写，落点指向 2026-11-03 同步）
- **关键值**：路径后不能带参数

### OF-07 `wx.showToast` 与 `wx.showLoading` 同时只能显示一个
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.showToast.html ；https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.showLoading.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：两个页面的「注意」段落均写明「wx.showLoading 和 wx.showToast **同时只能显示一个**」，并分别要求与 `wx.hideToast` / `wx.hideLoading` 配对使用。
- **PRD 落点**：表格行「自绘 toast（可叠加、可长文案）」
- **关键值**：同时只能显示一个

### OF-08 `wx.showToast` 的 title 长度上限
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.showToast.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：`icon` 为 `success` / `error` / `loading` 时「此时 title 文本**最多显示 7 个汉字长度**」；`icon:'none'` 时「不显示图标，此时 title 文本**最多可显示两行**」。
- **PRD 落点**：表格行「自绘 toast（可叠加、可长文案）」
- **关键值**：最多 7 个汉字、最多两行

### OF-09 `noConflict` 可取消 toast / loading 的互斥特性（基础库 2.22.1）
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.hideToast.html ；https://developers.weixin.qq.com/miniprogram/dev/api/ui/interaction/wx.hideLoading.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：`noConflict` boolean，默认 `false`，说明「目前 toast 和 loading 相关接口可以相互混用，**此参数可用于取消混用特性**」，最低版本 **2.22.1**。
- **PRD 落点**：表格行「自绘 toast（可叠加、可长文案）」
- **关键值**：noConflict、基础库 ≥ 2.22.1

### OF-10 采样率与编码码率必须按官方对应表取值，否则直接录音失败
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/media/recorder/RecorderManager.start.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：「采样率与编码码率限制：每种采样率有对应的编码码率范围有效值，**设置不合法的采样率或编码码率会导致录音失败**」；官方对应表 9 档：`8000` → `16000 ~ 48000`、`11025` → `16000 ~ 48000`、`12000` → `24000 ~ 64000`、`16000` → `24000 ~ 96000`、`22050` → `32000 ~ 128000`、`24000` → `32000 ~ 128000`、`32000` → `48000 ~ 192000`、`44100` → `64000 ~ 320000`、`48000` → `64000 ~ 320000`。官方默认 `sampleRate:8000` + `encodeBitRate:48000` 落在合法区间内。
- **PRD 落点**：表格行「**语音录音 / 识别**（原型用**模拟识别**，§5.2 F2.7）」
- **关键值**：sampleRate:8000、encodeBitRate:48000、会导致录音失败

### OF-11 录音格式、时长与音源/模式参数
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/media/recorder/RecorderManager.start.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：`format` 默认 `aac`，合法值 **mp3 / aac / wav / PCM**；`duration` 默认 `60000`，**最大值 600000（10 分钟）**；`numberOfChannels` 默认 `2`（合法值 1 / 2）；`audioSource` 含 `voice_recognition`「同 mic，适用于语音识别，**仅限 Android**」；`audioMode`（基础库 3.17.3）含 `voiceRecognition`「语音识别场景，启用噪声抑制和自动增益」，且「当 audioMode 与 audioSource 同时指定时，audioMode 生效」。
- **PRD 落点**：表格行「**语音录音 / 识别**（原型用**模拟识别**，§5.2 F2.7）」
- **关键值**：format:'aac'、最大 600000、voice_recognition、仅限 Android、voiceRecognition、基础库 3.17.3

### OF-12 `wx.getWindowInfo` 需基础库 2.20.1
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/base/system/wx.getWindowInfo.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：「基础库 **2.20.1** 开始支持，低版本需做兼容处理」；返回 `windowWidth` / `windowHeight` / `pixelRatio` / `safeArea` 等。
- **PRD 落点**：表格行「CSS `vh` / `vw`」
- **关键值**：基础库 ≥ 2.20.1

### OF-13 `wx.reportAnalytics` 自基础库 2.31.1 起停止维护
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/base/app/app-event/wx.reportAnalytics.html （**官方页现已 404 下线**）
- **核实日期**：2026-10-22
- **核实状态**：官方页已下线（镜像逐字一致）
- **官方口径**：原文「从基础库 **2.31.1** 开始，本接口停止维护，请使用 wx.reportEvent 代替」；`wx.reportMonitor` 同批停止维护。**⚠️ 官方页已下线，本条依据三个独立镜像逐字一致的引文**（见下）。
- **镜像来源**：https://www.cnblogs.com/AtlasLapetos/p/18630490 ；https://xbcit.com/docs/ki4i9m5at08e.html ；https://www.cnblogs.com/AtlasLapetos/p/18630482
- **PRD 落点**：表格行「`wx.reportAnalytics(name, payload)` try/catch」
- **关键值**：基础库 2.31.1、停止维护

### OF-14 录音管理器是全局唯一实例；`wx.startRecord` 已停止维护；录音授权 scope.record
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/api/media/recorder/wx.getRecorderManager.html ；https://developers.weixin.qq.com/miniprogram/dev/api/media/recorder/wx.startRecord.html ；https://developers.weixin.qq.com/miniprogram/dev/api/media/recorder/wx.stopRecord.html ；https://developers.weixin.qq.com/miniprogram/dev/api/open-api/authorize/wx.authorize.html
- **核实日期**：2026-10-22
- **核实状态**：一手正文
- **官方口径**：`wx.getRecorderManager()`「获取 **全局唯一** 的录音管理器 RecorderManager」（基础库 1.6.0）；`wx.startRecord` / `wx.stopRecord` 页面均写「从基础库 1.6.0 开始，**本接口停止维护，请使用 wx.getRecorderManager 代替**」；`wx.authorize` 的 `scope` 取 `scope.record`，且「用户授权：需要 scope.record」。
- **PRD 落点**：表格行「**语音录音 / 识别**（原型用**模拟识别**，§5.2 F2.7）」
- **关键值**：全局唯一、本接口停止维护、scope.record

---

## 待核实（未取到官方一手原文）

> 下面几条**没有**抓到官方正文（官方页 404，或该页正文由客户端渲染、本机只拿到空壳）。
> **如实标注状态，不假装已核实**；每条都写了**兜底措施** —— 即使官方口径与本条记录有出入，
> PRD 给出的实施做法也不会因此踩坑。

### U-01 `setData` 单次设置的数据不能超过 1024kB
- **官方文档**：https://developers.weixin.qq.com/miniprogram/dev/reference/api/Page.html （**正文由客户端渲染，本机只取到空壳**）
- **核实日期**：2026-10-22
- **核实状态**：未取到一手原文
- **口径来源**：三个独立镜像逐字一致引用官方 `Page.prototype.setData` 的注意事项「单次设置的数据不能超过 **1024kB**，请尽量避免一次设置过多的数据」。
- **PRD 落点**：表格行「`innerHTML = ...` 整页渲染」
- **关键值**：≤ 1024kB
- **兜底**：PRD 的可执行判据**比上限更严**（首屏 N=20、每片 N=20，**禁止一次性 setData 1000 条**）→ 即使上限口径有出入，也不会触发超限。

### U-02 小程序逻辑层没有浏览器 Web Crypto，但平台提供 `wx.getRandomValues`
- **官方文档**：未取到可引用的一手页面（2026-10-26 复测：官方路径 `https://developers.weixin.qq.com/miniprogram/dev/api/base/crypto/wx.getRandomValues.html` → HTTP 404；同站 `wx.setStorage` 页正常 200 → **不是抓取工具的问题**，是该页由客户端渲染 / 路径已变）
- **核实日期**：2026-10-26
- **核实状态**：未取到一手原文
- **口径来源**：三个**互相独立**的来源逐字抄录了同一段官方页面内容 —— ① 腾讯云 intl 文档（腾讯自家产品文档）：「wx.getRandomValues(Object object) … Gets cryptographically secure random numbers」；② 官方文档的第三方镜像：「基础库 2.15.0 开始支持…功能描述：获取密码学安全随机数」；③ 第三方小程序平台（FinClip）的同族接口 `ft.getRandomValues`（同一套 wx.* 运行时）。⚠️ **小程序确实没有浏览器那个 `crypto.getRandomValues`**（A5 反向断言守着「miniprogram/ 里不得出现 crypto.getRandomValues」）→ 两者**不矛盾**：**没有浏览器 Web Crypto ≠ 没有密码学随机数**。
- **PRD 落点**：表格行「`crypto.getRandomValues`」
- **关键值**：无浏览器 Web Crypto、wx.getRandomValues（基础库 ≥ 2.15.0）
- **兜底**：该行只用于生成 `device_id`（去重标识、**非安全令牌**）→ 改用 `Math.random()` **不产生安全风险**；如需密码学强度，平台有 `wx.getRandomValues`（密码学安全随机数，基础库 ≥ 2.15.0；本项目兼容线 ≥ 2.32.3 → 可用），不必改走服务端；接口失败时回落 `Math.random()`。

### U-03 `Intl` 在 iOS 侧支持历史上不完整
- **官方文档**：未取到可引用的一手页面
- **核实日期**：2026-10-22
- **核实状态**：未取到一手原文
- **口径来源**：社区实测记录（iOS 端 `Intl` 表现与 Android 不一致）。
- **PRD 落点**：表格行「`new Date().toLocaleString("zh-CN", {...})`」
- **关键值**：Intl
- **兜底**：PRD 已要求**手写格式化函数**（自己拼 `MM-DD HH:mm`）+ **真机逐机型实测** → 不依赖 `Intl` 的任何实现细节。
