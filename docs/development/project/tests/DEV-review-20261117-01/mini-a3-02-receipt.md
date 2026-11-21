# A3-02 两反例修复回执

cycle-id：DEV-review-20261117-01；T-review-001 A3；attempt：DEV-review-20261117-01-A3-02；执行人：跑得顺；BUG-review-003 / CR003。2026-11-17 Asia/Shanghai。

输入为 architecture v2.1 §3.5 与 history/architecture-A3-clarification.md，已完整读取 qa-a3-record.md、qa-a3-lifecycle-first.log。输入源码30文件 aggregate `5c5ca167ca7fc1af553c379c6641c0c030f26861101d0612ca8f4fcba5b9f242` 已核验无变化；HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`。原始两红重新执行并保留在 mini-a3-02-original-red.log（2 FAIL），不覆盖QA原件。

最终源码 aggregate：`b39a539f6e9fd9558d355c22f6551cd7d77bf5b25cad300c568cb7d99fef8e60`，mini-a3-02-source-baseline.json，verify=true。完整清单 mini-a3-02-source-files.json；输入快照 mini-a3-02-before/；A3-01→02增量 mini-a3-02-incremental.diff。本轮**只改 miniprogram/pages/weight/add.js**，53个正式测试文件哈希全部不变（mini-a3-02-qa-unchanged.json）。未修改需求/架构/QA证据、共享配置、依赖、B组；无Git暂存/提交/推送。

## 修复

- applyPendingVoice 只有数值空且 unitTouched=false 才成组填 text+unit；已显式选单位时，同/不同候选单位均保留原空值+单位，不自动换算或拼数。候选无效/缺数值也不占用组，复用现有 L1 normalizeWeightInput/rawOutOfRange。
- 新增本表单 noteTouched：真实 onNoteInput 即置真（包括清空/空白），仅未触碰空备注允许回填。onLoad及成功会话失效初始化；设置/语音往返、onShow、识别重试及写失败不重置。程序回填/展开收起备注不置真。
- v2.1明确候选日期无效/未来不清原日期，故回填前复用 validateDate；dateTouched保护、单位确认取消规则不改。
- 不新增持久字段/IF/框架/依赖/弹窗；沿 F02连续操作及AC03/04/11/22/23、F03 B9/AC19，原保存与来源导航不变。

## 定向验证

环境：Node v22.22.3；微信开发者工具官方CLI0.3.11，实际SDK3.18.0，项目miniprogram/，截图608×1316（逻辑375×721）。

| 验证 | 原始证据 | 结果 |
|---|---|---|
| `node --test miniprogram/tests/review-a3-lifecycle.test.js miniprogram/tests/t-weight-001-pages.test.js` | mini-a3-02-lifecycle.log | **44/44 PASS**：原两红变绿；before-reader-ready/loaded完整生命周期、135斤/日期备注/偏好新读、单位确认/取消、失败重试、五来源取消保存/编辑及冷读。 |
| `node docs/development/project/tests/DEV-review-20261117-01/mini-a3-02-author.cjs` | mini-a3-02-author.log、同名cjs | **20/20组 PASS**：三单位显式选择×同异候选6组，均空值/原单位/禁保存/确认零写，独立字段可填；备注清空/空白/非空3组往返、实际读取、失败重试和冷读67500g；展开取消不创建意图、成功失效及新表初始化；缺失/非法/未来候选日期、显式今天/历史日期；无效/缺失候选体重保原组。 |
| `node --check miniprogram/pages/weight/add.js` | mini-a3-02-syntax.log | exit0。 |
| 53正式测试文件输入/输出哈希 | mini-a3-02-qa-unchanged.json | ok:true，无修改。 |
| 30源码完整manifest复核 | mini-a3-02-baseline-verify.log | ok:true，无漂移。 |

20补充组通过的是生产Page生命周期/handoff→ready/真实reader及commit，替身仅外部wx IO与modal响应；不视作原生输入或ASR。TC008只读聚合、L1与storage本段字节未改，沿用QA A3-01独立38项PASS及其证据；不重复跑无影响矩阵，不把引用项计入本轮64项。本轮没有新的作者测试失败；A3-01有效交付失败1保留，A3-02尚待独立QA结算，不与A1历史失败相加。

## 原生确认链与截图

mini-a3-02-native.log逐次保留官方CLI命令、时间、响应；辅助脚本均以mini-a3-02-native开头。simulator_refresh成功后读当前页，再安装合成IO。实际运行新增noteTouched字段且行为正确，刷新动作本身不作编译成功证明。

1. 真实总览.q-weight→.unit-pick→lb：空值/lb/unitTouched=true。真实.voice-btn→合成finishSettle准备67.5kg候选→真实核对主按钮确认→原页onShow/ready：**text/valueDraft均空、unit=lb、canSave=false、records=[]、sets=0**，独立候选备注正常填入。
2. 真实取消回总览→再次新增，noteTouched=false。真实展开备注并 input 三个空格，读得noteTouched=true。真实语音入口/核对确认返回：**备注仍三个空格**、未手选组正确填67.5kg；确认本身仍sets=0。真实保存后仅1条67500g、note三个空格、source=voice，返回体重首页。
3. finishSettle仅为合成识别结果准备，不替代核对确认点击；未发录音/ASR请求，不声称真实识别服务验证。
4. **没有重复空串input**（QA已证-32602/min1拒绝）；三空格是不同且成功的真实输入，用于验证空白意图，不冒充精确删空。精确备注清空原生仍BLOCKED；Node真正input事件的清空反例已过。

已实际view_image读取 mini-a3-02-unit-protected.png、mini-a3-02-note-protected.png：前者空输入的既有灰0占位+磅，保存禁用；后者67.5公斤、展开空白备注、保存可用。原样沿设计方向/令牌2026-11-06-3及mp-weight-add；本次无WXML/WXSS改动。截图证明实际状态，未做同状态原型像素配对，不声称整体视觉验收。

## 环境恢复与未验边界

末次恢复：8个wxIO引用恢复，真实6键原始值/存在位逐项相等，真实写/删转发均0，pending0，probe删除；只读重新加载state=ok/writable=true，末页overview、loadError=false、reloadPending=false。原始恢复结果在mini-a3-02-native.log；GUI已释放主理人，本席不再操作。

保留先前边界：原生精确清空备注、系统单位确认取消/日期picker取消/系统返回或手势/真实焦点、同状态原型配对、真机/真实ASR。本段未新增相关平台操作，没有重复CUA失败路径。隐私/权限/包体：只增实例布尔与现有L1检查，无新网络、权限、依赖或数据出站；合成IO恢复证据完整。

T-review-001 A3-02代码与定向自查完成，BUG-review-003待原维度复核和QA；作者不能关闭。**IS_PASS=否（完整A3仍有必需未验边界）**；本次派发两反例及已要求原生单位链通过，允许交QA。契约疑问无。源码/manifest冻结，停止写入，下一责任主理人交QA。
