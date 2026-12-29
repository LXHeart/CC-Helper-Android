import 'dart:math';

import 'package:cc_helper_app/local_agent/planner.dart';
import 'package:cc_helper_app/local_agent/runtime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// 仅限空白测试模拟器。默认不联网，不处理已安装的模型。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android 本机模型安装、推理、释放和删除',
    (tester) async {
      final runtime = LocalRuntime();
      final before = await runtime.status();
      const seeded = bool.fromEnvironment('CC_SEEDED');
      expect(before, {
        'bge': seeded,
        'vl': seeded,
        'asr': false,
        'legacy': false,
      });
      if (!seeded) await runtime.install('bge');
      final encode = await runtime.encoder();
      final v = await encode('今天在山里露营。');
      expect(v.length, 512);
      expect(sqrt(v.fold<double>(0, (n, x) => n + x * x)), closeTo(1, 0.0001));
      await runtime.cancel();
      expect(await encode('今天在山里露营。'), v);
      if (!seeded) await runtime.install('vl');
      expect(await runtime.status(), {
        'bge': true,
        'vl': true,
        'asr': false,
        'legacy': false,
      });
      final planner = LocalPlanner(runtime.classify);
      final result = await planner.action('今天有哪些待办', LocalAction.values);
      expect(result, LocalAction.today.code);
      await runtime.cancel();
      expect(await planner.action('今天有哪些待办', LocalAction.values), result);
      await runtime.release();
      final more = await (await runtime.encoder())('今天在山里露营。');
      expect(more, v);
      for (final key in ['bge', 'vl']) {
        await runtime.delete(key);
      }
      expect(await runtime.status(), {
        'bge': false,
        'vl': false,
        'asr': false,
        'legacy': false,
      });
    },
    skip: !const bool.fromEnvironment('CC_ISOLATED_MODELS'),
    timeout: const Timeout(Duration(minutes: 15)),
  );
}
