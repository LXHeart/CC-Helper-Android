# PROJECT-UX-01 视觉与可访问属性自查

cycle DEV-review-20261117-01；BUG017/018；实际查看者跑得顺，2026-11-17。源码基线mini-ux-source-baseline.json（36文件，0abc14af…）；执行436为643a90b0…。环境SDK3.18.0、375×721/DPR3、官方原生截图608×1316。五张新图均通过view_image实际打开，不只核文件存在。

设计输入：已读kit/prototypes/design-direction.md及design-tokens.md（暖纸D-022/D-176，hint字色#6a635a）；已定位project ux-spec §3.3.2/UX-A04/A21、prototype/index.html renderImg/renderCollage，版本沿2026-11-06-4修订1。本轮不调整既有设计。新增说明继承hint24rpx、原margin-top16rpx；seg-note仅占一整行并加8rpx横向padding。

| 状态 / 新截图 | 实际观察 / 判定 |
|---|---|
| compress.png | 结果图、原尺寸、实测值和目标、成功说明可见，无新增可见文字或布局变化。可访问名是不可见属性，截图不能证明读屏；另由compress-name.outerWxml实际确认名称和role。 |
| grid-busy.png | 三个44px分段按钮同排，选中项仍有边框/加粗语义；下一行“正在导出，完成后可调整。”完全可见且位于按钮组内，无横向溢出或遮挡。画布当前显示第1格是既有导出执行状态，本次不做像素判定。 |
| grid-done.png | 完成9/0后提示不再占行；3×3选中恢复，导出按钮可用，结果汇总可见。 |
| stitch-busy.png | 四个间距按钮仍同排；新增说明下一行完整可见，宽度输入与说明/导出按钮无覆盖。 |
| stitch-failed.png | 普通失败结束后提示移除、选项恢复；随后真实点击10px生效另见state日志，截图不替代动作证据。 |

适用原型对照使用已冻结、此次实际打开的三张画面：qa-b-02-prototype-grid-top.png（同G301×181/3×3）、qa-b-02-prototype-stitch-bottom.png（C/A两图/gap40/1000）、qa-b1-prototype-200.png（256×192/目标200）。原型截图367×768、原生截图608×1316，两端导航壳/视口不同。grid同数据正常态可对照预览→切分→提示的层级；stitch/压缩数据不同，仅比较既有表单/结果卡层级、暖纸配色。原型本身没有exporting禁用说明状态，因此新增提示按UX-A21直接判据核可见性，不能伪称同状态像素配对。

既有差异保留：原型导出吸底、实现流式；原型间距40px可能换行、实现44px四项同排；压缩原型有快捷目标chips、实现结果卡组织不同。本轮没有引入或修复这些差异。有限视觉自查通过不等于整体视觉还原通过；真实读屏、所有尺寸和权限弹窗未验证。原QA须在交付基线自行复核。
