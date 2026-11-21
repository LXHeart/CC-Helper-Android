# 覆盖矩阵：TEST-project-20261115-01（唯一当前稿）

- 版本：**v1.2（2026-11-16 复裁终态同步）**。变更：周期复裁 verdict=**通过**（`cycles/TEST-project-20261115-01/verdict-20261116-reverdict.md`，替代 2026-11-15 不通过）后数字同步——weight-007 经②修复（DEV-fix-20261115-01-R1，修复后基线 f58189c）+③回归（run=20261116-01/regress-1，A~D 4/4 PASS）转 PASS：周期五态 65/1→**66/0**、AC 验收满足 102→**104/104**、P1 31/32→**32/32**（P0 21/21 不变）；E2E-BUG-weight-001=**regressed**（③回归 PASS，②行政关单待办单列）；run04 FAIL（e848f53）保留为历史事实不覆盖。v1.1（2026-11-15 终版，原裁决时点快照：采信 7 组落行+双向映射登记+66 TC 五态对账核销+F9.6 静态核验闭环）与 v1.0（设计基线）已按历史版本留档于本文件 git 历史。
- 当前范围版本/决定：范围=DEV-project-20261113-01 交付（需求 2026-11-06-3/原型 2026-11-06-4 修订1/code e848f53）；决定=用户 2026-11-15（全周期/core/375×812 纳入③，C-016）
- 适用 AC 总数 A：**104**（构成：project 21〔F9.1~9.8 共8+A16/A17/A18/A20/A21/A24~A31 共13〕；expiry 24〔F-01×3/F-02×1/F-03×4/F-04×2/F-06×1/F-05×4/F-07×9〕；ledger 24〔F-01×9/F-02×9/F-05×2/F-06×4〕；todo 17〔F-01×5/F-02×2/F-07×10〕；weight 17〔F-02×6/F-04×6/F-05×2/F-07×3〕；kit 1〔F-01 目录与搜索新 IA 兼容〕）；expiry F-07-AC-06 deviceId 断言拆行并入 F-07-AC-02 行
- 经评估 N/A 的 AC 及理由（单列，不计通过；清单维持 v1.0，批核注记「N/A 清单 12 未变」）：
  - A19 跨日重算：无时钟注入能力（②已证），真机改系统日期归用户 L3（评估人：设计师；依据 qa-batch1 NOT-RUN 记录）
  - A32 演示数据标记：生产不渲染（原型验收项，i18n 注释即决策记录；qa-batch1 N/A 先例）
  - A33/A13/A14/A15 读屏树/键盘焦点/Esc：模拟器无键盘/读屏注入，真机 L3
  - 原生胶囊点击（TC-204b 类）：平台层 automator 不可触达；候选入用户配合清单（Q-T-02，未答复→该断言 NOT-RUN 登记），未确认前不计通过
  - 真机族（LP-02 权限弹窗实机/分享面板/键盘推屏/语音真实识别/进程级冷启动/最低基础库 S-2）：用户 L3 清单 §21 执行（H-04 禁代填）；todo-007-D 真机分享面板按 TC 口径登记 L3
  - MA7 逐点移动平均口径：需求侧裁定中（D11/D12/MA7），③按 F-04 现行「一条参考线」口径测（已测 PASS）
  - B14/B17：主理人裁定延后 T-006（注释美化/原型演示器非验收对象，登记 9b32f2e）——③不测
- ③选集终态：v1.0 计划口径=必测 54+未选 12；执行终态=**66 全部落地**（54 必测全执行 + 原未选 12 中 6 条采信候选经批核生效、6 条 round-2 候选于 run05 实测），见「最终五态对账」
- 原始结果与当前证据有效性分别记；五态=PASS/FAIL/BLOCKED/NOT-RUN/N-A，周期统计取每 TC 最新适用事实（project-021 取 run04 解锁后终态，不累计 run02 的 BLOCKED 登记；weight-007 取 run=20261116-01〔regress-1，f58189c〕回归 PASS 终态，run04 的 FAIL〔e848f53〕保留为历史事实与缺陷 A 区证据，不覆盖；kit-001 取 run01 判定，run06 补拍不重复计数）

## 断言与证据映射

> run 缩写：run01=`rounds/smoke/results-mini-20261115-01.md`；run02=`rounds/round-1/results-mini-20261115-02.md`；run03=`rounds/round-1/results-mini-20261115-03.md`；run04=`rounds/round-1/results-mini-20261115-04.md`；run05=`rounds/round-2/results-mini-20261115-05.md`；run06=`rounds/coop/results-mini-20261115-06.md`；run07=`rounds/regress-1/results-mini-20261116-01.md`（run=20261116-01，f58189c 复裁回归轮，v1.2 起）。采信锚=`credit-audit-20261115.md`（主理人 2026-11-15 批核）。

