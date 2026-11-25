# ADJUDICATION-b8 · 批 8 交付门独立裁决

- 席位：`adjudicator-b8`（独立裁决；不采信 QA / 主理人结论，不修业务代码）
- 日期：2026-11-25
- 项目根：`/Users/LXH/claude/CC-Helper-Android`
- 输入：`docs/android/WORKING-CONTEXT.md`（A-C01 批 8 段）；`docs/testing/cycles/2026-11-25-batch8/`（TEST-PLAN / RESULTS / AC-MATRIX / REAL-DEVICE-MATRIX / API-LEVEL-PLAN / evidence）；`docs/development/handoffs/2026-11-25-batch8/`（DISPATCH / DELIVERY / REVIEW / README）；`docs/testing/defects/` D-B7-02/03、D-B8-01/02；`cc_helper_app/lib` 与 `test` 抽查。
- 边界：业务/测试/证据只读；只写本文件；未改业务代码/测试/其他 docs；未 commit；未碰设备；未再委派；未跑全量 `flutter test`。实际执行的只读核查：最终 APK `sha256`/`aapt2`/`badging`、`adb devices`、`/tmp/b8_*`、evidence `sk-` 扫描、5 张图目验（`27`/`29`/`39`/`57`/`58`）。
- **裁决：REVISE（限定范围；不是产品失败回流）。**

---

## 一、裁决摘要

| 事项 | 独立裁决 | 关键依据 |
| --- | --- | --- |
| D-B7-02 数据中心陈旧计数（P2） | **关闭（PASS）** | 代码 `change_signal.dart`/`data_center_controller.dart`；`REVIEW-correct-b8` §1~§4；`REVIEW-testing-b8` §十二 P2-1 closed；设备 `27/32/33/34/35/49/54/58` |
| D-B7-03 分享取消文案（P3） | **关闭（PASS）** | 三态映射 `settings_models.dart`；`REVIEW-correct-b8` §6；设备 `29`（中性灰 + 非告警色）、`30`（成功态）；失败路径仍仅逻辑级 |
| D-B8-01 流式空工具名（P2） | **正常路径关闭（PASS）**；最终构建复验表述**需补证** | 修复 + correct 0 阻断 + testing 5/5 变异红；B-修1 设备复验有执行文本；B-修2 未重跑 kit（delta 仅 storage）。P3×4 + 需补证×3 登记 |
| D-B8-02 清空全部偏好重置（P2） | **正常路径关闭**；写失败分支 AC 子句**未满足**（P3 残余） | 两席复核 + 补测 + 最终构建 `57/58/59/60`；残余由 `REVIEW-testing-prefs` §10.5 与缺陷文件登记；主理人内部“裁定接受”不能替代用户风险接受 |
| 92 AC 统计 | **自洽**：31+3+0+36+13+1+8=92；分域逐行相加均闭合 | `AC-MATRIX` §1、`RESULTS` §七.2；本席逐行复核 |
| 36 AC NOT-RUN / 8 语音 BLOCKED / PRO-AC-11 NOT-VERIFIED | **如实登记**；AC-MATRIX 未把未执行写成 PASS | `AC-MATRIX` §2~§5、§9；`RESULTS` §七.1/§七.3 |
| 交付 README 与 RESULTS | **仍有矛盾，未完全修正** | 见 §六；至少 5 项 QA §7.5 残留 + 本席新增 3 项 |
| 产品级未闭 P1/P2 | **0 项** | 三审 0 阻断；kit P2 已修并复核；data-testing P2-1 已闭；parser/prefs 正常路径已闭 |
| 交付门 | **不通过完整本期；需补测后重判** | 36/92（39%）必需 AC 未执行，核心工具主链未在最终构建复跑；交付 README 有过度陈述 |

**一句话结论**：修复与审查链路本身质量较高，两个新 P2 的正常路径均成立，两个旧缺陷可关；但交付门不能以“92 AC 已核销”或“最终构建已复验”收口。缺口是**可执行的补测与交付材料修正**，不是产品失败。

---

## 二、两个新 P2 是否真闭

### 2.1 D-B8-01（parser：name/id 分片 → 空工具名）

**根因与修复：成立。**

- 根因两条路径均被代码级堵住：①解析器按 `index` 记忆 name、补发 `ToolCallName`；②队列对重复 `ToolCallStart` 改为合并，不再整条替换抹名/清参数。见 `REVIEW-correct-parser-b8.md` §1~§3，`DELIVERY-parser-b8.md` §三。
- 修复面 3 文件冻结 diff `1584df62…`；新增 12 条用例（解析器 6 + 队列 3 + e2e 3），`REVIEW-testing-parser-b8.md` 逐条核过真实性，M1~M4 + 台账外探针 P1 **5/5 变异红、还原 0 残留**。
- 正确性复核 `REVIEW-correct-parser-b8.md`：**PASS，0 阻断**（P3×4 / 需补证×3）。
- 测试有效性复核 `REVIEW-testing-parser-b8.md`：**PASS，无阻断**（F1~F4 为 P3 覆盖缺口）。

