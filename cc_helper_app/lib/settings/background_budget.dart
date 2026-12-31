import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/notes_egress.dart' show fnv1a64Hex;
import '../core_logic/memory/background_budget.dart';
import '../storage/background_budget_ledger.dart';
import '../storage/storage_session.dart';
import 'model_pool.dart';
import 'settings_store.dart';
import 'strict_ui_preferences.dart';

export '../core_logic/memory/background_budget.dart';

/// 同一模型名可能属于不同服务商。服务地址只参与本机比对，不写入预算或备份。
typedef BudgetModel = ({
  String assignment,
  String endpoint,
  String label,
  bool multiple,
  bool hasLocal,
  bool localOnly,
  bool canOpen,
});

/// 一次唤醒只走一个分支。预算绑定两项分配和确认时的版本，任何一项变更均需重新确认。
BudgetModel? budgetModel(ModelPoolConfig pool, {String? epoch}) {
  final targets = <List<String>>[];
  final labels = <String>[];
  final assignments = <String>{};
  final cloud = <String>{};
  for (final cap in [AiCapability.review, AiCapability.opener]) {
    if (pool.assignmentFor(cap) == null) continue;
    if (pool.localFor(cap) == 'vl') {
      targets.add([cap.name, 'local::vl']);
      labels.add('${cap.label} · 本机 Qwen3-VL-2B');
      assignments.add('local::vl');
      continue;
    }
    final provider = pool.providerFor(cap);
    final model = pool.modelFor(cap);
    if (provider == null || model == null || model.trim().isEmpty) return null;
    final uri = Uri.tryParse(provider.baseUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final assignment = '${provider.id}::$model';
    targets.add([
      cap.name,
      assignment,
      provider.protocol.name,
      provider.baseUrl,
    ]);
    labels.add('${cap.label} · $model · ${provider.name}（${uri.origin}）');
    assignments.add(assignment);
    cloud.add(assignment);
  }
  if (targets.isEmpty) return null;
  return (
    assignment: assignments.length == 1
        ? assignments.single
        : jsonEncode(assignments.toList()),
    endpoint: fnv1a64Hex(jsonEncode([epoch, targets])),
    label: labels.join('\n'),
    multiple: cloud.length > 1,
    hasLocal: assignments.contains('local::vl'),
    localOnly: cloud.isEmpty,
    canOpen: pool.assignmentFor(AiCapability.opener) != null,
  );
}

/// 预算编辑和设置摘要共用同一个后台模型快照。
final budgetModelProvider = Provider<BudgetModel?>(
  (ref) => budgetModel(
    ref.watch(modelPoolProvider),
    epoch: ref
        .watch(settingsPrefsProvider)
        .value
        ?.getString(kReviewDestinationEpoch),
  ),
);

/// 只读本机预算，不从个人记录或聊天推算用量。
BackgroundBudgetConfig readBackgroundBudget(SettingsPrefs? prefs) {
  try {
    final raw = prefs?.getString(SettingsPrefKeys.backgroundBudget);
    if (raw != null) return BackgroundBudgetConfig.fromJson(jsonDecode(raw));
  } on Object {
    return BackgroundBudgetConfig.defaults;
  }
  return BackgroundBudgetConfig.defaults;
}

/// 未确认或无效的配置不能写为已启用。
Future<bool> writeBackgroundBudget(
  SettingsPrefs prefs,
  BackgroundBudgetConfig config,
) async {
  if (config.enabled && (!config.valid || config.confirmedAt == null)) {
    return false;
  }
  try {
    return await prefs.trySetString(
      SettingsPrefKeys.backgroundBudget,
      jsonEncode(config.toJson()),
    );
  } on Object {
    return false;
  }
}

/// 在实际保存和预留时再次核对模型，防止表单提交或后台任务排队期间切换了供应商。
bool isCurrentBudgetModel(SettingsPrefs prefs, BackgroundBudgetConfig config) {
  final model = budgetModel(
    ModelPoolConfig.read(prefs),
    epoch: prefs.getString(kReviewDestinationEpoch),
  );
  if (model == null ||
      model.hasLocal && prefs.getBool('local_enabled_vl') == false ||
      !model.localOnly && config.unit == BackgroundBudgetUnit.calls ||
      model.multiple && config.unit != BackgroundBudgetUnit.tokens) {
    return false;
  }
  return config.matchesModel(model.assignment, model.endpoint);
}

/// Device-local authorization is tied to the exact confirmed model, protocol,
/// endpoint and budget revision. The model key and URL never enter the grant.
String? reviewRecipient(BackgroundBudgetConfig config) {
  final version = config.reviewVersion;
  if (version == null ||
      config.modelAssignment == null ||
      config.endpointId == null) {
    return null;
  }
  return fnv1a64Hex(
    jsonEncode([config.modelAssignment, config.endpointId, version]),
  );
}

/// Destination to show immediately before a user opts into an external review.
typedef ReviewDestination = ({String id, String label});

/// Uses the same persisted pool and budget as the headless review.
ReviewDestination? reviewDestination(SettingsPrefs prefs) {
  final budget = readBackgroundBudget(prefs);
  final id = reviewRecipient(budget);
  if (id == null || !isCurrentBudgetModel(prefs, budget)) return null;
  // 进展片段只可交给判断问候时机的后台思考模型。
  final pool = ModelPoolConfig.read(prefs);
  final provider = pool.providerFor(AiCapability.review);
  if (provider == null) return null;
  final origin = Uri.parse(provider.baseUrl).origin;
  return (
    id: id,
    label: '${pool.modelFor(AiCapability.review)} · ${provider.name}（$origin）',
  );
}

/// 设置入口和预算页共享同一份磁盘确认状态。
final backgroundBudgetProvider =
    AsyncNotifierProvider<BackgroundBudgetNotifier, BackgroundBudgetConfig>(
      BackgroundBudgetNotifier.new,
      retry: (_, _) => null,
    );

/// 与本机预算预留、备份恢复使用相同的事务锁。
class BackgroundBudgetNotifier extends AsyncNotifier<BackgroundBudgetConfig> {
  @override
  Future<BackgroundBudgetConfig> build() async =>
      readBackgroundBudget(await ref.watch(strictUiPreferencesProvider.future));

  /// 仅在持久化成功后刷新页面。
  Future<bool> save(BackgroundBudgetConfig config) async {
    try {
      final raw = ref.read(storageSessionProvider).service.rawStore;
      final prefs = await ref.read(strictUiPreferencesProvider.future);
      final ok = await raw.transaction(() async {
        if (prefs is SharedSettingsPrefs) await prefs.prefs.reload();
        if (config.enabled && !isCurrentBudgetModel(prefs, config)) {
          return false;
        }
        return writeBackgroundBudget(prefs, config);
      });
      if (ok && ref.mounted) state = AsyncData(config);
      return ok;
    } on Object {
      return false;
    }
  }
}

/// 在预留时从磁盘刷新轻偏好，跨引擎也能看到刚关闭或调低的上限。
final backgroundBudgetLedgerProvider = Provider<BackgroundBudgetLedger>((ref) {
  final store = ref.watch(storageSessionProvider).service.rawStore;
  return BackgroundBudgetLedger(store, () async {
    final prefs = await ref.read(strictUiPreferencesProvider.future);
    if (prefs is SharedSettingsPrefs) await prefs.prefs.reload();
    final config = readBackgroundBudget(prefs);
    return config.enabled && isCurrentBudgetModel(prefs, config)
        ? config
        : BackgroundBudgetConfig.defaults;
  });
});

/// 每次打开预算页或确认新预算时重读本月用量。
final FutureProvider<BackgroundUsage> backgroundUsageProvider =
    FutureProvider.autoDispose<BackgroundUsage>((ref) {
      ref.watch(backgroundBudgetProvider);
      return ref.watch(backgroundBudgetLedgerProvider).usage();
    });
