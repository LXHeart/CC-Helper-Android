# 个人记忆与今天页组件渲染记录

- 2026-12-05，Flutter 组件渲染，390 × 844 px，像素比 1；两页均含浅色与深色，共四张。
- 数据为脚本构造的两条假记录：鞋码（已启用 AI）、饮食偏好（仅本机）。没有读取手机或用户数据，没有发送模型请求。
- 字体从本机 `Hiragino Sans GB.ttc` 加载；截图夹具显式指定字体以替换 Flutter 测试默认 Ahem，保留生产令牌、字号和布局。字体呈现不代表 Android 设备上的最终字体。
- 已查看四张 PNG：标题、正文、来源、时间、启用开关、编辑/忘记、今日原因和隐私说明可见，无方块字、无裁切和溢出告警。记忆页已按主控修订去除卡片描边并采用 r-xl。
- 组件交互四项通过：新增→启用→编辑→停用→忘记取消/确认；坏档不可覆盖；保存失败保留输入；深色长文及键盘状态。
- 复跑：在 `cc_helper_app/` 执行 `flutter test --no-pub --concurrency=1 tool/personal_memory_capture_test.dart`。非 macOS 可用 `--dart-define=CAPTURE_FONT=/absolute/path/to/cjk-font.ttf` 指定本机中文字体。
- 今天页使用脚本构造的本机待办「领取快递」、临期物品「鲜牛奶」、习惯「阅读 20 分钟」；经现有仓储落入内存存储后由正式 TodayPage 投影。每条均显示出现原因与来源日期，已加载 Material 图标字体。
- 图片：`personal-memory-light.png`、`personal-memory-dark.png`、`today-light.png`、`today-dark.png`。仅为组件证据，不构成真机验收。
- 非默认 Flutter 安装路径可用 `--dart-define=CAPTURE_ICONS=/absolute/path/MaterialIcons-Regular.otf` 指定本机 SDK 图标字体。
