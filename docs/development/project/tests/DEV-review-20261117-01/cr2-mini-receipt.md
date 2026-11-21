# CR-FIX-02 · 记一次体重 · 小程序开发回执

2026-11-18，cycle-id `DEV-review-20261117-01`，修改单 `CR-FIX-02`，关联 `AD018`、`T-weight-001`、`BUG-review-019` 和 `BUG-review-020`。两项修复已完成并通过作者在隔离开发者工具中的自查 IS_PASS。两项交 QA 回归和原维度 T 复核，待其独立判定。

| 修改单 | 已修行为 | 作者证据 |
| --- | --- | --- |
| BUG-review-019 | 选单位时恰有一行显示勾选，其可访问名称带“当前选中”。空表单依次切到斤、磅、公斤，弹层随选择关闭，再打开反映最新单位。 | [公斤](cr2-mini-ide-unit-kg.png) · [斤](cr2-mini-ide-unit-jin.png) · [磅](cr2-mini-ide-unit-lb.png) |
| BUG-review-020 | 在总览点记体重，大数值显示“输入体重”。下方常显三列四行的 12 个自绘键及保存。逐键实点 0–9、`.`、删除，首个小数点得到 `0.`，`67.5` 后再点小数点提示并保持原值。退格后重输，备注输入后仍可改数、保存。 | [空表单](cr2-mini-ide-form.png) · [重复小数提示](cr2-mini-ide-duplicate.png) · [备注与键盘](cr2-mini-ide-note.png) |

生产文件共四个。`miniprogram/pages/weight/add.js` 处理按键、校验、固定区实测高度与备注软键盘高度，复用原有换算与保存逻辑。`miniprogram/pages/weight/add.wxml` 将数字输入改为按键和读数，绑定选中标记及标签。`miniprogram/pages/weight/add.wxss` 设置可换行的三列按键、平台安全区、禁用虚线和单位选中态。`miniprogram/i18n/weight-data.js` 补充占位、长度提示与可访问文案。接口、存储模型、网络调用和业务权限无新增，契约疑问为空。

前一轮 mini 基线为 `0bdb3d36afaf78e2e4c8217e99bb6f20ac8b785aa969ec29e1a4076c615697f8`。本轮四文件输入聚合为 `9a1c8c6a16d1e91e6fd06f97d027e535e3c6fe55fa81177bc71d531013405d6d`，修后为 `8d7fa38f641749f73de52fdde16332d32be4abb891cde926074b4472bb2613ad`。已验证工作区、隔离工程对应四文件和主理人六闸基线中的逐文件哈希一致。[输入摘要](cr2-mini-before-sha256.txt) · [修复清单及哈希](cr2-mini-source-baseline.json) · [六闸基线校验](cr2-gates-02/verify-after.json)

Node v22.22.3 定向执行 `node --test miniprogram/tests/review-a3-{02-intent,lifecycle}.test.js miniprogram/tests/t-weight-001-pages.test.js miniprogram/tests/review-a2-pages.test.js`，89/89 通过。首轮小程序守卫检出了 CSS `gap`、未登记背景色和禁用按键缺非颜色提示三项。改用 flex 换行与外边距、设计令牌 `surface-sunken` 的登记色、禁用态加粗虚线后，`node tools/minicheck.js` 退出 0。主理人 `cr2-gates-02` 的 01 npm（992/992）、02 全部自检、03 DoD、04 小程序守卫、05 变异锚点预检（661 条，死锚点 0）、06 专项（28 项）均退出 0。[定向测试](cr2-mini-weight-node.log) · [首轮守卫](cr2-gates-01/04-mini.log) · [修后作者守卫](cr2-mini-guard.log) · [六闸输出](cr2-gates-02/)

开发者工具使用独占隔离工程、wechatide v0.3.11、基础库 3.18.0。真实总览 `.q-weight` 进入表单，再以模板选择器逐个点按。375 × 721 CSS px 的内容视口内，12 键各约 111.47 × 44 px，四行三列无重叠。保存键 228 × 56 px，底边 y=654。备注展开并滚动后，输入框 y=227–271，固定区从 y=392 起；返回数字区改值未丢备注。真实点保存后，比隔离主库原值多 1 条，读回 `67500` 克、`kg` 和输入备注，路由回到 `pages/weight/index`。[步骤与断言](cr2-mini-ide.py) · [实际操作与读回记录](cr2-mini-ide-events.jsonl)

已实际对照原型及实现截图。修复后的三列键、数值占位、退格、唯一勾选与原型同态。实现保留既有日期快捷项和取消按钮，原型与模拟器导出图的尺寸不同。模拟器可实测滚动、备注输入及底栏同显，这次自动化输入时系统键盘高度回报 0。真机文字输入法弹出时的避让、系统读屏播报、其他机型热区尚未实测；已在三种单位读取到选中行唯一的动态 `aria-label`。[原型表单](cr1-qa-proto-form.png) · [原型弹层](cr1-qa-proto-unit.png)

主理人已使用本轮脚本还原隔离主键，逐字相等。refresh 后一次 reLaunch 超时，随后只读确认总览单页，backup、checkpoint、maintenance、loadError、busy、probe 均为 false，模拟器操作权已交还。[交还现场](cr2-root-gui-release.json)
