// ============================================================================
// test/chat/notify_cold_start_test.dart —— 冷启动落点时序（**有卡必有滚动高亮**）
// ----------------------------------------------------------------------------
// 依据：批 6 fix-attempt-1 · **C-B6-06**（正确审 C-B6-06 的闭合要求）
//       + docs/android/requirements/proactive.md §1.2（通知点击 → 进对话呈现该物品卡片）
//       + docs/android/architecture/development-plan.md §3 C-5
//         （点击落点：滚动定位该物品结果卡片 + 短暂高亮）
//
// 【为什么要有这条】
//   冷启动点击通知时，`NotificationInbox` 的缓冲响应可能在**历史装载完成前**
//   就被处理 → 合成卡插进流里但**没有滚动定位与高亮**（PRO-AC-03 的视图半失效）。
//   → 修复：订阅照旧（不丢响应），但**处理**延后到 `initHistory` 完成之后。
// ============================================================================

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/notify/alert_payload_codec.dart';
import 'package:cc_helper_app/notify/notification_service.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/notify/reminder_scheduler.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show Border, BoxDecoration, Container, Size;

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 造一份**独立的**内存存储会话。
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

/// **顺序探针**历史源（记录「历史装载**即将完成**时」流里有没有落点卡）。
///
/// ⚠️ **钉住 C-B6-06 的时序**：修复后落点响应在**历史装载完成之后**才处理
///   → 探针时刻流里**没有**落点卡；修复前（立即处理）→ 探针时刻**已有**落点卡
///   → 变异必红。
class _ProbeHistorySource implements ChatHistorySource {
  _ProbeHistorySource(this.onBeforeMerge);

  /// 历史**即将并入流**时的观察回调。
  final void Function() onBeforeMerge;

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    // 让历史装载**跨一个事件循环**（给「立即处理」的落点留出插入窗口）。
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final page = ChatHistoryPage(
      entries: <ChatHistoryEntry>[
        ChatHistoryEntry(
          id: 'h1',
          role: 'user',
          text: '更早的一条',
          createdAt: DateTime(2026, 11, 23, 10),
        ),
      ],
      hasMore: false,
    );
    onBeforeMerge();
    return page;
  }
}

/// 某天之后的日期串。
String _dateOf(DateTime day) {
  final month = day.month.toString().padLeft(2, '0');
  final date = day.day.toString().padLeft(2, '0');
  return '${day.year}-$month-$date';
}

void main() {
  testWidgets('冷启动：通知响应在**历史装载完成后**处理（落点卡在场）', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final session = await _buildSession();
    final services = buildPersistedToolServices(session: session);
    await services.expiry.add(
      ExpiryRecord(
        id: 'E9',
        name: '酸奶',
        categoryId: 'c_food',
        categoryName: '食品',
        directExpiryDate: _dateOf(DateTime.now().add(const Duration(days: 2))),
      ),
    );

    // ⚠️ **先**把冷启动响应推进收件箱（模拟「通知拉起应用」）→ 首帧时缓冲。
    NotificationInbox.instance.push(
      NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: AlertPayloadCodec.encode(
          const AlertPayload(
            itemId: 'E9',
            dateKey: '2026-11-25',
            title: '酸奶 · 还剩 2 天到期',
            body: '',
            bucket: AlertBucket.three,
          ),
        ),
      ),
    );

    var landedBeforeHistory = false;
    late ProviderContainer container;
    final history = _ProbeHistorySource(() {
      // 历史**即将并入流**时：流里若已有落点卡 → 说明落点被「提前」处理了。
      final entries = container.read(chatControllerProvider).entries;
      landedBeforeHistory = entries.any((entry) => entry.card != null);
    });
    container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
        llmClientProvider.overrideWithValue(ScriptedLlmClient()),
        chatHistoryProvider.overrideWithValue(history),
        notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
        notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
        settingsPrefsProvider.overrideWith(
          (ref) async => MemorySettingsPrefs(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CcHelperApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(
      landedBeforeHistory,
      isFalse,
      reason: '落点在**历史装载完成之后**才处理（C-B6-06 的时序口径）',
    );
    expect(find.text('酸奶'), findsWidgets, reason: '冷启动落点卡在场（该物品被呈现）');
    final focus = container.read(alertFocusProvider);
    expect(focus, isNotNull, reason: '落点**聚焦**到该条目（→ 滚动定位 + 短暂高亮）');
    expect(
      container
          .read(chatControllerProvider)
          .entries
          .any((entry) => entry.id == focus),
      isTrue,
      reason: '聚焦的条目确实在流里',
    );

    // ⚠️ **高亮确实被视图消费**：找那个带「主色描边」的落点高亮容器。
    //   （修复前：响应在**首帧 build 之前**处理 → 聚焦事件丢失 → **不高亮**。）
    final highlightColor = AppTokens.light.color('primary-deep');
    final highlighted = tester
        .widgetList<Container>(find.byType(Container))
        .where((Container box) {
          final decoration = box.decoration;
          if (decoration is! BoxDecoration) return false;
          final border = decoration.border;
          if (border is! Border) return false;
          return border.top.color == highlightColor;
        });
    expect(
      highlighted,
      isNotEmpty,
      reason: '冷启动落点**有高亮**（C-B6-06：处理延后到历史装载完成之后）',
    );

    // ⚠️ **把 2 秒高亮计时器跑完**（否则测试框架报「pending timers」）。
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
