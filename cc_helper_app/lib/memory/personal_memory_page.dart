import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import 'personal_memory.dart';
import 'personal_memory_controller.dart';
import 'personal_memory_store.dart';
import 'preference_controller.dart';
import 'preference_store.dart';
import 'user_preference.dart';
import 'weekly_summary_controller.dart';
import 'weekly_summary_store.dart';

/// Explicit memories are local by default, with per-item AI authorization.
class PersonalMemoryPage extends ConsumerStatefulWidget {
  /// Creates the local memory manager; opening it never calls the AI service.
  const PersonalMemoryPage({super.key});
  @override
  ConsumerState<PersonalMemoryPage> createState() => _PersonalMemoryPageState();
}

class _PersonalMemoryPageState extends ConsumerState<PersonalMemoryPage> {
  bool _busy = false;
  String? _feedback;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final result = ref.watch(personalMemoriesProvider);
    final prefs = ref.watch(preferencesProvider);
    final summaries = ref.watch(weeklySummariesProvider);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: tokens.color('bg'),
        appBar: SettingsTopBar(
          title: '个人记忆',
          actions: <Widget>[
            TextButton(
              key: const Key('memory-add'),
              onPressed: _busy || result.asData?.value.readable != true
                  ? null
                  : () => _edit(),
              child: const Text('新增'),
            ),
          ],
        ),
        body: SafeArea(
          child: result.when(
            data: (value) => value.readable
                ? _body(tokens, value, prefs, summaries)
                : _failure(tokens),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => _failure(tokens),
          ),
        ),
      ),
    );
  }

  Widget _failure(AppTokenSet tokens) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '个人记忆读取失败，已有内容未被覆盖。',
            style: TextStyle(color: tokens.color('text')),
          ),
          TextButton(
            onPressed: () => ref.invalidate(personalMemoriesProvider),
            child: const Text('重试'),
          ),
        ],
      ),
    ),
  );

  Widget _body(
    AppTokenSet tokens,
    PersonalMemoryRead value,
    AsyncValue<PreferenceRead> prefs,
    AsyncValue<WeeklySummaryRead> summaries,
  ) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
    children: <Widget>[
      Text(
        '只记住你明确保存的事',
        style: TextStyle(
          fontSize: AppFontScale.h1.size,
          fontWeight: FontWeight.w600,
          color: tokens.color('text'),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        '例如鞋码、饮食偏好。默认仅保存在本机；打开某条的「用于 AI 对话」后，'
        '相关内容会随问题发送给你配置的 AI 服务。随时可停用或忘记。'
        '提问时可带上记忆名称；匹配不到时不会使用。',
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          height: 1.5,
          color: tokens.color('sub'),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        '显示单位、提醒时间和免打扰等仍由设置管理；个人记忆不会自动更改设置或安排提醒。',
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          height: 1.5,
          color: tokens.color('sub'),
        ),
      ),
      if (_feedback != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _feedback!,
              key: const Key('memory-feedback'),
              style: TextStyle(color: tokens.color('text')),
            ),
          ),
        ),
      const SizedBox(height: 20),
      if (value.items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            children: <Widget>[
              Text('还没有保存个人记忆', style: TextStyle(color: tokens.color('text'))),
              const SizedBox(height: 8),
              Text(
                '点右上角「新增」，写下一条希望以后找得到的信息。',
                style: TextStyle(color: tokens.color('sub')),
              ),
            ],
          ),
        ),
      for (final item in value.items) _item(tokens, item),
      const SizedBox(height: 12),
      Text(
        '个人记忆包含在 App 备份中；「清空全部数据」会删除这些记忆。'
        '停用或忘记后，新请求不再主动使用原内容；已发送给 AI 的内容无法撤回，'
        '已有对话记录可在设置中单独清空。',
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          height: 1.5,
          color: tokens.color('sub'),
        ),
      ),
      const SizedBox(height: 28),
      _preferenceSection(tokens, prefs),
      const SizedBox(height: 28),
      _weeklySection(tokens, summaries),
    ],
  );

  /// P1-2 偏好层：每次只写一条、需你确认才生效；生效后相关对话才会参考。
  Widget _preferenceSection(
    AppTokenSet tokens,
    AsyncValue<PreferenceRead> prefs,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '偏好',
                style: TextStyle(
                  fontSize: AppFontScale.h1.size,
                  fontWeight: FontWeight.w600,
                  color: tokens.color('text'),
                ),
              ),
            ),
            TextButton(
              key: const Key('preference-add'),
              onPressed: _busy || prefs.asData?.value.readable != true
                  ? null
                  : _propose,
              child: const Text('新增偏好'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '从对话与纠错中沉淀的结构化偏好（作息、饮食忌口、消费习惯、常用地点）。'
          '每次只提一条，要你确认才生效；没确认的只保存在本机，不会发给 AI。'
          '生效后，相关问题才会被参考；随时可停用或忘记。',
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            height: 1.5,
            color: tokens.color('sub'),
          ),
        ),
        const SizedBox(height: 16),
        prefs.when(
          data: (value) => value.readable
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (value.items.isEmpty)
                      Text(
                        '还没有偏好。点右上角「新增偏好」，写下一条希望以后不用重复说的事。',
                        style: TextStyle(color: tokens.color('sub')),
                      ),
                    for (final item in value.items)
                      _preferenceItem(tokens, item),
                  ],
                )
              : Text(
                  '偏好读取失败，已有内容未被覆盖。',
                  style: TextStyle(color: tokens.color('text')),
                ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Text(
            '偏好读取失败，已有内容未被覆盖。',
            style: TextStyle(color: tokens.color('text')),
          ),
        ),
      ],
    );
  }

  Widget _preferenceItem(AppTokenSet tokens, UserPreference item) =>
      Container(
        key: ValueKey('preference-${item.id}'),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: tokens.color('card'),
          borderRadius: BorderRadius.all(tokens.radius('r-xl')),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${item.category.label} · ${item.title}',
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      fontWeight: FontWeight.w600,
                      color: tokens.color('text'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.content,
                    style: TextStyle(height: 1.5, color: tokens.color('text')),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '状态：${item.status.label} · 来源：${item.source == 'correction' ? '对话纠错' : '你手动记录'}'
                    '${item.sourceDetail.isNotEmpty ? '（${item.sourceDetail}）' : ''} · 提议于 ${_date(item.createdAt)}'
                    '${item.confirmedAt != null ? ' · 生效于 ${_date(item.confirmedAt!)}' : ''}',
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
            if (item.status == PreferenceStatus.pending)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                child: Row(
                  children: <Widget>[
                    TextButton(
                      key: ValueKey('preference-confirm-${item.id}'),
                      onPressed: _busy
                          ? null
                          : () => _run(
                              () => ref
                                  .read(preferenceControllerProvider)
                                  .confirm(item),
                              '偏好已生效，相关对话会参考它。',
                            ),
                      style: _linkStyle(tokens, 'blue-d'),
                      child: const Text('确认生效'),
                    ),
                    TextButton(
                      key: ValueKey('preference-reject-${item.id}'),
                      onPressed: _busy
                          ? null
                          : () => _run(
                              () => ref
                                  .read(preferenceControllerProvider)
                                  .reject(item),
                              '已放弃这条偏好提议。',
                            ),
                      style: _linkStyle(tokens, 'danger'),
                      child: const Text('不用此条'),
                    ),
                  ],
                ),
              )
            else ...<Widget>[
              SettingsRow(
                title: '用于 AI 对话',
                icon: 'spark',
                description: item.isActive ? '已生效；相关对话会参考' : '已停用，仅保存在本机',
                trailing: Switch(
                  key: ValueKey('preference-enabled-${item.id}'),
                  value: item.isActive,
                  onChanged: _busy
                      ? null
                      : (enabled) => _run(
                          () => ref
                              .read(preferenceControllerProvider)
                              .setEnabled(item, enabled),
                          enabled ? '偏好已恢复生效。' : '偏好已停用，保留在本机。',
                        ),
                ),
              ),
              Container(
                height: 1,
                margin: const EdgeInsets.only(left: 52),
                color: tokens.color('line'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                child: Row(
                  children: <Widget>[
                    TextButton(
                      key: ValueKey('preference-forget-${item.id}'),
                      onPressed: _busy ? null : () => _forgetPreference(item),
                      style: _linkStyle(tokens, 'danger'),
                      child: const Text('忘记'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );

  /// P1-2 摘要层：每周本地生成一次「本周摘要」（不调 LLM，规则聚合）。
  Widget _weeklySection(
    AppTokenSet tokens,
    AsyncValue<WeeklySummaryRead> summaries,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '本周摘要',
                style: TextStyle(
                  fontSize: AppFontScale.h1.size,
                  fontWeight: FontWeight.w600,
                  color: tokens.color('text'),
                ),
              ),
            ),
            TextButton(
              key: const Key('weekly-generate'),
              onPressed: _busy ? null : _generateWeekly,
              child: const Text('生成本周摘要'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '每周本地生成一次，不调用 AI：汇总本周新增 / 完成待办、消费与打卡，'
          '供今日简报与对话引用。同一周重复生成只覆盖同一条记录。',
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            height: 1.5,
            color: tokens.color('sub'),
          ),
        ),
        const SizedBox(height: 16),
        summaries.when(
          data: (value) {
            if (!value.readable) {
              return Text(
                '本周摘要读取失败，已有内容未被覆盖。',
                style: TextStyle(color: tokens.color('text')),
              );
            }
            if (value.items.isEmpty) {
              return Text(
                '还没有本周摘要。点右上角「生成本周摘要」，在本地汇总一次。',
                style: TextStyle(color: tokens.color('sub')),
              );
            }
            final latest = value.items.first;
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.color('card'),
                borderRadius: BorderRadius.all(tokens.radius('r-xl')),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '本周（${latest.weekStart} 起）',
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      fontWeight: FontWeight.w600,
                      color: tokens.color('text'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final line in latest.lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        line,
                        style: TextStyle(
                          height: 1.5,
                          color: tokens.color('text'),
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    '生成于 ${_date(latest.generatedAt)} · 本地规则汇总，未调用 AI',
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Text(
            '本周摘要读取失败，已有内容未被覆盖。',
            style: TextStyle(color: tokens.color('text')),
          ),
        ),
      ],
    );
  }

  Widget _item(AppTokenSet tokens, PersonalMemory item) => Container(
    key: ValueKey('memory-${item.id}'),
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: tokens.color('card'),
      borderRadius: BorderRadius.all(tokens.radius('r-xl')),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                item.title,
                style: TextStyle(
                  fontSize: AppFontScale.body.size,
                  fontWeight: FontWeight.w600,
                  color: tokens.color('text'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.content,
                style: TextStyle(height: 1.5, color: tokens.color('text')),
              ),
              const SizedBox(height: 8),
              Text(
                '来源：你手动保存 · 更新于 ${_date(item.updatedAt)}',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ),
        ),
        // 开关行（方向 C：spark 线性图标 + 标题/说明 + 开关；原型
        // settings-memory 记忆卡第二行）。
        SettingsRow(
          title: '用于 AI 对话',
          icon: 'spark',
          description: item.enabled ? '已允许发送相关内容；关闭可停用' : '仅保存在本机',
          trailing: Switch(
            key: ValueKey('memory-enabled-${item.id}'),
            value: item.enabled,
            onChanged: _busy
                ? null
                : (enabled) => _run(
                    () => ref
                        .read(personalMemoryControllerProvider)
                        .setEnabled(item, enabled),
                    enabled ? '已允许在相关对话中使用这条记忆。' : '已停用，这条记忆保留在本机。',
                  ),
          ),
        ),
        // 操作行（方向 C 行内链接样式：编辑 blue-d / 忘记 danger；发丝线分隔）。
        Container(
          height: 1,
          margin: const EdgeInsets.only(left: 52),
          color: tokens.color('line'),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
          child: Row(
            children: <Widget>[
              TextButton(
                onPressed: _busy ? null : () => _edit(item),
                style: _linkStyle(tokens, 'blue-d'),
                child: const Text('编辑'),
              ),
              TextButton(
                onPressed: _busy ? null : () => _forget(item),
                style: _linkStyle(tokens, 'danger'),
                child: const Text('忘记'),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  /// 行内链接钮样式（原型 `.link`：15px/600，动作 blue-d、危险 danger）。
  ButtonStyle _linkStyle(AppTokenSet tokens, String role) {
    return TextButton.styleFrom(
      foregroundColor: tokens.color(role),
      textStyle: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        fontFamilyFallback: AppFontScale.sansStack,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(44, 48),
    );
  }

  Future<void> _run(Future<void> Function() operation, String success) async {
    setState(() {
      _busy = true;
      _feedback = null;
    });
    String message;
    try {
      await operation();
      message = success;
    } on Object catch (error) {
      message = personalMemoryError(error);
      // Stale editors and read failures are retried from authoritative storage.
      if (mounted) ref.invalidate(personalMemoriesProvider);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedback = message;
    });
  }

  Future<void> _forget(PersonalMemory item) async {
    final confirmed = await showStrongConfirm(
      context,
      title: '要忘记「${item.title}」吗？',
      scopeLines: const <String>[
        '这条个人记忆会从本机删除，后续对话不再主动使用。',
        '不会删除已有对话记录，也无法撤回已经发送给 AI 的内容。',
      ],
      confirmLabel: '忘记这条记忆',
    );
    if (!mounted || !confirmed) return;
    await _run(
      () => ref.read(personalMemoryControllerProvider).forget(item),
      '已忘记这条记忆。',
    );
  }

  Future<void> _forgetPreference(UserPreference item) async {
    final confirmed = await showStrongConfirm(
      context,
      title: '要忘记「${item.title}」这条偏好吗？',
      scopeLines: const <String>[
        '这条偏好会从本机删除，后续对话不再主动使用。',
        '不会删除已有对话记录，也无法撤回已经发送给 AI 的内容。',
      ],
      confirmLabel: '忘记这条偏好',
    );
    if (!mounted || !confirmed) return;
    await _run(
      () => ref.read(preferenceControllerProvider).forget(item),
      '已忘记这条偏好。',
    );
  }

  Future<void> _propose() async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PreferenceEditor(
        controller: ref.read(preferenceControllerProvider),
      ),
    );
    if (!mounted || saved != true) return;
    setState(() => _feedback = '偏好已提议，请确认是否生效。');
  }

  Future<void> _generateWeekly() async {
    setState(() {
      _busy = true;
      _feedback = null;
    });
    String message;
    try {
      await generateWeeklySummary(ref);
      message = '本周摘要已在本地生成。';
    } on Object {
      message = '本周摘要生成失败，请重试。';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedback = message;
    });
  }

  Future<void> _edit([PersonalMemory? item]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MemoryEditor(
        item: item,
        controller: ref.read(personalMemoryControllerProvider),
      ),
    );
    if (!mounted || saved != true) return;
    setState(() => _feedback = '个人记忆已保存。');
  }

  String _date(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} ${two(date.hour)}:${two(date.minute)}';
  }
}

class _MemoryEditor extends StatefulWidget {
  const _MemoryEditor({required this.item, required this.controller});
  final PersonalMemory? item;
  final PersonalMemoryController controller;
  @override
  State<_MemoryEditor> createState() => _MemoryEditorState();
}

class _MemoryEditorState extends State<_MemoryEditor> {
  late final TextEditingController _title = TextEditingController(
    text: widget.item?.title,
  );
  late final TextEditingController _content = TextEditingController(
    text: widget.item?.content,
  );
  late bool _enabled = widget.item?.enabled ?? false;
  bool _saving = false;
  String? _error;
  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(widget.item == null ? '新增个人记忆' : '编辑个人记忆'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              key: const Key('memory-title'),
              controller: _title,
              enabled: !_saving,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: '名称',
                hintText: '例如：鞋码',
              ),
            ),
            TextField(
              key: const Key('memory-content'),
              controller: _content,
              enabled: !_saving,
              minLines: 2,
              maxLines: 5,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: '内容',
                hintText: '例如：42 码',
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('用于 AI 对话'),
              subtitle: const Text('允许把相关内容随问题发送给你配置的 AI 服务'),
              value: _enabled,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _enabled = value == true),
            ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('memory-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    ),
  );
  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.save(
        previous: widget.item,
        title: _title.text,
        content: _content.text,
        enabled: _enabled,
      );
      if (mounted) Navigator.pop(context, true);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = personalMemoryError(error);
        });
      }
    }
  }
}