**设备复验：部分成立，表述需补证。**

- 缺陷要求“重建 release 后在同一 AVD 重跑 lunar 正常/表外两句”；该要求在 **B-修1 `e06669d1…`** 上完成：`RESULTS.md` TC-B8-kit 行记录 lunar 2026-11-22 首问成功、2026-02-30 如实失败、无空名失败卡。**无截图**，仅为执行文本。
- 最终构建 **B-修2 `b619d118…` 未重跑 kit**：`RESULTS.md` §一 TC-B8-kit 行、§七.4 均明确写“B-修2 未重跑 kit（delta 仅 storage）”。按 quality“修复版本变化只重验受影响范围并保留无影响依据”，parser 路径未受 storage delta 影响，**B-修1 证据可以继承**；因此 D-B8-01 的正常路径关闭成立。
- 但 `README.md` §四写“D-B8-01 … 最终构建 kit 两句复验”，`WORKING-CONTEXT.md` 第 44 行写“kit 正常/表外两句在最终构建稳定通过”，均与 `RESULTS.md` 矛盾。**这两句是交付报告的过度陈述，需改为“B-修1 复验 + B-修2 仅 storage delta，按无影响采信”，或补 B-修2 的实际 kit 证据。**
- 证据 `39-tc-kit-lunar-ok.png` 是 **B-初** 的成功卡（05:43），不是修复后图；`38` 是 kinship 正反查，文件名含 `lunar-invalid` 易误读。修复后无截图，属 P3 证据缺口。

**残余（均 P3，不构成 P2，但应继承）**：

1. `REVIEW-correct-parser-b8.md` P3：`_buildCalls` 不校验/过滤空 `toolId`；若网关在 id 之前下发 arguments，`knownCallId ?? ''` 仍会建空名轨迹，理论可复现同款空名失败卡。属既有路径、非本次回归，且不在缺陷要求的三种分片序内，但应作为下一批 parser 加固项。
2. 多 `index` 隔离无专测（F1）；e2e 对 M4 单独变异不敏感（F2）；重复分片守卫无用例（F3）；重复 id 用例锁 `starts.length==2`（F4）。
3. `dio_llm_client.dart:8` 仍写“契约不改”的陈旧注释（P3 文档）。

**裁决：D-B8-01 正常路径闭合，可关闭；最终构建复验的交付表述需补证/更正，不据此否定修复。**

### 2.2 D-B8-02（prefs：清空全部后冷启动重置偏好）

**根因与修复：成立。**

- 根因：`clearSlots` 删除 prefs 影子，`_finishCleared` 未重写；冷启动 `_loadNow` 在 main/prefs 均 absent 时回落默认（threshold 7、新 deviceId）。`REVIEW-correct-prefs-b8.md` §1 逐行核对成立。
- 修复：`_finishCleared` 在同一写队列临界区内、`setDB(cleared)` 之后重写 prefs 影子；`_writePrefs` 返回 `bool`，写失败不谎报清空失败，只 `lastWarn` 留痕。`REVIEW-correct-prefs-b8.md` §2 判定落点、顺序、失败语义、不变量均成立；`REVIEW-testing-prefs-b8.md` 轮次 2 确认主 J12 覆盖“影子存在→删→重写→新 service load”，M1/M4/M5 变异必红。
- 补测：3 条（影子存在/缺失/写失败）+ 5 处跨层期望同步；`clear_journal_test.dart` 25/25 绿（测试席定向复跑）。全量 680 为交付席自测，测试席未重跑。
- 最终构建复验：`b619d118…` 上阈值 30→清空→force-stop 冷启动→仍 30、deviceId 不变、四域 0/0/0/0、AI 行未配置、密钥文件消失、对话 1665 B 保留（`57/58/59/60`）。本席目验 `57`（阈值 30 天）与 `58`（0/0/0/0）成立，`60` 的 prefs 回读为 `threshold:30`、`deviceId:d-08f7712c`。

**残余限制：登记是恰当的，但不能写成“全满足”。**

