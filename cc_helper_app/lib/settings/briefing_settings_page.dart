import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/cards.dart';
import '../chat/chat_controller.dart';
import '../chat/daily_briefings.dart';
import '../chat/widgets/briefing_card.dart';
import '../notify/reminder_preview.dart';
import '../theme/app_theme.dart' show choiceLabelStyle;
import '../tokens/app_tokens.dart';
import 'briefing_preferences.dart';
import 'settings_widgets.dart';

/// 分别调整两份简报，并用本地数据预览。
class BriefingSettingsPage extends ConsumerStatefulWidget {
  /// 创建设置页。
  const BriefingSettingsPage({super.key});
  @override
  ConsumerState<BriefingSettingsPage> createState() =>
      _BriefingSettingsPageState();
}

class _BriefingSettingsPageState extends ConsumerState<BriefingSettingsPage> {
  BriefingPeriod _period = BriefingPeriod.morning;
  bool _saving = false;
  BriefingConfig? _displayed;
  Future<CardPayload>? _preview;
  Timer? _midnight;
  DateTime? _previewDay;

  @override
  void dispose() {
    _midnight?.cancel();
    super.dispose();
  }

  Future<void> _save(BriefingConfig next) =>
      _apply(() => ref.read(briefingPreferencesProvider.notifier).save(next));

  Future<void> _apply(Future<String?> Function() operation) async {
    if (_saving) return;
    setState(() => _saving = true);
    final error = await operation();
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          persist: false,
          action: SnackBarAction(
            label: '重试',
            onPressed: () {
              if (mounted) _apply(operation);
            },
          ),
        ),
      );
    }
  }

  void _toggle(BriefingConfig config, String key, bool value) {
    final enabled = config.enabled.toSet();
    if (value) {
      enabled.add(key);
    } else {
      enabled.remove(key);
    }
    if (enabled.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('每份简报至少保留一项内容。')));
      return;
    }
    _save(config.copyWith(enabled: enabled));
  }

  Widget _move(BriefingConfig config, int index, int delta) {
    final target = index + delta;
    final key = config.order[index];
    return IconButton(
      tooltip: '${delta < 0 ? '上移' : '下移'}${briefingLabels[key]}',
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      icon: Icon(
        delta < 0 ? Icons.arrow_upward : Icons.arrow_downward,
        size: 18,
      ),
      onPressed: target < 0 || target >= config.order.length
          ? null
          : () {
              final order = config.order.toList()..removeAt(index);
              order.insert(target, key);
              _save(config.copyWith(order: order));
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(briefingPreferencesProvider);
    return Scaffold(
      backgroundColor: AppTokens.of(Theme.of(context).brightness).color('bg'),
      appBar: const SettingsTopBar(title: '早报与晚报'),
      body: preferences.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(briefingPreferencesProvider),
            child: const Text('读取失败，点此重试'),
          ),
        ),
        data: _content,
      ),
    );
  }

  Widget _content(BriefingPreferences prefs) {
    final config = prefs.configs[_period]!;
    final damaged = prefs.needsReset(_period);
    final controller = ref.read(briefingPreferencesProvider.notifier);
    final now = ref.read(briefingClockProvider)();
    final day = DateTime(now.year, now.month, now.day);
    if (!damaged && (_displayed != config || day != _previewDay)) {
      _displayed = config;
      _previewDay = day;
      _preview = DailyBriefings(
        ref.read(toolServicesProvider),
        now,
        loadReminderPreviewInputs,
      ).build(config);
      _midnight?.cancel();
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      _midnight = Timer(tomorrow.difference(now), () {
        if (mounted) setState(() => _previewDay = null);
      });
    }
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return AbsorbPointer(
      absorbing: _saving,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 32),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final period in BriefingPeriod.values)
                ChoiceChip(
                  label: Text(period.label),
                  selected: _period == period,
                  showCheckmark: false,
                  labelStyle: choiceLabelStyle(tokens, _period == period),
                  onSelected: (_) => setState(() => _period = period),
                ),
            ],
          ),
          if (prefs.invalidUndo)
            SettingsRow(
              title: '放弃损坏的撤销记录',
              description: '无法撤销上次修改，当前的早晚报设置不受影响。',
              onTap: () => _apply(controller.discardInvalidUndo),
            ),
          if (damaged)
            SettingsRow(
              title: '重置${config.period.label}',
              description: '这份简报的设置已损坏，播报已暂停。重置后请核对时间和内容，再手动启用。',
              onTap: () => _apply(() => controller.resetPeriod(config.period)),
            )
          else ...[
            SettingsGroup(
              title: '播报',
              children: [
                SettingsRow(
                  title: '启用${_period.label}',
                  showChevron: false,
                  trailing: Switch(
                    value: config.active,
                    onChanged: (active) =>
                        _save(config.copyWith(active: active)),
                  ),
                ),
                SettingsRow(
                  title: '播报时间',
                  valueText: config.time,
                  onTap: () async {
                    final time = await showSettingsTime(
                      context,
                      title: '播报时间',
                      initial: config.time,
                    );
                    if (mounted && time != null && time != config.time) {
                      await _save(config.copyWith(time: time));
                    }
                  },
                ),
                if (config.enabled.contains('ledger'))
                  SettingsRow(
                    title: '记账周期',
                    valueText: config.rangeLabel,
                    onTap: () async {
                      final range = await showSettingsChoice<String>(
                        context,
                        title: '记账周期',
                        options: _period.ranges,
                        selected: config.range,
                        labelOf: (value) =>
                            config.copyWith(range: value).rangeLabel,
                      );
                      if (mounted && range != null && range != config.range) {
                        await _save(config.copyWith(range: range));
                      }
                    },
                  ),
              ],
            ),
            FutureBuilder<CardPayload>(
              future: _preview,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return TextButton(
                    onPressed: () => setState(() {
                      _displayed = null;
                    }),
                    child: const Text('重新加载预览'),
                  );
                }
                if (snapshot.data case final card?) {
                  return BriefingCard(card: card, preview: true);
                }
                return const SizedBox(
                  height: 160,
                  child: Center(child: CircularProgressIndicator()),
                );
              },
            ),
            SettingsGroup(
              title: '显示内容与顺序',
              children: [
                for (final (index, key) in config.order.indexed)
                  SettingsRow(
                    key: ValueKey('briefing-option-$key'),
                    title: briefingLabels[key]!,
                    showChevron: false,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                          value: config.enabled.contains(key),
                          onChanged: (value) => _toggle(config, key, value),
                        ),
                        _move(config, index, -1),
                        _move(config, index, 1),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('返回设置'),
          ),
        ],
      ),
    );
  }
}