| AC/断言与必需标记/P-ID | E2E-TC/用例优先级 | 档/本轮是否选中 | ③最新适用事实及run-id | 验收证据来源/路径 | 当前有效性及复核人 | 断言满足情况/缺口 |
|---|---|---|---|---|---|---|
| F9.1 冷启动落总览/无tabBar（必需）| project-001 P0 | 抽样/选中 | PASS run01 | ③实测（②l2-smoke C7/qa-batch1 TC-205 补充） | 有效/主理人已核 | 满足（A~E 5/5，含静态 0 命中） |
| F9.1 保质期底栏两键+保活（必需）| expiry-001 P0 | 抽样/选中 | PASS run01 | ③实测（ov-tabbar XPath 穿透真点） | 有效 | 满足（A~E 5/5） |
| F9.2+A24 内容块顺序/越界块（必需）| project-005 P1 | 抽样/选中 | PASS run02 | ③实测（几何+渲染 wxml+DOM 计数） | 有效 | 满足（A~C 3/3） |
| F9.2 375 不横溢（必需，非功能）| project-024 P1 | ③独有/选中（用户已配合） | PASS run06 | ③实测（375×812，windowWidth=375 口径，主理人裁决①） | 有效 | 满足（P1~P15 15/15；键盘态「如可」条件不适用已留事实图） |
| F9.3 物品三数口径（必需）| project-006 P1 | 抽样/选中 | PASS run02 | ③实测（种子数值 2/1/5+筛选反例） | 有效 | 满足（A~D 4/4） |
| F9.3/A25 记账聚合（必需）| project-007 P1 | 抽样/选中 | PASS run02 | ③实测 | 有效 | 满足（A~F 6/6） |
| F9.3/A26+A30 待办聚合与重算（必需）| project-008 P1 | 抽样/选中 | PASS run02 | ③实测（撤销拆两路取证，OBS-8 方法学边界） | 有效 | 满足（A~D 4/4） |
| F9.3/A27 体重聚合（必需）| project-009 P1 | 抽样/选中 | PASS run02 | ③实测（四组种子） | 有效 | 满足（A~F 6/6） |
| F9.4/A28 四查看按钮（必需）| project-004 P1 | 抽样/选中 | PASS run02 | ③实测 | 有效 | 满足（A~E 5/5） |
| F9.5/A29 单卡失败态（必需）| project-010 P0 | 抽样/选中 | PASS run02 | ③实测（坏键注入） | 有效 | 满足（A~E 5/5） |
| F9.6 埋点零新增（必需，静态）| project-005 附带（静态断言） | 抽样/选中（静态核对） | **满足（静态核验）** 2026-11-15 主理人 | **主理人静态 grep（非执行席 run）**：①`grep -rn "track\.|reportEvent|reportAnalytics" pages/overview/`=0 命中（总览+抽屉零上报；`pages/overview/index.js:6` 注释「不上报 home_view、不新增埋点（F9.6·D-065）」）②`home_view` 全仓唯一上报点=`pages/home/index.js:128`（保质期管家首页、数据就绪后上报）→「home_view 仍专指保质期管家首页」成立③生产面 wx.reportEvent 唯一通道=`utils/track.js:112`，全仓 track.track 调用点逐一点位均在各模块既有页面、事件名均为既有事件集（`core.js:992-1054` schema 登记），无 overview/抽屉来源新增事件；另②qa-batch1 静态证据按 v1.0 登记为补充 | 主理人 2026-11-15 只读 grep 核验（v1.1 补登；v1.0 曾按「无③执行行」登记缺口待补验，本次闭环） | **满足（静态核验）**：总览/抽屉零新增上报、home_view 语义不变、无新增事件三点齐证；不计入 run 分母（AC 级静态断言，非 66 TC 面） |
| F9.7/A16 四快捷直达（必需）| project-003 P0 | 抽样/选中 | PASS run01 | ③实测 | 有效 | 满足（A~D 4/4） |
| F9.7/A17 未保存返回/草稿（必需）| project-003 P0 + todo-002 P1 | 抽样/选中 | PASS run01/run03 | ③实测 | 有效 | 满足（主体断言）；胶囊点击断言维持 N/A 清单（Q-T-02 未答复→NOT-RUN 登记） |
| F9.8/A12~A15+A5 抽屉五入口/关闭（必需）| project-002 P0 | 抽样/选中 | PASS run01 | ③实测（几何+栈快照+存储写 0；F17 运行时样式读数+视觉席 pass 互证） | 有效 | 满足（A~E 5/5） |
| F9.8/A20 连点（必需）| project-011 P2 | 采信/已批核 | **PASS（采信）**批核组 1 | ②采信：`qa-batch1/qa1-agg-run.log:11`「A20 PASS: 抽屉连点单实例、快捷连点单层(stack 实测)」 | 主理人 2026-11-15 批核 credit-audit-20261115.md | 满足（3 断言，采信） |
| A18 空态准确（必需）| project-006~009 附带断言 | 抽样/选中 | PASS run02 | ③实测（种子含空组：project-009-E 0 条空态等） | 有效 | 满足 |
| A21 保存成功/失败留表单（必需）| project-003/023 + ledger-002/todo-004/weight-001 各断言 | 抽样/选中 | PASS run01/02/03/05 | ③实测（todo-004-A 写失败留输入、project-003-C 不增） | 有效 | 满足 |
| A24 卡片不嵌套交互/结构（必需）| project-005 P1 | 抽样/选中 | PASS run02 | ③实测 | 有效 | 满足 |
| A25~A27 见 F9.3 行（必需） | 同上 | — | 同上 | — | — | 同上 |
| A28 见 F9.4 行 | 同上 | — | — | — | — | — |
| A29/A30 见 F9.5 行+project-023 | 同上 | — | 同上（project-023 PASS run05） | — | — | 同上 |
| A31 7日条仅在 home（必需）| project-005 断言 C | 抽样/选中 | PASS run02 | ③实测（−3/+3 含、−4/+4 排除运行时实测） | 有效 | 满足 |
| §4.4.4/expiry F-07 v4→v5 迁移（必需）| project-012 P0 | **补测**/选中 | PASS run01 | ③实测（模拟器端到端 A~F 6/6；②Node 层作补充） | 有效 | 满足 |
| data-model §5.2 降级往返（必需）| project-013 P2 | 采信/已批核 | **PASS（采信）**批核组 2 | ②采信：`qa-batch1/test-record.md:51` TC-209 隔离复跑（storage 白名单收窄，往返后三键落盘比对） | 主理人 2026-11-15 批核 credit-audit-20261115.md | 满足（2 断言，采信） |
| D-210/F-05-AC-10 设置中心分组+focus（必需）| project-014 P0 | 抽样/选中 | PASS run02 | ③实测（四 focus 值真实入口+未知值容错） | 有效 | 满足（A~E 5/5） |
| F-05-AC-10 expiry 来源返回（必需）| project-015 P1 | 抽样/选中 | PASS run02 | ③实测（筛选+滚动保活） | 有效 | 满足（A~C 3/3；OBS-6「已到期」用词=①既定口径） |
| F-05-AC-11/F-07-AC-13 清空取消/失败（必需）| project-020 P0 | 抽样/选中 | PASS run02 | ③实测（真实弹窗取消+应用上下文注入删除失败） | 有效 | 满足（A~D 4/4） |
| F-05-AC-12/F-07-AC-14 清空成功+失效（必需）| project-019 P0 | 抽样/选中 | PASS run02 | ③实测（5 场景 A~I 9/9） | 有效 | 满足 |
| R-3 部分失败分支 UI（条件必需）| project-021 P1 | 补测/条件已解除 | PASS run04 | ③实测（OBS-9 路径解锁：应用上下文键名分支注入×IDE mock 共存；attempt-2 终次） | 有效 | 满足（A~D 4/4；run02 曾 BLOCKED 登记，Q-T-01 已解除；OBS-26 会话态不对称=②既有 R-3 非新增） |
| expiry F-07-AC-01 迁移 bump+规则（必需）| project-012 断言 A | 补测/选中 | PASS run01 | ③实测 | 有效 | 满足 |
| expiry F-07-AC-02 导出同构+deviceId 断言（必需）| project-018 P0 | 抽样/选中 | PASS run01 | ③实测（剪贴板真实回读 3072 字节逐键断言） | 有效 | 满足 |
| expiry F-07-AC-03 analytics 导出（必需）| project-018 断言 C | 抽样/选中 | PASS run01 | ③实测 | 有效 | 满足 |
| expiry F-07-AC-04 备份字段齐全（必需）| project-018 断言 B | 抽样/选中 | PASS run01 | ③实测 | 有效 | 满足 |
| expiry F-07-AC-05 密钥不进导出（必需）| project-018 断言 D | 抽样/选中 | PASS run01 | ③实测（预置测试密钥后导出，`sk-` 0 命中） | 有效 | 满足 |
| expiry F-07-AC-07/DoD52 隐私授权（必需）| project-022 P1 | 抽样/选中 | PASS run02 | ③实测（requirePrivacyAuthorize mock 两态+剪贴板真实读写+哨兵法） | 有效 | 满足（A~E 5/5） |
| expiry F-07-AC-12 App 备份含 todo（必需）| project-018 断言 F | 抽样/选中 | PASS run01 | ③实测 | 有效 | 满足 |
| expiry F-07-AC-13 清空取消/失败（同 F-05-AC-11）| project-020 | 同上 | PASS run02 | 同上 | 有效 | 满足 |
| expiry F-07-AC-14 清空成功失效（同 F-05-AC-12）| project-019 | 同上 | PASS run02 | 同上 | 有效 | 满足 |
| expiry F-01-AC-11 筛选空态+摘要（必需）| expiry-002/003 P1 | 抽样/选中 | PASS run03 | ③实测 | 有效 | 满足（2+3=5/5） |
| expiry F-01-AC-12/F-04-AC-05 删分类修正（必需）| expiry-004 P2 | 原未选→run05 实测 | PASS run05 | ③实测（lastCategory 清 null 存储读数+空自定义分类删除） | 有效 | 满足（A~D 4/4） |
| expiry F-01-AC-13 已处理开关（必需）| expiry-005 P2 | **补测**/选中 | PASS run03 | ③实测（提醒中心真实终局流程构造 handledAt） | 有效 | 满足（A~C 3/3；OBS-11 按①原型口径判 PASS，字面差异留①） |
| expiry F-02-AC-25 提示条两路径（必需）| expiry-006 P1 + expiry-007 P0 | 抽样/选中（修复回归） | PASS run03（双路径） | ③实测（BUG-QA2-1 修复回归成立，对照 fix-qa2 bug1-expiry-post.log） | 有效 | 满足（2+4=6/6） |
| expiry F-03-AC-03 编辑回详情（必需）| expiry-008 P1 | 抽样/选中 | PASS run03 | ③实测 | 有效 | 满足（A~C 3/3；OBS-13 无独立取消按钮=原生返回等价） |
| expiry F-03-AC-04/05 删除（必需）| expiry-009 P1 | 抽样/选中 | PASS run03 | ③实测（成功/取消/写失败三态） | 有效 | 满足（A~C 3/3） |
| expiry F-03-AC-06 日期无效详情（必需）| expiry-010 P2 | 原未选→run05 实测 | PASS run05 | ③实测（「日期无效」+编辑修正入口可达+无恢复提醒按钮） | 有效 | 满足（A~B 2/2） |
| expiry F-04-AC-03 分类弹层负向（必需）| expiry-011 P2 | 原未选→run05 实测 | PASS run05 | ③实测（取消/遮罩/创建失败留名可重试） | 有效 | 满足（A~B 2/2） |
| expiry F-06-AC-06 提醒空态如实（必需）| expiry-012 P2 | 采信/已批核 | **PASS（采信）**批核组 3 | ②采信：`fix-wf3/gate-2-minicheck.txt:153`「提醒中心空态按原因分叉」（2026-11-14 18:44 终态 minicheck） | 主理人 2026-11-15 批核 credit-audit-20261115.md（终态件为准，root 快照不采） | 满足（2 断言静态可判定，采信） |
| ledger F-01-AC-01~03b/11/16 首页摘要族（必需）| ledger-001 P0 | 抽样/选中 | PASS run04 | ③实测（三组种子） | 有效 | 满足（A~G 7/7） |
| ledger F-01-AC-10/13 删除回来源（必需）| ledger-005 P1 | 抽样/选中 | PASS run04 | ③实测（真实二次确认+取消+分类详情路径） | 有效 | 满足（A~C 3/3；OBS-18 neverUsed 分支优先口径） |
| ledger F-01-AC-12 编辑返回恢复筛选（必需）| ledger-004 断言 C | 抽样/选中 | PASS run04 | ③实测（统计三条件保留+移出不残留） | 有效 | 满足 |
| ledger F-02-AC-03/04/05/06/16 保存与金额边界（必需）| ledger-002 P0 | 抽样/选中 | PASS run01 | ③实测 | 有效 | 满足（A~F 6/6；D 的「0」提示=范围文案经 Q-T-04 裁定 B1.3 口径认可，不记缺陷，AC 表述微调留①） |
| ledger F-02-AC-14/22/23 备注弹窗（必需）| ledger-003 P1 | 抽样/选中 | PASS run04 | ③实测（五情形+真实 input 事件） | 有效 | 满足（A~E 5/5；OBS-16 UTF-16 口径=R-7 需求侧） |
| ledger F-02-AC-20 编辑回详情（必需）| ledger-004 P1 | 抽样/选中 | PASS run04 | ③实测 | 有效 | 满足（A~C 3/3） |
| ledger F-02-AC-21 去设置保活（必需）| ledger-008 P1 | 抽样/选中 | PASS run04 | ③实测（缺密钥不跳转+计数替身证不自动录音选图） | 有效 | 满足（A~C 3/3；OBS-19/20 文案与筛选口径） |
| ledger F-05-AC-08/A13 D-201 边界（必需）| ledger-006 P0 | 抽样/选中 | PASS run04 | ③实测（双箭头真禁用+越界 toast+恢复出口） | 有效 | 满足（A~C 3/3） |
| ledger F-05 stats 修复关联（必需）| ledger-007 P1 | 抽样/选中（修复回归） | PASS run04 | ③实测（34rpx→26rpx 降档实测 17px→13px） | 有效 | 满足（A~D 4/4） |
| ledger F-06-AC-07 模块清空范围（必需）| ledger-009 P0 | 抽样/选中 | PASS run04 | ③实测（R-1 回归，对照 fix-wf3 verify-ledger-module.log） | 有效 | 满足（A~E 5/5） |
| ledger F-06-AC-08 空库禁用（必需）| ledger-009 断言 D | 抽样/选中 | PASS run04 | ③实测（disabled=true 置灰） | 有效 | 满足 |
| ledger F-06-AC-12 清空失败如实（必需）| ledger-009 断言 E | 抽样/选中 | PASS run04 | ③实测（写失败注入+原账仍在+可重试） | 有效 | 满足 |
| ledger F-06-AC-13 记账来源返回（必需）| ledger-008 断言 C | 抽样/选中 | PASS run04 | ③实测 | 有效 | 满足 |
| R-1 ledger 表单/识别失效（必需，修复回归）| ledger-011 P1 | 抽样/选中 | PASS run04 | ③实测（表单/采集页/范围隔离三处修复点成立，对照 fix-wf3 verify-r1.log+verify-ledger-module.log） | 有效 | 满足（A~D 4/4；OBS-22 未确认单次观测如实披露） |
| B3 两行（必需）| ledger-010 P2 | 原未选→run05 实测 | PASS run05 | ③实测（数量行=真实条数+备份说明逐字） | 有效 | 满足（A~B 2/2；OBS-30 措辞口径） |
| todo F-01-AC-15/16 草稿/重新开始（必需）| todo-002 P1 | 抽样/选中 | PASS run03 | ③实测（取消/确认两分支+多入口共享草稿+滚动保活） | 有效 | 满足（A~E 5/5） |
| todo F-01-AC-17 编辑隔离（必需）| todo-003 P2 | 采信/已批核 | **PASS（采信）**批核组 4 | ②采信：`fix-wf3/gate-0-npm-test.txt:2978` `ok 494 - D-203 · 按 id 隔离：编辑 B 的草稿不影响新建草稿 A（F-01-AC-17）`（终态 690/690，fail=0） | 主理人 2026-11-15 批核 credit-audit-20261115.md（改后重跑终态套件） | 满足（3 断言，采信） |
| todo F-01-AC-20 保存失败/对象消失（必需）| todo-004 P1 | 抽样/选中 | PASS run03 | ③实测（写失败注入+对象已消失不偷偷另建） | 有效 | 满足（A~C 3/3） |
| todo F-01-AC-21/F-02-AC-17/D-207 居中（必需）| todo-005 P1 | 抽样+③独有/选中 | PASS run06 | ③实测（375 像素墨迹 Δ=0.00/0.31px+几何对称；A 的 390 口径按视口约束不可复现已如实登记，②390 实测 103px 留白作出处） | 有效 | 满足（A~D 4/4） |
| todo F-01-AC-07/D-168 权限三件套（必需）| todo-011 P2 | 原未选→run05 实测 | PASS run05 | ③实测（authorize 拒绝替身+openSetting 计数+缺密钥置灰+手填保存） | 有效 | 满足（A~E 5/5；真机麦克风授权=L3，mock 仅证模拟分支） |
| todo F-02-AC-13 筛选空态（必需）| todo-006 P2 | 原未选→run05 实测 | PASS run05 | ③实测（两组种子） | 有效 | 满足（A~B 2/2） |
| todo F-07-AC-01 区块两动作（必需）| todo-007 断言 A | 抽样/选中 | PASS run03 | ③实测 | 有效 | 满足 |
| todo F-07-AC-02 导出复制（必需）| todo-007 断言 B | 抽样/选中 | PASS run03 | ③实测（剪贴板真实回读+同构断言） | 有效 | 满足（分享面板=L3 边界如实） |
| todo F-07-AC-04 清空范围隔离（必需）| todo-008 断言 E | 抽样/选中（修复回归） | PASS run03 | ③实测（BUG-QA2-2 回归成立，对照 fix-qa2 bug2-todo-post.log） | 有效 | 满足 |
| todo F-07-AC-05 导出同构（必需）| todo-007 断言 B/C | 抽样/选中 | PASS run03 | ③实测 | 有效 | 满足 |
| todo F-07-AC-08 不含密钥/其他数据（必需）| todo-007 断言 C | 抽样/选中 | PASS run03 | ③实测（逐关键字扫描 0 命中） | 有效 | 满足 |
| todo F-07-AC-09/12 设置来源返回（必需）| project-016 P1 | 抽样/选中 | PASS run02 | ③实测（tab/滚动/草稿保活+导出取消） | 有效 | 满足（A~C 3/3） |
| todo F-07-AC-10 清空会话失效（必需）| todo-008 P0 | 抽样/选中（修复回归） | PASS run03 | ③实测 | 有效 | 满足（A~E 5/5） |
| todo F-07-AC-11 清除已完成（必需）| todo-009 P2 | 采信/已批核 | **PASS（采信）**批核组 5 | ②采信：`fix-wf3/gate-0-npm-test.txt` `ok 598 - 清除已完成→未完成条目不受影响`（终态 690/690） | 主理人 2026-11-15 批核 credit-audit-20261115.md | 满足（3 断言，采信） |
| todo F-07-AC-14 全量清空失效（必需）| project-019 断言 F/G | 抽样/选中 | PASS run02 | ③实测 | 有效 | 满足 |
| R-2 空库幂等（必需，修复回归）| todo-010 P1 | 抽样/选中 | PASS run03 | ③实测（对照 fix-wf3 sim/verify-r2.log 读数逐项复现） | 有效 | 满足（A~D 4/4） |
| weight F-02-AC-10~15 记一次族（必需）| weight-001 P0 | 抽样/选中 | PASS run01 | ③实测 | 有效 | 满足（A~F 6/6） |
| weight F-02-AC-11 单位确认（必需）| weight-002 P1 | 抽样/选中 | PASS run04 | ③实测（真实二次确认框逐字「135 将表示 135 公斤」） | 有效 | 满足（A~C 3/3） |
| weight F-04 MA7 呈现（必需，修复回归）| weight-003 P0 | 抽样/选中 | PASS run04 | ③实测（像素扫描+图例+Y 轴含 m7+全记录口径+单条反证；视觉席两条 pass 互证；对照 fix-qa2 bug4-weight-stats-post.log） | 有效 | 满足（A~F 6/6；OBS-23 虚线精确拆分不可测口径边界） |
| weight F-04-AC-10/11/16/17/18 趋势族（必需）| weight-004 P1 | 抽样/选中 | PASS run04 | ③实测 | 有效 | 满足（A~F 6/6） |
| weight F-05-AC-15/16 目标草稿（必需）| weight-006 P2 | 采信/已批核 | **PASS（采信）**批核组 6 | ②采信：`fix-wf3/gate-0-npm-test.txt` `ok 536 - 设置·目标草稿隔离`（终态 690/690） | 主理人 2026-11-15 批核 credit-audit-20261115.md（E2E-BUG-weight-001 与本组断言面不相交，缺陷立案时已核查，采信不撤销） | 满足（4 断言，采信） |
| weight F-07-AC-14/17 设置返回（必需）| weight-007 P1 | 抽样/选中 | **PASS run07**（run=20261116-01，f58189c；A~D 4/4） | ③实测（run07 复裁回归：②修复 DEV-fix-20261115-01-R1 补趋势页顶栏常驻「设置」入口后新入口实测——同实例 pageId 不变、rangeKey 90 保持、scrollTop 120 精确恢复、重算与独立手算逐项吻合；历史 run04〔e848f53〕：A 不成立=趋势页缺①原型 `prototype/index.html:12384` 已定义的顶栏「设置」入口→「从趋势进设置返回保窗口」不可达，B/C/D PASS、恢复机制本体有效=同实例往返 scrollTop 原样恢复——保留为历史事实与缺陷 A 区证据，不覆盖） | 有效；**E2E-BUG-weight-001=regressed**（2026-11-16 ③回归 PASS，②行政关单待办） | **满足**（A~D 4/4，run07；AC-14/17 转满足，2026-11-16 复裁确认〔verdict-20261116-reverdict.md〕） |
| weight F-07-AC-19 全量清空后空态（必需）| project-019 断言 C | 抽样/选中 | PASS run02 | ③实测 | 有效 | 满足 |
| weight 空态设置入口（必需，B4 补齐）| weight-005 P1 | 抽样/选中 | PASS run04 | ③实测（空态+设置入口+返回回空态+记一笔出口） | 有效 | 满足（A~C 3/3；OBS-24 模块空态文案=①原型逐字） |
| kit F-01 目录/搜索/兼容（必需）| kit-001 P1 | 抽样/选中 | PASS run01 | ③实测（29 项目录+搜索三词+3 代表页往返+console 零 error+零 setStorage）+②采信其余 7 页（批核组 7） | 有效；采信部分=主理人 2026-11-15 批核 credit-audit-20261115.md（b74b663 后 kit 页零改动）；run06 375 补拍不重复计数 | 满足（A~E 5/5 实测+7 页采信） |
| 跨模块闭环现算（③独有，必需）| project-023 P0 | ③独有/选中 | PASS run05 | ③实测（四笔真实写+四卡逐笔现算+不覆盖模块态） | 有效 | 满足（A~E 5/5） |

