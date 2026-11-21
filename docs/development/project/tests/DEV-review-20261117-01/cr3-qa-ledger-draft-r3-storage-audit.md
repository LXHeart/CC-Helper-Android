# AD016 R3 持久化隔离静态审计（阶段记录）

日期：2026-11-19（Asia/Shanghai）  
执行席：QA；fix_attempt_id=CR3-FIX；测试 ID：AD016-R3 / TC016-记账草稿  
输入基线：cr3-recheck-baseline.json；临时副本：/private/tmp/cc-helper-ad016-r3-10_kehja；项目名与 key 前缀内容不在本记录留明文。

## 执行结果

**静态命名空间隔离：PASS。模拟器与原生三分支：NOT-RUN。** 本次没有打开项目、刷新页面、导航、触发业务写入或操作旧 IDE 窗口。微信 CLI 只做版本/登录态、项目清单与命令帮助查询：wechatide 0.3.11，versionRelation=equal、loginExpired=false、CLI token 不要求。项目清单中有 12 个小程序项目，且多个项目使用相同 AppID；因此不能把 IDE 的同 AppID 存储行为当成已隔离。本次隔离依赖副本内随机物理键前缀及工作目录前缀，运行时仍需核验。

## 副本核验

| 核对项 | 实际结果 | 证据 |
|---|---|---|
| 源码/CR3 基线 | 198 个纳入比较的生产源文件均与基线一致 | cr3-qa-ledger-draft-r3-file-hashes.json |
| 临时副本差异 | 仅 utils/storage.js、utils/todo-store.js、utils/ai.js 的物理键常量和 utils/work-files.js 的工作目录发生预期隔离修改 | 同上；cr3-qa-ledger-draft-r3-isolation.json |
| 旧运行副本冲突 | 新副本路径与此前 CR1 副本不同；新随机前缀摘要与旧摘要不同 | cr3-qa-ledger-draft-r3-isolation.json |
| 必需源文件 | 新副本含 app.json、pages/ledger/add.js、pages/ledger/add.wxml | 临时副本只读文件检查；先前 R2 缺文件问题不适用于本副本 |
| AppID / IDE 窗口 | 新副本仍沿用项目 AppID；新路径尚未导入/打开，暂不能证明 IDE 会另开窗口，也不能证明运行实例独立 | project_list、open_project_window --help；打开后须以新窗口 ID、项目路径及新运行页栈复核，并确认旧窗口仍保留在原状态 |

## 持久化调用点清单

以下结论来自 rg 对 miniprogram/ 生产代码（排除 tests/）逐项查找，并复核各命中函数及其派生调用。未发现业务代码直接调用 wx.clearStorage*，未发现绕开下列封装的额外 wx.*Storage 读写。

| 入口/调用点 | 键或路径来源 | 读写/副作用路径 | 隔离结论 |
|---|---|---|---|
| utils/storage-runtime.js:44,54,66,78 | 参数 key | getStorageInfo 只核对应键缺失；getStorage、setStorage、removeStorage 是唯一异步业务存储底层 | 不自行拼接全局业务键，调用方必须给完整物理键 |
| utils/storage.js:62-68 | LS_KEY 基键，派生 PREFS_KEY、CORRUPTED_KEY、CLEAR_UNDO_KEY | 主账本、偏好影子键、损坏副本、清空恢复日志；读/写/删除主要经 runtime | 四个键均随随机前缀变化 |
| utils/storage.js:250-278,398-414,444-452,575-618,673-820,896 | 上述派生键 | 损坏副本备份、恢复写入、常规保存、清空快照/删除/回滚与恢复；偏好同步写由 writePrefs 统一执行 | 首次启动的清理日志恢复只访问前缀键；全清目标为主库/偏好/AI 密钥/待办/损坏副本，并单独处理前缀清理日志 |
| utils/todo-store.js:31,153-181,306-325 | 独立 TODO_KEY | runtime.readRaw/writeRaw/removeRaw | 待办键已加相同随机前缀；清除调用不会触碰旧键 |
| utils/ai.js:76,85-94,121-145 | 独立 KEY_STORAGE | 同步读取、保存、删除；删除失败时仅枚举键确认该完整键是否缺失 | 密钥键已加相同随机前缀；全清前的读取亦走该键 |
| app.js:51-75 | 启动入口 | cleanPreviousRun 后恢复清空日志并加载主库；若发现新设备标识，可能首次写主库与偏好 | 启动副作用所用业务键来自前述前缀常量；打开后必须先拍摄运行时快照再准备测试数据 |
| utils/work-files.js:4-15,19-45 | USER_DATA_PATH + 临时副本专属目录前缀 | 创建工作目录、分配文件路径、清理文件、启动时只枚举自身目录 | 新副本已将固定目录名替换为随机前缀目录，降低同 AppID 工作文件冲突 |
| utils/kit-img.js:194-212；pages/todo/export.js:221-254 | workFiles.reserve() | 图像压缩导出和待办 JSON 导出；成功/失败后经 release() 清理 | 实际文件落点来自专属工作目录 |
| pages/add/index.js:907；pages/ledger/capture.js:686 | 图像临时路径 | readFile 读取照片供识别，未发现写文件路径 | 只读临时文件；不构成本次持久写入口 |

## 运行时门槛与下一步

打开前 project_list 未列出新临时路径。CLI 帮助说明：目标路径尚无窗口时 open_project_window 打开包含模拟器的项目窗；若同一路径已有窗口则返回既有窗口 ID。因此下一步可以尝试打开新路径，但只有实际回传独立窗口标识后才继续。开窗后立即记录：项目绝对路径、窗口 ID、运行时 page stack/current page、基础库版本、编译/启动日志；并以只读证据确认旧 IDE 窗口仍显示原有未保存 123.45 表单且其页面栈未改变。任何同窗复用、旧窗口状态改变、项目路径与运行时上下文不符，都停止在 BLOCKED，三分支保持 NOT-RUN。

确认独立实例后，先通过新副本运行时读取六个隔离键的存在位与原值，安全保存快照并读回校验；不把原始值（尤其密钥）写进普通日志。之后才准备最小业务数据、实际通过真实入口触发三个系统弹窗分支，分别记录接受/取消动作后的确认回调、原记账页对象与金额 123.45、账目未新增断言及六键同对象新读。模拟器运行通过也不外推为真机或真实平台证据。

## 边界

本静态结果只证明当前副本的物理键/文件路径在代码层已分区；不能证明微信 IDE 同 AppID 存储后端的实际归属、系统弹窗回调已运行，亦不能替代本轮真实模拟器操作。历史 CR3/R2 证据保留，不因本记录变化。当前结束现场：无本席在途 CLI 任务、未打开新副本、旧 IDE 未操作、无模拟器数据变更。
