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
      for (final key in ['vl', 'asr', 'bge', 'zipformer', 'tinyasr'])
        // 待校验时保留本机路由，推理前仍必须通过校验，避免冷启动改走云端。
        if ((installed[key] == true || installed['pending_$key'] == true) &&
            enabled(prefs, key))
          key,
    };
  } on Object {
    return {};
  }
});

/// 发送时把限制锁定到该条消息，后续更改不解除已经生效的限制。
final privateModeProvider = NotifierProvider<PrivateMode, bool>(
  PrivateMode.new,
);

/// 下一条输入是否禁止访问云端模型。
class PrivateMode extends Notifier<bool> {
  @override
  bool build() => false;

  /// 仅修改尚未提交的输入，已提交的限制不能撤销。
  void setEnabled(bool enabled) => state = enabled;
}

/// 语音提交、录音、识别及润色共用的取消信号。
final voiceCancelEpochProvider = NotifierProvider<VoiceCancelEpoch, int>(
  VoiceCancelEpoch.new,
);

/// 清空对话时使在途识别和润色失效。
class VoiceCancelEpoch extends Notifier<int> {
  @override
  int build() => 0;

  /// 使之前开始的任务观察到取消。
  void cancel() => state++;
}

/// 用户主动限制这次发送。只用于阻止外发，绝不据此改选模型。
bool refusesCloud(String text) {
  final line = text.replaceAll(RegExp(r'[\s，。！、,.!]+'), '');
  return RegExp(
    r'(?:不(?:要|用|许|能|必|想|可以|允许|同意|得)?|别|禁止|拒绝|关闭|无需|勿|避免|严禁).{0,32}'
    r'(?:云端|云模型|云服务|上云|云上|走云|联网|出网|在线模型|网络模型|外发|外传|上传|外泄|泄露|离开(?:本机|手机|设备|本地)|'
    r'(?:使用|交由|让|允许)(?:任何)?第三方|'
    r'(?:发|传|提交|共享|交)(?:送|输)?(?:给|往|到|至|向)?(?:任何)?(?:外面|第三方|外部|出去|服务器|网上|网络|互联网|云|其他人|别人|人))|'
    r'(?:仅|只)(?:限|允许|能)?(?:使用|用|在|留在|保留在|通过)?(?:我(?:的)?|这台|当前)?(?:本地|本机|离线|设备(?:端|上)?|手机(?:上|本地|里)?)|'
    r'(?:云端|云模型|云服务)(?:不准|不要|别|禁止|不能)(?:用|处理|接收)|'
    r'nocloud|offlineonly|localonly|ondeviceonly|(?:donot|don.t)(?:upload|send|share|use(?:the)?cloud)',
    caseSensitive: false,
  ).hasMatch(line);
}
