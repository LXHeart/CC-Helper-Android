// ============================================================================
// main.dart —— 入口：偏好加载 → runApp
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1 目录树
//
// 【入口职责】
//   1. 加载轻偏好（主题档 / 语言 / 简报频控日；**密钥不入此库**，见 §1.3）；
//   2. 挂载 Riverpod 容器（§1.5 定夺）；
//   3. runApp。
//
// ⚠️ 批 0 为骨架：偏好读取失败时**不阻断启动**（降级为默认值），
//    真实偏好模型与恢复流程在批 3/批 4 落。
// ============================================================================

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 轻偏好加载：失败不阻断启动（降级为默认三档=跟随系统）。
  // TODO(批 3/批 4)：接入 shared_preferences 的真实偏好模型与恢复流程。
  await _loadPreferences();

  runApp(const ProviderScope(child: CcHelperApp()));
}

/// 加载轻偏好（当前为占位实现，不阻断启动）。
Future<void> _loadPreferences() async {
  // TODO(批 3/批 4)：读取主题档 / 语言 / 简报频控日；异常吞掉并回落默认值。
}
