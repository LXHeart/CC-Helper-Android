import 'dart:async';

import '../local_agent/routing.dart';

import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:outreach_android/outreach_android.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../ai/dio_llm_client.dart';
import '../settings/background_budget.dart';
import '../settings/model_pool.dart';
import '../settings/notification_permission.dart';
import '../settings/secure_secret_store.dart';
import '../settings/settings_store.dart';
import '../storage/file_raw_store.dart';
import '../storage/outreach_state.dart';
import '../storage/storage_session.dart';
import 'notification_service.dart' show initializeNotificationPlugin;
import 'proactive_review.dart';

export 'proactive_review.dart' show validReviewId;

/// 专属任务和通知使用自己的编号，不影响到期扫描、约定或用户任务。
const String reviewTaskName = 'cc_helper_proactive_chat';
const _notificationId = 0x43435256;

/// 通知载荷仅带消息编号。
const reviewPayloadPrefix = 'cc-review|';

/// 应用处于前台时，独立 Flutter 引擎跳过主动开场。
class ReviewForeground {
  static const _name = 'cc.review.foreground';
  static ReceivePort? _port;

  /// 只读前台进程的生命周期标记，不把焦点或用户内容落盘。
  static bool get active => IsolateNameServer.lookupPortByName(_name) != null;

  /// 由主引擎设置，进程退出即失效。
  static void mark(bool foreground) {
    if (foreground == (_port != null)) return;
    IsolateNameServer.removePortNameMapping(_name);
    _port?.close();
    _port = null;
    if (foreground) {
      _port = ReceivePort();
      IsolateNameServer.registerPortWithName(_port!.sendPort, _name);
    }
  }
}

/// 主引擎只认领已保存的消息，不替 WorkManager 重新请求模型。
final proactiveReviewProvider = Provider<ProactiveReview>((ref) {
  final store = ref.watch(storageSessionProvider).service.rawStore;
  return ProactiveReview(store, () async {
    final prefs = await ref.read(settingsPrefsProvider.future);
    if (prefs is SharedSettingsPrefs) await prefs.prefs.reload();
    return prefs;
  });
});

Future<SettingsPrefs> _prefs() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return SharedSettingsPrefs(prefs);
}

/// 按已确认的文字模型读取加密槽。网络可用性由 WorkManager 的联网约束检查。
Future<ReviewCall?> prepareReview(
  SettingsPrefs prefs, {
  SecureSecretStore? secrets,
}) async {
  bool allowsReview() =>
      ModelPoolConfig.decode(prefs.getString(kModelPoolPref))
          .modeFor(readMode(prefs), AiCapability.text) !=
      AiMode.local;
  if (!allowsReview()) return null;
  final budget = readBackgroundBudget(prefs);
  if (budget.reviewVersion == null || !isCurrentBudgetModel(prefs, budget)) {
    return null;
  }
  final pool = ModelPoolConfig.decode(prefs.getString(kModelPoolPref));
  final provider = pool.providerFor(AiCapability.text);
  final root = provider?.baseUrl ?? kLlmBaseUrl;
  final uri = Uri.tryParse(root);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  final slot = provider == null || provider.id == 'legacy'
      ? kSecureApiKey
      : '$kModelPoolSecretPrefix${provider.id}';
  final secret = await (secrets ?? FlutterSecureStorageSecretStore()).read(
    slot,
  );
  if (secret == null || secret.trim().isEmpty) return null;
  final client = DioLlmClient(
    keyProvider: () async {
      if (prefs is SharedSettingsPrefs) await prefs.prefs.reload();
      return allowsReview() ? secret : null;
    },
    baseUrl: root,
    model: pool.modelFor(AiCapability.text) ?? kLlmModel,
    protocol: (provider?.protocol ?? AiProtocol.chatCompletions).name,
    receiveTimeout: const Duration(seconds: 30),
  );
  return client.reviewOnce;
}

/// 只撤销主动聊天通知，保留明确约好的提醒。
Future<void> cancelReviewNotification() async {
  try {
    await FlutterLocalNotificationsPlugin().cancel(id: _notificationId);
  } on Object {
    // 系统通知不可用不阻止应用内认领。
  }
}

