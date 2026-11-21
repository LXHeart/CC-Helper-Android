# DEV-review-20261117-01 · 13 个变异锚验证

2026-11-18，QA 测得全；`fix_attempt_id=PROJECT-GATES-02`，段 3。**PASS：13/13 个定向变体均被对应断言捕获；15 条去重后的未变异基线命令均 exit 0，19 次预期失败均 exit 1、无超时或信号。** 另一次全清旧守卫假绿对照未计入 19 次。661 项预检单列 PASS，仅证明可定位。

原始反例 `qa-project-precheck-run2.stdout`：648/661 可用，13 失配。按段 3 迁移 `tools/mutation-check.js` 中 12 项；M338 的 `__L1_TESTS__` 在数字段同步后自行恢复，不改成固定数字。只校正 `tools/minicheck.js` 的 DoD 63 副本删除断言；未改生产、需求、其他变异或文档数字。两工具行数维持 6383 / 12307。

下表行号均指同目录 `qa-anchors-run3.log`。`TC-M…` 与变异清单同 ID；所有基线在日志第 3–311 行，变异运行使用每个目标的同一断言。Node 调用真业务模块，外部 wx 存储、路由均为合成替身；源码规则为静态检查，不代表真机运行。

| AC/依据 | TC-ID | 实际方法、变异产生的目标失败 | 原始日志行 | 结果 |
|---|---|---|---:|---|
| §14.4① | TC-M171 | 去掉主键写失败的安全 warn；原 quiet 检查报 fail 分支没有 warn，基线实际故障写入、不弹 toast 且不泄漏错误正文 | 323 | PASS |
| DoD 63 / IF-project-03 | TC-M174 | 清空槽漏掉损坏副本。旧静态检查仍绿；新第四闸与原 L1 都查出未实际删除。基线删除故障命中一次并完整回滚；变体根本没尝试删除该槽（0 次） | 357、368、384、416 | PASS |
| §14.4 A5 | TC-M176 | 在主库共用的 `readMain()` 调用点插入同步全库读；仍返回 Promise，可读非空库，不以错误 API 参数或挂死判断；原禁止同步全量读的静态守卫命中 storage.js | 459 | PASS |
| D-186 / PRD §4.4.2 | TC-M178 | 启动参数带工具路径时实际调用重启；原守卫报 `getLaunchOptionsSync`，合成参数从总览改到 `pages/kit/img` 后才发生跳转 | 485、497 | PASS |
| D-186 / PRD §4.4.2 | TC-M185 | 真实 `onLaunch` 读盘后按内容分流；空库不跳，有物品才跳列表。原守卫报冷启动跳转 | 534、546 | PASS |
| D-186 / PRD §4.4.2 | TC-M186 | 首件 ID 分别为 `a1`、`b2` 时实际跳不同详情地址，空库不跳；原守卫报冷启动跳转 | 586、598 | PASS |
| DoD 23 | TC-M218 | 成功清空后只移除默认分类。原 `storage.test.js` 在 items 归零后，明确报默认分类必须保留 | 630 | PASS |
| DoD 97 | TC-M297 | 在真实 `onLaunch` 入口注入云初始化；零云静态守卫准确报 app.js 出现 wx.cloud，未连接云环境 | 676 | PASS |
| DoD 103 | TC-M338 | 调用原目录树登记项的 `compareEntry`；现场 `node --test` 计数为 959，基线 959=959，副本声称改为 1 后为 1≠959 | 171、686 | PASS |
| DoD 109⑨ | TC-M390 | 首次选图在画布未就绪分支只初始化并返回；原静态检查明确报 img.js 的旧写法。未据此声明真机出现白屏 | 728 | PASS |
| F03-B9 / IF-project-07 / CR003 | TC-M644 | 去掉用户意图及非空保护。真实语音确认后，手动删空、空白、手填备注均被覆盖；未编辑备注首次合法回填后也被第二候选覆盖 | 740、774、808、842 | PASS |
| F-01-AC-09 / IF-project-05 | TC-M657 | `dbBroken` 恒假；静态判据与实际页面 I/O 错误态断言均失败。原基线还实际经历损坏、未来版本、I/O 错误、新读恢复和零写 | 255、893、903 | PASS |
| F-07/F-08 异常表 / IF-project-05 | TC-M658 | 移除待办写前读失败拒绝。坏数据和未知版本写入均返回 true（应为 false），合法非空与空库写仍绿；未把允许态错误当作杀死 | 940、946、969、992 | PASS |

**断言校正依据。** DoD 63 要求清空后损坏副本真正消失。旧断言从 `function clearAll(` 切到文件尾；变体虽移除槽，文件尾第 896 行仍导出 `CORRUPTED_KEY`，旧守卫 exit 0。新守卫先建立真实读取资格，在合成存储放入副本，调用正式 `clearAll()`，同时断言成功和键已不存在；在完全相同的变体上 exit 1。原有 L1 删除及失败回滚断言保留。其他 12 项无需翻转或放宽任何原预期。

**复现与版本。** 项目根执行（`D=docs/development/project/tests/DEV-review-20261117-01`）：

```sh
env -u MUTATION_PRECHECK_CACHE node tools/mutation-precheck.js
node "$D/qa-anchors-run.cjs" "$D/qa-gate-migration-sb-output-minicheck.js"
```

- `qa-anchors-precheck.log`：18:45:02–18:45:51 +08:00，661 可用/0 失配/0 不唯一/0 缺文件，exit 0。预检内置计数时的既有原型 VM 诊断保留，不算变异失败或 GUI 证据。
- `qa-anchors-run3.log` 与 `qa-anchors-run.cjs`：18:48:42–18:48:50 +08:00；每次一处替换、独立子进程、目标文件 SHA 和真实退出码。只在临时副本选择原检查；M338 直接调用 selfcheck 使用的原登记比对器，三条路由另用现有外部 wx 夹具记录实际调用。未执行正式整套 `MUTATION_ONLY` 或 661 全量变异。
- 方法调试历史：`qa-anchors-run1.log` exit 1，项目导出器写管道后 `process.exit` 导致清单截断，改为官方预检同款文件输出；`qa-anchors-run2.log` exit 1，README 两个登记项有同一计数口径，执行器改精确选中“L1 单测条数（目录树）”。两次不算有效变异或实现失败。
- macOS / Node v22.22.3 / HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`。`mini-ux-source-baseline.json` 36 个生产文件逐项核对，聚合 `0abc14af62bdfb494562d37f642a04a7b6c86cde2c0e911e72940b25c85936b8`。工作区 SHA-256：`tools/mutation-check.js`=`02d63ecec8228483e26337c7d7b46bdcbe3f94d02ea2425e11599fda3931e778`；`tools/minicheck.js`=`1d2549c3fa541288f597c3bf951be8bcca2adb41e7127e3970995debbc3589bd`。同目录旧静态守卫快照 `qa-gate-migration-sb-output-minicheck.js` SHA=`2987ca6e2f03040e664e48139a11e519820156230a6272d7aeea2f32d502ac08`。

本段无未验证目标、无新增生产 BUG 或实现失败次数；没有 GUI/真机、真实用户数据、Git 写操作、在途进程或服务。原生 UX 与最终串行六门槛仍为本段 NOT-RUN，交主理人续派；未作独立审 C。
