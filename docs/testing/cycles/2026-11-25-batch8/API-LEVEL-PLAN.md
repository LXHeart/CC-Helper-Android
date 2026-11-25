# 批 8 API 档位测试计划（minSdk 26 → targetSdk 36）

- cycle：`2026-11-25-batch8` · 席位：`fused-android-qa` · 实例任务名：**qa-b8-plan**。
- 性质：**只登记，不执行**。本机资源约束（全局 AGENTS.md：单栈、单 AVD、重型任务串行）下，本批**唯一实跑档位 = API 36 AVD**（`Fused_Android_API_36`，批 1~7 已用）。本文件给出其余代表档位的建 AVD 方法、验什么、预算与风险，供后续批次/用户授权后执行。
- 工程基线：`minSdk 26` / `targetSdk 36` / `compileSdk 37`（`cc_helper_app/android/app/build.gradle.kts`；manifest 注释 §1.2）。技术栈 Flutter/AD-013。
- 关联 AC：不新增 AC；档位计划服务于 `AC-MATRIX.md` 中受系统版本影响的条目（通知权限/渠道、准点闹钟、SAF、剪贴板、后台限制、深色三档、键盘 inset、录音）。
- 纪律：**不把“计划了档位”写成“已验档位”**；未执行的档位在交付材料中保持“未执行”，不用 AOSP 模拟器结果替代真机 ROM 结论（真机见 `REAL-DEVICE-MATRIX.md`）。

## 一、代表档位与平台差异矩阵

> 平台事实按 AOSP 文档口径；标注“现场核”的项必须在目标镜像上实测确认，不凭记忆签发。

| 能力 | API 26（Android 8.0） | API 28（9） | API 30（11） | API 33（13） | API 34（14） | API 36（16，当前 AVD） |
| --- | --- | --- | --- | --- | --- | --- |
| 通知渠道 | **必需**（26+） | 必需 | 必需 | 必需 | 必需 | 必需 |
| `POST_NOTIFICATIONS` 运行时权限 | 不存在；通知默认开，用户可在系统设置关 | 同左 | 同左 | **运行时权限**（新装默认关；首次需要时请求） | 同左 | 同左 |
| `SCHEDULE_EXACT_ALARM` | 不存在；`setExact` 直接可用 | 同左 | 同左 | 权限存在；**默认授予**（现场核） | **新装默认拒绝**（target 33+；现场核） | **新装默认拒绝**；需设置页引导授权 |
| SAF `ACTION_CREATE_DOCUMENT` | 可用（19+） | 可用 | 可用 | 可用 | 可用 | 可用 |
| 剪贴板后台读取 | 允许（前台导出无影响） | 允许 | **限制**（29+ 仅前台/默认 IME） | 限制 + 复制提示 | 同左 | 同左 |
| 系统深色（`uiMode`） | **无系统级深色**（OEM 可能有）；应用“跟随系统”实际=浅色；手动深色可用 | 同左（部分 OEM 有） | **有**（29+） | 有 | 有 | 有 |
| 后台执行限制 / Doze | 26+ 后台限制；Doze 23+ | 同左 | 同左 | 同左 | 同左 + FGS 类型 | 同左 |
| Edge-to-edge 强制 | 无 | 无 | 无 | 无 | 无（15/35 起强制） | **target 35+ 强制**（API 36 设备上生效） |
| 录音/FGS | `RECORD_AUDIO` 运行时权限 | 同左 | 同左 | 同左 | 若 record 插件使用 FGS，需 `FOREGROUND_SERVICE_MICROPHONE` + 类型（现场核合并清单） | 同左 |
| 16 KB 页面大小 | 不适用 | 不适用 | 不适用 | 不适用 | 不适用（15/35 起支持） | **观察项**：native lib 对齐/页面大小（若镜像为 16KB） |
| 本机镜像可用性 | **待现场核**（arm64-v8a 可能缺） | 待现场核 | 待现场核 | 待现场核 | 待现场核 | **已有 AVD，已用** |

## 二、每档验什么（统一检查单）

> 每档执行同一组检查，按平台差异取适用项；不适用项写“该档不适用”并给平台理由，不笼统 N/A。

### 2.1 安装与首启

