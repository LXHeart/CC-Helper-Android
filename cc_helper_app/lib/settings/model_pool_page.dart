import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../tokens/app_tokens.dart';
import 'model_pool.dart';
import 'settings_widgets.dart';
import 'settings_store.dart';
import '../ai/dio_asr_client.dart' show kAsrModel;
import '../ai/dio_llm_client.dart' show kLlmModel;
import '../local_agent/routing.dart';
import 'model_pool_service.dart';
import '../chat/chat_controller.dart' show connectivityProvider;
import 'settings_controller.dart' show settingsProvider;
import 'secure_secret_store.dart';

extension _CapabilityLabels on AiCapability {
  String get title => switch (this) {
    AiCapability.text => '文字对话',
    AiCapability.asr => '语音识别',
    AiCapability.vision => '图片理解',
    AiCapability.polish => '语音润色',
  };

  String get upload => switch (this) {
    AiCapability.text => '对话和文档',
    AiCapability.asr => '原始录音',
    AiCapability.vision => '图片和提问',
    AiCapability.polish => '转写文字',
  };

  String localLabel(Set<String> models) => switch (this) {
    AiCapability.asr => models.contains('asr') ? 'Qwen3-ASR-0.6B' : '本机听写',
    AiCapability.polish =>
      models.contains('vl') ? 'Qwen3-VL-2B' : '基础整理（去除语气词）',
    _ => models.contains('vl') ? 'Qwen3-VL-2B' : '需安装或启用本地模型',
  };
}

final _visiblePoolProvider = Provider<ModelPoolConfig>((ref) {
  final pool = ref.watch(modelPoolProvider);
  if (pool.providers.isNotEmpty ||
      ref.watch(settingsProvider).value?.keyConfigured != true) {
    return pool;
  }
  final asr = ref.watch(cloudAsrProvider);
  return pool.copyWith(
    providers: [
      PoolProvider(
        id: legacyProvider.id,
        name: legacyProvider.name,
        baseUrl: legacyProvider.baseUrl,
        protocol: legacyProvider.protocol,
        models: [
          ...legacyProvider.models,
          if (asr) const PoolModel(id: kAsrModel),
        ],
      ),
    ],
    assignments: {
      AiCapability.text: 'legacy::$kLlmModel',
      AiCapability.polish: 'legacy::$kLlmModel',
      if (asr) AiCapability.asr: 'legacy::$kAsrModel',
    },
  );
});

class ModelPoolPage extends ConsumerWidget {
  const ModelPoolPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pool = ref.watch(_visiblePoolProvider);
    final mode = ref.watch(aiModeProvider);
    final models = ref.watch(activeModelsProvider);
    final ready = ref.watch(settingsPrefsProvider).hasValue;
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const SettingsTopBar(title: 'AI 服务'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SettingsGroup(
            children: [
              SettingsRow(
                title: '运行模式',
                valueText: ready ? mode.label : '读取中',
                description: mode.description,
                onTap: ready ? () => _selectMode(context, ref, mode) : null,
              ),
            ],
          ),
          const SizedBox(height: 14),
          SettingsGroup(
            title: '功能分配',
            note: '语音识别只决定录音去向。转写后的文字还会按语音润色和对话设置处理。',
            children: [
              for (final capability in AiCapability.values)
                SettingsRow(
                  title: capability.title,
                  description: models.hasValue
                      ? _summary(pool, capability, mode, models.requireValue)
                      : '正在检查本地模型…',
                  onTap: ready
                      ? () => _assign(
                          context,
                          ref,
                          pool,
                          capability,
                          mode,
                          models.value ?? {},
                        )
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 14),
          SettingsGroup(
            title: '已接入的供应商',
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

  String _summary(
    ModelPoolConfig pool,
    AiCapability cap,
    AiMode global,
    Set<String> models,
  ) {
    final mode = pool.modeFor(global, cap);
    final provider = pool.providerFor(cap);
    final cloud = provider == null
        ? null
        : '${pool.modelFor(cap)} · ${provider.name}';
    final local = cap.localLabel(models);
    if (mode == AiMode.local) {
      return cloud == null ? '本机 · $local' : '本机 · $local（云端暂不生效）';
    }
    if (mode == AiMode.cloud) {
      return cloud == null ? '未分配可用的云端模型' : '云端 · $cloud\n上传${cap.upload}';
    }
    if (cap == AiCapability.asr || cap == AiCapability.polish) {
      return cloud != null && pool.canUseVoiceCloud(cap, global, models)
          ? '自动 · $cloud\n上传${cap.upload}'
          : '自动 · $local';
    }
    if (cloud == null) return '自动 · $local（未分配云端模型）';
    if (!models.contains('vl')) return '自动 · $cloud\n上传${cap.upload}';
    return '自动 · $local 优先\n复杂任务可上传${cap.upload}至 $cloud';
  }

  void _saveError(BuildContext context) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('设置未保存，请重试。')));
    }
  }

