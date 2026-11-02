# round-1 执行记录

周期 2026-10-28-defect-fix-e2e · 脚本 `fixtures/run-round1.js`(原 `.e2e/stack/run-round1.js`;WeChat DevTools CLI auto + miniprogram-automator,端口 19119,临时工程 `$TMPDIR/cc-helper-l2-project`,测试号 wxf4ae013f03f2847c)
构建:HEAD d786c72 + 工作区未提交缺陷修复(16 CR + R-001)
模式:mixed——AI 识别链路 Mock(chooseMedia/compressImage/request 两跳;图片文件走真实沙箱文件与真实 FSM/b64);存储/页面/日历全真实;DND 用 evaluate 补 `Date.prototype.getHours`

## 最终结果(取每用例最新适用结果)

计划 13 = pass 13 + fail 0 + blocked 0 + not-run 0。**未发现产品缺陷**;历次失败全部为测试脚本缺陷(见过程记录)。

| TC-ID | REQ-ID | 阶段 | 尝试 | 结果 | 实际观察与断言 | 证据 | BUG |
|---|---|---|---|---|---|---|---|
| TC-001 | REQ-001 | test | 2 | pass | 录入→首页列表/统计→详情→编辑改名→删除全链,主键 items 落盘为空 | screenshots/round-1/TC-001/attempt-1-home.png;logs/attempt3-full-8of13.log(✗)→logs/attempt4-focus5-2of5.log(✓) | 无 |
| TC-002 | REQ-002 | test | 1 | pass | 非法直填 2026-02-30 拦截+err.direct+切直填组定位;半组拦截;未来日禁选;清组后可存 | 无截图;logs/attempt3-full-8of13.log(✓) | 无 |
| TC-003 | REQ-003 | test | 3 | pass | 连续录入留页清空预填;悬空分类不预填;已删分类保存被拦;删分类清 lastCategory 引用 | 无截图;logs/attempt3(✗)→attempt4(✗)→attempt5-focus3-3of3.log(✓) | 无 |
| TC-004 | REQ-008 | test | 3 | pass | 连续翻月 3 次不关层;标题/表头点不关;禁用格不关不回填;选今天回填;遮罩/按钮关闭 | 无截图;logs/attempt3(✗)→attempt4(✗)→attempt5-focus3-3of3.log(✓) | 无 |
| TC-005 | REQ-008 | test | 1 | pass | 清除不触发日历;清空一组零破坏;隐藏组错误定位(CR-011) | 无截图;logs/attempt3-full-8of13.log(✓) | 无 |
| TC-006 | REQ-004 | test | 1 | pass | 已静音件跨档:无普通提醒、角标一致、档位照常置位(CR-007) | screenshots/round-1/TC-006/attempt-1-home.png;logs/attempt3-full-8of13.log(✓) | 无 |
| TC-007 | REQ-005 | test | 1 | pass | DND(补时钟 23 点)静音过期件挂起不归档;退出 DND 恰好一次+落盘(CR-008) | screenshots/round-1/TC-007/attempt-1-dnd.png;logs/attempt3-full-8of13.log(✓) | 无 |
| TC-008 | REQ-006 | test | 1 | pass | 损坏副本删除失败注入→「部分未能清除」toast;附属键尽力删除;重试全清;密钥清除失败如实提示+界面仍显示已配置(CR-009) | 无截图;logs/attempt3-full-8of13.log(✓) | 无 |
| TC-009 | REQ-001 | test | 2 | pass | 真实按钮第一击+evaluate 连发 onSaveTop×2→只 1 件;setStorage 失败注入→失败 toast 停留本页→恢复→重试成功共 2 件(CR-005) | 无截图;logs/attempt3(✗)→logs/attempt4-focus5-2of5.log(✓) | 无 |
| TC-010 | REQ-007 | test | 3 | pass | OCR Mock 链(真沙箱图):主路径抽取回填 name/prod;清单 6 行、名称行 filled、groupKey=shelf、mode 切生产组;点行关浮层+切组+开日历;二次仅名称识别 mode 保持、名称不覆盖 kept(CR-012/013) | screenshots/round-1/TC-010/attempt-1-ocr-result.png;logs/attempt3(✗)→attempt4(✗)→attempt5-focus3-3of3.log(✓) | 无 |
| TC-011 | REQ-007 | test | 1 | pass | 延迟 3s 识别:期间保存第二件;迟到响应不回填不弹;重进添加页旧回调不写新表单(CR-006) | 无截图;logs/attempt3-full-8of13.log(✓) | 无 |
| TC-012 | REQ-004 | test | 1 | pass | 首达 toast 恰一次;重进不弹(alerted 落盘);先别提醒 ackAt 落盘+待处理清空;恢复 ackAt 清空+重新计入 | 无截图;logs/attempt3-full-8of13.log(✓) | 无 |
| TC-013 | R-001 | test | 1 | pass | 页面往返 2 轮:OCR 恰 2 跳、extract 恰 2 跳(无重复绑定);无新增未捕获异常(R-001) | 无截图;logs/attempt3-full-8of13.log(✓) | 无 |

「尝试」列=该用例拿到的首个 pass 所经历的总执行次数(全量+定向重试;以 logs/ 三份原始日志 + results.json 为准,与下「尝试历史」表一致)。证据列路径相对本周期目录 `docs/testing/cycles/2026-10-28-defect-fix-e2e/`(screenshots/ 与本文件同级的 logs/);截图为脚本「尽力而为」产物,仅 4 例留图,其余以 stdout 日志为证据。

## 尝试历史(保留失败)

