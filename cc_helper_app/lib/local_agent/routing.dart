import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_store.dart';
import 'runtime.dart';

/// 用户的推理方式偏好，自动模式由已启用的能力决定。
enum AiMode {
  /// 按本机模型和云端配置自动判断。
  auto('自动', '有两种模型时优先在手机处理，只有一种时使用已配置的一种。'),

  /// 禁止外发。
  local('纯本地', '对话、图片和录音不上传。关闭云端整理和后台思考。'),

  /// 常用请求优先本机。
  hybrid('混合', '日常对话优先在手机处理。复杂分析、长文和文档可使用已配置的云端服务。'),

  /// 跳过本机对话推理。
  cloud('仅云端', '保留快捷规则，其他对话使用云端。未配置时只能用规则。');

  const AiMode(this.label, this.description);

  /// 设置中的名称和说明。
  final String label, description;
}

/// 模式偏好的持久化键。
const modeKey = 'local_ai_mode_v1';

/// 配置损坏或安卓偏好尚未加载时，保护本机数据。
AiMode readMode(SettingsPrefs? prefs) {
  if (prefs == null) return Platform.isAndroid ? AiMode.local : AiMode.auto;
  final raw = prefs.getString(modeKey);
  if (raw == null) return AiMode.auto;
  return AiMode.values.where((m) => m.name == raw).firstOrNull ?? AiMode.local;
}

/// 单个模型开关。
bool enabled(SettingsPrefs? prefs, String key) =>
    prefs?.getBool('local_enabled_$key') ?? true;

/// 设置和发送端共用的运行模式。
final aiModeProvider = Provider<AiMode>(
  (ref) => readMode(ref.watch(settingsPrefsProvider).value),
);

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
        if (installed[key] == true && enabled(prefs, key)) key,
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
