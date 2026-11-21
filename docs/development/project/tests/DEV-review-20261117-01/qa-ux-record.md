# DEV-review-20261117-01 · 原生 UX 修复回归

`fix_attempt_id=PROJECT-UX-01`；2026-11-18，QA 测得全。BUG-review-017/018 的指定模拟器回归 **PASS（2/2）**；无新增产品缺陷。历史两条静态红例保留于 `qa-project-bugs.md` 和 `qa-project-minicheck-run1.stdout:176,193`。当前静态守卫 `qa-project-gates-02/04-mini.log:260,276` 均绿，本次另用新素材实测真实页面。

环境：本机官方 `wechatide -c Codex` skill-call，0.3.11/equal、loginExpired=false；工程 `miniprogram`、SDK 3.18.0、模拟器窗口 375×721，DPR 3，官方截图 608×1316；无业务账号或后端依赖。开始核实 36 个生产文件与 `mini-ux-source-baseline.json` 一致（聚合 `0abc14af62bdfb494562d37f642a04a7b6c86cde2c0e911e72940b25c85936b8`）。独立使用 QA 创建的 277×157 三色格 PNG。官方导航仅准备目标页面；查询按钮后真实 tap 选图、试压、导出、切换选项。只替换 `wx.chooseMedia` 和 `wx.saveImageToPhotosAlbum` 外部回调，Canvas、解码、导出及体积测量是实际运行；相册没有真实写入。

| AC / TC | 修复行为、方法与实际结果 | 原始证据（同目录） | 判定 |
|---|---|---|---|
| BUG017、UX-A-04 / TC-UX-017 | “选择一张图片”→“试压一次”；结果 4.5 KB / 目标 200 KB，1 次输出。实际 `<image>` 的 `src` 逐字等于本次非空 `resultPath`，`aria-label="压缩结果预览"`，`aria-role="img"`。初始 resultPath 为空，未拿旧图作证。 | `qa-ux-compress.jsonl`、`qa-ux-compress.png` | PASS |
| BUG018、UX-A-21/DoD38 / TC-UX-018-G | 九格 3×3 导出第一张停在外部保存边界；真实三个按钮各 44×44、role=tab、均 disabled，选中仍是 3。同一 `.seg` 的直接子节点显示“正在导出，完成后可调整。”；实际点 2 后仍为 3。放行后显示成功 9 张、失败 0 张；提示消失、按钮启用，再点 2 后实际选中 2。 | `qa-ux-grid.jsonl`、`qa-ux-grid-busy.png`、`qa-ux-grid-done.png` | PASS |
| BUG018、UX-A-21/DoD38 / TC-UX-018-S | 长图 0px 导出停在保存边界；四个按钮逐个 44×44、role=tab、均 disabled，直接父级提示完整；点 10 仍为 0。释放一个普通失败回调后 exporting=false、提示消失、按钮恢复；同页再点 10 实际变为 10。恢复清单证实最后一次执行 fail，前九次成功。 | `qa-ux-stitch.jsonl`、`qa-ux-stitch-busy.png`、`qa-ux-stitch-failed.png`、`qa-ux-restore.jsonl` | PASS |

**视觉复核。** QA 本次实际打开以上五张新截图，并打开 `qa-b1-prototype-200.png`、`qa-b-02-prototype-grid-top.png`、`qa-b-02-prototype-stitch-bottom.png` 对照。压缩图、目标和结果层级清晰；两种导出中提示均在选项下一行完整可见，未覆盖间距/宽度字段，结束后不再留行。选中项继续保留描边/高亮。原型无导出中状态，新增提示依 `docs/requirements/project/prototypes/ux-spec.md` §3.3.2、UX-A-04/21 与 kit 设计令牌判定。原型（367×768）与实现的数据、视口及页面壳不同；既有原型快捷目标和吸底按钮、实现流式布局、四个间距选项同排等差异保持。本次限于这两个缺陷，未判整个页面像素一致。

**证据与释放。** `qa-ux-run.py` 在项目根按 `initial → fixture → compress → grid → stitch → restore` 分段执行；`qa-ux-image-args.json` 为自有素材，6 个同名 `qa-ux-*.jsonl` 保存 62 次实际 CLI 命令、起止、退出码与响应，全部 exit 0。18:54:39–18:57:30 +08:00。`qa-ux-evidence.sha256` 为本段冻结索引。身份字段未存；无 setData/callMethod 造状态，无用户素材、业务存储、密钥或真机操作。两原始 wx 引用恢复为同一对象，自有 `usr` 源已删、probe 已删，无待结算回调/页面操作；`pages/overview/index` 单页且 `loadError=false`。已释放独占 GUI，开发者工具保持打开。

真机读屏、真实相册授权/写入及全尺寸视觉为 **NOT-RUN**，不能由模拟器属性或合成回调推出。QA 本段无新增有效失败；两项交原维度审查后裁定，未代签审 C 或独立验收。
