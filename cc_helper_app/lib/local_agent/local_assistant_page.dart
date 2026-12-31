import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/tool_registry.dart';
import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../chat/chat_controller.dart';
import '../chat/widgets/result_card.dart';
import '../memory/personal_memory.dart';
import '../memory/personal_memory_controller.dart';
import '../settings/model_calls.dart';
import '../settings/model_pool.dart';
import '../settings/settings_widgets.dart';
import '../storage/change_signal.dart';
import 'confirmed_action.dart';
import 'planner.dart';
import 'special_inference.dart';
import 'retrieval.dart';
import 'runtime.dart';
import 'routing.dart';
import '../settings/settings_store.dart';

/// 关键词检索和操作只在本机完成。分类遵循用户指定的模型和资料许可。
class LocalAssistantPage extends ConsumerStatefulWidget {
  /// 复用记忆页的来源编辑器。
  const LocalAssistantPage({
    super.key,
    required this.openSource,
    this.showModels = false,
  });

  /// 从设置进入时直接打开模型管理。
  final bool showModels;

  /// 打开原有条目，不保存新的副本。
  final Future<void> Function(PersonalMemory) openSource;

  @override
  ConsumerState<LocalAssistantPage> createState() => _LocalAssistantState();
}

enum _Mode { recall, tools, memory, models }