- 缺陷要求第 1 条含“失败不得谎报清空失败，但**重载后不得丢偏好**”。当前实现：影子写失败时仍 `ok=true / status='cleared'`、数据确实清掉、`lastWarn` 留痕，但影子未写成 → 下次冷启动**必然回落默认**（阈值 30→7、deviceId 重生）。`REVIEW-testing-prefs-b8.md` §10.5 明确写“AC 该子句**不满足**”；补测只断言“不谎报 + 留痕 + 影子确实没写成 + 重载不崩”，**没有把回落默认断言为通过**。这是恰当的登记，不是掩盖。
- `RESULTS.md` §四、`AC-MATRIX` §9.2、`README.md` §五.3 均登记了该残余；缺陷文件也写明“P3 主理人裁定接受”。登记质量合格。
- **但“主理人裁定接受”不是用户风险接受**。quality 要求非必需低风险遗留由**用户明确接受**并写风险接受范围；主理人内部裁定不能替代。若以条件 PASS 收口，必须由用户书面接受“影子写失败时偏好会回落默认”；若不接受，需实现失败重试/保险副本并补“失败→重载仍保留”用例，再走定向复核。
- 设备复验只显式证明了 threshold 30 与 deviceId 不变；notify/dnd/analytics/continuousMode 四项在设备上恰为默认值（`60`：true/false/true/true），设备侧**不能区分“保留”与“回落默认”**。这四项由 J12 夹具级逐值覆盖（六项全非默认），代码路径也一次写六项；作为正常路径关闭可接受，但设备证据应注明“四项布尔由 J12 覆盖，设备仅证 threshold/deviceId”。

**裁决：D-B8-02 正常路径闭合；写失败分支未满足缺陷 AC 子句，属 P3 残余，需用户接受或修实现后重判。不能写成“D-B8-02 全满足/92 AC 全验”。**

---

## 三、两个旧缺陷 D-B7-02 / D-B7-03

### 3.1 D-B7-02（P2 数据中心进程内陈旧计数）

- 代码：`change_signal.dart` 成功才发、域内精准、临界段之外；`data_center_controller.dart` 分域 revision/计数；`REVIEW-correct-b8.md` §1~§4 PASS；`REVIEW-testing-b8.md` §十二 P2-1 **closed**（R10/R11/R12 + M6/M7/M8 实测；R12 假绿子断言也已在第二轮修正）。
- 设备：`27` 写后 205→206、其余域 6/4/2 不变；`32/33/34/35` 四域逐清即时归零；`49` 清空全部取消后 7/205/4/2 不变；`54/58` 清空全部 0/0/0/0；`31` 清空账目取消不变。证据与代码语义一致。
- 残余：`REVIEW-correct-b8.md` P3-3 域级失败修复后单域计数可能缓存 failed，但今日无用户可达重试入口；非本批回归。P3-1 列表/单位 watcher 等已登记。**不阻断关闭。**

**裁决：关闭。**

### 3.2 D-B7-03（P3 分享取消文案不实）

- 代码：`settings_models.dart` 三态（成功/取消中性/失败告警）+ `settings_page.dart`；`REVIEW-correct-b8.md` §6 PASS，`REVIEW-testing-b8.md` 5/5 变异红。
- 设备：`29` 目验中性灰“已取消分享。备份已生成，可随时再试。”与红色危险行区分；`30` 成功态“已调起系统分享”。`28` 剪贴板反馈、SAF 44044 B 落盘。
- 残余：分享“失败/不可用”路径无设备故障注入，仅 `export_channels_test` 逻辑级；`REAL-DEVICE-MATRIX` `NR-D12` 移交。按缺陷 P3 与证据边界，**关闭成立，但不得写成失败路径设备 PASS。**

**裁决：关闭。**

---

## 四、92 AC 去向与统计

### 4.1 分母与统计自洽

- 权威分母：CHAT 34 + TOOL 25 + AUX 18 + PRO 15 = **92**。本席按需求文档去重核对（交叉引用不算新增 AC），与 `AC-MATRIX.md` 一致。
- 统计：31 PASS + 3 部分 + 0 FAIL + 36 NOT-RUN + 13 有效历史采信 + 1 NOT-VERIFIED + 8 BLOCKED = **92**。
- 分域：CHAT 11+1+0+11+3+0+8=34；TOOL 3+0+0+18+4+0+0=25；AUX 12+1+0+5+0+0+0=18；PRO 5+1+0+2+6+1+0=15。**逐行闭合，无算术错误。**
- `FAIL 终态 0` 的写法成立，但必须保留历史：B-修1 上 TC-102 偏好跨重启确实 FAIL（`56`、D-B8-02），修复后最终构建 PASS。`RESULTS` §七.2 已如实写，不是掩盖。

### 4.2 NOT-RUN / BLOCKED 是否如实

- **36 NOT-RUN 的根因是 12 个 TC 未执行**：204、205、206、207、208A、208B、209、210、212B、215、216、220，加 TC-211④（对话清账）。`RESULTS.md` §七.1/§七.3 与 `AC-MATRIX` §9.3 逐条对应；本席抽查 CHAT/TOOL/AUX/PRO 行，未见“未执行写 PASS”。
- **8 条语音 BLOCKED**：CHAT-AC-22/23/24/29/30/32/33/34；`REAL-DEVICE-MATRIX` `NR-D1` 主、`NR-D2`/`NR-D3` 权限面；AVD 无真实麦克风通道，未以 widget 测试冒充设备 PASS。
- **PRO-AC-11 NOT-VERIFIED**：完整 7 天观察未做；批 6 的 2~3 天加速代理未被写成 7 天。
- **其它 BLOCKED**：TC-302 帧量化（gfxinfo 对 Flutter 0 帧）；TC-219② 复制内容（MCP 剪贴板读取为空）；TC-103③ 存储只读故障注入（窗口不可控）。`RESULTS` §三已登记，未冒充 PASS。
- **视觉/证据缺口**：TC-212A/217A/219 无截图；TC-217A 的“logcat 零声学请求”不被 `b8-logcat.log`（5 行、4 条 Impeller）支撑；TC-212A 的掩码/清除只有执行记录。QA 标 PASS（证据缺口 P3），本席接受为**行为/状态 PASS + 目验待补**，不签为 L1 视觉通过。若交付要求 L1，这两项应改记“部分/目验待补”。

