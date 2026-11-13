# 导航、统一设置与保质期需求分析回传

当前版本：**2026-11-06-3**；周期 `2026-11-06-navigation-settings-expiry`。本席需求写入已完成，当前冻结待主理人消费。

## 来源与边界

- C-014用户五项反馈；D-205单返回、D-206记账备注弹窗、D-207待办按钮居中为用户明确要求；D-210/D-211分别是D-208/D-209工作授权内团队决定，不冒称用户逐项选择。
- 读取包内SKILL/documents/continuity/prototyping与PRD/feature模板；先读C-014、D-205～211、D-172/173，再按依赖核对。expiry七功能均全文核对，其他模块只核受影响功能。
- 不改handoff、WORKING-CONTEXT、decisions、设计、原型、tools、生产/core；未调用其他成员、未提交/推送/部署。保留快照前既有改动。

## ledger备份/清空接口与关键冲突

- **规范键名**：账本沿expiry PRD §7.3和既有core.exportPayload的`ledgerEntries`数组；不是新增`ledger`顶层信封。字段以ledger PRD §6.6/F-02为准：id、type、amountFen（分）、categoryId、date（设备本地业务日）、note、source、edited、可选rawText、createdAt（毫秒时间戳）。导出时间`exportedAt`是UTC ISO时间戳，不能替代账目业务日期。
- **原型师映射**：整合原型账本来源为`__M_LEDGER__.S.entries`，备份时映射至`ledgerEntries`；不要直接导出form/aiKey/page/overlay等临时UI状态。weight来源映射weights/weightSettings，todo按D-167的独立数据加入todo。无法读取的模块不能伪装为空数据备份成功。
- **11键与todo**：旧expiry全文的“恰好11键”只覆盖既有L1信封，而D-167早已要求App备份含todo。当前PRD/F-07/DoD21明确L1基础11键与App组合12键的范围；没有更改core或生产schema，生产todo兼容迁移仍由TODO-IF-01承接。下游守卫若只验L1十一键，不能据此宣称全量备份完整。
- **清空范围**：“清空账目”只清ledger记录及相关草稿/详情/识别临时态；“清空待办”沿todo限定范围；App“清空全部数据”包括expiry/ledger/todo/weight、共享识别密钥和临时态。取消/写入失败保全部；成功留中心并给完成状态，返回模块合法空态，迟到回调不得复活。
- **提醒边界**：D-173的详情“恢复提醒”仍属v1.1；提醒中心既有恢复分区保留。空队列用当前没有待提醒物品，不能推断所有物品有效。
- **备注边界**：仅ledger 50字备注使用弹窗。weight仍是既有备注交互，todo亦不改；物品备注一期仍不开放。

## 实际需求文件

- `expiry/prd.md`
- `expiry/requirements/F-06-提醒.md`
- `expiry/requirements/F-01-首页.md`
- `expiry/requirements/F-03-详情.md`
- `expiry/requirements/F-07-数据持久化.md`
- `expiry/requirements/F-05-设置.md`
- `expiry/requirements/F-02-添加与识别.md`
- `expiry/requirements/F-04-分类.md`
- `project/prd.md`
- `project/requirements/F-01-原型优化-暖纸调性与今日总览.md`
- `ledger/prd.md`
- `ledger/requirements/F-01-记账首页与账目列表.md`
- `ledger/requirements/F-05-统计报表.md`
- `ledger/requirements/F-02-手动记一笔.md`
- `ledger/requirements/F-06-工具入口与设置.md`
- `todo/prd.md`
- `todo/requirements/F-01-录入.md`
- `todo/requirements/F-08-工具注册与入口.md`
- `todo/requirements/F-07-存储与导出.md`
- `todo/requirements/F-02-列表与分组.md`
- `weight/prd.md`
- `weight/requirements/F-07-设置与工具入口.md`
- `GLOSSARY.md`
- `expiry/history/requirements-changes.md`
- `project/history/requirements-changes.md`
- `ledger/history/requirements-changes.md`
- `todo/history/requirements-changes.md`
- `weight/history/requirements-changes.md`

## F/AC/view映射

