# 批 8 证据缺口与处置（裁决 A-6/A-13 回应）

> 2026-11-25 · 本文件登记首轮缺失/不足的证据，避免交付报告把“执行事实”写成“视觉已验”。
> 补测轮新增证据以 `retest-*` 命名；无法重拍的写明原因，不伪造。
> **补测轮收尾更新**：下列“已补”项均以 `retest-*` 在档；kit 修复后截图已在最终构建 `0a48a8d6` 补齐（闭 A-1）；
> 最终构建 gate 日志 `gate-fixgate-*`（693 绿/analyze 0/守卫/aapt2+badging）；212A/217A/219 截图齐；
> 219② 复制内容已核（`retest-219-copy-content.txt`）；Wave4-R 终态 `retest-wave4-restore.txt`。
> **G-14 闭合（2026-11-26）**：QA Phase 3 指出的 9 张未落盘截图（+avd-online 共 10 张）已在最终构建上
> 重建状态补拍并逐一核实字节数（见 `retest-supplement-note.txt`）；A-6/A-13/G-14 全部闭合。

| 缺口 | 首轮现状 | 处置 |
| --- | --- | --- |
| `00-tc001-avd-online.png` | 未落盘（仅有 `00-tc001-env.txt` 文本） | **已补** `retest-avd-online.png`（补测轮开机首拍）；首轮事实仍以 env 文本为准 |
| `00-tc002-installed.png` | 未落盘（仅有 `00-tc002-build.txt` 安装回执文本） | **已补** `retest-install.txt`（Success + `pm path` + 版本行） |
| `00-tc003-time.txt` | 未落盘（时间事实在 `00-tc003-permissions.txt`） | **已补** `retest-time-permissions.txt`（date/auto_time/时区/深色/权限） |
| `00-tc003-system-dark.png` | 未落盘（`cmd uimode night yes` 回读在 permissions 文本） | **已补**回读文本（`Night mode: yes`）；截图以首轮 201 系统深色呈现为准 |
| `00-tc004-seed.txt` | 未落盘（方法见 RESULTS §二 偏差 3；计数图在档） | **已补** `retest-seed.txt`（本轮注入回执，不含密钥）+ `retest-seed-counts.png` |
| `00-tc004-key-mask.png` | 未落盘 | **以 212A 补测掩码截图代偿**：`retest-212a-key-saved.png`（sk-q••••212a）；真 key 掩码不另拍（避免明文风险） |
| `23-tc201-briefing-empty.png` | 未落盘 | **已补** `retest-201-fresh-nokey.png`（pm clear 后空库简报四块） |
| TC-212A / 217A / 219 截图 | 无（仅执行记录/元素树） | **212A/217A 已补**（`retest-212a-*.png`、`retest-217a-*.png`+logcat）；219 复制内容受 MCP 剪贴板限制，卡片展开在补测轮尝试；不可得则保持 BLOCKED/NOT-RUN |
| kit 修复后截图 | 无（B-修1 执行文本） | 待补测轮在重建后新构建上重跑 kit 两句并截图（闭合裁决 A-1） |
| 最终构建 gate 日志 | 首轮未归档 | **已补**：`gate-final-flutter-test.log`、`gate-final-flutter-analyze.log`、`gate-final-tokens.log`、`gate-final-bare-colors.log`、`gate-final-apk.txt` |
| TC-102 逐图构建绑定 | 图无 sha/设备/时点 | 已在 RESULTS TC-102 行补“B-修2 / emulator-5554 / 09:08”；补测轮证据统一带构建行 |
