import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/dio_asr_client.dart' show kAsrModel;
import '../ai/dio_llm_client.dart';
import '../ai/llm_client.dart';
import 'model_calls.dart';
import 'secure_secret_store.dart';
import 'settings_store.dart';

/// 每次更换后台目标递增，使恢复旧目标时也需要重新确认授权。
const kReviewDestinationEpoch = 'cc_helper.review_destination_epoch';

/// 不含密钥的模型池设置项。
const String kModelPoolPref = 'cc_helper.ai_model_pool';

/// 安全存储内每家供应商的独立密钥槽前缀。
const String kModelPoolSecretPrefix = 'cc_helper.ai_provider.';

/// 默认请求上下文上限，单位为估算 token。
const kDefaultContextWindow = 32768;

/// 达到此阈值时可移除较早的对话历史。
const kDefaultCompressionThreshold = 24576;

/// 可独立分配模型的任务。枚举名同时用于持久化。
enum AiCapability {
  /// 普通文字消息。
  text('文字对话'),

  /// 录音结束后的最终转写。
  asr('语音识别'),

  /// 照片和普通图片。
  vision('图片理解'),

  /// 整理语音转写文本。
  polish('语音润色'),

  /// 录制期间的本机字幕。
  captions('实时语音字幕'),

  /// 由模型决定要请求哪些业务工具。
  tools('AI 工具调用'),

  /// 识别业务意图。
  intent('意图识别'),

  /// 读取消费凭证，提交待确认条目。
  receipt('小票识别'),

  /// 可直接读取正文的文档。
  document('文本文档理解'),

  /// 需要视觉能力的文档。
  pdf('扫描件与 PDF'),

  /// 汇总用户指定的笔记。
  noteSummary('笔记总结'),

  /// 基于命中笔记回答问题。
  noteQa('笔记问答'),

  /// 独立的面试材料处理。
  interview('面试复盘'),

  /// 独立的公告整理。
  announcement('公告精简'),

  /// 本机向量检索。
  semantic('记忆语义检索'),

  /// 记忆分类。
  memoryClassify('记忆分类'),

  /// 提议偏好候选，仍须用户确认。
  preference('偏好提取'),

  /// 受预算与授权限制的后台回顾。
  review('后台思考'),

  /// 主动聊天的开场建议。
  opener('主动聊天');

  const AiCapability(this.label);

  /// 在设置页展示的名称。
  final String label;

  bool _local(String id) => switch (this) {
    asr => id == 'asr' || id == 'zipformer' || id == 'tinyasr',
    captions => id == 'zipformer' || id == 'tinyasr',
    semantic => id == 'bge',
    tools => false,
    _ => id == 'vl',
  };

  /// 分类与偏好须单独确认发送文字的接收方。
  bool get needsPermission =>
      this == intent || this == memoryClassify || this == preference;

  ModelFeature? get _feature => switch (this) {
    captions || semantic => null,
    asr => ModelFeature.asr,
    tools => ModelFeature.tools,
    vision || receipt || pdf => ModelFeature.vision,
    review || opener => ModelFeature.usage,
    _ => ModelFeature.text,
  };
}

/// 用户为单个模型声明的功能，仍受供应商协议限制。
enum ModelFeature {
  /// 能处理文本。
  text('文字'),

  /// 实际前台 SSE 接口。
  streaming('流式回复'),

  /// 能接收图像。
  vision('图片'),

  /// 能生成工具请求并处理结果。
  tools('工具调用'),

  /// 支持音频转写。
  asr('语音识别'),

  /// 能返回后台预算需要的用量。
  usage('用量回执');

  const ModelFeature(this.label);

  /// 在设置页展示的名称。
  final String label;
}

/// 录音转写请求的接口格式。
enum AsrAdapter {
  /// 兼容音频转写接口。
  transcriptions('音频转写', '/audio/transcriptions'),

  /// MiniMax 语音转文字接口。
  minimax('MiniMax', '/speech_to_text');

  const AsrAdapter(this.label, this.path);

  /// 在设置页展示的名称。
  final String label;

  /// 相对供应商基址的请求路径。
  final String path;
}

/// 文本服务的请求与响应协议。
enum AiProtocol {
  /// 兼容聊天补全的流式协议。
  chatCompletions,

  /// Anthropic Messages 协议。
  anthropicMessages,

  /// Responses 协议。
  responses,

  /// Google Interactions，仅支持文本。
  googleInteractions,

  /// Google generateContent 协议。
  googleGenerateContent,
}

