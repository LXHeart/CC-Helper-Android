# 批 8 关账交接 · 交付门（2026-11-25）

> 批次：Android persona agent 改造 · **批 8（交付门批次）** · 主理人会话 `sess_853dae85`。
> 入口/恢复：`docs/android/WORKING-CONTEXT.md`（A-C01 阶段 4）。
> 测试周期：`docs/testing/cycles/2026-11-25-batch8/`（TEST-PLAN / RESULTS / AC-MATRIX / REAL-DEVICE-MATRIX / API-LEVEL-PLAN / evidence）。
> 本文件 = 交付报告（含复盘快报）+ 交接记录。**裁决历程**：首轮 `ADJUDICATION-b8.md` = REVISE（限定范围）→ 补测/修复（D-B8-03/04）/证据补档后 **重判 `ADJUDICATION-b8-rejudge.md` = 条件 PASS（2026-11-26）**：92=67 PASS+3 部分+0 FAIL+0 NOT-RUN+13 采信+1 NV+8 BLOCKED；最终构建 `0a48a8d6…`（693 绿/analyze 0/守卫双绿/aapt2=1）。**条件 PASS 成立以用户书面接受 §7.2 条件清单为前提**（D-B8-02 写失败分支、G-16 口径二选一、2 条子断言下批补测、移交项与 10 张重建补拍强度、P3 继承清单）；`android_user_confirmation` 与下一平台授权留空待用户。

## 一、批次范围与结果摘要

| 项 | 结果 |
| --- | --- |
| 关闭缺陷 | **D-B7-02**（数据中心进程内陈旧计数，P2）✅ · **D-B7-03**（分享取消文案不实，P3）✅ |
| 新发现并修复 | **D-B8-01**（流式 tool_calls 名称与 id 分片 → 空工具名间歇失败，P2）✅ · **D-B8-02**（清空全部后冷启动重置存储偏好，违反 AD-014，P2）✅（残余写失败分支 P3 已裁定接受） |
| 范围补齐 | **kit 八族补齐（AD-016）**：`kit.lunar` / `kit.kinship` 实现并注册（工具 35→37），JS 金样本 3082+87 例 |
| 交付门材料 | 92 AC 全量去向台账、批 8 测试计划与结果、真机矩阵（NR-D1~D15）、API 档位计划、性能复测 |
| 最终构建 | `app-release.apk` sha256 **`b619d11811b181c2827952466998d3539ebd8bebb125e34dac56d8bf5c8afa89`**；versionName `0.1.0`；minSdk 26 / targetSdk 36；`ic_notification` aapt2 门禁 =1 |
| 门禁 | **680 测试绿**（基线 607→665→677→680）、`flutter analyze` 0、守卫双绿（tokens 71×2、裸色 0）、release 构建 EXIT 0 |
| 设备 | AVD `Fused_Android_API_36`（API 36，emulator-5554）单栈单操作者；走查证据 60+ 件（`evidence/`）；已还原并关停 |

## 二、代码与测试

- 修复面（均未提交→随本批提交）：
  - D-B7-02：`lib/storage/change_signal.dart`（新）、`storage_service.dart`（changeScope/emit）、`data_center_controller.dart`（分域 revision/计数）、`test/data_center/data_center_refresh_test.dart`（16 例）
  - D-B7-03：`lib/settings/settings_models.dart`（三态反馈）、`settings_page.dart`、`test/settings/export_feedback_test.dart`（7 例）
  - D-B8-01：`lib/ai/dio_llm_client.dart`、`lib/ai/llm_client.dart`（`ToolCallName`）、`lib/agent/serial_send_queue.dart`；测试 +12（parser/queue/e2e）
  - D-B8-02：`lib/storage/storage_service.dart`（`_writePrefs` bool + `_finishCleared` 重写影子）；测试 +3 / 跨层期望 5 处同步
  - kit：`lib/core_logic/kit/kinship.dart`、`kinship_data.dart`、`l1_kit_service.dart`、`kit_tools.dart`、`tool_registry_impl.dart`（37）；金样本 `tools/node_golden/`（kinship 3082、terms 87）+ Dart golden
- 全量回归：`flutter test` 680 绿；analyze 0；守卫双绿；两轮修复均附变异台账与 0 残留证明。
- 契约版本：development-plan 升 **2026-11-25-1**（C-3 流事件扩展 + 清空偏好影子重写）。

## 三、设备走查（RESULTS 摘要）

