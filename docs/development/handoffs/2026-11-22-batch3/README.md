# 批 3 关账 · 设置页 + 只读数据中心 + persona 文案轮（2026-11-22）

> 派发：`DISPATCH-brief.md`（client-aux-b3）；走查与缺陷记录：`docs/testing/cycles/2026-11-22-batch3/README.md`。
> 恢复入口：`docs/android/WORKING-CONTEXT.md`。

## 一、交付物（本批合入）

- **设置页八分组**：`lib/settings/`（models/key_store/store/controller/widgets/page + data_ops +
  notification_permission）；密钥=本机单文件（`shelf-life-manager-v1_ai_key.json`，平铺 `<key>.json`），
  掩码展示、强确认清除、备份排除说明文案（AF-3 口径）。
- **只读数据中心**：`lib/data_center/`（models/controller/widgets/page + module_list/detail）；
  四模块计数（失败不造数）、账目三件套筛选、20/页分页、只读详情、坏档三态、深链回对话预填草稿。
- **路由与入口**：`lib/app.dart`（`/settings`、`/data-center`）；`lib/chat/chat_page.dart`
  G-02 冷启动定位 + 卡片「查看」深链；删除 `lib/chat/placeholder_pages.dart`。
- **persona 文案轮**：`lib/chat/prompts.dart`（ChatCopy 唯一一份，含「查到期」超承诺修正 +
  OV-2/OV-3 审计表）。
- **测试**：settings 14 + data_center 7 + chat_cold_start 2 + chat_key_startup 2（D-B3-03）+
  settings_dialog 1（D-B3-02）→ 全套 234 绿，analyze 0。

## 二、主理人裁定清单（批 3 回传七项 + 走查新增）

| # | 事项 | 裁定 |
| --- | --- | --- |
| 1 | `lib/ai/prompts.dart` 五个死界面常量 | **主理人已删**（披露注释留档） |
| 2 | AF-3 备份排除路径（`keys/` 目录 vs 实际平铺文件） | **主理人已修**：两份 XML 按 `app_flutter/shelf-life-manager-v1_ai_key.json` 排除；development-plan §1.2 笔误同步 |
| 3 | app.dart 嵌套 ProviderScope 覆盖密钥口 | **原裁定「保留」被走查推翻**（D-B3-03）：覆盖对 connectivityProvider 不可见 → 已改**根层覆盖**（main.dart），嵌套 scope 删除 |
| 4 | `data_ops.dart`（导出/清空） | **批 7 移交**（备份导出+清空批），文件随批 3 合入不启用入口之外逻辑 |
| 5 | AUX-AC-05/06/07/14 测试缺口 | **批 7 补**（超出批 3 AC 范围的溢出项） |
| 6 | Riverpod 3 「provider 异常自动重试（≤10×）」坑 | **已记档**：席位新增 provider 一律返回失败结果不抛；批 4/6/7 派发简报必带 |
| 7 | 密钥走查安全口径 | 哑密钥代替真实 key（横幅只看配置态）；真实 key 仅 `--dart-define` 通道（PE-5/OV-7） |
| 8（新） | D-B3-01 重试不重读盘（P2） | **转交存储层裁定**（批 4 前）：`StorageSession.load()` 缓存态短路；需守卫式 reload（走写队列串行化）方案 |
| 9（新） | P3 观察项 | 筛选空态标题欠精确（`module_list_page.dart:512`）；AppBar 悬浮条带吞点窄区（批 4 主题轮评估滚动安全边距） |
| 10（新） | D-B3-04 体重计数 8 vs 列表 7 行（L2 补验发现，P2） | **批 4 走查首项设备复跑归因**：计数/列表/渲染三口静态分析无丢行路径；一致即关闭，不一致并入 D-B3-01 裁定（同 StorageSession 缓存域）。见 cycle README §二 |
| 11（新） | L2 人眼级补验（2026-11-23 designer 席位） | 原型 9 图 **9/9 pass**（dark-04 过渡时机 fail 已稳态重截消除，WALKTHROUGH-RECORD §6）；批 3 走查 13 图 **11 pass / 2 fail→D-B3-04/D-B3-05 裁定**；新增 4 条 P3（详情按钮白块/横幅回归气泡截半/两个全部月份/体重图标色族）+ 2 项 L2 证据缺口（隐私与关于组、显示单位初始值，批 4 补拍） |

## 三、设备走查结论

**全项通过**（13 项明细与证据见 cycle README §一）；缺陷 D-B3-02/D-B3-03 修复后设备复验通过；
D-B3-01 转交未修（如实记录）。**L2 人眼级复核 2026-11-23 补做**（designer 席位）：11 pass /
2 fail → 裁定 D-B3-04（P2 待复跑）/ D-B3-05（P3 批 4 修），明细见 cycle README §一/§二。
设备终态：密钥已清除（干净未配置态），种子数据保留。

## 四、批 4 交接要点

1. **深色三档**（主题轮）：`AppThemeModeNotifier`（app.dart）批 1 骨架仍在——批 4 落
   「即时切换+重启保持+platformBrightness 实时响应」，默认值改「跟随系统」；设置页「显示」组
   的主题行已渲染（值联动待接）。
2. 深色 token 体系按 design-spec 走 `AppTokens.dark`（已注册 `darkTheme`）。
3. 带上裁定 #6（Riverpod 3 重试坑）与 #9（AppBar 吞点滚动边距评估）。
4. 批 4 前主理人先派 D-B3-01 存储层裁定。
5. **走查清单新增**（L2 补验派生）：首项复跑 D-B3-04（数据中心计数→体重列表行数一致性）；
   补拍两图（隐私与关于组、显示单位=公斤初始值）；修 D-B3-05（跨组操作提示位置）时注意
   主题行提示同路径（`settings_page.dart:542`）。