/// 供应商表单的协议选项。
extension AiProtocolLabel on AiProtocol {
  /// 协议名称与对应路径。
  String get label => switch (this) {
    AiProtocol.chatCompletions => 'Chat Completions (/chat/completions)',
    AiProtocol.anthropicMessages => 'Anthropic Messages (/v1/messages)',
    AiProtocol.responses => 'Responses (/responses)',
    AiProtocol.googleInteractions => 'Google Interactions (/interactions)',
    AiProtocol.googleGenerateContent => 'Google generateContent',
  };
}

/// 供应商下的模型条目。
class PoolModel {
  /// 缺省只接受文本，其他能力需显式声明。
  const PoolModel({
    required this.id,
    this.enabled = true,
    this.features = const {ModelFeature.text},
    this.verified = const {},
    this.unsupported = const {},
  });

  /// 从存储读取模型和能力标签。
  factory PoolModel.fromJson(Map<String, Object?> json) => PoolModel(
    id: json['id'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    verified: _readFeatures(json['verified']),
    unsupported: _readFeatures(json['unsupported']),
    features: Set.unmodifiable(
      (json['features'] as List<Object?>? ?? ['text']).map(
        (name) => ModelFeature.values.byName(name as String),
      ),
    ),
  );

  static Set<ModelFeature> _readFeatures(Object? names) => Set.unmodifiable(
    (names as List<Object?>? ?? const []).map(
      (name) => ModelFeature.values.byName(name as String),
    ),
  );

  /// 检测通过的能力，未勾选的能力仍不可用于分配。
  final Set<ModelFeature> verified;

  /// 实际响应不符合应用使用的协议，连接错误不在此列。
  final Set<ModelFeature> unsupported;

  /// 持久化标识。
  final String id;

  /// 停用后所有相关分配失效。
  final bool enabled;

  /// 已声明的能力。
  final Set<ModelFeature> features;

  /// 序列化用于保存的非敏感配置。
  Map<String, Object?> toJson() => {
    'id': id,
    'enabled': enabled,
    'features': features.map((f) => f.name).toList(),
    'verified': verified.map((f) => f.name).toList(),
    'unsupported': unsupported.map((f) => f.name).toList(),
  };
}

/// 模型服务的连接配置，密钥单独保存。
class PoolProvider {
  /// 构造供应商及其可选模型。
  const PoolProvider({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.protocol,
    required this.models,
    this.contextWindow = kDefaultContextWindow,
    this.compressionThreshold = kDefaultCompressionThreshold,
    this._asrAdapter,
  });

  /// 按旧版本升级旧默认窗口，保留自定义值。
  factory PoolProvider.fromJson(
    Map<String, Object?> json, {
    bool legacy = false,
  }) {
    final window = json['contextWindow'] as int? ?? kDefaultContextWindow;
    final threshold =
        json['compressionThreshold'] as int? ?? kDefaultCompressionThreshold;
    final oldDefaults = legacy && window == 272 && threshold == 200;
    return PoolProvider(
      id: json['id'] as String,
      name: json['name'] as String,
      baseUrl: json['baseUrl'] as String,
      protocol: AiProtocol.values.byName(json['protocol'] as String),
      asrAdapter: json['asrAdapter'] == null
          ? null
          : AsrAdapter.values.byName(json['asrAdapter'] as String),
      models: List.unmodifiable(
        (json['models'] as List<Object?>).cast<Map<String, Object?>>().map(
          PoolModel.fromJson,
        ),
      ),
      contextWindow: oldDefaults ? kDefaultContextWindow : window,
      compressionThreshold: oldDefaults
          ? kDefaultCompressionThreshold
          : threshold,
    );
  }

  /// 持久化标识。
  final String id;

  /// 用户可编辑的供应商名称。
  final String name;

  /// 发送目标基址。
  final String baseUrl;

  /// 文本请求协议。
  final AiProtocol protocol;

  /// 包含停用模型的完整列表。
  final List<PoolModel> models;

  /// 请求上下文上限。
  final int contextWindow;

  /// 开始压缩历史的阈值。
  final int compressionThreshold;
  final AsrAdapter? _asrAdapter;

  /// 旧配置仅对已知的 MiniMax 主机使用专用接口。
  AsrAdapter get asrAdapter =>
      _asrAdapter ??
      (Uri.tryParse(baseUrl)?.host == 'api.minimaxi.com'
          ? AsrAdapter.minimax
          : AsrAdapter.transcriptions);

