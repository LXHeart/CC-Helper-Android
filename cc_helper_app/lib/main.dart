// ============================================================================
// main.dart —— 入口：偏好加载 → **存储装载** → runApp
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1（main.dart 入口职责）
//       + §2.4（RawStore / 信封装载）+ §3 C-1
//
// 【入口职责】
//   1. 加载轻偏好（主题档 / 语言 / 简报频控日；**密钥不入此库**，见 §1.3）；
//   2. **装载存储**（`bootstrapStorage()`：文件后端 + `load()` 含迁移 / 损坏态）；
//   3. 挂载 Riverpod 容器（§1.5 定夺）+ **覆盖存储会话**（生产绑文件后端）；
//   4. runApp。
//
// ⚠️ 批 0 为骨架：偏好读取失败时**不阻断启动**（降级为默认值），
//    真实偏好模型与恢复流程在批 3/批 4 落。
//
// ⚠️ **批 2 收尾**：存储在 `runApp` **之前**装载完成（`bootstrap.dart`），
//    有**超时上限**（不白屏阻塞）；损坏 / 读不出来 → **如实进入不可写态**
//    （保留用户数据，不静默清空），界面照常起来。
// ============================================================================

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'bootstrap.dart';
import 'chat/chat_controller.dart';
import 'settings/key_store.dart' show fileKeyStoreProvider;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 轻偏好加载：失败不阻断启动（降级为默认三档=跟随系统）。
  // TODO(批 3/批 4)：接入 shared_preferences 的真实偏好模型与恢复流程。
  await _loadPreferences();

  // 存储装载（**文件后端**；含迁移 / 损坏态判别；超时 → 如实降级）。
  final boot = await bootstrapStorage();

  runApp(
    ProviderScope(
      // ⚠️ **生产总是覆盖存储会话**（文件后端）→ 绝不静默回退到内存实现。
      // ⚠️ **D-B3-03 修正**：密钥口也**在根层**换成文件实现——原批 3 的
      //   `app.dart` 嵌套 ProviderScope 覆盖对 `connectivityProvider` 等
      //   依赖不可见（实测嵌套作用域未生效）→ 冷启动降级状态机读到
      //   「未配置」默认实现，横幅误报。根层覆盖对全部子容器生效。
      overrides: [
        storageSessionProvider.overrideWithValue(boot.session),
        keyStoreProvider.overrideWith((ref) => ref.read(fileKeyStoreProvider)),
      ],
      child: const CcHelperApp(),
    ),
  );
}

/// 加载轻偏好（当前为占位实现，不阻断启动）。
Future<void> _loadPreferences() async {
  // TODO(批 3/批 4)：读取主题档 / 语言 / 简报频控日；异常吞掉并回落默认值。
}
