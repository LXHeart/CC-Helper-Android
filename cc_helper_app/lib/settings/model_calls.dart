import 'package:flutter/foundation.dart';

import 'model_pool.dart';

/// 本地模型显示名称，使用运行时的模型编号。
const localModelLabels = {
  'vl': 'Qwen3-VL-2B',
  'asr': 'Qwen3-ASR-0.6B',
  'zipformer': 'Zipformer',
  'tinyasr': 'Telegram TinyASR · 中文听写',
  'bge': 'BGE-small-zh-v1.5',
};

/// 调用记录只接受固定结果，避免异常信息泄露请求内容。
enum ModelCallStatus {
  /// 完成模型调用。
  success('已完成', attempted: true),

  /// 使用同一轮已得到的结果，不重复计数。
  reused('复用结果'),

  /// 请求发出后由用户取消。
  cancelled('调用后取消', attempted: true),

  /// 请求发出前取消。
  skipped('发送前取消'),

  /// 模型已回复，但业务校验未通过。
  rejected('结果未通过校验', attempted: true),

  /// 超过本次调用的等待时限。
  timedOut('调用超时', attempted: true),

  /// 已尝试调用，未成功。
  failed('调用失败', attempted: true),

  /// 发送前被拦截。
  blocked('已拦截'),

  /// 仅使用本机业务规则。
  rules('本机规则处理'),

  /// 能力已关闭。
  disabled('未开启'),

  /// 指令无需润色。
  completeCommand('保留原话，跳过润色'),

  /// 选中模型不可用。
  unavailable('模型不可用');

  const ModelCallStatus(this.label, {this.attempted = false});

  /// 仅实际调用模型的步骤计入次数。
  final bool attempted;

  /// 用于调用记录列表的固定说明。
  final String label;
}

