import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_store.dart';
import 'runtime.dart';

/// 用户的推理方式偏好，自动模式由已启用的能力决定。
enum AiMode {
  /// 禁止云端处理。
  local('纯本地', '对话、图片和录音不上传。暂停云端润色和后台思考，保留云端配置。'),

  /// 允许逐项指定处理方式。
  auto('自动混合', '按各项功能的选择处理。选自动时优先用本机，长文、文档和复杂分析可使用云端。'),

  /// 跳过本机模型，保留快捷规则。
  cloud('仅云端', '除快捷规则外，使用各项已分配的云端模型。本机偏好暂不生效，录音和图片也可能上传。');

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
  if (raw == null || raw == 'hybrid') return AiMode.auto;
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
