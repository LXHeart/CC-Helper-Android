# PROJECT-UX-01 派发 · BUG-review-017/018

DEV-review-20261117-01；主理人2026-11-17授权本段。沿用dispatch-mini.md的项目/包/职责边界，N=2含root，全树仅1活动子席，禁止再委派。你不是唯一工作者，保留他方编辑与既有index，不commit/push/reset/stash。

输入：qa-project-bugs.md完整两条；UX-A04/A21/DoD38；architecture v2.1。生产35基线mini-b-02-source-baseline.json=0298b237c81c3736d2af906bba84706c9cf52a520a99e8c018ddb2a5edbb114c；执行436 qa-b-02-output-baseline.json=bb5eaf8dc2f347ef873c05ebe6c39137735b49838f36302b2813e0ca40279777，主理人刚核验一致。旧QA工程首轮42证据7be96932已冻结，不改。

固定结果：压缩成功resultPath图有语义明确的可访问名称和适用role；collage格数及间距两组导出禁用时在同一直接父容器内显示解释，导出成功/失败结束后恢复，不破坏44px热区、选中语义、导出锁及现有布局。overview已有明确说明属于工具误报，不改其UI。BUG017/018是首次发现的独立UX链，不作为BUG016的第二次同因失败。

唯一源码写范围：miniprogram/pages/kit/img.wxml、collage.wxml，必要局部样式及miniprogram/i18n/index.js；确需JS时先说明必要性与范围。不改tests/tools/需求；作者有限自查或证据脚本仅在本目录mini-ux-*。记录改变前后及必要状态检查，不扩全量门禁或重复图片像素工程。正式测试预期迁移归QA。

GUI如需由你独占，现已释放。CLI /usr/local/bin/wechatide -c Codex，skill0.3.11，实际工程/Users/LXH/claude/CC Helper/miniprogram，SDK3.18.0，已有AppID不改。上一QA已恢复5wx/删除6源/probe，overview单页loadError=false，系统tmp由平台回收。按已有文档入口及小payload执行，当前登录/版本先核；不要同条件重复CUA错误。可访问属性渲染检查与真实读屏严格区分；不需要实际相册/系统权限。

自然出口：两项最小修复、作者自查、实际截图及原型适用对照（适用边界诚实记录）、diff/可执行source+执行清单、mini-ux-receipt.md与索引；恢复自己替身/数据/页面，确认无在途任务，停止写入释放GUI。随后由原QA独立验证。不要自行修改守卫或全量mutation。