| 文件 | 原AC行数 | 当前AC行数 | 新增AC |
|---|---:|---:|---|
| expiry/requirements/F-06-提醒.md | 4 | 7 | F-06-AC-05, F-06-AC-06, F-06-AC-07 |
| expiry/requirements/F-01-首页.md | 10 | 13 | F-01-AC-11, F-01-AC-12, F-01-AC-13 |
| expiry/requirements/F-03-详情.md | 2 | 6 | F-03-AC-03, F-03-AC-04, F-03-AC-05, F-03-AC-06 |
| expiry/requirements/F-07-数据持久化.md | 11 | 14 | F-07-AC-12, F-07-AC-13, F-07-AC-14 |
| expiry/requirements/F-05-设置.md | 9 | 13 | F-05-AC-10, F-05-AC-11, F-05-AC-12, F-05-AC-13 |
| expiry/requirements/F-02-添加与识别.md | 21 | 25 | F-02-AC-22, F-02-AC-23, F-02-AC-24, F-02-AC-25 |
| expiry/requirements/F-04-分类.md | 2 | 5 | F-04-AC-03, F-04-AC-04, F-04-AC-05 |
| project/requirements/F-01-原型优化-暖纸调性与今日总览.md | 33 | 35 | A34, A35 |
| ledger/requirements/F-02-手动记一笔.md | 21 | 24 | F-02-AC-22, F-02-AC-23, F-02-AC-24 |
| ledger/requirements/F-06-工具入口与设置.md | 12 | 16 | F-06-AC-13, F-06-AC-14, F-06-AC-15, F-06-AC-16 |
| todo/requirements/F-01-录入.md | 20 | 21 | F-01-AC-21 |
| todo/requirements/F-08-工具注册与入口.md | 10 | 12 | F-08-AC-11, F-08-AC-12 |
| todo/requirements/F-07-存储与导出.md | 11 | 14 | F-07-AC-12, F-07-AC-13, F-07-AC-14 |
| todo/requirements/F-02-列表与分组.md | 16 | 17 | F-02-AC-17 |
| weight/requirements/F-07-设置与工具入口.md | 16 | 19 | F-07-AC-17, F-07-AC-18, F-07-AC-19 |

- 合计新增 **43** 条验收；原AC无丢失、无重编号、无重复。本轮不新增F-ID。
- 复用expiry `home/add/detail/categories/alerts/settings`页面标识；统一设置中心`mp-app-settings`，记账备注弹窗`mp-ledger-note-dialog`为本轮新增语义视图；ledger/weight原业务设置视图、todo `mp-todo-export`保持。
- 受管三态卡87/32、主按钮56及既有尺寸由设计规范维持；本席未重写任何token。

## 检查结果

- 基于本轮前115文件快照核对：§16.2从标题至文末**逐字一致=True**；未改编号行式。
- 新增/变更相对Markdown链接核对 **8** 个（日志仅本轮新增段，不扫描旧历史引文）；新增断链 **0**。稳定AC/Unicode检查问题 **0**。
- 主PRD§1.2仅保留当前五内置模块，旧单工具范围移需求历史；ledger F-06-AC-05/09明确公共配置仅在中心，业务子页不重复。
- 已把本轮规则融入当前正文和对应验收；未以日期追加“增补”覆盖互相冲突的旧规则。历史原因独立写五模块requirements-changes。
- 未运行全量mutation、生产测试或真实浏览器；文档静态检查不等同原型行为、视觉或独立评审通过。

## 未决、阻塞与下游消费

- **不阻塞本轮需求制作**：ledger/todo旧CONFIRM-01、历史非功能测量和既有平台风险仍保留；用户工作授权未替代其实际答复。
- **仅阻塞生产备份同构完成声明**：TODO-IF-01（schemaVersion/tasks/exportedAt与生产version/tasks/updatedAt兼容）仍需②给迁移/导出证据；本轮明确组合范围不代表生产接入完成。
- **阻塞完整展示验收**：历史file访问安全拒绝来源C-010:23，未重试/换工具/协议绕过；没有本版截图或真实点击、输入法/触控、生产写盘、微信真机证据，行为与视觉均NOT-VERIFIED。
- 原型师按当前AC补统一中心来源栈、ledger备注临时值、待办双按钮居中、expiry完整连续序列、全量备份/清空映射；以原型实际结果回报，不从需求文案推断已完成。
- 主理人可在本席冻结后同步handoff/WORKING-CONTEXT/当前数字与守卫登记；评审官另给独立结论，本席不代判PASS。
