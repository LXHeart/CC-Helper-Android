import 'package:cc_helper_app/agent/notes_egress.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// 预置历史消息也必须声明发往哪个模型，避免把来源未知的旧会话用作上下文。
const scriptedEndpoint = NotesEgressEndpoint(
  providerId: 'legacy',
  baseUrl: 'https://example.invalid',
  model: 'chat',
);

/// 为模拟客户端显式选择同一文字模型。密钥是否可用由各测试独立设置。
final Override scriptedChatModels = scriptedChatAt(scriptedEndpoint);

Override scriptedChatAt(NotesEgressEndpoint endpoint) =>
    modelPoolProvider.overrideWith(() => _ScriptedPool(endpoint));

class _ScriptedPool extends ModelPoolNotifier {
  _ScriptedPool(this.endpoint);
  final NotesEgressEndpoint endpoint;

  @override
  ModelPoolConfig build() => ModelPoolConfig(
    rulePreferences: true,
    providers: [
      PoolProvider(
        id: endpoint.providerId,
        name: '测试服务',
        baseUrl: endpoint.baseUrl,
        protocol: AiProtocol.values.byName(endpoint.protocol),
        models: [
          PoolModel(
            id: endpoint.model,
            features: const {ModelFeature.text, ModelFeature.tools},
          ),
        ],
      ),
    ],
    assignments: {
      for (final cap in const [
        AiCapability.text,
        AiCapability.tools,
        AiCapability.preference,
        AiCapability.document,
        AiCapability.noteSummary,
        AiCapability.noteQa,
        AiCapability.interview,
        AiCapability.announcement,
      ])
        cap: '${endpoint.providerId}::${endpoint.model}',
    },
  ).withPermission(AiCapability.preference, true);
}
