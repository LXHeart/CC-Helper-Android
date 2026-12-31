import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../local_agent/routing.dart';
import '../../settings/model_pool.dart';
import '../../settings/secure_secret_store.dart';
import '../../tokens/app_tokens.dart';
import '../../widgets/line_icons.dart';
import '../chat_controller.dart' show connectivityProvider, keyStoreProvider;

/// 只检查已分配的文字模型，不发起联网测试，也不保留密钥。
final FutureProvider<bool> textModelReadyProvider =
    FutureProvider.autoDispose<bool>((ref) async {
      final pool = ref.watch(modelPoolProvider);
      const cap = AiCapability.text;
      final local = pool.localFor(cap);
      if (local != null) {
        return (await ref.watch(activeModelsProvider.future)).contains(local);
      }
      final provider = pool.providerFor(cap);
      if (provider == null) return false;
      try {
        if (provider.id == 'legacy') {
          ref.watch(connectivityProvider);
          final keys = ref.watch(keyStoreProvider);
          await keys.ensureLoaded();
          return keys.hasKey;
        }
        final store = ref.watch(secureSecretStoreProvider);
        final slot = '$kModelPoolSecretPrefix${provider.id}';
        return (await store.read(slot))?.trim().isNotEmpty == true;
      } on Object {
        return false;
      }
    });

/// 空对话首屏的 AI 连接引导卡。
///
/// 未连接时提供「连接 AI」与「先逛逛」；连接成功后原地变为「已连接」，
/// 不自动进入对话，用户可自行继续。
class ConnectAiCard extends StatelessWidget {
  /// 构造连接卡。
  const ConnectAiCard({
    super.key,
    required this.connected,
    required this.onPrimary,
    this.onSkip,
    this.onLocal,
  });

  /// 文字对话是否分配了可用的模型。
  final bool connected;

  /// 主按钮动作：未连接时去配置，已连接时进入对话。
  final VoidCallback onPrimary;

  /// 次按钮动作：暂不连接，先使用本地能力。
  final VoidCallback? onSkip, onLocal;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final title = connected ? '已连接' : '连接 AI';
    final description = connected
        ? '已为文字对话选择模型，可以在下方输入问题。'
        : '在模型管理中安装本地模型或添加供应商，再到 AI 能力为文字对话选择模型。';
    final primaryLabel = connected ? '开始使用' : '模型管理';
    return Container(
      key: const Key('connect-ai-card'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        border: Border.all(color: tokens.color('line')),
        borderRadius: BorderRadius.all(tokens.radius('r-scenario')),
        boxShadow: tokens.shadow('sh1'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tokens.color('block'),
                  shape: BoxShape.circle,
                ),
                child: LineIcon(
                  connected ? 'check' : 'spark',
                  size: 22,
                  color: tokens.color(connected ? 'ok' : 'blue-d'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  key: const Key('connect-ai-title'),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: tokens.color('text'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            description,
            style: TextStyle(
              fontSize: AppFontScale.body.size,
              height: AppFontScale.body.lineHeight,
              color: tokens.color('sub'),
            ),
          ),
          if (!connected) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              '暂不连接也能使用本地规则模式、数据中心和工具箱。',
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                height: AppFontScale.bodySmall.lineHeight,
                color: tokens.color('sub'),
              ),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton(
            key: Key(connected ? 'connect-ai-continue' : 'connect-ai-button'),
            onPressed: onPrimary,
            style: FilledButton.styleFrom(
              minimumSize: const Size(44, 48),
              backgroundColor: tokens.color('blue'),
              foregroundColor: tokens.color('chart-text'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(tokens.radius('r-pill')),
              ),
            ),
            child: Text(primaryLabel),
          ),
          if (!connected && onLocal != null)
            OutlinedButton(onPressed: onLocal, child: const Text('安装本地模型')),
          if (!connected && onSkip != null) ...<Widget>[
            const SizedBox(height: 4),
            TextButton(
              key: const Key('connect-ai-skip'),
              onPressed: onSkip,
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 44),
                foregroundColor: tokens.color('sub'),
              ),
              child: const Text('先逛逛'),
            ),
          ],
        ],
      ),
    );
  }
}
