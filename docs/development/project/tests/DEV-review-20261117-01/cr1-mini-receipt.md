# CR1-FIX-01 小程序作者回执

DEV-review-20261117-01 / T-review-001，修前 525 项 `9fc2300292b0a463db56c0b012f495c8193564a075de732120ea471d736e07ab`，副本见同目录 `cr1-before-location.txt`。工程根 `/Users/LXH/claude/CC Helper`。仅作者自查。

1. AD001–004、010、013 已落生产源码。IF03 补偿后重读主库与 prefs 并验原文，失败时发布不可写读错误并保留恢复入口。IF07 只在全清成功时清在栈设置草稿、重置体重日期和单位。两个模块首页和相关列表/统计读取自己的集合错误。统计开启在主键成功后生效，全清事件同时检查清前授权。Node v22.22.3，`node --test miniprogram/tests/review-a{2,3}*.test.js miniprogram/tests/t-{weight,ledger}-001-pages.test.js`，207/207，见 `cr1-mini-part1.log`。用原仓 `_review-a2-fixture.cjs` 运行真实存储/设置/记账入口，连续两次主库 IO 故障、禁写、恢复后无关写和冷读通过，统计开启在途/回滚各零事件、成功后普通事件一次，见 `cr1-mini-part1-smoke.log`。CLI 已核 0.3.11 / SDK 3.18.0，总览单页，无忙态。
2. AD005、006、011、012 已落源码。真实提交之前仅显示“保存中”，成功后给足 5 秒，过期拒收，撤销提交成功按本地日归段、渲染后定位。复制按钮绑定方案 A 同意事件及授权 API，缺失/抛错/拒绝一律零复制。待办分享先查能力，应用私有工作目录仅清自己的文件，平台回调前保留，共享完成、取消、失败和再启动均有出口。合成慢写 12 秒、提交后 4999ms 撤销、跨 tab 对象定位、授权 3 负 1 正、分享能力缺失及各回调/冷启动残件通过，见 `cr1-mini-part2-smoke.log`。`node --test miniprogram/tests/review-a1*.test.js miniprogram/tests/t-todo-001-pages.test.js` 复跑 87/89（`cr1-mini-part2-rerun.log`）。原 TC-review-004 在提交前直接点撤销并期待第二次写，与 AD005 的新前置冲突。F-07 分享失败夹具只提供 writeFile，缺少用户目录及 unlink，故实际触发“文件准备失败”。两项均交 QA 核验原意与测试迁移。未改原测试。
3. AD007–009 已落源码。选图请求号只筛选选择器回调，解码结果以实际接受的素材对象及页面存活为准。拼接按当前首图取默认宽度，手填宽度覆盖默认。仅在压缩、尺寸/水印、九格与长图的导出链移动 Canvas 新产物，移动目标来自自有私有目录。测量、相册在途保留该输入，迟到结果退出，失效时按确切所有权释放。旧平台没有 `FileSystemManager.saveFile` 时，消费系统 tmp 并释放引用，其物理回收时点不作保证。移动失败走导出失败。旧版用户目录根部无法确认所有权的 `todo-export-*` 不做通配删除。

**运行证据。** `cr1-mini-native.py` 与 `cr1-mini-native.jsonl` 记录官方 CLI 操作和实际返回。CLI 0.3.11，SDK 3.18.0，截图 608×1316。运行时读到新代码的“保存中”、模块元数据错误、动态统一宽度及 `/cc-helper-work/` 产物路径。

