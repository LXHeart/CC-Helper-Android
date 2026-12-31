import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_store.dart';
import 'runtime.dart';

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
      for (final key in ['vl', 'asr', 'bge', 'zipformer'])
        // 待校验时保留本机路由，推理前仍必须通过校验，避免冷启动改走云端。
        if ((installed[key] == true || installed['pending_$key'] == true) &&
            enabled(prefs, key))
          key,
    };
  } on Object {
    return {};
  }
});

/// 用户主动限制这次发送。只用于阻止外发，绝不据此改选模型。
bool refusesCloud(String text) {
  final line = text.replaceAll(RegExp(r'[\s，。！、,.!]+'), '');
  return RegExp(
    r'(?:不(?:要|用|许|能|必|想|可以|允许|同意|得)?|别|禁止|拒绝|关闭|无需|勿).{0,16}(?:云端|云模型|上云|云上|走云|联网|在线模型|网络模型|外发|外传|上传|传到外面|发给第三方|发往外部|发出去|发送到服务器)|'
    r'(?:仅|只)(?:限|允许|能|使用|用|在|留在|保留在|在我)?(?:本地|本机|离线|设备端|手机上|手机本地|手机里)|'
    r'(?:云端|云模型)(?:不准|不要|别|禁止|不能)(?:用|处理|接收)|'
    r'nocloud|offlineonly|localonly|donotsend|donotupload|donotuse(?:the)?cloud|don.t(?:upload|send|use(?:the)?cloud)',
    caseSensitive: false,
  ).hasMatch(line);
}