/// 当次调用结果。仅保留脱敏模型标签，不保存服务地址或请求和响应。
typedef ModelCall = ({
  DateTime time,
  String? operationId,
  Duration? elapsed,
  double? costCny,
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

  final _turns = <String, TurnTiming>{};

  /// 松手和提交共用同一个时钟。
  void begin(String id, TurnInput input) {
    if (!RegExp(r'^(private-)?m[0-9]{1,20}$').hasMatch(id)) return;
    _turns.putIfAbsent(id, () => TurnTiming._(input));
    if (_turns.length > limit) _turns.remove(_turns.keys.first);
  }

  /// 查询一条操作的耗时。
  TurnTiming? timing(String? id) => _turns[id];

  /// 当前进程的计时记录，按发送顺序倒排。
  Iterable<TurnTiming> get timings => _turns.values.toList().reversed;

  /// 清空本次运行的记录。
  void clear() {
    _turns.clear();
    _calls = const [];
    notifyListeners();
  }

  /// 仅从本轮绑定快照计算模型标签，忽略无效用量。
  void record(
    ModelPoolConfig config,
    AiCapability capability,
    ModelCallStatus status, {
    int? tokens,
    String? operationId,
    Duration? elapsed,
    double? costCny,
  }) {
    final attempted = status.attempted;
    final local = config.isLocal(capability);
    final call = (
      time: DateTime.now(),
      operationId:
          operationId != null &&
              RegExp(r'^[A-Za-z0-9:_-]{1,128}$').hasMatch(operationId) &&
              !operationId.toLowerCase().contains('sk-')
          ? operationId
          : null,
      elapsed: elapsed != null && !elapsed.isNegative ? elapsed : null,
      costCny: !attempted
          ? null
          : local
          ? 0.0
          : costCny != null && costCny.isFinite && costCny >= 0
          ? costCny
          : null,
      capability: capability,
      status: status,
      model: attempted || status == ModelCallStatus.reused
          ? _label(config, capability)
          : null,
      tokens: attempted && tokens != null && tokens >= 0 ? tokens : null,
    );
    _calls = List.unmodifiable([call, ..._calls.take(limit - 1)]);
    notifyListeners();
  }

  /// 业务层校验晚于网络完成。更新对应步骤，不追加第二次调用。
  void rejectResult(AiCapability capability, String? operationId) {
    if (operationId == null) return;
    final index = _calls.indexWhere(
      (e) => e.capability == capability && e.operationId == operationId,
    );
    if (index < 0 || _calls[index].status != ModelCallStatus.success) return;
    final call = _calls[index];
    _calls = List.unmodifiable(
      [..._calls]
        ..[index] = (
          time: call.time,
          operationId: call.operationId,
          capability: capability,
          status: ModelCallStatus.rejected,
          elapsed: call.elapsed,
          costCny: call.costCny,
          model: call.model,
          tokens: call.tokens,
        ),
    );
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

/// 仅记录同一单调时钟上的首次事件，不累加并行阶段。
enum TurnStage {
  /// 气泡完成首帧。
  frame('气泡'),

  /// 收到最终识别文本。
  asr('识别'),

  /// 语音整理结束，可能跳过。
  polished('定稿'),

  /// 语音回放写入完成。
  audio('回放就绪'),

  /// 离开输入队列。
  dispatch('派发'),

  /// 模型队列启动。
  started('出队'),

  /// 请求交给传输层。
  assembled('组装'),

  /// 实际可用文字。
  text('首字'),

  /// 首张业务卡。
  card('首卡'),

  /// 首次生成可确认的预览。查询结果、追问和普通工具卡不计入。
  preview('待确认'),

  /// 已登记可接续状态。
  ready('可接话'),

  /// 云端队列释放，失败时可能仍有本地处理。
  released('队列释放'),

  /// 本次队列释放。
  end('结束'),

  /// 用户点击确认。
  confirm('确认'),

  /// 写入收到回执。
  saved('保存');

  const TurnStage(this.label);

  /// 耗时列表中的短名称。
  final String label;
}

/// 输入来源，不包含原始内容。
enum TurnInput {
  /// 文字输入。
  text('文字'),

  /// 按住说话。
  voice('语音'),

  /// 带附件的消息。
  file('附件');

  const TurnInput(this.label);

  /// 列表中的输入类型。
  final String label;
}

/// 一次前台操作的本机计时。只接受固定事件、计数和操作编号。
class TurnTiming {
  TurnTiming._(this.input);
  final Stopwatch _watch = Stopwatch()..start();
  final _marks = <TurnStage, int>{};

  /// 加载可在松手前开始，不能与定稿时间简单相加。
  Duration? modelLoad, decoderDrain;

  /// 起始输入方式。
  final TurnInput input;

  /// 已发出的请求数，含续轮。
  int requests = 0;

  /// 所有请求的工具定义数量之和。
  int tools = 0;

  /// 通过本机规则调用执行器的次数，与发送给模型的工具定义分开。
  int localExecutions = 0;

  /// 传输层报告的请求体字节数。
  int bytes = 0;

  /// 失败次数。
  int failures = 0;

  /// 距离发送的毫秒数。
  int? operator [](TurnStage stage) => _marks[stage];

  /// 同一阶段只记首次到达。
  void mark(TurnStage stage) {
    if (stage == TurnStage.end) {
      _marks.remove(stage);
    }
    _marks.putIfAbsent(stage, () => _watch.elapsedMilliseconds);
  }

  /// 在实际发送时登记，避免为测量重复编码附件。
  void Function(int, int) startRequest(int count) {
    mark(TurnStage.assembled);
    requests++;
    tools += count;
    var previous = 0;
    return (sent, total) {
      if (sent > previous) {
        bytes += sent - previous;
        previous = sent;
      }
    };
  }

  /// 用户阅读时长与保存等待分别计算。
  String get summary {
    final click = this[TurnStage.confirm];
    final preview = this[TurnStage.preview];
    final asr = this[TurnStage.asr];
    final card = preview ?? this[TurnStage.card];
    final saved = this[TurnStage.saved];
    final polished = this[TurnStage.polished];
    final audio = this[TurnStage.audio];
    return [
      if (input == TurnInput.voice && preview != null) ...[
        '松手到待确认 ${preview}ms',
        if (asr != null && preview >= asr) '转写后到待确认 ${preview - asr}ms',
      ],
      if (modelLoad != null) '流式模型准备 ${modelLoad!.inMilliseconds}ms（含录音前）',
      if (decoderDrain != null) '解码收尾 ${decoderDrain!.inMilliseconds}ms',
      if (polished != null && audio != null && audio >= polished)
        '回放剩余等待 ${audio - polished}ms',
      for (final m in _marks.entries)
        if (m.key != TurnStage.confirm &&
            m.key != TurnStage.saved &&
            m.key != TurnStage.preview)
          '${m.key.label} ${m.value}ms',
      if (click != null && card != null && click >= card)
        '等待确认 ${click - card}ms',
      if (click != null && saved != null) '保存 ${saved - click}ms',
      '请求 $requests 次',
      if (requests > 0) '请求携带工具 $tools 项',
      if (localExecutions > 0) '本机工具执行 $localExecutions 次',
      '$bytes B',
      if (failures > 0) '失败 $failures 次',
    ].join(' · ');
  }
}
