// ============================================================================
// data_center/data_center_page.dart —— 数据中心首页（**八模块入口**；P1-1 补日程，P1-4 再加睡眠）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/batch9-draft/01-analyst-requirements.md §9
//         （八类本地管理；首页八入口，AD-019 扩自旧四入口 · AUX-AC-20；P1-1 补日程，P1-4 再加睡眠）
//       + docs/design/design-spec.md §4.1（首页结构：按「物品 / 记账 / 待办 /
//         体重 / 笔记 / 习惯」排列，每行图标 40dp＋名称＋说明＋真实计数）
//
// 【口径】
//   · 行尾是**真实计数**；读取失败显示「读取失败」小字（**不造数**；
//     单域读取失败只该入口标失败，不阻塞其它域 AUX-AC-10）；
//   · 入口固定可达（对话里说「打开数据中心」→ 首页：纯本地识别、不进消息流；
//     胶囊输入栏 M7 起对话页无顶栏，原顶栏图标已移除）；结果卡片「查看」可深链到列表页。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
import 'data_center_widgets.dart';
import 'module_list_page.dart';
import 'ledger_budget_card.dart';

/// 数据中心首页。
class DataCenterPage extends ConsumerWidget {
  /// 构造首页。
  const DataCenterPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final counts = ref.watch(dataCenterCountsProvider);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const DataCenterAppBar(title: '数据中心'),
      body: SafeArea(
        child: counts.when(
          data: (DataCenterRead<DataCenterCounts> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                // ⚠️ **业务失败态** → 走共享助手（**先重读盘、后失效重算**；
                //   D-B3-01：重试必须真正触达磁盘）。
                onRetry: () => reloadStorageAndRefresh(ref, <ProviderOrFamily>[
                  dataCenterCountsProvider,
                ]),
              );
            }
            return _buildEntries(context, tokens, read.value!);
          },
          loading: () => const DataCenterSkeleton(rows: 6),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '数据中心读取失败',
            // ⚠️ **框架级异常**（非业务失败态）→ 保持**纯 invalidate**（不重读盘）。
            onRetry: () => ref.invalidate(dataCenterCountsProvider),
          ),
        ),
      ),
    );
  }

  Widget _buildEntries(
    BuildContext context,
    AppTokenSet tokens,
    DataCenterCounts counts,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DataCenterCard(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '本机记录',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: tokens.color('text'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '列表、详情、筛选、统计与表单。删除前明确确认。',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.65,
                      color: tokens.color('text'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final module in DataCenterModule.values) ...[
            if (module.index > 0)
              Container(
                key: Key('dc-entry-divider-${module.name}'),
                height: 1,
                color: tokens.color('line'),
              ),
            _buildEntry(context, tokens, module, counts.of(module)),
          ],
          ListTile(
            key: const Key('dc-budget-entry'),
            title: const Text('预算与订阅'),
            onTap: () => openBudgetPage(context),
          ),
        ],
      ),
    );
  }

  Widget _buildEntry(
    BuildContext context,
    AppTokenSet tokens,
    DataCenterModule module,
    ModuleCount count,
  ) {
    return InkWell(
      onTap: () => Navigator.of(context).push(
        IslandRoute<void>(
          builder: (BuildContext context) => ModuleListPage(module: module),
        ),
      ),
      child: Container(
        key: Key('dc-entry-row-${module.name}'),
        constraints: const BoxConstraints(minHeight: 66),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: <Widget>[
            Container(
              key: Key('dc-entry-icon-${module.name}'),
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: tokens.color('block'),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: LineIcon(
                  module.iconKey,
                  size: 16,
                  color: tokens.color('green'),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sp3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    module.entryTitle,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: AppFontScale.rowTitle.lineHeight,
                      color: tokens.color('text'),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    module.subtitle,
                    style: TextStyle(fontSize: 11, color: tokens.color('sub')),
                  ),
                ],
              ),
            ),
            if (count.failed)
              Text(
                '读取失败',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('danger'),
                ),
              )
            else if (count.count != null)
              Text(
                '${count.count}',
                style: TextStyle(fontSize: 11, color: tokens.color('sub')),
              ),
            const SizedBox(width: 2),
            LineIcon('chev', size: 14, color: tokens.color('faint')),
          ],
        ),
      ),
    );
  }
}