  PoolProvider _withModels(Iterable<PoolModel> models) => PoolProvider(
    id: id,
    name: name,
    baseUrl: baseUrl,
    protocol: protocol,
    asrAdapter: asrAdapter,
    contextWindow: contextWindow,
    compressionThreshold: compressionThreshold,
    models: List.unmodifiable(models),
  );

  /// 协议本身必须支持此能力，用户标注不能覆盖协议限制。
  bool allows(ModelFeature feature) => switch (feature) {
    ModelFeature.asr ||
    ModelFeature.streaming => protocol == AiProtocol.chatCompletions,
    ModelFeature.vision ||
    ModelFeature.tools => protocol != AiProtocol.googleInteractions,
    _ => true,
  };

  /// 序列化用于保存的非敏感配置。
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'baseUrl': baseUrl,
    'protocol': protocol.name,
    'asrAdapter': asrAdapter.name,
    'models': models.map((model) => model.toJson()).toList(),
    'contextWindow': contextWindow,
    'compressionThreshold': compressionThreshold,
  };
}

/// 每类操作独立授权。只允许模型提议本类动作。
enum ActionScope {
  /// 待办和独立闹钟。
  reminder('待办和闹钟', ['todo.add', 'alarm.set']),

  /// 新建和调整日程。
  schedule('日程', ['schedule.add', 'schedule.update']),

  /// 单笔收支。
  ledger('记账', ['ledger.add']),

  /// 笔记存取，不包含根据原文回答问题。
  notes('笔记', ['notes.query', 'notes.add', 'notes.append', 'notes.update']),

  /// 查询、登记物品及修改期限。
  expiry('物品', ['expiry.query', 'expiry.add', 'expiry.update']),

  /// 每日习惯及当日打卡和记量。
  habit('习惯', [
    'habit.add',
    'habit.query',
    'habit.check_in',
    'habit.water_log',
    'habit.exercise_log',
  ]),

  /// 查询、记录体重及经确认删除上月最高记录。
  weight('体重', ['weight.add', 'weight.query', 'weight.delete']),

  /// 查询睡眠和记录起止时间。
  sleep('睡眠', ['sleep.add', 'sleep.query']),

  /// 周期总预算的设置和查询。
  budget('预算', ['ledger.budget.set', 'ledger.budget.query']),

  /// 登记、查询与暂停或恢复订阅，不含账单操作。
  subscription('订阅', [
    'ledger.subscription.add',
    'ledger.subscription.query',
    'ledger.subscription.setActive',
  ]),

  /// 到点执行的本机任务，补跑另行确认。
  task('定时任务', [
    'scheduled_task.add',
    'scheduled_task.query',
    'scheduled_task.pause',
    'scheduled_task.resume',
    'scheduled_task.run',
  ]),

  /// 仅允许本机工具箱中的计算和查询。
  kit('工具箱', ['kit.calc', 'kit.finance', 'kit.text', 'kit.life']);

  const ActionScope(this.label, this.actions);

  /// 设置页展示名称。
  final String label;

  /// 本用途允许提议的工具编号。
  final List<String> actions;

  /// 沿用旧版待办的 reminderTarget，新增用途各自保存。
  String get key => '${name}Target';
}

/// 某一时刻的模型目录与任务分配。发送期间必须保持同一快照。
class ModelPoolConfig {
  /// 空配置没有任何云端授权。
  const ModelPoolConfig({
    this.providers = const [],
    this.assignments = const {},
    this.needsLegacyChoice = false,
    this.rulePreferences = false,
    this._actionScopes = const {},
    this._permissions = const {},
    this._revisions = const {},
  });

