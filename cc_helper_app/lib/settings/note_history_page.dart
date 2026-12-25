// ============================================================================
// settings/note_history_page.dart —— 设置 · 笔记操作记录（F2）
// ----------------------------------------------------------------------------
// 依据：原型 `noteHistorySettings()` / `data-save-note-history`
//       + 136 项表 `settings-note-history` 行的操作与预期
//
// 【口径】
//   · 保留条数是 1–1000 的**整数**（空 / 0 / 小数 / 1001 都在字段旁就地报错、
//     保留输入，不当成保存成功）；
//   · 下调且会淘汰记录时，保存前**先列出会淘汰多少条**（取消 = 零变更）；
//   · 编辑值与已存值分开：返回 = 取消，只有「保存设置」才提交；
//   · 偏好与历史裁剪由 `SettingsController.setNoteHistoryLimit` 一起落
//     （裁剪失败按旧值回滚偏好），失败保留输入并可重试。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data_center/data_center_controller.dart' show notesHistoryProvider;
import '../storage/envelope.dart';
import '../storage/storage_service.dart' show noteHistoryEvictionCount;
import '../tokens/app_tokens.dart';
import 'settings_controller.dart';
import 'settings_models.dart';
import 'settings_widgets.dart';

/// 设置 · 笔记操作记录（每篇笔记修改记录保留条数）。
class NoteHistorySettingsPage extends ConsumerWidget {
  /// 打开笔记操作记录设置。
  const NoteHistorySettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final async = ref.watch(settingsProvider);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: '笔记操作记录'),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace stack) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text('笔记操作记录设置读取失败'),
                TextButton(
                  key: const Key('note-history-settings-retry'),
                  onPressed: () => ref.invalidate(settingsProvider),
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
          data: (SettingsState state) => _NoteHistoryForm(
            initial: state.noteHistoryLimit,
            evictionCount: (int limit) async {
              final read = await ref.read(notesHistoryProvider.future);
              if (read.failed) return null;
              return noteHistoryEvictionCount(
                read.value ?? const <NoteHistoryEntry>[],
                limit,
              );
            },
            save: (int limit) =>
                ref.read(settingsProvider.notifier).setNoteHistoryLimit(limit),
          ),
        ),
      ),
    );
  }
}

/// 保留条数的**编辑态**（编辑值与已存值分开；返回 = 取消）。
class _NoteHistoryForm extends StatefulWidget {
  const _NoteHistoryForm({
    required this.initial,
    required this.evictionCount,
    required this.save,
  });

  final int initial;

  /// 降到给定条数会淘汰多少条（读不出来 → null，照常提交由写侧判定）。
  final Future<int?> Function(int limit) evictionCount;
  final Future<bool> Function(int limit) save;

  @override
  State<_NoteHistoryForm> createState() => _NoteHistoryFormState();
}

class _NoteHistoryFormState extends State<_NoteHistoryForm> {
  late final TextEditingController _limit = TextEditingController(
    text: '${widget.initial}',
  );
  bool _busy = false;
  String? _limitError;
  String? _saveError;
  bool _saved = false;

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  /// 严格解析保留条数：只接受 1–1000 的整数（空 / 小数 / 越界都拦）。
  int? _parseLimit() {
    final parsed = int.tryParse(_limit.text.trim());
    if (parsed == null ||
        parsed < kNoteHistoryMinLimit ||
        parsed > kNoteHistoryMaxLimit) {
      return null;
    }
    return parsed;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final next = _parseLimit();
    if (next == null) {
      setState(() {
        _limitError =
            '请输入 $kNoteHistoryMinLimit–$kNoteHistoryMaxLimit 的整数。';
        _saved = false;
      });
      return;
    }
    if (next == widget.initial) {
      setState(() {
        _limitError = null;
        _saveError = null;
        _saved = false;
      });
      return;
    }
    setState(() {
      _busy = true;
      _limitError = null;
      _saveError = null;
      _saved = false;
    });
    // 下调且确实会淘汰记录 → 先列出淘汰条数，取消 = 零变更。
    if (next < widget.initial) {
      final evicted = await widget.evictionCount(next);
      if (!mounted) return;
      if (evicted != null && evicted > 0) {
        final confirmed = await showStrongConfirm(
          context,
          title: '把保留条数改为 $next 条？',
          scopeLines: <String>[
            '会淘汰 $evicted 条较早的修改记录',
            '当前笔记内容不受影响；调高条数不会恢复已淘汰的记录',
          ],
          confirmLabel: '淘汰并保存',
          confirmButtonKey: const Key('note-history-evict-confirm'),
        );
        if (!mounted) return;
        if (!confirmed) {
          setState(() => _busy = false);
          return;
        }
      }
    }
    final ok = await widget.save(next);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saved = ok;
      _saveError = ok ? null : '保存失败，保留条数仍是 ${widget.initial} 条。';
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final changed = _limit.text.trim() != '${widget.initial}';
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.sp4),
      children: <Widget>[
        Text(
          '保存修改前的标题、正文和标签，点开记录即可查看全文。',
          key: const Key('note-history-settings-caption'),
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            color: tokens.color('sub'),
          ),
        ),
        const SizedBox(height: AppSpacing.sp4),
        Container(
          decoration: BoxDecoration(
            color: tokens.color('card'),
            borderRadius: BorderRadius.all(tokens.radius('r-lg')),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sp3,
            vertical: AppSpacing.sp2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text('每篇笔记最多保留条数'),
              const SizedBox(height: AppSpacing.sp2),
              TextField(
                key: const Key('note-history-limit-input'),
                controller: _limit,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                onChanged: (_) {
                  setState(() {
                    _limitError = null;
                    _saved = false;
                  });
                },
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '$kNoteHistoryMinLimit–$kNoteHistoryMaxLimit',
                  hintStyle: TextStyle(color: tokens.color('sub')),
                  errorText: _limitError,
                ),
              ),
              const SizedBox(height: AppSpacing.sp1),
              Text(
                '默认 $kNoteHistoryDefaultLimit 条，超出时保留最近的修改前内容。',
                key: const Key('note-history-settings-hint'),
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ),
        ),
        if (_saveError != null || _saved) ...<Widget>[
          const SizedBox(height: AppSpacing.sp3),
          Text(
            _saved
                ? '已保存，每篇笔记最多保留 ${_limit.text.trim()} 条。'
                : _saveError!,
            key: const Key('note-history-settings-feedback'),
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: _saved ? tokens.color('sub') : tokens.color('danger'),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sp4),
        FilledButton(
          key: const Key('note-history-settings-save'),
          onPressed: _busy ? null : _submit,
          style: FilledButton.styleFrom(
            minimumSize: const Size(44, 44),
            backgroundColor: tokens.color('blue'),
            foregroundColor: tokens.color('chart-text'),
          ),
          child: const Text('保存设置'),
        ),
        if (changed)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sp2),
            child: Text(
              '返回不保存本次改动。',
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('sub'),
              ),
            ),
          ),
      ],
    );
  }
}
