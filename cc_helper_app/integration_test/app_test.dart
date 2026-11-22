// ============================================================================
// integration_test/app_test.dart —— 集成测试骨架
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4「测试三层」
//       ②`integration_test`（mock LlmClient / AsrClient / RawStore 的端到端）
//       ③模拟器 UI 走查 = Android MCP（quality.md「GUI 走真实 MCP」；
//         单 AVD 单操作者，parallel.md）
//
// 【批 0 范围】
//   批 0 **不启模拟器**（AVD 走查属批 1+）；本文件只立**骨架与 mock 契约**，
//   保证集成测试目录与依赖就位（integration_test SDK 依赖已在 pubspec）。
//
// 【批 1+ 落点】
//   · mock LlmClient（流式 + 失败）→ 验证降级横幅 / 排队 / 重试；
//   · mock AsrClient（全错误类）→ 语音链路；
//   · mock RawStore（内存实现）→ 存储隔离，不污染真机数据。
// ============================================================================

import 'package:cc_helper_app/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('集成骨架：应用可装载', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: CcHelperApp()));
    await tester.pumpAndSettle();
    expect(find.byType(CcHelperApp), findsOneWidget);
  });
}
