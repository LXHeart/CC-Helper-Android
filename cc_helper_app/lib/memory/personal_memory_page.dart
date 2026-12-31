import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core_logic/core/core.dart' show coreNow;
import '../settings/settings_widgets.dart';
import '../local_agent/local_assistant_page.dart';
import '../data_center/data_center_widgets.dart'
    show DataCenterChip, DataCenterCard;
import '../tokens/app_tokens.dart';
import 'personal_memory.dart';
import 'outreach_page.dart';
import 'memory_policy.dart';
import 'personal_memory_controller.dart';
import 'personal_memory_store.dart';
import 'preference_controller.dart';
import 'preference_store.dart';
import 'user_preference.dart';
import 'weekly_summary.dart' show addDaysKey, mondayKeyOf;
import 'weekly_summary_controller.dart';
import 'weekly_summary_store.dart';

/// 从聊天、记忆或设置进入，共用当前会话的来源编辑器。
class LocalAssistantEntry extends ConsumerWidget {
  /// 默认打开记忆查找。
  const LocalAssistantEntry({super.key, this.showModels = false});

  /// 从设置进入时直接打开模型管理。
  final bool showModels;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LocalAssistantPage(
    showModels: showModels,
    openSource: (item) async {
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _MemoryEditor(
          item: item,
          controller: ref.read(personalMemoryControllerProvider),
        ),
      );
    },
  );
}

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
  WeeklySummaryPreview? _weeklyPreview;

  /// 顶部两屏切换（P1-D 1.3.1）：`true` = 「关于你」摘要，`false` = 现有条目列表。
  ///
  /// 摘要屏是新增的只读拼装视图（默认入口）；列表仍是完整管理视图，两者并列。
  bool _showAbout = false;
  String _filter = '全部';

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
          title: '我的记忆',
          actions: <Widget>[
            IconButton(
              tooltip: '本机助手',
              icon: const Icon(Icons.search),
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LocalAssistantEntry(),
                      ),
                    ),
            ),
            IconButton(
              tooltip: '主动建议与临时记忆',
              icon: const Icon(Icons.tune),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const OutreachPage()),
              ),
            ),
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
                ? _readableView(tokens, value, prefs, summaries)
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

  String _sourceLabel(PersonalMemory item, {bool overview = false}) =>
      switch (item.source) {
        'conversation' => '对话经历',
        'review' => '本机回顾的手工笔记',
        'correction' => '你纠正的记忆',
        _ => overview ? '你手动记录' : '你手动保存',
      };

  bool _matchesFilter(PersonalMemory item) {
    final now = coreNow().millisecondsSinceEpoch;
    final expired = memoryExpired(item.expiresAt, now);
    final active = MemoryUse.values.any((use) => item.allows(use, now));
    return switch (_filter) {
      '使用中' => active,
      '已停用' => !expired && !active,
      '已过期' => expired,
      '重要经历' =>
        item.sourceRef?.startsWith('experience:') == true ||
            item.sourceRef == 'self:english-overtime',
      _ => true,
    };
  }

  String _otherUses(PersonalMemory item, int now) => item.allowedUses
      .where((use) => use != MemoryUse.conversation && item.allows(use, now))
      .map((use) => use.label)
      .join('、');

  String _conversationOffMessage(PersonalMemory item) {
    final others = _otherUses(item, coreNow().millisecondsSinceEpoch);
    return others.isEmpty ? '普通对话用途已关闭。' : '普通对话用途已关闭。仍可用于$others，可在编辑中撤回。';
  }

  String _memoryUseLabel(PersonalMemory item) {
    final now = coreNow().millisecondsSinceEpoch;
    if (memoryExpired(item.expiresAt, now)) return '已过期，各项用途均已失效';
    final others = _otherUses(item, now);
    final conversation = item.allows(MemoryUse.conversation, now)
        ? '已允许在相关对话中发送'
        : '普通对话用途已关闭';
    return others.isEmpty ? conversation : '$conversation。其他用途：$others';
  }

  Widget _body(
    AppTokenSet tokens,
    PersonalMemoryRead value,
    AsyncValue<PreferenceRead> prefs,
    AsyncValue<WeeklySummaryRead> summaries,
  ) => ListView(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 32),
    children: <Widget>[
      DataCenterCard(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '你可以决定记住哪些事',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tokens.color('text'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '可手动记录，或在右上角授权自动记住重要经历。默认只保存在本机。打开「用于 AI 对话」后，'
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
            ],
          ),
        ),
      ),
      if (_feedback != null) _feedbackBanner(tokens),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        children: [
          for (final label in ['全部', '使用中', '已停用', '已过期', '重要经历'])
            DataCenterChip(
              label: label,
              selected: label == _filter,
              onTap: () => setState(() => _filter = label),
            ),
        ],
      ),
      if (value.items.isNotEmpty && !value.items.any(_matchesFilter))
        Text('没有符合条件的记忆', style: TextStyle(color: tokens.color('sub'))),
      if (value.items.isEmpty)
        DataCenterCard(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: <Widget>[
                Text(
                  '还没有保存个人记忆',
                  style: TextStyle(color: tokens.color('text')),
                ),
                const SizedBox(height: 8),
                Text(
                  '点右上角「新增」，写下一条希望以后找得到的信息。',
                  style: TextStyle(color: tokens.color('sub')),
                ),
              ],
            ),
          ),
        ),
      for (final item in value.items.where(_matchesFilter)) _item(tokens, item),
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

  /// 写入结果反馈条（两屏共用；语义与文案不变）。
  Widget _feedbackBanner(AppTokenSet tokens) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(
        _feedback!,
        key: const Key('memory-feedback'),
        style: TextStyle(color: tokens.color('text')),
      ),
    ),
  );

  Widget _readableView(
    AppTokenSet tokens,
    PersonalMemoryRead value,
    AsyncValue<PreferenceRead> prefs,
    AsyncValue<WeeklySummaryRead> summaries,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Wrap(
          children: <Widget>[
            _viewChip(chipKey: 'memory-view-about', label: '关于你', about: true),
            const SizedBox(width: 8),
            _viewChip(chipKey: 'memory-view-list', label: '全部条目', about: false),
          ],
        ),
      ),
      Expanded(
        child: _showAbout
            ? _aboutBody(tokens, value, prefs, summaries)
            : _body(tokens, value, prefs, summaries),
      ),
    ],
  );

  /// 顶部切换钮（与今日页筛选 chip 同款形态）。
  Widget _viewChip({
    required String chipKey,
    required String label,
    required bool about,
  }) => DataCenterChip(
    key: ValueKey<String>(chipKey),
    label: label,
    selected: _showAbout == about,
    onTap: () => setState(() => _showAbout = about),
  );

  Widget _sectionTitle(AppTokenSet tokens, String text) => Text(
    text,
    style: TextStyle(
      fontSize: AppFontScale.h1.size,
      fontWeight: FontWeight.w600,
      color: tokens.color('text'),
    ),
  );

  /// 「关于你」摘要屏（P1-D 设计 1.3.1）：三区块全部是三层现有数据的只读拼装，
  /// 不新增存储键、不产生新数据；逐条删除 / 停用复用列表侧同一套命令。
  Widget _aboutBody(
    AppTokenSet tokens,
    PersonalMemoryRead value,
    AsyncValue<PreferenceRead> prefs,
    AsyncValue<WeeklySummaryRead> summaries,
  ) => ListView(
    key: const Key('memory-about'),
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
    children: <Widget>[
      Text(
        '这里只拼装本机已有的记忆：事实、偏好与本周摘要。'
        '内容原样呈现，不评价、不改写；删除与停用都要你亲手点。',
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          height: 1.5,
          color: tokens.color('sub'),
        ),
      ),
      if (_feedback != null) _feedbackBanner(tokens),
      const SizedBox(height: 20),
      _aboutFactsSection(tokens, value),
      const SizedBox(height: 28),
      _aboutPreferencesSection(tokens, prefs),
      const SizedBox(height: 28),
      _aboutWeeklySection(tokens, summaries),
    ],
  );

  /// 事实区块：只列 `enabled = true` 的条目（设计 1.3.1）。
  Widget _aboutFactsSection(AppTokenSet tokens, PersonalMemoryRead value) {
    final now = coreNow().millisecondsSinceEpoch;
    final enabled = <PersonalMemory>[
      for (final item in value.items)
        if (MemoryUse.values.any((use) => item.allows(use, now))) item,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sectionTitle(tokens, '事实'),
        const SizedBox(height: 8),
        Text(
          '这里列出至少有一个用途仍生效的记忆。可在「编辑」中管理各项授权。',
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            height: 1.5,
            color: tokens.color('sub'),
          ),
        ),
        const SizedBox(height: 16),
        if (enabled.isEmpty)
          Text(
            '还没有授权使用的个人记忆。可在「全部条目」里管理。',
            style: TextStyle(color: tokens.color('sub')),
          )
        else
          for (final item in enabled) _aboutFactItem(tokens, item),
      ],
    );
  }

  /// 摘要页的一条事实：标题 / 内容 / 来源与创建时间；可编辑、停用、删除。
  Widget _aboutFactItem(AppTokenSet tokens, PersonalMemory item) => _aboutCard(
    tokens,
    key: ValueKey<String>('about-fact-${item.id}'),
    title: item.title,
    content: item.content,
    meta:
        '来源：${_sourceLabel(item, overview: true)} · 创建于 ${_date(item.createdAt)}'
        ' · ${_memoryUseLabel(item)}',
    actions: Row(
      children: <Widget>[
        TextButton(
          key: ValueKey<String>('about-fact-edit-${item.id}'),
          onPressed: _busy ? null : () => _edit(item),
          style: _linkStyle(tokens, 'blue-d'),
          child: const Text('编辑'),
        ),
        if (item.allows(
          MemoryUse.conversation,
          coreNow().millisecondsSinceEpoch,
        ))
          TextButton(
            key: ValueKey<String>('about-fact-disable-${item.id}'),
            onPressed: _busy
                ? null
                : () => _run(
                    () => ref
                        .read(personalMemoryControllerProvider)
                        .setEnabled(item, false),
                    _conversationOffMessage(item),
                  ),
            style: _linkStyle(tokens, 'blue-d'),
            child: const Text('关闭对话用途'),
          ),
        TextButton(
          key: ValueKey<String>('about-fact-forget-${item.id}'),
          onPressed: _busy ? null : () => _forget(item),
          style: _linkStyle(tokens, 'danger'),
          child: const Text('忘记'),
        ),
      ],
    ),
  );

  Widget _aboutCard(
    AppTokenSet tokens, {
    required Key key,
    required String title,
    required String content,
    required String meta,
    required Widget actions,
  }) => Container(
    key: key,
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
                title,
                style: TextStyle(
                  fontSize: AppFontScale.body.size,
                  fontWeight: FontWeight.w600,
                  color: tokens.color('text'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                content,
                style: TextStyle(height: 1.5, color: tokens.color('text')),
              ),
              const SizedBox(height: 8),
              Text(
                meta,
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 4), child: actions),
      ],
    ),
  );

  /// 偏好区块：只列 `active` 且未过期的条目，按五档分类分组（1.3.1 / 1.3.4）。
  Widget _aboutPreferencesSection(
    AppTokenSet tokens,
    AsyncValue<PreferenceRead> prefs,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      _sectionTitle(tokens, '偏好'),
      const SizedBox(height: 8),
      Text(
        '你确认过的偏好，按分类分组。'
        '待确认、已停用与已过期的条目只在「全部条目」里。',
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          height: 1.5,
          color: tokens.color('sub'),
        ),
      ),
      const SizedBox(height: 16),
      prefs.when(
        data: (value) {
          if (!value.readable) {
            return Text(
              '偏好读取失败，已有内容未被覆盖。',
              style: TextStyle(color: tokens.color('text')),
            );
          }
          final active = <PreferenceCategory, List<UserPreference>>{};
          for (final item in value.items) {
            if (item.isActive && !_isExpired(item)) {
              (active[item.category] ??= []).add(item);
            }
          }
          if (active.isEmpty) {
            return Text(
              '还没有已生效的偏好。确认一条偏好提议后，它会出现在这里。',
              style: TextStyle(color: tokens.color('sub')),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final category in PreferenceCategory.values)
                if (active[category] case final items?)
                  _aboutPreferenceGroup(tokens, category, items),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Text(
          '偏好读取失败，已有内容未被覆盖。',
          style: TextStyle(color: tokens.color('text')),
        ),
      ),
    ],
  );

  /// 一档分类的分组标题 + 组内条目（空分类不出现）。
  Widget _aboutPreferenceGroup(
    AppTokenSet tokens,
    PreferenceCategory category,
    List<UserPreference> items,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Text(
          category.label,
          key: ValueKey<String>(
            'about-preference-group-${category.storageValue}',
          ),
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            fontWeight: FontWeight.w600,
            color: tokens.color('sub'),
            fontFamilyFallback: AppFontScale.sansStack,
          ),
        ),
      ),
      for (final item in items) _aboutPreferenceItem(tokens, item),
    ],
  );

  /// 摘要页的一条偏好：分类分组由组标题承担，条目带来源、提议时间与生效时间。
  Widget _aboutPreferenceItem(AppTokenSet tokens, UserPreference item) {
    final confirmedAt = item.confirmedAt;
    var meta =
        '来源：${item.source == 'correction' ? '对话纠错' : '你手动记录'}'
        ' · 提议于 ${_date(item.createdAt)}';
    if (confirmedAt != null) meta = '$meta · 生效于 ${_date(confirmedAt)}';
    return _aboutCard(
      tokens,
      key: ValueKey<String>('about-preference-${item.id}'),
      title: item.title,
      content: item.content,
      meta: meta,
      actions: Wrap(
        spacing: 4,
        children: <Widget>[
          TextButton(
            key: ValueKey<String>('about-preference-disable-${item.id}'),
            onPressed: _busy
                ? null
                : () => _run(
                    () => ref
                        .read(preferenceControllerProvider)
                        .setEnabled(item, false),
                    '偏好已停用，保留在本机。',
                  ),
            style: _linkStyle(tokens, 'blue-d'),
            child: const Text('停用'),
          ),
          TextButton(
            key: ValueKey<String>('about-preference-forget-${item.id}'),
            onPressed: _busy ? null : () => _forgetPreference(item),
            style: _linkStyle(tokens, 'danger'),
            child: const Text('忘记'),
          ),
        ],
      ),
    );
  }

  String _weeklyTitle(String weekStart, String currentWeek) {
    final period = weekStart == currentWeek
        ? '本周'
        : weekStart == addDaysKey(currentWeek, -7)
        ? '上周'
        : '最近一份摘要';
    return '$period（$weekStart 起）';
  }

  /// 本周摘要区块：只读呈现最新一条（设计 1.3.1），读失败如实标。
  Widget _aboutWeeklySection(
    AppTokenSet tokens,
    AsyncValue<WeeklySummaryRead> summaries,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      _sectionTitle(tokens, '本周摘要'),
      const SizedBox(height: 8),
      Text(
        '只读：由本地规则聚合，不能在这里编辑。',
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
              key: const ValueKey<String>('about-weekly-error'),
              style: TextStyle(color: tokens.color('text')),
            );
          }
          if (value.items.isEmpty) {
            return Text(
              '还没有本周摘要。可以在「全部条目」里生成一次。',
              key: const ValueKey<String>('about-weekly-empty'),
              style: TextStyle(color: tokens.color('sub')),
            );
          }
          final latest = value.items.first;
          final currentWeek = mondayKeyOf(coreNow().toLocal());
          return Container(
            key: ValueKey<String>('about-weekly-${latest.weekStart}'),
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.color('card'),
              borderRadius: BorderRadius.all(tokens.radius('r-xl')),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (latest.weekStart != currentWeek) const Text('本周摘要尚未生成'),
                Text(
                  _weeklyTitle(latest.weekStart, currentWeek),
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
          key: const ValueKey<String>('about-weekly-error'),
          style: TextStyle(color: tokens.color('text')),
        ),
      ),
    ],
  );

  /// 读侧现算是否过期（设计 1.3.4：不设后台清理，读到即按过期呈现）。
  bool _isExpired(UserPreference item) {
    final expiresAt = item.expiresAt;
    return expiresAt != null &&
        expiresAt <= DateTime.now().millisecondsSinceEpoch;
  }

  /// 「已过期」分组的归组口径（设计 1.3.4 · 工单步骤 8 · 评审 C1 回修）：
  /// 读侧现算过期，`active` 与 `pending` 都归入「已过期」——正常操作里
  /// `confirm` 会把 `expiresAt` 清为 `null`（裁决 3），真实可到期的是对话
  /// 检测生成的 `pending` 候选，不把它算作「已过期」该组就永远收不到条目。
  /// 已停用（`disabled`）条目即便带着过去的 `expiresAt` 也留在常规列表里按
  /// 「已停用」呈现，两个分组不混淆。
  bool _isExpiredItem(UserPreference item) =>
      item.status != PreferenceStatus.disabled && _isExpired(item);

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
              ? _preferenceList(tokens, value.items)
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

  /// 偏好列表（P1-D 设计 1.3.4，工单步骤 8）。
  ///
  /// 读侧现算过期（`expiresAt <= now`，`disabled` 除外）的条目归入「已过期」
  /// 分组，不再混在常规列表里、也不伪装成「已生效」/「待确认」；其余条目保持
  /// 原有逐条渲染（状态 / 来源 / 时间文案不改，只做追加）。不设后台清理、
  /// 不因过期写盘。
  Widget _preferenceList(AppTokenSet tokens, List<UserPreference> items) {
    final expired = <UserPreference>[
      for (final item in items)
        if (_isExpiredItem(item)) item,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (items.isEmpty)
          Text(
            '还没有偏好。点右上角「新增偏好」，写下一条希望以后不用重复说的事。',
            style: TextStyle(color: tokens.color('sub')),
          ),
        for (final item in items)
          if (!_isExpiredItem(item)) _preferenceItem(tokens, item),
        if (expired.isNotEmpty) _expiredPreferencesGroup(tokens, expired),
      ],
    );
  }

  /// 偏好行文案：P1-2 原文（状态 · 来源 · 提议于 · 生效于）保持不动，
  /// 按 P1-D 设计 1.3.3 在行尾追加中可信度小字（「可信度 0.7」式）。
  ///
  /// [expired] 为 true 时用于「已过期」分组：按读侧现算结果标「已过期」与
  /// 过期时刻，不把过期条目说成「已生效」（设计 1.4「过期如实呈现」）。
  String _preferenceMeta(UserPreference item, {bool expired = false}) {
    final buffer = StringBuffer(expired ? '状态：已过期' : '状态：${item.status.label}');
    final sourceLabel = item.source == 'correction' ? '对话纠错' : '你手动记录';
    buffer.write(' · 来源：$sourceLabel');
    final detail = item.sourceDetail;
    if (detail.isNotEmpty) buffer.write('（$detail）');
    buffer.write(' · 提议于 ${_date(item.createdAt)}');
    final confirmedAt = item.confirmedAt;
    if (confirmedAt != null) {
      buffer.write(' · 生效于 ${_date(confirmedAt)}');
    }
    final expiresAt = item.expiresAt;
    if (expired && expiresAt != null) {
      buffer.write(' · 过期于 ${_date(expiresAt)}');
    } else if (item.status == PreferenceStatus.pending && expiresAt != null) {
      buffer.write(' · 有效至 ${_date(expiresAt)}');
    }
    if (_isMediumConfidence(item.confidence)) {
      buffer.write(' · 可信度 ${_confidenceLabel(item.confidence)}');
    }
    return buffer.toString();
  }

  /// 中可信度档位（设计 1.3.3）：`0.5 ≤ confidence < 0.8` 标注；
  /// 高可信度（≥ 0.8）不标注，低可信度（< 0.5）只在候选区带「待确认」态。
  bool _isMediumConfidence(double confidence) =>
      confidence >= 0.5 && confidence < 0.8;

  /// 可信度按两位小数呈现，去掉无意义的尾零（`0.70` → 「0.7」）。
  String _confidenceLabel(double confidence) {
    var text = confidence.toStringAsFixed(2);
    while (text.endsWith('0')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.endsWith('.')) text = text.substring(0, text.length - 1);
    return text;
  }

  /// 「已过期」分组（设计 1.3.4）：与「已停用」并列的独立分组，
  /// 只收读侧现算过期（`expiresAt <= now` 且非 `disabled`）的条目。
  /// 过期 `active` 不删除，可「恢复生效」（`reconfirm`）或「忘记」；
  /// 过期 `pending` 候选可「确认生效」（`confirm`）或「不用此条」
  /// （`reject`，删除并写 7 天冷却）。
  Widget _expiredPreferencesGroup(
    AppTokenSet tokens,
    List<UserPreference> items,
  ) => Column(
    key: const Key('preference-expired-group'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(
          '已过期',
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            fontWeight: FontWeight.w600,
            color: tokens.color('sub'),
            fontFamilyFallback: AppFontScale.sansStack,
          ),
        ),
      ),
      Text(
        '已到期的条目不会进入对话上下文，都保留在本机。'
        '已生效的可恢复或忘记；候选可「确认生效」或「不用此条」'
        '（之后 7 天内不再提议）。',
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          height: 1.5,
          color: tokens.color('sub'),
        ),
      ),
      const SizedBox(height: 12),
      for (final item in items) _expiredPreferenceItem(tokens, item),
    ],
  );

  /// 「已过期」分组内的一条：如实标「已过期」与过期时刻。
  /// 动作：过期 `active`（旧数据）给「恢复生效」（`reconfirm`）+「忘记」
  /// （现有确认门）；过期 `pending` 候选给「确认生效」（`confirm`）与
  /// 「不用此条」（`reject`，删除并写 7 天冷却）——与常规待确认行的两动作
  /// 一致；若不写冷却，同内容会立刻再被提议（评审 C8）。
  Widget _expiredPreferenceItem(AppTokenSet tokens, UserPreference item) =>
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
                    _preferenceMeta(item, expired: true),
                    style: TextStyle(
                      fontSize: AppFontScale.bodySmall.size,
                      color: tokens.color('sub'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: Row(
                children: <Widget>[
                  // 过期 active（旧数据）→ 一键恢复。
                  if (item.status == PreferenceStatus.active)
                    TextButton(
                      key: ValueKey('preference-reconfirm-${item.id}'),
                      onPressed: _busy
                          ? null
                          : () => _run(
                              () => ref
                                  .read(preferenceControllerProvider)
                                  .reconfirm(item),
                              '这条偏好已恢复生效。',
                            ),
                      style: _linkStyle(tokens, 'blue-d'),
                      child: const Text('恢复生效'),
                    ),
                  // 过期候选仍占着「待确认」名额（store 的 pendingExists 不看
                  //   过期）→ 必须同时给确认与拒绝两个口；缺了「不用此条」就
                  //   无法写 7 天冷却，同内容会立刻再被提议（评审 C8）。
                  if (item.status == PreferenceStatus.pending)
                    TextButton(
                      key: ValueKey('preference-expired-confirm-${item.id}'),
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
                  if (item.status == PreferenceStatus.pending)
                    TextButton(
                      key: ValueKey('preference-expired-reject-${item.id}'),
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
                  if (item.status != PreferenceStatus.pending)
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
        ),
      );

  Widget _preferenceItem(AppTokenSet tokens, UserPreference item) => Container(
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
                _preferenceMeta(item),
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
                  key: ValueKey('preference-edit-${item.id}'),
                  onPressed: _busy ? null : () => _editPreference(item),
                  style: _linkStyle(tokens, 'blue-d'),
                  child: const Text('编辑'),
                ),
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
        if (_weeklyPreview case final preview?) ...<Widget>[
          _weeklyPreviewCard(tokens, preview),
          const SizedBox(height: 16),
        ],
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
            final currentWeek = mondayKeyOf(coreNow().toLocal());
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
                  if (latest.weekStart != currentWeek) const Text('本周摘要尚未生成'),
                  Text(
                    _weeklyTitle(latest.weekStart, currentWeek),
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

  Widget _weeklyPreviewCard(AppTokenSet tokens, WeeklySummaryPreview preview) {
    final summary = preview.summary;
    if (summary == null) {
      return Container(
        key: const Key('weekly-preview-empty'),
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
              '这一周还没有可汇总的记录。',
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                fontWeight: FontWeight.w600,
                color: tokens.color('text'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '没有保存摘要。',
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('sub'),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('weekly-discard'),
                onPressed: _busy ? null : _discardWeeklyPreview,
                child: const Text('丢弃'),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      key: const Key('weekly-preview'),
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
            '待保存预览 · ${_weeklyTitle(summary.weekStart, mondayKeyOf(coreNow()))}',
            style: TextStyle(
              fontSize: AppFontScale.body.size,
              fontWeight: FontWeight.w600,
              color: tokens.color('text'),
            ),
          ),
          const SizedBox(height: 8),
          for (final line in summary.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                line,
                style: TextStyle(height: 1.5, color: tokens.color('text')),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            '尚未保存；保存后才会在简报与对话里引用。',
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('sub'),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: <Widget>[
              TextButton(
                key: const Key('weekly-discard'),
                onPressed: _busy ? null : _discardWeeklyPreview,
                child: const Text('丢弃'),
              ),
              FilledButton(
                key: const Key('weekly-save'),
                onPressed: _busy ? null : _saveWeekly,
                child: const Text('保存摘要'),
              ),
            ],
          ),
        ],
      ),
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
                '来源：${_sourceLabel(item)} · '
                '${item.retainedFromChat ? "删除对话时保留 · " : ""}'
                '${item.occurredOn == null ? "" : "发生于 ${item.occurredOn} · "}'
                '更新于 ${_date(item.updatedAt)}',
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
          description: _memoryUseLabel(item),
          trailing: Switch(
            key: ValueKey('memory-enabled-${item.id}'),
            value: item.allows(
              MemoryUse.conversation,
              coreNow().millisecondsSinceEpoch,
            ),
            onChanged:
                _busy ||
                    memoryExpired(
                      item.expiresAt,
                      coreNow().millisecondsSinceEpoch,
                    )
                ? null
                : (enabled) => _run(
                    () => ref
                        .read(personalMemoryControllerProvider)
                        .setEnabled(item, enabled),
                    enabled
                        ? '已允许在相关对话中使用这条记忆。'
                        : _conversationOffMessage(item),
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
    final result = await showDialog<PreferenceProposeResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _PreferenceEditor(controller: ref.read(preferenceControllerProvider)),
    );
    if (!mounted || result == null) return;
    // 手动入口也走去重（评审 C3）：命中去重时没有新建条目可确认，不能提示
    //   「请确认是否生效」，也不能把新写的标题当已保存——如实说明只合并了来源。
    setState(
      () => _feedback = result == PreferenceProposeResult.created
          ? '偏好已提议，请确认是否生效。'
          : '已有相同内容的偏好，这次只补了来源说明，没有新建；可在下面查看原条目。',
    );
  }

  Future<void> _editPreference(UserPreference item) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PreferenceEditor(
        controller: ref.read(preferenceControllerProvider),
        item: item,
      ),
    );
    if (!mounted || saved != true) return;
    setState(() => _feedback = '偏好提议已修改，仍需确认后生效。');
  }

  Future<void> _generateWeekly() async {
    setState(() {
      _busy = true;
      _feedback = null;
    });
    String message;
    try {
      final preview = await previewWeeklySummary(ref);
      if (!mounted) return;
      setState(() {
        _weeklyPreview = preview;
        _busy = false;
        _feedback = preview.isEmpty
            ? '这一周没有可汇总的记录，未保存摘要。'
            : '已生成本周摘要预览，保存后才会写入。';
      });
      return;
    } on Object {
      message = '本周摘要生成失败，未保存，请重试。';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedback = message;
    });
  }

  void _discardWeeklyPreview() {
    setState(() {
      _weeklyPreview = null;
      _feedback = '已丢弃本周摘要预览，没有写入。';
    });
  }

  Future<void> _saveWeekly() async {
    final summary = _weeklyPreview?.summary;
    if (summary == null) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    String message;
    var saved = false;
    try {
      await saveWeeklySummary(ref, summary);
      message = '本周摘要已保存，可在简报与对话里引用。';
      saved = true;
    } on Object {
      message = '本周摘要保存失败，预览还在，请重试。';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (saved) _weeklyPreview = null;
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

  String _date(int timestamp) => _memoryDate(timestamp);
}

String _memoryDate(int timestamp) {
  final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)} ${two(date.hour)}:${two(date.minute)}';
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
  late MemoryPrivacy _privacy = widget.item?.privacy ?? MemoryPrivacy.ordinary;
  late final Set<MemoryUse> _allowedUses = <MemoryUse>{
    ...?widget.item?.allowedUses,
  };
  late int _expiryDays = widget.item?.expiresAt == null ? 0 : -1;
  bool _privateConfirmed = false;
  bool _saving = false;

  String _existingExpiryLabel(int expiresAt) {
    final date = _memoryDate(expiresAt);
    return memoryExpired(expiresAt, coreNow().millisecondsSinceEpoch)
        ? '已过期（$date）'
        : '保留原有效期（$date）';
  }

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
            const SizedBox(height: 8),
            DropdownButtonFormField<MemoryPrivacy>(
              key: const Key('memory-privacy'),
              initialValue: _privacy,
              decoration: const InputDecoration(labelText: '隐私等级'),
              items: <DropdownMenuItem<MemoryPrivacy>>[
                for (final privacy in <MemoryPrivacy>[
                  MemoryPrivacy.ordinary,
                  MemoryPrivacy.private,
                  MemoryPrivacy.highlyConfidential,
                ])
                  DropdownMenuItem(value: privacy, child: Text(privacy.label)),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() {
                          _privacy = value;
                          _privateConfirmed = false;
                        });
                      }
                    },
            ),
            if (_privacy == MemoryPrivacy.private)
              CheckboxListTile(
                key: const Key('memory-private-confirm'),
                contentPadding: EdgeInsets.zero,
                title: const Text('我确认将这条私密信息保存在本机'),
                subtitle: const Text('是否发送仍由下方各项用途分别决定'),
                value: _privateConfirmed,
                onChanged: _saving
                    ? null
                    : (value) =>
                          setState(() => _privateConfirmed = value == true),
              ),
            if (_privacy == MemoryPrivacy.highlyConfidential)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('高度机密内容不能保存为个人记忆。'),
              ),
            for (final use in <MemoryUse>[
              MemoryUse.proactiveChat,
              MemoryUse.backgroundReview,
              MemoryUse.scheduleSuggestion,
            ])
              SwitchListTile(
                key: Key('memory-use-${use.storageValue}'),
                contentPadding: EdgeInsets.zero,
                title: Text('允许用于${use.label}'),
                subtitle: const Text('与普通对话授权分开管理'),
                value: _allowedUses.contains(use),
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                        if (value == true) {
                          _allowedUses.add(use);
                        } else {
                          _allowedUses.remove(use);
                        }
                      }),
              ),
            DropdownButtonFormField<int>(
              key: const Key('memory-expiry'),
              initialValue: _expiryDays,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '有效期'),
              items: <DropdownMenuItem<int>>[
                if (widget.item?.expiresAt != null)
                  const DropdownMenuItem(value: -1, child: Text('保留原有效期')),
                const DropdownMenuItem(value: 0, child: Text('长期有效')),
                const DropdownMenuItem(value: 30, child: Text('30 天')),
                const DropdownMenuItem(value: 90, child: Text('90 天')),
                const DropdownMenuItem(value: 365, child: Text('1 年')),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _expiryDays = value ?? 0),
            ),
            if (widget.item?.expiresAt case final expiresAt?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_existingExpiryLabel(expiresAt)),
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
        privacy: _privacy,
        allowedUses: _allowedUses.toList(growable: false),
        clearExpiry: _expiryDays == 0,
        expiresAt: _expiryDays < 0
            ? widget.item?.expiresAt
            : _expiryDays == 0
            ? null
            : coreNow().add(Duration(days: _expiryDays)).millisecondsSinceEpoch,
        confirmPrivate: _privacy == MemoryPrivacy.private && _privateConfirmed,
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
  const _PreferenceEditor({required this.controller, this.item});
  final PreferenceController controller;
  final UserPreference? item;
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
  void initState() {
    super.initState();
    final item = widget.item;
    if (item != null) {
      _category = item.category;
      _title.text = item.title;
      _content.text = item.content;
      _source.text = item.sourceDetail;
    }
  }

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
      title: Text(widget.item == null ? '新增偏好提议' : '编辑偏好提议'),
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
          // 弹窗结果是 PreferenceProposeResult（created / merged）：取消必须
          //   回 null，不能回 bool（类型不符会在 pop 时抛错）。
          onPressed: _saving ? null : () => Navigator.pop(context),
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
      final item = widget.item;
      if (item != null) {
        await widget.controller.edit(
          item,
          category: _category,
          title: _title.text,
          content: _content.text,
          sourceDetail: _source.text,
        );
        if (mounted) Navigator.pop(context, true);
        return;
      }
      final result = await widget.controller.propose(
        category: _category,
        title: _title.text,
        content: _content.text,
        sourceDetail: _source.text,
      );
      // created / merged 都算「输入已被处理」，但调用方要按结果给不同反馈
      //   （评审 C3：merged 没有新条目可确认）。
      if (mounted) Navigator.pop(context, result);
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
