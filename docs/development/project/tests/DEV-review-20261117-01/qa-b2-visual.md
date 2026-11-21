# B2 QA 视觉与原生成品检查

cycle DEV-review-20261117-01；QA 测得全；2026-11-17；源/测试基线见qa-b2-record.md。设计输入沿 kit 暖纸/既有令牌、prototype/index.html `2026-11-06-4 修订1` 的 mp-kit-collage（D188）；作者视觉记录仅用于定位，未作为本席同状态对照结论。

| 检查 / 输入 | 本席实际查看 | 结果及边界 |
|---|---|---|
| 最终WXML原生grid 3×3、301×181、普通第3格失败 | qa-b2-native-grid.png（608×1316；逻辑375×721、DPR3） | PASS所见状态：暖纸卡片、完整九格预览/序号、3×3选中、2×2/4×4可辨、重新选择/导出按钮、8/1汇总和第3格原因。最下第9结果靠近屏幕底部；本席未滚动核完整底部/安全区，不宣称完整布局合格 |
| 最终44px规格按钮 | 上述原生截图中3规格按钮不再撑破卡片；当前WXML有44px约束 | 可见布局子项PASS；未实测所有热区/触控范围，不能扩到stitch操作按钮 |
| 同一原图→9格产物 | qa-b2-input-G.png、qa-b2-grid-contact.png、qa-b2-grid-reassembled.png | FAIL：输出的标记/角标显著裁切，重组后不能还原原图，见BUG-review-016 |
| 最小像素对照 | qa-b2-grid-expected-1.png、qa-b2-artifact-grid-repeat-1.png | FAIL：预期22px红角+完整数字1；实际55px纯红角、数字1消失。原始PNG尺寸同为101×61 |
| 作者真实stitch A/B/C和C/A | mini-b2-artifact-original.png、mini-b2-artifact-ordered.png，本席已实际打开并核文件摘要 | 作者证据内容复核PASS：ABC→CA、四角和比例可见、白间隔；不是本席重做业务操作。作者先前导出时间早于最终44px WXML，不能证明最终控件或本轮grid |
| 最终stitch同状态原型/实现配对、进度/权限态 | 本轮未执行 | NOT-RUN；主理人收到BUG016后要求完成最小反例、安全恢复即交回。作者旧原型CA截图与旧原生ABC截图不是同状态，不能拼接为完整视觉PASS |

所看图像均为真实文件输入；原生成品由运行时readFile原bytes落盘，非屏幕裁剪。联系图/重组图为9个产物的诊断拼图，明确不是运行时单个成品。屏幕截图不同于成品图片。无本轮完整视觉验收、真机授权或系统相册落地结论。修复后需先通过同源像素反例，再补最终stitch控件/参数选中、grid错误/权限态与对应原型状态。
