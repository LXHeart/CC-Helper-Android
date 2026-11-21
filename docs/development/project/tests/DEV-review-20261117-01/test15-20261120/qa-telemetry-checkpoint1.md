# TEST15-DATA-FIX-02 / AD020 QA检查点1

2026-11-20，QA `/root/qa_test15_intake`；D223/N2含root、无再委派。派发T-review-001-test15-telemetry-qa-dispatch激活后的第1自然段；源readonly，仅正式测试及AD021勘误/qa-telemetry证据写入。**目标修后16/16 PASS、同方法隔离旧track为7PASS/9FAIL，9红全部命中缺失普通公共item_count；12文件影响回归206/206 PASS。** 原expiry004关闭保证PASS保留，DATA-FIX01有效失败1不重置。本席不代签C/S/T或关闭AD020。

## 输入与独立预期

源规则已直接核expiry PRD §12:1393–1395公共三字段和toggle唯一例外、:1362排demo、事件表threshold_change from/to与非法枚举纪律；不是以当前ALLOWED反推公共count应有与否。已读R/test15-worklist-round-1 §3、R/test15-ad020-correct-intake全文、E/arch-telemetry-receipt §4、mini回执全文及track.diff。

- mini35源输入及末核exact：`mini-telemetry-production-baseline.json` aggregate **0f6f6a3c99b564a6c215d6a4214040ac06d6397cb818c9ed615aeeecdc299b06**；track SHA **f856adecaba8e1737f30e548e050decc2b09c7d9ff62734b5674b006837a0ae5**。
- mini同1155输入先统一工具verify PASS，`qa-telemetry-input-verification.json`，原manifest **eb0ff515fece0f005506ffdd591ff33f6d6c4a7da9766014d46f153c44ac597e**未覆盖。
- task v1.2 / architecture v2.3 / model v2.1。只读，无GUI、真实遥测/账号/网络请求。Node22.22.3；真实settings、storage/track，仅外部wx IO和reportEvent本地收集替身。

## 方法闭合表与结果

| TC / 来源 | 对象初态、动作与观察时点 | 本次实际断言 / 结果 | 原件 |
|---|---|---|---|
| TELEMETRY-T01×3 / AD020,F05AC04,PRD§12 | 同意=true、device已读就绪；1真+1demo / demo-only / 空库；真实settings.onTapThreshold7→15；异步平台写前事件0，真实队列完成后新读主键/UI/payload | 持久15、原items保留、from/to7/15、恰1事件、公共item_count独立预期1/0/0及session/device；随后真实关闭只三字段、普通事件0。当前3PASS；旧3红均undefined≠count | target-current / target-before TAP |
| TELEMETRY-T02 / PRD§12公共字段 | 49普通登记名仅用于名称枚举；3夹具×omit缺省/true×49真实track调用 | 当前294次到本地reportEvent，49名齐；每次独立1/0/0，恶意session/device/item_count不覆盖、note不上报；home_view和无业务参数voice_example_view包含在内。PASS；旧在首个缺公共件数事件停止，不声称旧294全执行 | 同上；正式review-test15-telemetry.test.js |
| TELEMETRY-T03 / PRD业务白名单/枚举 | 实际filter_tap非法filter_type与合法cat、notify_toggle字符布尔、home_view业务字段 | 非法枚举/未登记note丢弃，合法字段保留，公共字段与业务字段各自正确，PASS；旧缺item_count红 | 同上 |
| TELEMETRY-T04 / toggle唯一例外 | 合法读准入后装抛错items getter；enabled true/false × omit缺省/force true/omit false/omit true，共8次 | items访问计数始终0；各1本地事件且仅device_id/enabled/session_id，恶意字段不能覆盖，PASS（旧亦PASS） | 同上 |
| DATA-C04 / expiry004原保证 | mixed null库，真实settings关闭hold→fail→retry成功；track getter零访问；reportEvent抛错再开/关，完成UI与后续持久/cold | 原全部断言保留，新增getter访问计数0明确断言。PASS（旧亦PASS） | 同上及impact TAP |
| AD013 / consent门控 | 同一真实ledger页面，analytics=false且1真+1demo；开启hold/fail/success后onShow新读，关闭后再onShow | 普通0/0/1、持久开关、toggle三字段保留；成功ledger_home_view新增item_count1，entry_count0独立，PASS；旧只新增公共件数断言红 | 同上 |
| AD010 / clear授权及计数 | 真实settings确认取消/失败/缺同意/成功；关闭或新增任务先排队并排空；unknown、zero与recover | 原清前授权/业务count2或0、取消/失败/unknown0及恢复不补报保留；成功另外断言清后公共item_count0（不与清前count混用）。当前8PASS；旧其中committed/add items/zero3红均缺公共count | 同上 |