| 检查 | 方法 | 期望 |
| --- | --- | --- |
| API-01 安装/首启 | `adb install -r`（或 MCP 安装）→ 冷启动 | 无崩溃/白屏；首屏=对话；minSdk 26 设备可装 |
| API-02 版本门禁 | `aapt2 dump badging` 核 minSdk/targetSdk | minSdk=26、targetSdk=36（与构建一致） |
| API-03 竖屏锁定 | 旋转设备/模拟器 | 仅竖屏（AD-012⑦）；无横屏布局错乱 |

### 2.2 通知与提醒

| 检查 | 方法 | 期望 |
| --- | --- | --- |
| API-10 渠道创建 | 触发一次提醒/查看 `dumpsys notification` | `expiry_reminder` 渠道存在；渠道重要性合理 |
| API-11 通知权限（33+） | 全新安装→首次需要时请求→拒绝→再触发 | 首次弹窗；拒绝=全渠道静默+应用内补报+一次性引导；不反复索权 |
| API-12 通知权限（26~32） | 全新安装→触发提醒 | **无运行时弹窗**；通知默认可达；系统设置关闭后静默；不误报“未授权” |
| API-13 通知动作 | 展开 shade→点“知道了” | 动作可用时写 ackAt、不打开应用；不可用时点通知体走对话同语义 |
| API-14 通知点击落点 | 后台/杀进程后点通知 | 进对话并呈现物品卡；不落错页/崩溃 |
| API-15 免打扰 | 设置 22:00–08:00→窗内到档→出窗 | 窗内不弹、应用内可见；出窗下一扫描窗口冲刷 |
| API-16 强停边界 | `am force-stop`→到档→重开 | 强停期无提醒；重开当前档可见、排程恢复、不补发历史档 |

### 2.3 准点闹钟

| 检查 | 方法 | 期望 |
| --- | --- | --- |
| API-20 exact 权限（31+） | 设置→「准时提醒」行→系统页 | 权限存在；默认态符合该档（33 默认授予/34+ 默认拒绝，现场核）；跳转/返回状态如实 |
| API-21 exact 预排/送达/撤权 | 授权→扫描→`dumpsys alarm`→到点；撤权→回落 | 预排即置位不双发；准点送达；撤权后当日送达、无报错、不丢档 |
| API-22 exact（26~30） | 触发准点档 | 无特殊权限页/无报错；`setExact` 可用；不显示“去授权”误导（现场核实现如何处理未知权限） |

### 2.4 导出/剪贴板/SAF

| 检查 | 方法 | 期望 |
| --- | --- | --- |
| API-30 SAF 保存/取消 | 导出→保存文件/取消 | 系统文件 UI 可用；保存内容 12 键无密钥；取消如实、无文件 |
| API-31 剪贴板长文本 | 203 账目导出→复制→粘贴核对 | 内容完整（该档 AOSP 限制内）；文件通道兜底 |
| API-32 分享取消文案 | 导出→分享→取消 | 中性文案（D-B7-03），不出现“没能调起来” |

### 2.5 深色三档

| 检查 | 方法 | 期望 |
| --- | --- | --- |
| API-40 默认档 | 全新安装→设置→显示→主题 | 默认“跟随系统” |
| API-41 跟随系统（29+） | 系统深↔浅切换 | 应用实时跟随；档位仍=跟随系统 |
| API-42 跟随系统（26~28） | 系统无深色→应用呈现 | 实际浅色；档位仍=跟随系统（不伪造深色）；手动深色可用 |
| API-43 手动即时/重启保持 | 选深/浅→三视图；force-stop 冷启动 | 即时生效；重启保持；不闪白 |

### 2.6 键盘与 edge-to-edge

| 检查 | 方法 | 期望 |
| --- | --- | --- |
| API-50 键盘 inset | 聚焦输入框→弹键盘 | 输入区/发送钮不被遮挡（CHAT-AC-21） |
| API-51 edge-to-edge（35+） | API 36 上核系统栏/手势区 | 内容不被系统栏遮挡；inset 适配（target 36 强制） |

### 2.7 录音/语音（若该档镜像有麦克风通道且用户提供 key；否则 BLOCKED）

| 检查 | 方法 | 期望 |
| --- | --- | --- |
| API-60 录音权限/启动 | 授予 RECORD_AUDIO→按住说话 | 录音启动、提示条出现；无 key/断网置灰；拒绝就地引导 |
| API-61 FGS/后台（34+） | 按住期间锁屏/切后台（按需求不承诺后台录音） | 前台可用；后台被系统限制时诚实失败/置灰，不崩溃；核合并清单 FGS 类型 |
| API-62 60s 收尾 | 持续说话至 60s | 自动收尾、回填、不中断 |

