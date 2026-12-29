import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../tokens/app_tokens.dart';
import 'model_pool.dart';
import '../local_agent/routing.dart';
import 'model_pool_service.dart';
import '../chat/chat_controller.dart' show connectivityProvider;
import 'settings_controller.dart' show settingsProvider;
import 'secure_secret_store.dart';

class ModelPoolPage extends ConsumerWidget {
  const ModelPoolPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pool = ref.watch(modelPoolProvider);
    final legacyConfigured =
        ref.watch(settingsProvider).value?.keyConfigured ?? false;
    final visiblePool = pool.providers.isEmpty && legacyConfigured
        ? const ModelPoolConfig(
            providers: [
              PoolProvider(
                id: 'legacy',
                name: 'MiniMax',
                baseUrl: 'https://api.minimaxi.com/v1',
                protocol: AiProtocol.chatCompletions,
                models: [PoolModel(id: 'MiniMax-M2.7')],
              ),
            ],
            assignments: {
              AiCapability.text: 'MiniMax-M2.7',
              AiCapability.polish: 'MiniMax-M2.7',
            },
          )
        : pool;
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: AppBar(title: const Text('智能助手')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '已接入的供应商',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _showCatalog(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('添加供应商'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (visiblePool.providers.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('还没有供应商，请添加一个。'),
            )
          else
            for (final provider in visiblePool.providers)
              _providerRow(context, ref, provider),
          const SizedBox(height: 20),
          const Text(
            '功能分配',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          for (final capability in AiCapability.values)
            _assignment(context, ref, visiblePool, capability),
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
          if (value == 'edit')
            await _showProviderForm(context, ref, provider: provider);
          if (value == 'delete') await _deleteProvider(context, ref, provider);
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('编辑')),
          PopupMenuItem(value: 'delete', child: Text('删除')),
        ],
      ),
    );
  }

  Widget _assignment(
    BuildContext context,
    WidgetRef ref,
    ModelPoolConfig pool,
    AiCapability capability,
  ) {
    final options = [
      for (final provider in pool.providers)
        for (final model in provider.models)
          if (model.enabled)
            (
              id: '${provider.id}::${model.id}',
              model: model.id,
              provider: provider.name,
            ),
    ];
    final current = pool.assignmentFor(capability);
    final value = options
        .where(
          (option) => option.id == current || option.id.endsWith('::$current'),
        )
        .firstOrNull
        ?.id;
    final labels = {
      for (final option in options)
        option.id: '${option.model} · ${option.provider}',
    };
    final (title, subtitle) = switch (capability) {
      AiCapability.text => ('文字对话', '消息理解、工具调用与回复'),
      AiCapability.asr => ('语音识别', '将录音转写成文字'),
      AiCapability.vision => ('图片理解', '识别图片内容并参与对话'),
      AiCapability.polish => ('语音润色', '修正识别结果中的口语与语病'),
    };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: SizedBox(
        width: 190,
        child: DropdownButton<String?>(
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyMedium,
          value: value,
          hint: Text(capability == AiCapability.asr ? '本机识别' : '未配置'),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(capability == AiCapability.asr ? '本机识别' : '未配置'),
            ),
            ...options.map(
              (option) => DropdownMenuItem<String?>(
                value: option.id,
                child: Text(
                  labels[option.id]!,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
          onChanged: (selected) {
            final assignments = Map<AiCapability, String>.of(pool.assignments);
            if (selected == null) {
              assignments.remove(capability);
            } else {
              assignments[capability] = selected;
            }
            ref
                .read(modelPoolProvider.notifier)
                .save(
                  ModelPoolConfig(
                    providers: pool.providers,
                    assignments: assignments,
                  ),
                );
          },
        ),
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
    if (ok != true) return;
    final pool = ref.read(modelPoolProvider);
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
          ModelPoolConfig(
            providers: pool.providers
                .where((item) => item.id != provider.id)
                .toList(),
            assignments: assignments,
          ),
        );
    if (saved) {
      try {
        await ref
            .read(secureSecretStoreProvider)
            .delete(
              provider.id == 'legacy'
                  ? kSecureApiKey
                  : '$kModelPoolSecretPrefix${provider.id}',
            );
      } on Object {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('供应商已删除，密钥未能清除')));
        }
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
      final pool = ref.read(modelPoolProvider);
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
          .save(
            ModelPoolConfig(
              providers: providers,
              assignments: pool.assignments,
            ),
          );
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
                  value: _protocol,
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
