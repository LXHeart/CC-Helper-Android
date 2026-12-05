# AI 服务独立详情页实现记录

用户选择独立详情页，本次并发 2。设置首页已收敛为单行 AI 服务入口，详情提供 MiniMax 固定模型、显式连接检查、候选密钥验证后替换、二级移除确认、逐项能力状态、折叠隐私说明。

## 验证边界

- 检查只使用合成内容和虚拟操作声明，不执行工具、不访问聊天历史或业务数据。当前仅证明连接与操作调用格式，语音/图片/文档维持待验证。
- 打开页面零请求。真实模型复测、修改真实密钥、真实移除密钥未执行。
- 所有新测试使用离线替身。没有新增依赖或改动原生工程。
- 本轮所有改动未提交、未推送；此前聊天输入和单笔查询修复保持。

## 工程证据

- 定向回归 target-02：194 项通过，含设置全目录与连接检查。
- gate-01 完整 `npm run check` 通过：analyze 0、1,944 tests、令牌/对比度/裸色值守卫通过。源码清单 355 份 Dart 文件，见 gate-01/source-sha256.json。
- release-01 离线构建成功，APK 62,021,024 B，SHA-256 `d0c069279deef0d329874328eda520c1590b0d7576331b10901de4546927fa6b`。构建仍提示现有 workmanager_android 的 KGP 后续兼容提醒，本轮未升级依赖。
- 2026-12-05 18:07:19 以 `adb install -r` 同签名覆盖安装，签名 SHA-256 `0bd880b32c50e5bf768549144547c840c5153ba0bf8ffe5ef462ba6d4d5fea51`；firstInstallTime 仍为 2026-11-29 00:24:11，休眠超时仍为 2147483647。gate/release/最终源文件哈希一致。
- 日志与前态备份：`/tmp/cc-helper-ai-service-detail/`。
- 540 个保护文件哈希核对未变，见 protected-verification.json。

## 已关闭的复核问题

- controller 销毁不取消网络：销毁同步 cancel，迟到结果通过 generation 丢弃。
- 页面/弹窗直接卸载不取消：同步取消请求，延后 UI 通知；正常 pop 记录标记，退场 dispose 不误取消新请求。
- 成功提示残留：保存反馈仅表述保存成功，后续检查清旧反馈，连接状态独立展示。
- 保存失败误恢复旧 key 的可用性：SettingsController 写入返回真实 bool，仅成功时通知路由状态机。

## 初轮执行记录

- target-01 停在 fakeAsync 超时用例，已停止自有任务并修复测试等待方式；没有以该次执行当作通过。
- settings-01 两个窄屏用例点击了视口外按钮；改为实际滚动到可命中后操作，断言未删减。target-02 同用例通过。
- analyze-01 的缺失 import 与 lint 均已修复。

## 本轮代码范围

新增 `lib/ai/service_check.dart`、`lib/settings/ai_service_controller.dart`、`lib/settings/ai_service_page.dart`；设置首页只替换 AI 分组，SettingsController 保存/移除返回真实落盘结果。新增协议、控制器与页面测试，迁移旧设置测试中的入口、掩码、备份披露和生命周期断言。未减少原设置相关验证。

两席静态复核闭合已报问题；复核范围与限制记录在 `/tmp/cc-helper-ai-service-detail/review.json`。原生工程、依赖、其他聊天与业务代码未因本轮修改。

## 小米真机有限走查

| 检查 | 结果 | 截图 |
| --- | --- | --- |
| 首页单行 AI 服务入口与待检查摘要 | pass | 01-settings-home.png |
| 详情显示服务/固定模型/密钥已存但未检查 | pass | 02-ai-service-detail.png |
| 二级管理包含更换/移除，首页无危险操作 | pass | 03-key-management.png |
| 更换输入框为空、不回填旧密钥；取消返回 | pass | 04-key-editor-empty.png |
| 文字/操作待检查，语音/图片/文档待验证 | pass | 05-capabilities-privacy-collapsed.png |
| 隐私默认折叠，可展开完整备份说明 | pass | 06-privacy-expanded.png |

截图均位于 `/tmp/cc-helper-ai-service-detail/evidence/`，原始整屏已裁剪后删除。真机走查未按「检查连接」或「检查并保存」、未录音/上传附件、未改动或移除真实密钥、未创建业务记录。连接成功/失败及保存/移除行为通过离线测试验证，不将其写为真实服务验收。设备最终停在 AI 服务详情页首屏，无弹窗、无键盘。

独立读图复核已实际查看截图 01/02/03/04/06，未发现明显遮挡、溢出或层级问题；默认折叠由主控元素树与截图 05 留证，未冒称被该席复核。截图只证明可见界面，不证明真实网络成功。