> 说明：AVD 宿主麦克风在 macOS TCC 下可能不可用（批 5 已证），该档语音检查默认 **BLOCKED**；不要把模拟器语音结果当设备结论。真机见 `REAL-DEVICE-MATRIX.md` `NR-D1`。

## 三、AVD 创建方法（Apple Silicon / macOS）

> 原则：先盘点现有 AVD/镜像，复用；**一次只建一个、只跑一个**；不并行；用完 `emu kill` 并按需删除。不要用 x86 镜像在 Apple Silicon 上硬跑。

### 3.1 现场核镜像（必做）

```bash
# SDK 根以本机为准（批 0 记录 ~/Library/Android/sdk）
$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager --list \
  | grep -E "system-images;android-(26|28|30|33|34|36)"
```

- 只选 **arm64-v8a** 镜像（Apple Silicon 必需）；API 26/28 是否提供 arm64-v8a 以现场输出为准。
- 若某档无 arm64-v8a 镜像：登记“本机不可建该档 AVD”，**不用 x86 镜像替代**，不伪造结果。
- 优先 `default` 或 `google_apis`（本产品无 GMS 依赖；ASR 走网络，不依赖系统识别器）。

### 3.2 安装镜像与建 AVD（以 API 33 为例）

```bash
$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager \
  "system-images;android-33;google_apis;arm64-v8a"

$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager create avd \
  -n Fused_Android_API_33 \
  -k "system-images;android-33;google_apis;arm64-v8a" \
  --device "pixel_5"
```

- `avdmanager list device` 核 device id；若 `pixel_5` 不存在，用现场可用设备（记录）。
- 编辑 `~/.android/avd/Fused_Android_API_33.avd/config.ini`（按需）：
  - `hw.audioInput=yes`（若该档可录音；不可用则记录）
  - `hw.keyboard=yes`
  - `disk.dataPartition.size=4G`（203 账目 + 截图空间）
  - `hw.ramSize=2048`（按宿主余量；不与重型构建并行）
- 启动（优先项目脚本；不支持指定 AVD 时用 SDK emulator）：

```bash
# 项目脚本（若支持 --avd/环境变量；以脚本实际用法为准）
~/.local/bin/fused-android-start

# 或 SDK 直启
$ANDROID_HOME/emulator/emulator -avd Fused_Android_API_33 \
  -no-snapshot -no-boot-anim -no-audio   # 需要录音时去掉 -no-audio，并核 host mic 授权
adb wait-for-device
adb shell getprop sys.boot_completed   # 期望 1
adb shell getprop ro.build.version.sdk # 核对 API
```

- MCP `mobile_list_available_devices` 发现设备；交叉核 AVD 名/serial/API/分辨率；记录设备 ID。
- 安装/测试/证据流程同 `TEST-PLAN.md`（构建 sha256、aapt2 图标门禁、pm clear、权限基线）。

### 3.3 收尾

```bash
adb -s <serial> emu kill
# 确认无 qemu/emulator 残留
pgrep -fl "qemu|emulator"
```

- 证据归档到 `docs/testing/cycles/{cycle}/evidence/api{level}/`（若执行）。
- 磁盘紧张时：`avdmanager delete avd -n Fused_Android_API_XX`；镜像按需 `sdkmanager --uninstall`（保留 API 36 现有 AVD）。
- 不删除用户既有 AVD/镜像；只清本计划新建且确认闲置的。

## 四、档位执行顺序、预算与资源

### 4.1 顺序（单 AVD 串行）

1. **API 36**（现有 `Fused_Android_API_36`）：本批唯一可实跑；先跑主回归/性能（TEST-PLAN），再补做 2.6 edge-to-edge。
2. **API 34**：exact alarm 默认拒绝 + notification runtime + FGS 类型；最接近 target 36 的上一档。
3. **API 33**：notification runtime 首次请求；exact 默认授予（现场核）。
4. **API 30**：系统深色、剪贴板后台限制、无运行时通知权限。
5. **API 28**：无系统深色；通知自动；exact 无特殊权限。
6. **API 26**：最低档；渠道必需、无运行时通知权限、无系统深色。

> 若 API 26/28 无 arm64 镜像：跳到可用最低档并在交付材料登记“26/28 本机不可建”，不把 30 的结果外推到 26/28。

### 4.2 时间/磁盘/内存预算（估算，现场以实际下载为准）

