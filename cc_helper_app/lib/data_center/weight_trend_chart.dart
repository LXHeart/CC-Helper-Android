import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/domain_models.dart';
import '../core_logic/core/core.dart' as core;
import '../core_logic/weight/weight.dart' as weight;
import 'data_center_controller.dart';
import 'health_trend_chart.dart';

export 'health_trend_chart.dart' show weightSpacedLabels, weightTickLabels;

/// 体重趋势读取目标设置的 Provider，测试可替换而不触碰真实存储。
final FutureProvider<WeightProfile?> weightTrendProfileProvider =
    FutureProvider<WeightProfile?>((Ref ref) async {
      ref.watch(weightRevisionProvider);
      try {
        return await ref.watch(weightRepositoryProvider).profile();
      } on Object {
        return null;
      }
    });

/// 体重记录的趋势卡片；图表、指标与文字明细共享同一份记录列表。
class WeightTrendCard extends ConsumerWidget {
  /// 创建体重趋势卡片。
  const WeightTrendCard({
    super.key,
    required this.data,
    this.todayKey,
    this.targetGrams,
  });

  /// 体重记录与用户当前显示单位。
  final WeightListData data;

  /// 设备本地今天，格式为 `YYYY-MM-DD`；缺省使用当前本地日期。
  final String? todayKey;

  /// 可选目标体重，单位为克。
  final int? targetGrams;

  List<Map<String, dynamic>> get _records {
    // WeightEntry 不含 createdAt。读取同一已装载内存库中的原字段以恢复
    // 真实同日时序；不可匹配的记录用 0 占位，再由纯函数按 id 稳定打平。
    final createdAtById = <String, int>{};
    final rawWeights = core.getDB()?['weights'];
    if (rawWeights is List) {
      for (final raw in rawWeights) {
        if (raw is! Map) continue;
        final id = raw['id'];
        final createdAt = raw['createdAt'];
        if (id is String && createdAt is num) {
          createdAtById[id] = createdAt.toInt();
        }
      }
    }
    final records = <Map<String, dynamic>>[
      for (final entry in data.entries)
        <String, dynamic>{
          'id': entry.id,
          'date': entry.dateKey,
          'createdAt': createdAtById[entry.id] ?? 0,
          'weightG': entry.grams,
        },
    ];
    return weight.weightCanonicalOrder(records);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targetKg = ref
        .watch(weightTrendProfileProvider)
        .value
        ?.targetWeightKg;
    return HealthTrendChart.weight(
      records: _records,
      unit: data.unit,
      todayKey: todayKey,
      targetGrams:
          targetGrams ??
          (targetKg == null ? null : (targetKg * weight.weightGPerKg).round()),
    );
  }
}
