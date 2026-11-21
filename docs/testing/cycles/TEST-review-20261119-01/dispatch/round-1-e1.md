# round-1-E1 调度切片（派发时以state实记为准）

共同规范、授权、已验证C贡献、真实入口/恢复规则沿[原E卡](round-1-e.md)与v1.3三件套。只是串行调度拆分，不改变48TC/91AC/134断言分母，不新增义务。N2含root，唯一活动子席，不再委派。

本席选集：正式043–048六条的全部可执行参数；025最小同页导出重试/修正后新读及独立todo合法3条/纯null补证；029备注AC19/a2的0/50字实际保存/cold、超长删改恢复、同id编辑60字取消及不同50字合法保存。既有C等有效贡献直接列引用，未修复的已确认失败保留；不能因原生picker或确认缺口跳过合法编辑、受控内部处理。需要原42的共享动作时仅执行上述TC自身必需份额并明确同对象证据，不宣称替其他未完组合全PASS。

只写rounds/round-1/results-mini-e1-20261119-01.md、fixtures/round-1-e1/、screenshots/round-1-e1/。你不是独占代码库，不回滚其他人编辑；不改业务源码/配置/工程测试。root维护状态/编号/BUG，设计席维护三件套。

批末除正常恢复/源码/资源/截图交接，还给“原42可交叉贡献清单”：每份确实覆盖的参数→run/attempt→同对象前后/第二写/冷读原件。只列事实，不代后席做完整核销。E2负责原42剩余坏源参数，不能丢到未选集合。E1不重复探索时长要求，计划探索B/C/D分别按原清单执行。

## 实际接入补充（2026-11-20，等待D视觉结束后派发）

D最终交接为`fixtures/round-1-d/final-check.json`和`summary.json`，02:45:28+08：K6+extra cold exact、198源码不变、原staged patch不变、988精确创建路径清理、overview单栈/探针undefined/pending及unknown空。root于02:49只读独立核生产/暂存通过`inputs/after-d-source-index-check.json`。E1仍须先核当前现场和自己的快照，不凭旧快照覆盖未知写。

CLI `/usr/local/bin/wechatide -c Codex`，官方skill0.3.11，AppID wxf4ae013f03f2847c，SDK3.18.0；Node miniprogram-automator0.13.0 → ws://127.0.0.1:9420。旧资产只读可复用思路：C `fixtures/round-1-c/helpers.cjs`、`preflight.cjs`和各case脚本；若复制到E1必须改全部输出/快照路径，不能运行会写旧批次文件的helper。不要使用业务pagehandler、store调用、setData代实际交互。

已核易错点：navigateTo入参是URL字符串；总览实际`.q-add`（非q-expiry）；“记”模糊文本会命中错误控件，使用全名/现场WXML；input.value可与data.form暂不一致，实际控件值必须留证；disabled属性返回字符串true/false。C体重今天/昨天/daybefore快捷可实点，自绘expiry日历可用，不泛化为所有日期控件不可用。K6外原有`__qa_toasts__`须exact保留；不全量clearStorage。所有网络边界在任何合成key前封住，密钥名从ai.KEY_STORAGE实际常量解析，不写报告值。

N2：该席接入后唯一持有GUI/CLI/Node，仅root做独立文件索引。约每5分钟/每TC结束/新FAIL即回传；最终交还精确恢复、全部未完成参数与视觉清单。不要新造探索时间门槛。
