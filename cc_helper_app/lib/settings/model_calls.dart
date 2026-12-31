import 'package:flutter/foundation.dart';

import 'model_pool.dart';

/// 本地模型显示名称，使用运行时的模型编号。
const localModelLabels = {
  'vl': 'Qwen3-VL-2B',
  'asr': 'Qwen3-ASR-0.6B',
  'zipformer': 'Zipformer',
  'bge': 'BGE-small-zh-v1.5',
};

/// 调用记录只接受固定结果，避免异常信息泄露请求内容。
enum ModelCallStatus {
  /// 完成模型调用。
  success('已完成'),

  /// 已尝试调用，未成功。
  failed('调用失败'),

  /// 发送前被拦截。
  blocked('已拦截'),

  /// 仅使用本机业务规则。
  rules('本机规则处理'),

  /// 能力已关闭。
  disabled('未开启'),

  /// 指令无需润色。
  completeCommand('完整指令，跳过润色'),

  /// 选中模型不可用。
  unavailable('模型不可用');

  const ModelCallStatus(this.label);

  /// 用于调用记录列表的固定说明。
  final String label;
}

/// 当次调用结果。仅保留脱敏模型标签，不保存服务地址或请求和响应。
typedef ModelCall = ({
  DateTime time,
  AiCapability capability,
  ModelCallStatus status,
  String? model,
  int? tokens,
});

/// 当前应用实例的调用记录，不写入存储。
final modelCalls = ModelCallHistory();

/// 先进先出的限长队列，页面只读。
class ModelCallHistory extends ChangeNotifier
    implements ValueListenable<List<ModelCall>> {
  List<ModelCall> _calls = const [];
  @override
  List<ModelCall> get value => _calls;

  /// 最多保留的记录条数。
  static const limit = 100;

  /// 清空本次运行的记录。
  void clear() {
    _calls = const [];
    notifyListeners();
  }

  /// 仅从本轮绑定快照计算模型标签，忽略无效用量。
  void record(
    ModelPoolConfig config,
    AiCapability capability,
    ModelCallStatus status, {
    int? tokens,
  }) {
    final attempted =
        status == ModelCallStatus.success || status == ModelCallStatus.failed;
    final call = (
      time: DateTime.now(),
      capability: capability,
      status: status,
      model: attempted ? _label(config, capability) : null,
      tokens: attempted && tokens != null && tokens >= 0 ? tokens : null,
    );
    _calls = List.unmodifiable([call, ..._calls.take(limit - 1)]);
    notifyListeners();
  }

  String? _label(ModelPoolConfig config, AiCapability capability) {
    final local = config.localFor(capability);
    if (local != null) return '本机 · ${localModelLabels[local] ?? '本地模型'}';
    final provider = config.providerFor(capability);
    final model = config.modelFor(capability);
    if (provider == null || model == null) return null;
    // Model IDs may originate in a remote catalogue. Never display credentials,
    // paths with query strings, or multiline responses as diagnostic labels.
    String safe(String value) =>
        value.length > 100 ||
            RegExp(
              r'[:?@=\r\n]|sk-|bearer ',
              caseSensitive: false,
            ).hasMatch(value)
        ? '已隐藏'
        : value;
    return '云端 · ${safe(model)} · ${safe(provider.name)}';
  }
}
