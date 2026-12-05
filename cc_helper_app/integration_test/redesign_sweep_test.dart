// ============================================================================
// integration_test/redesign_sweep_test.dart —— 「逐页截图装置」溢出扫描轮
// ----------------------------------------------------------------------------
// 依据：docs/design/redesign-2026-11-30（改版前后逐页对比的验收基础）。
//
// 【跑法】
//   flutter test integration_test/redesign_sweep_test.dart -d <serial>
//
// 【做什么】
//   把**同一批站点**（见 redesign_capture_stations.dart）在
//   「逻辑宽度 320dp + 字号 2.0 倍」下再各走一遍（**不截图**），
//   记录哪些站点出现 RenderFlex 溢出异常、溢出多少像素。
//   这是改版后的硬门槛 —— 现在先拿到改版前的基线。
//
// 【与拍摄轮的关系】
//   · 共用同一份站点定义 → 两轮的站点集合严格一致，可逐站对照。
//   · 独立进程 → 模拟器内存不累积；拍摄轮失败 / 被杀不影响本轮，反之亦然。
//   · 每站完成后增量落盘 overflow-sweep.json（设备中途消失也保住已完成部分）。
//
// 【主题】
//   扫描只关注**布局**溢出，与浅色 / 深色无关（同一套约束、同一套字号）→
//   固定用浅色跑一轮即可，不重复跑深色。
// ============================================================================
import 'dart:io';

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'redesign_capture_stations.dart';
import 'redesign_capture_support.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('320dp · 2.0 倍字号溢出扫描（改版前基线）', (tester) async {
    final store = await CaptureStore.open(subdir: 'sweep');
    final physical = tester.view.physicalSize;
    final dpr = tester.view.devicePixelRatio;
    // 逻辑宽度锁 320dp；高度按设备比例换算（保持真实纵横比）。
    final sweepHeight = 320 * physical.height / physical.width;
    final device = <String, Object>{
      'capturedAt': DateTime.now().toIso8601String(),
      'platform':
          '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'physicalWidth': physical.width,
      'physicalHeight': physical.height,
      'devicePixelRatio': dpr,
      'logicalWidth': physical.width / dpr,
      'logicalHeight': physical.height / dpr,
      'sweepLogicalWidth': 320,
      'sweepLogicalHeight': sweepHeight,
      'sweepTextScale': 2.0,
      'apiKeyState': 'A 阶段无密钥；B 阶段为假密钥（LLM 为脚本替身）',
    };
    store.log('device: $device');

    final collector = OverflowCollector()..install();
    final ledger = CaptureLedger(store: store, collector: collector)
      ..extra = device;
    try {
      // 先把视口改成 320dp 逻辑宽 + 2.0 倍字号，**再**装载应用 → 首帧就是
      // 目标约束下的布局（每站重新 pump 时约束保持不变）。
      tester.view.physicalSize = Size(320 * dpr, sweepHeight * dpr);
      await binding.setSurfaceSize(Size(320, sweepHeight));
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      store.log('surface set to 320x${sweepHeight.toStringAsFixed(1)} dp @2.0x');

      store.log('phase A start');
      await runPhaseEmptyNoKey(
        tester,
        store,
        collector,
        ledger,
        sweep: true,
      );
      store.log('phase A done');

      store.log('phase B start');
      await runPhaseSeeded(
        tester,
        store,
        collector,
        ledger,
        sweep: true,
      );
      store.log('phase B done');

      await ledger.flush();
      store.log('overflow-sweep.json written: ${collector.records.length}');
    } finally {
      collector.uninstall();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await binding.setSurfaceSize(null);
      tester.view.resetPhysicalSize();
    }
  });
}
