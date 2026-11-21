# TEST15-DATA-FIX-02 / AD020 小程序作者回执

2026-11-20，跑得顺 `/root/mini_test15_data`。cycle-id=`DEV-review-20261117-01 / TEST15`，T-ID=`TEST15-DATA-FIX-02`，AD=`AD-DEV-review-20261117-01-020 / R-TEST15-S-001`，关联 expiry-004。D223持续授权；N=2含root，本席未再委派。项目根 `/Users/LXH/claude/CC Helper`；以下 E 为本回执目录。

**作者实现与单项送验包完成，IS_PASS=是（限定本派发作者自查）。AD020仍待原维度复核与QA回归，作者不关闭缺陷。** 唯一生产改动为 `miniprogram/utils/track.js:82` 的一行注释及一行条件；无视觉变化、无新增接口、无占位。

## 规则、原因与范围

- 输入依据：[派发任务](../../../tasks/T-review-001-test15-telemetry-fix-dispatch.md)、[task契约v1.2 §5](../../../tasks/T-review-001-test15-contract.md#5-expiry004--ad020公共字段与关闭事件唯一例外v12)、architecture v2.3 §3.8、data-model v2.1、[架构解释](arch-telemetry-receipt.md)、[C独立复核](../../../reviews/DEV-review-20261117-01/test15-ad020-correct-intake.md)。源规则为 expiry PRD §12:1393–1396、F05-AC04 / DoD51/57：普通事件均有公共非demo件数；analytics_toggle开/关为唯一例外。
- 原因：把业务props白名单是否包含item_count误作公共字段的生成条件，使48个普通事件漏字段；普通事件的omit参数还会扩大例外。
- 修正：在原读取资格、同意、deviceId与登记事件名校验之后，以事件身份 `name !== "analytics_toggle"` 决定计算当前合法items的非demo件数。toggle在任何items求值前排除，不依赖调用方omit。计算公式、保留字段防覆盖、业务白名单/枚举、异常吞吐、force边界及所有成功回调位置字节未变。
- `data_clear.count`仍消费原清前持久授权业务计数；当前公共item_count独立生成。没有清洗普通坏items或伪造零件策略。core表、settings、storage及其他34个生产文件均未改。
- 源码有效失败沿用：DATA-FIX-01有效失败1，当前为FIX-02；旧CR1/CR2/ARCHITECT/CR3及FIELDS-FIX01失败1保留。修前重现属于同一已知失败的留证，不增造修复额度或第三次尝试。

## 基线与文件交付

输入1155文件先执行统一manifest工具核exact，结果见 [输入核对](mini-telemetry-input-verification.json)。输入aggregate=`460f1d766f3fb8fd8f2dd159ce49e5badd4b5325d56f6c133db125d24eabbb05`；初始track字节 [副本](mini-telemetry-before-track.js) SHA256=`adae7e5d61b6bd48e869b5492d3f93a770de4a89c538ef2ef9171ea52c9bd796`。HEAD=`9000bd6402f5e5ab037e79ccf58f4644b5e257bd`、main、已有脏工作区/暂存；具体输入状态见 [state](mini-telemetry-input-state.json) 与 [status](mini-telemetry-input-git-status.txt)，未把HEAD当作完整代码基线。

| 交付 | 新aggregate / 内容 |
|---|---|
| [单文件精确diff](mini-telemetry-track.diff) | 相对本次冻结输入，2行替换；不是相对HEAD的历史全量差异 |
| [单文件manifest](mini-telemetry-code-baseline.json) | `b2592dbe56e8752af9d7a1347252854a002337bf51ccd42d05fdd143bf4424a7` |
| [生产35manifest](mini-telemetry-production-baseline.json) | `0f6f6a3c99b564a6c215d6a4214040ac06d6397cb818c9ed615aeeecdc299b06`；清单沿输入test15-review-production，不增减文件 |
| [同1155清单manifest](mini-telemetry-full-baseline.json) | `eb0ff515fece0f005506ffdd591ff33f6d6c4a7da9766014d46f153c44ac597e`；清单与arch-telemetry-input完全相同 |
| [保护核对](mini-telemetry-protection-verification.json) | 旧输入仅track预期变化，其余1154 exact；生产其余34 exact；正式10测试/2工具exact；暂存diff字节exact |
| [作者自查源码](mini-telemetry-selfcheck.cjs) | 唯一新增执行性作者证据，复用现有fixture与真实生产模块；正式测试未修改 |
| [执行命令/退出值](mini-telemetry-validation-commands.json) | 修后自查、6例相关测试、Node语法、git diff --check的实际命令和时间 |

修后track文件SHA256=`f856adecaba8e1737f30e548e050decc2b09c7d9ff62734b5674b006837a0ae5`。正式10测试aggregate仍为`d52836ab5097e6c8b0663a518512e066c4210c038d19f6e246055d8509a76d4e`；工具aggregate仍为`ef3536a86c47a150344ec4a629a81189af4a9e0c9c1ac3e0303d17fc3f54d4ff`。旧manifest与失败原件均保留，已有暂存patch SHA256仍为`ac21981b4ae32af921415e1f5607a58e0f8560c6265b597591f0130b8fe7ed08`。

清单生成采用包内 `baseline_manifest.py --root <项目根> --files E/mini-telemetry-{code,production,full}-files.json`，stdout写对应新manifest；三份均已用 `--verify` 实际核对成功。接收方可复核，例如：

```sh
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/mini-telemetry-full-baseline.json
```

## 模块增量验证

环境：Darwin arm64，Node v22.22.3。真实生产settings/storage/track模块，wx存储边界为值隔离的异步本地替身，reportEvent仅进程内收集；无外部请求、无新依赖。settings从实际页面模块加载后调用原handler，属于Node逻辑自查，未声称原生模板点击或当前编译包已运行。

修前与修后使用相同作者脚本：`node docs/development/project/tests/DEV-review-20261117-01/test15-20261120/mini-telemetry-selfcheck.cjs`。修前实际node exit=1，7组FAIL/1组PASS，[原始红](mini-telemetry-before-selfcheck.json) 保留；这是修前生产不符合源规则的证据，不记为PASS。修后实际node exit=0，8/8 PASS，[原始绿](mini-telemetry-after-selfcheck.json)。两份JSON均绑定各自track SHA256；stderr均空。

| 检查 | 修后实际结果 |
|---|---|
| 原settings阈值7→15成功持久：1真+1demo、demo-only、空列表 | 三组分别item_count=1/0/0，payload from/to=7/15，事件各1次，原items持久字节语义保持；随后真实关闭持久false、toggle仅三字段，普通事件0次 |
| 49普通事件共享入口 | 三种items × omit缺省/true共294次，均为源fixture预期1/0/0；49名称取自登记表，计数预期不取自业务白名单。session/device/item_count防恶意覆盖，未列note不发送 |
| toggle开/关 | 两状态 × omit缺省/false/true/force true共8次，抛错items getter实际读取0次，对外仅session/device/enabled，字符布尔正确；不要求调用方传omit |
| 业务props与清空字段区分 | 非法filter_type丢弃，合法cat保留；共享data_clear入口count=2与当前item_count=0独立，调用方999不能覆盖。完整清空授权时序另由下列原用例验证 |
| 既有相关测试 | DATA-C04 1例 + AD013 1例 + AD010 disable/add items/zero/unknown 4例，共6/6 PASS，exit=0；[完整TAP](mini-telemetry-related-tests.tap) |
| 静态检查 | `node --check miniprogram/utils/track.js`及`git diff --check -- miniprogram/utils/track.js`均exit=0 |

既有测试实际命令：

```sh
node --test --test-name-pattern='DATA-C04 / expiry004|CR1 AD013 ordinary ledger onShow|CR3 AD010 counts from durable consent' miniprogram/tests/review-test15-data.test.js miniprogram/tests/review-cr1-session.test.js miniprogram/tests/review-cr3-state.test.js
```

TAP中的 `storageWriteFailed` 为已有用例的必要失败注入，6例均通过；stderr为空。DATA-C04保留mixed/null关闭hold/失败/成功、getter不访问及reportEvent抛错不阻UI逻辑；AD013保留开启hold/失败普通0、成功普通1；AD010保留清前同意/业务count语义。未改正式断言凑绿，未运行全门禁或全量变异。

## 自查与移交

- T-ID实现、指定文件、原反例红/修后绿、精确diff及三份可执行manifest齐全；本次无占位/TODO。契约疑问：无。
- IS_PASS必需作者项均通过。视觉/截图/微信编译为N/A：派发明确无视觉改动且禁GUI；本次仅普通payload公共字段条件，未触及WXML/WXSS。Node自查不冒充微信原生编译/运行或49个页面入口全走查。
- 平台风险落实：原读取/维护、deviceId、持久同意与业务白名单保持；toggle无需访问损坏items；只恢复契约公共数字件数，无新增业务敏感字段、网络端点或token。原生wx.reportEvent服务端接收未验证，本次禁止真实外发且不以其作为送验条件。
- 文件写入仅track及E/mini-telemetry-*；无后台/后端/契约/需求/③修改，无stage/commit/push、依赖安装。无GUI控制器、后台进程或遗留挂钩；本席资源已释放。
- 下一步交root协调原C/S定向复核与QA正式回归。本回执不签正式QA/安全结论，不关闭AD020，不申请或自造追加源码尝试。
