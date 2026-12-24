# C-010 首页调整 · 主理人收口证据

- 记录人：主理人；日期2026-11-05（Asia/Shanghai）。本文件补充最终工程与文件核对，不修改独立评审官的结论。
- 当前方案与入口：[project交接](../../handoff.md)；决定D-191～D-193与[C-010沟通](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/history/conversations/2026-11-05-home-redesign.md)。
- 独立评审：[初审](../reviews/2026-11-05-home-redesign-round-1.md)、[修订1后复审](../reviews/2026-11-05-home-redesign-round-2.md)。最后一次工程补录回合遇429，评审原文保留，其末尾“工程收口待补”由本文件提供主理人证据；没有追加评审官署名或把工程结果写成浏览器通过。

## 文件身份

| 对象 | 最终实测 |
| --- | --- |
| 主原型 | 2026-11-05-2；15162行（换行符计数，与wc一致）；890969字节 |
| 主原型SHA-256 | `434a3c16bc2e464b8f042e7cc9012dde8c03e084a88b0bb0365c376edb9c997f`；与round-2独立复审输入一致 |
| 自包含HTML | 963183字节；SHA-256 `174f5db4b2261c545816832f201b353cf5dbaa090f864e6d63f7e64be6cbc39a` |
| L1 | prototype/core.js与miniprogram/utils/core.js逐字节相同；SHA1 `8a03bf8133ff5a98b216939f9bdeb596ea54f326` |

`node tools/export_prototype.js --no-render`退出0：完成内联L1、字体降级与无外链静态检查。明确跳过浏览器渲染，不据此证明像素、可用性或真实交付行为等价。

## 工程检查

| 检查 | 实跑结果与原始证据 |
| --- | --- |
| 专项VM/DOM | `node tools/verify-optimize.js`最终复跑退出0，21/21；[原型师专项记录](2026-11-05-home-d193-static.md)另列范围和未验证项 |
| 自检 | 退出0，272/272；`/tmp/cc-helper-home-20261105/selfcheck-final.log` |
| 小程序守卫 | 退出0，184/184；`/tmp/cc-helper-home-20261105/minicheck-final.log`；本轮未修改生产业务代码 |
| DoD双向对账 | 退出0，无阻塞；`/tmp/cc-home-r1-dod.log` |
| 文档数字 | `tools/sync_docnums.js`已收敛；`/tmp/cc-helper-home-20261105/sync-final.log`；最终仅补交接状态与本证据，不变受守卫实现规模 |
| 变异锚点预检 | 退出0，661锚全部可用，失配/不唯一/文件缺失均0；`/tmp/cc-helper-home-20261105/mutation-precheck-final.log` |
| 定向变异 | `MUTATION_ONLY=M99,M101,M125,M164 MUTATION_PARALLEL=1 node tools/mutation-check.js`退出0；4/4被抓，漏网0、产物解析损坏0、锚点质量问题0；`/tmp/cc-helper-home-20261105/mutation-targeted-final.log` |

定向变异的具体判据：M99错误模块ID被“五模块入口恰好五行”捕获；M101错误根页返回被“应回overview、实际home”捕获；M125错误escapeHTML数字被“规格24、实测22调用”捕获；M164移除导航事件被“五行必须绑定模块导航”捕获。均有目标守卫的具体失败，未靠语法崩溃抓到。未执行全量661条变异；早先误启动全量命令止于红基线，未进入变异循环。

既有自检/守卫中的损坏JSON、配额故障及简化DOM夹具错误日志为测试负例输出，不推导真实页面异常。当前专项VM运行模块初始化及事件无jsdomError；也不由此推导真实浏览器或微信通过。

## 当前评审状态与限制

修订1后独立复审：需求PASS；R-HOME-01/02/03在源码与独立隔离DOM层解决；原型行为NOT-VERIFIED、原型视觉NOT-VERIFIED、新增平台核验N/A，总评NOT-VERIFIED。当前规则需求就绪，用户尚待看稿反馈。

CUA读取现有file:原型页被URL协议安全策略拒绝，未通过浏览器、CDP、代理或其他表面绕过。没有当前画面截图、目视或真实浏览器点击证据；R-HOME-04/05继续待补。真实inert/可访问树、长内容、大数量、跨午夜、快速连点与写盘异常也未由本次专项证明。

最终核对通过：`node tools/docnums.js`退出0；`git diff --check`退出0；本轮27个当前文件U+FFFD零命中；8份当前需求/设计/交接/证据文档相对链接无缺失；主原型身份及导出字节数与本记录一致。未提交、推送、部署；既有工作区改动保留。