## ②采信明细（v1.1：批核已生效）

> 7 组全部经主理人「验得真」2026-11-15 批核（`cycles/TEST-project-20261115-01/credit-audit-20261115.md`），状态由「候选」转「已批准采信」。批核要点：②交接基线 8e2ab07=③实测基线 e848f53 同链；终态锚取子目录终态件（`fix-wf3/gate-0` 690/690 与 `fix-wf3/gate-2` minicheck 2026-11-14 18:44），root 下 `*-final.txt` 为批中期快照不采（交接反馈已登记②）；版本适用性=两轮 fix 生产 diff 与各采信面相交性逐组核对在案。

| AC/断言 | ②TC及原路径/证据 | 来源周期/原编号锚↔当前TC/断言 | 原需求/代码/测试/构建/环境版本 | 当前无影响依据与实际边界 | 未抽中理由 | 审核人/日期/采信状态 |
|---|---|---|---|---|---|---|
| F9.8/A20 连点不叠加/不重复导航/仍可操作（3 断言） | qa-batch1 `tests/DEV-project-20261113-01/qa-batch1/qa1-agg-run.log:11` + test-record.md A20 行 | DEV-project-20261113-01 / qa-batch1 A20 ↔ project-011 A/B/C | 需求 2026-11-06-3 / code 9b19494 / 模拟器 390×844 automator | fix-qa2 对 overview 仅 wxss 样式；fix-wf3 未触 overview 行为文件；③ smoke project-002/003 同面实测佐证 | P2 低风险+②运行态证据完整 | 主理人 / 2026-11-15 / **已批准采信** |
| data-model §5.2 v4 代码写回→v5 读残留丢弃（2 断言） | qa-batch1 `test-record.md:51` TC-209 + qa2-v4v5-roundtrip.log（/tmp 隔离副本双段） | DEV-…-01 / qa-batch1 TC-209 ↔ project-013 A/B | code 9b19494 + 1a00e72 双段 / node 隔离副本 wx 桩 | `utils/storage.js`/`utils/core.js` 两轮 fix 零改动（git diff 文件清单核对在案） | P2 低风险+隔离副本证据完整 | 主理人 / 2026-11-15 / **已批准采信** |
| expiry F-06-AC-06 空态文案/不写「都在保质期内」（2 断言，静态可判定部分） | `fix-wf3/gate-2-minicheck.txt:153`「提醒中心空态按原因分叉」+ wf3-correct AC 抽查行 | DEV-…-01 / minicheck r31 重锚+wf3-correct ↔ expiry-012 A/B | code 8e2ab07 终态 minicheck（2026-11-14 18:44）188 项全绿 | 以终态 minicheck 为准（root `green-minicheck-final`=11-13 批中快照不采）；文案断言静态可判定 | P2 低风险；静态证据完整适用 | 主理人 / 2026-11-15 / **已批准采信** |
| todo F-01-AC-17 编辑按 id 隔离（3 断言） | `fix-wf3/gate-0-npm-test.txt:2978` `ok 494 - D-203 · 按 id 隔离：编辑 B 的草稿不影响新建草稿 A（F-01-AC-17）`（文件 `miniprogram/tests/t-todo-001-pages.test.js` 在运行 glob 内） | DEV-…-01 / t-todo-001 单测 ↔ todo-003 A/B/C | 终态 690/690，fail=0 / node --test | fix-wf3 曾改 todo-store（R-2 草稿下沉），但采信锚定在改后重跑的终态套件，证据即终态基线 | P2 低风险+单测可证伪 | 主理人 / 2026-11-15 / **已批准采信** |
| todo F-07-AC-11 清除已完成（3 断言） | 同上文件 `ok 598 - 清除已完成→未完成条目不受影响` | DEV-…-01 / t-todo-001 ↔ todo-009 A/B/C | 同上 | 同上（清空链 fix 恰为覆盖面修复增强，证据时点在修复轮前；终态套件在其后重跑全绿） | P2 低风险 | 主理人 / 2026-11-15 / **已批准采信** |
| weight F-05-AC-15/16 目标草稿隔离/清除（4 断言） | 同上文件 `ok 536 - 设置·目标草稿隔离`（文件 `t-weight-001-pages.test.js` 在 glob 内） | DEV-…-01 / t-weight-001 ↔ weight-006 A/B/C/D | 终态 690/690 / node --test | fix-qa2 改 `pages/weight/stats.*`（MA7），目标草稿断言在 add/settings 面，不相交；E2E-BUG-weight-001=趋势入口路径，与本组断言面不相交（缺陷立案时已核查），**采信不撤销** | P2 低风险+单测可证伪 | 主理人 / 2026-11-15 / **已批准采信** |
| kit 其余 7 工具页往返（grid/photo/beads/kinship/qr/unit 等，7 页断言） | `tests/…/kit/kit-regression-summary.txt` + `kit-9-tools-regression.{json,log}`（T-kit-001 @97c4ee7 工作区执行，对应提交 b74b663，十页 10/10+console 零 error+零 setStorage） | DEV-…-01 / T-kit-001 ↔ kit-001 抽样剩余部分（kit 第 10 页=③冒烟已测页去重后计 7） | code 97c4ee7→b74b663 / 模拟器 CLI 真点 | `git log 97c4ee7..8e2ab07 -- pages/kit/` 仅 b74b663（T-kit-001 自身）→ kit 页在②终态与 97c4ee7 期零差异 | core 抽样 30%（三类代表③自测）+采信 7 页=10 页全覆盖 | 主理人 / 2026-11-15 / **已批准采信** |

