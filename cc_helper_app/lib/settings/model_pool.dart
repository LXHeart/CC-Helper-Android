import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/dio_llm_client.dart';
import '../ai/key_store.dart';
import '../ai/llm_client.dart';
import 'secure_secret_store.dart';
import 'settings_store.dart';
import '../local_agent/routing.dart';

/// Rotate on a change to the text destination so returning to a previous
/// service cannot revive an earlier permission to send personal data.
const kReviewDestinationEpoch = 'cc_helper.review_destination_epoch';
const String kModelPoolPref = 'cc_helper.ai_model_pool';
const String kModelPoolSecretPrefix = 'cc_helper.ai_provider.';

enum AiCapability { text, asr, vision, polish }

enum AiProtocol {
  chatCompletions,
  anthropicMessages,
  responses,
  googleInteractions,
  googleGenerateContent,
}

extension AiProtocolLabel on AiProtocol {
  String get label => switch (this) {
    AiProtocol.chatCompletions => 'Chat Completions (/chat/completions)',
    AiProtocol.anthropicMessages => 'Anthropic Messages (/v1/messages)',
    AiProtocol.responses => 'Responses (/responses)',
    AiProtocol.googleInteractions => 'Google Interactions (/interactions)',
    AiProtocol.googleGenerateContent => 'Google generateContent',
  };
}

class PoolModel {
  const PoolModel({required this.id, this.enabled = true});
  final String id;
  final bool enabled;
  Map<String, Object?> toJson() => {'id': id, 'enabled': enabled};
  factory PoolModel.fromJson(Map<String, Object?> json) => PoolModel(
    id: json['id'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
  );
}

class PoolProvider {
  const PoolProvider({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.protocol,
    required this.models,
    this.contextWindow = 272,
    this.compressionThreshold = 200,
  });
  final String id;
  final String name;
  final String baseUrl;
  final AiProtocol protocol;
  final List<PoolModel> models;
  final int contextWindow;
  final int compressionThreshold;
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'baseUrl': baseUrl,
    'protocol': protocol.name,
    'models': models.map((model) => model.toJson()).toList(),
    'contextWindow': contextWindow,
    'compressionThreshold': compressionThreshold,
  };
  factory PoolProvider.fromJson(Map<String, Object?> json) => PoolProvider(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    baseUrl: json['baseUrl'] as String? ?? '',
    protocol:
        AiProtocol.values
            .where((value) => value.name == json['protocol'])
            .firstOrNull ??
        AiProtocol.chatCompletions,
    models: (json['models'] as List<Object?>? ?? const [])
        .whereType<Map<String, Object?>>()
        .map(PoolModel.fromJson)
        .toList(),
    contextWindow: json['contextWindow'] as int? ?? 272,
    compressionThreshold: json['compressionThreshold'] as int? ?? 200,
  );
}

class ModelPoolConfig {
  const ModelPoolConfig({
    this.providers = const [],
    this.assignments = const {},
    this.preferences = const {},
  });
  final List<PoolProvider> providers;
  final Map<AiCapability, String> assignments;

  /// 各项处理方式与云端模型分别保存，旧版分配默认沿用自动选择。
  final Map<AiCapability, AiMode> preferences;

  /// 自动混合下的选择。
  AiMode preference(AiCapability capability) =>
      preferences[capability] ?? AiMode.auto;

  /// 只有自动混合读取逐项偏好。两种全局限制仅覆盖生效值。
  AiMode modeFor(AiMode global, AiCapability capability) =>
      global == AiMode.auto ? preference(capability) : global;

  /// 保留未编辑的供应商、模型分配和处理方式。
  ModelPoolConfig copyWith({
    List<PoolProvider>? providers,
    Map<AiCapability, String>? assignments,
    Map<AiCapability, AiMode>? preferences,
  }) => ModelPoolConfig(
    providers: providers ?? this.providers,
    assignments: assignments ?? this.assignments,
    preferences: preferences ?? this.preferences,
  );