  Future<void> _selectMode(
    BuildContext context,
    WidgetRef ref,
    AiMode current,
  ) async {
    final selected = await showModalBottomSheet<AiMode>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final mode in AiMode.values)
              ListTile(
                title: Text(mode.label),
                subtitle: Text(mode.description),
                trailing: mode == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, mode),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted || selected == null || selected == current) return;
    final saved = await ref.read(modelPoolProvider.notifier).saveMode(selected);
    if (context.mounted && !saved) _saveError(context);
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

  Future<void> _assign(
    BuildContext context,
    WidgetRef ref,
    ModelPoolConfig pool,
    AiCapability cap,
    AiMode global,
    Set<String> models,
  ) async {
    final options = {
      for (final provider in pool.providers)
        for (final model in provider.models)
          if (model.enabled)
            '${provider.id}::${model.id}': '${model.id} · ${provider.name}',
    };
    final provider = pool.providerFor(cap);
    var selected = provider == null
        ? null
        : '${provider.id}::${pool.modelFor(cap)}';
    var preference = pool.preference(cap);
    final mixed = global == AiMode.auto;
    final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) {
          final requiresCloud = mixed && preference == AiMode.cloud;
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              children: [
                Text(cap.title, style: Theme.of(sheet).textTheme.titleLarge),
                const SizedBox(height: 12),
                if (mixed)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final item in [
                        AiMode.auto,
                        AiMode.local,
                        AiMode.cloud,
                      ])
                        ChoiceChip(
                          label: Text(switch (item) {
                            AiMode.auto => '自动选择',
                            AiMode.local => '仅本机',
                            AiMode.cloud => '指定云端',
                          }),
                          selected: preference == item,
                          onSelected: (_) => update(() => preference = item),
                        ),
                    ],
                  )
                else
                  Text('当前使用${global.label}，更改云端模型不会覆盖自动混合下的处理方式。'),
                const SizedBox(height: 12),
                Text('本机 · ${cap.localLabel(models)}'),
                if (cap == AiCapability.polish) const Text('润色失败时保留基础整理后的文字。'),
                const SizedBox(height: 16),
                Text('云端模型', style: Theme.of(sheet).textTheme.titleMedium),
                Text(
                  global == AiMode.local || mixed && preference == AiMode.local
                      ? '只保存选择，当前不会上传${cap.upload}。'
                      : '使用云端时会上传${cap.upload}。',
                ),
                if (options.isEmpty) const Text('请先在 AI 服务中添加供应商并启用模型。'),
                if (requiresCloud && selected == null && options.isNotEmpty)
                  const Text('请先选择一个云端模型。'),
                for (final option in <String?, String>{
                  null: '未分配',
                  ...options,
                }.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(option.value),
                    trailing: selected == option.key
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () => update(() => selected = option.key),
                  ),
                FilledButton(
                  onPressed: requiresCloud && selected == null
                      ? null
                      : () => Navigator.pop(sheet, true),
                  child: const Text('保存'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (save != true || !context.mounted) return;
    final assignments = {...pool.assignments};
    if (selected == null) {
      assignments.remove(cap);
    } else {
      assignments[cap] = selected!;
    }
    final saved = await ref
        .read(modelPoolProvider.notifier)
        .save(
          pool.copyWith(
            assignments: assignments,
            preferences: {...pool.preferences, if (mixed) cap: preference},
          ),
        );
    if (!saved && context.mounted) _saveError(context);
  }

  Future<void> _showCatalog(BuildContext context, WidgetRef ref) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除供应商'),
        content: Text('删除 ${provider.name} 及其模型配置？'),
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
    final pool = ref.read(_visiblePoolProvider);
    final modelIds = provider.models.map((model) => model.id).toSet();
    final assignments = Map<AiCapability, String>.of(pool.assignments)
      ..removeWhere(
        (_, assignment) =>
            assignment.startsWith('${provider.id}::') ||
            modelIds.contains(assignment),
      );
    final saved = await ref
        .read(modelPoolProvider.notifier)
        .save(
          pool.copyWith(
            providers: pool.providers
                .where((item) => item.id != provider.id)
                .toList(),
            assignments: assignments,
          ),
        );
    if (!context.mounted) return;
    if (!saved) {
      _saveError(context);
      return;
    }
    try {
      if (provider.id == 'legacy') {
        if (!await ref.read(settingsProvider.notifier).clearKey()) {
          throw StateError('密钥未清除');
        }
        if (context.mounted &&
            ref.read(modelPoolProvider).providers.isNotEmpty) {
          ref.read(connectivityProvider.notifier).reportKeyConfigured();
        }
      } else {
        await ref
            .read(secureSecretStoreProvider)
            .delete('$kModelPoolSecretPrefix${provider.id}');
      }
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('供应商已删除，密钥未能清除')));
      }
    }
  }
}