新增6个正式test（T01三例+T02/03/04）；其余10例为已有相关test增强，不删原断言。新文件review-test15-telemetry.test.js；修改review-test15-data / review-cr1-session / review-cr3-state三文件。精确增量`qa-telemetry-tests.diff`，前三文件前字节均保存，正式TF11文件未改。

## 实际执行与反例归因

- `qa-telemetry-target-current.json/tap`：13:14:32.892–13:14:33.194 +08，exit0，**16PASS/0FAIL/0skip/cancel/todo**。新T01外部get/getInfo/set/remove均setImmediate异步，页面/storage/track未替换；T02只枚举登记名，预期从手写夹具1/0/0来。
- `qa-telemetry-target-before.json/tap`：13:14:55.069–13:14:55.351 +08，exit1，**7PASS/9FAIL/0skip/cancel/todo**。复制当前整miniprogram，仅用`mini-telemetry-before-track.js`覆盖隔离track（SHA adae7e5d…bd796）；所有测试逐字与当前同一版本。`qa-telemetry-before-isolation.json`留路径/测试hash；9红均断言AD020公共字段undefined，非语法/返回值/缺模块早红，未改工作区生产。
- `qa-telemetry-impact.json/tap`：13:19:03.916–13:19:05.202 +08，exit0，**206PASS/0FAIL/0skip/cancel/todo**；12文件完整执行。选择共享track的expiry/weight/ledger/todo页面消费者、原TEST15数据、CR1/CR3同意/清空、A3生命周期、device-id、clear-results和storage-queue。无必要重跑图片、字段GUI或49事件GUI；不是全量npm的新TAP。

## AD021勘误

已按授权仅改qa-fields-migration中的TF11/TF12归因，`qa-telemetry-ad021-erratum.md`逐项映射，`qa-telemetry-before-fields-migration.md`原文、`qa-telemetry-ad021.diff`精确变化、`qa-telemetry-ad021-preservation.json`绑定原TAP与正式TF11 hash。

准确表述：TF11自动before新建/编辑两红在n0返回值undefined≠空串处停止，未到51/60断言；原截断症状来自③真实60字输入（qa-intake:35指原件）。TF12的60字稿未进入预期写入0≠1单列。原5PASS/13FAIL、原TAP和修后18/254原结果不改，不重构TF11、不重跑GUI。仅此说明文件改变会使旧报告hash不再匹配，旧全文已保存，不冒称旧索引仍全exact；root可机械收口通知引用方。

## 当前冻结与后续工程建议

`qa-telemetry-step1-full-baseline.json`沿mini1155集合增加1新测试=**1156项**，aggregate **2a048f2d3f2967ef6030ac852a66b669ff3bf5de2680cb6c10604f34d5dbf86f**。原1155中变化仅上述3测试+qa-fields-migration；其他1151exact，生产35exact。四个测试增量manifest `qa-telemetry-step1-tests-baseline.json` aggregate **99b7730c0ea68b0e40548461740ee1a66af601272ab0d9ff047737c1be891806**。阶段完整性`qa-telemetry-step1-verification.json`；暂存摘要仍ac21981b…7ed08，三原改名未动，diff-check0。全部3执行进程reaped，无GUI/在途外部写。

工程段尚未执行，先交root消费。建议：新增正式6test后必须取新的完整npm TAP，不沿旧1045；再按实际tools/数字影响验selfcheck/DoD/minicheck/precheck，optimize可按prototype/core/jsdom全exact沿用。正式文件数已实测58（原57），完整用例数待实际npm输出再一次回root机械同步，QA不写README/handoff。

M209旧from因track条件更换将失配，可按toggle读取/泄露隐私同语义维护；计数相关M263虽锚仍唯一，源同track条件语义已变，建议与M209做明确2项实际增量。M191/212/280源与目标守卫未变，正向新minicheck通过后可按同步外形/时序/完成render无影响依据复用先前实际结果；预检不替实际。最终选择待root消费本段后继续，禁止661全量。

本段有效结论只为限定修后目标/影响验证PASS及AD021文字已纠正；AD020独立C/S/T复核、整体裁定和工程最终门槛尚未完成，不能说三审/③已过。