  /// 旧版单密钥仅为有默认分配的功能提供服务。
  bool hasCloudModel(AiCapability capability, {bool legacyAsr = false}) {
    if (providers.isNotEmpty || assignments.isNotEmpty) {
      return providerFor(capability) != null;
    }
    return capability == AiCapability.text ||
        capability == AiCapability.polish ||
        (capability == AiCapability.asr && legacyAsr);
  }

  /// 录音和文字分别授权，自动模式延续原有的本机优先规则。
  bool canUseVoiceCloud(
    AiCapability capability,
    AiMode global,
    Set<String>? models, {
    bool legacyAsr = false,
  }) {
    if (!hasCloudModel(capability, legacyAsr: legacyAsr)) return false;
    final mode = modeFor(global, capability);
    if (capability == AiCapability.polish &&
        mode == AiMode.auto &&
        preference(AiCapability.asr) == AiMode.local) {
      return false;
    }
    return allowCloudVoice(mode, models);
  }

  PoolProvider? providerFor(AiCapability capability) {
    final assigned = assignments[capability];
    if (assigned == null) return null;
    final parts = assigned.split('::');
    final providerId = parts.length == 2 ? parts.first : null;
    final modelId = parts.length == 2 ? parts.last : assigned;
    for (final provider in providers) {
      if ((providerId == null || provider.id == providerId) &&
          provider.models.any(
            (model) => model.enabled && model.id == modelId,
          )) {
        return provider;
      }
    }
    return null;
  }

  String? modelFor(AiCapability capability) =>
      assignments[capability]?.split('::').last;

  String? assignmentFor(AiCapability capability) => assignments[capability];
  int? contextWindowFor(AiCapability capability) =>
      providerFor(capability)?.contextWindow;
  int? compressionThresholdFor(AiCapability capability) =>
      providerFor(capability)?.compressionThreshold;
  Map<String, Object?> toJson() => {
    'providers': providers.map((provider) => provider.toJson()).toList(),
    if (preferences.isNotEmpty)
      'preferences': {
        for (final entry in preferences.entries)
          entry.key.name: entry.value.name,
      },
    'assignments': {
      for (final entry in assignments.entries) entry.key.name: entry.value,
    },
  };
  factory ModelPoolConfig.decode(String? raw) {
    if (raw == null || raw.isEmpty) return const ModelPoolConfig();
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      final providers = (json['providers'] as List<Object?>? ?? const [])
          .whereType<Map<String, Object?>>()
          .map(PoolProvider.fromJson)
          .toList();
      final rawAssignments =
          json['assignments'] as Map<String, Object?>? ?? const {};
      final assignments = <AiCapability, String>{};
      for (final capability in AiCapability.values) {
        final model = rawAssignments[capability.name];
        if (model is String && model.isNotEmpty)
          assignments[capability] = model;
      }
      final rawPreferences = json['preferences'];
      final preferences = <AiCapability, AiMode>{};
      if (rawPreferences != null) {
        for (final capability in AiCapability.values) {
          if (rawPreferences is Map &&
              !rawPreferences.containsKey(capability.name)) {
            continue;
          }
          final name = rawPreferences is Map
              ? rawPreferences[capability.name]
              : null;
          preferences[capability] =
              AiMode.values.where((p) => p.name == name).firstOrNull ??
              AiMode.local;
        }
      }
      return ModelPoolConfig(
        providers: providers,
        assignments: assignments,
        preferences: preferences,
      );
    } on Object {
      return const ModelPoolConfig();
    }
  }
  String encode() => jsonEncode(toJson());
}

/// 旧版单密钥对应的服务。
const legacyProvider = PoolProvider(
  id: 'legacy',
  name: 'MiniMax',
  baseUrl: kLlmBaseUrl,
  protocol: AiProtocol.chatCompletions,
  models: [PoolModel(id: kLlmModel)],
);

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

