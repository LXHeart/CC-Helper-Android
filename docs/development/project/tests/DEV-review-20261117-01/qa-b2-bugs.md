# B2 独立 QA 缺陷台账

cycle `DEV-review-20261117-01`；执行人 QA 测得全；2026-11-17；`fix_attempt_id=B-01`。

## BUG-review-016 — 九格导出文件内容被放大裁切

- **状态：FAIL，生产实现失败，阻断本批 B2。** 关联 CR-014/015、TC-review-014/015、F04-B2/AC05、IF-project-08、KIT-P03/P06。本编号用于定位本次发现，仍属于 B-01 共享 `exportCanvas` / 裁切链的有效回归失败，不重置轮次。
- **责任人：mini 开发席**；架构师协助确认 Canvas 显示坐标、物理坐标与导出入参契约；QA 不修生产。正式修复/回归尚未执行。
- **源版本：** mini-b2-source-baseline.json，35 文件聚合 `0f292d12505d27e9d33fdd26e01ea2354186b0fe631e8eab6c529e9ac4eee05b`；输入435聚合 `ae076b75efaf0aff0be60e7b43629d12f24139c725d0b42ba373778c186423fe`。QA 436 输入聚合 `70098c53c72d06fce85fe5290f7df4c4b00beea662eb26afaa330f9ba49033d2`。
- **环境：** 微信开发者工具 SDK3.18.0、375×721/DPR3、CLI skill0.3.11、client Codex、现有 miniprogram 项目/AppID。原生选图和相册为明确替身；解码、Canvas、canvasToTempFilePath、stat/readFile 为真实平台 API。
- **最小输入：** `qa-b2-input-G.png`，301×181，四角 22×22 红/绿/蓝/黄，格中心带 1–9 与 G。进入 `/pages/kit/collage?mode=grid`，默认3×3；真实 `.btn-primary` 点选图，再读回 ready/源图与按钮 outerWxml 后真实点导出。
- **预期：** 横向切宽101/100/100、纵向61/60/60；第1格源矩形 `(0,0,101,61)`，红角仍22px，数字1完整。9格按坐标重新拼合应与输入逐像素一致；格3/7/9保存对应绿/蓝/黄角。这里不涉及重采样、压缩损失或浮点几何。
- **实际：** 9个PNG的物理尺寸确为101/100×61/60，真实解码后源文件bytes与本地输入完全相同。第1格PNG顶行连续纯红55px（抗锯齿边缘约58px），数字1消失；多个格子只剩背景，格5仅见G的局部。拼回301×181不等于输入。
- **有限诊断：** 第二次真实导出按钮重复同一输入。第1格在调用平台导出前 `getImageData` 顶行红色连续22px正确，Canvas物理101×61、显示260×156；导出传 x/y=0、width/height=101/61、destWidth/Height=101/61。读回文件仍55px纯红，第二次第一格与第一次逐字节相同。由此排除了源文件错配、选图未完成、Node替身、未落图及随机时序等前置因素；失真发生在正确Canvas像素到导出文件之间。**具体平台参数修正交开发/架构，不凭本次观察推断未经核实的官方语义。**
- **保留通过子断言：** 每轮9次真实导出和9次相册替身调用，第3次普通失败后仍完成；最终仅一个汇总8成功/1失败，逐格原因准确，预览恢复。18次是两次明确点导出产生，非自动重复保存。不能据此把图像内容改成PASS。
- **证据：** `qa-b2-grid-result.stdout`、`qa-b2-grid-files.stdout`、9个 `qa-b2-artifact-grid-N.png`、`qa-b2-grid-artifact-checks.json`、`qa-b2-grid-reassembled.png`、`qa-b2-grid-contact.png`；诊断 `qa-b2-grid-diagnostic-enable/read.stdout`、`qa-b2-grid-diagnostic-checks.json`；对照 `qa-b2-grid-expected-1.png` / `qa-b2-artifact-grid-repeat-1.png`。QA已经实际打开输入、原生截图、9格联系图、重组图和预期/实际第一格。
- **回归要求：** 先重放同一G反例并核9格原始像素/四角，再补物理画布小于/大于显示尺寸的代表输入、3×3余数和4000×3000；共享helper修复后回归B1真实文件尺寸/内容与保存同path，以及拼接1000→640全图/四角。Node测试保持历史，本轮shared-export入参断言不能证明像素正确；审C需独立复核其预期是否应依澄清后契约调整，并保留原红证据。

## 非产品错误与未验证项

| ID | 分类 / 事实 | 处理 |
|---|---|---|
| QA-B2-E01 | 首次包含7张合成图的 evaluate 参数请求返回MCP HTTP500；当时没有probe或输入副作用 | `fixture-check`核实后，仅传4张小图成功。只记录大参数请求与失败相关，不臆测精确payload限额 |
| QA-B2-M01 | 第一次本地拼回断言抛 AssertionError | 正确的原生像素反例，不改期望或抹掉失败。诊断明确Canvas像素正确/输出错误后记BUG016 |
| QA-B2-T01 | Node28/影响138全绿，外部canvas双只记录指令与入参，无法还原平台坐标语义 | 属覆盖边界；其中“width=物理width”现有断言仅证明当前传参，不能当正确产物标准。后续审C核定，当前不弱化断言凑绿 |
| QA-B2-E02 | 作者此前最终WXML后的元素超时 | 本席新的当前页/新导航前置下元素query/tap恢复，未重启/reLaunch循环；不再沿旧障碍判本段BLOCKED |

首次500和本地AssertionError均未计产品回归失败；BUG016的一组稳定输出错误计本批一次有效失败，具体汇总由主理人结算。后续真实权限、长图最终模板、4000×3000/8000高以及共享B1原生影响在发现此缺陷后按主理人指示停止扩测，状态为NOT-RUN，不能由Node或作者历史证据代替。