- 采信合计（批核生效）：**7 组 / 24 断言**（project-011×3、project-013×2、expiry-012×2、todo-003×3、todo-009×3、weight-006×4、kit×7）；涉及 6 个③TC + kit-001 页族补充
- ②补充证据（qa-batch0 存储侧 M1~M11/export 契约/v4 e2e 等，约 28 断言）随③必测 TC 并行留证，不计入采信分母（③实测主断言为准）——维持 v1.0 口径
- 采信互斥核对：weight-006（采信）与 weight-007（v1.1 时点 FAIL；v1.2 复裁终态 PASS，缺陷已 regressed）断言面不相交（批核组 6 已核查）→ 采信维持、缺陷独立立案；其余采信面与六轮执行零冲突，无撤销事件

## 双向映射登记（v1.1 正式登记，素材=批核文件第四节）

正向：③TC → ②证据锚

| ③TC | ②证据锚（原文件/行或用例号） |
|---|---|
| project-011 | `qa-batch1/qa1-agg-run.log:11`（A20） |
| project-013 | `qa-batch1/test-record.md:51`（TC-209） |
| expiry-012 | `fix-wf3/gate-2-minicheck.txt:153` |
| todo-003 | `fix-wf3/gate-0-npm-test.txt:2978`（ok 494） |
| todo-009 | `fix-wf3/gate-0-npm-test.txt`（ok 598） |
| weight-006 | `fix-wf3/gate-0-npm-test.txt`（ok 536） |
| kit-001 页族 | `kit/kit-regression-summary.txt`（+kit-9-tools-regression.{json,log}，b74b663） |

