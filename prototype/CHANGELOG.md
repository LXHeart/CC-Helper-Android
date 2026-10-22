# CHANGELOG — 原型变更记录

> 记录**展示型原型**（`prototype/index.html`）的实质变更。
> 纯视觉调整只记在这里；**业务变更**必须同时回写需求文档（见 [../docs/CHANGELOG.md](../docs/CHANGELOG.md)）。

---

## v1.2（2026-10-22）· 语音录入（示例 → 录音 → 识别 → 回填）

> 对应需求：[PRD §5.2 F2.7 / DoD 71–78](../docs/PRD.md)、[ADR-002](../docs/decisions/ADR-002-语音录入的服务端边界.md)

### 新增

| 项 | 说明 |
|---|---|
| **语音入口**（添加页） | 「🎤 语音录入（可选）」次级入口（`.voiceentry`，热区 44px） |
| **示例浮层** | **硬前置**：进入录音态前必须先展示「示例句 + 三条语法要点 + ▶ 播放示例 + 开始录音 + 跳过示例」 |
| **录音态 / 识别态 / 结果态** | 计时 + 波形动效（30 秒上限）→ 「识别中…」→ 「听到：……」+ 填入结果 |
| `parseVoiceText(text)` | **纯函数**规则解析器：名称 / 生产日期 / 保质期 / 开封日期 / 开封后期限；**抽不准就留空，不猜** |
| `cnToNum(s)` / `isoFromCn(y,m,d)` | **中文数字**解析（ASR 实测会把「2026-10-01」转成「二零二六年十月一日」→ 不支持就永远解析不出日期） |
| `applyVoiceToForm(f, parsed)` | **只填空字段**回填；已手填的不覆盖；填入的标「来自语音」 |
| `voiceApplyRecognition(text)` | 识别完成后的「解析 → 回填 → 上报」独立函数（自检可**同步**调用） |
| 状态机与闸门 | `UI.voice.stage`（example / recording / recognizing / done）；`voiceStartRecording()` 里有**结构闸门**：没展示过示例就不许录音 |
| 3 个埋点事件 | `voice_example_view` / `voice_record`（带 `skipped_example`）/ `voice_result`（只报 `text_len` 长度 + `result` 枚举） |
| 样式 | `.voiceentry` / `.voicecard` / `.voicepts` / `.voiceheard` / `.fromvoice` / `.voicetimer` / `.voicehint` / `.wave` / `.m-play` |
| `ICON.mic` | 麦克风图标 |

### 修改

| 项 | 说明 |
|---|---|
| `blankForm()` | 新增 `fromVoice:{}`（记录哪些字段是语音填的 → 界面标「来自语音」） |
| `renderAdd()` | 加语音入口 + 5 处「来自语音」标记 |
| `go()` | 离开添加页时清掉语音状态（`voiceReset()`） |
| `window.__APP__` | 导出 `parseVoiceText` / `cnToNum` / `isoFromCn` / `applyVoiceToForm` / 语音状态机函数 |

### 说明

- 原型里是**模拟识别**：用的是 §14.6 实测拿到的**真实 ASR 转写**样本（含中文数字）。
  小程序端换成「录音 → 云函数 → MiniMax ASR」，**示例句与解析规则不变**（PRD §14.4）。
- 原型**不含任何密钥**（DoD 77 的扫描断言守着）；真密钥只在本机 `config/minimax.local.json`（已 gitignore）。

---

## v1.1（2026-10-22）· 工具箱页 + 默认工具 + 冷启动落点

> 对应需求：[PRD §4.4 / §5.8 / DoD 66–70](../docs/PRD.md)、[ADR-001](../docs/decisions/ADR-001-工具箱导航层级.md)

### 新增

| 项 | 说明 |
|---|---|
| **工具箱页**（`UI.page === "tools"`） | 项目的外层壳：列出全部内置工具 + 每个卡片上的「设为默认 / 当前默认 + 取消默认」 |
| **工具注册表** `TOOLS` | 内置常量（不进存储 / 不进导出 / 不上报）：保质期管家（已上线）、记账（占位）、倒计时（占位） |
| `resolveDefaultTool(id)` | **容错解析**：值不存在 / 指向占位工具 → 一律按「未设默认」处理 |
| `applyLanding()` | **冷启动落点**：有默认工具 → 直接进该工具；否则 → 工具箱页 |
| `enterExpiryTool()` | 冷启动直达与「从工具箱点进来」走**同一条**路径（提醒扫描 + 聚合提示 + `home_view` 上报） |
| 工具箱页样式 | `.toolshead` / `.toollist` / `.toolcard` / `.toolicon` / `.toolbadge` / `.toolactions` / `.tooldf` / `.toolclear` |
| 两个图标 | `ICON.wallet`（记账）、`ICON.hourglass`（倒计时） |

### 修改

| 位置 | 改了什么 | 为什么 |
|---|---|---|
| `load()` 正常路径 | 根对象新增第 12 键 `defaultTool`（过容错解析） | §7.5「根对象恒为 12 键」 |
| `load()` 重置路径 | `fresh` 显式带 `defaultTool: null` | 缺键 = 静默复位（DoD 58） |
| `DEFAULTS` | 新增 `defaultTool: null` | 默认值 |
| 启动序列 | 改为 `applyLanding()` 分流：工具箱页**不上报 `home_view`、不弹保质期管家的提醒** | §5.8 F8.5：工具箱页不该替另一个工具说话 |
| `render()` | 新增 `tools` 分支 | 路由 |
| `renderHome()` 品牌区 | **新增返回按钮**（`data-act="back"`） | 工具首页的上一层是工具箱页 —— 没有它，用户在工具里出不去（DoD 69②） |
| `handleAction("back")` | 工具首页的返回从「回首页」改为「**回工具箱**」 | 同上 |
| `handleAction` | 新增 `open-tool` / `set-default` / `clear-default` 三个动作 | §5.8 F8.2 / F8.3 |
| `syncState()` | 新增 `b.dataset.uiDefaultTool` | 自动化测试可观测 |
| `reload()` 测试缝 | 改为「load + **应用冷启动落点** + render」 | 让它成为**忠实的**冷启动模拟 |

### 关键实现口径

1. **占位工具不可点**：占位工具的卡片上**不渲染** `data-act="open-tool"`，也没有「设为默认」按钮；
   `open-tool` / `set-default` 两个动作里**另有防御性判断**（防「绕过界面直接调接口」）。
2. **默认工具必须落盘**：`set-default` 走 `save(DB)`，写盘失败由 `save()` 提示「保存失败，请重试」并**不改界面状态**。
3. **系统不自动设默认**：进入某工具**不会**把它设成默认 —— 「进入过」≠「默认工具」。
4. **提醒扫描只在进入工具时做**：工具箱页不属于任何工具，在那儿弹「N 件物品即将到期」是替另一个工具说话。

### 验收

| 闸 | 结果 |
|---|---|
| 自检 | ✅ **179 / 179**（新增 5 条：DoD 66–70） |
| 变异 | ✅ **103 条全抓 / 漏网 0**（新增 6 条：M98–M103，另修 M90 锚点） |
| 对账 | ✅ **0 阻塞**（DoD 70 条 / 断言块 174 条 / 运行时断言 179 条 / 原型导出 API 68 个） |
