# DEV-review-20261117-01 / TEST15 视觉 QA fields

阶段/执行人：QA独立复核，/root/qa_test15_intake，2026-11-20；fix_attempt_id TEST15-FIELDS-FIX-01。源码21项 `eefc0f3c6cc4ee8483203d5ead026f99d6c0d4885dffb328b5b034b033d9d878`。ledger/weight设计方向及令牌位于需求模块prototypes/，版本2026-11-06-3；原型prototype/index.html为2026-11-06-4修订1。已读对应暖纸/梅子紫、无衬线、错误态、表单/列表/键盘、44px规则。

实际模拟器SDK3.18.0/CLI0.3.11/Codex/automator0.13.0；逻辑宽375、内容721，截图608×1317含设备壳。原型375×812。只比较同状态内容、入口与反馈，不以不同原生导航/外壳作像素偏差计算。原型原件由作者在真实原型副本中置同类合成数据生成；QA实际view_image独立读取原件及自己的实现图。

| view / AC / TC | 同状态原型或等价基准 | QA实际截图 | 实际观察、限制 | 结果 |
|---|---|---|---|---|
| mp-ledger-home / F01-AC09 / TF03 | mini-fields-prototype-ledger-unknown.png | qa-fields-ledger-unknown.png | 本月1笔123.45与底部未知2笔分开，校正提示、两行入口可见；原型独立纸面、实现既有分组卡不同，不签整体还原 | PASS 本段状态 |
| mp-ledger-add / F01-AC09 / TF04 | 同上修正流+已实现同状态mini-fields-ledger-edit-date-required.png，设计令牌表单状态 | qa-fields-ledger-edit-date-required.png | 日期未知/日期不合法/禁用保存清晰；没有暗填今天；旧编辑布局一致，未有独立原型日期异常专图 | PASS 本段状态 |
| mp-ledger-stats / F01-AC09 / TF03 | 未知组原型语义及统计方向 | qa-fields-ledger-history-unknown.png | 历史月1元、近6月1元与未知底条分离，可见修改提示；未生成历史月原型专图，不签整页一致 | PASS 本段状态 |
| mp-ledger-home / F01-AC09,A29 / TF01 | mini-fields-prototype-ledger-error.png | qa-fields-ledger-amount-error.png | 明确“账目读取失败”与“重试”，无0元/正常笔数；既有红卡ghost与原型主按钮存在布局差异 | PASS 本段状态 |
| mp-weight-home / F01-AC14 / TF07 | 既有同态mini-fields-weight-error.png+设计错误语义 | qa-fields-weight-error.png | 明确读取失败与重试，正常体重卡不显示null；与同态实现基准一致，未单独生成weight错误原型图 | PASS 本段状态 |
| mp-weight-list / F02-AC22 / TF09 | mini-fields-prototype-weight-list.png | qa-fields-weight-list-scrolled.png | 24条scroll500仍有顶部右侧“记一笔”；实测88×44，left271/top4。原型标题同行、原生导航下sticky行，纵向不同；实际tap与取消回原scroll500另有记录 | PASS |
| mp-weight-add / F02-AC19 / TF11 | mini-fields-prototype-weight-add.png+截断反馈规则 | qa-fields-weight-note-truncated.png | 可见“备注最多50字，已截断”，输入行可见且真实value/form50，日期/单位未变；toast暂时盖文字不盖保存，原型更紧凑而现有卡片布局保留 | PASS 本段状态 |
| mp-weight-add / F02-AC17 / TF10 | 同一表单原型与保存中规范 | qa-fields-weight-saving.png | “保存中”与禁用视觉可见，保存228×56；actual disabled='true'/hold1由原始控件证据确认，非只凭颜色；数字键盘同步禁用 | PASS |
| mp-weight-voice-review / F02-AC22 / TF09 | weight设计方向确认回填语义 | qa-fields-weight-voice-review.png | 合成67.5公斤/11月19日/备注可核，确认回填真实tap后回原add保135斤；本图为辅助回填，不证明录音或AI服务 | PASS 辅助回调范围 |

以上4张原型图、2张同态实现基准、9张QA截图均在本段实际view_image读取。新入口/保存控件尺寸分别见qa-fields-weight-list-control.json、qa-fields-weight-saving-control.json。错误/编辑旧模板未新增尺寸测量；不把图片目视当全部无障碍实测。

既有差异：ledger首页支出行缺减号在本次before模板/entryView已存在；原型负号要求仍在，主理人知悉并保持七BUG范围，本次不改业务码或扩号。总体卡片、分类图标、底部导航、原生返回和页内布局差异不由本段签全页还原。真机、390/窄屏、系统输入法/焦点/读屏与旧AD016/017证据缺口仍NOT-RUN/沿原状态；本段限定状态、关键入口和反馈均无新遮挡阻塞。
