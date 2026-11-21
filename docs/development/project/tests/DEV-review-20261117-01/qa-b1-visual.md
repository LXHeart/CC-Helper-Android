# DEV-review-20261117-01 视觉检查 QA-B1-01

阶段/实际查看者：QA「测得全」/root/qa_review_intake，2026-11-17 Asia/Shanghai。生产基线 mini-b1-source-baseline.json（8601da7c…）；原型 prototype/index.html 2026-11-06-4 修订1，renderImg / mp-kit-img；方向/令牌 docs/requirements/kit/prototypes/design-direction.md、design-tokens.md，沿 D-022/D-176。本段只检查压缩新增结果/错误/禁用反馈，不关闭整体视觉一致性。

模拟器 SDK3.18.0，逻辑375×721、DPR3，官方截图608×1316；原型本机Chrome headless、外部viewport1100×1000，pg-kit实际截取367×768。两端同合成源256×192、目标200/10KB，尺寸不同，只比较内容完整性、层级及状态反馈，不作像素容差或全视口对齐结论。

| view / TC | 状态 | 原型 | 实现 | 实际目视与差异 | 结果 |
|---|---|---|---|---|---|
| mp-kit-img / TC011-N01 | 目标200达标 | qa-b1-prototype-200.png | qa-b1-native-200.png、qa-b1-artifact-200.jpg | 源图标识、四角及长宽保留；实测数字与目标、达标标记/文本、tries可读。实现源预览后新增重选按钮，结果内嵌参数卡；原型结果单卡、快捷目标chips和sticky双按钮。新增本轮结果状态未见文字裁切/横向溢出 | PASS（状态可见性）；非整体视觉等同 |
| mp-kit-img / TC011-N02 | 目标10未达标 | qa-b1-prototype-10.png | qa-b1-native-10.png、qa-b1-artifact-10.jpg | 两端均有失败文字、实测值、目标值及缩尺寸/裁剪建议；实现显示11.8KB、5次，无虚假成功。实现保存按钮低于当前截图可视底部，原型sticky；本段未关闭完整滚动/吸底布局要求 | PASS（结果状态）；完整布局 NOT-RUN |
| mp-kit-img / TC011-N04 | 文件计量故障 | 原型无同故障注入/专用画面 | qa-b1-native-error-run2.png | 源预览保留，行内红色错误含重试动作；实际值及结果卡消失，保存按钮置灰，且WXML disabled=true。不是只靠颜色说明失败 | PASS（实现错误反馈）；配对 BLOCKED（原型无同状态） |

查看方式：全部上述PNG与两张JPEG由 tools.view_image 实际打开；不是仅检查文件存在。原型使用真实页面导航、文件input、目标输入与压缩按钮生成状态，不用setData伪造结果。原型JS打印的实测152.7KB来自其自身实现，和原生36,089/12,057字节不同；它只用于状态/布局参考，不作压缩字节或算法预期。原型成功态仍有“降画质也压不动了”既有措辞，当前修复按成功事实只显示JPG输出，不照抄错误文案。

环境错误保留：首次原型脚本默认headless shell未安装（终端错误，独立退出元数据未存）；改用已安装Chrome后可执行。第二脚本沿旧独立原型 `.phone` 容器截图超时，D-188合并后只有pg-kit；原log/exit1保留，修正选择器为实际pg-kit得到两张配对图，exit0。未安装新浏览器或依赖。

必需边界：本报告证明本次压缩状态的可见反馈及真实产物目视；没有真机截图、完整视觉还原或全部页面状态结论。完整布局差异沿既有实现存在，不凭本段归为新B1产品失败；交主理人按当前任务边界处理，不宣称设计已接受。该边界不由作者自查代替QA。
