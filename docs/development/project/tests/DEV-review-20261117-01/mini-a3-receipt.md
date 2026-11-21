# A3 作者回执

- cycle-id：DEV-review-20261117-01；任务 T-review-001；attempt：DEV-review-20261117-01-A3-01；执行人：跑得顺。
- 范围：CR003 / BUG-review-003、CR007 / BUG-review-007、CR008 / BUG-review-008。B1/B2 未触及；无契约/需求/依赖/QA 测试修改；未执行 Git 暂存、提交或推送。
- HEAD：`9000bd6402f5e5ab037e79ccf58f4644b5e257bd`。输入继承 A2 aggregate `721e4be1a3dd0cbcae93d9f2747cf940e650d32631469fb8fc2114238790998b`，进入 A3 时已 verify 无差异。
- A3 扩展输入清单 30 文件，输入 aggregate `5efe7d0aa5d698e7a3eaf0d39768f55f9b304f80d920f9bff9046c10c76d4299`（mini-a3-input-baseline.json，快照 mini-a3-before/）。最终 30 文件完整清单 mini-a3-source-files.json；冻结 aggregate `5c5ca167ca7fc1af553c379c6641c0c030f26861101d0612ca8f4fcba5b9f242`（mini-a3-source-baseline.json），verify=true。
- 仅本轮 6 个文件改动见 mini-a3-changed-files.json；相对 A2 的增量为 mini-a3-incremental.diff；相对 HEAD 的全范围 diff 为 mini-a3-source.diff。WXML 在 JS 首段之后加入快照，加入前未改，最终清单已包含。

## 实现与 AC

| 项 | 文件 | 结果与依据 |
|---|---|---|
| CR003 | miniprogram/pages/weight/add.js | 首次初始化用偏好；reloadUnit 对编辑态、已有 valueDraft、明确单位选择及待语音回填跳过。语音 text+unit 成组回填并锁住单位选择；同一单位的明确选择也算选择。onShow 继续刷新 ai.hasKey。对应 weight F-02 AC03/04/11、F-03 AC19/B9、architecture §3.5。 |
| CR007 | miniprogram/pages/weight/add.js、add.wxml | 保存继续原 goBackBySource；取消先关单位层，再 navigateBack 原实例；孤立总览来源兜底 overview。单位层增加无视觉容器 page-container，beforeleave 接既有 onCloseUnit。日期仍为原生 picker。对应 F-02 AC22/23、project A17。 |
| CR008 | miniprogram/utils/ledger.js、weight.js | 仅新增聚合必要字段纯校验：id/type/date/安全整数金额与范围；id/date/createdAt/安全整数克、范围、录入单位。沿既有日期规则，不改排序/保存/汇总算法。 |
| CR008 | miniprogram/pages/overview/index.js、utils/storage.js | 卡聚合前校验原字段并消费已有 moduleErrors（非法集合占位不会误报空）；单卡异常隔离。组合导出遇坏数组元素返回 json:null；主库为空内存返回 exportFailed。数组元素原样保留，非数组集合既有写保护保留。对应 A29 与 architecture §3.6、IF01/05。 |

## 作者验证（非 QA 验收）

环境：Node v22.22.3；macOS / 微信开发者工具 CLI0.3.11；实际 SDK3.18.0；项目 miniprogram/；逻辑375×721、截图608×1316。最新 WXML 已在真实运行页查询到 page-container。

| 命令/证据 | 实际结果 |
|---|---|
| `node docs/development/project/tests/DEV-review-20261117-01/mini-a3-author.cjs` / mini-a3-author-complete.log | 39/39 组 PASS。生产 app/storage reader→overview；before-ready/loaded 两时序语音67.5kg、135斤冷读67500g；显式空单位、日期/备注、密钥状态；overview/home/list/stats/edit 取消/保存；非法金额/体重/id/type/date/createdAt/unit/集合；合法整数/空/旧schema缺后加字段、错误后新读；原文未写、坏数据导出失败。 |
| `node .../mini-a3-author-extra.cjs` / mini-a3-author-extra.log | 3/3 组 PASS。有数值单位切换取消/确认、onShow、保存失败保数值单位、第二次成功且冷读单条135000g。外部 wx IO 替身，生产业务代码未替换。 |
| `node --test miniprogram/tests/t-weight-001-pages.test.js miniprogram/tests/export-backup.test.js miniprogram/tests/ledger.test.js miniprogram/tests/weight.test.js` / mini-a3-impact.log | 138 项：135 PASS，3 个旧测试红，详见下表。 |
| 输入源码加载器 `node --require ./docs/development/project/tests/DEV-review-20261117-01/mini-a3-baseline-loader.cjs --test miniprogram/tests/t-weight-001-pages.test.js` / mini-a3-legacy-input-confirmed.log | A2 输入源码31项：29 PASS、2红；证明其中两项并非 A3 引入。第一次 loader 路径少层定位错误的运行留在 mini-a3-legacy-input.log，不作基线依据。 |
| WXML 最终补接后 `node --test --test-name-pattern='取消\|语音回填\|回填\|原值越界\|单位' miniprogram/tests/t-weight-001-pages.test.js` / mini-a3-container-impact.log | 6 项：4 PASS、2 旧红（取消错误预期与未走读取准入的目标清空夹具）；WXML运行证据另列。无 JS 变动，不重复无影响39组。 |
| `node --check` 本轮5个JS / mini-a3-syntax.json | 5/5 exit0。 |
| miniprogram/tests 全51文件 SHA 对照 / mini-a3-qa-unchanged.json | 完全一致，ok:true。 |