  /// 兼容旧版明确选择，损坏或未知版本的配置不允许外发。
  factory ModelPoolConfig.decode(String? raw, {bool protectLegacy = false}) {
    const blocked = ModelPoolConfig();
    if (raw == null) return const ModelPoolConfig(needsLegacyChoice: true);
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      final version = json['routingVersion'] as int? ?? 1;
      if (version < 1 || version > 4) return blocked;
      final providers = (json['providers'] as List<Object?>? ?? const [])
          .cast<Map<String, Object?>>()
          .map((row) => PoolProvider.fromJson(row, legacy: version < 3))
          .toList();
      if (providers.map((p) => p.id).toSet().length != providers.length) {
        return blocked;
      }
      var pool = ModelPoolConfig(providers: List.unmodifiable(providers));
      final rawAssignments =
          json['assignments'] as Map<String, Object?>? ?? const {};
      final modes = json['preferences'] as Map<String, Object?>? ?? const {};
      // 旧版未记录能力标签。仅恢复明确分配的语音、图片能力，不推断工具和后台权限。
      if (version < 3 && !(protectLegacy && version == 1)) {
        final additions = <PoolModel, Set<ModelFeature>>{};
        for (final cap in [AiCapability.asr, AiCapability.vision]) {
          final target = rawAssignments[cap.name];
          if (modes[cap.name] != 'cloud' || target is! String) continue;
          final match = pool._find(target);
          if (match == null || !match.$1.allows(cap._feature!)) continue;
          (additions[match.$2] ??= {}).add(cap._feature!);
        }
        if (additions.isNotEmpty) {
          pool = pool.copyWith(
            providers: List.unmodifiable(
              providers.map(
                (p) => p._withModels([
                  for (final model in p.models)
                    if (additions[model] case final features?)
                      PoolModel(
                        id: model.id,
                        enabled: model.enabled,
                        features: Set.unmodifiable({
                          ...model.features,
                          ...features,
                        }),
                      )
                    else
                      model,
                ]),
              ),
            ),
          );
        }
      }
      final choices = <AiCapability, String>{};
      for (final cap in AiCapability.values) {
        final value = rawAssignments[cap.name];
        if (version < 3) {
          if (!_oldLocal.containsKey(cap)) continue;
          final mode = modes[cap.name];
          if ((protectLegacy && version == 1) || mode == 'local') {
            choices[cap] = _oldLocal[cap]!;
            continue;
          }
          // 旧自动模式可能使用本机，不能直接继承为云端授权。
          if (mode != 'cloud') continue;
        }
        if (value is! String ||
            (version >= 3 && !value.contains('::')) ||
            !pool.supports(cap, value)) {
          continue;
        }
        choices[cap] = value.contains('::')
            ? value
            : '${pool._find(value)!.$1.id}::$value';
      }
      // v17 及更早版本可能为独立 ASR 补了默认文字标签。没有其他文字分配时，
      // 将这种不确定的组合退回纯语音，实际支持文字的模型可重新检测。
      if (choices[AiCapability.asr] case final String voice when version < 4) {
        final model = pool._find(voice)?.$2;
        if (model != null &&
            model.features.length == 2 &&
            model.features.contains(ModelFeature.text) &&
            choices.values.where((value) => value == voice).length == 1) {
          pool = pool.copyWith(
            providers: List.unmodifiable([
              for (final p in pool.providers)
                p._withModels([
                  for (final item in p.models)
                    if (identical(item, model))
                      PoolModel(id: item.id, features: const {ModelFeature.asr})
                    else
                      item,
                ]),
            ]),
          );
        }
      }
      final permissions = version == 4
          ? json['permissions'] as Map<String, Object?>?
          : null;
      final revisions = version == 4
          ? json['revisions'] as Map<String, Object?>?
          : null;
      pool = pool.copyWith(assignments: Map.unmodifiable(choices));
      return ModelPoolConfig(
        providers: pool.providers,
        assignments: pool.assignments,
        actionScopes: Set.unmodifiable({
          for (final scope in ActionScope.values)
            if (version == 4 &&
                pool._actionBinding != null &&
                json[scope.key] == pool._actionBinding)
              scope,
        }),
        rulePreferences: version < 4
            ? choices.containsKey(AiCapability.preference)
            : json['rulePreferences'] == true,
        permissions: Map.unmodifiable({
          for (final cap in choices.keys)
            if (permissions?[cap.name] case final String value
                when value == pool._recipient(cap))
              cap: value,
        }),
        revisions: Map.unmodifiable({
          for (final cap in AiCapability.values)
            if (revisions?[cap.name] case final int revision when revision > 0)
              cap: revision,
        }),
      );
    } on Object {
      return blocked;
    }
  }

  /// 已添加的供应商。
  final List<PoolProvider> providers;

  /// 显式绑定的供应商和模型，或本机模型。
  final Map<AiCapability, String> assignments;

  /// 只供设置页显示未迁移的旧单密钥服务。任何能力都必须显式分配。
  final bool needsLegacyChoice;

  /// 读取配置，偏好未就绪时保持无分配。
  static ModelPoolConfig read(SettingsPrefs? prefs) {
    if (prefs == null || prefs is UnavailableSettingsPrefs) {
      return const ModelPoolConfig();
    }
    try {
      final legacy = prefs.getString('local_ai_mode_v1');
      return ModelPoolConfig.decode(
        prefs.getString(kModelPoolPref),
        protectLegacy:
            legacy != null &&
            !const {'cloud', 'auto', 'hybrid'}.contains(legacy),
      );
    } on Object {
      return const ModelPoolConfig();
    }
  }

  /// 明确的偏好可只由本机规则识别，无需分配模型。
  final bool rulePreferences;
  final Set<ActionScope> _actionScopes;

  /// 优先使用专门分配的意图模型。未分配时才使用工具模型。
  AiCapability get actionCapability =>
      assignmentFor(AiCapability.intent) != null
      ? AiCapability.intent
      : AiCapability.tools;

  String? get _actionBinding {
    final cap = actionCapability;
    final target = assignmentFor(cap);
    final provider = providerFor(cap);
    return target == null
        ? null
        : jsonEncode([
            cap.name,
            target,
            provider?.baseUrl,
            provider?.protocol.name,
          ]);
  }

  /// 仅在用户为当前接收方明确开启后，才将原先本机处理的指令交给模型。
  bool allowsAction(ActionScope scope) =>
      _actionScopes.contains(scope) && permits(actionCapability);

  /// 是否授权当前模型理解待办与闹钟。
  bool get aiReminders => allowsAction(ActionScope.reminder);

  /// 是否开启任一业务草稿。
  bool get hasAiActions =>
      _actionScopes.isNotEmpty && permits(actionCapability);

  /// 单独设置待办和闹钟，保留其他用途。
  ModelPoolConfig withAiReminders(bool enabled) => withActions({
    ..._actionScopes.where((s) => s != ActionScope.reminder),
    if (enabled) ActionScope.reminder,
  });

  /// 完整替换本接收方的草稿授权。
  ModelPoolConfig withActions(Set<ActionScope> scopes) => _copy(
    actionScopes: permits(actionCapability)
        ? Set.unmodifiable(scopes)
        : const {},
  );
  final Map<AiCapability, String> _permissions;
  final Map<AiCapability, int> _revisions;

  String? _recipient(AiCapability cap) {
    if (!cap.needsPermission) return null;
    final provider = providerFor(cap);
    return provider == null
        ? null
        : jsonEncode([
            assignmentFor(cap),
            provider.baseUrl,
            provider.protocol.name,
          ]);
  }

  /// 独立资料许可跟随具体的模型和连接，后台资料仍由后台预算单独核对。
  bool permits(AiCapability cap) {
    if (assignmentFor(cap) == null) return false;
    final key = _recipient(cap);
    return key == null || _permissions[cap] == key;
  }

  /// 授权仅适用于当前已分配的云端模型。
  ModelPoolConfig withPermission(AiCapability cap, bool granted) {
    final permissions = {..._permissions}..remove(cap);
    final key = _recipient(cap);
    if (granted && key != null) permissions[cap] = key;
    final next = _copy(permissions: Map.unmodifiable(permissions));
    return cap == actionCapability && !next.permits(cap)
        ? next.withActions(const {})
        : next;
  }

  /// 创建独立的新配置，接收方改变时清除原授权。
  ModelPoolConfig copyWith({
    List<PoolProvider>? providers,
    Map<AiCapability, String>? assignments,
    bool? rulePreferences,
  }) {
    final next = ModelPoolConfig(
      providers: providers ?? this.providers,
      assignments: assignments ?? this.assignments,
      rulePreferences: rulePreferences ?? this.rulePreferences,
      revisions: _revisions,
    );

    return next._copy(
      actionScopes: _actionBinding == next._actionBinding
          ? _actionScopes
          : const {},
      permissions: Map.unmodifiable({
        for (final entry in _permissions.entries)
          if (entry.value == next._recipient(entry.key)) entry.key: entry.value,
      }),
    );
  }

  ModelPoolConfig _copy({
    Set<ActionScope>? actionScopes,
    Map<AiCapability, String>? permissions,
    Map<AiCapability, int>? revisions,
  }) => ModelPoolConfig(
    providers: providers,
    assignments: assignments,
    rulePreferences: rulePreferences,
    actionScopes: actionScopes ?? _actionScopes,
    permissions: permissions ?? _permissions,
    revisions: revisions ?? _revisions,
  );

  Object _binding(AiCapability cap) {
    final provider = providerFor(cap);
    final target = assignmentFor(cap);
    return (
      target,
      provider?.baseUrl,
      provider?.protocol,
      cap == AiCapability.asr ? provider?.asrAdapter : null,
      cap == AiCapability.asr ? null : provider?.contextWindow,
      cap == AiCapability.asr ? null : provider?.compressionThreshold,
      permits(cap),
      cap == AiCapability.preference && rulePreferences,
      cap == actionCapability
          ? ActionScope.values.where(allowsAction).join(',')
          : '',
    );
  }

  /// 只跟踪本轮实际依赖。切走再切回也会使在途请求失效。
  bool sameTargets(ModelPoolConfig next, Iterable<AiCapability> caps) =>
      identical(this, next) ||
      caps.every(
        (cap) =>
            _revisions[cap] == next._revisions[cap] &&
            _binding(cap) == next._binding(cap),
      );

  ModelPoolConfig _after(ModelPoolConfig previous) => _copy(
    revisions: Map.unmodifiable({
      for (final cap in AiCapability.values)
        if (previous._binding(cap) != _binding(cap))
          cap: (previous._revisions[cap] ?? 0) + 1
        else if (previous._revisions[cap] != null)
          cap: previous._revisions[cap]!,
    }),
  );

  /// 展示旧模型供用户选择。原先的自动路由和开关都不代表允许上传。
  ModelPoolConfig withLegacyProvider({required bool asr}) {
    if (!needsLegacyChoice) return this;
    return copyWith(
      providers: [
        legacyProvider._withModels([
          ...legacyProvider.models,
          if (asr) const PoolModel(id: kAsrModel, features: {ModelFeature.asr}),
        ]),
      ],
    );
  }

  /// 指定任务是否已分配可用的云端模型。
  bool hasCloudModel(AiCapability capability) =>
      providerFor(capability) != null;

  // 旧版裸模型名仅匹配唯一供应商，计入已停用的同名模型，避免改发给另一家。
  (PoolProvider, PoolModel)? _find(String assignment) {
    final split = assignment.indexOf('::');
    final providerId = split == -1 ? null : assignment.substring(0, split);
    final id = split == -1 ? assignment : assignment.substring(split + 2);
    if (id.trim().isEmpty || providerId == 'local') return null;
    (PoolProvider, PoolModel)? found;
    for (final provider in providers) {
      if (providerId != null && provider.id != providerId) continue;
      for (final model in provider.models) {
        if (model.id != id) continue;
        if (found != null ||
            !model.enabled ||
            provider.id.trim().isEmpty ||
            provider.id == 'local' ||
            provider.id.contains('::')) {
          return null;
        }
        found = (provider, model);
      }
    }
    return found;
  }

  /// 核对协议、模型能力和启用状态，本机安装情况由运行时检查。
  bool supports(AiCapability cap, String assignment) {
    if (assignment.startsWith('local::')) {
      return cap._local(assignment.substring(7));
    }
    final feature = cap._feature;
    final match = _find(assignment);
    if (feature == null || match == null) return false;
    final (provider, model) = match;
    if (provider.protocol == AiProtocol.chatCompletions &&
        feature != ModelFeature.asr &&
        feature != ModelFeature.usage &&
        model.unsupported.contains(ModelFeature.streaming) &&
        !model.features.contains(ModelFeature.streaming)) {
      return false;
    }
    return provider.allows(feature) &&
        model.features.contains(feature) &&
        (feature == ModelFeature.asr ||
            model.features.contains(ModelFeature.text));
  }

  /// 供分配页解释不可选的云端模型，协议不兼容时不诱导手工勾选。
  String? unavailableReason(
    AiCapability cap,
    PoolProvider provider,
    PoolModel model,
  ) {
    final feature = cap._feature;
    if (feature == null) return '仅支持本机模型';
    if (!provider.allows(feature)) return '当前协议不支持${feature.label}';
    if (!model.enabled) return '模型未启用';
    for (final required in {
      if (feature != ModelFeature.asr) ModelFeature.text,
      feature,
    }) {
      if (model.features.contains(required)) continue;
      if (model.unsupported.contains(required)) return '${required.label}检测未通过';
      if (model.verified.contains(required)) return '${required.label}未启用';
      return '尚未确认${required.label}能力';
    }
    if (supports(cap, '${provider.id}::${model.id}')) return null;
    if (model.unsupported.contains(ModelFeature.streaming)) return '流式回复检测未通过';
    return '模型标识无效或重复';
  }

  /// 返回完整目标，缺失、歧义或不可用时返回空。
  String? assignmentFor(AiCapability cap) {
    final assignment = assignments[cap];
    if (assignment == null || !supports(cap, assignment)) return null;
    if (assignment.contains('::')) return assignment;
    return '${_find(assignment)!.$1.id}::$assignment';
  }

  /// 仅本机任务返回运行时模型编号。
  String? localFor(AiCapability cap) {
    final assignment = assignmentFor(cap);
    return assignment != null && assignment.startsWith('local::')
        ? assignment.substring(7)
        : null;
  }

  /// 是否明确分配了本机模型。
  bool isLocal(AiCapability cap) => localFor(cap) != null;

  /// 仅云端任务返回供应商。
  PoolProvider? providerFor(AiCapability cap) {
    final assignment = assignmentFor(cap);
    return assignment == null ? null : _find(assignment)?.$1;
  }

  /// 返回分配给任务的实际模型编号。
  String? modelFor(AiCapability cap) {
    final assignment = assignmentFor(cap);
    return assignment?.substring(assignment.indexOf('::') + 2);
  }

  /// 序列化用于保存的非敏感配置。
  Map<String, Object?> toJson() => {
    'routingVersion': 4,
    'rulePreferences': rulePreferences,
    for (final scope in ActionScope.values)
      if (allowsAction(scope)) scope.key: _actionBinding,
    'permissions': {
      for (final e in _permissions.entries)
        if (e.value == _recipient(e.key)) e.key.name: e.value,
    },
    'revisions': {for (final e in _revisions.entries) e.key.name: e.value},
    'providers': providers.map((provider) => provider.toJson()).toList(),
    'assignments': {
      for (final cap in AiCapability.values)
        if (assignmentFor(cap) case final String target) cap.name: target,
    },
  };

  /// 仅保存有效的明确分配。
  String encode() => jsonEncode(toJson());

  static const Map<AiCapability, String> _oldLocal = {
    AiCapability.text: 'local::vl',
    AiCapability.vision: 'local::vl',
    AiCapability.polish: 'local::vl',
    AiCapability.asr: 'local::asr',
  };
}