class _LocalAssistantState extends ConsumerState<LocalAssistantPage>
    with WidgetsBindingObserver {
  final _runtime = LocalRuntime();
  final _special = SpecialInference();
  final _vectors = MemoryVectors();
  Timer? _cacheExpiry;
  StorageChangeSignal? _signal;

  void _onStorageChange(StorageChangeScope scope) {
    if (scope == StorageChangeScope.all) _dropCache();
    if (_mode == _Mode.recall &&
        scope.involves(StorageChangeScope.personalMemory)) {
      setState(_clear);
    }
  }

  final _input = TextEditingController();
  late _Mode _mode;
  int _statusRequest = 0;
  bool _checking = true;
  String? _statusError;
  Map<String, bool> _models = {};
  int _epoch = 0;
  bool _busy = false;
  bool _confirming = false;
  String? _installing;
  double _progress = 0;
  String _phase = 'download';
  bool get _canPause => _phase == 'download' && _progress < 1;
  Map<String, int> _storage = {};
  String? _speed;
  final _downloadTime = Stopwatch();
  int? _startBytes;
  static String _size(num bytes) => bytes >= 1000000000
      ? '${(bytes / 1000000000).toStringAsFixed(2)} GB'
      : '${(bytes / 1000000).toStringAsFixed(1)} MB';
  bool _canTry(String key) =>
      _models[key] == true || _models['pending_$key'] == true;

  bool _enabled(String key) =>
      enabled(ref.read(settingsPrefsProvider).value, key);

  Future<bool> _unassign(String key, {bool deleting = false}) async {
    final ticket = _epoch;
    final pool = ref.read(modelPoolProvider);
    final remaining = {...pool.assignments}
      ..removeWhere((_, target) => target == 'local::$key');
    final affected = pool.assignments.keys
        .where((cap) => !remaining.containsKey(cap))
        .map((cap) => cap.label);
    if (affected.isEmpty && !deleting) return true;
    final action = deleting ? '删除' : '停用';
    _confirming = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$action${localModelLabels[key] ?? '旧版模型'}？'),
        content: SingleChildScrollView(
          child: Text(
            [
              if (affected.isNotEmpty)
                '将解除这些分配：${affected.join('、')}。恢复使用时需重新选择。',
              if (deleting) '删除设备上的模型文件，原始资料保留。',
            ].join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('确认$action'),
          ),
        ],
      ),
    );
    _confirming = false;
    if (!mounted || ticket != _epoch || ok != true) return false;
    if (!identical(pool, ref.read(modelPoolProvider))) {
      _message = '模型分配已变化，请重新确认。';
      return false;
    }
    if (affected.isEmpty) return true;
    final saved = await ref
        .read(modelPoolProvider.notifier)
        .save(pool.copyWith(assignments: remaining));
    if (!saved && mounted) _message = '无法解除模型分配，请重试。';
    return saved;
  }

  Future<void> _toggleModel(String key, bool value) => _run((active) async {
    if (!value && !await _unassign(key)) return;
    if (!active()) return;
    final prefs = await ref.read(settingsPrefsProvider.future);
    if (!active()) return;
    final saved = await prefs.trySetBool('local_enabled_$key', value);
    if (!active()) return;
    if (!saved) {
      _message = '开关未保存，请重试。';
      return;
    }
    ref.invalidate(activeModelsProvider);
    _dropCache();
  });

  AiCapability get _capability => switch (_mode) {
    _Mode.memory => AiCapability.memoryClassify,
    _Mode.tools => AiCapability.intent,
    _ => AiCapability.semantic,
  };

  bool _ready(ModelPoolConfig pool) {
    if (pool.hasCloudModel(_capability)) return pool.permits(_capability);
    final model = pool.localFor(_capability);
    return model != null && _canTry(model) && _enabled(model);
  }

  String? _message;
  List<MemoryHit> _hits = [];
  LocalAction? _proposal;
  List<LocalAction> _alternatives = const [];
  ToolResult? _result;
  Timer? _expiry;

  int _now() => DateTime.now().millisecondsSinceEpoch;
  @override
  void initState() {
    super.initState();
    _mode = widget.showModels ? _Mode.models : _Mode.recall;
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(storageSessionProvider, (previous, session) {
      _signal?.removeListener(_onStorageChange);
      _signal = session.service.changeSignal..addListener(_onStorageChange);
      if (previous != null) setState(_release);
    }, fireImmediately: true);
    _refresh();
  }

  Future<void> _refresh({bool force = false}) async {
    final request = ++_statusRequest;
    if (!_checking) setState(() => _checking = true);
    var models = <String, bool>{};
    String? error;
    var storage = <String, int>{};
    try {
      models = await _runtime.status();
      if (!mounted || request != _statusRequest) return;
      if (_mode == _Mode.models &&
          (force ||
              models.entries.any(
                (e) => e.key.startsWith('pending_') && e.value,
              ))) {
        setState(() => _models = models);
        models = await _runtime.verify(force: force);
        if (!mounted || request != _statusRequest) return;
        ref.invalidate(activeModelsProvider);
      }
      if (Platform.isAndroid) storage = await _runtime.storage();
    } catch (e) {
      error = localFailure(e);
    }
    if (!mounted || request != _statusRequest) return;
    setState(() {
      _checking = false;
      _models = models;
      _storage = storage;
      _statusError = error;
    });
  }

  void _clear() {
    _special.cancel();
    if (_busy) unawaited(_runtime.cancel());
    _downloadTime.stop();
    _installing = null;
    _epoch++;
    _busy = false;
    _message = null;
    _proposal = null;
    _alternatives = const [];
    _hits = [];
    _result = null;
    _expiry?.cancel();
  }

  void _dropCache() {
    _cacheExpiry?.cancel();
    _vectors.clear();
  }

  void _release() {
    _clear();
    _dropCache();
    unawaited(_runtime.release());
  }

  @override
  void didHaveMemoryPressure() {
    setState(_release);
  }

  @override
  void dispose() {
    _signal?.removeListener(_onStorageChange);
    WidgetsBinding.instance.removeObserver(this);
    _release();
    _input.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      setState(_release);
    }
  }

  Future<void> _run(Future<void> Function(bool Function()) task) async {
    if (_busy) return;
    setState(() {
      _clear();
      _busy = true;
    });
    final ticket = _epoch;
    bool active() => mounted && ticket == _epoch;
    try {
      await task(active);
    } catch (e) {
      if (active()) _message = localFailure(e);
    } finally {
      if (active()) setState(() => _busy = false);
    }
  }

  Future<void> _search(bool Function() active) async {
    final term = _input.text.trim();
    if (term.isEmpty) return;
    final store = ref.read(personalMemoryControllerProvider).store;
    final snapshot = await store.loadState();
    if (!active()) return;
    if (!snapshot.readable) {
      _dropCache();
      _message = '暂时无法读取记忆，请稍后再试。';
      return;
    }
    Future<List<MemoryHit>> search(Embed? embed) => findMemories(
      term,
      snapshot.items,
      active: active,
      now: _now,
      embed: embed,
      cache: _vectors,
    );
    _cacheExpiry?.cancel();
    final ends =
        snapshot.items
            .where((m) => searchable(m, _now()))
            .map((m) => m.expiresAt)
            .whereType<int>()
            .toList()
          ..sort();
    if (ends.isNotEmpty) {
      _cacheExpiry = Timer(
        Duration(milliseconds: ends.first - _now()),
        _dropCache,
      );
    }
    List<MemoryHit> hits;
    final pool = ref.read(modelPoolProvider);
    const cap = AiCapability.semantic;
    var fallback = pool.localFor(cap) != null && !_ready(pool);
    var used = false;
    Embed? encoder;
    try {
      hits = await search(
        _ready(pool)
            ? (term) async {
                if (!active()) throw StateError('检索已取消');
                encoder ??= await _runtime.encoder();
                if (!active() || !_ready(ref.read(modelPoolProvider))) {
                  throw StateError('语义检索已关闭');
                }
                used = true;
                return encoder!(term);
              }
            : null,
      );
      if (!active()) return;
      modelCalls.record(
        pool,
        cap,
        used
            ? ModelCallStatus.success
            : fallback
            ? ModelCallStatus.unavailable
            : ModelCallStatus.rules,
      );
    } catch (_) {
      if (!active()) return;
      modelCalls.record(pool, cap, ModelCallStatus.failed);
      hits = await search(null);
      fallback = true;
    }
    if (!active()) return;
    final current = await store.loadState();
    if (!active()) return;
    if (!current.readable || current.updatedAt != snapshot.updatedAt) {
      _dropCache();
      _message = '记忆已变化，请重新查找。';
      return;
    }
    _hits = hits;
    final shown = resolveHits(hits, current.items, _now());
    final deadlines = shown.map((m) => m.expiresAt).whereType<int>().toList()
      ..sort();
    if (deadlines.isNotEmpty) {
      _expiry = Timer(Duration(milliseconds: deadlines.first - _now()), () {
        if (active()) setState(_clear);
      });
    }
    _message =
        (fallback ? '语义检索暂不可用，已按关键词查找。' : '') +
        (shown.isEmpty ? '没有找到足够的依据。可以换个关键词再查。' : '以下仅为相关原文，请核对是否包含答案。');
  }

  List<LocalAction> get _available => LocalAction.values
      .where((a) => a.allowed(ref.read(toolRegistryProvider)))
      .toList();

  Future<void> _identify(bool Function() active) async {
    final text = _input.text.trim();
    final pool = ref.read(modelPoolProvider);
    final cap = _capability;
    if (!_ready(pool)) {
      _message = '请先在「AI 能力」中选择可用的${cap.label}模型。';
      modelCalls.record(pool, cap, ModelCallStatus.unavailable);
      return;
    }
    final cloud = pool.hasCloudModel(cap);
    final id = 'assistant-${DateTime.now().microsecondsSinceEpoch}';
    if (cloud && (ref.read(privateModeProvider) || refusesCloud(text))) {
      _message = '你要求仅在本机处理，本次没有发送。请先为${cap.label}选择本机模型。';
      modelCalls.record(pool, cap, ModelCallStatus.blocked, operationId: id);
      return;
    }
    var inferred = false;
    final clock = Stopwatch()..start();
    final planner = cloud
        ? _special.planner(
            client: ref.read(llmClientProvider),
            pool: pool,
            capability: cap,
            operationId: id,
            active: () =>
                active() &&
                !ref.read(privateModeProvider) &&
                pool.sameTargets(ref.read(modelPoolProvider), [cap]),
            onInference: () => inferred = true,
          )
        : LocalPlanner((prompt, grammar) async {
            inferred = true;
            var status = ModelCallStatus.failed;
            try {
              final result = await _runtime.classify(prompt, grammar);
              status = ModelCallStatus.success;
              return result;
            } finally {
              modelCalls.record(
                pool,
                cap,
                active() ? status : ModelCallStatus.cancelled,
                operationId: id,
                elapsed: clock.elapsed,
              );
            }
          });
    try {
      if (_mode == _Mode.memory) {
        final kind = await planner.memory(text);
        if (!active()) return;
        _message = '${kind.label}。仅显示本次判断，没有保存或修改记忆，也不会开启主动提醒。';
      } else {
        final choices = _available;
        final advice = await planner.advise(text, choices);
        final code = advice.code;
        if (!active()) return;
        _alternatives = advice.choices;
        _proposal = choices.where((a) => a.code == code).firstOrNull;
        _message = switch (code) {
          'none' => '没有识别出明确操作。',
          'unsupported' => '一次只支持一个操作，请手动选择。',
          'clarify' => advice.question ?? '请补充或手动选择。',
          _ => '建议操作，请先核对范围和内容。',
        };
      }
      if (!inferred) {
        modelCalls.record(pool, cap, ModelCallStatus.rules, operationId: id);
      }
    } on Object {
      if (!cloud) rethrow;
      modelCalls.rejectResult(cap, id);
      if (active()) _message = '未能完成云端识别，请核对模型、授权和连接。';
    }
  }

  Future<void> _open(LocalAction action) async {
    final text = _input.text.trim();
    setState(_clear);
    final ticket = _epoch;
    final result = await Navigator.of(context).push<ToolResult>(
      MaterialPageRoute(
        builder: (_) => LocalActionEditor(action: action, source: text),
      ),
    );
    if (mounted && ticket == _epoch && result != null) {
      setState(() {
        _result = result;
        _input.clear();
      });
    }
  }

  Future<void> _install(List<String> keys) => _run((active) async {
    _dropCache();
    try {
      for (final key in keys) {
        if (!active()) return;
        setState(() {
          _installing = key;
          _phase = 'download';
          _progress = 0;
          _speed = null;
          _startBytes = null;
          _downloadTime
            ..reset()
            ..start();
        });
        await _runtime.install(
          key,
          onPhase: (phase, percent) {
            if (!active()) return;
            if (phase != 'download' || percent >= 100) {
              setState(() => _phase = phase == 'download' ? 'digest' : phase);
              return;
            }
            final value = percent / 100;
            final bytes = ((_storage[key] ?? 0) * value).round();
            _startBytes ??= bytes;
            final ms = _downloadTime.elapsedMilliseconds;
            setState(() {
              _phase = phase;
              _progress = value.clamp(0, 1);
              if (ms > 500 && bytes > _startBytes!) {
                _speed = '${_size((bytes - _startBytes!) * 1000 / ms)}/秒';
              }
            });
          },
        );
        if (active()) {
          ref.invalidate(activeModelsProvider);
          await _refresh();
          if (active() && _models[key] != true) {
            _message = '未能确认安装状态，请重新检查。';
            return;
          }
        }
      }
      if (active()) _message = '模型文件校验通过。';
    } finally {
      if (active()) {
        _downloadTime.stop();
        _installing = null;
        if (keys.any((k) => _models[k] != true)) await _refresh();
      }
    }
  });

  Future<void> _stop() async {
    final key = _installing;
    // 先让旧安装回调失效，再读取原生端保留的断点，避免取消错误覆盖暂停提示。
    setState(_clear);
    if (key == null) return;
    final ticket = _epoch;
    await _refresh();
    if (!mounted || ticket != _epoch || _statusError != null) return;
    ref.invalidate(activeModelsProvider);
    setState(() {
      _message = _models[key] == true ? '模型文件校验通过。' : '下载已暂停，重新安装时可续传。';
    });
  }

  Future<void> _deleteModel(String key) => _run((active) async {
    _dropCache();
    if (!await _unassign(key, deleting: true) || !active()) return;
    await _runtime.delete(key);
    if (!active()) return;
    ref.invalidate(activeModelsProvider);
    await _refresh();
    if (active() && _models[key] == false) {
      _message = '已删除模型，原始资料保留。';
    }
  });

  Widget _model(String key, String label, String detail) {
    final installed = _models[key] == true;
    final pending = _models['pending_$key'] == true;
    final damaged = _models['invalid_$key'] == true;
    final available = !_checking && !pending && _models.containsKey(key);
    final status = damaged
        ? '文件损坏，待修复'
        : installed
        ? '已安装'
        : '未安装';
    final partial = _storage['partial_$key'] ?? 0;
    if (_installing == key) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinearProgressIndicator(value: _canPause ? _progress : null),
            if (!_canPause)
              Text(switch (_phase) {
                'load' => '正在加载模型并自检…',
                'finish' => '正在完成安装…',
                _ => '正在校验文件摘要…',
              })
            else if (_storage[key] != null)
              Text(
                '剩余 ${_size(_storage[key]! * (1 - _progress))}  ${_speed ?? ""}',
              ),
          ],
        ),
        trailing: !_canPause
            ? null
            : TextButton(
                onPressed: _stop,
                child: Text('暂停 ${(_progress * 100).floor()}%'),
              ),
      );
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: installed && key != 'legacy'
          ? Switch(
              value: _enabled(key),
              onChanged: _busy ? null : (v) => _toggleModel(key, v),
            )
          : null,
      title: Text(label),
      subtitle: pending
          ? Text('待校验 · $detail')
          : damaged || (partial > 0 && !installed)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (damaged) ...[
                  Text('$status · $detail'),
                  TextButton(
                    onPressed: _busy || !available
                        ? null
                        : () => _deleteModel(key),
                    child: const Text('删除损坏的模型'),
                  ),
                ],
                if (partial > 0) ...[
                  Text('已下载 ${_size(partial)} · $detail'),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run((active) async {
                            await _runtime.discard(key);
                            if (active()) await _refresh();
                          }),
                    child: const Text('取消并清理下载'),
                  ),
                ],
              ],
            )
          : Text(available ? '$status · $detail' : detail),
      trailing: TextButton(
        onPressed: _busy || !available
            ? null
            : !installed
            ? () => _install([key])
            : () => _deleteModel(key),
        child: Text(
          pending
              ? '待校验'
              : installed
              ? '删除'
              : damaged
              ? '修复'
              : partial > 0
              ? '继续'
              : '安装',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final memories = ref.watch(personalMemoriesProvider);
    ref.listen(personalMemoriesProvider, (_, next) {
      if (next.isLoading || next.asData?.value.readable != true) {
        if (!next.isLoading) _dropCache();
        if (_mode == _Mode.recall && (_hits.isNotEmpty || _busy)) {
          setState(_clear);
        }
      } else {
        _vectors.retain(next.requireValue.items, _now());
      }
    });
    final data = memories.asData?.value;
    final shown = data != null && data.readable
        ? resolveHits(_hits, data.items, _now())
        : <PersonalMemory>[];
    final search = _mode == _Mode.recall;
    final models = _mode == _Mode.models;
    final colors = Theme.of(context).colorScheme;
    final actionStyle = TextStyle(
      color: _busy ? colors.onSurfaceVariant : colors.onSurface,
    );
    final pool = ref.watch(modelPoolProvider);
    ref.listen(modelPoolProvider, (before, after) {
      if (!models &&
          before != null &&
          !before.sameTargets(after, [_capability])) {
        setState(_release);
      }
    });
    final ready = _ready(pool);
    final enabled = search || ready;
    return Scaffold(
      appBar: SettingsTopBar(title: widget.showModels ? '本地模型' : '本机助手'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!widget.showModels)
              Wrap(
                spacing: 8,
                children: [
                  for (final mode in _Mode.values)
                    ChoiceChip(
                      label: Text(
                        ['找记忆', '办事情', '识别体验', '模型'][mode.index],
                        style: TextStyle(
                          color: mode == _mode
                              ? colors.onPrimary
                              : colors.onSurface,
                        ),
                      ),
                      selected: mode == _mode,
                      onSelected: (selected) {
                        if (!selected) return;
                        setState(() {
                          _clear();
                          _input.clear();
                          _mode = mode;
                        });
                        if (mode == _Mode.models) unawaited(_refresh());
                      },
                    ),
                ],
              ),
            const SizedBox(height: 16),
            if (search && pool.localFor(_capability) != null)
              Text(
                ready
                    ? 'BGE-small-zh 仅在关键词结果不足时补充查找。'
                    : '已选的 BGE-small-zh 不可用，当前只按关键词查找。',
              ),
            if (models) ...[
              const Text(
                'TinyASR 从 GitHub 下载，Zipformer 来自 HF Mirror，其他模型来自 ModelScope。仅限 Wi-Fi，离开页面会暂停下载。安装后请在 AI 能力中选择模型。停用或删除会解除对应分配。',
              ),
              if (_storage.containsKey('free'))
                Text(
                  '模型占用 ${_size(_storage["used"] ?? 0)} · 可用 ${_size(_storage["free"]!)}',
                ),
              if (_checking)
                ValueListenableBuilder<int?>(
                  valueListenable: LocalRuntime.verification,
                  builder: (_, percent, _) => Text(
                    percent == null ? '正在检查模型状态…' : '正在校验模型文件 $percent%',
                  ),
                )
              else if (_statusError != null) ...[
                Text(_statusError!),
                TextButton(onPressed: _refresh, child: const Text('重新检查')),
              ] else if (_models.isEmpty)
                const Text('当前设备未提供本机推理，仍可使用关键词和手动选择。'),
              if (_models['speechOnly'] == true)
                const Text('当前设备仅支持轻量语音模型。')
              else ...[
                _model(
                  'bge',
                  '语义查找 · BGE-small-zh-v1.5',
                  '约 95 MB · 中文记忆检索 · MIT',
                ),
                _model('vl', '对话和看图 · Qwen3-VL-2B', '约 1.55 GB · Q4_K_M + Q8'),
                _model('asr', '语音转文字 · Qwen3-ASR-0.6B', '约 987 MB · INT8'),
              ],
              _model(
                'tinyasr',
                'Telegram TinyASR · 中文听写',
                '约 39.19 MB · 实时字幕，松手后整段复核，内置记账、提醒等关键词',
              ),
              _model('zipformer', '中文听写 · Zipformer', '约 26 MB · 实时字幕与语音识别'),
              if (!_checking &&
                  _statusError == null &&
                  _models['asr'] != null &&
                  _models['vl'] != null &&
                  _models['bge'] != null &&
                  ['vl', 'asr', 'bge'].any(
                    (k) => _models[k] == false && _models['invalid_$k'] != true,
                  ))
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _install([
                          for (final key in ['vl', 'asr', 'bge'])
                            if (_models[key] == false &&
                                _models['invalid_$key'] != true)
                              key,
                        ]),
                  child: const Text('安装推荐组合（仅下载缺少的模型）'),
                ),
              if (!_checking &&
                  localModelLabels.keys.any(
                    (k) => _models[k] == true || _models['invalid_$k'] == true,
                  ))
                TextButton(
                  onPressed: _busy ? null : () => _refresh(force: true),
                  child: const Text('重新校验模型文件'),
                ),
              if (_models['legacy'] == true)
                _model('legacy', '清理旧版文字模型', '仅删除旧权重，不影响记忆'),
            ] else ...[
              Text(
                search
                    ? '只查允许普通对话使用、仍在有效期内的普通记忆。'
                    : _mode == _Mode.memory
                    ? '试辨认偏好、经历、心愿和进展。不会保存或主动联系你。'
                    : '选择要办的事，也可以先让所选模型试着识别。不会自动执行。',
              ),
              if (pool.hasCloudModel(_capability))
                Text(
                  ready
                      ? '本次输入将发送给云端模型 ${pool.modelFor(_capability)}，不附带历史或记忆。'
                      : '请在「AI 能力」中确认${_capability.label}的云端资料授权。',
                )
              else if (!enabled)
                Text(
                  pool.localFor(_capability) == null
                      ? '在「AI 能力」中为${_capability.label}选择模型后即可试用。'
                      : '已选模型不可用，请先到「模型管理」安装或启用。',
                ),
              if (enabled) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _input,
                  enabled: !_busy,
                  maxLength: 240,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: search ? '查找记忆' : '输入一句话',
                    hintText: search ? '例如 露营' : '只输入本次内容',
                  ),
                  onChanged: (_) => setState(_clear),
                  onSubmitted: (_) {
                    if (_input.text.trim().isNotEmpty) {
                      _run(search ? _search : _identify);
                    }
                  },
                ),
                FilledButton(
                  onPressed: _busy || _input.text.trim().isEmpty
                      ? null
                      : () => _run(search ? _search : _identify),
                  child: Text(
                    search ? (ready ? '关键词和语义查找' : '按关键词查找') : '试着识别',
                  ),
                ),
              ],
            ],
            if (_busy &&
                !_confirming &&
                (_installing == null || _canPause)) ...[
              const LinearProgressIndicator(),
              TextButton(onPressed: _stop, child: const Text('停止')),
            ],
            if (_message != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_message!),
              ),
            for (final m in shown)
              Card(
                child: ListTile(
                  title: Text(m.title),
                  subtitle: Text(
                    '${m.content}\n${_hits.any((h) => h.id == m.id && h.exact) ? '关键词匹配' : '语义相关'} · ${switch (m.source) {
                      "conversation" => "对话经历",
                      "review" => "本机回顾",
                      "correction" => "手动纠正",
                      "import" => "导入",
                      _ => "手动保存",
                    }} · ${DateTime.fromMillisecondsSinceEpoch(m.updatedAt).toString().substring(0, 10)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final ticket = _epoch;
                    final live = await ref
                        .read(personalMemoryControllerProvider)
                        .store
                        .loadState();
                    if (!mounted || ticket != _epoch) return;
                    final item = resolveHits(
                      _hits,
                      live.items,
                      _now(),
                    ).where((r) => r.id == m.id).firstOrNull;
                    setState(_clear);
                    if (live.readable && item != null) {
                      await widget.openSource(item);
                    }
                  },
                ),
              ),
            if (_mode == _Mode.tools) ...[
              if (_alternatives.isNotEmpty)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final a in _alternatives)
                      ActionChip(
                        label: Text(a.label, style: actionStyle),
                        onPressed: () => _open(a),
                      ),
                  ],
                ),
              if (_proposal case final a?)
                FilledButton(
                  onPressed: () => _open(a),
                  child: Text('核对 · ${a.label}'),
                ),
              if (_result case final r?)
                ResultCard(card: r.card.copyWith(actions: const [])),
              for (final write in [false, true]) ...[
                const SizedBox(height: 16),
                Text(
                  write ? '新建和打卡' : '查询',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final a in _available.where(
                      (a) => a.write == write && !_alternatives.contains(a),
                    ))
                      ActionChip(
                        label: Text(a.label, style: actionStyle),
                        onPressed: _busy ? null : () => _open(a),
                      ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// 在本机核对操作内容，用户确认后才执行。
class LocalActionEditor extends ConsumerStatefulWidget {
  /// 接收用户选择的操作和原始输入。
  const LocalActionEditor({
    super.key,
    required this.action,
    required this.source,
  });

  /// 已选择的操作。
  final LocalAction action;

  /// 原始输入。
  final String source;
  @override
  ConsumerState<LocalActionEditor> createState() => _LocalActionEditorState();
}

class _LocalActionEditorState extends ConsumerState<LocalActionEditor>
    with WidgetsBindingObserver {
  LocalAction get action => widget.action;
  late final _content = TextEditingController(
    text:
        [LocalAction.note, LocalAction.todo, LocalAction.event].contains(action)
        ? widget.source
        : '',
  );
  final _date = TextEditingController();
  final _time = TextEditingController();
  final _amount = TextEditingController();
  bool _income = false, _busy = false;
  String? _error;
  ConfirmedAction? _review;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (action.tool == 'ledger.add') {
      final draft = LocalForm.ledgerDraft(
        action,
        widget.source,
        const ToolContext().todayIso(),
      );
      _date.text = draft.date;
      _amount.text = draft.amount;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _version++;
      if (!_busy) setState(() => _review = null);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final field in [_content, _date, _time, _amount]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final version = _version;
    final review = _review;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final services = ref.read(toolServicesProvider);
      if (review != null) {
        final result = await review.confirm(
          ref.read(toolExecutorProvider),
          services,
          DateTime.now(),
          active: () => mounted && version == _version,
        );
        if (mounted) Navigator.pop(context, result);
        return;
      }
      final draft = await ConfirmedAction.preview(
        LocalForm(
          action,
          text: _content.text,
          date: _date.text.trim(),
          time: _time.text.trim(),
          amount: _amount.text.trim(),
          incomeBreakdown: _income,
        ),
        services,
        const ToolContext().todayIso(),
      );
      if (mounted && version == _version) _review = draft;
    } on FormatException catch (e) {
      _error = e.message;
      _review = null;
    } catch (_) {
      _error = review != null && action.write
          ? '结果未知，请到原列表核对。不会自动重试。'
          : '无法读取，请稍后再试。';
      _review = null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, {int lines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextField(
          controller: c,
          enabled: !_busy && _review == null,
          maxLines: lines,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final readOnly = _review != null;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: SettingsTopBar(title: action.label),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.source.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text('原话　${widget.source}'),
                ),
              if (action.tool == 'ledger.stats')
                SwitchListTile(
                  title: const Text('按收入分类'),
                  subtitle: const Text('关闭时按支出分类，均显示当月收支汇总。'),
                  value: _income,
                  onChanged: readOnly || _busy
                      ? null
                      : (v) => setState(() => _income = v),
                )
              else if (action.tool == 'ledger.add') ...[
                _field(_amount, '金额（元）'),
                DropdownButtonFormField<String>(
                  initialValue: _content.text.isEmpty ? null : _content.text,
                  decoration: const InputDecoration(
                    labelText: '分类',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final c in kLedgerCategories)
                      if (c.direction ==
                          (action == LocalAction.income
                              ? LedgerDirection.income
                              : LedgerDirection.out))
                        DropdownMenuItem(value: c.name, child: Text(c.name)),
                  ],
                  onChanged: readOnly || _busy
                      ? null
                      : (v) => _content.text = v ?? '',
                ),
                const SizedBox(height: 16),
                _field(_date, '记账日期 YYYY-MM-DD'),
                if (!readOnly && !_busy)
                  TextButton(
                    onPressed: () =>
                        _date.text = const ToolContext().todayIso(),
                    child: const Text('填入今天'),
                  ),
              ] else if (action == LocalAction.note)
                _field(_content, '笔记正文', lines: 5)
              else if (action == LocalAction.checkIn)
                _field(_content, '完整习惯名')
              else if (action.write) ...[
                _field(_content, '标题'),
                _field(
                  _date,
                  action == LocalAction.todo ? '到期日期（选填）' : '开始日期 YYYY-MM-DD',
                ),
                _field(_time, '时刻 HH:mm（选填）'),
                Text(
                  action == LocalAction.todo
                      ? '不重复，不设置提醒。'
                      : '不重复，不设置提醒。时刻留空将作为全天日程。',
                ),
              ] else
                _field(
                  _content,
                  action == LocalAction.search ? '笔记关键词（必填）' : '关键词（留空查询范围内全部）',
                ),
              if (_error != null) Text(_error!),
              if (readOnly) Text('请核对以上内容。确认后将${action.label}。'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(
                  !readOnly
                      ? '预览'
                      : action.write
                      ? '确认提交'
                      : '确认查询',
                ),
              ),
              if (readOnly)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() => _review = null),
                  child: const Text('返回修改'),
                ),
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('取消'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