### 4.3 最终构建 `b619d118…` 的绑定

- `RESULTS.md` §〇 三行构建表清楚：B-初 `fbcab9d6…`（多数 TC）；B-修1 `e06669d1…`（parser 修复后 kit、TC-102 首轮）；B-修2 `b619d118…`（最终：TC-102 复验、性能、终态）。
- 本席只读核查：`cc_helper_app/build/app/outputs/flutter-apk/app-release.apk` 当前 sha256 = `b619d11811b181c2827952466998d3539ebd8bebb125e34dac56d8bf5c8afa89`；`aapt2 dump resources | grep -c "drawable/ic_notification"` = **1**；badging package=`com.cchelper.app`、versionName=`0.1.0`、minSdk 26、targetSdk 36。最终构建的 aapt2 门禁在**产物上成立**。
- 绑定缺口：`57/58/59` 截图本身不含构建 sha；`60-wave4-restore.txt` 不含 sha；只有 `perf-coldstart-final.txt`/`perf-meminfo-final.txt`/`perf-anr-check.txt` 内嵌 `b619d118…`。按时间序列（APK 09:05、TC-102 09:08、性能 09:09~09:10、还原 09:11）可绑定，但**不是逐图四元组**；建议在 TC-102 证据行补构建 sha/设备/时点。
- **B-修2 的 kit 复验绑定不成立**：见 §2.1；README/WC 的“最终构建 kit 两句通过”无证据，必须更正或补证。

---

## 五、QA 建议评估

### 5.1 QA 的 REVISE 是否合理

**合理，且比“条件 PASS”更符合本交付门的性质。**

- QA 的核心事实判断正确：无未闭 P1/P2；D-B7-02/03 关闭；D-B8-01 在 B-修1 复验、D-B8-02 在 B-修2 复验；680/analyze/守卫为交付席自测；36/92 AC 为 NOT-RUN；工具主链与 parser 修复同路径、最终构建未复跑。这些与本席独立核查一致。
- QA 的“REVISE（补测后重判；不是产品失败回流）”准确：缺口是覆盖与证据，不是已证实的产品失败。
- QA 的“条件 PASS 需书面接受 36 AC NOT-RUN + 8 语音 BLOCKED + PRO-AC-11 NOT-VERIFIED”可作为**用户主动缩小范围**的备选，但**不应由团队自行降级**。36 条是本期分母内的必需 AC，不是“非必需低风险遗留”；quality 明确“必需条件不能被风险接受替代”。本席不建议以条件 PASS 替代补测。
- QA 的“最小补测集”方向正确；本席在其上补充交付材料与构建绑定修正（见 §八）。

### 5.2 QA §7.5 七条：主理人是否已修正

**未完成；现行 README/WC 仍有矛盾。** 逐条核对：

| QA §7.5 | 现状 | 裁决 |
| --- | --- | --- |
| 1. `00-tc004-seed.txt` 未落盘 | 仍缺失；`00-tc004-data-counts.png` 在档，造数方法只在执行记录 | **未修正**（P3 证据） |
| 2. 212A/217A/219 无截图；217A logcat 不支撑负向断言 | 仍无截图；`b8-logcat.log` 仅 5 行（4 条 Impeller） | **未修正**（P3 证据） |
| 3. TC-B8-kit 行引用 §七 57~59 有误 | 现行 `RESULTS` kit 行已改为 `38/39` 初轮 + 修复后文本采信；但 `README` §四仍写 `39/57` 区证据 | **部分修正**；README 仍错 |
| 4. TC-B8-102 行把 B-修1 写成“最终构建” | 现行 `RESULTS` 行内加了“按 §〇 修正为 B-修1→B-修2”的注，但原措辞仍在 | **部分修正**（注记可读，但不清爽） |
| 5. README 212B 状态/12 TC 括注 | QA 的描述与现行 README 不完全对应（§三 的未执行段已列 212B）；但 §五.1 仍写“12 个 TC”却只列 11 个（漏 212B），问题未完全消除 | **部分修正**；§五仍有缺口 |
| 6. `38-tc-kit-lunar-invalid-kinship.png` 文件名误导 | 文件名未改；画面实为 kinship 正反查 | **未修正**（P3 命名） |
| 7. TC-214/218 等 B-初 证据按局部 delta 采信 | `RESULTS`/`AC-MATRIX` 已写；但 README §四/ WC 第 44 行仍称“最终构建 kit 复验” | **未修正**（过度陈述） |