/// 旧版单密钥对应的服务。
const legacyProvider = PoolProvider(
  id: 'legacy',
  name: 'MiniMax',
  baseUrl: kLlmBaseUrl,
  protocol: AiProtocol.chatCompletions,
  models: [
    PoolModel(
      id: kLlmModel,
      features: {ModelFeature.text, ModelFeature.tools, ModelFeature.usage},
    ),
  ],
);

/// 添加供应商时可选的地址模板。
const providerPresets =
    <String, ({String name, String baseUrl, AiProtocol protocol})>{
      'qwen': (
        name: '阿里云 · 通义千问',
        baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
        protocol: AiProtocol.chatCompletions,
      ),
      'glm': (
        name: '智谱 · GLM',
        baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
        protocol: AiProtocol.chatCompletions,
      ),
      'minimax': (
        name: 'MiniMax',
        baseUrl: kLlmBaseUrl,
        protocol: AiProtocol.chatCompletions,
      ),
    };

/// 当前模型池。
final modelPoolProvider = NotifierProvider<ModelPoolNotifier, ModelPoolConfig>(
  ModelPoolNotifier.new,
);

/// 统一保存配置和更新后台授权版本。
class ModelPoolNotifier extends Notifier<ModelPoolConfig> {
  @override
  ModelPoolConfig build() {
    final prefs = ref.watch(settingsPrefsProvider).value;
    return ModelPoolConfig.read(prefs);
  }

