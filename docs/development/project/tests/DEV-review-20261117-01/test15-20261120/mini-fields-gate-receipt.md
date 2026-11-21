# TEST15 字段热区规范第二次修复回执

cycle-id：DEV-review-20261117-01 / TEST15；D-223；T-ID：T-review-001-test15-fields-gate-fix-dispatch；BUG-TEST15-GATE-01；fix_attempt_id：**TEST15-FIELDS-FIX-02**；作者 `/root/mini_test15_data`；2026-11-20。

**单文件修复完成，IS_PASS=是（本次静态等效修正范围）。已冻结源码交回QA；未执行或代签六闸，也未操作GUI。** 保留TEST15-FIELDS-FIX-01已送验有效源码失败1事实，门禁其他方法失配不并入本源码失败。

## 根因、规则与修正

源依据weight F02-AC22新增可达入口、project UX-A-05/R-0（`docs/requirements/project/prototypes/ux-spec.md`约1016、1466行）。原`.list-add`已有`width:88px !important`及`min-height:44px`，但冗余`min-width:88rpx`在规则扫描中为窄屏37.5px约束，违反热区绝对单位要求。此为源码规范失败，不声称原模拟器实际按钮小于44。

唯一改动：`miniprogram/pages/weight/list.wxss` `.list-add`，**`min-width:88rpx` → `min-width:44px`**。其他声明、模板onAdd绑定、JS来源/返回/定位均未改。固定88px宽、flex:none、border-box、44px最小高使320/375/390/430源矩阵上前后宽均88、高下限均44；旧最小宽37.55/44/45.76/50.45均不超过固定88，新的44亦不超过88。因此在源矩阵上外观等效、触区不缩小。

## 基线与范围保护

- 输入生产35项`test15-production-baseline.json` aggregate `24a3b80490a01103ed61b98918240e22bb82c205ac25c47cb9855952a82ca213`已verify PASS；输入10正式测试`d52836ab5097e6c8b0663a518512e066c4210c038d19f6e246055d8509a76d4e`、架构3文档`31667f86d5aa219ae99b6463ac05d394c2e64306ed961787ad69380a39c02b2b`亦PASS，见`mini-fields-gate-input-verification.json`。
- 原字节`mini-fields-gate-before.wxss`，输入单文件manifest `mini-fields-gate-input-baseline.json`；精确差异`mini-fields-gate-diff.patch`。
- 最终单文件manifest `mini-fields-gate-code-baseline.json` aggregate **`1bb44190be477e46bf5f80eaa4e4f99e33ae52a71785dd054fcfa338368d32e5`**。
- 便于QA接续的新35项manifest `mini-fields-gate-production-baseline.json` aggregate **`b6c7aa7a147f76577b5704b3c7352c11c0fc1220eb482ad6ef47ccae006e79cd`**；未覆盖root旧权威manifest。
- 最终原35清单仅此文件变化、其他34源exact；原21字段清单仅此文件变化、其他20源exact。10正式测试/架构3文档仍verify PASS；Git暂存前后字节摘要exact；diff-check exit0。证据`mini-fields-gate-final-verification.json`。

## 适用验证与视觉等效出口

命令：`node <E>/mini-fields-gate-selfcheck.cjs`，exit0；`mini-fields-gate-selfcheck.json/log`。临时作者自查只写授权E，读取当前`tools/minicheck.js`现有sizeDecls解析器执行，不修改工具/正式测试。作用域仅`.list-add`：原声明必报1个UX-A05违规、新声明0；模板真实bindtap=onAdd，最小高44px；四源宽度的固定宽/最小高相同。此为定向静态判据与前后反例，不称为正式UX-A01/05/06三条全工程执行。

本次仅合法尺寸值/单位替换，模板/事件/运行逻辑和布局声明均不变；按brief授权的等效出口，不重跑业务链、不触发IDE编译/刷新。**本次局部编译、运行截图为NOT-RUN；静态通过不冒称新包原生PASS。** QA下一席执行实际门禁复核。未新增无关测试。

视觉复用依据：`qa-fields-visual.md` TF09及`qa-fields-weight-list-control.json`记录同类24条scroll500，88×44、left271/top4，onAdd进入及取消回原实例/scroll500另有原件。本席再次实际view_image读取`qa-fields-weight-list-scrolled.png`：右侧“记一笔”可见，无新布局判断缺口。结合单声明diff与四宽度等效证明，沿用旧图作为既有外观依据；未把旧图改名伪称修后截图。原原型布局差异、多屏真机/读屏/AD016/017仍沿既有未验状态。

## 交接

源码冻结，仅该WXSS变化，tools/正式测试/配置/依赖/需求/③未改，未stage/commit/push。契约无变化，无新平台风险。

本席从未连接IDE/SDK或执行微信CLI，GUI/业务库/文件资源未操作；沿QA最后09:57:49.863原生恢复回执，本次不冒称重新采样。无本席在途进程、写入或弹窗。源码交root转QA，GUI仍保持上席释放状态。
