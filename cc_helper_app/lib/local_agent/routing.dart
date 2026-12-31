import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_store.dart';
import 'runtime.dart';

/// 每项功能独立选择处理方式。
enum AiMode {
  /// 优先本机，必要时使用已分配的云端模型。
  auto('自动选择'),

  /// 该项功能不上传数据。
  local('仅本机'),

  /// 使用该项功能指定的云端模型。
  cloud('指定云端');

  const AiMode(this.label);

  /// 功能分配页的选项名称。
  final String label;
}

/// 单个模型开关。
bool enabled(SettingsPrefs? prefs, String key) =>
    prefs?.getBool('local_enabled_$key') ?? true;

/// 首页本机推理服务。
final localRuntimeProvider = Provider<LocalRuntime>((ref) => LocalRuntime());

/// 只检查文件状态与开关，不加载权重。
final activeModelsProvider = FutureProvider<Set<String>>((ref) async {
  if (!Platform.isAndroid) return <String>{};
  final runtime = ref.watch(localRuntimeProvider);
  try {
    final prefs = await ref.watch(settingsPrefsProvider.future);
    final installed = await runtime.status();
    return {
      for (final key in ['vl', 'asr', 'bge'])
        // 待校验时保留本机路由，推理前仍必须通过校验，避免冷启动改走云端。
        if ((installed[key] == true || installed['pending_$key'] == true) &&
            enabled(prefs, key))
          key,
    };
  } on Object {
    return {};
  }
});

/// 单次发送的处理方式。
enum TurnRoute {
  /// 基础规则。
  rules,

  /// 设备端模型和工具。
  device,

  /// 已配置的云端服务。
  remote,
}

/// 决定本次任务的去向，不执行工具，也不重试已执行的任务。
TurnRoute routeTurn(
  AiMode mode, {
  required bool hasCloud,
  required bool hasLocal,
  required String text,
  required bool document,
  required bool offline,
}) {
  final local = mode != AiMode.cloud && hasLocal;
  if (!hasCloud || mode == AiMode.local) {
    return local ? TurnRoute.device : TurnRoute.rules;
  }
  if (!local) return TurnRoute.remote;
  if (offline) return TurnRoute.device;
  final complex =
      document ||
      text.runes.length > 700 ||
      RegExp('深度分析|详细分析|综合分析|长篇|长文|研究报告|完整方案|用云端|联网搜索').hasMatch(text);
  return complex ? TurnRoute.remote : TurnRoute.device;
}

/// 在用户按下录音键和实际上传前均检查。状态未就绪时不把录音交给云端。
bool allowCloudVoice(AiMode mode, Set<String>? models) {
  if (mode == AiMode.local) return false;
  if (mode == AiMode.cloud) return true;
  if (models == null) return !Platform.isAndroid;
  return !models.contains('asr') && !models.contains('vl');
}
