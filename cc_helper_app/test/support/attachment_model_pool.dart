import 'package:cc_helper_app/settings/model_pool.dart';

/// 附件链路测试明确分配图片模型。密钥有无仍由各用例提供的 KeyStore 决定。
class AttachmentModelPool extends ModelPoolNotifier {
  @override
  ModelPoolConfig build() => const ModelPoolConfig(
    providers: [
      PoolProvider(
        id: 'legacy',
        name: '测试服务',
        baseUrl: 'https://example.invalid',
        protocol: AiProtocol.chatCompletions,
        models: [
          PoolModel(id: 'text'),
          PoolModel(id: 'vision'),
          PoolModel(id: 'voice'),
        ],
      ),
    ],
    assignments: {
      AiCapability.text: 'legacy::text',
      AiCapability.vision: 'legacy::vision',
      AiCapability.asr: 'legacy::voice',
      AiCapability.polish: 'legacy::text',
    },
  );
}