反向：②证据锚 → ③TC

| ②证据锚 | ↔③TC |
|---|---|
| A20（qa1-agg-run.log:11） | project-011 |
| TC-209（test-record.md:51） | project-013 |
| minicheck 提醒空态锚（gate-2:153） | expiry-012 |
| ok 494 / ok 536 / ok 598（gate-0-npm-test.txt） | todo-003 / weight-006 / todo-009 |
| T-kit-001（kit-regression-summary，b74b663） | kit-001 页族 |

## 最终五态对账（66 TC 逐条核销，v1.1；v1.2 复裁终态同步 weight-007）

> run 缩写见「断言与证据映射」表头。断言命中=该 TC 必需断言实测命中数（采信行=批核断言面）。五态取每 TC 周期最新适用事实。

**project 模块（24 条）**

| TC | 五态 | 断言命中 | 来源/采信锚 | 备注（N-A/差异/处置） |
|---|---|---|---|---|
| project-001 P0 | PASS | A~E 5/5 | run01 | — |
| project-002 P0 | PASS | A~E 5/5 | run01 | F17 运行时样式读数+视觉席 pass 互证 |
| project-003 P0 | PASS | A~D 4/4 | run01 | — |
| project-004 P1 | PASS | A~E 5/5 | run02 | OBS-10（390 下可滚动余量弱，pageId 主证） |
| project-005 P1 | PASS | A~C 3/3 | run02 | 附带静态断言 F9.6 已由主理人静态核验闭环（AC 级，不占 TC 断言数） |
| project-006 P1 | PASS | A~D 4/4 | run02 | — |
| project-007 P1 | PASS | A~F 6/6 | run02 | 组 C 追加历史月使 AC-E 可执行（读数双次实测不变） |
| project-008 P1 | PASS | A~D 4/4 | run02 | OBS-8 撤销条拆两路取证（方法学边界非缺陷） |
| project-009 P1 | PASS | A~F 6/6 | run02 | — |
| project-010 P0 | PASS | A~E 5/5 | run02 | — |
| project-011 P2 | PASS（采信） | 3 断言 | 批核组 1：qa1-agg-run.log:11 | 原「未选（采信候选）」→批核生效 |
| project-012 P0 | PASS | A~F 6/6 | run01 | ②Node 桩证据作补充不计采信 |
| project-013 P2 | PASS（采信） | 2 断言 | 批核组 2：test-record.md:51 | 原「未选（采信候选）」→批核生效 |
| project-014 P0 | PASS | A~E 5/5 | run02 | OBS-7（390 chips 换行，热区判据归 024 已测） |
| project-015 P1 | PASS | A~C 3/3 | run02 | OBS-6（「已到期」用词=①既定口径） |
| project-016 P1 | PASS | A~C 3/3 | run02 | — |
| project-017 P1 | PASS | A~D 4/4 | run02 | — |
| project-018 P0 | PASS | A~G 7/7 | run01 | — |
| project-019 P0 | PASS | A~I 9/9 | run02 | — |
| project-020 P0 | PASS | A~D 4/4 | run02 | T-9 互斥绕行=OBS-9 解锁路径来源 |
| project-021 P1 | PASS | A~D 4/4 | run04（run02 曾 BLOCKED 登记） | 条件项 Q-T-01 经 OBS-9 路径+主理人授权解锁，attempt-2 终次；OBS-26=②既有 R-3 非新增 |
| project-022 P1 | PASS | A~E 5/5 | run02 | — |
| project-023 P0 | PASS | A~E 5/5 | run05 | ③独有跨模块闭环 |
| project-024 P1 | PASS | P1~P15 15/15 | run06 | ③独有 375×812（主理人裁决①：机型分辨率口径，windowWidth=375 有效判据、windowHeight=721 结构性常量）；键盘态「如可」不适用已留事实图 |