- **PASS**：TC-001/002/003/004（环境/构建/权限/注入造数）、201/202/203（首进/历史/输入边界）、212A（密钥保存/清除；**无独立截图**，仅执行记录，属证据缺口 P3）、217A/217B（217A 无截图、logcat 不支撑负向断言，P3）、104（导出三通道+分享三态+SAF 44044B 逐字节核）、105（写后 205→206 即时）、101（四域清空即时归零）、103（①②取消不变；**③存储只读故障注入 BLOCKED**）、211（统计确定性/汇率不编造）、kit（lunar 成功/表外失败/kinship；修复后仅 B-修1 执行文本）、213（主题三档+重启保持）、214（通知送达/去重/落点/消费）、218（清对话历史+隔离+重启）、301/303（性能）、102（清空全部四域归零+密钥清空+**偏好跨重启保留**）。
- **BLOCKED/未执行**（如实）：204/205/206/207/208A/208B/209/210/212B/215/216/220 共 12 个 Wave2-B/C 用例未在本轮执行（时间/数据破坏性排序/中文输入通道限制），不得以历史证据冒充本轮 PASS；语音 8 条（CHAT-AC-22~29 等）BLOCKED 真机；PRO-AC-11 NOT-VERIFIED（7 日留存）；TC-302 帧量化 BLOCKED（gfxinfo 对 Flutter 无帧）；TC-219 复制内容 BLOCKED（MCP 剪贴板读取限制）；TC-219 卡片展开**未执行**（仅控件可见）；TC-103③ BLOCKED（存储只读注入窗口不可控）。
- 详见 `RESULTS.md` 总表与加注；QA Phase 2 的逐 TC/AC 判定见 `RESULTS.md §七` 与 `AC-MATRIX.md`。

## 四、缺陷闭环

| 缺陷 | 级别 | 状态 | 证据 |
| --- | --- | --- | --- |
| D-B7-02 | P2 | 已关闭：写后刷新 + 四域清空即时归零 + 取消不变 + 清空全部即时 0/0/0/0 | `REVIEW-*b8.md`；RESULTS 27/32/33/34/35/49/54/58 |
| D-B7-03 | P3 | 已关闭：取消中性文案+非告警色；分享成功“已调起”；失败/不可用逻辑级 | `29-tc104-share-cancel-neutral.png` 等 |
| D-B8-01 | P2 | 已关闭（正常路径）：根因两条路径（name 分片/重复 id 抹名）均修；677 绿；两席复核 PASS；**B-修1 `e06669d1…` 上 kit 两句复验（执行文本，无截图）；B-修2 `b619d118…` 未重跑 kit，按 delta 仅 storage 作无影响采信** | `D-B8-01-*.md`、`REVIEW-*parser*`、`38/39`（初轮图） |
| D-B8-02 | P2 | 已关闭（正常路径）：680 绿；两席复核 + 补测定向复核；最终构建「30→清空→冷启动→仍 30」PASS；写失败分支 P3 残余（重载回落默认）**尚待用户书面接受或修实现** | `D-B8-02-*.md`、`REVIEW-*prefs*`、`57` |

## 五、残余风险与未覆盖

1. Wave2-B/C 的 12 个 TC 未执行（204/205/206/207/208A/208B/209/210/**212B**/215/216/220）→ 对应 AC 只能在 AC-MATRIX 记“未执行/NOT-RUN”，交付门结论应反映这一覆盖缺口。裁决要求补测后重判。
2. 语音全链 8 AC 与 PRO-AC-11 属真机/长周期，移交 `REAL-DEVICE-MATRIX.md`。
3. D-B8-02 影子写失败时重载回落默认（P3）。**主理人内部“裁定接受”不等于用户风险接受**；需用户书面接受该范围，或实现失败重试/保险副本后重判。
4. TC-219 复制内容未能程序化核对；卡片展开未执行（控件可见）；卡片不随冷启动持久（展开窗口只在同进程）——设计现状，未列缺陷。
5. 观察 P3：模型输出 Markdown `**` 原样显示；未知工具失败卡空名占位；空历史欢迎语在已配置 key 时仍提示配置密钥。均不阻断。
6. 性能：release 与批 1 profile 基线不同口径，仅趋势；gfxinfo 对 Flutter 无量化帧数据。**同口径 release-to-release 从 B-初 436 ms 到 B-修2 680 ms（+56%）未解释，登记 P3 观察；不得写成无保留“无劣化”**。

## 六、环境终态

