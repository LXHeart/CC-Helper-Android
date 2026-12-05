import 'package:material_ui/material_ui.dart';

import '../../tokens/app_tokens.dart';
import '../starter_scenarios.dart';

/// First-use examples stay in the conversation and only populate its draft.
class StarterScenarios extends StatelessWidget {
  /// Displays the available examples without automatically sending one.
  const StarterScenarios({
    super.key,
    required this.scenarios,
    required this.onSelected,
    this.disabled = false,
  });

  /// Examples selected for the current model availability.
  final List<StarterScenario> scenarios;

  /// Called when a user explicitly chooses an example to edit.
  final ValueChanged<StarterScenario> onSelected;

  /// Existing text or attachments must be handled before choosing an example.
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          disabled ? '先处理输入框里的内容，再选一个例句。' : '选一个例句，改成自己的内容再发送。',
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            color: tokens.color('text-sub'),
          ),
        ),
        for (final scenario in scenarios) ...<Widget>[
          const SizedBox(height: AppSpacing.sp2),
          TextButton(
            key: Key('starter-${scenario.id}'),
            onPressed: disabled ? null : () => onSelected(scenario),
            style: TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              backgroundColor: tokens.color('surface'),
              padding: const EdgeInsets.all(AppSpacing.sp3),
              minimumSize: const Size(44, 64),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(tokens.radius('r-md')),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  scenario.title,
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    color: tokens.color(disabled ? 'text-sub' : 'primary-deep'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sp1),
                Text(
                  scenario.draft,
                  style: TextStyle(
                    fontSize: AppFontScale.body.size,
                    fontWeight: AppFontScale.body.weight,
                    color: tokens.color(disabled ? 'text-sub' : 'text'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
