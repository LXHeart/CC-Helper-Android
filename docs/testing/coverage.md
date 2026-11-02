# 覆盖映射(cycle 2026-10-28-defect-fix-e2e)

| REQ-ID/验收项 | 页面/操作 | 角色/状态/分支 | TC-ID | 设计缺口 | 最新有效结果及证据 |
|---|---|---|---|---|---|
| REQ-001 录入主链 | add/home/detail | 正向+编辑+删除+连击锁 | TC-001, TC-009, S:C4/C5/C6/C8 | — | **pass**(round-1 + round-2 回归;results.md) |
| REQ-002 日期合法性 | add(校验/日历) | 脏值编辑/半组/未来/闰平年 | TC-002, TC-004 | 闰 2-29 接受由 L1 cr003 覆盖(GUI 边界日历可选格间接证) | **pass**(两轮) |
| REQ-003 连续录入 | add/category | 预填/留页/悬空分类 | TC-003, S:C8, EX-02(默认开) | — | **pass**(round-1+回归;EX-02 证实恢复库默认 continuousMode=开) |
| REQ-004 提醒档位与静音 | home/alert | 首达/跨档/静音/恢复/终局 | TC-006, TC-012, TC-007 | 提醒开关关闭分支由 S:C7 邻近+L1 覆盖 | **pass**(两轮) |
| REQ-005 免打扰 | home/alert | 时段内挂起/退出补一次 | TC-007 | mock 时钟夹具(真机时钟不可控) | **pass**(round-1;时钟为 evaluate 夹具,真机待 L3) |
| REQ-006 持久化与清空 | settings | 三态/幂等/密钥/副本 | TC-008, S:C6, EX-02 | — | **pass**(损坏冷启动恢复由 EX-02 补上:副本留证+空库重建+可写) |
| REQ-007 识别回填 | add(OCR mock) | 清单/定位/分组保持/迟到 | TC-010, TC-011 | 语音通道(麦克风)留 L3;真实服务留 L3 | **pass**(两轮;OCR/extract 全 Mock,主路径抽取回填已验证) |
| REQ-008 日历交互 | add | 翻月/关闭/清除/定位/边界 | TC-004, TC-005 | 年界补位格(1899/10000)GUI 不可达(翻页受限),由 L1 cr016+onCalPick 防御覆盖 | **pass**(两轮) |
| REQ-009 设置如实 | settings | 密钥/开关/导出 | TC-008, EX-03, S:C7 | 阈值细粒度由 S:C7+L1 覆盖 | **pass**(EX-03:导出 payload=JSON 字符串含台账、AI 密钥不进导出) |
| REQ-010 页面可用性 | 全部 35 页 | 可达/渲染/闭环 | S:C1-C18 | kit loading 契约缺口(既有,HEAD 已由并行会话修复) | **pass**(冒烟 18/18) |
| R-001 | add | 页面往返/请求计数 | TC-013 | 真机监听语义留 L3 | **pass**(两轮:OCR/extract 各恰 2 次、无新增未捕获异常) |
| (探索)首启空态 | home/add/alert/settings | 全空仓可用 | EX-01 | — | **pass** |
| (探索)损坏主键冷启动 | app/storage | 副本留证+重建+可写 | EX-02 | — | **pass** |
| (探索)导出 | settings | 隐私授权→剪贴板 | EX-03 | requirePrivacyAuthorize/setClipboardData 为 mock;真机隐私弹窗留 L3 | **pass** |

统计(终态):需求设计覆盖 10/10;用例 18(冒烟)+13(round-1)+3(round-2 探索)=34;**通过 34/34**;需求验收通过 **10/10**(范围内);产品缺陷 **0**;测试脚本缺陷 11 项(修复过程见 round-1/results.md 过程记录)。
