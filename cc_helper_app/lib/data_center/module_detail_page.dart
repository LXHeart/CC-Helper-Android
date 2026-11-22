// ============================================================================
// data_center/module_detail_page.dart —— 四模块详情页（**只读**）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §3（详情含完整字段；AUX-AC-09：
//         完整字段可见、页内无编辑按钮、有引导回对话修改的入口）
//       + docs/design/design-spec.md §4.3（详情页统一模式：字段行列表 /
//         模块特有字段 / 页脚固定引导 / 页内无任何编辑删除新增按钮）
//
// 【纪律】
//   · **只读**：页内**没有**编辑 / 删除 / 新增按钮；
//   · **完整字段可见**：记错的分类也照实显示（AUX-AC-09）；
//   · 唯一动作=页脚固定条「到对话中修改这条」→ **只填输入框，不自动发送**。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../agent/domain_models.dart';
import '../agent/expiry_rules.dart';
import '../agent/tools/ledger_tools.dart';
import '../core_logic/core/core.dart';
import '../core_logic/weight/weight.dart';
import '../tokens/app_tokens.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
import 'data_center_widgets.dart';

/// 模块详情页。
class ModuleDetailPage extends ConsumerWidget {
  /// 构造详情页。
  const ModuleDetailPage({super.key, required this.module, required this.id});

  /// 所属模块。
  final DataCenterModule module;

