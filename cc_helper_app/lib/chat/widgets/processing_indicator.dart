// ============================================================================
// chat/widgets/processing_indicator.dart —— 进行中指示（CHAT-AC-05）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.1（处理中必须有可见的进行中状态，
//       不得出现「无任何状态提示的长时间静默」）+ design-spec §2.6
//
// 【口径】
//   · agent 侧小指示泡（高 20dp、三圆点、底 `--surface`）；
//   · 文字在「正在思考 / 正在回答 / 整理一下」间轮换，读屏同步当前文案；
//   · **输入区不放 spinner**（避免双状态源）。
// ============================================================================

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';
import '../../local_agent/runtime.dart';

/// 进行中指示（消息流末尾）。
class ProcessingIndicator extends StatefulWidget {
  /// 构造进行中指示。
  const ProcessingIndicator({super.key});

  @override
  State<ProcessingIndicator> createState() => _ProcessingIndicatorState();
}

class _ProcessingIndicatorState extends State<ProcessingIndicator> {
  static const _messages = <String>['正在思考…', '正在回答…', '整理一下…'];
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    LocalRuntime.verification.addListener(_verificationChanged);
    _timer = Timer.periodic(const Duration(milliseconds: 1100), (_) {
      if (mounted) setState(() => _index = (_index + 1) % _messages.length);
    });
  }

  void _verificationChanged() => setState(() {});

  @override
  void dispose() {
    LocalRuntime.verification.removeListener(_verificationChanged);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final percent = LocalRuntime.verification.value;
    final message = percent == null ? _messages[_index] : '正在校验本机模型 $percent%';
    return Semantics(
      liveRegion: true,
      label: message,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 20),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          decoration: BoxDecoration(
            color: tokens.color('block'),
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
                    color: tokens.color('sub'),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                child: Text(
                  message,
                  key: ValueKey<String>(message),
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    height: AppFontScale.bodySmall.lineHeight,
                    color: tokens.color('sub'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
