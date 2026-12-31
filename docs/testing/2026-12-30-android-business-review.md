# CC Helper Android 业务问题复核

2026-12-30 · 工作区基于 `ddb7c081`，包含开始前已有的未提交修改。按《CC-Helper-Android-优化清单-复核整合.xlsx》的「优化清单」工作表筛选维度为业务、证据状态为已确认的记录，共 9 项，P1 有 6 项，P2 有 3 项。原表未改动。

## 逐项验收

| 原表行 | 编号 | 优先级 | 改动及本地验证结果 | 回归测试 |
|---:|---|---|---|---|
| 10 | CC-0008 | P1 | 时间轴和详情分开展示处理计划与截止时间。将 14 点的计划移到 15 点后，18 点截止和待办提醒不变。首次安排不会额外开启日程提醒。 | [今日页](../../cc_helper_app/test/today/today_page_test.dart) |
| 11 | CC-0009 | P1 | 重复日程改期前说明影响整组、包含过去场次，且只核对了今天的空档。取消后场次与提醒不变，确认后整组时间和相对提醒一起调整。预估时长跨午夜时，两天的残段都保留冲突提示、隐藏快捷改期。23:30 开始且预估 30 分钟的完整场次仍可调整。 | [重复日程](../../cc_helper_app/test/today/today_page_test.dart) |
| 46 | CC-0266 | P1 | 修改订阅时保存历史规则，次日本地零点起按新规则出账。改金额、分类、扣款日后重启并倒序补账，旧账按到期日取原规则，已生成账单保留快照。 | [订阅历史](../../cc_helper_app/test/agent/subscription_history_test.dart) |
| 47 | CC-0267 | P1 | 预览和出账共用[同一套计算](../../cc_helper_app/lib/agent/subscription_billing_plan.dart)。同月改日、周转月及重复扫描均通过。编辑或排队期间跨日，第一次保存不写盘，保留输入并刷新预览，核对后再次保存。跨年用例中，12 月 31 日预览次年 1 月 1 日扣款，1 月 1 日保存时刷新为 1 月 2 日生效、2 月 1 日扣款。小屏能看到确认提示，重扫结果与新预览一致。 | [订阅编辑](../../cc_helper_app/test/data_center/ledger_budget_card_test.dart)、[排队跨日](../../cc_helper_app/test/agent/ledger_budget_commands_test.dart) |
| 50 | CC-0270 | P1 | 同月多段预算按日期列出，可按周期键或起止日单查。数据中心主行只显示覆盖今天的预算。12 月 25 日不在 1–10 日、11–20 日两段内，正序或倒序编辑都提示今天没有适用预算，显示本月支出 70 元，隐藏剩余金额。查看本月预算可见两段分别支出 10 元和 20 元。 | [预算查询](../../cc_helper_app/test/agent/ledger_budget_tools_test.dart)、[预算卡片](../../cc_helper_app/test/data_center/ledger_budget_card_test.dart) |
| 88 | CC-0248 | P1 | 采用现行物品页原型的迁移规则，已同步[对话工具需求](../android/requirements/agent-tools.md)。两入口都要求用户指定另一已有分类，确认件数和去向后一次提交。已处理、暂停提醒的物品一起迁移。确认范围变化时拒绝旧卡，重复确认只写一次。 | [对话与存储](../../cc_helper_app/test/data_center/category_migration_test.dart)、[页面](../../cc_helper_app/test/data_center/expiry_category_manage_test.dart) |
| 166 | CC-0212 | P2 | 周摘要按本地日历取下周一零点为结束边界。伦敦 2026 年 3 月 29 日和 10 月 25 日两次切换均计入周日最后一毫秒，排除下周一零点及之后的新增和完成记录。 | [周摘要](../../cc_helper_app/test/agent/weekly_summary_collector_test.dart) |
| 186 | CC-0263 | P2 | 过期待确认偏好再次以同一内容提出时，换用新卡并展示新有效期，仍需用户确认。旧卡操作无效。不同内容不能挤掉待确认项。 | [偏好存储](../../cc_helper_app/test/memory/preference_store_test.dart)、[对话卡片](../../cc_helper_app/test/chat/chat_preference_candidate_test.dart) |
| 198 | CC-0293 | P2 | 前两个本地自然日每天成功提交至少两组通知时，普通建议优先留在应用内。可改期时，比较首场开始时间和最后一个可用空档的起点，按较早者计算剩余时间。剩余 31 分钟时暂缓，30 分钟内可按原条件提醒。13:25 只剩 13:30–14:00 时，重复扫描只用一次普通额度，不能借用重要事项额度。到 13:30 旧入口失效，扫描撤回通知，应用内仍可查看冲突。 | [主动建议](../../cc_helper_app/test/outreach/scenes_test.dart) |

## 验证范围

- 本次修复覆盖复核发现的 3 处遗漏和 1 处关联显示问题，新增 9 个仓库回归用例。预算与订阅的显示和保存规则见[需求文档 §5](../android/requirements/ledger/p1-3-budget-subscription.md)。
- 在 `cc_helper_app` 下执行 `flutter test --no-pub -r expanded`，5,034 个测试通过。使用伦敦时区按编号串行复跑 44 个专项测试，全部通过。专项测试已包含在全量中。
- 在独立测试目录使用内存数据和模拟时钟复跑 7 个用例，全部通过。跨午夜订阅用例更新为先验证旧预览不写盘，再确认新预览并核对出账结果。其余用例沿用原断言。
- `dart analyze lib test` 无错误、无警告，115 条信息级提示与修复前一致。本次改动的 11 个 Dart 文件单独分析均无问题。`git diff --check` 通过。
- 通知测试验证本地排程和模拟提交，未在 Android 真机核验通知到达或响铃。历史规则从应用开始保存版本时起可追溯，旧版已经覆盖且未留快照的订阅规则无法还原。

在 `cc_helper_app` 目录下可按问题编号复跑。

```bash
TZ=Europe/London flutter test --no-pub -r expanded --concurrency=1 \
  --name 'CC-(0008|0009|0266|0267|0270|0248|0212|0263|0293)' \
  test/today/today_page_test.dart \
  test/agent/{expiry_category_delete_s11_7,confirm_gate_bypass,ledger_budget_commands,ledger_budget_tools,subscription_history,weekly_summary_collector}_test.dart \
  test/data_center/{category_migration,expiry_category_manage,ledger_budget_card}_test.dart \
  test/memory/{preference_store,personal_memory_page}_test.dart test/chat/chat_preference_candidate_test.dart \
  test/outreach/scenes_test.dart
```
