# T-project-006 周期收口：闸门终态、l2 冒烟、规模数字与需求侧回写清单（闸门维护席）

周期：DEV-project-20261113-01　输入基线：同前　代码基线：全部任务产出
派发上下文：主理人派发简报 + 本文件；设计依据 `../architecture.md` §7.3 / §7.4。

依赖：全部任务　关联：architecture.md §7.3 闸门联动清单、§7.4 测试清单；未决 DOM-PROBE / GATE-HARDEN / SPEC-SYNC-IA　契约：无　估计文件：`tools/l2-smoke.js`、`tools/dom_probe.js`（处置）、`tools/mutation-check.js`（收尾重锚）、`tools/minicheck.js`（r57 / r31 / r66 终态）、需求侧规模数字与页面表（写入授权后）

## 任务目标

生产与闸门、闸门与需求文档三方对齐：六闸 + `npm test` + L2 冒烟在本周期终态上全绿留证；规模数字（页数 / 单测数 / 断言数 / 原型行数）与实际一致；需求侧回写清单成型交主理人；未决项处置建议（DOM-PROBE / GATE-HARDEN / PJ-RV-09）给出。

## 实现要求

- **范围（要改 / 要做）**
  1. `tools/l2-smoke.js`：夹具删 `defaultTool`（`:391`）；路由表（`:588`）改为新 IA（冷启动 `/pages/overview/index`、五模块入口）；defaultTool 落点三态用例（`:863-887`）改为「冷启动恒落总览」单态；`reLaunch("/pages/tools/index")`（`:929`、`:983`）改总览。改后跑 `npm run check:l2`（需微信开发者工具；重型，单独串行）。
  2. `tools/minicheck.js` 终态核对：r57（`:7079`，首步核读其断言再处置）、r31 规模数字（`:11601`，页数 36→35 等）、r66 7 日条（`:11572`，7 日条留在保质期首页，预期断言语义不变，实跑确认）。
  3. `tools/dom_probe.js`：按未决 DOM-PROBE 处置——能改道新 IA 则改，不能则文件头标注失效原因并报主理人。
  4. docnums：`node tools/docnums.js` / `sync_docnums.js` 重算；需求侧文档中的规模数字（页数 / 单测数 / 断言数 / 原型行数等）更新为实测——**需求文档写入需授权**；未授权则产出「逐处旧数字 → 新数字」清单交主理人。
  5. 原型离线导出重生成（`npm run check:export`）与行数声称同步（T-project-001 若改动原型行数）。
  6. 全仓 grep 终验三清单并留证：`defaultTool|defaultable|resolveDefaultTool|rawDefaultTool|setDefault|cancelDefault`（`miniprogram/` + `prototype/`，唯一例外 `storage.migrate()` 删键字面量）；`switchTab|getTabBar`；`pages/tools`。
  7. 变异闸：全量 `node tools/mutation-check.js`（约数小时，重型）或受影响子集（`MUTATION_ONLY=` 环境变量）——执行范围由主理人按本机资源约束裁定并记录；至少覆盖本周期重锚过的锚。
  8. 六闸 + `npm test` 终态全绿各留一份输出，入 `docs/development/project/tests/DEV-project-20261113-01/`。
  9. 需求侧回写清单（交主理人，不自行改）：expiry prd §4.1 中保质期首页 / 设置页的 tab 身份表述、ux-spec 页面类型表（settings / home 的 `T` 标记）、todo F-07 信封示意三处与原型 `:4194`（ARCH-02）、各模块 handoff `development_handoff_path` 转填（主理人职责）、PJ-RV-09 处置建议。
- **范围（不做）**：生产代码任何改动（发现问题走 BUG 流程回对应模块任务）。
- **依据**：architecture.md §7.3 / §7.4；C-015 未决表。
- **约束**：重型任务（全量变异 / l2 / 离线导出）本机同一时间只跑一个；不为全绿弱化断言语义（重锚只改期望值或换新口径，不删守卫意图）。
- **执行段**：①l2-smoke 改道与执行 → ②minicheck 终态与 docnums → ③grep 终验 → ④变异（按裁定范围）→ ⑤清单产出。

## 完成标准

- [ ] 六闸 + `npm test` + l2-smoke 终态全绿，各留输出证据
- [ ] 三清单 grep 证据；变异执行范围与结果记录
- [ ] 需求侧回写清单完整（逐处旧 → 新）
- [ ] 回传：终态报告（验证范围 / 环境 / 已知限制），声明未执行项及原因

## 给主理人的回执栏

{终态状态 / 变异执行范围与结果 / 回写清单 / 未决项处置建议 / 移交 WF3 的注意事项}

## 模块验证与协作边界

| 模块 / 切片 | 前置依赖 | 适用命令 | 必需结果 | 失败时暂停的依赖 |
|---|---|---|---|---|
| l2 冒烟 | 全部任务 | `npm run check:l2` | 新 IA 全链路通过 | WF3 |
| 六闸 + 单测 | 全部任务 | 逐个（见 architecture §6） | 全绿 | WF3 |
| 变异 | 全部任务 | 按裁定范围 | 无漏网 / 死锚清零 | WF3 |

- 风险 / 审查维度：闸门守卫强度（不得弱化）；资源约束（重型串行）。
- 视觉依据：N/A。
- 可写路径：`tools/`（本任务为指定写入者）；`docs/requirements/` 规模数字与页面表（需授权）。
- 集成 / Git 负责人：主理人指定唯一提交人。

## 就绪与切片验收

- 切片结果：周期终态可交给 WF3 三审与 QA 的完整基线。
- 状态：pending
- blockers：全部前置任务完成；`tools/` 与需求侧写入授权。
- 就绪条件：T-001~005 与五个模块任务全部 COMPLETE。
- 首条验证：三清单 grep 在当前终态的输出。
- 本批收口：留证后本周期进入 WF3。
- 业务回链：全周期 F / AC 的证据索引由 QA 汇总；本任务提供闸门与冒烟底座。
- 新增支撑设施 / 重构例外：不适用。