/// P1-2 偏好提议编辑器：一次只提一条；保存后为待确认状态，需用户点
/// 「确认生效」才生效，绝不直接生效。
class _PreferenceEditor extends StatefulWidget {
  const _PreferenceEditor({required this.controller});
  final PreferenceController controller;
  @override
  State<_PreferenceEditor> createState() => _PreferenceEditorState();
}

class _PreferenceEditorState extends State<_PreferenceEditor> {
  PreferenceCategory _category = PreferenceCategory.diet;
  final TextEditingController _title = TextEditingController();
  final TextEditingController _content = TextEditingController();
  final TextEditingController _source = TextEditingController();
  bool _saving = false;
  String? _error;
  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _source.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('新增偏好提议'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            DropdownButton<PreferenceCategory>(
              key: const Key('preference-category'),
              value: _category,
              isExpanded: true,
              items: <DropdownMenuItem<PreferenceCategory>>[
                for (final category in PreferenceCategory.values)
                  DropdownMenuItem(
                    value: category,
                    child: Text(category.label),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _category = value);
                    },
            ),
            TextField(
              key: const Key('preference-title'),
              controller: _title,
              enabled: !_saving,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: '名称',
                hintText: '例如：不吃辣',
              ),
            ),
            TextField(
              key: const Key('preference-content'),
              controller: _content,
              enabled: !_saving,
              minLines: 2,
              maxLines: 5,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: '内容',
                hintText: '例如：做菜和点餐都不放辣椒',
              ),
            ),
            TextField(
              key: const Key('preference-source'),
              controller: _source,
              enabled: !_saving,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: '来源说明（可选）',
                hintText: '例如：对话中提到',
              ),
            ),
            const SizedBox(height: 8),
            const Text('保存后只是提议，需要你点「确认生效」才会用在对话里。'),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('preference-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存提议'),
        ),
      ],
    ),
  );

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.propose(
        category: _category,
        title: _title.text,
        content: _content.text,
        sourceDetail: _source.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = preferenceError(error);
        });
      }
    }
  }
}