**expiry 模块（12 条）**

| TC | 五态 | 断言命中 | 来源/采信锚 | 备注 |
|---|---|---|---|---|
| expiry-001 P0 | PASS | A~E 5/5 | run01 | — |
| expiry-002 P1 | PASS | A~B 2/2 | run03 | — |
| expiry-003 P1 | PASS | A~C 3/3 | run03 | — |
| expiry-004 P2 | PASS | A~D 4/4 | run05 | 原「未选（round-2 候选）」→run05 实测 |
| expiry-005 P2 | PASS | A~C 3/3 | run03 | 补测档；业务态经提醒中心真实终局流程构造；OBS-11 按①原型口径 PASS（AC 字面微调候选留①） |
| expiry-006 P1 | PASS | A~B 2/2 | run03 | — |
| expiry-007 P0 | PASS | A~D 4/4 | run03 | BUG-QA2-1 回归成立 |
| expiry-008 P1 | PASS | A~C 3/3 | run03 | OBS-13（无独立取消按钮=原生返回等价） |
| expiry-009 P1 | PASS | A~C 3/3 | run03 | — |
| expiry-010 P2 | PASS | A~B 2/2 | run05 | 原「未选（round-2 候选）」→run05 实测 |
| expiry-011 P2 | PASS | A~B 2/2 | run05 | 原「未选（round-2 候选）」→run05 实测 |
| expiry-012 P2 | PASS（采信） | 2 断言 | 批核组 3：gate-2-minicheck.txt:153 | 原「未选（采信候选）」→批核生效（静态文案断言面） |

**ledger 模块（11 条）**

| TC | 五态 | 断言命中 | 来源/采信锚 | 备注 |
|---|---|---|---|---|
| ledger-001 P0 | PASS | A~G 7/7 | run04 | — |
| ledger-002 P0 | PASS | A~F 6/6 | run01 | D 的「0」提示=范围文案：Q-T-04 已裁定 B1.3 口径认可不记缺陷；AC F-02-AC-06 表述微调留① |
| ledger-003 P1 | PASS | A~E 5/5 | run04 | OBS-16（UTF-16 口径=R-7） |
| ledger-004 P1 | PASS | A~C 3/3 | run04 | — |
| ledger-005 P1 | PASS | A~C 3/3 | run04 | OBS-18（neverUsed 分支优先口径） |
| ledger-006 P0 | PASS | A~C 3/3 | run04 | — |
| ledger-007 P1 | PASS | A~D 4/4 | run04 | — |
| ledger-008 P1 | PASS | A~C 3/3 | run04 | OBS-19/20（文案与首页筛选口径） |
| ledger-009 P0 | PASS | A~E 5/5 | run04 | R-1 回归成立；OBS-21（范围声明位置口径） |
| ledger-010 P2 | PASS | A~B 2/2 | run05 | 原「未选（round-2 候选）」→run05 实测；OBS-30 措辞口径 |
| ledger-011 P1 | PASS | A~D 4/4 | run04 | R-1 回归成立；OBS-22（未确认单次观测如实披露） |

**todo 模块（11 条）**

| TC | 五态 | 断言命中 | 来源/采信锚 | 备注 |
|---|---|---|---|---|
| todo-001 P0 | PASS | A~E 5/5 | run01 | — |
| todo-002 P1 | PASS | A~E 5/5 | run03 | — |
| todo-003 P2 | PASS（采信） | 3 断言 | 批核组 4：gate-0-npm-test.txt:2978（ok 494） | 原「未选（采信候选）」→批核生效 |
| todo-004 P1 | PASS | A~C 3/3 | run03 | OBS-15（对象消失提示触达路径偏长，未违反 AC） |
| todo-005 P1 | PASS | A~D 4/4 | run06 | A 的 390 口径按本轮视口约束不可复现，如实登记（②390 实测留白 103px 仅登记出处）；375 像素墨迹 Δ=0.00/0.31px |
| todo-006 P2 | PASS | A~B 2/2 | run05 | 原「未选（round-2 候选）」→run05 实测 |
| todo-007 P0 | PASS | A~G 7/7 | run03 | D 真机分享面板=L3 登记 |
| todo-008 P0 | PASS | A~E 5/5 | run03 | BUG-QA2-2 回归成立；OBS-12（确认文案更完整） |
| todo-009 P2 | PASS（采信） | 3 断言 | 批核组 5：gate-0-npm-test.txt（ok 598） | 原「未选（采信候选）」→批核生效 |
| todo-010 P1 | PASS | A~D 4/4 | run03 | R-2 回归成立 |
| todo-011 P2 | PASS | A~E 5/5 | run05 | 原「未选（round-2 候选）」→run05 实测；真机麦克风授权=L3 |

**weight 模块（7 条）**

| TC | 五态 | 断言命中 | 来源/采信锚 | 备注 |
|---|---|---|---|---|
| weight-001 P0 | PASS | A~F 6/6 | run01 | — |
| weight-002 P1 | PASS | A~C 3/3 | run04 | — |
| weight-003 P0 | PASS | A~F 6/6 | run04 | BUG-QA2-4 回归成立（视觉席两条 pass 互证）；OBS-23 |
| weight-004 P1 | PASS | A~F 6/6 | run04 | — |
| weight-005 P1 | PASS | A~C 3/3 | run04 | OBS-24（模块空态文案=①原型逐字） |
| weight-006 P2 | PASS（采信） | 4 断言 | 批核组 6：gate-0-npm-test.txt（ok 536） | 原「未选（采信候选）」→批核生效；与 E2E-BUG-weight-001 断言面不相交，不撤销 |
| weight-007 P1 | **PASS** | **A~D 4/4** | **run07**（run=20261116-01，f58189c）；历史 run04 | v1.2 复裁终态：②修复 DEV-fix-20261115-01-R1 补趋势页顶栏常驻「设置」入口→③回归 run07 新入口实测 A~D 4/4 PASS（同实例 scrollTop 120 精确恢复+重算与独立手算逐项吻合）→**E2E-BUG-weight-001=regressed**（②行政关单待办）；run04 FAIL（e848f53，A 不成立）保留为历史事实与缺陷 A 区证据，不覆盖 |

**kit 模块（1 条）**

| TC | 五态 | 断言命中 | 来源/采信锚 | 备注 |
|---|---|---|---|---|
| kit-001 P1 | PASS | A~E 5/5 | run01 | ③实测 3 代表页+目录+搜索；其余 7 工具页采信（批核组 7，b74b663）；run06 375 补拍（5 段滚动+横向 chips）不重复计数、不改判 |

**最终合计（核销式）**