**本席新增的交付报告矛盾（QA 未列）**：

1. `README.md` §三 写“TC-219 … 菜单与卡片展开**已验**”；`RESULTS.md` §七.1 明确“③④ 未执行”，§一写“卡片展开控件可见，但未及点击”。**这是把未执行写成已验。**
2. `README.md` §三 把 TC-103 列入 PASS，但 `RESULTS.md` §七.1 是“PASS（①②）/ BLOCKED（③）”；README 的“BLOCKED/未执行”段也未列 103③。**这是漏项与过度概括。**
3. `README.md` §四 D-B8-01 证据写“`39`/`57` 区证据”；`57` 是 TC-102 prefs 证据，不是 kit/parser 证据。**证据指向错误。**
4. `README.md` §五.4 写“卡片不随冷启动持久…展开窗口只在同进程——设计现状”，与 §三“卡片展开已验”自相矛盾。
5. `WORKING-CONTEXT.md` 第 44 行“kit 正常/表外两句在最终构建稳定通过”与 `RESULTS.md` “B-修2 未重跑 kit”矛盾。

**结论：QA §7.5 的 7 条只有 2 条（3、4）得到部分处理，其余未修正；并新增 3 项以上交付报告过度陈述。交付报告在修正前不能作为关账依据。**

### 5.3 是否存在产品级未闭 P1/P2

**没有。**

- 三审：security 0 阻断（S4×1/S5×2 登记）；correct 0 阻断（P3×10）；testing 的 P2-1 已由补测关闭；kit 正确性 P2（节气口径）已修并 `REVIEW-correct-kit` §5 复核 PASS；kit 测试有效性 REVISE 的 R1/R2/R3 已由 `REVIEW-testing-kit` §十闭合。
- 缺陷：D-B7-02/03 关闭；D-B8-01 正常路径关闭；D-B8-02 正常路径关闭、写失败分支 P3 残余。
- 剩余 P3：prefs 写失败回落；parser 空 toolId 兜底/多 index/args-before-id；kit“下一个节气”标签值重复；Markdown `**` 原样显示；未知工具失败卡空名占位；空历史欢迎语条件式提示。均非 P1/P2，不阻断交付，但应继承到下一批。

---

## 六、交付材料核验

| 项 | 核验结果 | 裁决 |
| --- | --- | --- |
| 680 测试绿 | 交付席 `DELIVERY-parser`/`DELIVERY-prefs`/`README` 自测；算术 607→625→665→677→680 自洽；无全量日志归档；测试席/QA 明确未重跑全量 | **自测成立但未独立背书**（P3 证据） |
| `flutter analyze` 0 | 交付席自测；`REVIEW-correct-b8`/`REVIEW-testing-prefs`/`REVIEW-testing-parser` 均明确未复核；无日志归档 | **自测成立但未独立背书**（P3 证据） |
| 守卫双绿（tokens 71×2、裸色 0） | `DELIVERY-kit` §五有记录；最终 README 声明；无 evidence 日志 | **自测成立但未归档**（P3 证据） |
| aapt2 图标门禁 | 初始构建 `00-tc002-build.txt` 有 `ic_notification=1`；最终构建的 aapt2 输出未归档；本席对最终 APK 独立复跑得 **1**，badging 正确 | **最终产物成立；证据需归档** |
| 性能 | `perf-coldstart-final.txt` 696/566/680 ms（中位 680）；`perf-meminfo-final.txt` TOTAL PSS 90,796 KB≈88.7 MB；`perf-anr-check.txt` app-specific ANR/FATAL=0（4 条 FATAL 属 uiautomator）；`perf-gfxinfo.txt` 0 帧 → TC-302 BLOCKED | **证据在档；但存在需登记的口径问题**（见下） |
| 终态还原 | `60-wave4-restore.txt`：auto_time=1、POST granted、exact alarm 未授权、RECORD_AUDIO 未授权、通知 0、数据 0/0/0/0、prefs threshold 30、对话 1665 B、Gboard 清除、SAF 删除、unroot；当前 `adb devices` 无设备（AVD 已关）；`/tmp/b8_*` 不存在 | **成立**；`60` 未记录 qemu kill，但当前状态佐证 |
| 敏感件清理 | evidence `sk-` 扫描 0；`/tmp/b8_*` 不存在；`60` 显示 `_aikey` 不在 app data；Gboard/SAF 清理 | **成立**；`60` 未显式列 `/tmp` 删除，当前状态佐证 |
| 证据完整性 | 缺 `00-tc001-avd-online.png`、`00-tc002-installed.png`、`00-tc003-time.txt`、`00-tc003-system-dark.png`、`00-tc004-seed.txt`、`00-tc004-key-mask.png`、`23-tc201-briefing-empty.png`；212A/217A/219 无截图；kit 修复后无截图；最终构建 gate 日志未归档 | **P3 证据缺口，需补/更正** |

