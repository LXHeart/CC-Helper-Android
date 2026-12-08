import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../settings/settings_widgets.dart';
import '../../tokens/app_tokens.dart';
import '../../widgets/line_icons.dart';
import 'extra_tools_logic.dart';

part 'extra_calc_pages.dart';
part 'extra_life_pages.dart';
part 'extra_display_pages.dart';
part 'extra_dev_pages.dart';

AppTokenSet _tokens(BuildContext context) => AppTokens.of(Theme.of(context).brightness);

Widget _toolPage(BuildContext context, String title, List<Widget> children) => Scaffold(
  appBar: SettingsTopBar(title: title),
  backgroundColor: _tokens(context).color('bg'),
  body: SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final child in children)
            Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
        ],
      ),
    ),
  ),
);

Widget _button(String label, VoidCallback? action, {String? id, bool primary = false}) {
  final key = id == null ? null : ValueKey<String>(id);
  const style = ButtonStyle(
    minimumSize: WidgetStatePropertyAll<Size>(Size(44, 48)),
  );
  return primary
      ? FilledButton(key: key, onPressed: action, style: style, child: Text(label, textAlign: TextAlign.center))
      : OutlinedButton(key: key, onPressed: action, style: style, child: Text(label, textAlign: TextAlign.center));
}

Widget _actions(List<Widget> children) => Wrap(spacing: 8, runSpacing: 8, children: children);

Widget _toggle(String label, bool value, ValueChanged<bool> changed) => Row(
  children: [
    Expanded(child: Text(label)),
    Switch(value: value, onChanged: changed),
  ],
);

Widget _choice(String label, String value, Map<String, String> options, ValueChanged<String> changed) =>
    DropdownButtonFormField<String>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [for (final entry in options.entries) DropdownMenuItem(value: entry.key, child: Text(entry.value))],
      onChanged: (next) { if (next != null) changed(next); },
    );

Widget _slider(String label, double value, double minimum, double maximum, int divisions, ValueChanged<double> changed) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Text(label),
    SizedBox(
      height: 48,
      child: Slider(value: value, min: minimum, max: maximum, divisions: divisions, label: label, onChanged: changed),
    ),
  ],
);

Future<void> _copy(BuildContext context, String value) async {
  try {
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已复制结果')));
  } on Object {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('复制失败，请重试')));
  }
}

Widget _resultCard(BuildContext context, String result, {bool error = false, bool copy = true}) {
  final t = _tokens(context);
  return Container(
    key: const ValueKey('tool-result'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: t.color(error ? 'danger-bg' : 'card'), borderRadius: BorderRadius.all(t.radius('r-xl'))),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(error ? '请检查输入' : '结果', style: TextStyle(color: t.color(error ? 'danger' : 'sub'))),
        const SizedBox(height: 8),
        SelectableText(result, style: TextStyle(fontSize: 18, color: t.color('text'))),
        if (!error && copy) _button('复制结果', () => unawaited(_copy(context, result)), id: 'copy-result'),
      ],
    ),
  );
}

abstract class _FormState<T extends StatefulWidget> extends State<T> {
  final Map<String, TextEditingController> _controllers = <String, TextEditingController>{};
  String? result;
  bool failed = false;

  TextEditingController controller(String id, [String initial = '']) =>
      _controllers.putIfAbsent(id, () => TextEditingController(text: initial));

  String text(String id) => controller(id).text.trim();

  double number(String id, {bool optional = false}) {
    if (optional && text(id).isEmpty) return 0;
    final value = double.tryParse(text(id));
    if (value == null || !value.isFinite) throw const FormatException('请填写有效数值');
    return value;
  }

  int integer(String id) {
    final value = int.tryParse(text(id));
    if (value == null) throw const FormatException('请填写有效整数');
    return value;
  }

  void clearResult() => setState(() { result = null; failed = false; });

  void onFieldChanged(String id) => clearResult();

  void run(String Function() calculate) {
    FocusScope.of(context).unfocus();
    try {
      final value = calculate();
      setState(() { result = value; failed = false; });
    } on FormatException catch (error) {
      setState(() { result = error.message; failed = true; });
    } on UnsupportedError {
      setState(() { result = '当前设备不支持安全随机源，无法生成'; failed = true; });
    }
  }

  Widget field(String id, String label, {String initial = '', String? hint, int lines = 1, bool numeric = false}) => TextField(
    key: ValueKey(id),
    controller: controller(id, initial),
    minLines: lines,
    maxLines: lines == 1 ? 1 : lines + 3,
    keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true, signed: true) : lines > 1 ? TextInputType.multiline : TextInputType.text,
    decoration: InputDecoration(labelText: label, hintText: hint),
    onChanged: (_) => onFieldChanged(id),
  );

  List<Widget> get output => result == null ? [] : [_resultCard(context, result!, error: failed)];

  @override
  void dispose() {
    for (final controller in _controllers.values) { controller.dispose(); }
    super.dispose();
  }
}