| 口径 | 计数 | 核销 |
|---|---|---|
| ③实测唯一 TC | 60 | run01 10 + run02 14 + run03 12 + run04 15（含 project-021 解锁终态，run02 的 BLOCKED 登记不重复计）+ run05 7 + run06 2（kit-001 补拍不计）= 60；run07（regress-1，f58189c）重测 5 条既有 TC，不新增分母 |
| 实测五态 | **PASS 60 / FAIL 0** | weight-007 于 run07 回归转 PASS（v1.1 时点 PASS 59 / FAIL 1；run04 FAIL 保留历史）；60+0=60 ✓ |
| 采信 TC | 6 | project-011/013、expiry-012、todo-003/009、weight-006（kit 页族断言并入 kit-001 行，不另计 TC） |
| **周期五态合计** | **PASS 66 / FAIL 0 / BLOCKED 0 / NOT-RUN 0 / N-A 0** | **66+0=66=唯一 TC 总数 ✓**（60 实测 PASS+6 采信 PASS=66；v1.1 时点 65/1→复裁终态 66/0，依据=run07 出口对账表+verdict-20261116-reverdict.md） |

- 分母自洽：60（实测）+6（采信）=66 ✓；与 v1.0 口径衔接：54 必测全执行 + 原 12 未选中 6 条（round-2 候选）于 run05 实测、6 条（采信候选）批核生效 = 54+12=66 ✓；P0 21 全 PASS、P1 32 全 PASS（weight-007 于 run07 回归转 PASS）=**53/53** ✓；补测档 expiry-005 PASS ✓
- 与批核时分母口径（credit-audit-20261115.md「PASS 57+6=63 / FAIL 1 / NOT-RUN 2」）衔接：其后配合轮 run06 落地 project-024/todo-005 双 PASS（kit-001 补拍不计）→ v1.1 终值 PASS 65 / FAIL 1；v1.2 复裁回归轮 run07 后终值 **PASS 66 / FAIL 0**，NOT-RUN 清零；AC 级 N/A 清单 12 项维持（不计通过）
- 注：F9.6（AC 级静态断言）由主理人静态核验闭环，不计入 66 TC 分母（v1.1 补登，见断言映射表该行）

## 差异与处置登记（v1.0 口径 → 执行终态）

1. **原「未选 12 条」的去向**：6 条 round-2 候选（expiry-004/010/011、ledger-010、todo-006/011，v1.0 标「无据不采信」）于 run05 由主理人派发实测、全部 PASS——**非采信顶替，是实测闭环**；6 条采信候选（project-011/013、expiry-012、todo-003/009、weight-006）经批核生效。v1.0「必测 54/未选 12」设计口径无计划外偏差。
2. **project-021 状态迁移**：run02 按 v1.0 条件项口径登记 BLOCKED（Q-T-01 mock 互斥未解除）→run04 经 OBS-9 候选解除路径（应用上下文键名分支注入×IDE mock 可共存，主理人本批授权）解锁执行 PASS（attempt-2 终次）。周期五态取最新适用事实=PASS。
3. **weight-007 FAIL→v1.2 复裁终态 PASS**：v1.1 时点=唯一产品缺陷 E2E-BUG-weight-001 open（run04 FAIL，e848f53）；同断言采信互斥已核（weight-006 采信不撤销）；P1 FAIL 阻塞最终通过门禁→原裁决 verdict=不通过（2026-11-15）。**v1.2 复裁终态（2026-11-16）**：②修复 DEV-fix-20261115-01-R1（基线 f58189c，趋势页顶栏常驻「设置」入口）交付+③回归 run=20261116-01/regress-1 A~D 4/4 PASS→复裁 verdict=**通过**（verdict-20261116-reverdict.md，替代 2026-11-15 不通过）；E2E-BUG-weight-001=**regressed**（有适用回归证据，不再构成未解决产品缺陷；②行政关单待办单列，不重跑、不等行政状态）。
4. **kit-001 补拍**：run06 的 375 视口补拍（目录滚动 5 段+横向 chips）按「补拍不覆盖原图、不重复计数、不改判」处理，主断言维持 run01 PASS。
5. **F9.6 埋点零新增（静态必需断言）**：v1.0 映射挂靠「project-005 附带」，test-cases project-005 本体无该断言条目、六份 results 无静态 grep 执行行——v1.1 首版如实登记为「待补验」缺口；**同日已闭环**：主理人 2026-11-15 只读 grep 静态核验三点齐证（pages/overview/ 零上报+index.js:6 注释、home_view 唯一上报点=pages/home/index.js:128、wx.reportEvent 唯一通道=utils/track.js:112 且无新增事件）→ **满足（静态核验）**，AC 计入满足面（102/104）；核验方式=主理人静态 grep（非执行席 run），登记于断言映射表 F9.6 行。

## AC 汇总

> 按断言事实登记；「满足」=全部必需断言 PASS（③实测或已批核采信）或静态核验闭环且必测通过；FAIL 不因正向通过判满足；最终三态验收结论由裁决官出。

| AC-ID（族） | 全部必需断言是否充分 | ③必测是否通过 | AC结论 | 可选项遗留/解除条件 |
|---|---|---|---|---|
| project F9.1~F9.8 + A16~A31（21 条） | 充分（F9.6 已由主理人静态核验闭环，2026-11-15 补登） | 22 TC PASS（实测）+2 TC PASS（采信）+F9.6 静态核验满足 | **满足 21** | 胶囊点击断言→Q-T-02 NOT-RUN 登记（N/A 清单） |
| expiry F-01/F-02/F-03/F-04/F-06（11 条） | 充分 | 11 TC PASS（实测）+1 采信（expiry-012） | **满足 11** | F-01-AC-13 字面微调候选留①（OBS-11） |
| expiry F-05/F-07（13 条） | 充分 | project-015/018/019/020/021/022 全 PASS | **满足 13** | — |
| ledger F-01/F-02/F-05/F-06（24 条） | 充分 | 11 TC 全 PASS | **满足 24** | F-02-AC-06 表述微调留①（Q-T-04 裁定） |
| todo F-01/F-02/F-07（17 条） | 充分 | 9 TC PASS（实测）+2 采信 | **满足 17** | 真机分享面板/麦克风授权=L3 |
| weight F-02/F-04/F-05（14 条） | 充分 | weight-001~005 PASS+006 采信 | **满足 14** | MA7 逐点口径→需求侧（现行口径已 PASS） |
| weight F-07（3 条） | 充分 | weight-007 A~D 全 PASS（run07，f58189c 新顶栏入口回归；v1.1 时点 run04 FAIL 为历史事实）；F-07-AC-19 由 project-019-C PASS | **满足 3**（AC-14/AC-17 随 weight-007 复裁回归 PASS 转满足，2026-11-16 复裁确认） | 原解除条件已达成（②修复 DEV-fix-20261115-01-R1+③回归 PASS）；E2E-BUG-weight-001=regressed，②行政关单待办 |
| kit F-01（1 条） | 充分（③实测+采信 7 页=10 页全覆盖） | kit-001 PASS | **满足 1** | S-1（剪贴板隐私说明）→需求侧/下一周期 |

- AC 满足合计：**104/104**（v1.2 复裁终态：weight F-07-AC-14/17 随 weight-007 A~D 回归 PASS〔run=20261116-01〕转满足，依据=verdict-20261116-reverdict.md；v1.1 时点 102/104）；N/A 清单 12 项维持不计通过

## 统计口径

