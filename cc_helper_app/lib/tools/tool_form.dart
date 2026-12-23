import 'package:material_ui/material_ui.dart';

import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';

/// 所有本地工具共用的输入区与滚动视口。
class ToolForm extends StatelessWidget {
  /// [children] 由各工具提供，保留各自的计算、操作与结果。
  const ToolForm({super.key, required this.title, required this.children});

  /// 工具名称。
  final String title;

  /// 工具表单内容。
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTokens.of(theme.brightness);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: tokens.color('line')),
    );
    return Scaffold(
      appBar: SettingsTopBar(title: title),
      backgroundColor: tokens.color('bg'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
          children: [
            SettingsGroup(
              title: '输入与设置',
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Theme(
                    data: theme.copyWith(
                      textTheme: theme.textTheme.copyWith(
                        titleMedium: theme.textTheme.bodyLarge,
                      ),
                      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                        filled: true,
                        fillColor: tokens.color('bg'),
                        enabledBorder: border,
                        focusedBorder: border.copyWith(
                          borderSide: BorderSide(color: tokens.color('green')),
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
