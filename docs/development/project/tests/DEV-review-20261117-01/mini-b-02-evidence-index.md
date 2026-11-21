# B-02 证据入口

cycle `DEV-review-20261117-01`，BUG-review-016；作者跑得顺，fix_attempt_id B-02。均相对本目录；代码/运行/限制的完整解释见 `mini-b-02-receipt.md`。本表索引新增证据，不覆盖QA原件。真正机器可核文件清单见 `mini-b-02-evidence-files.json` / `mini-b-02-evidence-baseline.json`，算法为包内fused-file-baseline-v1。

| 范围 | 入口 |
|---|---|
| 输入与生产增量 | input-baseline.json、before/miniprogram/utils/kit-img.js、incremental.patch、final-static.json（均加mini-b-02-前缀） |
| 输出代码与完整测试输入 | source-files/source-baseline/source-verify；source-tests-files/output-baseline/output-verify |
| 官方依据 | official-canvas-decoded.html / official-canvas.txt；official-guide.html/.txt；official-component.html/.txt。official-canvas.html原件是gzip字节 |
| 同G九格 | grid-ready/result/files；grid-1…9.png；grid-reassembled.png；grid-pixel-checks.json |
| 4000×3000 | large-ready/result；large-single-1…9.stdout；large-1…9.png；large-reassembled.png；large-pixel-checks.json |
| B1压缩与保存 | compress-result（含base64/stat）及compress-save-state；compress.jpg；compress-checks.json |
| 长图C/A | stitch-planned/result-read/file；stitch.png；stitch-checks.json；check-stitch.py |
| 正式Node保留红日志 | node-run1.log / node-run1.json，166/155/11，迁移依据详receipt |
| 环境恢复 | pre-restore、restore、restored-state、handoff-status及对应.run.json/.stdout/.stderr |
| 运行协议与夹具 | cli.py；native-fixture.js；add-input.js；read-files.js；restore.js；各args.json。保存边界明确Mock，导出真实 |

每次CLI步骤都有唯一标签的run.json、stdout、stderr，run.json记录精确命令/cwd/起止时间/退出码；失败、截断输出不删除。三次large-files-{a,b,c}拒绝参数请求、三次large-files-{a,b,c}-run2截断输出和stitch-result错误查询仅用于追溯，不作为有效图像或结果证据。后续对应单文件/正确读取有独立标签；没有覆写旧文件伪装成功。

本轮没有新UI布局截图；作者视觉自查对象是实际导出文件，G原型数据来自原QA同一合成图。GUI交接已完成，不由清单hash替代图像阅读或QA独立裁定。
