# TEST15-IMAGES-FIX-01 测试变更与方法修正

2026-11-20，QA /root/qa_test15_intake；范围 kit-001/kit-002。本记录供独立测试有效性审查使用，不代表审T/C已认可。源码基线 `64f01cde915982f32c7aa1b475c6905ea10800d6dc92953012c7960f225f2cec`；正式测试2文件最终基线 `78980fe7bbf934545da81605836f63c7f79961fcf981bca7bba35e9b1dd55d20`。

## 正式测试：无旧预期迁移

未改旧用例的业务预期或断言。`miniprogram/tests/review-b2-collage.test.js` 仅追加1个 TI01 用例，原文件完整保存在 `qa-images-before-review-b2-collage.test.js`；新增 `miniprogram/tests/review-test15-images.test.js` 含3例。精确差异见 `qa-images-test-diff.patch`。

| 新增检查 | 独立预期来源 | 修前原反例 | 修后结果 |
|---|---|---|---|
| TI01 连续两批503×307真实模块集成，每批格号1–9、18路径唯一、尺寸与保源/移动/释放 | kit F04-AC01、F04-B1/B2；503除3列168/168/167，307除3行103/102/102；IF08/AD009 | 原源码未在每次reserve传格号，实际传给相册的产品path不含本批格号 | PASS |
| TI04 平铺实际多次绘制、固定30°、相邻行半步错位；回tr单标记且参数保留 | kit F03-AC04/B7；原型不完整处由源AC及root确认决定 | 原源码请求tile仍只绘制1次，最终红例为 `tile must actually draw multiple marks, not merely be in the menu` | PASS |
| TI02 新旧命名清理、在途保留、foreign/越界/扩展名拒绝、幂等释放 | IF08/AD009只清应用自有工作文件，F04格号边界 | 原清理模式漏新grid后缀文件 | PASS |
| TI02 通用出口名不变、格号非法不加后缀、合法1/9/16唯一 | F04序号契约及已有普通保存出口兼容性 | 原reserve未追加合法格号 | PASS |

对修前验证：`qa-images-before-run.json` 记录隔离目录；复制当前小程序（排除依赖与Git目录），用 `mini-images-before/` 中6个生产原件覆盖对应文件，使用同一最终测试。未改工作区生产文件。最终 `qa-images-before-target-final.tap` 为0 PASS/4 FAIL，当前 `qa-images-target-final.tap` 为4 PASS/0 FAIL，均无skip/cancel/todo。原始初跑红绿也保留在 `qa-images-before-target.tap` 与 `qa-images-target.tap`。

```sh
node --test --test-name-pattern='TI0' miniprogram/tests/review-test15-images.test.js miniprogram/tests/review-b2-collage.test.js
node --test miniprogram/tests/kit.test.js miniprogram/tests/review-b1-compression.test.js miniprogram/tests/review-b2-collage.test.js miniprogram/tests/review-test15-images.test.js
```

影响回归 `qa-images-impact.tap`：180 PASS/0 FAIL，含176既有例及4新增例，无skip/cancel/todo。之后仅将TI04的菜单包含断言移到实际多标记断言之后，使修前反例先证明绘制缺失；断言值、生产源码、其他176例未改。该最终顺序只重跑目标4例红绿，未再重跑180。最终5个测试输入基线为 `b45271253c3c675e02e81a9dad7e76d5b8594bd72501b2b1a075ffc68c514d2d`；180绿结果与最终4例绿结果按上述版本边界联合引用，不能声称180在最终断言顺序上全部重跑。

## 原生验证方法失败保留

| 编号/归属 | 原执行、红例及保留件 | 独立原因与修正 | 有效结果/范围 |
|---|---|---|---|
| QM-IMG-01 / 探针方法无效 | `qa-images-cold-cleanup.log` 退出1：automator等待响应超时；原脚本/日志段/恢复保留为 `qa-images-cold-run1-*` | refresh后对不存在文件使用accessSync探测；改用同一目录的新读readdirSync判断新旧与foreign文件是否存在，不改预期。首次finally已恢复原库/释放连接 | `qa-images-cold-cleanup-run2.log` 退出0，`qa-images-cold-cleanup-result.json`：新名删除、旧名删除、无关名保留；受控analytics=false冷重建及原库exact恢复 |
| QM-IMG-02 / 单像素白底判据无效 | `qa-images-native-watermark.log` 退出1：要求(20,20)三色均>240，实际240；`qa-images-alpha-diagnostic.json` 和原JPEG保留 | QA文字使该点落在浅色水印描边，单个背景点不能同时排除文字。透明源区域与实际JPEG实读确认后，用同一JPEG的透明源内部区域（剔除不透明边界邻域）验证白底；没有重跑原生链、覆盖日志或改源码 | `qa-images-artifact-check.cjs/.log` 退出0；38568像素全部不透明，最小223、中位255、98.203%>240，无黑底；`qa-images-watermark-result.json` PASS来自此前已完成原生分支+同产物离线检查 |

QM-IMG-02修正没有把原生脚本退出码改绿，也没有仅降低单点阈值。背景总体分布、最低亮度、源透明区域、实物查看与原生绘制/保存证据共同限定结论。前序tile/失败重试/tr/透明源选择及实际JPEG输出已完成；只有最终白底单点判据失败。原生脚本和离线检查都留给独立审查，不能以工具自报PASS替代审查认可。

本attempt未发现修后实现失败。上述两项归方法问题，修前4红为原反例，不计新的有效实现失败次数；由主理人结算本development_attempt。无契约迁移、无正式旧测试弱化、无门槛工具修改。