/// 默认只显示可明确判定为普通闲聊的问句。
String reviewPreview(ReviewMessage message) {
  // 只放行能完整辨认为日常话题的句子。仅有一个普通关键词不足以公开整句。
  const hidden = '你有一条新消息';
  if (message.fromMemory || reviewQuestion(message.text) == null) return hidden;
  final ordinary = RegExp(
    r'^(如果|假如|要是)(周末|今天|明天|傍晚|下雨天|晴天|出门|散步|抬头|你|能|只能|可以|想|只|把|为|给|用|拍|选|画|听|读|挑|收藏|变成|画成|留住|一幅|一种|一张|一首|一本|一个|一朵|喜欢|最喜欢|照片|颜色|色彩|天空|云朵|晚霞|星空|日落|花园|音乐|旋律|歌|书|画|风景|的){1,20}，你(会|想|最想|更想)(选|挑|用|拍|画|听|读)(什么|哪一种|哪一首|哪一本|哪一个)(颜色|色彩|风景|歌|书|呢)?？$',
  );
  return ordinary.hasMatch(message.text) ? message.text : hidden;
}

Future<ReviewSubmission> _notify(ReviewMessage message) async {
  if (await NotificationPermission.readEnabled() !=
      NotificationPermissionState.allowed) {
    return ReviewSubmission.notSubmitted;
  }
  final plugin = FlutterLocalNotificationsPlugin();
  if (!await initializeNotificationPlugin(plugin) || ReviewForeground.active) {
    return ReviewSubmission.notSubmitted;
  }
  final android = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  final channels = await android?.getNotificationChannels();
  const channel = 'cc_proactive_chat';
  if (channels == null ||
      channels.any((c) => c.id == channel && c.importance == Importance.none)) {
    return ReviewSubmission.notSubmitted;
  }
  final remaining = message.expiresAt.difference(DateTime.now()).inMilliseconds;
  if (ReviewForeground.active || remaining <= 0 || !await outreachAvailable()) {
    return ReviewSubmission.notSubmitted;
  }
  await plugin.show(
    id: _notificationId,
    title: 'CC',
    body: reviewPreview(message),
    payload: '$reviewPayloadPrefix${message.id}',
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        channel,
        '主动聊天',
        icon: 'ic_notification',
        onlyAlertOnce: true,
        timeoutAfter: remaining,
      ),
    ),
  );
  return ReviewSubmission.submitted;
}

/// 独立后台入口，缺少排程版本或存储不可用时不执行，不进入原扫描流程。
Future<void> runHeadlessReview(int version) async {
  final store = FileRawStore(await getApplicationDocumentsDirectory());
  await ProactiveReview(store, _prefs).run(
    version: version,
    prepare: prepareReview,
    notify: _notify,
    foreground: () => ReviewForeground.active,
  );
}

/// 串行化启停。旧的设置通知延迟到达时仍从磁盘读取最新版本。
Future<void> _workQueue = Future.value();

/// 独立的联网周期任务。首轮在免打扰结束后或至少 15 分钟后重新判断。
Future<void> syncReviewWork({bool invalidate = false}) {
  return _workQueue = _workQueue.then((_) async {
    try {
      final prefs = await _prefs();
      final config = readBackgroundBudget(prefs);
      final version = config.reviewVersion;
      var allowed = version != null && isCurrentBudgetModel(prefs, config);
      if (allowed) {
        try {
          final controls = await OutreachState(
            FileRawStore(await getApplicationDocumentsDirectory()),
          ).read(withClues: false);
          allowed = controls['enabled'] != false;
        } on Object {
          // 后台执行前仍须在业务事务里复核，不以调度本身作为授权。
        }
      }
      if (invalidate || !allowed) {
        await cancelReviewNotification();
        try {
          final store = FileRawStore(await getApplicationDocumentsDirectory());
          await ProactiveReview(store, _prefs).discard();
        } on Object {
          // 权限版本仍会在入口和展示前复核。
        }
      }
      if (!allowed) {
        await Workmanager().cancelByUniqueName(reviewTaskName);
        return;
      }
      final time = DateTime.now();
      final minute = time.hour * 60 + time.minute;
      final delay = reviewQuiet(minute, config.quietStart, config.quietEnd)
          ? (config.quietEnd - minute) % 1440
          : 15;
      await Workmanager().registerPeriodicTask(
        reviewTaskName,
        reviewTaskName,
        frequency: const Duration(hours: 3),
        initialDelay: Duration(minutes: delay),
        constraints: Constraints(networkType: NetworkType.connected),
        inputData: {'version': version.toString()},
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      );
    } on Object {
      // 系统不支持或暂时无法排程时，下次启动重算，不转为前台付费调用。
    }
  });
}