- AD004。对单个坏账目集合，模拟总览读得到 `invalidCollection`。作者通过原生路由打开记账页，得到 `loadError=true, empty=false`。恢复 IO 夹具后真实点击“重试”，新读显示 1 条。总览“查看”选择器的试点没有确认转场，本记录只采信记账页及真实重试。实读 `cr1-mini-ledger-invalid.png` 可见红色错误卡、“账目读取失败”和独立“重试”按钮，对应 ledger 设计方向的读取失败状态。
- AD005/006。用外部待办写回调挂起一次，实际点击勾选控件。实读 `cr1-mini-todo-writing.png`，底栏上方仅“保存中”，可操作撤销未出现。提交后真实点击“已完成”再点“撤销”，`cr1-mini-todo-restored.png` 显示今日“没定日期”分组中唯一的原条目，底部新增可达。对照 todo 设计令牌的底栏及反馈区。首次探索的错误选择器超时不计为成功，实际命中 `.task-tick[data-id="cr1-check"]`。
- AD007/008。`cr1-mini-part3-smoke.log` 用真实两页及受控 Canvas 解码回调验证首图解码中重选取消，压缩/切图分别恢复，后续保存边界调用 1/9 次。受控外部选图 A=100×100、B=500×100，实际拼接页面按钮选图、删除 A 和导出，真实产物经 `wx.getImageInfo` 为 **500×100**。实读 `cr1-mini-stitch-single.png`，统一宽度 500、总高 100 和唯一缩略图相符。无本次 500×100 合成图的原型同态截屏。
- AD009。真实 SDK Canvas、`saveFile`、读文件及 `unlink`，选图及相册边界受控。两次点击导出，第 1 批模拟第 3 格普通失败，汇总 8/1，第 2 批为 9/0。逐路径复查共 18 个原 tmp、18 个业务工作文件，全部明确不存在，两批间及结束时借用源仍可读。第三次在相册回调挂起时原生离页，工作文件仍可读，放行回调后明确不存在，仅发起 1 次相册调用。实读 `cr1-mini-grid-{9,18}.png` 及同一 G 素材的 `qa-b-02-prototype-grid-top.png`，九格边界、四角色块、编号顺序和 3×3 选项一致。原型的底部导出按钮与实现的页内按钮、结果区布局不同，结果状态及视口非全页同态。本批未改该排版。
- AD002、003、010 补验见 `cr1-mini-session-smoke.log`。两个设置实例的密钥草稿与密码绑定清空，直接保存无旧密钥。取消及只清待办保留选择，全清后体重新录日期冷读为本地今日。清前统计关/开时清空上报各为 0/1。

**源码与结果。** 与 `cr1-before-location.txt` 指向副本逐字节比对，17 个生产文件在 `cr1-mini-source-files.json`，含新文件 `miniprogram/utils/work-files.js`。修后作者源码基线 `cr1-mini-source-baseline.json` 的聚合值为 `0bdb3d36afaf78e2e4c8217e99bb6f20ac8b785aa969ec29e1a4076c615697f8`。从项目根执行 `python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root . --verify docs/development/project/tests/DEV-review-20261117-01/cr1-mini-source-baseline.json` 已返回 `ok:true, changed_files:[]`。测试/共享配置/Git 均由相应负责人处理。

`node --test miniprogram/tests/review-b{1,2}*.test.js` 最终 50/52。两条 B1 旧用例只提供 unlink，且要求删除尚属平台的原始 tmp，与 AD009 的明确所有权约束冲突。完整 `npm test` 955/959，四个红项见 `cr1-mini-all-node.log`，包括前述 B1 两项、提交前撤销和缺文件接口的分享夹具。请 QA 按原功能意图补桩与复验，不以未经作者授权修改测试来转绿。

T-review-001 / CR1-FIX-01 的 AD001–013 均为已修待核。IS_PASS=否，完整 Node 回归仍红 4 项，原维度和 QA 待复核。契约沿 IF-project-03/05/06/07/08；无新增接口或待架构澄清项。KIT-P02/03/08 与剪贴板实际系统许可、物理落地、真机文件配额和后台声明仍缺真机或有权后台原件。`saveFile` 不可用平台的物理清理无法作证。真实冷启重新进入小程序后的自有文件清残留只在 Node 验证。此次仅用本地合成数据，IDE 六个所保护键均已比对原值，原 API 和总览单页恢复，最后 `probe=false, busy=false`。模拟器交回主理人，原业务测试、依赖、Git 未修改，未提交。
