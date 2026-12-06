// ============================================================================
// chat/widgets/degradation_banner.dart —— 降级横幅（CHAT-F05）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §4（降级）+ docs/design/design-spec.md §2.8
//
// 【三态】
//   · 无 key（含全新安装）→「本地规则模式（能力受限）· 只能识别固定句式」+「去设置」；
//   · 断网 / LLM 不可达（有 key）→「连接不上服务，已切本地规则模式」+「重试」
//     （⚠️ B05-2/S05-5：「重试」= 重发最近一条 failed 用户条目；无失败条目时
//     `retryAvailable=false` 隐藏按钮——按钮可见即有效，不做死按钮）；
//   · 恢复 → 横幅**自动消失**（不占位）。
//
// 【纪律】
//   · **不提供关闭叉**：降级是事实标识，不允许用户隐藏后当作完整能力；
//   · 状态**不得只靠颜色**（V9）→ 横幅文案自带「本地规则模式（能力受限）」字样。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../../ai/llm_client.dart';
import '../../ai/prompts.dart';
import '../../tokens/app_tokens.dart';
import '../../widgets/line_icons.dart';

/// 降级横幅。
class DegradationBanner extends StatelessWidget {
  /// 构造降级横幅。
  const DegradationBanner({
    super.key,
    required this.availability,
    this.onAction,
    this.retryAvailable = true,
  });

  /// 当前可用性。
  final AgentAvailability availability;

  /// 动作回调（去设置 / 重试）。
  final VoidCallback? onAction;

  /// 「重试」是否可用（**B05-2 / S05-5**：只在确有失败条目可重发时可见——
  ///   按钮可见即有效，不摆点了没反应的死按钮；仅约束 offline/llmDegraded
  ///   两态，「去设置」不受影响）。
  final bool retryAvailable;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final spec = _specFor(availability);
    if (spec == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 44),
        decoration: BoxDecoration(
          color: tokens.color('block'),
          borderRadius: BorderRadius.all(tokens.radius('r-sm')),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: <Widget>[
            LineIcon('info', size: 16, color: tokens.color('text-2')),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                spec.message,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('text-2'),
                ),
              ),
            ),
            if (spec.actionLabel != null &&
                (availability == AgentAvailability.noKey || retryAvailable))
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: tokens.color('blue-d'),
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  spec.actionLabel!,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    fontWeight: FontWeight.w600,
                    color: tokens.color('blue-d'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 取某个可用性对应的横幅文案与动作。
  static _BannerSpec? _specFor(AgentAvailability availability) {
    switch (availability) {
      case AgentAvailability.noKey:
        return const _BannerSpec(
          message: '${AppPrompts.ruleModeLabel} · ${AppPrompts.ruleModeHint}',
          actionLabel: '去设置',
        );
      case AgentAvailability.offline:
        return const _BannerSpec(message: '连接不上服务，已切本地规则模式', actionLabel: '重试');
      case AgentAvailability.llmDegraded:
        return const _BannerSpec(
          message: '大模型这条没能正常回应，已切本地规则模式',
          actionLabel: '重试',
        );
      case AgentAvailability.normal:
        return null;
    }
  }
}

/// 横幅文案与动作。
class _BannerSpec {
  const _BannerSpec({required this.message, required this.actionLabel});

  final String message;
  final String? actionLabel;
}
