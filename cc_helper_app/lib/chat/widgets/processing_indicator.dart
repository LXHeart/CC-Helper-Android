// ============================================================================
// chat/widgets/processing_indicator.dart —— 进行中指示（CHAT-AC-05）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.1（处理中必须有可见的进行中状态，
//       不得出现「无任何状态提示的长时间静默」）+ design-spec §2.6
//
// 【口径】
//   · agent 侧小指示泡（高 20dp、三圆点、底 `--surface`）；
//   · 同时给文字「正在处理…」（读屏播报「正在处理」）→ **不只靠动效**；
//   · **输入区不放 spinner**（避免双状态源）。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';

/// 进行中指示（消息流末尾）。
class ProcessingIndicator extends StatelessWidget {
  /// 构造进行中指示。
  const ProcessingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Semantics(
      liveRegion: true,
      label: '正在处理',
      child: Padding(
        padding: const EdgeInsets.only(left: 36, bottom: 12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 20),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          decoration: BoxDecoration(
            color: tokens.color('surface'),
            borderRadius: BorderRadius.all(tokens.radius('r-pill')),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var i = 0; i < 3; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 4),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: tokens.color('text-sub'),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Text(
                '正在处理…',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  height: AppFontScale.bodySmall.lineHeight,
                  color: tokens.color('text-sub'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
