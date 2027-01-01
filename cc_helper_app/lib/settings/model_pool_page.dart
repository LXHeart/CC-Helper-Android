import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart' show CancelToken, DioException, DioExceptionType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/chat_controller.dart' show connectivityProvider;
import '../island/island_page.dart';
import '../local_agent/routing.dart';
import '../memory/personal_memory_page.dart' show LocalAssistantEntry;
import '../tokens/app_tokens.dart';
import 'model_calls.dart';
import 'model_pool.dart';
import 'model_pool_edits.dart';
import 'model_pool_service.dart';
import 'secure_secret_store.dart';
import 'settings_controller.dart' show settingsProvider;
import 'settings_store.dart';
import 'settings_widgets.dart';

/// 旧版单密钥只展示为待分配的供应商，不自动改变任何功能。
final visibleModelPoolProvider = Provider<ModelPoolConfig>((ref) {
  final pool = ref.watch(modelPoolProvider);
  if (!pool.needsLegacyChoice ||
      ref.watch(settingsProvider.select((s) => s.value?.keyConfigured)) !=
          true) {
    return pool;
  }
  return pool.withLegacyProvider(asr: ref.watch(cloudAsrProvider));
});

void _notice(BuildContext context, String message) {
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

/// 管理本地模型文件和供应商账户，不自动为业务分配新模型。
class ModelPoolPage extends ConsumerWidget {
  /// 从设置或对话的未配置提示进入。
  const ModelPoolPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pool = ref.watch(visibleModelPoolProvider);
    final ready = ref.watch(settingsPrefsProvider).hasValue;
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: '模型管理'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SettingsGroup(
            children: [
              SettingsRow(
                title: '本地模型',
                icon: 'brain',
                description: '下载、校验、启用或删除，查看存储空间',
                onTap: () => Navigator.of(context).push<void>(
                  IslandRoute<void>(
                    builder: (_) => const LocalAssistantEntry(showModels: true),
                  ),
                ),
              ),
              SettingsRow(
                title: 'AI 能力',
                icon: 'spark',
                description: '安装或接入后，在这里为各项功能选择模型',
                onTap: () => Navigator.of(context).push<void>(
                  IslandRoute<void>(builder: (_) => const AiCapabilitiesPage()),
                ),
              ),
            ],
          ),
          SettingsGroup(
            title: '已接入的供应商',
            note: '密钥加密保存在此设备，不随备份迁移。修改地址、协议或密钥后，需重新分配受影响的功能。',
            children: [
              for (final provider in pool.providers)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: _providerRow(context, ref, provider),
                ),
              SettingsRow(
                title: '添加供应商',
                icon: 'spark',
                onTap: ready ? () => _showCatalog(context, ref) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _providerRow(
    BuildContext context,
    WidgetRef ref,
    PoolProvider provider,
  ) {
    final enabledCount = provider.models.where((model) => model.enabled).length;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(provider.name),
      subtitle: Text(
        '${provider.baseUrl}\n已启用 $enabledCount 个模型 · ${provider.protocol.label}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: true,
      trailing: PopupMenuButton<String>(
        onSelected: (value) async {
          if (value == 'edit') {
            await _showProviderForm(context, ref, provider: provider);
          } else if (value == 'delete') {
            await _deleteProvider(context, ref, provider);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('编辑')),
          PopupMenuItem(value: 'delete', child: Text('删除')),
        ],
      ),
    );
  }

  Future<void> _showCatalog(BuildContext context, WidgetRef ref) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text(
                '选择供应商',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              for (final entry in providerPresets.entries)
                ListTile(
                  title: Text(entry.value.name),
                  subtitle: Text(entry.value.baseUrl),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(context, entry.key),
                ),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('自定义供应商'),
                onTap: () => Navigator.pop(context, 'custom'),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    final preset = providerPresets[selected];
    await _showProviderForm(context, ref, presetKey: selected, preset: preset);
  }

  Future<void> _showProviderForm(
    BuildContext context,
    WidgetRef ref, {
    PoolProvider? provider,
    String? presetKey,
    ({String name, String baseUrl, AiProtocol protocol})? preset,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _ProviderForm(
        provider: provider,
        presetKey: presetKey,
        preset: preset,
      ),
    );
  }

  Future<void> _deleteProvider(
    BuildContext context,
    WidgetRef ref,
    PoolProvider provider,
  ) async {
    final before = ref.read(visibleModelPoolProvider);
    final affected = before.assignments.keys
        .where((cap) => before.providerFor(cap)?.id == provider.id)
        .map((cap) => cap.label);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除供应商'),
        content: SingleChildScrollView(
          child: Text(
            '删除 ${provider.name} 及其模型配置？'
            '${affected.isEmpty ? '' : '\n将解除这些分配：${affected.join('、')}。'}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final pool = ref.read(visibleModelPoolProvider);
    if (!identical(pool, before) || !pool.providers.contains(provider)) {
      _notice(context, '供应商已变更，请重新打开。');
      return;
    }
    final updated = editModelProvider(pool, previous: provider, next: null);
    final controller = ref.read(modelPoolProvider.notifier);
    final clearLegacy = provider.id == 'legacy'
        ? ref.read(settingsProvider.notifier).clearKey
        : () async => true;
    try {
      final cleared = await saveProviderEdit(
        store: ref.read(secureSecretStoreProvider),
        previous: provider,
        next: null,
        newKey: null,
        savePool: () => controller.save(updated),
        clearLegacy: clearLegacy,
      );
      if (!context.mounted) return;
      if (!cleared) _notice(context, '供应商已删除，密钥未能清除。');
      if (updated.providerFor(AiCapability.text) != null) {
        ref.read(connectivityProvider.notifier).reportKeyConfigured();
      }
    } on Object {
      _notice(context, '设置未保存，请重试。');
    }
  }
}

extension _CapabilityCopy on AiCapability {
  String get help => switch (this) {
    AiCapability.text => '日常问答。只带上允许使用的上下文。',
    AiCapability.vision => '每次最多选 9 张图，压缩后合计不超过 8 MiB。本机最多处理 6 张图或页图。',
    AiCapability.asr => '决定松手后最终采用的转写结果。选择云端会上传原始录音。转写文字还会按润色和对话设置处理。',
    AiCapability.captions => '录音期间实时显示文字。最终转写使用语音识别中选定的模型。',
    AiCapability.polish => '只整理转写文字。完整指令会跳过润色，整理失败时保留基础清理结果。',
    AiCapability.tools => '需要模型规划的操作由它从第一轮处理。仅同一模型可在对话中接收工具结果，写入仍需通过业务确认。',
    AiCapability.intent => '识别业务意图。可让模型理解待办和闹钟，保存前先核对。',
    AiCapability.receipt => '从一张小票提取商家、实付、日期和分类，确认后才记账。',
    AiCapability.document => '读取文本文档内容。多种附件混发需选择同一个兼容模型。',
    AiCapability.pdf => '按页图读取 PDF，每份最多 8 页。本机最多处理 6 张页图。',
    AiCapability.noteSummary ||
    AiCapability.noteQa => '只使用命中的笔记片段。向云端提供笔记前会先说明接收方。',
    AiCapability.interview ||
    AiCapability.announcement => '根据本次提供的材料处理，不附加对话历史和个人记忆。',
    AiCapability.semantic => '关键词结果不足时在本机补充语义匹配。关闭后只查关键词。',
    AiCapability.memoryClassify => '判断本机助手识别体验中输入的文字属于哪类记忆，不自动保存。',
    AiCapability.preference => '可以明确要求提取偏好。日常对话不会为此另发给其他模型，保存前仍需确认。',
    AiCapability.review => '判断是否适合问候。另需确认后台设置和资料许可。本机只计次数，云端需返回用量回执。',
    AiCapability.opener => '生成主动开场白。另需确认后台设置和资料许可。本机只计次数，云端需返回用量回执。',
  };
  String get unassigned => switch (this) {
    AiCapability.semantic => '只查关键词',
    AiCapability.captions ||
    AiCapability.polish ||
    AiCapability.review ||
    AiCapability.opener ||
    AiCapability.preference ||
    AiCapability.intent ||
    AiCapability.memoryClassify ||
    AiCapability.tools => '关闭',
    _ => '未选择',
  };
}

const Map<String, List<AiCapability>> _groups = {
  '对话与操作': [
    AiCapability.text,
    AiCapability.vision,
    AiCapability.tools,
    AiCapability.intent,
  ],
  '语音输入': [AiCapability.asr, AiCapability.captions, AiCapability.polish],
  '文件与小票': [AiCapability.receipt, AiCapability.document, AiCapability.pdf],
  '笔记与写作': [
    AiCapability.noteSummary,
    AiCapability.noteQa,
    AiCapability.interview,
    AiCapability.announcement,
  ],
  '个人记忆': [
    AiCapability.semantic,
    AiCapability.memoryClassify,
    AiCapability.preference,
  ],
  '后台与问候': [AiCapability.review, AiCapability.opener],
};

/// 按任务直接选择一个兼容的模型。
class AiCapabilitiesPage extends ConsumerStatefulWidget {
  /// 无论是否已接入供应商，都可分配已安装的本地模型。
  const AiCapabilitiesPage({super.key, this.initial});

  /// 从语音等入口打开时直接展示对应选项。
  final AiCapability? initial;

  @override
  ConsumerState<AiCapabilitiesPage> createState() => _CapabilitiesState();
}

class _CapabilitiesState extends ConsumerState<AiCapabilitiesPage> {
  bool _opened = false;

  @override
  Widget build(BuildContext context) {
    final pool = ref.watch(visibleModelPoolProvider);
    final active = ref.watch(activeModelsProvider);
    final ready = ref.watch(settingsPrefsProvider).hasValue && active.hasValue;
    final models = active.value ?? const <String>{};
    if (ready && !_opened && widget.initial != null) {
      _opened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_assign(context, ref, pool, widget.initial!, models));
        }
      });
    }
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: 'AI 能力'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            '只使用选定的模型。选择并授权云端后，相关资料会直接发送给对应供应商。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          for (final group in _groups.entries)
            SettingsGroup(
              title: group.key,
              children: [
                for (final cap in group.value)
                  SettingsRow(
                    title: cap.label,
                    description: ready
                        ? _summary(pool, cap, models)
                        : '正在检查模型…',
                    onTap: ready
                        ? () => _assign(context, ref, pool, cap, models)
                        : null,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  String _summary(ModelPoolConfig pool, AiCapability cap, Set<String> models) {
    final local = pool.localFor(cap);
    if (local != null) {
      final reason = models.contains(local) ? '' : ' · 未安装或未启用';
      return '本机 · ${localModelLabels[local]}$reason';
    }
    final provider = pool.providerFor(cap);
    if (provider == null) {
      return cap == AiCapability.preference && pool.rulePreferences
          ? '仅用本机规则'
          : cap.unassigned;
    }
    final permission = pool.permits(cap) ? '' : ' · 待授权';
    return '云端 · ${pool.modelFor(cap)} · ${provider.name}$permission';
  }

  Future<void> _assign(
    BuildContext context,
    WidgetRef ref,
    ModelPoolConfig pool,
    AiCapability cap,
    Set<String> models,
  ) async {
    final options = <String?, ({String name, String? detail, bool enabled})>{
      null: (
        name: cap == AiCapability.preference ? '不使用模型' : cap.unassigned,
        detail: null,
        enabled: true,
      ),
      for (final entry in localModelLabels.entries)
        if (pool.supports(cap, 'local::${entry.key}'))
          'local::${entry.key}': (
            name: '本机 · ${entry.value}',
            detail: models.contains(entry.key) ? null : '未安装或未启用 · 前往本地模型',
            enabled: models.contains(entry.key),
          ),
    };
    final missing =
        <({PoolProvider provider, PoolModel model, String reason})>[];
    final cloud = cap != AiCapability.semantic && cap != AiCapability.captions;
    if (cloud) {
      for (final provider in pool.providers) {
        for (final model in provider.models) {
          final reason = pool.unavailableReason(cap, provider, model);
          if (reason != null) {
            missing.add((provider: provider, model: model, reason: reason));
            continue;
          }
          final manualUsage =
              (cap == AiCapability.review || cap == AiCapability.opener) &&
              !model.verified.contains(ModelFeature.usage);
          options['${provider.id}::${model.id}'] = (
            name: '云端 · ${model.id} · ${provider.name}',
            detail: manualUsage
                ? '${provider.baseUrl}\n用量回执未验证，缺少回执时保留预算预留'
                : provider.baseUrl,
            enabled: true,
          );
        }
      }
    }
    final available = options.entries.any(
      (e) => e.key != null && e.value.enabled,
    );
    var selected = pool.assignmentFor(cap);
    var granted = pool.hasCloudModel(cap) && pool.permits(cap);
    var rules = pool.rulePreferences;
    final allowActions =
        cap == AiCapability.intent ||
        cap == AiCapability.tools &&
            pool.assignmentFor(AiCapability.intent) == null;
    final initialScopes = {
      if (cap == pool.actionCapability)
        ...ActionScope.values.where(pool.allowsAction),
    };
    final scopes = {...initialScopes};
    PoolProvider? edit;
    String? focus;
    var install = false;
    var add = false;
    final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => StatefulBuilder(
        builder: (sheet, update) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            children: [
              Text(cap.label, style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(cap.help),
              if (!available)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('暂无可用模型。请先到模型管理安装或启用兼容模型，或核对供应商的模型能力。'),
                ),
              for (final entry in options.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.value.name),
                  subtitle: entry.value.detail == null
                      ? null
                      : Text(entry.value.detail!),
                  trailing: !entry.value.enabled
                      ? const Icon(Icons.chevron_right)
                      : selected == entry.key
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () {
                    if (!entry.value.enabled) {
                      install = true;
                      Navigator.pop(sheet, false);
                      return;
                    }
                    update(() {
                      if (selected != entry.key) {
                        granted = false;
                        scopes.clear();
                      }
                      selected = entry.key;
                    });
                  },
                ),
              if (cap == AiCapability.preference)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('本机规则提取偏好'),
                  subtitle: const Text('即使不使用模型，也可以从明确表达中提取偏好。'),
                  value: rules,
                  onChanged: (v) => update(() => rules = v),
                ),
              if (selected != null && !selected!.startsWith('local::'))
                if (cap.needsPermission)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: granted,
                    onChanged: (v) => update(() {
                      granted = v == true;
                      if (!granted) scopes.clear();
                    }),
                    title: Text(
                      '允许将${cap.label}所需的输入文字发送给${options[selected]?.name}',
                    ),
                    subtitle: const Text('不勾选时仅保存选择，暂停此云端调用。更换接收方后需重新确认。'),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('使用此功能时，相关资料会发送给所选云端服务。'),
                  ),
              if (allowActions && selected != null)
                for (final scope in ActionScope.values)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('用 AI 理解${scope.label}'),
                    subtitle: Text(
                      selected!.startsWith('local::')
                          ? '在本机理解本次内容和修改，确认后保存。'
                          : '将${scope.label}和接续修改的本次文字发送给 ${options[selected]?.name}，包括原来由本机处理的指令，可能产生费用。可选择仅本机处理。',
                    ),
                    value: scopes.contains(scope),
                    onChanged:
                        !cap.needsPermission ||
                            selected!.startsWith('local::') ||
                            granted
                        ? (v) => update(
                            () => v ? scopes.add(scope) : scopes.remove(scope),
                          )
                        : null,
                  ),
              if (missing.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  initiallyExpanded: !available,
                  title: Text('不可用的云端模型（${missing.length}）'),
                  children: [
                    for (final item in missing)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${item.model.id} · ${item.provider.name}'),
                        subtitle: Text('${item.reason} · 设置能力或重新检测'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          edit = item.provider;
                          focus = item.model.id;
                          Navigator.pop(sheet, false);
                        },
                      ),
                  ],
                ),
              if (cloud && pool.providers.isEmpty)
                TextButton(
                  onPressed: () {
                    add = true;
                    Navigator.pop(sheet, false);
                  },
                  child: const Text('添加供应商'),
                ),
              FilledButton(
                onPressed: options[selected]?.enabled == true
                    ? () => Navigator.pop(sheet, true)
                    : null,
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (install || add || edit != null) {
      if (install) {
        await Navigator.of(context).push<void>(
          IslandRoute<void>(
            builder: (_) => const LocalAssistantEntry(showModels: true),
          ),
        );
      } else if (add) {
        await const ModelPoolPage()._showCatalog(context, ref);
      } else {
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _ProviderForm(provider: edit, focus: focus),
        );
      }
      if (!context.mounted) return;
      final active = await ref.read(activeModelsProvider.future);
      if (context.mounted) {
        await _assign(
          context,
          ref,
          ref.read(visibleModelPoolProvider),
          cap,
          active,
        );
      }
      return;
    }
    if (save != true) return;
    if (!identical(ref.read(visibleModelPoolProvider), pool) ||
        (selected?.startsWith('local::') == true &&
            ref
                    .read(activeModelsProvider)
                    .value
                    ?.contains(selected!.substring(7)) !=
                true)) {
      _notice(context, '模型状态已变化，请重新选择。');
      return;
    }
    if (selected == pool.assignmentFor(cap) &&
        rules == pool.rulePreferences &&
        (!allowActions ||
            scopes.length == initialScopes.length &&
                scopes.containsAll(initialScopes)) &&
        (!cap.needsPermission ||
            !pool.hasCloudModel(cap) ||
            granted == pool.permits(cap))) {
      return;
    }
    final assignments = {...pool.assignments}..remove(cap);
    if (selected != null) assignments[cap] = selected!;
    var next = pool
        .copyWith(assignments: assignments, rulePreferences: rules)
        .withPermission(cap, granted);
    if (allowActions) next = next.withActions(scopes);
    final saved = await ref.read(modelPoolProvider.notifier).save(next);
    if (!saved && context.mounted) _notice(context, '设置未保存，请重试。');
  }
}

/// 只展示当前前台实例的调用结果，独立后台引擎的用量由预算账本核对。
class ModelCallsPage extends StatelessWidget {
  /// 不读取聊天、录音或资料正文。
  const ModelCallsPage({super.key, this.operationId});

  /// 从某条消息进入时仅展示对应步骤。
  final String? operationId;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTokens.of(Theme.of(context).brightness).color('bg'),
    appBar: const SettingsTopBar(title: '模型用量与调用记录'),
    body: ValueListenableBuilder<List<ModelCall>>(
      valueListenable: modelCalls,
      builder: (context, history, _) {
        final calls = operationId == null
            ? history
            : history
                  .where((item) => item.operationId == operationId)
                  .toList()
                  .reversed;
        final attempts = calls.where((call) => call.status.attempted).length;
        final counts = calls.map((c) => c.tokens).whereType<int>();
        final charges = calls.where(
          (c) => c.status.attempted && c.model?.startsWith('云端') == true,
        );
        final amounts = charges.map((c) => c.costCny).whereType<double>();
        final total = amounts.fold<double>(0, (sum, n) => sum + n);
        final unknown = charges.length - amounts.length;
        String two(int n) => n.toString().padLeft(2, '0');
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            SettingsGroup(
              title: operationId == null ? '本次运行 · 前台' : '本次操作 · 前台',
              note:
                  '仅在内存中保留最近 ${ModelCallHistory.limit} 条，重启后清空。只统计收到的用量回执，后台用量请查看后台思考预算。',
              children: [
                SettingsRow(
                  title: '调用 $attempts 次',
                  showChevron: false,
                  description: counts.isEmpty
                      ? '暂无用量回执'
                      : '${counts.length} 次有回执 · 共 ${counts.fold<int>(0, (a, b) => a + b)} Token',
                  trailing:
                      operationId != null ||
                          (calls.isEmpty && modelCalls.timings.isEmpty)
                      ? null
                      : TextButton(
                          onPressed: modelCalls.clear,
                          child: const Text('清空记录'),
                        ),
                ),
                if (charges.isNotEmpty)
                  SettingsRow(
                    title: '云端费用',
                    showChevron: false,
                    description: [
                      if (amounts.isNotEmpty)
                        '${amounts.length} 次已回执 · 合计 ¥${total.toStringAsFixed(6)}',
                      if (unknown > 0) '$unknown 次费用未知',
                    ].join(' · '),
                  ),
              ],
            ),
            if (operationId == null
                ? modelCalls.timings.isNotEmpty
                : modelCalls.timing(operationId) != null)
              SettingsGroup(
                title: '对话耗时',
                note: '从发送或松手开始计时。确认等待和保存耗时单独计算。',
                children: [
                  for (final timing
                      in operationId == null
                          ? modelCalls.timings.take(5)
                          : [modelCalls.timing(operationId)!])
                    SettingsRow(
                      title: timing.input.label,
                      description: timing.summary,
                      showChevron: false,
                    ),
                ],
              ),
            SettingsGroup(
              title: operationId == null ? '最近记录' : '本次操作 · 按完成顺序',
              children: [
                if (calls.isEmpty)
                  const SettingsRow(title: '暂无记录', showChevron: false),
                for (final call in calls)
                  SettingsRow(
                    title: '${call.capability.label} · ${call.status.label}',
                    description: call.model == null && call.tokens == null
                        ? null
                        : [
                            if (call.model != null) call.model!,
                            if (call.tokens != null) '${call.tokens} Token',
                            if (call.elapsed != null)
                              '${call.elapsed!.inMilliseconds} 毫秒',
                            if (call.status.attempted &&
                                (operationId != null ||
                                    call.costCny != null)) ...[
                              if (call.tokens == null) '无用量回执',
                              call.costCny == null
                                  ? '费用未知'
                                  : '¥${call.costCny}',
                            ],
                          ].join(' · '),
                    valueText:
                        '${two(call.time.hour)}:${two(call.time.minute)}:${two(call.time.second)}',
                    showChevron:
                        operationId == null && call.operationId != null,
                    onTap: operationId != null || call.operationId == null
                        ? null
                        : () => Navigator.of(context).push<void>(
                            IslandRoute<void>(
                              builder: (_) =>
                                  ModelCallsPage(operationId: call.operationId),
                            ),
                          ),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class _ProviderForm extends ConsumerStatefulWidget {
  const _ProviderForm({this.provider, this.presetKey, this.preset, this.focus});
  final String? focus;
  final PoolProvider? provider;
  final String? presetKey;
  final ({String name, String baseUrl, AiProtocol protocol})? preset;
  @override
  ConsumerState<_ProviderForm> createState() => _ProviderFormState();
}

class _ProviderFormState extends ConsumerState<_ProviderForm> {
  late final TextEditingController _name;
  late final TextEditingController _url;
  late final TextEditingController _key;
  late final TextEditingController _context;
  late final TextEditingController _threshold;
  late AiProtocol _protocol;
  List<String> _models = [];
  final Map<String, Set<ModelFeature>> _features = {};
  final Map<String, Set<ModelFeature>> _verified = {};
  final Map<String, Set<ModelFeature>> _unsupported = {};
  AsrAdapter? _adapter;

  final Set<String> _tested = {};
  final Set<String> _selected = {};
  String? _savedKey;
  CancelToken? _request;
  bool _saving = false;
  bool get _loading => _request != null || _saving;
  bool _keyReady = true;
  String? _error;
  bool _advanced = false;

  @override
  void initState() {
    super.initState();
    final provider = widget.provider;
    final preset = widget.preset;
    _name = TextEditingController(text: provider?.name ?? preset?.name ?? '');
    _url = TextEditingController(
      text: provider?.baseUrl ?? preset?.baseUrl ?? '',
    );
    _key = TextEditingController();
    _context = TextEditingController(
      text: '${provider?.contextWindow ?? kDefaultContextWindow}',
    );
    _threshold = TextEditingController(
      text: '${provider?.compressionThreshold ?? kDefaultCompressionThreshold}',
    );
    _protocol =
        provider?.protocol ?? preset?.protocol ?? AiProtocol.chatCompletions;
    _models = provider?.models.map((model) => model.id).toSet().toList() ?? [];
    if (widget.focus != null && _models.remove(widget.focus)) {
      _models.insert(0, widget.focus!);
    }
    _adapter = provider?.asrAdapter;
    for (final model in provider?.models ?? const <PoolModel>[]) {
      _features[model.id] = model.features;
      _verified[model.id] = model.verified;
      _unsupported[model.id] = model.unsupported;
    }
    _selected.addAll(
      provider?.models
              .where((model) => model.enabled)
              .map((model) => model.id) ??
          const [],
    );
    if (provider != null) {
      _keyReady = false;
      _loadSavedKey(provider.id);
    }
  }

  Future<void> _loadSavedKey(String id) async {
    try {
      final savedKey = await ref
          .read(secureSecretStoreProvider)
          .read(id == 'legacy' ? kSecureApiKey : '$kModelPoolSecretPrefix$id');
      if (!mounted) return;
      _savedKey = savedKey;
      setState(() => _keyReady = true);
    } on Object {
      if (mounted) {
        setState(() {
          _keyReady = true;
          _error = '密钥读取失败，请重试';
        });
      }
    }
  }

  @override
  void dispose() {
    _request?.cancel();
    _savedKey = null;
    _name.dispose();
    _url.dispose();
    _key.dispose();
    _context.dispose();
    _threshold.dispose();
    super.dispose();
  }

  // 保存过的密钥只属于原来的接口，换地址后须显式填写新密钥。
  String _endpoint(String url) => url.trim().replaceFirst(RegExp(r'/+$'), '');

  bool get _endpointChanged =>
      widget.provider != null &&
      _endpoint(_url.text) != _endpoint(widget.provider!.baseUrl);

  String get _effectiveKey {
    final typed = _key.text.trim();
    if (typed.isNotEmpty || _endpointChanged) return typed;
    return _savedKey ?? '';
  }

  void _cancel({bool changed = false}) {
    _request?.cancel();
    setState(() {
      _request = null;
      _error = null;
      if (changed) {
        _selected.clear();
        _tested.clear();
        _verified.clear();
        _unsupported.clear();
      }
    });
  }

  // 只呈现固定文案。平台异常可能包含请求头、密钥或响应正文。
  String _fetchError(Object error) {
    if (error is EmptyModelList) return '没有可用模型，请在供应商后台开通模型后重试';
    if (error is DioException) {
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) return '访问被拒绝，请核对密钥和模型读取权限';
      if (status == 429) return '请求过于频繁，请稍后重试';
      if (status == 404) return '未找到模型接口，请核对 API 地址和协议';
      if (error.error is! FormatException) return '无法连接模型服务，请检查网络和服务地址后重试';
    }
    return '模型列表格式不正确，请核对 API 地址和协议';
  }

  // 每次连接都由独立令牌标识。即使用户改回原值，旧回包也无法更新表单。
  Future<void> _connect({String? model, bool detect = false}) async {
    if (_loading) return;
    final key = _effectiveKey;
    final url = _url.text.trim();
    final protocol = _protocol;
    if (!_keyReady || key.isEmpty || url.isEmpty) {
      setState(() {
        _error = _endpointChanged && url.isNotEmpty && key.isEmpty
            ? 'API 地址已更换，请重新填写密钥'
            : '请填写 API 地址和密钥';
      });
      return;
    }
    if (!_validUrl(url)) {
      setState(() => _error = '请填写有效的 HTTPS 地址，不要包含密钥或查询参数');
      return;
    }
    if (detect && model != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('检测模型能力？'),
          content: SingleChildScrollView(
            child: Text(
              '$model\n$url\n\n按当前协议最多发送 5 次测试请求，可能产生费用。只发送固定文字、纯色图片、模拟工具定义和一秒合成静音，不读取对话、文件、录音或记忆。不会执行任何工具。',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('开始检测'),
            ),
          ],
        ),
      );
      if (!mounted ||
          ok != true ||
          _loading ||
          key != _effectiveKey ||
          url != _url.text.trim() ||
          protocol != _protocol) {
        return;
      }
    }
    final token = CancelToken();
    setState(() {
      _request = token;
      _error = null;
    });
    final service = ref.read(modelPoolServiceProvider);
    bool current() => mounted && _request == token;
    try {
      if (model == null) {
        final models = await service.fetchModels(
          baseUrl: url,
          protocol: protocol,
          key: key,
          cancelToken: token,
        );
        if (!current()) return;
        // 旧版 Google 清单使用完整的 models/... 路径，保留已有分配所用的 ID。
        if (protocol == AiProtocol.googleGenerateContent) {
          final old = _models.toSet();
          for (var i = 0; i < models.length; i++) {
            final path = 'models/${models[i]}';
            if (old.contains(path) && !old.contains(models[i])) {
              models[i] = path;
            }
          }
        }
        final available = models.toSet();
        final removed = _selected.difference(available);
        _models = models;
        _selected.retainAll(available);
        _tested.retainAll(available);
        if (removed.isNotEmpty) _error = '以下已选模型不再提供：${removed.join('、')}';
      } else if (detect) {
        final report = await service.detect(
          provider: _draft,
          model: model,
          key: key,
          cancelToken: token,
        );
        if (!current()) return;
        final verified = report.verified;
        final unsupported = report.unsupported;
        if (verified.isEmpty && unsupported.isEmpty) {
          _error = '暂时无法判断模型能力，请检查连接后重试。';
          return;
        }
        // 未返回明确信号的能力保留原声明。只有新发现的纯语音模型才删除默认的文字标签。
        final previous = _features[model];
        final features = {...?previous, ...verified}..removeAll(unsupported);
        if (verified.contains(ModelFeature.streaming)) {
          features.add(ModelFeature.text);
          unsupported.remove(ModelFeature.text);
        }
        _verified[model] = {...?_verified[model], ...verified}
          ..removeAll(unsupported);
        _unsupported[model] = {...?_unsupported[model], ...unsupported}
          ..removeAll(_verified[model]!);
        _features[model] = features;
        if (verified.contains(ModelFeature.text) ||
            verified.contains(ModelFeature.streaming) ||
            verified.contains(ModelFeature.asr)) {
          _tested.add(model);
        } else {
          _tested.remove(model);
          if (features.isEmpty) _selected.remove(model);
        }
        if (mounted) _notice(context, '已完成检测。请核对能力、勾选需要启用的模型并保存。');
      } else {
        final features = _featuresFor(model);
        if (features.isEmpty) throw const FormatException('尚无可用能力');
        if (features.contains(ModelFeature.text)) {
          final passed = await service.testModel(
            baseUrl: url,
            protocol: protocol,
            key: key,
            model: model,
            cancelToken: token,
          );
          if (!current()) return;
          if (!passed) throw const FormatException('没有收到有效回复');
        }
        if (features.contains(ModelFeature.asr)) {
          final passed = await service.testAsrModel(
            baseUrl: url,
            adapter: _draft.asrAdapter,
            key: key,
            model: model,
            cancelToken: token,
          );
          if (!current()) return;
          if (!passed) throw const FormatException('转写接口未通过验证');
        }
        _verified[model] = {
          ...?_verified[model],
          ...features.where(
            (f) => f == ModelFeature.text || f == ModelFeature.asr,
          ),
        };
        _unsupported[model] = {...?_unsupported[model]}
          ..removeAll(_verified[model]!);
        _tested.add(model);
      }
    } on Object catch (error) {
      if (!current()) return;
      if (model != null && !detect) {
        _tested.remove(model);
        _selected.remove(model);
      }
      final timeout =
          error is TimeoutException ||
          error is DioException &&
              const {
                DioExceptionType.connectionTimeout,
                DioExceptionType.sendTimeout,
                DioExceptionType.receiveTimeout,
              }.contains(error.type);
      _error = timeout
          ? '连接超时，请重试'
          : model == null
          ? _fetchError(error)
          : '$model 连接失败，请检查配置后重试';
    } finally {
      if (current()) setState(() => _request = null);
    }
  }

  Set<ModelFeature> _featuresFor(String id) =>
      _features[id] ?? const {ModelFeature.text};

  PoolProvider get _draft => PoolProvider(
    id: 'draft',
    name: '',
    baseUrl: _url.text.trim(),
    protocol: _protocol,
    models: const [],
    asrAdapter: _adapter,
  );

  Future<void> _editFeatures([String? id]) async {
    final selected = {..._featuresFor(id ?? '')};
    if (selected.isEmpty) selected.add(ModelFeature.text);
    var input = id ?? '';
    final draft = _draft;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(id == null ? '手动添加模型' : '模型能力'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (id == null)
                  TextField(
                    autofocus: true,
                    decoration: const InputDecoration(labelText: '模型 ID'),
                    onChanged: (value) => update(() => input = value.trim()),
                  )
                else
                  Text(id),
                const SizedBox(height: 8),
                const Text('按供应商说明勾选能力。连接测试仅验证文字或语音接口，不验证图片、工具或用量回执。'),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final feature in ModelFeature.values)
                      if (draft.allows(feature))
                        FilterChip(
                          label: Text(feature.label),
                          selected: selected.contains(feature),
                          onSelected: (checked) => update(() {
                            if (checked) {
                              selected.add(feature);
                              if (feature != ModelFeature.asr) {
                                selected.add(ModelFeature.text);
                              }
                            } else if (feature == ModelFeature.text) {
                              selected.removeWhere(
                                (f) => f != ModelFeature.asr,
                              );
                            } else {
                              selected.remove(feature);
                            }
                          }),
                        ),
                  ],
                ),
                if (selected.contains(ModelFeature.asr))
                  const Text('语音测试只发送 1 秒合成静音，不读取录音。'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed:
                  input.isEmpty ||
                      selected.isEmpty ||
                      input.contains('::') ||
                      input.contains(RegExp(r'[?&#\s]')) ||
                      id == null && _models.contains(input)
                  ? null
                  : () => Navigator.pop(dialog, true),
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      if (id == null) _models = [input, ..._models];
      _features[input] = selected;
      _unsupported[input] = {...?_unsupported[input]}..removeAll(selected);
      _selected.remove(input);
      _tested.remove(input);
    });
  }

  String _featureStatus(String model) {
    final features = _featuresFor(model);
    final passed = _verified[model] ?? const <ModelFeature>{};
    final failed = _unsupported[model] ?? const <ModelFeature>{};
    final unknown = ModelFeature.values.where(_draft.allows).toSet()
      ..removeAll(features)
      ..removeAll(failed)
      ..removeAll(passed);
    String labels(Iterable<ModelFeature> values) =>
        values.map((f) => f.label).join('、');
    final manual = features.difference(passed);
    return [
      if (passed.intersection(features).isNotEmpty)
        '已验证 · ${labels(passed.intersection(features))}',
      if (manual.isNotEmpty) '声明未验证 · ${labels(manual)}',
      if (failed.isNotEmpty) '未通过 · ${labels(failed)}',
      if (unknown.isNotEmpty) '未知 · ${labels(unknown)}',
      if (passed.difference(features).isNotEmpty)
        '已验证未启用 · ${labels(passed.difference(features))}',
    ].join('\n');
  }

  Widget _modelTile(String model) {
    return Column(
      children: [
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          value: _selected.contains(model),
          title: Text(model),
          subtitle: Text(_featureStatus(model)),
          secondary: TextButton(
            onPressed: _loading || !_keyReady
                ? null
                : () => _connect(model: model),
            child: Text(_tested.contains(model) ? '已通过' : '测试连接'),
          ),
          onChanged:
              _loading ||
                  (!_selected.contains(model) && !_tested.contains(model))
              ? null
              : (enabled) => setState(() {
                  if (enabled == true) {
                    _selected.add(model);
                  } else {
                    _selected.remove(model);
                  }
                }),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: _loading ? null : () => _editFeatures(model),
              child: const Text('设置能力'),
            ),
            TextButton(
              onPressed: _loading || !_keyReady
                  ? null
                  : () => _connect(model: model, detect: true),
              child: const Text('自动检测'),
            ),
          ],
        ),
      ],
    );
  }

  bool _validUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        (uri.scheme == 'https' ||
            uri.scheme == 'http' &&
                const {'localhost', '127.0.0.1', '::1'}.contains(uri.host));
  }

  Future<void> _save() async {
    if (_loading) return;
    if (_name.text.trim().isEmpty || _url.text.trim().isEmpty) {
      setState(() => _error = '请填写供应商名称和 API 地址');
      return;
    }
    if (!_validUrl(_url.text.trim())) {
      setState(() => _error = '请填写有效的 HTTPS 地址，不要包含密钥或查询参数');
      return;
    }
    final sameConnection =
        widget.provider != null &&
        !_endpointChanged &&
        _protocol == widget.provider!.protocol &&
        _key.text.trim().isEmpty;
    if (_selected.isEmpty && !sameConnection) {
      setState(() => _error = '请测试并选择至少一个模型');
      return;
    }
    final contextWindow = int.tryParse(_context.text);
    final compressionThreshold = int.tryParse(_threshold.text);
    if (contextWindow == null ||
        compressionThreshold == null ||
        contextWindow <= 0 ||
        compressionThreshold <= 0 ||
        compressionThreshold > contextWindow) {
      setState(() => _error = '高级设置须为正整数，压缩阈值不能高于上下文窗口');
      return;
    }
    final old = widget.provider;
    final key = _effectiveKey;
    if (key.isEmpty) {
      setState(() => _error = '请填写 API 密钥');
      return;
    }
    final rotate =
        old == null ||
        _endpointChanged ||
        _key.text.trim().isNotEmpty && key != _savedKey;
    final id = rotate
        ? '${widget.presetKey ?? 'custom'}-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}'
        : old.id;
    final pool = ref.read(visibleModelPoolProvider);
    if (old != null && !pool.providers.contains(old)) {
      setState(() => _error = '供应商配置已变，请关闭后重新打开。');
      return;
    }
    final next = PoolProvider(
      id: id,
      name: _name.text.trim(),
      baseUrl: _endpoint(_url.text),
      protocol: _protocol,
      asrAdapter: _draft.asrAdapter,
      models: [
        for (final model in _models)
          PoolModel(
            id: model,
            enabled: _selected.contains(model),
            features: _featuresFor(model),
            verified: _verified[model] ?? const {},
            unsupported: _unsupported[model] ?? const {},
          ),
      ],
      contextWindow: contextWindow,
      compressionThreshold: compressionThreshold,
    );
    final updated = editModelProvider(pool, previous: old, next: next);
    final removed = pool.assignments.keys.where(
      (cap) => updated.assignmentFor(cap) == null,
    );
    if (removed.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('以下功能需要重新选择模型'),
          content: Text(
            '${removed.map((cap) => cap.label).join('、')}。保存后请到 AI 能力重新设置。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('继续保存'),
            ),
          ],
        ),
      );
      if (!mounted || ok != true) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final controller = ref.read(modelPoolProvider.notifier);
      final clearLegacy = old?.id == 'legacy'
          ? ref.read(settingsProvider.notifier).clearKey
          : () async => true;
      final cleared = await saveProviderEdit(
        store: ref.read(secureSecretStoreProvider),
        previous: old,
        next: next,
        newKey: rotate ? key : null,
        savePool: () async {
          if (!mounted ||
              !identical(pool, ref.read(visibleModelPoolProvider))) {
            return false;
          }
          return controller.save(updated);
        },
        clearLegacy: clearLegacy,
      );
      if (!mounted) return;
      _key.clear();
      _savedKey = null;
      if (!cleared) _notice(context, '新配置已保存，旧密钥未能清除。');
      if (updated.providerFor(AiCapability.text) != null) {
        ref.read(connectivityProvider.notifier).reportKeyConfigured();
      }
      Navigator.pop(context);
    } on Object {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '保存失败，请重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(modelPoolServiceProvider);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .94,
      child: Column(
        children: [
          AppBar(
            title: Text(widget.provider == null ? '添加供应商' : '编辑供应商'),
            automaticallyImplyLeading: false,
            actions: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                _field('供应商名称', _name),
                _field('API 地址', _url),
                DropdownButtonFormField<AiProtocol>(
                  initialValue: _protocol,
                  isExpanded: true,
                  style: Theme.of(context).textTheme.bodyMedium,
                  decoration: const InputDecoration(labelText: '接口协议'),
                  items: [
                    for (final protocol in AiProtocol.values)
                      DropdownMenuItem(
                        value: protocol,
                        child: Text(
                          protocol.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) {
                          if (value == null || value == _protocol) return;
                          _protocol = value;
                          _adapter = null;
                          _features.clear();
                          _cancel(changed: true);
                        },
                ),
                _field(
                  'API 密钥',
                  _key,
                  obscure: true,
                  hint: widget.provider == null || _endpointChanged
                      ? '粘贴密钥'
                      : '留空以保留已保存密钥',
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading || !_keyReady ? null : () => _connect(),
                  icon: const Icon(Icons.download),
                  label: Text(
                    _request != null
                        ? '正在连接…'
                        : _models.isEmpty
                        ? '获取模型'
                        : '重新获取模型',
                  ),
                ),
                if (_request != null)
                  TextButton(
                    onPressed: () => _cancel(),
                    child: const Text('取消连接'),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                TextButton(
                  onPressed: _loading ? null : () => _editFeatures(),
                  child: const Text('手动添加模型'),
                ),
                if (_models.isNotEmpty) ...[
                  const Text(
                    '测试通过后勾选启用。测试连接只验证文字或语音，可能产生费用。自动检测会分项验证能力。',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (_models.any(
                    (id) => _featuresFor(id).contains(ModelFeature.asr),
                  ))
                    DropdownButtonFormField<AsrAdapter>(
                      initialValue: _draft.asrAdapter,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: '语音接口 · 测试只发一秒合成静音',
                      ),
                      items: [
                        for (final a in AsrAdapter.values)
                          DropdownMenuItem(
                            value: a,
                            child: Text(
                              '${a.label} · ${a.path}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _loading
                          ? null
                          : (value) {
                              if (value == null || value == _draft.asrAdapter) {
                                return;
                              }
                              setState(() {
                                _adapter = value;
                                for (final id in _models.where(
                                  (id) =>
                                      _featuresFor(id)
                                          .contains(ModelFeature.asr),
                                )) {
                                  _selected.remove(id);
                                  _tested.remove(id);
                                  _verified[id] = {...?_verified[id]}
                                    ..remove(ModelFeature.asr);
                                  _unsupported[id] = {...?_unsupported[id]}
                                    ..remove(ModelFeature.asr);
                                }
                              });
                            },
                    ),
                  for (final model in _models) _modelTile(model),
                ],
                const SizedBox(height: 8),
                ExpansionTile(
                  title: const Text('高级'),
                  initiallyExpanded: _advanced,
                  onExpansionChanged: (value) => _advanced = value,
                  children: [
                    const Text('按 Token 估算。超过压缩阈值时只移除旧历史，本次输入超出窗口时会提示分段。'),
                    Row(
                      children: [
                        Expanded(
                          child: _field('上下文窗口', _context, number: true),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _field('压缩阈值', _threshold, number: true),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _loading ? null : _save,
                  child: Text(
                    widget.provider == null ? '保存供应商和所选模型' : '保存供应商修改',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    bool obscure = false,
    bool number = false,
    String? hint,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      controller: controller,
      enabled: !_saving,
      onChanged: controller == _url || controller == _key
          ? (_) {
              // 切换地址后，连尚未保存的密钥也不能复用。
              if (controller == _url) _key.clear();
              _cancel(changed: true);
            }
          : null,
      autocorrect: !obscure,
      enableSuggestions: !obscure,
      obscureText: obscure,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(labelText: label, hintText: hint),
    ),
  );
}
