# 视觉判定回传存档：smoke 轮 visual-smoke-01（2026-11-15）

- 作者：视觉判定员「看得清」（fused-mp-test-visual-judge）；保存者：③主理人「验得真」（原样落盘，未改写专业结论）
- 读图通道：Read 工具宿主原生图片输入（PNG 直读）；通道核验=**通过**（样例项 smoke-vis-channel-sample 按已知内容判 pass）
- 批量：8 项（≤8 上限内）；送判截图=screenshots/smoke/ 各 case attempt-1

## 原始回传（8 行 JSON，一字未改）

{"caseId":"smoke-vis-channel-sample","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/smoke/project-001/attempt-1/01-cold-start-overview.png","verdict":"pass","evidence":"读图通道可用：图中顶部导航栏居中标题文字为「今日总览」；其下页头大标题同为「今日总览」，页头日期行文字为「11月15日 · 星期日」，含「11月15日」，与判据一致。"}
{"caseId":"project-002-D-title-style","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/smoke/project-002/attempt-1/02-drawer-open-title-style.png","verdict":"pass","evidence":"抽屉顶部标题「全部模块」字形笔画存在明显粗细对比、横竖收笔带衬线顿角（宋体类观感），字重为加粗，字号明显大于抽屉内模块行名（如「保质期管家」「记账」，行名为黑体观感），标题与行名高度差清晰可辨。"}
{"caseId":"project-002-A-drawer-structure","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/smoke/project-002/attempt-1/01-drawer-open.png","verdict":"pass","evidence":"左侧白色抽屉面板自导航栏下方一直延伸至屏幕底部安全区（全高）；右侧区域为半透明灰色遮罩，被压暗的底层内容仍可见（圆角图标、「记体重」字样与卡片轮廓）。抽屉内自上而下五行模块名称依次为：保质期管家、记账、待办、瘦了么、百宝箱，顺序与判据一致。"}
{"caseId":"kit-001-directory-grid","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/smoke/kit-001/attempt-1/01-kit-directory.png","verdict":"fail","evidence":"顶部有搜索框（占位符「搜工具，如：压缩 / 换算 / 切图」）与分类 chips（全部/图片/拼图/计算/其他，「全部」为深紫填充选中态）；「推荐」下方为一行三张横向卡片（图片压缩、尺寸格式、加水印），但其下工具清单为单列整宽卡片纵向列表（图片压缩、尺寸格式、加水印、九宫格切图、长图拼接、单位换算，底部「日期间隔」被屏幕边缘截断），未见网格陈列的工具清单；且截图可见范围内未出现「JSON 格式化」与「农历干支」条目。","issues":["判据要求可见的「JSON 格式化」「农历干支」在本图视口内不存在，可能位于未截取的下方滚动区域，建议补充整页/滚动截图后复核","「网格卡片」仅出现在「推荐」横向卡片行，主目录为单列列表；是否算网格陈列需产品侧确认口径"]}
{"caseId":"project-012-overview-render","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/smoke/project-012/attempt-1/03-overview-after-save-restart.png","verdict":"pass","evidence":"页面完整渲染：顶部导航标题「今日总览」；页头区含大标题「今日总览」、日期「11月15日 · 星期日」与「模块」按钮；「快捷记录」区四个入口图标（记物品、记一笔、加待办、待体重）齐全；模块卡区含「物品概况」（1 件已过期/2 件即将到期/5 件管理中/查看物品→）、「今日记账」（今日支出 ¥38.50、今日收入 ¥0.00、今日 1 笔）、「待办」与「瘦了么」双卡（0 项/67.5 公斤）。无白屏、无大面积错位、无缺失控件。"}
{"caseId":"expiry-001-add-page-fab","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/smoke/expiry-001/attempt-1/01-after-fab-add-page.png","verdict":"fail","evidence":"导航栏标题「添加物品」可见，页面为录入表单（物品分类：化妆品/食品/药品/E2ET-自定义类/+添加分类；基础信息：物品名称、按生产日期/按开封日期/直填到期日、生产日期、保质期年/月/天；「说一句话」「拍一张包装」卡片）。但截图底部区域为「拍一张包装」整宽卡片（相机图标+文字），画面内自上而下任何位置均未见圆形「＋」悬浮主按钮，与判据「底部有圆形『＋』主按钮」不符。","issues":["本图为页面顶部视口，若圆形按钮设计为随滚动出现，需补充滚到底部的截图复核"]}
{"caseId":"todo-001-yearly-badge","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/smoke/todo-001/attempt-1/04-yearly-repeat.png","verdict":"pass","evidence":"分段控件中「以后」为选中态（下方紫色下划线），其下分组标题行「以后 (4)」，列出条目：E2ET 待办一（11月20日）、E2ET 待办三（12月31日，右侧带「每年」徽标文字）、E2ET-以后待办（12月31日）、E2ET-每年待办（12月31日，带「每年」徽标文字）。分段下确有条目，且条目带「每年」徽标文字，符合判据。"}
{"caseId":"weight-001-list-groups","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/smoke/weight-001/attempt-1/02-weight-list-groups.png","verdict":"pass","evidence":"「记录」页按日期分组，分组标题行自上而下为「今天」「昨天」「11月10日」；「今天」分组内含三条体重条目（68 公斤（136 斤）05:37、67.5 公斤（135 斤）05:37、67.5 公斤（135 斤）02:28 并带备注「E2ET 体重一」），「昨天」分组一条 70 公斤（140 斤），「11月10日」分组一条 68 公斤（136 斤）备注「E2ET 体重二」，底部显示「没有更多了」。"}

## 主理人处置注记（不改写上列专业结论）

1. 6 pass / 2 fail。两个 fail 经核对均属**主理人拟判据与截图实际内容不符**，非产品缺陷，且对应 TC 的必需断言（kit-001 A~E、expiry-001 A~E）均已由 DOM/存储实测 PASS，不影响五态：
   - kit-001-directory-grid：判据误写「网格卡片陈列+可见 JSON/农历」（实际布局=推荐横排 3 卡+单列整宽清单，JSON/农历在首屏下方滚动区，DOM 实测 29 项/搜索命中均在案）。留档不改判；若需视觉复核目录整页，后续配合轮补滚动截图再送判。
   - expiry-001-add-page-fab：判据误把首页底栏「＋」写到添加页截图上（fab 属 home 页，expiry-001-A 已由 XPath 实测 tap 通过）。
2. 教训登记：视觉判据必须与送判截图的实际页面/视口一致，引用 TC 断言原文而非主理人转述改写。
3. project-002-D（F17 抽屉标题衬线/加粗/字号）视觉判定 pass，与 smoke 席运行时计算样式读数（20px/700/衬线栈/rgb(41,37,31)）互为独立佐证。
