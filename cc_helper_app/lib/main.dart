// ============================================================================
// main.dart —— 入口：偏好加载 → **存储装载** → runApp
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1（main.dart 入口职责）
//       + §2.4（RawStore / 信封装载）+ §3 C-1
//
// 【入口职责】
//   1. 加载轻偏好（**主题档** / 语言 / 简报频控日；**密钥不入此库**，见 §1.3）；
//   2. **装载存储**（`bootstrapStorage()`：文件后端 + `load()` 含迁移 / 损坏态）；
//   3. 挂载 Riverpod 容器（§1.5 定夺）+ **覆盖存储会话**（生产绑文件后端）；
//   4. runApp。
//
// ⚠️ 批 0 为骨架：偏好读取失败时**不阻断启动**（降级为默认值），
//    真实偏好模型与恢复流程在批 3/批 4 落。
//
// ⚠️ **批 2 收尾**：存储在 `runApp` **之前**装载完成（`bootstrap.dart`），
//    有**超时上限**（不白屏阻塞）；损坏 / 读不出来 → **如实进入不可写态**
//    （保留用户数据，不静默清空），界面照常起来。
//
// ⚠️ **批 4**：主题档位在 `runApp` 之前读取（`bootstrapTheme()`），再经
//    **根层** provider override 注入初值 → **首帧即按所选档渲染，不闪白**
//    （AUX-AC-18）；读取失败 → 默认「跟随系统」，不阻断启动（AUX-AC-15）。
// ============================================================================

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'settings/auto_backup_controller.dart';
import 'bootstrap.dart';
import 'startup_timing.dart';
import 'chat/chat_controller.dart';
import 'chat/voice_playback_service.dart';
import 'notify/alert_orchestrator.dart';
import 'notify/notification_service.dart';
import 'notify/notify_hooks.dart';
import 'notify/reminder_engine.dart';
import 'notify/review_runtime.dart';
import 'notify/outreach_runtime.dart';
import 'settings/background_budget.dart';
import 'settings/model_pool.dart';
import 'storage/change_signal.dart';
import 'storage/storage_session.dart' show StorageSession;
import 'records/record_image_cleanup.dart';
import 'records/record_image_store.dart';
import 'settings/key_store.dart' show fileKeyStoreProvider;
import 'theme/app_theme.dart' show AppThemeMode;
import 'theme/theme_preferences.dart'
    show ThemePrefKeys, bootstrapTheme, themePrefsProvider;
import 'widgets/widget_projection_engine.dart' show startWidgetProjectionEngine;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 先处理上次中断的恢复，再加载主题，避免使用回滚前的设置。
  ReviewForeground.mark(true);
  final timing = StartupTiming();
  final boot = await timing.time(
    'storage',
    () => bootstrapStorage(timing: timing),
  );
  if (boot.waitingForStorage) {
    runApp(StorageWaitingPage(boot: boot));
    // 目录失败时只允许重试，不能把缺少数据的会话交给后台或独立仓储。
    final ready = Completer<void>();
    void check() {
      if (!boot.waitingForStorage && !ready.isCompleted) ready.complete();
    }

    boot.session.status.addListener(check);
    check();
    await ready.future;
    boot.session.status.removeListener(check);
  }
  final themeBoot = await timing.time('theme', () => bootstrapTheme());

  // ⚠️ **批 6 / client-notify-b6**：通知能力初始化（建渠道 / 注册点击与动作回调 /
  //   读冷启动落点）+ 后台两路周期任务（每日定时点 / 周期兜底）。
  //   **失败不阻断启动**（通知不可用 → 提醒降级为应用内呈现）。
  final notifications = NotificationService.instance;
  timing.afterFirstFrame(notifications.init, () {
    notifications.scheduleScan();
    startReminderEngine(session: boot.session);
  });
  // 取消预排钩子（**物品变更 / 删除 / ack / handle** → 撤掉该物品的准点提醒）。
  installScheduledCancelHook((String itemId) async {
    final orchestrator = await buildAlertOrchestrator(
      session: boot.session,
      gateway: notifications,
    );
    await orchestrator.cancelScheduledFor(itemId);
  });

  // ⚠️ **批 9 / client-notify-s4**：todo 提醒引擎接线（§2.4 提醒重排钩子 +
  //   §3.4 应用启动对账 + §3.2 headless 回调句柄登记）。fire-and-forget，
  //   引擎故障不阻断启动（提醒状态如实可查，不假报已排）。
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final images = RecordImageStore(directory: getApplicationSupportDirectory);
    unawaited(RecordImageCleanup(boot.session.service, images).finish());
  });

  // ⚠️ **批 9 / client-widget-s6**：桌面小组件投影引擎接线（§5.3 写后钩子
  //   = 订阅既有 changeSignal + 启动/回前台重算 + 深链导航）。fire-and-forget，
  //   投影故障不阻断启动、不反推业务失败（失败保留上次投影文件）。
  //   ⚠️ 主题档经冷启动装载的同一偏好实例读（显式浅/深沿用户选择，§6.4）。
  startWidgetProjectionEngine(
    session: boot.session,
    themeModeOf: () => AppThemeMode.fromName(
      themeBoot.prefs.getString(ThemePrefKeys.themeMode),
    ),
  );

  runApp(
    ProviderScope(
      // ⚠️ **生产总是覆盖存储会话**（文件后端）→ 绝不静默回退到内存实现。
      // ⚠️ **D-B3-03 修正**：密钥口也**在根层**换成文件实现——原批 3 的
      //   `app.dart` 嵌套 ProviderScope 覆盖对 `connectivityProvider` 等
      //   依赖不可见（实测嵌套作用域未生效）→ 冷启动降级状态机读到
      //   「未配置」默认实现，横幅误报。根层覆盖对全部子容器生效。
      overrides: [
        storageSessionProvider.overrideWithValue(boot.session),
        voicePlaybackDirectoryProvider.overrideWithValue(
          getApplicationSupportDirectory,
        ),
        keyStoreProvider.overrideWith((ref) => ref.read(fileKeyStoreProvider)),
        // ⚠️ **主题初值同样走根层**（嵌套覆盖对依赖解析不可见，见上）：
        //   · 偏好实例 = 冷启动已装载的那一份 → 运行期写入与读取同一实例；
        //   · 初值注入 → 首帧即按所选档渲染（**不闪白**，AUX-AC-18）。
        themePrefsProvider.overrideWith((ref) async => themeBoot.prefs),
        appThemeModeProvider.overrideWith(
          () => AppThemeModeNotifier(initialMode: themeBoot.mode),
        ),
      ],
      child: const _BackupLifecycle(),
    ),
  );
}

