# DEV-review-20261117-01 视觉检查 TEST15-IMAGES-FIX-01

阶段/实际查看者：② QA复核，/root/qa_test15_intake，2026-11-20。源码6文件基线 `64f01cde915982f32c7aa1b475c6905ea10800d6dc92953012c7960f225f2cec`；范围 `mp-kit-collage`、`mp-kit-img` 的kit-001/002及TI06。

依据：kit2026-11-06-3 F03-AC04/B7与F04-AC01/B1/B2/B3；kit `prototypes/design-direction.md`、`prototypes/design-tokens.md` 已读相关部分；当前集成 `prototype/index.html` 水印位置/绘制与九格段。原型自身没有tile按钮且平铺行无交替偏移，root已确认按源AC判断新增入口与错行；未修改权威原型。

环境：微信开发者工具模拟器，CLI0.3.11/Codex、automator0.13.0、SDK3.18.0；实现整页截图608×1317，逻辑375×721，原型离线截图375×812。角色为本地合成数据QA，选图/相册为受控边界；实际解码、canvas、PNG/JPEG、官方saveFile移动与字节读取均运行。

| view-id / AC / TC | 状态与操作 | 实际读取的原型画面 | 实际读取的实现/产物 | 差异和观察 | 结果及依据 |
|---|---|---|---|---|---|
| mp-kit-collage / F04-AC01 / TI01、TI06 | 同503×307合成源、3×3、预览1–9 | `mini-images-prototype-grid.png` | `qa-images-grid-preview.png` | 编号1–9和源图对应，3×3选中；原型预览约320宽、实现约260，原型底部固定按钮/实现卡内按钮属现存布局差异，本次未改变 | PASS（本次序号/预览范围） |
| mp-kit-collage / F04-B3、AC02 / TI03、TI06 | 第3格普通失败，后续继续 | 正常网格原型作结构参照，失败文案按AC | `qa-images-grid-fail3.png` | 成功8/失败1，第3格失败、其余成功状态可见；不因一次失败中断后续 | PASS |
| mp-kit-img / F03-AC04/B7 / TI04、TI06 | TR19、透明度35%、大小5%、tile | `qa-images-prototype-tile.png` | `qa-images-watermark-tile-control-ui.png`、`qa-images-watermark-tile-preview.png`、`qa-images-watermark-tile-1.jpg` | 新平铺控件44×44，两行五列，紫底/白字/加粗选中，无溢出；实际预览及800×600 JPEG均多行斜向重复文字并交替错位；原型行对齐与AC冲突，以AC要求的错位为准 | PASS（功能及新增控件局部视觉） |
| mp-kit-img / F03-AC04 / TI05、TI06 | 失败后改为“用途 TR19”，切回tr；35%/5%保留 | `qa-images-prototype-single.png` | `qa-images-watermark-single-ui.png`、`qa-images-watermark-single-1.jpg` | 单处水印位于右上；参数与选中位置对应，实际成品不残留整幅平铺 | PASS |
| mp-kit-img / JPEG背景 / TI05、TI06 | 重新选择300×200透明PNG、tile，真实保存JPEG | 无额外同态原型，按源透明图和白底规则 | `qa-images-watermark-alpha-1.jpg` | 不透明蓝矩形外为白底和浅灰水印，无黑边/黑底；同产物区域统计支持实读，不能把水印覆盖点当纯白底 | PASS |

可比条件：同合成源和对应文本、透明度35%、大小5%，产物原尺寸另行核查。原型截图由当前原型副本内联合成图后渲染；tile通过副本状态注入展示绘制，因权威原型没有入口，不声称在原型中真实点击过tile。局部同态对照用于内容/选中态/可读性，页面高度与旧布局不同，未作整页像素一致声明。

实际读图方式为工具 `view_image`，上表全部图像由QA逐项实际查看。另生成的 `qa-images-prototype-grid.png` 未实际打开，不作为视觉已读证据。36张九格产物通过解码字节逐像素比较正确源crop并核尺寸，未声称36张均逐张人工查看。真实产品path从相册边界采集，未将证据本地文件名用作产品名证明。

画布trace显示固定-30°、9行、stepX约172.88/交替偏移约86.44，并与实际PNG/JPEG可见效果联合引用；trace独立不足以证明成品。失败重试实际产物hash更新与单点输出见 `qa-images-watermark-result.json`。白底方法失败及同产物修正完整保留于 `qa-images-migration.md`，未以另一张图覆盖原失败产物。

本范围必需局部视觉已完成；未覆盖真机、其他屏幕尺寸、系统相册最终显示/文件名、屏幕阅读器、全局无障碍、全部工具族。旧布局/原型缺口记录交主理人，不扩大为本轮新增缺陷或修改需求。本记录是QA实际复核，未代替独立审查或③验收。
