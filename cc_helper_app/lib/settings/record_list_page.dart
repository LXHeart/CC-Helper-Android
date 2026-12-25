// ============================================================================
// settings/record_list_page.dart —— 设置 · **列表显示**（原型 settings-record-list）
// ----------------------------------------------------------------------------
// 依据：原型 `recordListSettingsView()` / `data-save-record-list-settings`
//       + 136 项表 `settings-record-list` 行的操作与预期
//
// 【口径】
//   · 编辑值与已存值**分开**：返回 = 取消，不写盘；只有「保存设置」才提交；
//   · 行数按 1–100 的**整数**校验（空 / 0 / 101 / 小数都在字段旁就地报错，
//     保留输入，不当成保存成功）；
//   · 两项同一次提交（行数 + 分页开关），失败保留输入并可重试（OV-2）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';
import 'settings_controller.dart';
import 'settings_models.dart';
import 'settings_widgets.dart';

/// 设置 · 列表显示（每页行数 + 分页开关）。
class RecordListPage extends ConsumerWidget {
  /// 打开列表显示设置。
  const RecordListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final async = ref.watch(settingsProvider);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: '列表显示'),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace stack) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text('列表显示设置读取失败'),
                TextButton(
                  key: const Key('record-list-retry'),
                  onPressed: () => ref.invalidate(settingsProvider),
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
          data: (SettingsState state) => _RecordListForm(
            initial: state.recordListSettings,
            save: (RecordListSettings next) => ref
                .read(settingsProvider.notifier)
                .setRecordListSettings(next),
          ),
        ),
      ),
    );
  }
}

/// 列表显示的**编辑态**（编辑值与已存值分开；返回 = 取消）。
class _RecordListForm extends StatefulWidget {
  const _RecordListForm({required this.initial, required this.save});

  final RecordListSettings initial;
  final Future<bool> Function(RecordListSettings next) save;

  @override
  State<_RecordListForm> createState() => _RecordListFormState();
}

class _RecordListFormState extends State<_RecordListForm> {
  late final TextEditingController _rows = TextEditingController(
    text: '${widget.initial.rowsPerPage}',
  );
  late bool _paginated = widget.initial.paginated;
  bool _busy = false;
  String? _rowsError;
  String? _saveError;
  bool _saved = false;

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  /// 严格解析行数：只接受 1–100 的整数（小数、空、越界都拦）。
  int? _parseRows() {
    final text = _rows.text.trim();
    final parsed = int.tryParse(text);
    if (parsed == null) return null;
    if (parsed < kRecordListMinRows || parsed > kRecordListMaxRows) {
      return null;
    }
    return parsed;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final rows = _parseRows();
    if (rows == null) {
      setState(() {
        _rowsError = '请输入 $kRecordListMinRows–$kRecordListMaxRows 的整数。';
        _saved = false;
      });
      return;
    }
    setState(() {
      _busy = true;
      _rowsError = null;
      _saveError = null;
      _saved = false;
    });
    final ok = await widget.save(
      RecordListSettings(rowsPerPage: rows, paginated: _paginated),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saved = ok;
      _saveError = ok ? null : '保存失败，请重试。';
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final changed =
        _paginated != widget.initial.paginated ||
        _rows.text.trim() != '${widget.initial.rowsPerPage}';
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.sp4),
      children: <Widget>[
        Text(
          '设置数据列表每页显示数量与是否启用分页。默认每页 10 条记录。',
          key: const Key('record-list-caption'),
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
              const Text('每页显示行数'),
              const SizedBox(height: AppSpacing.sp2),
              TextField(
                key: const Key('record-list-rows'),
                controller: _rows,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                onChanged: (_) {
                  // 每次输入都重建：清除旧的就地错误、撤掉「已保存」、刷新
                  // 「返回不保存」提示（否则改完看不到取消语义）。
                  setState(() {
                    _rowsError = null;
                    _saved = false;
                  });
                },
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '1–100',
                  hintStyle: TextStyle(color: tokens.color('sub')),
                  errorText: _rowsError,
                ),
              ),
              const SizedBox(height: AppSpacing.sp2),
              _SwitchTile(
                tokens: tokens,
                title: '分页展示',
                description: '关闭后在可滑动窗口中显示全部记录',
                value: _paginated,
                onChanged: _busy
                    ? null
                    : (bool value) => setState(() {
                        _paginated = value;
                        _saved = false;
                      }),
              ),
            ],
          ),
        ),
        if (_saveError != null || _saved) ...<Widget>[
          const SizedBox(height: AppSpacing.sp3),
          Text(
            _saved ? '已保存，列表按新设置显示。' : _saveError!,
            key: const Key('record-list-feedback'),
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: _saved ? tokens.color('sub') : tokens.color('danger'),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sp4),
        FilledButton(
          key: const Key('record-list-save'),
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

/// 开关行（标题 + 副文案 + 右侧开关；与设置页开关同色口径）。
class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.tokens,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final AppTokenSet tokens;
  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: TextStyle(color: tokens.color('text'))),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ),
        ),
        Switch(
          key: const Key('record-list-paginated'),
          value: value,
          onChanged: onChanged,
          activeThumbColor: tokens.color('chart-text'),
          activeTrackColor: tokens.color('blue'),
          inactiveThumbColor: tokens.color('text-2'),
          inactiveTrackColor: tokens.color('sw-off'),
        ),
      ],
    );
  }
}
