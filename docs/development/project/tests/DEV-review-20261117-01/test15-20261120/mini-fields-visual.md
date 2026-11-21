# TEST15 段一视觉作者自查

- cycle-id：DEV-review-20261117-01 / TEST15；D-223；作者 `/root/mini_test15_data`，2026-11-20。
- 任务：T-review-001-test15-mini-remaining-dispatch 段一；仅 ledger001/002/003、weight002/003/004/005。代码21文件 aggregate `eefc0f3c6cc4ee8483203d5ead026f99d6c0d4885dffb328b5b034b033d9d878`。
- 基准：ledger/weight PRD 2026-11-16-4；确认原型 `prototype/index.html` 2026-11-06-4修订1；`docs/requirements/{ledger,weight}/prototypes/{design-direction,design-tokens}.md` 与 project/handoff。定点原型 ledger列表9855–9978、weight viewList12280–12345及公开add/状态函数。
- 原型图由 `mini-fields-prototype.cjs` 使用真实原型副本与合成数据生成，不改权威原型。ledger food类别映射原型c_food；两端用同逻辑数据/状态。原型375×812 CSS；IDE逻辑宽375、windowHeight721，原截图608×1317含设备壳。按逻辑内容及相同滚动状态比较，不以外壳像素计算偏差率。
- 微信CLI0.3.11/Codex、automator0.13.0、SDK3.18.0；所有下表图片已由作者实际 view_image 读取。最终列表图于收尾再次实际读取，未以旧图替代最终样式。

| view / 源AC / 状态 | 原型原件 | 实现原件 | 观察及范围结论 |
|---|---|---|---|
| ledger首页 / F01-AC09 / 两坏日期+合法账 | mini-fields-prototype-ledger-unknown.png | mini-fields-ledger-unknown.png | 日期未知底组2条、校正提示可见；月金额123.45/1笔不含坏日期。原型独立paper，实现既有日分组card内底group；本段语义与可修入口PASS，整体像素还原未签。 |
| ledger编辑 / F01-AC09、TC043 / 未明确日期 | 同上条的修正流及既有编辑设计 | mini-fields-ledger-edit-date-required.png | 日期未知、日期错误与禁存可见，不暗填今天；真实条目→详情→编辑→显式日期保存另有运行原件。编辑同状态原型专图未单独生成，局部状态可见PASS。 |
| ledger统计 / F01-AC09 / 历史月与未知条 | mini-fields-prototype-ledger-unknown.png作为未知组语义基准 | mini-fields-ledger-history-unknown.png | 2026-10正常汇总与未知底组并存，未知条仍可达；历史月专图未单独生成，不签历史页整页视觉一致。 |
| ledger首页 / F01-AC09、project A29 / 坏金额 | mini-fields-prototype-ledger-error.png | mini-fields-ledger-amount-error.png | 明确“账目读取失败”与重试，不展示0金额/正常笔数。原型纸白主按钮与既有实现红卡ghost存在历史差异；本次复用既有错误语义，状态可见PASS。 |
| weight首页 / F01-AC14 / 坏最新、上一条 | 已确认错误语义/既有错误模板 | mini-fields-weight-error.png | 明确体重读取失败与重试，正常卡不出现null。恢复130斤/-5斤由真实同页新读证据证明；weight错误原型专图未生成，不签整页还原。 |
| weight非空长列表 / F02-AC22 / 24条、scroll500 | mini-fields-prototype-weight-list.png | **mini-fields-weight-list-scrolled-final2.png** | 最终右侧“记一笔”可见；原生size88×44、offset left271/top4；真实tap进入新增，取消回同page5443/scroll500。入口放原生导航下独立sticky行；原型标题行右侧按钮受原生导航限制存在纵向偏移，保留文字入口与44热区。旧scrolled/scrolled-final为居中中间版，不能作为最终通过图。 |
| weight新增 / F02-AC19 / 60字输入截50 | mini-fields-prototype-weight-add.png | mini-fields-weight-note-truncated.png、mini-fields-weight-saving.png | 提示“备注最多50字，已截断”清晰，input与form均50。截断图下部input受底栏遮一部分，saving图可见文本；与真实控件value原件联合判定，不仅凭截图。原型更紧凑，实现卡片/取消/数字键盘布局为既有模板，不本段重设计。 |
| weight新增 / F02-AC17 / 主写hold saving | mini-fields-prototype-weight-add.png及saving状态规范 | mini-fields-weight-saving.png | 保存中状态可见；真实button disabled属性为字符串true，重复tap无第二写；不能单以颜色签防重。 |

## 修正与限制

最终列表按钮曾受原生button默认width184/margin auto影响而居中；定向样式探针后限定`.list-add`宽88、margin0，最终原生图与尺寸均核对。此为本批最后CSS修改，其后无源码变更。

状态、关键文案、可操作入口的作者自查PASS；仍由QA读取原件独立复核。全项目375/390/窄屏、真机、读屏、系统键盘、全部详情错误专图和整页像素还原NOT-RUN；不同历史模板形态不能以本表自动关闭。本段不签AD016/017等旧视觉证据缺口。
