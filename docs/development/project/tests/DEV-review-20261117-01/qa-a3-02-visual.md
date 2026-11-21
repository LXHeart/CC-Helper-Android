# A3-02 最小状态视觉复核

2026-11-17，QA测得全。源码30文件aggregate `b39a539f6e9fd9558d355c22f6551cd7d77bf5b25cad300c568cb7d99fef8e60`。仅weight/add.js修复；WXML/WXSS、设计令牌与原型未改。本段按主理人窄修复派发只看必要同状态结果，不重做整套原型对图。微信CLI0.3.11/SDK3.18.0；逻辑375×721、PNG608×1316，中文合成数据。

| view / TC | 状态及真实动作 | 实现图 | 观察 | 结论 |
|---|---|---|---|---|
| mp-weight-add / TC003-unit | 空表选lb→语音候选→真实确认回填→原页 | qa-a3-02-unit-protected.png | 仍显示磅、灰0占位；保存禁用。新读text/valueDraft均空，不把占位0当存储数值 | 本状态PASS，原失败已修复 |
| mp-weight-add / TC003-note | 真实三空格input→候选note→真实确认回填 | qa-a3-02-note-protected.png | 67.5公斤与展开空白备注可见；保存可用，无重叠遮住主按钮。新读note精确为三空格，保存后单条67500g | 本状态PASS；空白与精确删空不混同 |

QA在本段用view_image实际逐张读取两图，与日志中的同页新读对照；首图为限流中断前有效完整场景，后图为恢复续接新段。中间主理人只恢复环境，没有代做业务断言。设计来源沿2026-11-06-3、mp-weight-add/mp-weight-unit-picker/mp-weight-voice-review，无可见结构改动。

未执行同状态原型像素配对、读屏焦点、系统返回、日期picker及系统单位确认弹窗、窄屏与真机。保留先前NOT-RUN/BLOCKED，不凭本次两图宣布整个视觉验收通过。
