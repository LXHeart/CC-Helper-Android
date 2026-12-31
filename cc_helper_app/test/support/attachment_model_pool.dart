import 'package:cc_helper_app/settings/model_pool.dart';

/// 附件链路测试明确分配图片模型。密钥有无仍由各用例提供的 KeyStore 决定。
class AttachmentModelPool extends ModelPoolNotifier {
  @override
  ModelPoolConfig build() => const ModelPoolConfig(
    rulePreferences: true,
    providers: [
      PoolProvider(
        id: 'legacy',
        name: '测试服务',
        baseUrl: 'https://example.invalid',
        protocol: AiProtocol.chatCompletions,
        models: [
          PoolModel(
            id: 'text',
            features: {ModelFeature.text, ModelFeature.tools},
          ),
          PoolModel(
            id: 'vision',
            features: {
              ModelFeature.text,
              ModelFeature.vision,
              ModelFeature.tools,
            },
          ),
          PoolModel(id: 'voice', features: {ModelFeature.asr}),
        ],
      ),
    ],
    assignments: {
      AiCapability.tools: 'legacy::text',
      AiCapability.preference: 'legacy::text',
      AiCapability.pdf: 'legacy::vision',
      AiCapability.document: 'legacy::vision',
      AiCapability.noteQa: 'legacy::vision',
      AiCapability.noteSummary: 'legacy::vision',
      AiCapability.text: 'legacy::text',
      AiCapability.vision: 'legacy::vision',
      AiCapability.asr: 'legacy::voice',
      AiCapability.polish: 'legacy::text',
    },
  ).withPermission(AiCapability.preference, true);
}
