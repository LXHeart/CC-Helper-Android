# PROJECT-UX-01 独立QA派发准备

仅主理人实际派发时执行。DEV-review-20261117-01，N2（root+1 QA）、禁止再委派。project_root=/Users/LXH/claude/CC Helper；package_root=/Users/LXH/.codex/skills/fused-mp-dev-team。你不是唯一工作者，保留他方修改和既有index，不提交/push/reset/stash；生产源码只读，证据写qa-ux-*，必要测试迁移先给依据，不能为取图改生产。

输入qa-project-bugs.md BUG017/018、UX-A04/A21/DoD38、mini-ux-receipt/visual/incremental.patch/source-baseline与evidence-index。生产36=0abc14af62bdfb494562d37f642a04a7b6c86cde2c0e911e72940b25c85936b8，实际派发时核验；执行工具清单以最新QA段输出为准。源码4文件最小增量已完成；独立QA不能仅复制作者PASS。已冻结作者5图可原件读取采信其可见范围，但至少实际核当前运行包相关状态/属性/交互，说明新跑和引用身份。

固定结果及适用方法：
1. 真实选择合成图片→压缩成功，从结果image实际元素读取非空有意义名称和img role，确保是本次resultPath。属性正确不称真实读屏通过。
2. 格数组/间距组各导出中：直接父容器提示可见，按钮仍44px/选中语义，禁用点击不改值。以相册边界可控挂起稳定观察，保持真实页面点击/Canvas管线。无需重新验证B-02全部像素工程。
3. 覆盖一次正常完成和一次普通失败后的提示移除/控件恢复，实际点击证明重新可调；不必每组穷举权限/全成全败，既有共享逻辑结果有据引用。
4. 实读新状态截图与适用既有原型，原型无忙态可按UX条款判断新增提示，不造对应原型，不称完整像素还原；已知流式/吸底/快捷目标差异仍保留。

GUI由主理人实际授予唯一QA；取得前先核版本/登录/实际工程/当前页/是否有pending。CLI=/usr/local/bin/wechatide -c Codex、skill0.3.11、SDK3.18.0、实际工程miniprogram，AppID不改。上一mini已恢复两wx/删除自有usr源/probe，overview单页无loadError/pending，历史equal/loginExpiredfalse需当前复核。采用官方CLI文档现有入口、args-file小payload，工具500先查副作用；不反复同条件CUA捕捉或空字符串input错误。无真实相册/权限操作需求，替身仅外部选择/保存callback，用户真实存储与密钥不触碰。

自然出口：逐BUG/AC结果和方法限制、原静态反例与新运行证据、截图实际查看记录、冻结manifest/索引；恢复自己改写的wx引用、删除自有输入/probe、回稳定页面、确认无pending/自有进程并释放GUI，停止写入。全部代码无新增改变时不额外重跑全套测试或像素工程。之后交三审/裁定，QA不自行宣称BUG全链关闭。