**性能需登记的口径问题**：

- 批 1 基线是 **profile** 3203 ms；B-初 release 中位 **436 ms**；最终 B-修2 release 中位 **680 ms**。`RESULTS.md` §五写“无 >30% 劣化迹象（release 明显低于 profile 基线）”，这是**对 profile 基线**成立；但同一 release 口径下，最终构建比 B-初 **高约 56%**（680/436），且最终构建数据已空，理论上不应更慢。三次数值 696/566/680 方差较大，可能是设备负载/热状态，但材料没有给出复核。
- AD-015 的“>30% 劣化”若只对 profile 基线，则 680 ms 仍远低于 3203 ms；按现行口径不判 FAIL。但交付报告不应把“无劣化”写成无保留结论；应登记为 **P3 性能观察**，建议在干净启动/无并发进程下复测 3 次，或明确写“仅对 profile 基线，release-to-release +56% 未解释”。
- PSS 由 106.5 MB 降至 88.7 MB，无 OOM/被杀；这一面正常。
- TC-302 的 janky%/p99 量化不可得（gfxinfo 对 Flutter 0 帧），保留 BLOCKED；AUX-AC-08 只能维持定性“无明显卡顿到不可用”，不能写“性能全达标”。

---

## 七、构建绑定与证据链

| 构建 | sha256 | 用途 | 证据强度 |
| --- | --- | --- | --- |
| B-初 | `fbcab9d610f2eeff687c5bb65a30ddcc4f663c4da3292d087601c15789d9b8b8` | D-B7-02/03 + kit 首轮；多数 TC/性能 | `00-tc002-build.txt` 绑定；多数图为执行序列 + RESULTS 文本 |
| B-修1 | `e06669d1c3ff81cf2455fd1beeb2bf0f9ae130ac04f2a148f5eaa6e4a9d06a9c` | D-B8-01 后 kit 正常/表外、TC-102 首轮（暴露 D-B8-02） | 无截图；执行文本；parser 两席复核 + 12 测试 |
| B-修2 | `b619d11811b181c2827952466998d3539ebd8bebb125e34dac56d8bf5c8afa89` | 最终：TC-102 复验、性能、终态 | `perf-*-final.txt` 内嵌 sha；本席复跑 APK sha/aapt2/badging 成立；TC-102 图为 session 级绑定 |

- **最终 APK 独立核查**：`sha256` 匹配 `b619d118…`；`aapt2 dump resources` 的 `drawable/ic_notification` 计数 = 1；badging 为 package `com.cchelper.app`、versionName `0.1.0`、minSdk 26、targetSdk 36。
- **绑定不足**：`57/58/59` 无逐图 sha/设备/时点元数据；`60` 无 sha。建议在 RESULTS 的 TC-102 行补“构建 sha + emulator-5554 + 09:08”并在证据文件名/旁注中绑定；不必重拍，但交付材料应可追溯。
- **B-修2 kit 复验**：无证据；README/WC 的“最终构建 kit 通过”必须改为 B-修1 或补 B-修2 实跑。按 delta 论证（B-修2 仅 storage clearAll），parser 路径可继承 B-修1；但这是“无影响采信”，不是“最终构建复验”。

---

## 八、独立结论、适用范围与最小返工

### 8.1 结论

**REVISE（限定范围；非产品失败回流）。**

理由：

1. **36/92 必需 AC 为 NOT-RUN**，集中在 Wave2-B/C：记账主链、删除确认门/多候选、物品建议/删除、待办完成/撤销、体重/BMI、断网/排队/规则模式、设置行、简报非空、数据中心损坏态、清账工具、时间哨兵。其中工具主链与 D-B8-01 parser 修复同路径，最终构建未复跑；不能用历史证据/680 测试替代交付门实测。
2. **交付 README/WC 仍有过度陈述和自相矛盾**：TC-219“卡片展开已验”实为未执行；D-B8-01“最终构建 kit 两句复验”实为 B-修1；TC-103 PASS 未标 ③ BLOCKED；§五 12 TC 列表漏 212B；`57` 被当作 kit 证据。修正前不能作为关账依据。
3. **D-B8-02 写失败分支的 AC 子句未满足**；“主理人裁定接受”不是用户风险接受。若用户不接受，需修实现；若接受，必须书面写范围，且不得声称 AC 全满足。
4. **交付证据有缺口**：212A/217A/219 无截图；217A logcat 不支撑负向断言；seed/install/最终 gate 日志/kit 修复后截图缺失；最终构建 TC-102 只有 session 级绑定。
5. **无未闭产品 P1/P2**；D-B7-02/03、D-B8-01/02 正常路径、kit P2/R1/R2 均已成立。故不是“产品失败回流”，而是“覆盖/证据/材料未达交付门”。

### 8.2 适用范围