  /// 业务 id。
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: DataCenterAppBar(title: module.detailTitle),
      body: SafeArea(
        child: _buildBody(context, ref, tokens),
      ),
    );
  }

  /// 主体（**按模块取详情**）。
  Widget _buildBody(BuildContext context, WidgetRef ref, AppTokenSet tokens) {
    switch (module) {
      case DataCenterModule.expiry:
        final async = ref.watch(expiryListProvider);
        return async.when(
          data: (DataCenterRead<ExpiryListData> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(
                  ref,
                  <ProviderOrFamily>[expiryListProvider],
                ),
              );
            }
            final record = _findExpiry(read.value!.records, id);
            return _buildDetail(context, ref, tokens, record == null ? null : _expiryDetail(record));
          },
          loading: () => const DataCenterSkeleton(rows: 5),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '物品读取失败',
            onRetry: () => ref.invalidate(expiryListProvider),
          ),
        );
      case DataCenterModule.ledger:
        final async = ref.watch(ledgerListProvider);
        return async.when(
          data: (DataCenterRead<LedgerListData> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(
                  ref,
                  <ProviderOrFamily>[ledgerListProvider],
                ),
              );
            }
            final record = _findLedger(read.value!.records, id);
            return _buildDetail(context, ref, tokens, record == null ? null : _ledgerDetail(record));
          },
          loading: () => const DataCenterSkeleton(rows: 5),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '账目读取失败',
            onRetry: () => ref.invalidate(ledgerListProvider),
          ),
        );
      case DataCenterModule.todo:
        final async = ref.watch(todoListProvider);
        return async.when(
          data: (DataCenterRead<List<TodoRecord>> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(
                  ref,
                  <ProviderOrFamily>[todoListProvider],
                ),
              );
            }
            final record = _findTodo(read.value!, id);
            return _buildDetail(context, ref, tokens, record == null ? null : _todoDetail(record));
          },
          loading: () => const DataCenterSkeleton(rows: 5),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '待办读取失败',
            onRetry: () => ref.invalidate(todoListProvider),
          ),
        );
      case DataCenterModule.weight:
        final async = ref.watch(weightListProvider);
        return async.when(
          data: (DataCenterRead<WeightListData> read) {
            if (read.failed) {
              return DataCenterErrorState(
                message: read.error!,
                onRetry: () => reloadStorageAndRefresh(
                  ref,
                  <ProviderOrFamily>[weightListProvider],
                ),
              );
            }
            final data = read.value!;
            final record = _findWeight(data.entries, id);
            if (record == null) return _buildDetail(context, ref, tokens, null);
            return _buildDetail(context, ref, tokens, _weightDetail(record, data.unit));
          },
          loading: () => const DataCenterSkeleton(rows: 5),
          error: (Object error, StackTrace stack) => DataCenterErrorState(
            message: '体重记录读取失败',
            onRetry: () => ref.invalidate(weightListProvider),
          ),
        );
    }
  }

  /// 详情内容 + 页脚固定引导。
  Widget _buildDetail(
    BuildContext context,
    WidgetRef ref,
    AppTokenSet tokens,
    DataCenterDetail? detail,
  ) {
    if (detail == null) {
      return DataCenterErrorState(
        message: '这条记录已经不在了',
        onRetry: () => Navigator.of(context).maybePop(),
      );
    }
    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sp4,
              AppSpacing.sp4,
              AppSpacing.sp4,
              AppSpacing.sp8,
            ),
            children: <Widget>[
              Text(
                detail.title,
                style: TextStyle(
                  fontSize: AppFontScale.h3.size,
                  fontWeight: AppFontScale.h3.weight,
                  color: tokens.color('text'),
                ),
              ),
              if (detail.statusLabel != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sp2),
                _StatusPill(label: detail.statusLabel!, danger: detail.danger),
              ],
              const SizedBox(height: AppSpacing.sp3),
              Container(height: 1, color: tokens.color('line-2')),
              for (final DataCenterField field in detail.fields)
                DataCenterFieldTile(field: field),
            ],
          ),
        ),
        _footer(context, ref, tokens, detail),
      ],
    );
  }

  /// 页脚固定条（**唯一动作**：到对话中修改这条）。
  Widget _footer(
    BuildContext context,
    WidgetRef ref,
    AppTokenSet tokens,
    DataCenterDetail detail,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: tokens.color('surface'),
        border: Border(top: BorderSide(color: tokens.color('line'))),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp4,
      ),
      child: SizedBox(
        height: 44,
        child: OutlinedButton(
          onPressed: () {
            final draft = detail.guideDraft;
            if (draft == null) return;
            backToChatWithDraft(context, ref, draft);
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: tokens.color('primary-deep'),
            side: BorderSide(color: tokens.color('line-btn')),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(tokens.radius('r-pill'))),
          ),
          child: const Text(
            '到对话中修改这条',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }

  // ── 字段组装 ──────────────────────────────────────────────────────────

  /// 物品详情。
  DataCenterDetail _expiryDetail(ExpiryRecord record) {
    final today = coreToday();
    final threshold = _threshold();
    final status = statusOf(record, today, threshold);
    final days = remainingDaysOf(record, today);
    final expiryDate = effectiveExpiryDate(record);
    return DataCenterDetail(
      module: DataCenterModule.expiry,
      title: record.name,
      statusLabel: expiryStatusLabel(status),
      danger: status == ExpiryStatus.expired,
      guideDraft: DataCenterModule.expiry.guideDraft(record.name),
      fields: <DataCenterField>[
        DataCenterField(label: '分类', value: record.categoryName),
        DataCenterField(label: '状态', value: expiryStatusLabel(status)),
        DataCenterField(label: '剩余天数', value: remainingDaysLabel(days)),
        DataCenterField(label: '到期日', value: expiryDate ?? '未填到期日'),
        DataCenterField(label: '生产日期', value: record.productionDate ?? '未填'),
        DataCenterField(
          label: '保质期',
          value: record.shelfLifeValue == null
              ? '未填'
              : '${record.shelfLifeValue} ${_shelfUnitLabel(record.shelfLifeUnit)}',
        ),
        DataCenterField(label: '开封日期', value: record.openDate ?? '未开封'),
        DataCenterField(
          label: '开封后期限',
          value: record.openLifeValue == null
              ? '未填'
              : '${record.openLifeValue} ${_shelfUnitLabel(record.openLifeUnit)}',
        ),
        DataCenterField(label: '直填到期日', value: record.directExpiryDate ?? '未填'),
        DataCenterField(label: '先别提醒于', value: record.ackAt ?? '未静默'),
        DataCenterField(label: '已处理于', value: record.handledAt ?? '未处理'),
        DataCenterField(label: '记录日期', value: record.createdAt.isEmpty ? '未知' : record.createdAt),
      ],
    );
  }

  /// 账目详情。
  DataCenterDetail _ledgerDetail(LedgerRecord record) {
    return DataCenterDetail(
      module: DataCenterModule.ledger,
      title: '${directionLabel(record.direction)} · ${formatMoney(record.amountCents)}',
      statusLabel: record.edited ? '已修改' : null,
      guideDraft: DataCenterModule.ledger.guideDraft(formatMoney(record.amountCents)),
      fields: <DataCenterField>[
        DataCenterField(label: '金额', value: formatMoney(record.amountCents), numeric: true),
        DataCenterField(label: '方向', value: directionLabel(record.direction)),
        DataCenterField(label: '分类', value: record.categoryName),
        DataCenterField(label: '日期', value: record.dateKey),
        DataCenterField(label: '备注', value: record.note.isEmpty ? '无' : record.note),
        DataCenterField(label: '来源', value: _sourceLabel(record.source)),
        DataCenterField(label: '是否修改过', value: record.edited ? '是' : '否'),
      ],
    );
  }

  /// 待办详情。
  DataCenterDetail _todoDetail(TodoRecord record) {
    return DataCenterDetail(
      module: DataCenterModule.todo,
      title: record.title,
      statusLabel: record.completedAt == null ? '未完成' : '已完成',
      guideDraft: DataCenterModule.todo.guideDraft(record.title),
      fields: <DataCenterField>[
        DataCenterField(label: '到期日', value: record.dueDate ?? '未定日期'),
        DataCenterField(label: '重复规则', value: _repeatLabel(record.repeat)),
        DataCenterField(label: '备注', value: record.note.isEmpty ? '无' : record.note),
        DataCenterField(label: '来源', value: _sourceLabel(record.source)),
        DataCenterField(
          label: '完成时刻',
          value: record.completedAt == null ? '未完成' : _millisLabel(record.completedAt!),
        ),
        DataCenterField(
          label: '创建时刻',
          value: record.createdAt == 0 ? '未知' : _millisLabel(record.createdAt),
        ),
      ],
    );
  }

  /// 体重详情（**按当前显示单位换算**，并给出录入单位）。
  DataCenterDetail _weightDetail(WeightEntry record, String unit) {
    final value = weightFromGrams(record.grams, unit);
    return DataCenterDetail(
      module: DataCenterModule.weight,
      title: value == null
          ? '—'
          : '${value.toStringAsFixed(unit == 'lb' ? 2 : 1)} ${_unitLabel(unit)}',
      statusLabel: record.edited ? '已修改' : null,
      guideDraft: DataCenterModule.weight.guideDraft(record.dateKey),
      fields: <DataCenterField>[
        DataCenterField(
          label: '体重',
          value: value == null
              ? '—'
              : '${value.toStringAsFixed(unit == 'lb' ? 2 : 1)} ${_unitLabel(unit)}',
          numeric: true,
        ),
        DataCenterField(label: '录入单位', value: _unitLabel(record.unit)),
        DataCenterField(label: '日期', value: record.dateKey),
        DataCenterField(label: '备注', value: record.note.isEmpty ? '无' : record.note),
        DataCenterField(label: '来源', value: _sourceLabel(record.source)),
        DataCenterField(label: '是否修改过', value: record.edited ? '是' : '否'),
      ],
    );
  }

  /// 按 id 找物品。
  ExpiryRecord? _findExpiry(List<ExpiryRecord> records, String id) {
    for (final record in records) {
      if (record.id == id) return record;
    }
    return null;
  }

  /// 按 id 找账目。
  LedgerRecord? _findLedger(List<LedgerRecord> records, String id) {
    for (final record in records) {
      if (record.id == id) return record;
    }
    return null;
  }

  /// 按 id 找待办。
  TodoRecord? _findTodo(List<TodoRecord> records, String id) {
    for (final record in records) {
      if (record.id == id) return record;
    }
    return null;
  }

  /// 按 id 找体重记录。
  WeightEntry? _findWeight(List<WeightEntry> records, String id) {
    for (final record in records) {
      if (record.id == id) return record;
    }
    return null;
  }

  /// 临期阈值（**取信封里的设置**）。
  int _threshold() {
    final value = getDB()?['threshold'];
    return value is num ? value.toInt() : 7;
  }

  /// 来源标签。
  String _sourceLabel(RecordSource source) =>
      source == RecordSource.voice ? '语音' : '手动';

  /// 重复规则标签。
  String _repeatLabel(String? repeat) {
    switch (repeat) {
      case null:
        return '不重复';
      case 'daily':
        return '每天';
      case 'weekly':
        return '每周';
      case 'monthly':
        return '每月';
      case 'yearly':
        return '每年';
      default:
        return repeat;
    }
  }

  /// 保质期单位标签。
  String _shelfUnitLabel(String? unit) {
    switch (unit) {
      case 'y':
        return '年';
      case 'm':
        return '个月';
      case 'd':
        return '天';
      default:
        return unit ?? '天';
    }
  }

  /// 体重单位标签。
  String _unitLabel(String unit) {
    switch (unit) {
      case 'kg':
        return '公斤';
      case 'jin':
        return '斤';
      case 'lb':
        return '磅';
      default:
        return unit;
    }
  }

  /// 毫秒 → 可读时刻。
  String _millisLabel(int millis) {
    final at = DateTime.fromMillisecondsSinceEpoch(millis);
    final y = at.year.toString().padLeft(4, '0');
    final m = at.month.toString().padLeft(2, '0');
    final d = at.day.toString().padLeft(2, '0');
    final hh = at.hour.toString().padLeft(2, '0');
    final mm = at.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}

/// 状态胶囊（**必有文字**，不只靠颜色；V9）。
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.danger});

  final String label;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp2, vertical: 3),
      decoration: BoxDecoration(
        color: danger ? tokens.color('danger-bg') : tokens.color('label-bg'),
        borderRadius: BorderRadius.all(tokens.radius('r-pill')),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          color: danger ? tokens.color('danger') : tokens.color('label-fg'),
        ),
      ),
    );
  }
}
