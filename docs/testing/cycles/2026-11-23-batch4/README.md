# 批 4 测试周期 · 深色三档 + 主题全量 + D-B3-05（2026-11-23，已收口）

> 基线上一个提交：`3a0050c`（L2 补验收口）。批 4 座位=client-theme-b4（派发简报：
> [../../development/handoffs/2026-11-23-batch4/DISPATCH-brief.md](../../development/handoffs/2026-11-23-batch4/DISPATCH-brief.md)）
> + client-storage-b4（实现席位）；前置裁定=fused-android-architect
> [2026-11-23-storage-reload-ruling.md](../../android/architecture/2026-11-23-storage-reload-ruling.md)
> （D-B3-01 守卫式 reload 方案 + D-B3-04 九类机制穷举→最可能取证视口伪象 + 复跑判别探针 P1-P5）。
> 恢复入口：`docs/android/WORKING-CONTEXT.md`。

## 一、验证范围与结论（已回填）

| 层 | 范围 | 结果 |
| --- | --- | --- |
| 静态 | `flutter analyze` | **0 issues** |
| 单测/组件 | 全套 `flutter test` | **262/262 全绿**（批 3 基线 234 + 批 4 新增 28：三档状态机/主题行/偏好持久化 12 + 守卫式 reload 14 + 重试行为级 2） |
| 令牌/裸色 | `tool/check_tokens.dart` + `tool/scan_bare_colors.dart` | **142/142 对齐附录 B；裸色 0 处** |
| 设备走查 | AVD `Fused_Android_API_36`（release + `--dart-define=kStorageTrace=true`），10 项 | **全过**（见下表；1 项组件缺口转后续批次） |

### 设备走查明细（已执行）

| # | 项 | 判定 | 证据 |
| --- | --- | --- | --- |
| 0a | D-B3-04 复跑（裁定 §2.3 规程） | **PASS → 关闭（视口伪象）**。探针三口一致：P1 无换库（3 次全 `setDB@loadNow-ok` 冷启动正常载入）、P3 计数=8、P2 列表=8（last=08-01）、P4 rows=8；**滚到底（offset==maxScrollExtent≈117px）后第 8 行入画**——DOM(8)/像素(7) 自洽，判定树第 1 支命中。批 3 走查 item 4 的 DOM 断言口径修正为「滚到底后断言行数」 | `00a-…8rows.png`、`b4-storage-trace.log`（P1×3/P2×1/P3×2/P4×32） |
| 0b | 补拍两图（L2 缺口） | **PASS** | `00b-privacy-about-group.png`、`00b-weight-group-unit-kg-initial.png` |
| 1 | AUX-AC-15 默认跟随系统 | **PASS**。清数据冷启动、系统深色 → 应用深色（亮度 33.4，#111111 75.7%）、档位=跟随系统 | `01-aux-ac15-…png` |
| 2 | AUX-AC-16 即时切换（三视图不重启不丢状态） | **PASS**。手动深色选中即生效（对话框即选即关）；手动浅色即时压过系统深色（244.6/白 68.65%）；跟随档回切实时翻浅后聊天/设置/数据中心三视图浅色截图齐 | `05-dialog-dark-choice.png`、`16b-manual-light-over-system-dark.png`、`16-light-chat.png`、`16-light-datacenter.png` |
| 3 | AUX-AC-17 跟随档实时 | **PASS**。`uimode night yes/no` 双向实时翻转（231.3↔深）；回跟随后再切 no 第三向复证（244.2） | `03-…both-ways.png`、`03b-…light-live.png`、`17-follow-light-settings.png` |
| 4 | AUX-AC-18 重启保持 | **PASS**。手动深色 force-stop 冷启动仍深色（33.4/#111111 75.7%）+ 档位持久（设置页值=深色、无残留提示） | `18-dark-persist-coldstart.png` |
| 5 | §7.3.3 组件暗色逐项 | **PASS（1 组件缺口）**。横幅（01）/开关关态深（05）/对话框面底+描边+圆角深浅双 leg（08 + `73-dark-confirm-dialog.png`，像素 #262220 面 + #332E29 1dp 描边逐像素可见）/结果卡（`73-dark-result-card.png`）/确认卡（`73-dark-confirm-card.png`）/chips（`73-dark-chips.png`）/未读角标（`73-dark-unread-badge.png`，danger 实底+白字豁免）/深底白字 #FFFFFF 豁免（发送键白图标 `73-dark-send-primary.png`）。**缺口：Toast 无 UI 消费者**（`storage_service.lastToast` 留痕、无 Overlay 渲染）→ 转后续组件批次；排队胶囊未实机触发（规则路径即时；`chat_widget_test` 覆盖） | 如左 |
| 6 | 角色翻转两处 | **PASS**。primary 暗色实底白字：发送键紫圆钮白箭头（视觉 L1）+ 对比度实算 **6.25:1**（#7A5570×#FFFFFF）；primary-deep 暗色**仅文字/描边不作实底**：结果卡 查看/修改 文字、输入框聚焦描边（chat_composer.dart:164）、FAB 图标 | `73-dark-send-primary.png`、`73-dark-card-actions-fab.png` |
| 7 | D-B3-05 三路径锚点 | **PASS**。单位切斤（07a，锚瘦了么组操作行旁）/主题切换（深→浅→深→跟随，每次提示锚显示组值行下方）/清空账目确认门（OV-6 强确认+范围披露）；还原公斤时浅色复证 | `07a-…png`、`73-dark-confirm-card.png` |
| 8 | forceDark + 浅色回归 | **PASS**。manifest `forceDarkAllowed=false` 无回归；浅色全界面抽查（开关、对话框面底、三视图）无异常 | `08-light-strong-confirm-dialog.png`、`16b/16-light-*` |
| 9 | 冷启动不闪白 | **PASS**。录屏全片 **382 帧 max 亮度 17.9**（force-stop→冷启动全程零亮帧） | `18-coldstart-noflash.mp4` |
| 10 | 裁定 #9 复验（AppBar 吞点） | **PASS → 关闭**。手点核验：行上半（组标题/描述区）非热区 + AppBar 非悬浮 → 批 3「吞点」=坐标伪象，不落 ensureVisible | 手点（本批走查全程实际点击） |