- **可接受并已成立**：D-B7-02/03 关闭；D-B8-01 正常路径（B-修1 设备证据 + B-修2 仅 storage delta 的无影响采信）；D-B8-02 正常路径（B-修2 设备复验）；kit 补齐/P2/R1/R2/R3；已执行的 31 PASS + 3 部分 + 13 历史采信 + 1 NOT-VERIFIED + 8 BLOCKED；性能的 profile 趋势判定（AD-015）；终态还原/敏感件清理。
- **不接受为完整本期**：92 条 AC 全部核销；B-修2 kit 已复验；TC-219 卡片展开已验；D-B8-02 写失败分支 AC 全满足；680/analyze/守卫已由独立席背书；性能“无劣化”无保留。
- **不涉及**：API 26/28/30/33/34 档位（`API-LEVEL-PLAN` 性质为计划，未执行，不作为本批 92 分母）；真机 15 行（全部待验）。

### 8.3 是否允许关账

- **不允许以“完整本期交付门”关账。**
- 可以关闭：D-B7-02、D-B7-03、D-B8-01（正常路径，附 P3 残余）、D-B8-02（正常路径，写失败分支待用户接受/修复）、kit P2/R1/R2/R3。
- 不可关闭：36 条 NOT-RUN AC 对应的交付门；8 条语音 BLOCKED；PRO-AC-11 NOT-VERIFIED；TC-302；TC-219②；TC-103③；交付报告矛盾。
- **不得写 `android_engineering_status=完成` 或 Android 周期完成**；`android_user_confirmation` / `next_platform_authorization` 保持未填。代码可另行提交（由主理人决定），但验收状态保持 REVISE。

### 8.4 最小返工/补测清单（按优先级）

| # | 项 | 覆盖/目的 | 责任方 | 完成判据 |
| --- | --- | --- | --- | --- |
| 1 | **TC-207 / 208A / 209 / 210 / 208B / 204 / 206** 在最终构建 `b619d118`（或修复后新构建）执行 | CHAT-10/20/11/12/07/16/17/06/26/15；TOOL-01~08/10~12/14~18/23；parser 修复同路径（TOOL-21 仅顺带观察，TOOL-22 见第 2 项） | 主理人（MCP 设备执行）；`qa-b8-phase2` 或接任 QA 判定 | 逐 AC 证据（截图/命令/元素树）；无空名失败卡；AC-MATRIX 回填 |
| 2 | **TC-212B / 215 / 216 / 211④ / 220** | AUX-03/04/09/10/13；PRO-07/10；TOOL-22；AUX-08/PRO-08 部分补全；时间哨兵 | 主理人执行；QA 判定 | 36 条 NOT-RUN 全部有去向；最大剩 BLOCKED/NOT-VERIFIED 只限真机/时间 |
| 3 | **TC-205** + 语音 8 条 + PRO-AC-11 + TC-302 | 排队窗、真机麦克风、7 天观察、帧量化 | 主理人/QA 真机；用户可决定是否执行 | 未执行则保持 BLOCKED/NOT-VERIFIED，不得写 PASS |
| 4 | **TC-219② 复制内容/卡片展开；TC-103③ 存储只读注入** | CHAT-18 完整；AUX-AC-07 失败子项 | 主理人执行；QA 判定 | 复制内容粘贴核对；展开点击后字段；或如实 BLOCKED |
| 5 | **证据补档**：`00-tc004-seed.txt`、`00-tc002-installed.png`、`00-tc001-avd-online.png`、`00-tc003-time.txt`、`00-tc003-system-dark.png`、`00-tc004-key-mask.png`、`23-tc201-briefing-empty.png`、212A/217A/219 截图、kit 修复后截图 | 交付证据完整性 | 主理人 | 文件在 `evidence/`，命名/时点/构建可追溯 |
| 6 | **最终构建 gate 日志**：aapt2 计数、badging、装机回执、`flutter test` 680、`flutter analyze`、双守卫 | 680/analyze/守卫/aapt2 独立可复核 | 主理人 | 原始命令输出归档；不是只写结论 |
| 7 | **修正 README/WC**：TC-219 展开、D-B8-01 最终构建 kit、TC-103③、§五 12 TC 漏 212B、`39/57` 误引用、`38` 文件名、TC-102 构建绑定、性能“无劣化”限定 | 交付报告与 RESULTS 一致 | 主理人 | 逐条与 `RESULTS`/`AC-MATRIX` 对齐；不再出现“已验”但未执行 |
| 8 | **D-B8-02 写失败分支**：用户书面接受，或实现重试/保险副本 + 用例 + 定向复核 | AC 第 1 条“重载后不得丢偏好” | 用户决定；`client-b8-prefs` 实现；两席复核 | 接受则写风险范围；修复则新构建 + 设备复验 |
| 9 | **性能 release-to-release 复测/登记** | 436→680 的 +56% 解释 | 主理人/QA | 干净启动 3 次复测，或登记 P3 并限定 AD-015 口径 |
| 10 | **parser P3 加固**（空 toolId 兜底、多 index、args-before-id） | D-B8-01 同族残余 | 下一批 `client-b8-parser` | 非本交付门前置；补测后登记 |