class _ProviderForm extends ConsumerStatefulWidget {
  const _ProviderForm({this.provider, this.presetKey, this.preset});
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
  final Set<String> _tested = {};
  final Set<String> _selected = {};
  String? _savedKey;
  bool _loading = false;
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
    _context = TextEditingController(text: '${provider?.contextWindow ?? 272}');
    _threshold = TextEditingController(
      text: '${provider?.compressionThreshold ?? 200}',
    );
    _protocol =
        provider?.protocol ?? preset?.protocol ?? AiProtocol.chatCompletions;
    _models = provider?.models.map((model) => model.id).toList() ?? [];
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
      _savedKey = await ref
          .read(secureSecretStoreProvider)
          .read(id == 'legacy' ? kSecureApiKey : '$kModelPoolSecretPrefix$id');
      if (mounted) setState(() => _keyReady = true);
    } on Object {
      if (mounted)
        setState(() {
          _keyReady = true;
          _error = '密钥读取失败，请重试';
        });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _key.dispose();
    _context.dispose();
    _threshold.dispose();
    super.dispose();
  }

  String get _effectiveKey =>
      _key.text.trim().isNotEmpty ? _key.text.trim() : (_savedKey ?? '');

  Future<void> _fetch() async {
    if (ref.read(aiModeProvider) == AiMode.local) {
      setState(() => _error = '请先退出纯本地模式。');
      return;
    }
    if (!_keyReady || _effectiveKey.isEmpty || _url.text.trim().isEmpty) {
      setState(() => _error = '请填写 API 地址和密钥');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _tested.clear();
      _selected.clear();
    });
    try {
      final models = await ModelPoolService().fetchModels(
        baseUrl: _url.text.trim(),
        protocol: _protocol,
        key: _effectiveKey,
      );
      if (!mounted) return;
      setState(() {
        _models = models;
        _loading = false;
      });
    } on Object {
      if (mounted)
        setState(() {
          _loading = false;
          _error = '获取模型失败，请检查地址、协议和密钥';
        });
    }
  }

  Future<void> _test(String model) async {
    if (ref.read(aiModeProvider) == AiMode.local) {
      setState(() => _error = '请先退出纯本地模式。');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ModelPoolService().testModel(
        baseUrl: _url.text.trim(),
        protocol: _protocol,
        key: _effectiveKey,
        model: model,
      );
      if (mounted)
        setState(() {
          _tested.add(model);
          _loading = false;
        });
    } on Object {
      if (mounted)
        setState(() {
          _tested.remove(model);
          _loading = false;
          _error = '$model 连接失败';
        });
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _url.text.trim().isEmpty) {
      setState(() => _error = '请填写供应商名称和 API 地址');
      return;
    }
    if (_selected.isEmpty || !_selected.every(_tested.contains)) {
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
    final id =
        old?.id ??
        '${widget.presetKey ?? 'custom'}-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(9999)}';
    final key = _effectiveKey;
    if (key.isEmpty) {
      setState(() => _error = '请填写 API 密钥');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final secretStore = ref.read(secureSecretStoreProvider);
      final slot = id == 'legacy'
          ? kSecureApiKey
          : '$kModelPoolSecretPrefix$id';
      final previousKey = await secretStore.read(slot);
      if (_key.text.trim().isNotEmpty) await secretStore.write(slot, key);
      final pool = ref.read(_visiblePoolProvider);
      final next = PoolProvider(
        id: id,
        name: _name.text.trim(),
        baseUrl: _url.text.trim().replaceAll(RegExp(r'/$'), ''),
        protocol: _protocol,
        models: [
          for (final model in _models)
            PoolModel(id: model, enabled: _selected.contains(model)),
        ],
        contextWindow: contextWindow,
        compressionThreshold: compressionThreshold,
      );
      final providers = [
        ...pool.providers.where((provider) => provider.id != old?.id),
        next,
      ];
      final saved = await ref
          .read(modelPoolProvider.notifier)
          .save(pool.copyWith(providers: providers));
      if (!saved) {
        if (_key.text.trim().isNotEmpty) {
          if (previousKey == null) {
            await secretStore.delete(slot);
          } else {
            await secretStore.write(slot, previousKey);
          }
        }
        throw StateError('设置未保存');
      }
      ref.read(connectivityProvider.notifier).reportKeyConfigured();
      if (mounted) Navigator.pop(context);
    } on Object {
      if (mounted)
        setState(() {
          _loading = false;
          _error = '保存失败，请重试';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  onChanged: (value) {
                    if (value != null) setState(() => _protocol = value);
                  },
                ),
                _field(
                  'API 密钥',
                  _key,
                  obscure: true,
                  hint: widget.provider == null ? '粘贴密钥' : '留空以保留已保存密钥',
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading ? null : _fetch,
                  icon: const Icon(Icons.download),
                  label: Text(
                    _loading
                        ? '正在连接…'
                        : _models.isEmpty
                        ? '获取模型'
                        : '重新获取模型',
                  ),
                ),
                if (_models.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    '已获取模型 · 逐个测试后选择',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  for (final model in _models)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _selected.contains(model),
                      title: Text(model),
                      secondary: TextButton(
                        onPressed: _loading ? null : () => _test(model),
                        child: Text(_tested.contains(model) ? '已通过' : '测试连接'),
                      ),
                      onChanged: !_tested.contains(model)
                          ? null
                          : (selected) => setState(() {
                              if (selected == true)
                                _selected.add(model);
                              else
                                _selected.remove(model);
                            }),
                    ),
                ],
                const SizedBox(height: 8),
                ExpansionTile(
                  title: const Text('高级'),
                  initiallyExpanded: _advanced,
                  onExpansionChanged: (value) => _advanced = value,
                  children: [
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
      obscureText: obscure,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(labelText: label, hintText: hint),
    ),
  );
}
