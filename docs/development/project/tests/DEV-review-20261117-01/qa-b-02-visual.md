# B-02 QA 视觉记录

QA 测得全；2026-11-17；源基线0298b237…、当前436输入bb5eaf8d…；最终collage WXML沿mini-b2未再变动。已读kit/prototypes/design-direction.md与design-tokens.md当前暖纸/梅子紫规则；原型prototype/index.html 2026-11-06-4修订1、D188、mp-kit-collage。

原生SDK3.18.0逻辑375×721，截图608×1316；原型Chrome headless viewport1100×1000，pg-kit截图367×768。原型用实际文件input、上移/删除/gap/宽度控件准备相同G或C/A数据。视口/导航壳不同，仅评内容、控件可见与方向，不作像素同一声明。

| 同状态 / 所看文件 | 实际观察 | 结论 |
|---|---|---|
| G301×181，3×3；native-grid / prototype-grid-top | 九格预览序号1–9和四角、3×3选中、暖纸卡面均可见。原生另有重新选择、结果卡，原型为底部固定导出 | PASS本轮状态可见性；原生按钮为页面流式而原型为吸底，既有结构差异，不称完整一致 |
| 普通第3格失败；native-grid | 8/1汇总及格3原因清楚。首截图末格靠近屏幕底部；后续实际scroll后所有9行完整 | PASS错误状态/可滚动访问，见permission-bottom同结构完整行 |
| 第3格权限拒绝；native-permission、native-permission-bottom | 2成功/1失败/6未尝试及权限原因明确，预览保留；底部滚动后第9行和卡片边缘完整，不被安全区遮挡 | PASS页面反馈；系统modal被外部替身持有，未显示系统授权框 |
| C/A、gap40、width1000；native-stitch-top-stable、native-stitch-bottom / prototype-stitch-top/bottom | C上A下、四角/白gap完整、缩略同序、总高1440、宽1000、40px选中，删除/移动按钮在卡内无横向溢出；真实size测44×44 | PASS本轮最终控件/预览内容。原型40px一行换至下行、较小操作按钮、吸底导出，与原生四项同排/44px/流式存在既有布局差异；不宣称完整视觉等同 |
| native-stitch-top首次截图 | pageScrollTo后立即截图仍处滚动过渡，C顶端暂未进入截图 | 原件保留，不作顶端裁切缺陷。新一次滚动后先读状态再截图top-stable显示完整C顶角，最终对照用stable |
| 单图8000 / 8001；native-height8000/8001 | 单图提示、总高、8000可导出、8001明确“图太长，请分批拼接”及禁用导出；底部参数可滚动到达 | PASS必要高度边界UI；非真机超长图性能结论 |
| 压缩G；native-compress、compress.jpg | 源及JPEG四角/数字/G完整，4.8KB/目标200/迭代1与文件4837B一致，保存按钮可见 | PASS共享helper影响的实际状态；完整B1视觉沿原B1范围不重做 |

实际成品阅读：qa-b-02-grid-reassembled.png（9格原文件诊断拼回）、compress.jpg、stitch.png已原尺寸查看；8000原文件经像素/尺寸/四角检查，另生成height8000-overview.png缩略纵览，明确不是替代原字节文件。作者mini-b-02-large-reassembled.png也已打开，并独立逐通道复算9原文件。成品无裁切/放大残留。

原型截图由qa-b-02-prototype.cjs实际运行生成，浏览器finally关闭、prototype.log exit0；未改原型或设计令牌。页面loading瞬态、全部语言/读屏/键盘/真机安全区、系统权限弹窗及全项目布局仍NOT-RUN。本轮只关闭上述可见子项，不以开发自查替代本席阅读，不扩大为完整视觉验收。