| 项 | 估算 | 说明 |
| --- | --- | --- |
| 单个系统镜像下载 | 1~2 GB / 10~30 min | 视网络；不要并行下载多个 |
| 单个 AVD 创建 | 1~2 min | `avdmanager create` |
| 单档首次启动 | 2~10 min | 旧 API 可能更慢；上限 10 min 未 boot → BLOCKED |
| 单档测试（第二节检查单） | 30~60 min | 不含语音/真机项；语音默认 BLOCKED |
| 单档合计 | 约 1~1.5 h | 下载另计 |
| 6 档合计（API 36 已有） | **约 7~10 h** | 串行；可跨会话；本批不执行 |
| 磁盘 | 每 AVD 约 8~12 GB | 6 档可能 40~70 GB；按需删旧档/镜像 |
| 内存 | 单 AVD 2~4 GB | 与构建/测试串行；不并行重型任务 |

### 4.3 资源纪律

- 启动前盘点 Docker/进程/AVD/端口；确认无本项目第二套栈。
- 一次只启动一个 AVD；不同时跑 Gradle/Flutter build 与 AVD 走查。
- 旧档测试完立即 `emu kill`；不遗留 watcher/logcat；不删除用户数据。
- API 36 现有 AVD 保留（批 1~7 数据/证据连续性）；新建档用独立名字，避免覆盖。

## 五、未核项与风险

| 编号 | 项 | 现状 | 处置 |
| --- | --- | --- | --- |
| A-01 | API 26/28 arm64-v8a 镜像可用性 | 未核 | 现场 `sdkmanager --list`；无镜像登记“本机不可建”，不用 x86 |
| A-02 | API 33 exact alarm 默认态 | 未核（文档口径：默认授予） | 该档实测 `canScheduleExactAlarms` + 设置行；以实测为准 |
| A-03 | API 34+ record 插件 FGS/麦克风类型 | 未核（manifest 未显式声明 FGS；以合并清单为准） | 构建后 `aapt2 dump xmltree`/merged manifest 核；API 34 档实测录音；失败归插件/清单问题 |
| A-04 | API 36 16 KB 页面大小/native lib 对齐 | 未核 | 若镜像/设备为 16KB：`zipalign -c -P 16`/`readelf -l` 核；不通过记风险（Flutter 引擎版本相关） |
| A-05 | API 26~28 无系统深色 | 平台事实 | 该档“跟随系统”实际浅色；不伪造深色；手动深色仍验 |
| A-06 | 剪贴板 ROM 限制 | AOSP 档内可测；ROM 差异真机 | 真机 `NR-D4`；模拟器只证 AOSP |
| A-07 | 通知/准点 ROM 差异 | 模拟器不可证 | 真机 `NR-D5`~`NR-D10`；档位计划不替代真机 |
| A-08 | 旧 API 上 target 36 的兼容行为 | 部分 behavior change 按设备 API 与 target 门控 | 每档按第二节实测；不把 API 36 结果外推到 26/28 |
| A-09 | 模拟器性能不代表真机 | 已知 | 性能结论只用于 AVD 回归对照（批 1 同口径），不外推真机 |
| A-10 | 资源不足 | 本机单栈约束 | 本批只跑 API 36；其余登记，不冒称执行 |

## 六、登记表（全部未执行，除 API 36 既有）

| 档位 | AVD 名（建议） | 状态 | 说明 |
| --- | --- | --- | --- |
| API 36 | `Fused_Android_API_36`（现有） | **已用于批 1~7；批 8 主回归档** | 本批唯一实跑；不作为“全档位已验” |
| API 34 | `Fused_Android_API_34` | 未执行（计划） | exact 默认拒绝、通知运行时、FGS 类型 |
| API 33 | `Fused_Android_API_33` | 未执行（计划） | 通知首次请求、exact 默认授予（现场核） |
| API 30 | `Fused_Android_API_30` | 未执行（计划） | 系统深色、剪贴板限制、无运行时通知权限 |
| API 28 | `Fused_Android_API_28` | 未执行（计划；镜像待核） | 无系统深色、通知自动 |
| API 26 | `Fused_Android_API_26` | 未执行（计划；镜像待核） | 最低档、渠道必需 |

## 七、变更记录

| 版本 | 日期 | 说明 |
| --- | --- | --- |
| 2026-11-25-1 | 2026-11-25 | 首版：26/28/30/33/34/36 代表档位；平台差异矩阵；每档检查单；AVD 创建命令；7~10h 预算；10 项未核风险；本批只跑 API 36 |
