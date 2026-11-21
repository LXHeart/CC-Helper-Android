# DEV-review-20261117-01 / TEST15-DATA-FIX-01 有限视觉复核

QA /root/qa_test15_intake，2026-11-20 08:13–08:19 +08。实际view_image读取下表全部标为“已读”的图片。源码8项aggregate a46292b979949a0dd014f435dd050c509efe4b25a04c953fdc413a1049d4e560。设计方向/令牌：docs/requirements/project/prototypes/design-direction.md、design-tokens.md及docs/requirements/todo/prototypes/对应两文件，2026-11-06-3；prototype/index.html 定点overview:3338、settings:3938/4001、alerts:4034、todo:viewList。project令牌全表输出曾截断，未读区不用于结论；本次仅暖纸/梅紫、错误danger语义、44px、状态可见性相关条款。

root已确认本批可用既有页面模板作为等价视觉基线：8生产修改中无WXML/WXSS/图标/i18n改动；修改是既有错误态/提示/开关的正确触发。与before/相关模板逐字一致，不借本批重设计历史模板。全项目像素还原不是本表结论。

模拟器SDK3.18.0，375px逻辑宽，windowHeight721（不含系统/导航），pixelRatio3；截图608×1317含设备壳，原型375×812。按逻辑内容比较，不给像素误差百分比。原型截图来源作者从真实prototype副本注入状态，QA已读原件。

| view/AC/TC | 状态/同态基线 | 已读实现图 | 实际判据/差异 | 本批结果 | 限制 |
|---|---|---|---|---|---|
| mp-todo-list / todoF07错误表 / A | mixed读错误；mini-data-prototype-error-clean.png已读，现有error模板等价基线 | qa-data-g1-todo-error.png | 明确“待办数据读取失败”；重试/清空待办均可见无截断；不是空态。原型纸白/保留tabs和新增，实现红卡/隐藏tabs和新增/多清空出口，差异before即存在；源F07明确清空出口 | PASS（本批错误状态可见） | 全原型还原NOT-RUN；历史差异不作本批FAIL，需后续视觉任务统一 |
| project-overview / projectA29 / A | todo卡错误且其余卡正常；before相同overview模板 | qa-data-g1-overview-error.png | 待办卡“待办概览读取失败”，相邻正常卡不被错误覆盖，查看待办可见 | PASS（本批状态） | 图底部体重入口部分出屏，可滚动；未扩全页安全区验收 |
| home/alert / expiryF06-AC01 / B | 扫描完成后终局提示；before相同alert模板/既有文字 | qa-data-b-alert-final.png、qa-data-g2-alert-center.png | 终局提示及牛奶名可见，原生实际finals1/muted0，空队列文案不误称全部有效；toast与持久结果一致 | PASS（本批alert呈现） | home无单独本轮截图，home刷新/角标依原生data和模块断言；全页面视觉NOT-RUN |
| mp-app-settings / expiryF07-AC04 / C | 错误导出toast，before同模板 | qa-data-c-export-refused.png | “导出失败，请重试”可见，未报复制成功 | PASS | 只签错误反馈，不签整页表单布局 |
| mp-app-settings / expiryF05-AC04 / C | analytics=false；mini-data-analytics-off.png作者图作为相同模板同状态参照，QA已读 | qa-data-c-analytics-off-visible.png | 灰色关闭switch及说明可见；当前checked=false和raw/cold false已分别证。样式/文案与作者同态一致 | PASS（本批关闭状态） | qa-data-c-analytics-off.png初图只显示toast，不能证明开关可见，已补visible图；真机未验 |

热区新测原件qa-data-visual-sizes.json：重试184×56、清空184×44、设置58×44，满足≥44px。原生switch57×32，外容器57×44；只证容器尺寸，未操作外缘证明扩展点击热区，不把原生switch32px高算已通过44px。无本批switch模板改动，本轮只签关闭可见与真实tap主控。

probe首轮全局selector query无页面scope返回null，原日志qa-data-visual-probe.log；finally恢复完成。第二轮用已有automator元素size+scrollTo实际可见，qa-data-visual-probe-attempt2.log。属于观测方法问题，不计实现失败。最终恢复见qa-data-end-restoration.json。

无需本批修复的视觉缺口：全原型还原、多屏/真机和switch容器外缘命中属于既有范围，保持未验，不用此PASS替代。若后续改变模板或root扩展视觉范围需按新diff重验。
