import 'package:cc_helper_app/notify/review_runtime.dart';
import 'package:cc_helper_app/core_logic/scheduled_task/scheduled_task.dart';
import 'package:cc_helper_app/notify/outreach_runtime.dart';
import 'package:cc_helper_app/notify/background_scan.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/storage/outreach_state.dart';
import 'package:cc_helper_app/storage/scheduled_task_store.dart';
import 'package:cc_helper_app/settings/background_budget.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../support/review_models.dart';

class _Scheduler extends WorkmanagerPlatform {
  final registered = <String>[];
  final cancelled = <String>[];
  Map<String, dynamic>? data;
  NetworkType? network;
  Duration? interval;
  ExistingPeriodicWorkPolicy? policy;

  @override
  Future<void> registerPeriodicTask(
    String uniqueName,
    String taskName, {
    Duration? frequency,
    Duration? flexInterval,
    Map<String, dynamic>? inputData,
    Duration? initialDelay,
    Constraints? constraints,
    ExistingPeriodicWorkPolicy? existingWorkPolicy,
    BackoffPolicy? backoffPolicy,
    Duration? backoffPolicyDelay,
    String? tag,
    ForegroundServiceConfig? foregroundServiceConfig,
  }) async {
    registered.add('$uniqueName/$taskName');
    data = inputData;
    network = constraints?.networkType;
    interval = frequency;
    policy = existingWorkPolicy;
  }

  @override
  Future<void> cancelByUniqueName(String uniqueName) async {
    cancelled.add(uniqueName);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('关闭建议仅取消建议检查，预约仍独立唤醒，最后一条撤销后停止', () async {
    Workmanager();
    final previous = WorkmanagerPlatform.instance;
    final scheduler = _Scheduler();
    WorkmanagerPlatform.instance = scheduler;
    addTearDown(() => WorkmanagerPlatform.instance = previous);
    final raw = MemoryRawStore();
    final tasks = ScheduledTaskStore(rawStore: raw);
    await tasks.mutate(
      (_) => [
        const ScheduledTaskRecord(
          id: 'follow-1234567890abcdef',
          title: '跟进',
          trigger: ScheduledTaskTrigger(
            repeat: scheduledTaskRepeatDaily,
            time: '09:00',
          ),
          actionKind: scheduledTaskActionRemind,
          action: {'title': '跟进'},
          status: scheduledTaskStatusActive,
          createdAt: 1,
          updatedAt: 1,
          consumedThrough: 1,
        ),
      ],
    );
    await registerLocalOutreach(raw);
    expect(scheduler.registered, [
      '$localOutreachTaskName/$localOutreachTaskName',
      '$followTaskName/$followTaskName',
    ]);
    scheduler.registered.clear();
    await OutreachState(raw).edit((box) => box['enabled'] = false);
    await registerLocalOutreach(raw);
    expect(scheduler.cancelled, [localOutreachTaskName]);
    expect(scheduler.registered, ['$followTaskName/$followTaskName']);
    final calls = <String>[];
    await dispatchBackgroundTask(
      followTaskName,
      null,
      outreach: () async => calls.add('suggestion'),
      follow: () async => calls.add('follow'),
    );
    expect(calls, ['follow']);
    await tasks.mutate((_) => []);
    await registerLocalOutreach(raw);
    expect(scheduler.cancelled.last, followTaskName);
  });
  test('后台启停实际调用独立 WorkManager 接口，只在授权版本仍有效时注册联网任务', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = SharedSettingsPrefs(await SharedPreferences.getInstance());
    Workmanager();
    final previous = WorkmanagerPlatform.instance;
    final scheduler = _Scheduler();
    WorkmanagerPlatform.instance = scheduler;
    addTearDown(() => WorkmanagerPlatform.instance = previous);
    await syncReviewWork();
    expect(scheduler.registered, isEmpty);
    expect(scheduler.cancelled, [reviewTaskName]);
    final model = await selectReviewModels(prefs);
    final config = BackgroundBudgetConfig(
      modelAssignment: model.assignment,
      endpointId: model.endpoint,
      enabled: true,
      monthlyTokenLimit: 2000,
      confirmedAt: DateTime.utc(2027, 1, 9),
      reviewMode: ReviewMode.inApp,
    );
    await writeBackgroundBudget(prefs, config);
    await syncReviewWork();
    expect(scheduler.registered, ['$reviewTaskName/$reviewTaskName']);
    expect(scheduler.network, NetworkType.connected);
    expect(scheduler.policy, ExistingPeriodicWorkPolicy.update);
    expect(scheduler.interval, const Duration(hours: 3));
    expect(scheduler.data, {'version': config.reviewVersion.toString()});
    await prefs.setString(
      kModelPoolPref,
      '{"providers":[],"assignments":{"text":"other"}}',
    );
    await syncReviewWork();
    await writeBackgroundBudget(prefs, config.disabled());
    await syncReviewWork();
    expect(scheduler.cancelled, [
      reviewTaskName,
      reviewTaskName,
      reviewTaskName,
    ]);
    expect(scheduler.registered, hasLength(1));
  });

  test('本机后台可离线唤醒，停用本机模型即撤销排程，不向 WorkManager 传递资料', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = SharedSettingsPrefs(await SharedPreferences.getInstance());
    Workmanager();
    final previous = WorkmanagerPlatform.instance;
    final scheduler = _Scheduler();
    WorkmanagerPlatform.instance = scheduler;
    addTearDown(() => WorkmanagerPlatform.instance = previous);
    const pool = ModelPoolConfig(
      assignments: {AiCapability.opener: 'local::vl'},
    );
    await prefs.setString(kModelPoolPref, pool.encode());
    final model = budgetModel(pool)!;
    final config = BackgroundBudgetConfig(
      modelAssignment: model.assignment,
      endpointId: model.endpoint,
      enabled: true,
      unit: BackgroundBudgetUnit.calls,
      confirmedAt: DateTime.utc(2027, 1, 9),
      reviewMode: ReviewMode.inApp,
    );
    expect(await writeBackgroundBudget(prefs, config), isTrue);
    await syncReviewWork();
    expect(scheduler.network, NetworkType.notRequired);
    expect(scheduler.data, {'version': config.reviewVersion.toString()});
    expect(scheduler.interval, const Duration(hours: 3));
    await prefs.trySetBool('local_enabled_vl', false);
    await syncReviewWork();
    expect(scheduler.cancelled, [reviewTaskName]);
    expect(scheduler.registered, hasLength(1));
  });

  test('前台标记幂等，应用离开前台后解除', () {
    addTearDown(() => ReviewForeground.mark(false));
    ReviewForeground.mark(true);
    ReviewForeground.mark(true);
    expect(ReviewForeground.active, isTrue);
    ReviewForeground.mark(false);
    expect(ReviewForeground.active, isFalse);
  });
}
