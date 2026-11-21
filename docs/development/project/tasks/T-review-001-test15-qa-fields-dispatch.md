# TEST15 账目体重七项QA（待作者最终回执后派发）

周期DEV-review-20261117-01 / TEST15，D-223，N2含root、子席最多1，禁止再委派。项目 `/Users/LXH/claude/CC Helper`，包 `/Users/LXH/.codex/skills/fused-mp-dev-team`。E=`docs/development/project/tests/DEV-review-20261117-01/test15-20261120/`。本文件为后续派发准备，不代表已经执行。正式attempt与最终输入manifest由root实际送验时绑定。

QA负责正式测试及E/qa-fields-*；源码/需求/③状态只读，tools改动需具体理由先交root。你不是唯一人员，不回退现有编辑、暂存或其他组测试，不commit/push/reset/stash。沿数据段原QA角色续接稳定规范，实际独立三审以后另派，不用自查代替审查。

必读E/mini-fields-receipt.md（齐备后）、E/qa-intake.md七BUG行与§5关联、`tasks/T-review-001-test15-contract.md` §2.2/2.3/6、`tasks/T-review-001-test15-mini-remaining-dispatch.md`段一；按源AC读ledger/weight需求、平台风险、设计规范/原型精确view。不通扫全历史、大原型/i18n。保留初始E/before/原字节；前段数据6BUG已有qa-data-record及测试基线，按实际diff选最小影响，不重验无影响ABC。

## 七项闭合表

| 对象与源AC | 必需结果/反例及正控 | 最低方法 |
|---|---|---|
| ledger003，F01-AC09/A29 | 单条bad及mixed金额不能伪0/正常计数总额；整数/可靠数字字符串模块兼容，总览/完整导出严格整数规则保持；坏源未改，旁模块正常 | 模块函数与页面方法+原生错误/重试；至少原bad旧源码红/新绿 |
| ledger002，F01-AC09 | not-a-date与2026-02-30底部日期未知、选月仍可达、排除月总额/计数；真实同id编辑→合法日期，保旁条/顺序/createdAt/source/rawText；取消零写，首写fail保稿→重试成功/cold。第二无关写不得带入失败修改 | 原生未知条→详情/编辑→实际保存返回，Node补两参数/金额及失败交错；不能靠fixture改日期代用户修正 |
| ledger001，F02-AC10/A21 | overview新增123.45成功到当前月ledger且唯一id；取消回原overview实例/位置；home/历史月/编辑来源不回错 | 真实入口保存/取消+来源影响方法测试；持久化新读 |
| weight005，F01-AC14/A29 | 坏最新/上一条错误、无正常null斤/null变化；list/stats/detail同因传播；修正源后同页重试main新读，130斤/-5斤；合法0/1/多条/斤kg、数字字符串模块兼容但严格总览导出保持 | 原生错误→重试恢复/目标键新读，方法补消费者/两参数；坏旁条第二无关写/cold exact |
| weight002，F02-AC22 | 非空24条滚动500可新增；取消回原列表实例/位置；成功67500g回列表定位新id，重新打开为空值/今日/偏好单位；辅助层取消来源仍对 | 实际入口/同实例/滚动/新读；外部回填可控，不要求未授权真实AI |
| weight003，F02-AC17 | 真保存hold期间disabled=true且第二操作无重复；释放仅一条，fail后字段来源保留、恢复可重试；编辑同id正控 | 真实input/save+异步wx边界/控件属性+raw；不能只读saving或颜色 |
| weight004，F02-AC19 | 0/50/51/60汉字，超50控件/表单均50且反馈，其他字段不变；编辑取消零写、合法50/清空保存、失败第二保存cold旁记录exact | 实际输入/反馈代表链，方法补边界；不新增emoji政策 |

执行前在qa-fields-record.md按diff固定文件→TC→方法→观察时点；每个自然检查点先回传结果/原件/恢复，然后继续同一组。建议先异常数据/修正链，再来源表单；长原生链须动作结束→返回要求原实例→生命周期后新读，再准备下一支。用可观察屏障、有界等待；方法失败保原日志，先诊断，不机械重复导航或无限扩工具。

新增正式回归要能捕获原症状，不照抄生产公式；在临时before副本跑红，不覆盖工作区。旧测试预期翻转须源AC/版本合同依据及保留业务正控，不能把新增当前实现当预期。已有正式测试足够则复用，不为低风险WXML改动造镜像断言。真实UI绑定与页面方法分别记录。

视觉必须实际读图：ledger错误/未知组/编辑，weight错误/非空新增入口/保存中/备注反馈。对照既有模块设计方向/令牌及同状态原型；已确认原页面可作等价基线，明确平台差异与不可比范围。重点文案可见、不遮挡、44px、保存控件状态；不扩全项目视觉还原。

## 运行边界与退出

实际工程 `/Users/LXH/claude/CC Helper/miniprogram`，CLI0.3.11/Codex、automator0.13.0/9420、SDK3.18.0；官方MCP未暴露。源/运行新读与当前页以作者最终释放回执核定，refresh成功不能单独当业务通过。GUI/CLI/CUA由本QA独占，root不同时读窗口。原IDE保留至后续消费者结束。

合成可逆数据/外部失败注入已授权，原键存在位与字节0600私密快照。原库analytics=true，恢复用受控reportEvent下原字节+只读reload+新读exact后卸hook，不为原库cold触发真实遥测；合成关闭统计可cold。无真实AI/相册/网络外发，不输出密钥。段末无未决弹窗/在途/未知写，快照exact、hook清、overview单栈/控制器断开，明确交回操作权。

完整回执E/qa-fields-record.md含七BUG/源AC逐项结果、原件、测试迁移、改动覆盖、源码测试manifest/verify、视觉及方法边界。源码FAIL交mini，契约问题交架构，未知环境单列；无实证不要消耗修复次数。本段不跑全工程门槛、不改③open/原不通过、不替代C/S/T。旧AD016/017与Q-TR-001/S1/OBS维持原状态；仅确有新证据可改变时在回执列可核增量。
