# 工程门禁首轮新增生产缺陷

cycle `DEV-review-20261117-01`；执行人 QA 测得全；2026-11-17 Asia/Shanghai。fix_attempt_id=`PROJECT-GATES-01`（首次发现，不是 BUG016 的 B-02 同因回归失败）。源码只读，未修复生产，回归均 NOT-RUN。两项交 mini 同批处理；后续修复基线另行冻结。

共同源版本：`mini-b-02-source-baseline.json`，35 文件聚合 `0298b237c81c3736d2af906bba84706c9cf52a520a99e8c018ddb2a5edbb114c`。完整输入 `qa-project-input-baseline.json`，976 文件聚合 `0cd0bebe9254bba1aa2e5f95cf3625565acb5bef56ae3b1ccf294f30dad0f71c`。测试为该版本 `tools/minicheck.js`；Node v22.22.3。原始输出及行号见下表，快照见 `qa-project-source-excerpts.txt`。

| BUG-ID | 触发、预期与实际 | 依据 / 证据 | 归属 / 下一步 |
|---|---|---|---|
| BUG-review-017 | 图片工具选择图片并成功压缩后，`resultPath` 非空，结果 `<image>` 在 `pages/kit/img.wxml:19` 出现。应自带可访问名称，或由有名称的可点祖先承担；实际自身无 aria-label / aria-role，父级 card 也无名称。 | UX-A-04；`ux-spec.md:826`、`:1465`。`qa-project-minicheck-run1.stdout:176`。B-02 已实测成功结果状态，本次仅静态复核此状态模板，不声称执行真实读屏。 | FAIL，生产模板缺口；mini 补有意义的结果图名称并核状态绑定，QA 复核原静态反例及同状态实际渲染/名称。 |
| BUG-review-018 | 九格选图就绪后导出、或长图就绪后导出，在 `exporting=true` 时两组分段按钮被禁用。`collage.wxml:37` 的格数和 `:76` 的间距按钮，直接父级 `.seg` 内仅数值选项，没有局部禁用说明；WXSS `.seg-item.on` 的加粗表示选中态，不能说明禁用。 | UX-A-21 / DoD38；`ux-spec.md:1482` 明确“同一父容器内”。`qa-project-minicheck-run1.stdout:193` 及之后两条。`collage.js:200` 的真实入口设置 exporting；全页另有 export loading / grid progressText，但位置不在 `.seg`，不能满足现行局部判据。 | FAIL，生产模板缺口；mini 给两组增加可见、随导出状态出现的同容器提示或符合规范的禁用状态线索。保持 44px 热区、tab 选中语义和既有导出锁。QA 后续核导出中/结束/失败恢复状态。 |

**UX-A21 的第三条不是生产缺陷：** overview/index.wxml:11 的同一个 err-card 内已有 `R.clearRecoveryTitle`、`maintenanceText`，按钮还有 `loading=maintenanceBusy`。JS:228–231 绑定 `R=i18n.ns("settings")`，busy 时文字为“正在处理数据，请稍候。原有草稿暂时保留。”（i18n/index.js:1230）。守卫 `uxPageNamespace` 只取第一个 namespace、`uxResolveI18nExpr` 只识别 L，故漏 R 与明确绑定的 maintenanceText。该项交 QA 迁移解析器；不为过守卫修改正确 UI。扫描器迁移须保留无提示负控，不能把任意运行时变量都当说明文字。

本次未操作 GUI / 真实读屏；不是完整视觉或平台验收。没有将本批缺陷计为 BUG016 第二次有效回归失败；最终轮次由主理人结算。