**责任边界**：第 1~7 项是交付门前置；第 8 项是用户决策/可选代码；第 9 项是登记或复测；第 10 项下一批。任何代码变更都必须重新走“定向测试 + 两席复核 + 设备复验”，不能沿用本批 PASS。

### 8.5 若用户选择“条件 PASS”的最低条件

**本席不建议**，因为 36 条是本期必需 AC，不是非必需低风险遗留。若用户明确要求以条件 PASS 收口，最低条件：

1. 用户**书面**接受：36 条 AC NOT-RUN、8 条语音 BLOCKED、PRO-AC-11 NOT-VERIFIED、D-B8-02 写失败分支回落默认、TC-302/219②/103③ 未验。
2. 明确范围：仅“已执行子集”条件 PASS；36 条 AC 以“carried/NOT-RUN”进入下一批首项，不得写成 PASS，不得对外宣称 92 AC 全验。
3. 先修正 §8.4 第 5~7 项（证据/README/WC/最终 gate 日志），否则交付报告仍不可作为关账依据。
4. 不写 Android 完成；`android_user_confirmation` 与 `next_platform_authorization` 保持未填。
5. 若下一批补测发现新的 P1/P2，条件 PASS 自动失效，回 REVISE。

---

## 九、需补证/争议清单（汇总）

| 编号 | 项 | 现状 | 处置 |
| --- | --- | --- | --- |
| A-1 | B-修2 kit 两句复验 | `RESULTS` 明确未重跑；`README`/`WC` 声称已通过 | 补 B-修2 证据，或改为 B-修1 + delta 采信 |
| A-2 | TC-219 卡片展开 | `RESULTS` 未执行；`README` §三写已验 | 更正 README；补点击展开证据或记 NOT-RUN |
| A-3 | TC-103③ | `RESULTS` BLOCKED；`README` 列入 PASS 且未列 BLOCKED | 更正 README；保留 BLOCKED |
| A-4 | README §五 12 TC 列表 | 只列 11 个，漏 212B | 补 212B；与 RESULTS 一致 |
| A-5 | D-B8-01 证据 `57` | `57` 是 TC-102 prefs 图，不是 kit/parser 图 | 改为 `38/39` 或补 B-修1/B-修2 kit 图 |
| A-6 | TC-212A/217A 视觉 | 无截图；217A logcat 不支撑负向断言 | 补截图或标“目验待补”；不要签 L1 |
| A-7 | 最终构建 TC-102 绑定 | 图无 sha/设备/时点；仅 session/perf 文件有 sha | 在 RESULTS 行补四元组 |
| A-8 | 680/analyze/守卫 | 交付席自测，无归档；审查席未重跑 | 归档原始命令输出 |
| A-9 | 最终构建 aapt2 | 未归档；本席复跑产物成立 | 归档 aapt2/badging/install 回执 |
| A-10 | 性能 +56% | 对 profile 基线仍低；release-to-release 未解释 | 复测或登记 P3；限定“无劣化”表述 |
| A-11 | D-B8-02 写失败分支 | AC 字面不满足；主理人内部接受 | 用户书面接受或修实现；不得写全满足 |
| A-12 | `38` 文件名 | 含 `lunar-invalid`，画面为 kinship | 改名或旁注 |
| A-13 | seed/install/avd/briefing 证据 | 7 个计划文件缺失 | 补档或明确删项理由 |
| A-14 | parser P3 空 toolId 路径 | 非本批回归，但可复现同症状 | 下一批加固/补测；登记 |

---

## 十、回传摘要（供主理人原样汇总）

- **结论：REVISE（限定范围，非产品失败回流）。**
- 已成立：D-B7-02/03 关闭；D-B8-01 正常路径（B-修1 证据 + B-修2 storage delta）；D-B8-02 正常路径（B-修2 `57/58/59/60`）；kit P2/R1/R2；三审 0 阻断；无未闭产品 P1/P2。
- 未闭：36/92 AC NOT-RUN（12 TC + TC-211④）；8 语音 BLOCKED；PRO-AC-11 NOT-VERIFIED；TC-302/219②/103③；D-B8-02 写失败分支 AC 字面未满足；README/WC 至少 5 项 QA §7.5 残留 + 本席新增 3 项过度陈述（卡片展开已验、最终构建 kit、TC-103③/57 证据）。
- **不允许完整本期关账**；先补 12 TC（优先 207/208A/209/210/208B/204/206；再 212B/215/216/220/205）+ TC-211④，补最终构建 gate 日志与 README 修正，再重判。用户若要条件 PASS，须书面接受上述未验项并限定“已执行子集”，不得写 92 AC 全验或 Android 完成。
