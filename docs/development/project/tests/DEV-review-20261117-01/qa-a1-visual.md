# DEV-review-20261117-01 A1 视觉与原生状态检查

QA「测得全」，2026-11-17 Asia/Shanghai。生产基线 `b5b7fb4d236f6c3b5d995d6634c9f627a96caaf5cec50f3b90129e98ccfe9884`；本轮没有WXML/WXSS/i18n改动。设计源实读 `docs/requirements/project/prototypes/design-direction.md` / `design-tokens.md` 2026-11-06-3；原型 `prototype/index.html` 的 project-overview* 锚按需静态读取（约3359行）。未获取同状态/同数据/同尺寸原型画面，故不作完整原型视觉还原通过。

环境：微信IDE SDK3.18.0，逻辑375×721，官方截图608×1316。QA通过view_image实际读下表6张实现图；图片文件存在未被当作目视完成。原生交互和数据恢复见qa-a1-record.md/native.log。

| view / TC | 状态与实际图 | 可见判断 | 状态 / 边界 |
|---|---|---|---|
| project-overview / TC010 | `qa-a1-native-error.png` | 标题“数据读取失败”、解释、重试按钮可见；错误态未渲染为空库；文字未见横向溢出 | 实现局部PASS；全局错误原型成对画面NOT-RUN |
| project-overview* / TC010 | `qa-a1-native-recovered.png` | 实点重试后错误卡消失，页头/快捷/物品/记账及双紧凑卡回归；顺序符合设计方向 | 实现局部PASS；底部需要滚动，本图不证明全页/小屏/键盘状态 |
| categories / TC009 | `qa-a1-native-category-duplicate.png` | 仅1个QA分类；重复名仍在输入框，取消/确定可见，无新增重复行或文字遮挡 | 实现局部PASS；合成fixture，非完整分类视觉验收 |
| mp-todo-list / TC004 | `qa-a1-native-todo-undo.png` | B撤销后回今日未完成段，固定新增按钮可见；A与子条状态另外以运行时新读核验 | 实现局部PASS；截图不能单独证明A/子条持久化 |
| mp-ledger-entry-detail / TC002 | `qa-a1-native-ledger-modal.png` | 实tap删除后平台确认框、取消/确定均可见，背后123.00元合成账目 | 入口展示PASS，实际确认/取消BLOCKED（CUA -3811） |
| project-overview / 收尾 | `qa-a1-native-restored.png` | 原始总览恢复，未确认框已由reLaunch关闭，没有覆盖页面的弹窗 | 恢复现场PASS；数据等价依据另见native.log |

原型同状态对照为NOT-RUN；当前只有规范/原型锚静态比对和实现截图实际目视。颜色精确值、44px实测、390/窄屏、读屏和输入法遮挡未复核，不冒充PASS。沿无样式变更的有限影响面，已实看错误/恢复和受测业务状态；完整视觉配对由后续实际原型画面补齐。无需因本记录重做全项目设计。