> 证据等级：L1 目验（analyze_image 视觉复核）> L2 像素（af2pix 通道）> L3 DOM（a11y dump）。

## 二、缺陷台账（本周期发现）

| 编号 | 级别 | 描述 | 处置 |
| --- | --- | --- | --- |
| **D-B4-01** | **P2** | **R3 前提失效**：架构裁定 R3 以「批 3 构建无导出入口」为由将 `exportBackup→_loadNow`（storage_service.dart:917，绕写队列换库）与 `clearAll` gate（:798，不走队列）登记为批 7 前置——实际数据组入口**已随批 3 上线**（a33117c：settings_page.dart:697-756 实接 DataOps，走查实测清空账目可达强确认门）。隐患是**现存可达路径**而非未来风险 | 本批不修（无并发触发实证、串行化属存储域改动）；**升级登记**入 handoff 裁定清单：批 7 前置不变但前提改「入口已上线」，批 5 排期时评估是否提前串行化；同步裁定文档已由主理人补记 |
| OBS-B4-01 | P3 观察 | 设置行**上半非热区/热区偏下**：主题行、界面语言行、显示单位行多次复现（行上段点击无响应、值行区响应；行内加锚点提示后热区随行高下移）——InkWell 命中域与视觉行不完全重合 | 批 5 评估设置行热区全行化（不影响功能，纯命中域问题） |
| OBS-B4-02 | P3 观察 | 结果卡字段标签视觉对比度≈3:1、「成功」徽章绿/「删除」红饱和度偏暗（视觉模型评估）——取值与令牌/原型一致（designer L2 已验同令牌原型），非实现偏差 | 不立案；真机矩阵若复现可读性问题再开 |

## 三、已知限制与本轮测试口径

- **哑密钥口径**（PE-5/OV-7）：LLM 路径未验——多候选卡（expiry.delete 多命中）实机触发需真模型，由 `tool_flow_test`（candidates 卡 3 行 + CHAT-AC-11 确认门）组件级覆盖；实机确认卡经结果卡「删除」动作触发验证（同一 OV-6 门）。
- AC-15 首段录屏临时件清理时未归档（`/tmp/b4-coldstart-dark.mp4`）；AC-15/18 首帧机理同路（`bootstrapTheme` 先于 `MaterialApp` 首帧），由 382 帧全片零亮帧的 `18-coldstart-noflash.mp4` 覆盖，AC-15 静帧 01 仍在档。
- AVD 单机验证：OEM 强制浅色（`forceDarkAllowed` 真机行为）归 AD-013 真机矩阵。
- AVD IME 中文直输不达 Flutter 输入框（组合输入不落框）；剪贴板+长按 Paste 可达——工具配方已知（android-mcp 参考）。
- 走查新增 1 条测试记账（餐饮 ¥35，AVD 数据面保留；确认卡已取消、未删除任何既有数据）。

## 四、资源收尾（已执行）

- logcat 后台采集（pid 79785）已停止，探针日志归档 `evidence/b4-storage-trace.log`。
- 设备态还原：主题=跟随系统、`uimode night no`、显示单位=公斤。
- AVD `emu kill` 完成（本会话独占启动，杀前核实无其他消费者；`emu-terminated` 确认）。
- /tmp 临时件全清（录屏两段已归档 1 段、抽帧目录、扫描脚本）。