  /// 写入成功后发布不可变快照。
  Future<bool> save(ModelPoolConfig value) async {
    try {
      final prefs = await ref.read(settingsPrefsProvider.future);
      if (prefs is UnavailableSettingsPrefs) return false;
      (String?, String?, AiProtocol?) destination(
        ModelPoolConfig config,
        AiCapability cap,
      ) {
        final provider = config.providerFor(cap);
        return (
          config.assignmentFor(cap),
          provider?.baseUrl,
          provider?.protocol,
        );
      }

      final previous = ModelPoolConfig.read(prefs);
      value = ModelPoolConfig.decode(value.encode())._after(previous);
      if (prefs.getString(SettingsPrefKeys.backgroundBudget) != null &&
          const [AiCapability.review, AiCapability.opener].any(
            (cap) => destination(previous, cap) != destination(value, cap),
          )) {
        final epoch =
            int.tryParse(prefs.getString(kReviewDestinationEpoch) ?? '') ?? 0;
        if (!await prefs.trySetString(
          kReviewDestinationEpoch,
          '${epoch + 1}',
        )) {
          return false;
        }
      }
      if (!await prefs.trySetString(kModelPoolPref, value.encode())) {
        return false;
      }
    } on Object {
      return false;
    }
    state = value;
    return true;
  }
}

