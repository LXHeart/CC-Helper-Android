# PROJECT-UX-01 证据入口

本目录所有本段证据使用mini-ux-前缀；精确内容清单见mini-ux-evidence-files.json及mini-ux-evidence-baseline.json，包工具verify记录见mini-ux-evidence-verify.json。报告只引用冻结清单，不互相哈希。

| 内容 | 入口 |
|---|---|
| 范围/结论/限制 | mini-ux-receipt.md、mini-ux-visual.md |
| 旧源快照与增量 | mini-ux-before/四文件；mini-ux-incremental.patch |
| 输入与输出 | mini-ux-input-baseline.json、input-source/execution-verify；source/output-files、baseline、verify；final-static.json |
| BUG017实际属性 | compress-control/run/result/name及compress.png |
| BUG018格数状态 | grid-before、busy-state/group/size、disabled-tap/locked-state、done-state/group，grid-busy/done.png |
| BUG018间距状态 | stitch-busy-state/group/size、disabled-tap/locked-state、release-failure、failed-state/group、recovered-tap/state，stitch-busy/failed.png |
| 运行边界 | fixture.js/fixture-args.json、state.js、restore.js；只有选择器/相册为替身，真实画布导出无包装 |
| 环境与恢复 | status、initial-state、restore、restored-state、handoff-status；resource-check.json |

表内缩写均加mini-ux-前缀；每次CLI有不可覆盖的.run.json/.stdout/.stderr，记录精确命令、cwd、起止、退出码。五张截图用官方simulator_screenshot获得，已由作者实际读取。已冻结QA原型仅被读取，不重写、不复制伪装为本轮新产物。