/// 慢盘自动接续，目录不可用时可在原会话重试。
class StorageWaitingPage extends StatelessWidget {
  /// 复用引导创建的存储会话。
  const StorageWaitingPage({super.key, required this.boot});

  /// 当前引导状态。
  final StorageBootstrap boot;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: ValueListenableBuilder(
            valueListenable: boot.session.status,
            builder: (context, status, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (status.loading) const CircularProgressIndicator(),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(boot.degradedReason ?? '正在启动…'),
                ),
                if (!status.loading && boot.waitingForStorage)
                  FilledButton(
                    onPressed: boot.session.reloadFromDisk,
                    child: const Text('重试'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _BackupLifecycle extends ConsumerStatefulWidget {
  const _BackupLifecycle();
  @override
  ConsumerState<_BackupLifecycle> createState() => _BackupLifecycleState();
}

class _BackupLifecycleState extends ConsumerState<_BackupLifecycle> {
  late final AppLifecycleListener _listener;
  late final StorageSession _session;

  void _storageChanged(StorageChangeScope scope) {
    if (scope.involves(StorageChangeScope.scheduledTasks)) {
      unawaited(registerLocalOutreach(_session.service.rawStore));
    }
    if (scope.involves(StorageChangeScope.todo) ||
        scope.involves(StorageChangeScope.schedule) ||
        scope.involves(StorageChangeScope.scheduledTasks)) {
      unawaited(syncSuggestions(_session.service));
    }
    if (scope.involves(StorageChangeScope.personalMemory)) {
      unawaited(syncReviewWork(invalidate: true));
    }
  }

  @override
  void initState() {
    super.initState();
    _session = ref.read(storageSessionProvider);
    _session.service.changeSignal.addListener(_storageChanged);
    _listener = AppLifecycleListener(
      onResume: _check,
      onStateChange: (state) => ReviewForeground.mark(
        state != AppLifecycleState.paused &&
            state != AppLifecycleState.detached &&
            state != AppLifecycleState.hidden,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (!mounted) return;
    unawaited(_session.service.scheduleStore.finishHistoryCleanup());
    unawaited(
      ref
          .read(autoBackupControllerProvider.notifier)
          .checkDue(
            isForeground: () =>
                mounted &&
                WidgetsBinding.instance.lifecycleState ==
                    AppLifecycleState.resumed,
          ),
    );
  }

  @override
  void dispose() {
    _session.service.changeSignal.removeListener(_storageChanged);
    ReviewForeground.mark(false);
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(backgroundBudgetProvider, (before, after) {
      if (before?.hasValue == true &&
          after.hasValue &&
          before!.value?.reviewVersion != after.value?.reviewVersion) {
        unawaited(syncReviewWork(invalidate: true));
      }
    });
    ref.listen(modelPoolProvider, (before, after) {
      if (before != null && before.encode() != after.encode()) {
        // 冷启动加载模型池也会触发监听。只有与已确认模型不符才撤销。
        unawaited(syncReviewWork());
      }
    });
    return const CcHelperApp();
  }
}