- 构建：`b619d118…`（release）已装 AVD；AVD 已 `emu kill`，无 qemu 残留。
- 设备：`auto_time=1` 真实时间；POST_NOTIFICATIONS=granted、SCHEDULE_EXACT_ALARM=未授权、RECORD_AUDIO=未授权；通知面 0；Gboard 数据已清（剪贴板历史含旧 key 隐患消除）；unroot。
- 数据：四域 0/0/0/0；偏好 threshold=30 保留、deviceId 稳定；对话历史 1665 B 保留；密钥已随 TC-102 清除（主理人裁定，登记）。
- 敏感件：`/tmp/b8_seed*.json`、`/tmp/b8_aikey_backup.json` 已删除；证据扫描无 `sk-` 明文；SAF 新备份已删（旧备份保留）。
- 最终构建门禁原始日志已补档（裁决 §8.4-6）：`gate-final-flutter-test.log`（680 绿，EXIT=0）、`gate-final-flutter-analyze.log`（0，EXIT=0）、`gate-final-tokens.log`（142 项，EXIT=0）、`gate-final-bare-colors.log`（0 违规，EXIT=0）、`gate-final-apk.txt`（sha256/aapt2=1/badging minSdk 26/targetSdk 36）。
- 证据缺口（裁决 A-6/A-13）：`00-tc001-avd-online.png`、`00-tc002-installed.png`、`00-tc003-time.txt`、`00-tc003-system-dark.png`、`00-tc004-seed.txt`、`00-tc004-key-mask.png`、`23-tc201-briefing-empty.png` 原轮未落盘；212A/217A/219 无截图；kit 修复后无截图。补测轮以 `retest-*` 命名补可重拍项，不可重拍的以 `EVIDENCE-GAPS.md` 说明。
- 详见 `evidence/60-wave4-restore.txt`。

## 七、复盘快报

- **两道 P2 都在交付门被设备走查抓出**，且都是“逻辑测试假绿”型：D-B8-01 因测试只覆盖 name+id 同片；D-B8-02 因 J12 只断言内存。→ 下一周期把“跨重启/分片顺序”列为测试设计必查维度。
- **kit 补齐是正确的范围纠正**：如果按实现注释“已后移”缩水，TOOL-AC-20 会被误记为 N/A；主理人裁定补实现 + JS 金样本，避免了 92 分母失真。
- **设备执行时间远超计划**（计划 9~12h；本轮受中文输入通道限制改用英文提示词，且清空/重建数据反复）；下批应把输入通道预检前移。
- 修复席 + 两席复核 + 定向复核的链路有效：两个 P2 均 0 残留、变异红、最终构建复验；但审图接口有 20 张/请求上限，QA 需限制读图预算。
- 性能 release 明显低于 profile 基线，不能据此宣称“达标”；继续按 AD-015 定性 + 趋势登记。

## 八、下一步（按重判 §7 执行）

1. 裁决：首轮 REVISE → **重判条件 PASS**（`ADJUDICATION-b8-rejudge.md`；随关账回填已完成：AC-MATRIX CHAT-AC-26 行、D-B8-03/04 状态字段）。
2. **待用户书面接受（§7.2 全 7 条）**：①D-B8-02 写失败回落默认（P3）或指定下批修；②G-16 口径二选一（TOOL-AC-06）；③TOOL-AC-01/22 两条子断言下批首项；④移交项如实（语音 8/PRO-AC-11/NR-D1~15/TC-302/103③/中文走查复核）；⑤10 张补拍=同状态重建证据；⑥P3 继承清单；⑦接受后 D-B8-02 措辞改"用户书面接受（日期）"。任一不接受仅该项返工。
3. **用户裁定已落账（2026-11-26，RESULTS §7.10）**：条件 1=D-B8-02 下批做保险副本+重试（非风险接受）；条件 2=G-16 选 (a) → AD-017 修订、TOOL-AC-06 转 PASS（**92=68 PASS+2 部分+…**）；条件 3~7 接受。本批代码已随裁定提交推送（sha 绑定 `0a48a8d6…`）。
4. **Android 周期完成判定**：用户将安装 APK 实机验证后确定，`android_user_confirmation` 留空；**下一平台暂不推进**（用户 2026-11-26）。
5. 下一批入口：batch-8 交接（本目录）+ 下批首项=D-B8-02 保险副本/失败重试（条件 1）+ TOOL-AC-01/22 两条补测（条件 3）+ parser P3 加固。
