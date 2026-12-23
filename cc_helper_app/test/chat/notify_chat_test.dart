// ============================================================================
// test/chat/notify_chat_test.dart —— 对话侧集成（落点 / 补报条目 / 今日简报）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.2（通知点击 → 进对话定位卡片）
//       + §1.4（拒权 → 应用内补报 / 不谎称已通知）
//       + §2（今日简报：每自然日一次、无 key 照常 · PRO-AC-15）
//       + 2026-11-23 批 6 派发简报 §三·4/§三·7/§三·9
//       + 批 6 fix-attempt-1：P2-1（**每用例独立会话**）/ P2-4（换日可再发）/
//         P3-1（不调 LLM）/ P3-3（频控写失败）/ P3-4（落点卡数值断言）
//       + 批 6 fix-attempt-2：D-B6-05（简报引导句**同时走 pageHint 通道** →
//         模型层也钉一道；渲染级断言在 test/chat/briefing_render_test.dart）
//
// 【覆盖】
//   · 前台扫描 → **通知投递**（应用内同时可见 · 打开即见）；
//   · 拒权 → **不投递** + 对话里出现补报条目（**不谎称已通知**）；
//   · 通知点击落点：流里没有该物品 → **现读合成一张卡片条目** + 聚焦；
//   · 落点降级链：载荷不认识 / 物品已删 → **定位最新**；
//   · 今日简报：**无 key 照常**播报（卡片 + 固定模板引导句）；同日不重发；
//     **换日可再发**（生产链）；**偏好写失败**仍不在同一会话里重发；
//   · 简报开关关 → 整段跳过。
// ============================================================================

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/notify/alert_payload_codec.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/notify/reminder_scheduler.dart';
import 'package:cc_helper_app/settings/notification_permission.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 让异步路径落定（控制器内部有 `unawaited` 的异步链）。
Future<void> settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 造一份**独立的**内存存储会话（**每用例一份**；避免 L1 全局库被别的用例换掉
/// ——测试审 P2-1 的闭合要求）。
Future<StorageSession> _buildSession() async {
  final store = FakeRawStore();
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

/// 今天的日期串。
String _today() {
  final now = DateTime.now();
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  return '${now.year}-$month-$day';
}

/// 昨天���日期串。
String _yesterday() {
  final now = DateTime.now().subtract(const Duration(days: 1));
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  return '${now.year}-$month-$day';
}

/// 某天之后的日期串。
String _dateOf(DateTime day) {
  final month = day.month.toString().padLeft(2, '0');
  final date = day.day.toString().padLeft(2, '0');
  return '${day.year}-$month-$date';
}

/// 偏好写**失败**的实现（模拟磁盘满 / 平台通道异常）。
class _FailingWritePrefs extends MemorySettingsPrefs {
  _FailingWritePrefs();

  @override
  Future<void> setString(String key, String value) async {
    // 写失败（**不落盘**；内存也不写 → 频控键保持原值）。
  }

  @override
  Future<void> setBool(String key, bool value) async {
    // 写失败。
  }
}

void main() {
  group('前台扫描 · 通知投递与补报', () {
    test('前台扫描 → 通知**投递** + 对话里出现提醒卡（打开即见）', () async {
      final gateway = FakeNotifyGateway();
      final session = await _buildSession();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          notifyGatewayProvider.overrideWithValue(gateway),
          notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
          settingsPrefsProvider.overrideWith(
            (ref) async => MemorySettingsPrefs(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final services = container.read(toolServicesProvider);
      await services.expiry.add(
        ExpiryRecord(
          id: 'E1',
          name: '牛奶',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: _dateOf(
            DateTime.now().add(const Duration(days: 3)),
          ),
        ),
      );

      await container.read(chatControllerProvider.notifier).runReminderScan();
      await settle();

      expect(gateway.shown.length, 1, reason: '通知已发出');
      expect(
        gateway.shown.first.title,
        contains('还剩 3 天'),
        reason: '**「还剩 N 天」口径文案**（PRO-AC-01；测试审 P1-2）',
      );
      final state = container.read(chatControllerProvider);
      final card = state.entries
          .map((ChatEntry entry) => entry.card)
          .whereType<CardPayload>()
          .firstWhere((CardPayload item) => item.module == CardModule.expiry);
      expect(card.rows.length, 1, reason: '应用内提醒卡在场（打开即见）');
    });

    test('拒权 → **不投递** + 对话里出现补报条目（不谎称已通知）', () async {
      final gateway = FakeNotifyGateway(
        permission: NotificationPermissionState.denied,
      );
      final session = await _buildSession();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          notifyGatewayProvider.overrideWithValue(gateway),
          notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
          settingsPrefsProvider.overrideWith(
            (ref) async => MemorySettingsPrefs(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final services = container.read(toolServicesProvider);
      await services.expiry.add(
        ExpiryRecord(
          id: 'E1',
          name: '牛奶',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: _dateOf(
            DateTime.now().add(const Duration(days: 3)),
          ),
        ),
      );

      await container.read(chatControllerProvider.notifier).runReminderScan();
      await settle();

      expect(gateway.shown, isEmpty, reason: '拒权 → 全渠道静默');
      final state = container.read(chatControllerProvider);
      final texts = state.entries.map((ChatEntry entry) => entry.text).toList();
      expect(
        texts.any((String text) => text.contains('补告诉你')),
        isTrue,
        reason: '应用内补报引导句在场',
      );
      expect(
        texts.any((String text) => text.contains('昨天')),
        isFalse,
        reason: '补报文案**中性化**（不写「昨天」；安全审 S-B6-04）',
      );
      final card = state.entries
          .map((ChatEntry entry) => entry.card)
          .whereType<CardPayload>()
          .firstWhere((CardPayload item) => item.module == CardModule.expiry);
      expect(
        card.disclosures.any((CardDisclosure d) => d.text.contains('没有发出系统通知')),
        isTrue,
        reason: '如实披露「没发通知」',
      );
    });
  });

  group('通知点击落点', () {
    test('流里没有该物品 → **现读合成一张卡片条目** + 聚焦', () async {
      final session = await _buildSession();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
          notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
          settingsPrefsProvider.overrideWith(
            (ref) async => MemorySettingsPrefs(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final services = container.read(toolServicesProvider);
      await services.expiry.add(
        ExpiryRecord(
          id: 'E9',
          name: '酸奶',
          categoryId: 'c_food',
          categoryName: '食品',
          directExpiryDate: _dateOf(
            DateTime.now().add(const Duration(days: 2)),
          ),
        ),
      );

      final payload = AlertPayloadCodec.encode(
        const AlertPayload(
          itemId: 'E9',
          dateKey: '2026-11-25',
          title: '酸奶 · 还剩 2 天到期',
          body: '',
          bucket: AlertBucket.three,
        ),
      );
      await container
          .read(chatControllerProvider.notifier)
          .handleNotificationPayload(payload);
      await settle();

      final state = container.read(chatControllerProvider);
      final card = state.entries
          .map((ChatEntry entry) => entry.card)
          .whereType<CardPayload>()
          .firstWhere((CardPayload item) => item.module == CardModule.expiry);
      expect(card.summary, '酸奶', reason: '落点卡呈现该物品');
      final remain = card.fields.firstWhere((CardField f) => f.label == '剩余');
      expect(remain.value, contains('2 天'), reason: '落点卡**剩余天数值**断言（测试审 P3-4）');
      final focus = container.read(alertFocusProvider);
      expect(focus, isNotNull, reason: '落点后聚焦到该条目');
      expect(state.entries.any((ChatEntry e) => e.id == focus), isTrue);
    });

    test('载荷不认识 / 物品已删 → **降级定位最新**', () async {
      final session = await _buildSession();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
          notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
          settingsPrefsProvider.overrideWith(
            (ref) async => MemorySettingsPrefs(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(chatControllerProvider.notifier);
      // 先发一条用户消息，让流里有内容可定位。
      controller.send('今天怎么样');
      await settle();

      await controller.handleNotificationPayload('不认识的东西');
      await settle();
      final focus = container.read(alertFocusProvider);
      final state = container.read(chatControllerProvider);
      expect(focus, isNotNull, reason: '降级也聚焦（定位最新）');
      expect(state.entries.any((ChatEntry e) => e.id == focus), isTrue);
    });
  });

  group('早晚报 · 对话内播报', () {
    test('**无 key 也照常**播报（卡片 + 固定模板引导句 · PRO-AC-15）', () async {
      final prefs = MemorySettingsPrefs();
      final scripted = ScriptedLlmClient();
      final session = await _buildSession();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          llmClientProvider.overrideWithValue(scripted),
          notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
          notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
          briefingClockProvider.overrideWithValue(
            () => DateTime.parse('${_today()}T08:00'),
          ),
          settingsPrefsProvider.overrideWith((ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(chatControllerProvider.notifier)
          .deliverBriefingIfNeeded();
      await settle();

      final state = container.read(chatControllerProvider);
      final entry = state.entries.firstWhere(
        (ChatEntry e) => e.card?.module == CardModule.briefing,
      );
      expect(entry.role, ChatRole.agent);
      expect(entry.text, contains('整理'), reason: '固定模板引导句在场');
      final card = entry.card!;
      expect(card.rows.length, 6);
      expect(card.module, CardModule.briefing);
      expect(card.summary, '早报');
      expect(card.rows.map((row) => row.tag), [
        'todo',
        'sleep',
        'ledger',
        'items',
        'schedule',
        'reminders',
      ]);
      expect(
        scripted.callCount,
        0,
        reason: '简报**全程本地聚合、零网络**（不调 LLM；测试审 P3-1）',
      );
    });

    test('**同日不重发**（频控 · PRO-AC-09）', () async {
      final prefs = MemorySettingsPrefs();
      final session = await _buildSession();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
          notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
          briefingClockProvider.overrideWithValue(
            () => DateTime.parse('${_today()}T08:00'),
          ),
          settingsPrefsProvider.overrideWith((ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(chatControllerProvider.notifier);
      await controller.deliverBriefingIfNeeded();
      await settle();
      final first = container
          .read(chatControllerProvider)
          .entries
          .where((ChatEntry e) => e.card?.module == CardModule.briefing)
          .length;
      expect(first, 1);

      await controller.deliverBriefingIfNeeded();
      await settle();
      final second = container
          .read(chatControllerProvider)
          .entries
          .where((ChatEntry e) => e.card?.module == CardModule.briefing)
          .length;
      expect(second, 1, reason: '同一自然日不重复播报');
      expect(prefs.getString(SettingsPrefKeys.briefingSentDate), _today());
    });

    test('**换日可再发**（生产链：频控键改成昨日 → 新简报出现 · PRO-AC-09）', () async {
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.briefingSentDate: _yesterday(),
      });
      final session = await _buildSession();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
          notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
          briefingClockProvider.overrideWithValue(
            () => DateTime.parse('${_today()}T08:00'),
          ),
          settingsPrefsProvider.overrideWith((ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(chatControllerProvider.notifier)
          .deliverBriefingIfNeeded();
      await settle();

      final count = container
          .read(chatControllerProvider)
          .entries
          .where((ChatEntry e) => e.card?.module == CardModule.briefing)
          .length;
      expect(count, 1, reason: '换日 → 照常播报');
      expect(prefs.getString(SettingsPrefKeys.briefingSentDate), _today());
    });

    test('**偏好写失败** → 同一会话内**不重复播报**（进程内兜底 · C-B6-05）', () async {
      final prefs = _FailingWritePrefs();
      final session = await _buildSession();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
          notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
          briefingClockProvider.overrideWithValue(
            () => DateTime.parse('${_today()}T08:00'),
          ),
          settingsPrefsProvider.overrideWith((ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(chatControllerProvider.notifier);
      await controller.deliverBriefingIfNeeded();
      await settle();
      await controller.deliverBriefingIfNeeded();
      await settle();

      final count = container
          .read(chatControllerProvider)
          .entries
          .where((ChatEntry e) => e.card?.module == CardModule.briefing)
          .length;
      expect(count, 1, reason: '偏好写失败 → 同一会话**不刷屏**（进程内兜底）');
    });

    test('简报开关关 → **整段跳过**（不插条目）', () async {
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.briefingEnabled: false,
      });
      final session = await _buildSession();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          llmClientProvider.overrideWithValue(ScriptedLlmClient()),
          notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
          notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
          briefingClockProvider.overrideWithValue(
            () => DateTime.parse('${_today()}T08:00'),
          ),
          settingsPrefsProvider.overrideWith((ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(chatControllerProvider.notifier)
          .deliverBriefingIfNeeded();
      await settle();

      final state = container.read(chatControllerProvider);
      expect(
        state.entries
            .where((ChatEntry e) => e.card?.module == CardModule.briefing)
            .isEmpty,
        isTrue,
        reason: '开关关 → 整段跳过',
      );
    });
  });
}
