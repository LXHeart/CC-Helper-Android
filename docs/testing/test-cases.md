# 测试用例(cycle 2026-10-28-defect-fix-e2e)

## 索引

| TC-ID | REQ-ID/验收项 | 场景 | 角色 | 优先级 | 层 | smoke | 依赖 |
|---|---|---|---|---|---|---|---|
| TC-S01~S18 | REQ-010 等 | = L2 C1-C18(项目自有冒烟,tools/l2-smoke.js) | 用户 | P0-P1 | mp | ✓ | 环境 |
| TC-001 | REQ-001 | 录入→首页→统计→详情→编辑→删除全链 | 用户 | P0 | mp | — | — |
| TC-002 | REQ-002/CR-003 | 非法/未来/半组日期校验与定位 | 用户 | P0 | mp | — | — |
| TC-003 | REQ-003/CR-010 | 连续录入留页清空预填+悬空分类防御 | 用户 | P1 | mp | — | — |
| TC-004 | REQ-008/CR-004 | 日历翻月不关层/三处关闭/禁用格 | 用户 | P1 | mp | — | — |
| TC-005 | REQ-008/CR-011 | 清除日期/清空一组/隐藏组错误定位 | 用户 | P1 | mp | — | — |
| TC-006 | REQ-004/CR-007 | 已静音物品跨档无普通提醒、角标一致 | 用户 | P0 | mp | — | — |
| TC-007 | REQ-005/CR-008 | 免打扰终局挂起→退出补一次(mock 时钟) | 用户 | P1 | mp | — | — |
| TC-008 | REQ-006/CR-009 | 清空三态+幂等重试+密钥清除如实 | 用户 | P0 | mp | — | — |
| TC-009 | REQ-001/CR-005 | 写在飞窗口双击保存只一件(mock 慢写) | 用户 | P1 | mp | — | — |
| TC-010 | REQ-007/CR-012/013 | OCR Mock 链路:结构化清单+定位+仅名称不动分组 | 用户 | P1 | mp | — | — |
| TC-011 | REQ-007/CR-006 | 迟到识别结果跨保存不污染 | 用户 | P1 | mp | — | — |
| TC-012 | REQ-004 | 档位提醒恰好一次+去重位落盘 | 用户 | P0 | mp | — | — |
| TC-013 | R-001(轻量) | 反复进出添加页不累积识别请求 | 用户 | P2 | mp | — | — |

## 明细

### TC-001 录入→首页→详情→编辑→删除全链
需求:REQ-001。前置:空库种子(仅默认分类)。步骤:添加页选分类「食品」→名称「TC001 牛奶」→切直填→开日历选未来 7 天→保存。预期:toast 已保存、跳首页;首页列表出现该件、统计卡总数 1;点进详情名称正确;详情编辑改名称保存→首页/详情更新;详情删除→toast 与统计卡归零;getStorageSync 主键 items=[]。证据:页面 data+storage 读数。清理:种子重置(后续用例统一覆盖)。

### TC-002 日期校验与定位(CR-003)
需求:REQ-002。前置:种子一件 directExpiry="2026-02-30" 脏直填物品(模拟旧数据/脏值)。步骤:①详情→编辑→直接保存;②预期:保存被拦,mode 切到 direct 组,err.direct=「该日期不存在」,台账不变;③清除日期→填生产日期不填保质期→保存→半组拦截;④生产日开日历→未来日期格 disabled 点不动;⑤清空这一组→直填未来合法日→保存成功。证据:page.data(err/mode/calCells.disabled)+storage。

### TC-003 连续录入与悬空分类(CR-010/013)
需求:REQ-003。前置:种子 continuousMode:true、含自定义分类 c_x(带 1 件物品)与 lastCategory:"c_ghost"(已不存在)。步骤:①添加页 init→form.cat 为空(不预填悬空);②选 c_x 录一件保存→停留添加页、字段清空、cat 预填 c_x、mode 回 shelf;③去分类页删 c_x(先删其物品)→回添加页(连续录入)→cat 不预填;④chips 不渲染已删分类;⑤保存空分类→被拦「请选择物品分类」。证据:page.data.form/mode/cats+storage lastCategory。

### TC-004 日历弹层交互(CR-004)
需求:REQ-008。步骤:添加页 prod 开日历→连续点下月 3 次→断言 calOpen=true 且月份递变;点标题/星期表头/容器空白→不关;点未来禁用格(生产目标)→不关不回填;点今天→回填 prod 且关层;再开→点遮罩→关;再开→点「关闭」按钮→关。证据:page.data(calOpen/calMonth/calYear/form.prod)+元素存在性。

### TC-005 清除与定位(CR-011)
需求:REQ-008。步骤:①生产组选日期→点「清除」→prod 清空且日历不弹开;②填生产+保质期→点「清空这一组」→组内两字段都空、开封组值(预填)不受影响;③构造:当前在直填组填合法值,但生产组藏有半组(只保质期)→保存→自动切到生产组显示错误;④清除生产日期后保存成功落直填。证据:page.data(err/form/mode)+storage。