| 尝试 | 范围 | 结果 | 失败与原因(全部为测试脚本缺陷) |
|---|---|---|---|
| 全量 #3(21:0x) | 13 | 8/13 | TC-001 编辑步缺「编辑页渲染完」等待;TC-003 分类删除按钮按行索引取(按钮仅对自建分类渲染);TC-004 页面句柄多次翻月后过期;TC-009 第二击按钮句柄随跳页失效;TC-010 mock extract 双重序列化(见下) |
| 定向 #4 | 5(001/003/004/009/010) | 2/5 | TC-001/009 修复通过;TC-003/004 定位到上述根因;TC-010 深挖出 mock 双重序列化 |
| 定向 #5 | 3(003/004/010) | 3/3 | 全部通过 |

更早的 #1/#2 与调试轮的问题清单(均为测试脚本缺陷,已修):
1. 对从未 mock 过的方法调 `restoreWxMethod` 会破坏懒注入桥 → 只恢复实际 mock 过的方法(MOCKED_NOW 集合)。
2. automator 序列化 mock 返回值,嵌套函数被剥 → getFileSystemManager 不可 mock,改 evaluate 用真 FSM 写真图、chooseMedia/compressImage 返回真实路径,读文件/b64 走真实实现。
3. 清空后主键是删除非空库,readDb 返回 null → 断言兼容。
4. clearAll 附属键=尽力删除(单键失败不阻断)→ aikey 断言方向修正。
5. `ocrResult.groupChanged` 语义=两个具体分组之间的切换;空表单首识恒 false → 改断言 mode==="shelf"。
6. alert 页无 badge 字段(仅 expiring/expired/muted)→ 断言改分区。
7. 元素慢渲染查不到/重渲染后句柄过期 → tap/tapNth/input/pickDate 统一等待+重查重试。
8. 连击保存:第一击真实按钮,第二/三击单次 evaluate 连发(锁交错语义由 L1 cr005 gated 桩覆盖)。
9. **TC-010 关键**:request mock 的 extract content 生成式写成 `JSON.stringify(JSON.stringify(obj))`(双重序列化)→ ai.extract 剥壳后 JSON.parse 失败 → 静默兜底接管 → 兜底解析器抽不出 ISO 生产日期 → form.prod 空。修正为单次序列化后主路径抽取回填正常。此为 **mock 侧缺陷**,产品代码的「抽取失败静默兜底」行为本身符合规格(§16.2 已决)。

## 写操作台账

| 用例/时间 | 操作 | 对象 | 原值 | 清理 | 状态 |
|---|---|---|---|---|---|
| 全部 | storage 写入(临时工程模拟器) | LS_KEY 等本程序键 | 空(每用例重播种) | 脚本收尾 closeProject+删临时目录 | 已清 |
| TC-010/011/013 | setStorageSync AI_KEY="sk-e2e-mock-0001"(假密钥,request 已 mock 不出网) | `+_aikey` | 无 | clearExtraKeys/清空 | 已清 |
| TC-010 | 沙箱写 e2e-ocr.jpg(1x1 JPEG) | USER_DATA_PATH | 无 | 随临时工程销毁 | 已清 |

## 迁移整理修正记录(2026-11-02,文档迁移批 E · fused-mp-dev-qa)

本文件随 `.e2e/` 整体迁入 `docs/testing/cycles/2026-10-28-defect-fix-e2e/rounds/round-1/`。迁移时按盘点 `.zcode/doc-migration/inventory/testing.md` §三-1/2/3 与方案 #63 对「最终结果」表做了下列**记录层面**的修正;结果(13/13 pass)、观察与断言文字、过程记录与写操作台账未动。原值如下保留,可逆向核对:

| 行 | 列 | 原值 | 修正值 | 依据 |
|---|---|---|---|---|
| TC-002 | REQ-ID | REQ-003 | REQ-002 | `docs/testing/test-cases.md` 索引 + `coverage.md` 映射(两者一致,本表错列) |
| TC-003 | REQ-ID | REQ-002 | REQ-003 | 同上 |
| TC-004 | REQ-ID | REQ-004 | REQ-008 | 同上 |
| TC-005 | REQ-ID | REQ-003 | REQ-008 | 同上 |
| TC-006 | REQ-ID | REQ-005 | REQ-004 | 同上 |
| TC-012 | REQ-ID | REQ-005 | REQ-004 | 同上 |
| TC-013 | REQ-ID | REQ-008 | R-001 | 同上(R-001 轻量项,非 REQ) |
| TC-001 | 尝试 | 3 | 2 | logs/attempt3(✗)+attempt4(✓)=2;results.json attempts=2 |
| TC-010 | 尝试 | 4 | 3 | logs/attempt3(✗)+attempt4(✗)+attempt5(✓)=3;results.json attempts=3 |
| TC-012 | 尝试 | 2 | 1 | logs/attempt3(✓)一次即过,attempt4/5 为 `--only` 跳过;results.json attempts=1(盘点漏记,本次核日志补正) |
| 全部 13 行 | 证据 | `rounds/round-1/shots/TC-xxx/` 或 `shots/TC-xxx/` | 实际截图文件 / 「无截图」+ 对应 log | `shots/` 目录从未存在;实际截图在 `screenshots/round-1/`,且仅 TC-001/006/007/010 四例留图(脚本 H.shot 尽力而为) |
| 页眉 | 脚本路径 | `.e2e/stack/run-round1.js` | `fixtures/run-round1.js` | 随迁移重算 |

更早的 #1/#2 与调试轮没有留下 log 文件(只在上「尝试历史」文字中记述),因此「尝试」列只能按现存三份 log + results.json 计,与原作者「首个 pass 所经历的总执行次数」定义一致。