final modelPoolProvider = NotifierProvider<ModelPoolNotifier, ModelPoolConfig>(
  ModelPoolNotifier.new,
);

class ModelPoolNotifier extends Notifier<ModelPoolConfig> {
  @override
  ModelPoolConfig build() {
    final prefs = ref.watch(settingsPrefsProvider).value;
    return ModelPoolConfig.decode(prefs?.getString(kModelPoolPref));
  }

  /// 全局模式单独写入，完成后通知聊天和语音入口，即使设置页已经关闭。
  Future<bool> saveMode(AiMode mode) async {
    try {
      final prefs = await ref.read(settingsPrefsProvider.future);
      if (!await prefs.trySetString(modeKey, mode.name)) return false;
      if (ref.mounted) ref.invalidate(aiModeProvider);
      return true;
    } on Object {
      return false;
    }
  }

  Future<bool> save(ModelPoolConfig value) async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    try {
      (String?, String?, AiProtocol?) destination(ModelPoolConfig config) {
        final provider = config.providerFor(AiCapability.text);
        return (
          config.assignmentFor(AiCapability.text),
          provider?.baseUrl,
          provider?.protocol,
        );
      }

      final previous = ModelPoolConfig.decode(prefs.getString(kModelPoolPref));
      if (prefs.getString(SettingsPrefKeys.backgroundBudget) != null &&
          destination(previous) != destination(value)) {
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

final poolLlmClientProvider = Provider<LlmClient>((ref) => _PoolLlmClient(ref));

class _PoolLlmClient implements LlmClient {
  _PoolLlmClient(this.ref);
  final Ref ref;
  @override
  Stream<LlmEvent> chat(LlmRequest request) {
    final config = ref.read(modelPoolProvider);
    final capability = switch (request.purpose) {
      LlmPurpose.text =>
        request.messages.any((message) => message.images.isNotEmpty)
            ? AiCapability.vision
            : AiCapability.text,
      LlmPurpose.vision => AiCapability.vision,
      LlmPurpose.polish => AiCapability.polish,
    };
    if (!_allowed(config, capability)) {
      return Stream.value(const Fail(LlmError.noKey));
    }
    final provider = config.providerFor(capability) ?? legacyProvider;
    return _client(provider, capability, config).chat(
      LlmRequest(
        model: config.modelFor(capability) ?? kLlmModel,
        messages: request.messages,
        tools: request.tools,
        stream: request.stream,
        purpose: request.purpose,
      ),
    );
  }

  bool _allowed(ModelPoolConfig config, AiCapability capability) {
    if (!ref.mounted || !identical(ref.read(modelPoolProvider), config)) {
      return false;
    }
    final mode = ref.read(aiModeProvider);
    if (capability == AiCapability.polish) {
      return config.canUseVoiceCloud(
        capability,
        mode,
        ref.read(activeModelsProvider).value,
      );
    }
    return config.modeFor(mode, capability) != AiMode.local &&
        config.hasCloudModel(capability);
  }

  DioLlmClient _client(
    PoolProvider provider,
    AiCapability capability,
    ModelPoolConfig config,
  ) {
    final secretStore = ref.read(secureSecretStoreProvider);
    final keySlot = '$kModelPoolSecretPrefix${provider.id}';
    return DioLlmClient(
      keyProvider: () async {
        if (!_allowed(config, capability)) return null;
        final key = await secretStore.read(
          provider.id == 'legacy' ? kSecureApiKey : keySlot,
        );
        return _allowed(config, capability) ? key : null;
      },
      baseUrl: provider.baseUrl,
      model: provider.models.firstOrNull?.id ?? kLlmModel,
      protocol: provider.protocol.name,
    );
  }
}

class UnavailablePoolKeyStore implements KeyStore {
  const UnavailablePoolKeyStore();
  @override
  String? get currentKey => null;
  @override
  bool get hasKey => false;
  @override
  Future<void> ensureLoaded() async {}
}
