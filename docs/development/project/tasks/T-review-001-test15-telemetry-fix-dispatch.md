# TEST15-DATA-FIX-02 · AD020普通统计公共字段修正

root派发，DEV-review-20261117-01 / TEST15，D223持续授权，N2含root、唯一1子席、禁止再委派。待原C完整回传后激活；当前自然检查点已证当前生产FAIL。项目 `/Users/LXH/claude/CC Helper`；包 `/Users/LXH/.codex/skills/fused-mp-dev-team`。E=docs/development/project/tests/DEV-review-20261117-01/test15-20261120，R=docs/development/project/reviews/DEV-review-20261117-01。

## 已确认输入与计数

AD020/R-TEST15-S-001，关联expiry004。先读R/test15-ad020-correct-intake.md、E/arch-telemetry-receipt.md及当前task契约§5（v1.2）、architecture§3.8（v2.3）。源PRD公共字段业务预期已明确，无新用户取舍；C独立真实settings两种件数及49普通事件对照确认FAIL，本次allow限制导致48普通事件漏件数。旧AD010/013时序段exact/定向5PASS，不是已证实原同意时序根因重败。

root据C有效复核记TEST15-DATA-FIX-01关联源码失败1，当前第二attempt为TEST15-DATA-FIX-02；旧CR1/CR2/ARCHITECT/CR3及FIELDS-FIX01失败1全部保留，不重开周期或增加旧问题额度。源码正确性确认后的实际再次失败沿原升级梯子，作者不得自行再造修3。

## 唯一源码范围与必需结果

唯一可写`miniprogram/utils/track.js`及E/mini-telemetry-*作者证据。其他34生产、所有正式测试、工具、契约/PRD/③、Git暂存只读；你不是唯一工作者，不回退他人编辑。无GUI/真实外发/依赖安装。

恢复所有49个已登记普通事件的统一item_count（合法items排除demo），不得依赖core事件业务props表是否列该字段；analytics_toggle是唯一例外，在任何items访问前排除，开和关均不带件数，不能要求调用者记得传omit才安全。普通事件omit参数不能另造公共件数例外。session/device/item_count不得被调用方data覆盖，业务props白名单和枚举规则、读取/维护/设备就绪/持久同意/force边界、异常吞吐与原成功回调时点保持。不得只修threshold handler或给所有core行填字段，不退回先算后删，不加新注册表/helper框架。

`data_clear.count`是清前同意快照业务计数，公共item_count为事件发生时当前items，不混用，不重算清前授权。普通坏items未新增清洗/伪零策略；原toggle mixed-null/getter禁止访问保证必须保留。

## 输入基线、自查与回传

起始1155显式清单E/arch-telemetry-input-baseline.json aggregate460f1d766f3fb8fd8f2dd159ce49e5badd4b5325d56f6c133db125d24eabbb05；统一脚本 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root <项目> --verify <manifest>。先核exact并保存本次track前字节。修正后给单文件准确diff、当前生产35manifest、同1155输入新manifest，注明相对初始仅track新增预期变化。旧清单不覆盖。

作者自查使用现有生产模块及受控本地API，至少原settings缺字段反例/普通事件1与0正控、togglegetter不访问/无件数及现有相关定向测试；自查证据不替QA，正式新测归QA。原失败与修后结果都保留，若旧测试因期待错误不由mini改测试，报告给QA。无需GUI截图/编译布局，本次无视觉变化。

输出E/mini-telemetry-receipt.md：变更/原因/源规则、实际命令/结果、精确diff和可执行manifest、实际影响/限制、IS_PASS、源码有效失败沿用、无后台/GUI释放。达到单项可送验立即成文交QA，不自行追加无来源新防护/全量验证。
