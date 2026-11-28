# 批 10 开发移交（2026-11-28 · 全项目梳理修复轮）

> 移交对象：主理人 → 第五波验收（QA / 三审 / 交付门）→ 用户真机验证。本 README 为唯一交接入口；细节以链接文档为准，不在本文重复。
> 状态：**代码修复片全部交付（S10-1~S10-10），文档折入完成（第四波），工程门禁终值与设备验证待第五波**。

## 一、范围与确认基线

| 基线 | 版本 / 编号 | 说明 |
| --- | --- | --- |
| 输入（冻结） | [INPUT-review-report.md](INPUT-review-report.md) | 全项目梳理报告原样副本（运行 dwfrun-fde20ac2；基线 commit `72048c6`）；**不得事后改写** |
| 任务书（冻结） | [FINDINGS-DIGEST.md](FINDINGS-DIGEST.md) | 72 条已核实发现 + 基线两红项，按文件所有权切成 S10-1~S10-8 工作包 |
| 用户决定 | **AD-030 / AD-031 / AD-032** | 2026-11-28 三项答复（总开关补实现 / 重复下一期继承父代 / 撤销 5 秒硬窗口），已落账 [decisions.md](../../../android/history/decisions.md) |
| 业务口径 | 批 9 需求稿 2026-11-26-8 + AD-018~027 | 134 AC 分母不变；本批不新增需求范围 |
| 版本 | `0.2.0+9` | C12-7 提版（批 9 为 `0.1.0+1`，九批共用同一 versionCode 无法区分） |

## 二、本批做了什么（八个工作包）

| 包 | 主题 | 关键修复 |
| --- | --- | --- |
| S10-1 | 记账·工具层权威对齐 | B02-1/3/4、C01-2、C02-4、C05-2/3、B06-1/2、C04-2、C01-1、B07-2（共享校验函数） |
| S10-2 | 待办·提醒管线 | B03-1（命令侧）、B04-1/2/5、C07-1/2、**B03-2=AD-031**、**C02-1+B08-3=AD-032（新增 `todo.uncomplete`）**、C12-2（注释） |
| S10-3 | 存储纪律 | C01-3、C05-1、C06-3（含两份备份规则 xml）、C06-1、C06-2 |
| S10-4 | 表单·物品域 | B01-1/2/3、S03-4/C08-2、C08-3、B02-2/C08-1、B03-1（表单侧）、S03-1（状态操作 + 已处理 chip；**分类管理未实装**） |
| S10-5 | 对话页·样式 | B05-1/C03-1、B05-2/S05-5、B05-3/C03-4、B05-6、C03-2、S05-1、S01-2、S01-5、S02-1、S02-3、S02-4、B08-3（UI 侧） |
| S10-6 | 设置批与工程门面 | **AD-030 两行 + 发布门接入**、B07-3、B07-4/S05-8、S04-6、C09-1、C09-4、C12-7、C12-4、C12-2（守卫登记 + 正则）、S01-1 |
| S10-7 | kit 测试 / 别名 / widget 原生 | C11-1/B06-3、C04-1、C04-4、**C10-2、C10-3、S04-4**（Kotlin） |
| S10-8 / S10-9 / S10-10 | 提醒预览 + 收尾旁路 | S03-2（同源三行预览）；AD-031 通知完成旁路漏继承；`expiry_guard` 5 位年份截断 |

## 三、三份测试台账（本批新增）

| 文件 | 内容 |
| --- | --- |
| [AC-MATRIX.md](../../../testing/cycles/2026-11-28-batch10/AC-MATRIX.md) | 以批 9 的 134 条为基线，只登记**受影响行**的改判（AUX-AC-19 由「候选待验」→「已实装待验」、AUX-AC-09/14 改判、TOOL-AC-11/12 改判等）+ 72 条发现的逐条承接索引；未受影响行沿批 9；**134 分母与 12 候选构成均不变** |
| [RESULTS.md](../../../testing/cycles/2026-11-28-batch10/RESULTS.md) | 八个工作包交付面、工程门禁实测（**多项待主理人回填**）、基线两红项处置、五条未覆盖验证状态、72 条处置表（已修 71 / 部分 1）、本批新发现 5 条 |
| [REAL-DEVICE-MATRIX.md](../../../testing/cycles/2026-11-28-batch10/REAL-DEVICE-MATRIX.md) | 批 9 NR-1~11 原样沿用 + **§十二 新增 NR-W1~W8** + 「本轮不验、留后续批次」显式清单 + 基线两红项真机面记录 |