旧测试交 QA 迁移，不改源测试：

1. t-weight-001-pages.test.js:252 / 264 要求“总览取消 redirectTo 体重首页”，与 F-02 AC22 的“取消回来源”及 project A17 相反；本轮实际 navigateBack。
2. 同文件:268 保存、:566 清目标都直接 core.setDB，不完成 A1 读取准入；A2 输入源码相同2红。作者生产 reader 路径的保存/失败重试已通过。

原红记录：mini-a3-impact-first.log 40项36 PASS/4红，其中新增 exportBackup 对 null DB 未兜底为**作者自查缺陷1**，已补 exportFailed，后续通过；另3为上述迁移项。依主理人结算，本段尚未正式交验，A3有效交付失败=0；此前A1=1、A2=0不变。mini-a3-author-first.log / mini-a3-author.log 为探针字段名/可选loadError布尔断言修正前原输出，不是生产失败。

## 原生入口证据与限制

原始命令、时间和响应均追加在 mini-a3-native.log；脚本 mini-a3-native.py 只包装官方CLI。所有合成持久写位于临时内存 IO 边界，不转发真实键。

- 总览真实 `.q-weight` → 体重页 → `.save-cancel`：空表/已填两次都回同一 origin 实例，scrollTop 43.5 保留，weights不增。快捷焦点/读屏焦点未获取，不声称验证。
- 真实 `.value-input` 输入135、备注输入、昨天快捷日期；通过设置中心与体重设置真实点击改偏好lb再返回，仍135斤、2026-11-16与备注保留。截图 mini-a3-weight-draft.png。
- 总览 → 真语音按钮 → **合成识别完成结果**注入 finishSettle（未测麦克风/网络） → 真实“确认回填” → 完整原生返回生命周期 → 67.5公斤 → 真实保存。生产原始合成库67500g、source=voice，去体重首页；mini-a3-weight-voice.png。这是确认后的业务接线证据，不是语音识别服务验收。
- 生产 reader 读 amountFen='bad'：仅 ledgerError=true，weight仍135斤；weightG='bad'：仅 weightError=true，ledger仍¥123.45；rawUnchanged=true、writesSinceError=0。截图 mini-a3-ledger-error.png / mini-a3-weight-error.png。
- 注入已存在主键 IO_ERROR，经设置返回显示整页错误；解除 IO 后真实 `.retry-btn` 恢复 ledger/weight，pending=0。卡级既有出口是“查看”，没有新增卡重试按钮。
- 最终单位 page-container：真实打开/选斤/取消均成功；官方 automation_navigate navigateBack 在 unitOpen=true 时返回平台拦截错误 `Uncaught [object Object]`，**实际 unitOpen=false、页面栈仍 overview/add**；随后关闭后返回退出。原输出保留。该结果证明组件接入和 API 返回拦截，**不等价系统导航按钮/右滑/安卓物理返回**。
- 官方CLI未暴露系统导航栏/右滑/物理返回操作；不重复既有 CUA 阻断路径。系统返回、日期picker原生取消及有值切换系统确认弹窗取消为 **BLOCKED/未原生验证**；作者替身测了单位确认/取消。交QA按真实系统入口补验。
- 官方 page-container 文档摘录 mini-a3-page-container-official.txt：最低2.16.0，项目配置3.7.0/实际SDK3.18.0；无现有项目 page-container 可复用，新增唯一容器。文档说明鸿蒙OS暂不拦截页面返回，适用平台边界需QA/平台席确认，不作跨平台完成声明。
- 诊断 `compiledUnitGuard:false` 是函数被运行时包装后toString匹配失败，**不是源码编译失败证据**；作者以新增unitTouched状态/正确生命周期行为与page-container真实元素作为当前包证据。simulator_refresh本身不算编译通过。
- WXML后首次refresh紧接fixture evaluate出现automator timeout；随后只读确认 probe=false（刷新阶段旧运行时请求未生效）。重新在稳定运行时安装合成IO并完成操作/恢复；无超时盲重试，无真实写入动作。

## 视觉

实际读取设计方向/令牌版本2026-11-06-3、prototype/index.html mp-weight-add/mp-weight-unit-picker及总览卡锚点。已实际查看以上4张实现截图以及 mini-a3-unit-container.png：数值与单位清楚同组；保存取消可见；错误只替换卡指标，无假0/null；查看出口可见；单位浮层无遮挡。保留暖纸背景、既有色/圆角/布局，不改设计令牌。

原型没有同合成坏字段/相同尺寸的截图配对，本次只做实际实现截图与现有设计结构核对；不声称原型像素还原、无障碍焦点或系统返回视觉 PASS。截图/基线交 QA 复核。

## GUI 恢复与交接

两轮合成 IO 均已恢复；最后记录：6个原始键逐项完全相等、8个IO函数恢复、真实写/删转发各0、pending0、probeRemoved=true。最后正常 overview，loadError=false、reloadPending=false、probePresent=false。恢复脚本 mini-a3-native-restore.js / 最终读取 mini-a3-native-final.js；首轮恢复截图 mini-a3-restored.png。GUI现释放给主理人/QA；本席停止源码和环境写入。

IS_PASS=**否（含未验证必需项）**：代码/42作者场景/原生已验证路径可送独立QA；系统返回、日期原生取消、对应焦点及同状态原型配对未完成，旧测试迁移尚待QA。T-review-001 A3代码完成；CR003/007/008、BUG同号均为**待原维度复核与QA回归**，不自行关闭。契约疑问：无新增接口；平台边界及未验证项如上。未新增网络/授权/包依赖，原有本机隐私边界不变。
