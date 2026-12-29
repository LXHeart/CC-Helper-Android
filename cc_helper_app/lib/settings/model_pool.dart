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
    this.legacyKey = false,
  });
  final List<PoolProvider> providers;
  final Map<AiCapability, String> assignments;
  final bool legacyKey;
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
      return ModelPoolConfig(providers: providers, assignments: assignments);
    } on Object {
      return const ModelPoolConfig();
    }
  }
  String encode() => jsonEncode(toJson());
}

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
    final saved = ModelPoolConfig.decode(prefs?.getString(kModelPoolPref));
    if (saved.providers.isNotEmpty) return saved;
    return const ModelPoolConfig();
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
    if (ref.read(aiModeProvider) == AiMode.local) {
      return Stream.value(const Fail(LlmError.noKey));
    }
    final config = ref.read(modelPoolProvider);
    final capability = switch (request.purpose) {
      LlmPurpose.text =>
        request.messages.any((message) => message.images.isNotEmpty)
            ? AiCapability.vision
            : AiCapability.text,
      LlmPurpose.vision => AiCapability.vision,
      LlmPurpose.polish => AiCapability.polish,
    };
    final provider = config.providerFor(capability);
    if (provider == null) {
      final fallback =
          config.providerFor(AiCapability.text) ??
          const PoolProvider(
            id: 'legacy',
            name: 'MiniMax',
            baseUrl: kLlmBaseUrl,
            protocol: AiProtocol.chatCompletions,
            models: [PoolModel(id: kLlmModel)],
          );
      return _client(fallback).chat(
        LlmRequest(
          model: config.modelFor(AiCapability.text) ?? kLlmModel,
          messages: request.messages,
          tools: request.tools,
          stream: request.stream,
          purpose: request.purpose,
        ),
      );
    }
    return _client(provider).chat(
      LlmRequest(
        model: config.modelFor(capability) ?? kLlmModel,
        messages: request.messages,
        tools: request.tools,
        stream: request.stream,
        purpose: request.purpose,
      ),
    );
  }

  DioLlmClient _client(PoolProvider provider) {
    final secretStore = ref.read(secureSecretStoreProvider);
    final keySlot = '$kModelPoolSecretPrefix${provider.id}';
    return DioLlmClient(
      keyProvider: () async {
        if (!ref.mounted || ref.read(aiModeProvider) == AiMode.local)
          return null;
        final key = await secretStore.read(
          provider.id == 'legacy' ? kSecureApiKey : keySlot,
        );
        return ref.mounted && ref.read(aiModeProvider) != AiMode.local
            ? key
            : null;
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