## 四、仍未覆盖（不得对外声明为已验）

1. **工程门禁终值**：全量测试数、`dart format` 全量、`flutter build apk --release`、aapt2 图标门禁、`integration_test/` 三件、`miniprogram` 侧 `npm test`/`npm run check` —— 全部**待第五波**，`RESULTS.md` §二/§四 留占位。
2. **真实 LLM 链**：无用户 key，CHAT/TOOL/NOTE 真实轮次仍归 NR-5（与批 9 同口径）。
3. **设备层**：本批**零设备证据**——AC-MATRIX 中所有「已修」仅代表代码 + 组件测试；真机承接见 REAL-DEVICE-MATRIX §十二。
4. **未实装**：物品分类管理入口（F-04）——S03-1 部分完成，已并入 aux-ui §6 B1。
5. **排除项**（明确不做）：C12-1（批 9 未提交，已有定论，提交策略由主理人裁定）、C02-6（未复现）、C03-5/C03-6（筛选剔除）。

## 五、AD-030~032 一句话

- **AD-030**：设置·通知组补「待办到期提醒」总开关 + 「待办默认提醒时机」行；原「到期提醒」改标「物品到期提醒」；关闭 = 不投递不补投且 alarm 收敛，重开按当时计划重建。
- **AD-031**：完成重复待办生成下一期时，提醒配置**原样继承父代**（父代 null → 下一期不提醒且文案如实），不按新任务默认另配。
- **AD-032**：撤销完成 = **5 秒硬窗口**，超窗拒绝且**只回退本条**（不动下一期、不增额度）；新增 `todo.uncomplete`，`todo.undo` 保留在册但非 UI 入口；**推翻此前"结果卡片存活期内可撤"的无上界口径**。

## 六、来源纪律（本 README 与三份台账共同遵守）

- AD-030/031/032 = **用户 2026-11-28 的答复**。
- 其余折入（todo 提醒、六类数据中心、笔记出网、多笔逐笔）= **实现已跟随既有 AD（AD-014/017/018/019/020/024）**，批 10 只是把需求文档的旧口径改正，**不是新用户决定**。
- 所有数字：来自实际读到的文件 / 主理人给的实测值，否则写「待主理人回填」。**未执行的测试不写好结果**。

## 七、恢复指针

| 需要什么 | 去哪 |
| --- | --- |
| 本批范围与逐条任务 | [FINDINGS-DIGEST.md](FINDINGS-DIGEST.md) |
| 原始证据（行号 / 复核记录） | [INPUT-review-report.md](INPUT-review-report.md) |
| 当前进度与门禁 | [WORKING-CONTEXT.md](../../../android/WORKING-CONTEXT.md) 批 10 检查点 + 批 10 进度条 |
| 业务决定台账 | [decisions.md](../../../android/history/decisions.md)（AD-030~032 在末尾三行） |
| 需求口径（已折入） | [requirements/proactive.md](../../../android/requirements/proactive.md)、[aux-ui.md](../../../android/requirements/aux-ui.md)、[overview.md](../../../android/requirements/overview.md)、[agent-chat.md](../../../android/requirements/agent-chat.md)、[agent-tools.md](../../../android/requirements/agent-tools.md)、[open-questions.md](../../../android/requirements/open-questions.md) |
| 134 AC 原始定义 | [批 9 需求稿](../../../android/requirements/batch9-draft/01-analyst-requirements.md) §16 |
| 批 9 基线台账 | [2026-11-27-batch9](../../../testing/cycles/2026-11-27-batch9/)（AC-MATRIX / RESULTS / REAL-DEVICE-MATRIX / DELIVERY） |
| 批 9 代码基线 | commit `72048c6`（批 9 整体落盘，未推送）；批 10 改动仍在工作区未提交 |
| 待主理人回填的空白 | `RESULTS.md` §二「待主理人回填」全部单元格 + `REAL-DEVICE-MATRIX.md` §〇 APK 路径 / SHA + §十四 format 行 |
