import 'package:material_ui/material_ui.dart';

import '../agent/sleep_summary.dart';
import '../core_logic/sleep/sleep.dart' as sleep;
import 'data_center_controller.dart';
import 'health_trend_chart.dart';

/// 睡眠记录的趋势卡片；图表、指标与文字明细共享同一份记录列表。
class SleepTrendCard extends StatelessWidget {
  /// 创建睡眠趋势卡片。
  const SleepTrendCard({super.key, required this.data, this.todayKey});

  /// 睡眠记录列表。
  final SleepListData data;

  /// 设备本地今天，格式为 `YYYY-MM-DD`；缺省使用当前本地日期。
  final String? todayKey;

  List<Map<String, dynamic>> get _records {
    final records = <Map<String, dynamic>>[
      for (final entry in sleepSummaryEntries(data.entries))
        <String, dynamic>{
          'id': entry.id,
          'date': entry.dateKey,
          'createdAt': entry.createdAt,
          'minutes': entry.minutes,
          'bedtime': entry.bedtime,
          'wakeTime': entry.wakeTime,
        },
    ];
    return sleep.sleepCanonicalOrder(records);
  }

  @override
  Widget build(BuildContext context) {
    return HealthTrendChart.sleep(records: _records, todayKey: todayKey);
  }
}