### TC-006 已静音跨档无普通提醒(CR-007)
需求:REQ-004。前置:种子物品 A(days=0,alerted="" ,ackAt=昨天)+物品 B(days=1,无 ackAt)。步骤:进首页→断言:toast 无 A 的普通提醒(只可能 B 一条聚合)、铃铛角标 unreadAlerts 不含 A;storage 中 A.alerted 已置位(档位照常记录)、ackAt 保持。预期依据:§7.4 角标公式+CR-007。

### TC-007 免打扰终局挂起与补提示(CR-008)
需求:REQ-005。前置:种子物品 A(ackAt=3 天前,已过期 days=-3,handledAt 空),db.dnd=true。步骤:①mock 时钟=23 点→进首页→断言无终局 toast、A 无 handledAt(内存+磁盘)、留在已停止提醒分区;②mock 时钟=9 点→再进首页→恰好一条终局 toast(含名称)且 handledAt 落盘;③再进→不重复、A 退出统计卡。证据:toast 记录+storage+page.data。夹具:mock Date.prototype.getHours,用后恢复。

### TC-008 清空三态与幂等(CR-009/001/015)
需求:REQ-006。步骤:①种子 2 件物品+AI 密钥+损坏副本键;②mock wx.removeStorage 对 CORRUPTED_KEY 恒失败→设置页清空(确认弹窗 mock confirm)→断言:主库已清(items=0/界面空态)、toast「部分数据未能清除」;③再点清空(mock 移除恢复正常)→toast「已清空全部数据」、CORRUPTED_KEY/PREFS/密钥键全不在(getStorageSync 空);④mock removeStorageSync 抛错+密钥存在→单独清密钥→toast「密钥清除失败」且界面仍显示已配置;恢复 mock。证据:storage 键逐一断言+toast 序列。

### TC-009 写在飞双击保存(CR-005)
需求:REQ-001。步骤:mock wx.setStorage 延迟 1.5s 兑现(仅 LS_KEY);填合法表单→快速连点底部保存 2 次+顶部入口 1 次→等写兑现→断言主键只被写一次的量(items=1,一件物品)、toast 一条已保存;恢复 mock 后失败路径:mock 失败→保存→toast 保存失败→再保存(mock 正常)→成功(锁已释放)。证据:storage items 数+写次数计数(mock 内计数)。

### TC-010 OCR Mock 链路:核对清单与分组保持(CR-012/013)
需求:REQ-007。前置:无密钥(mock wx.request 直接返回 OCR 文本,识别/抽取两跳都 mock 成功)。步骤:①添加页空表单→点图片识别入口→mock chooseMedia 返回图片→链路走完→结果浮层含「读到」原文+6 行清单(名称已填入/生产日期已填入/保质期已填入/开封日期未识别到留空…)+「填到:按生产日期(已切到这一组)」;②点「生产日期」行→浮层关+切组+日历开在该字段;③再识别一次返回仅名称(表单已有名称)→行状态=「理解成 X,表单里已有值,未覆盖」;④手动切直填→识别仅名称→mode 保持 direct。证据:浮层元素文本+page.data(voiceResult/ocrResult rows/mode/form)。

### TC-011 迟到识别不污染(CR-006)
需求:REQ-007。步骤:mock wx.request 延迟 3s 返回第一件文本;发起 OCR→不等结果,手填第二件(名称 TC011-B,直填未来 7 天)保存;等迟到响应到达→断言:表单仍为保存后的空/新件状态(名称非第一件)、无结果浮层、无「来自图片」标记;埋点 voice/ocr result 不含迟到件。证据:page.data.form/ocrResult(null)+storage items[0].name=TC011-B。

### TC-012 档位提醒恰好一次(CR-002 落盘)
需求:REQ-004。前置:种子物品(days=0,alerted="",notify=true)。步骤:①进首页→toast 一条聚合提醒(T0 档)、角标=1;②退出再进(reLaunch)→无新 toast(alerted 已落盘);③读 storage alerted 含 0/1/3/T7 全置位;④提醒中心显示该件;「先别提醒」→角标归零;「恢复提醒」→角标回 1(不重新弹历史档位)。

### TC-013 R-001 轻量:页面往返不累积识别请求
需求:R-001(模拟器可测部分)。步骤:mock wx.request 计数;进添加页→(模拟器录音若可)录音取消/或直接发起 OCR 一次→返回首页→再进添加页→再发起一次→断言每次识别恰一次请求、无重复;onUnload 后旧回调无 setData 异常(console 无 exception)。真机监听语义(累积/覆盖)不适用模拟器→L3,如实标注。

## 写操作台账约定

全部写=临时工程模拟器 storage 种子/业务写;对象=LS_KEY(shelf-life-manager-v1)/PREFS_KEY/AI 密钥键/损坏副本键;原值=上一用例种子;清理=每用例种子重置+收尾 closeProject;授权范围见 state.consent_scope。
