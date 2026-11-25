# DISPATCH-review-b8 · 批 8 三审派发（只读 · 独立上下文）

> 派发：主理人 · 2026-11-25。冻结基线：`12a6591` + 未提交工作区 diff
> （`git diff` sha256 = `9f40be4f…28d37`；新增文件 `change_signal.dart` sha256=`d9396855…`，
> 两个新测试文件 sha256 见主理人记录）。**审查期间不得改动工作区**（测试有效性席的变异实验除外，
> 须逐条备份-还原-sha256 校验，0 残留）。
> 变更范围：4 个文件修改（+297/−57）+ 1 新源文件 + 2 新测试文件。实现交付：
> `docs/development/handoffs/2026-11-25-batch8/DELIVERY-data-b8.md`（**不要采信其结论，独立核**）。

## 共同只读边界

- 可写：**仅本席报告文件**（下方各自路径）。业务源码/测试/其他 docs 一律只读。
- 不 git commit、不碰设备/AVD、不自行再委派；不原样重试环境失败。
- 不定性「作者自测通过」为审查结论；每条判断须指到文件:行或测试用例名。
- 允许运行**定向** `flutter test <单文件>`（每次 ≤1 个进程）；全量套件归主理人。
- 报告回传：路径 + ≤200 字摘要。

## 一、正确性审查（fused-android-review-correct）

- 任务名：**review-correct-b8** · 报告：`docs/development/handoffs/2026-11-25-batch8/REVIEW-correct-b8.md`
- 必读：diff 全量（`git diff` + `new` 文件）、`lib/storage/storage_service.dart` 相关上下文、
  `lib/data_center/data_center_controller.dart`、`lib/settings/{settings_models,settings_page}.dart`、
  两个新测试文件；需求锚 `docs/android/requirements/aux-ui.md` §2/§3（AUX-AC-05/06/07/09/10/14）、
  `docs/testing/defects/D-B7-02/03`。
- 必核（逐条给结论+证据）：
  1. 信号时机与失败语义：`commit`/`TodoStore.mutate`/`TodoStore.clear`/`clearAll`/`clearEnvelopeCollection`
     是否**只在真写成功后**发信号；失败/回滚/取消是否**不发**；是否在队列临界段之外。
  2. 信号生命周期：`StorageService` 实例是否稳定（`storageSessionProvider` / `reloadFromDisk` 是否换实例）；
     `changeSignal` 监听者是否可能订阅到旧实例/泄漏；`DataCenterRevisionNotifier` 的 `ref.onDispose` 是否可达。
  3. 分域正确性：`envelopeKeyScope` 映射是否覆盖全部主信封业务键（items/weights/ledgerEntries），
     未知键保守 `all`；模块级清空是否只影响自己域；`clearAll` 是否 `all`。
  4. 计数/列表一致性：四个单域计数 Provider 与 `dataCenterCountsProvider` 汇总的组合是否保持
     AUX-AC-10（主信封坏→顶层 failed；域坏→该域 failed、其余正常）；`weightDisplayUnitProvider` 跟体重域是否合理。
  5. 既有重试时序（先 reloadFromDisk 后 invalidate）是否未被破坏；`data_center_retry_test.dart` 语义是否仍成立。
  6. D-B7-03 三态映射：`exportChannelFeedback` 是否覆盖所有通道×结果组合；成功/取消/失败/无法确认文案与 danger；
     是否误改剪贴板/文件通道既有口径；`settings_page` 删除两个私有方法后有无残留调用。
  7. 是否越过禁改（pubspec/android/其他 docs）——以 `git status` 与 diff 核。
- 输出：每条 PASS/问题（P1 阻断 / P2 需修 / P3 登记）+ 修复建议 + 复跑命令。

## 二、安全审查（fused-android-review-security）

- 任务名：**review-security-b8** · 报告：`docs/development/handoffs/2026-11-25-batch8/REVIEW-security-b8.md`
- 必读：diff 全量；`lib/storage/backup.dart` 的通道实现；`lib/settings/settings_page.dart` 导出链；
  `android/app/src/main/AndroidManifest.xml` 与 `res/xml/{backup_rules,data_extraction_rules}.xml`；
  `lib/storage/envelope.dart` 键常量；`lib/ai/key_store.dart`；缺陷台账两件。
- 必核：
  1. 变更是否引入新的数据出口/权限/依赖（应无）：`git diff pubspec.yaml pubspec.lock` 为空、
     Manifest 未动；分享通道仍只分享**导出信封**（不含密钥，OV-7）——确认导出内容构造未被改。
  2. 变更信号是否携带/记录业务数据或密钥（应只带枚举）；日志/trace 是否新增敏感输出。
  3. 清空/分享失败路径是否可能把密钥或明文备份泄露到日志/剪贴板以外的通道。
  4. 备份排除清单（aikey/旧名/journal 三行）是否未被本次改动影响。
  5. 若发现越界改动，直接列证据。
- 输出：S1 阻断 / S2 同批修 / S3~S5 登记，逐条证据与复核动作。

## 三、测试有效性审查（fused-android-review-testing）

- 任务名：**review-testing-b8** · 报告：`docs/development/handoffs/2026-11-25-batch8/REVIEW-testing-b8.md`
- 必读：两个新测试文件全文、DELIVERY-data-b8 §四/§六（映射与变异台账）、相关既有测试
  （`data_center_test.dart`、`data_center_retry_test.dart`、`data_group_clear_test.dart`、
  `data_group_export_test.dart`、`export_channels_test.dart`、`exact_alarm_feedback_test.dart`）。
- 必核：
  1. 断言是否**呈现级/行为级**而非实现细节（页面用例是否真渲染文案与颜色；容器用例是否真建缓存再清空）。
  2. 覆盖缺口：D-B7-02 六条验收行为与 D-B7-03 五条是否各有独立用例；失败/取消/损坏态/分域隔离是否都有；
     是否存在「删掉实现仍绿」的用例。
  3. 变异台账抽验：从 DELIVERY §六 抽 **≥3 条**独立复跑（备份→变异→跑定向→必须红→还原→sha256/diff 校验；
     0 残留），并另做 **≥1 条台账外探针**（例如把 `TodoStore.onChanged` 摘掉、或把 `clearAll` 的 emit 摘掉）
     验证是否有未登记盲区。若资源紧张可减至抽 2 条 + 1 探针，并说明。
  4. 既有 607 条是否被削弱/跳过（查有无 skip/放宽断言）；测试总数 625 是否与新增 18 相符。
  5. 盲区与建议（含设备面必须补的断言）。
- 输出：结论（覆盖是否充分）+ 问题（P1/P2/P3）+ 抽验记录 + 建议。

## 四、回传

每席：报告路径 + ≤200 字摘要（结论/问题计数/阻断项）。发现阻断项立即回传，勿等全报告。
