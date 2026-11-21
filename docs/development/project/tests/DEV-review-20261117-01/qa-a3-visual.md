# DEV-review-20261117-01 A3-01 visual checkpoint

QA测得全，2026-11-17；源aggregate `5c5ca167ca7fc1af553c379c6641c0c030f26861101d0612ca8f4fcba5b9f242`。限定本批失败最小复现，未完成设计一致性验收。官方微信CLI0.3.11/实际SDK3.18.0；逻辑375×721，PNG608×1316，中文/合成数据。

| view / TC | 状态与真实操作 | 原型配对 | 实现截图 | 观察结果 | 结论 |
|---|---|---|---|---|---|
| mp-weight-add / TC003-unit | 空表真实选磅，unitTouched=true | NOT-RUN | qa-a3-native-unit-before.png | 值空，磅和磅lb一致可见；取消可见、保存禁用 | 实际状态证据PASS |
| mp-weight-add / TC003-unit | 进入语音，合成finishSettle准备候选；真实确认回填并返回 | NOT-RUN | qa-a3-native-unit-after.png | 显示67.5公斤，原显式磅已被覆盖；保存启用 | 业务FAIL，BUG-review-003/A3-unit |

以上两图已由QA使用view_image逐张查看，截图内容和同对象数据新读一致。不是语音识别/麦克风/网络验证。空表0为输入占位符，观察结合valueDraft为空；不把占位符当已写0。备注未展开，不能由截图断言其内容；数据新读另证。

已查看现有tools/export_prototype.js、shot_prototype.js用法，未另造渲染系统。主理人收到产品失败后要求完成最小反例与安全释放即交修，本段未导出/渲染原型或追加同状态比对，因此不宣称像素还原、总览错误卡视觉或完整视觉AC通过。修复复核段需补正式同状态/同数据/同尺寸原型配对，系统返回/日期原生弹层/焦点保留为未验证。