- 设计覆盖：**104/104**（有用例映射的适用 AC 数/A）；不等于验收满足
- 验收满足：**104/104**（v1.2 复裁终态：未满足 0——weight F-07-AC-14/17 随 weight-007 A~D 回归 PASS〔run=20261116-01，f58189c〕转满足；F9.6 已由主理人静态核验闭环计入满足；v1.1 时点 102/104）
- 周期最终五态（66 TC）：**PASS 66（③实测 60=59+weight-007 复裁回归转 PASS〔run=20261116-01/regress-1〕+②采信 6）/ FAIL 0 / BLOCKED 0 / NOT-RUN 0 / N-A 0 = 66 ✓**（依据=rounds/regress-1/results-mini-20261116-01.md 出口对账表）
- ③实测执行通过率：**60/60**（分母=③实测唯一 TC；weight-007 终态取 run07 回归 PASS，run04 FAIL 保留历史）；采信另列不计入实测分母（kit 页族断言并入 kit-001 不重复计）；F9.6 为主理人静态核验（非 run），不计入实测分母
- P0/P1 必测通过：**53/53**（P0 21/21 全 PASS；P1 32/32——weight-007 于 run=20261116-01 回归转 PASS）；补测档 expiry-005 PASS
- **周期结论（v1.2 补）**：verdict=**通过**（2026-11-16 复裁，替代 2026-11-15 不通过；报告=`cycles/TEST-project-20261115-01/verdict-20261116-reverdict.md`）；E2E-BUG-weight-001=**regressed**（③回归 PASS〔run=20261116-01〕，②行政关单待办，不构成未解决产品缺陷）
- 重试/attempt 计数（保留原事实）：project-021 两 attempt（首轮 mock 语义错如实保留）；expiry-004 三 attempt（1/2 过程重跑、3 终次）；project-023 四 attempt（2/3 D 段方法误如实保留、4 终次）——均不改变唯一 TC 终态
- 周期统计取每 TC 最新适用事实，不把各轮相加；project-021 的 run02 BLOCKED 为历史登记（保留于 run02 results），终态取 run04 PASS；weight-007 的 run04 FAIL 为历史登记（保留于 run04 results 与缺陷 A 区），终态取 run07 PASS
- ③本次独立实测覆盖：**60 TC**；采信覆盖：6 TC 组+kit 页族（24 断言，批核生效）；③与②覆盖交集不相加（kit-001 自测 3 页+采信 7 页不重复计断言）
- 与②结论差异：**1 条**——E2E-BUG-weight-001（② t-weight-001 未覆盖「趋势→设置」来源路径=盲区根因，批核文件第三节已登记供②修复补用例）；2026-11-16 复裁登记：②本轮已补 3 用例（gate-1 ok 536/537/538）闭环该盲区，差异消除；其余② CONDITIONAL-PASS 的 L3/未验证清单项已逐项落入 N/A 清单/L3 登记/③独有实测

### 选集核对（分母对账·终态）

| 模块 | 唯一TC小计 | ③实测（分布） | 采信 | 实测五态 | 模块合计 |
|---|---|---|---|---|---|
| project | 24 | 22（run01 5 / run02 14 / run04 1〔021〕/ run05 1〔023〕/ run06 1〔024〕） | 2（011/013） | PASS 22 | PASS 24 |
| expiry | 12 | 11（run01 1 / run03 7 / run05 3） | 1（012） | PASS 11 | PASS 12 |
| ledger | 11 | 11（run01 1 / run04 9 / run05 1） | 0 | PASS 11 | PASS 11 |
| todo | 11 | 9（run01 1 / run03 5 / run05 2 / run06 1） | 2（003/009） | PASS 9 | PASS 11 |
| weight | 7 | 6（run01 1 / run04 5；007 终态取 run07〔=20261116-01，f58189c 重测，不新增分母〕） | 1（006） | PASS 6 | PASS 7 |
| kit | 1 | 1（run01；run06 补拍不重复计） | 页族断言并入 kit-001 | PASS 1 | PASS 1 |
| **合计** | **66** | **60** | **6** | **PASS 60 / FAIL 0** | **PASS 66 / FAIL 0** |

- 核对：60+6=66 ✓；run 逐轮唯一 TC：run01 10、run02 14（+021 BLOCKED 登记不计终态）、run03 12、run04 15（含 021 终态）、run05 7、run06 2（kit-001 补拍不计）→ 10+14+12+15+7+2=60 ✓；run07（regress-1，f58189c）重测 5 条既有 TC（weight-001/002/004/007、project-014）全 PASS、不新增分母，weight-007 终态取 run07 ✓；v1.0 冒烟 10 条全部在选中集内且全 PASS ✓

## 遗留与转交（周期收尾清单）

1. **产品缺陷（唯一）**：E2E-BUG-weight-001（`docs/testing/bugs/E2E-BUG-weight-001.md`）——weight-007-A：趋势页缺①原型已定义顶栏「设置」入口（run04 FAIL，e848f53，保留为历史事实与缺陷 A 区证据）→ ②修复 DEV-fix-20261115-01-R1（基线 f58189c）交付 → ③回归 run=20261116-01/regress-1 A~D 4/4 PASS → **③状态=regressed**（2026-11-16，不再构成未解决产品缺陷）；余项=②行政关单核对→主理人登记整链 closed（不重跑、不等行政状态阻塞验收）
2. **测试缺口**：无遗留——F9.6 埋点静态断言缺口已由主理人 2026-11-15 静态 grep 核验闭环（满足，AC 计入满足面：102/104→v1.2 复裁终态 104/104）
3. **观察项转交（已确认不立缺陷，入收尾转交清单）**：OBS-1（fab 遮挡 expiry 空态说明文字，390/375 双证+视觉定性，滚动后可见口径达标）、OBS-2（详情环心同义三行堆叠）、OBS-13（weight 录入取消/保存两键零间距，margin 被 .btn{margin:0} 覆盖）、OBS-14（todo 撤销条 375 折行未截断）、S-1（kit 复制无隐私前置，维持②登记口径）
4. **AC 表述微调候选（留①下一周期）**：F-02-AC-06（Q-T-04 裁定：金额 0 提示范围文案=B1.3 口径认可）；F-01-AC-13（OBS-11：AC 字面与①原型过滤口径不一致）
5. **②交接反馈**：root 下 `*-final.txt` 命名与内容不符（批中期快照），建议②收口件改名或 handoff 注明指路（credit-audit-20261115.md 第三节）
6. **L3/用户侧**：真机族（分享面板/麦克风授权/键盘推屏/进程级冷启动等）、胶囊点击（Q-T-02 未答复→NOT-RUN 登记）、A19 跨日重算；①既有未决（CONFIRM-01 三批/D11/D12/MA7/B14/B17）不属③阻塞

## 接收②证据时的核验

- 从 handoff-dev §二 AC 回链索引定位原 TC/run：qa-batch0/1/2 test-record、t003/t004 smoke、t-* 00-ac-status 与 chief-checks、fix-qa2/fix-wf3 pre/post、closeout/mutation-full-final
- 核验要点：执行人/时间、源码与实际构建（各批基线 917e43f/9b19494/97c4ee7/c8ffbda/5ffd3d1/4f3c565/2484ae8/6c9f632→终态 8e2ab07）、方法/环境/Mock 边界（showModal mock/setData 灌值/真机 9 截图等）、原始日志/截图与断言锚
- 版本注意：各②证据批基线早于终态 8e2ab07；采信必须核对「该批之后到 e848f53 的 diff 不触及证据覆盖面」（fix-qa2 改 5 生产文件、fix-wf3 改 7 生产文件的清单为核对起点），核对记录写入采信明细「当前无影响依据」列——本轮 7 组已按此核对并批核（credit-audit-20261115.md 第二节）
- 字段缺失先记待核/补测；构建或断言变化撤销受影响候选，保留原运行事实；③必测标记独立于②建议，采信始终不计为③已执行
