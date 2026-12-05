// ============================================================================
// integration_test/redesign_capture_test.dart —— 「逐页截图装置」拍摄轮
// ----------------------------------------------------------------------------
// 依据：docs/design/redesign-2026-11-30（改版前后逐页对比的验收基础）。
//
// 【跑法】（一条命令，含 -d；见 tool/redesign_capture.sh）
//   flutter test integration_test/redesign_capture_test.dart -d <serial>
//
// 【做什么】
//   铺数据 → 逐页落点 → 每站浅色 / 深色各拍一张 + 抄录可见文字。
//   站点清单见 redesign_capture_stations.dart（与溢出扫描轮共用同一批站点）。
//
// 【为什么拍摄与扫描分两轮跑】
//   实测 2026-12-01：单轮跑完拍摄 + 扫描（≈12 分钟）时，模拟器被宿主 OOM
//   杀掉 → `flutter test` 以 "did not complete" 收场，扫描结果全丢。
//   分成两轮后：拍摄轮的产物已落盘并被宿主取回，扫描轮失败不影响拍摄结果。
//
// 【截图】根部 RepaintBoundary → toImage(pixelRatio: 2) → PNG → 设备上应用
//   自己的缓存目录 cache/redesign-capture/capture/ → 宿主 `adb pull`。
//   浅色 `<id>.png`、深色 `<id>-dark.png`、文字抄录 `<id>.txt` / `<id>-dark.txt`。
//
// 【纪律】
//   · 只走真实控件（输入框 / 发送钮 / chips / 行 / 顶栏按钮），与
//     tool_flow_test.dart / chat_flow_test.dart 同一路径；LLM / ASR / 存储 /
//     通知用既有替身（见 redesign_capture_support.dart 头注）；
//   · 主题只走应用自己的三档状态机（appThemeModeProvider），不碰系统设置；
//   · 单个站点失败只记录到 manifest，不中断整轮；异常原文进 run.log；
//   · 每站完成后增量落盘 manifest.json（设备中途消失也保住已完成的部分）。
// ============================================================================
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'redesign_capture_stations.dart';
import 'redesign_capture_support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('改版前逐页截图（浅 / 深）', (tester) async {
    final store = await CaptureStore.open(subdir: 'capture');
    final physical = tester.view.physicalSize;
    final dpr = tester.view.devicePixelRatio;
    final device = <String, Object>{
      'capturedAt': DateTime.now().toIso8601String(),
      'platform':
          '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'physicalWidth': physical.width,
      'physicalHeight': physical.height,
      'devicePixelRatio': dpr,
      'logicalWidth': physical.width / dpr,
      'logicalHeight': physical.height / dpr,
      'apiKeyState': 'A 阶段无密钥；B 阶段为假密钥（LLM 为脚本替身）',
    };
    store.log('device: $device');

    final collector = OverflowCollector()..install();
    final ledger = CaptureLedger(store: store, collector: collector)
      ..extra = device;
    try {
      store.log('phase A start');
      final ctxA = await runPhaseEmptyNoKey(
        tester,
        store,
        collector,
        ledger,
      );
      store.log('phase A done');

      store.log('phase B start');
      final ctxB = await runPhaseSeeded(
        tester,
        store,
        collector,
        ledger,
        sweep: false,
      );
      store.log('phase B done');

      // 汇总两阶段的站点清单（账本已累积 → 直接落盘）。
      await ledger.flush();
      store.log(
        'manifest written: ${ctxA.stations.length}+${ctxB.stations.length} stations',
      );
    } finally {
      collector.uninstall();
    }
  });
}