/// 发送前检查绑定和当前快照的模型客户端。
final poolLlmClientProvider = Provider<LlmClient>((ref) => _PoolLlmClient(ref));

class _PoolLlmClient implements LlmClient {
  _PoolLlmClient(this.ref);
  final Ref ref;

  @override
  Stream<LlmEvent> chat(LlmRequest request) {
    final config =
        request.pinnedPool ?? ref.read<ModelPoolConfig>(modelPoolProvider);
    final lastUser = request.messages.lastIndexWhere((m) => m.role == 'user');
    final images =
        lastUser >= 0 && request.messages[lastUser].images.isNotEmpty;
    final capability =
        request.capability ??
        switch (request.purpose) {
          LlmPurpose.text => images ? AiCapability.vision : AiCapability.text,
          LlmPurpose.vision => AiCapability.vision,
          LlmPurpose.polish => AiCapability.polish,
        };
    final watch = Stopwatch();
    var recorded = false;
    void record(ModelCallStatus status, [int? tokens, double? costCny]) {
      if (recorded) return;
      recorded = true;
      modelCalls.record(
        config,
        capability,
        status,
        tokens: tokens,
        costCny: costCny,
        operationId: request.operationId,
        elapsed: watch.elapsed,
      );
    }

    final target = config.assignmentFor(capability);
    final provider = config.providerFor(capability);
    final needsTools =
        request.tools.isNotEmpty ||
        request.messages.any((m) => m.role == 'tool' || m.toolCalls.isNotEmpty);
    var cancelled = false;
    bool current() {
      if (!ref.mounted || cancelled) return false;
      final live = ref.read(modelPoolProvider);
      return config.sameTargets(live, [capability]) &&
          (!images ||
              target != null &&
                  config.supports(AiCapability.vision, target) &&
                  live.supports(AiCapability.vision, target)) &&
          (!needsTools ||
              target != null &&
                  config.supports(AiCapability.tools, target) &&
                  live.supports(AiCapability.tools, target));
    }

    final forbidden =
        capability == AiCapability.review ||
        capability == AiCapability.opener ||
        provider != null && !config.permits(capability);
    if (!current() ||
        target == null ||
        provider == null ||
        capability == AiCapability.asr ||
        forbidden) {
      record(ModelCallStatus.blocked);
      return Stream.value(
        Fail(
          !current() || forbidden ? const OutboundBlocked() : LlmError.noKey,
        ),
      );
    }
    final store = ref.read(secureSecretStoreProvider);
    final slot = provider.id == 'legacy'
        ? kSecureApiKey
        : '$kModelPoolSecretPrefix${provider.id}';
    final model = config.modelFor(capability)!;
    var permitted = false;
    var dispatched = false;
    final client = DioLlmClient(
      keyProvider: () async {
        if (!current()) return null;
        final key = await store.read(slot);
        if (!current()) return null;
        try {
          await request.beforeDispatch?.call();
          permitted = true;
          if (current() && key != null && key.trim().isNotEmpty) {
            dispatched = true;
          }
          return key;
        } on Object {
          return null;
        }
      },
      canSend: () => permitted && current(),
      baseUrl: provider.baseUrl,
      model: model,
      protocol: provider.protocol.name,
    );
    late final StreamSubscription<LlmEvent> subscription;
    late final StreamController<LlmEvent> output;
    output = StreamController<LlmEvent>(
      onListen: () {
        watch.start();
        subscription = client
            .chat(
              LlmRequest(
                model: model,
                operationId: request.operationId,
                messages: request.messages,
                tools: request.tools,
                stream: request.stream,
                purpose: request.purpose,
              ),
            )
            .listen(
              (event) {
                if (event is Done) {
                  record(ModelCallStatus.success, event.tokens, event.costCny);
                } else if (event is Fail) {
                  record(
                    event.error is OutboundBlocked || event.error is NoKey
                        ? ModelCallStatus.blocked
                        : ModelCallStatus.failed,
                  );
                }
                output.add(event);
              },
              onError: output.addError,
              onDone: output.close,
            );
      },
      onPause: () => subscription.pause(),
      onResume: () => subscription.resume(),
      onCancel: () {
        cancelled = true;
        record(
          dispatched ? ModelCallStatus.cancelled : ModelCallStatus.skipped,
        );
        unawaited(subscription.cancel());
      },
    );
    return output.stream;
  }
}
