import 'package:cc_helper_app/agent/cross_domain.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show briefingClockProvider, chatControllerProvider;
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/cross_domain_links_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart'
    show storageSessionProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

Future<StorageSession> _session(FakeRawStore store) async {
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

ExpiryRecord _item(String id, String name, String expiry) => ExpiryRecord(
  id: id,
  name: name,
  categoryId: 'c_food',
  categoryName: '食品',
  directExpiryDate: expiry,
);

CrossDomainEngine _engine(
  ToolServices services,
  PersistedCrossDomainLinkRepository links,
) => CrossDomainEngine(
  services: services,
  links: links,
  settings: const CrossDomainSettings(),
  clock: () => DateTime(2026, 12, 21, 9, 5),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    setDB(null);
    coreNow = () => DateTime(2026, 12, 21, 9);
  });
  tearDown(() {
    coreNow = DateTime.now;
    setDB(null);
  });

  test('settings-links：关闭联动无建议；开启后忽略一条、确认另一条，待办只增一条', () async {
    final session = await _session(FakeRawStore());
    final services = buildPersistedToolServices(session: session);
    await services.expiry.add(_item('milk', '牛奶', '2026-12-23'));
    await services.expiry.add(_item('yogurt', '酸奶', '2026-12-24'));
    final links = PersistedCrossDomainLinkRepository(session: session);
    final off = CrossDomainSettings.fromPrefs(
      MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.linkExpiryTodo: false,
      }),
    );
    expect(off.expiryTodo, isFalse);
    final offEngine = CrossDomainEngine(
      services: services,
      links: links,
      settings: off,
      clock: () => DateTime(2026, 12, 21, 9, 5),
    );
    expect(await offEngine.scanExpirySuggestions(), isEmpty);
    expect(await links.list(), isEmpty);
    expect(await services.todo.list(), isEmpty);

    final on = CrossDomainSettings.fromPrefs(MemorySettingsPrefs());
    expect(on.expiryTodo, isTrue);
    final engine = _engine(services, links);
    final suggestions = await engine.scanExpirySuggestions();
    expect(suggestions, hasLength(2));
    final milk = suggestions.firstWhere((link) => link.sourceName == '牛奶');
    final yogurt = suggestions.firstWhere((link) => link.sourceName == '酸奶');

    final dismissed = await engine.dismiss(milk.id);
    expect(dismissed.ok, isTrue);
    expect(dismissed.link?.status, CrossDomainLinkStatus.dismissed);
    expect(await services.todo.list(), isEmpty);
    expect((await engine.confirm(milk.id)).ok, isFalse, reason: '已忽略的不能确认');
    expect(await services.todo.list(), isEmpty);

    final confirmed = await engine.confirm(yogurt.id);
    expect(confirmed.ok, isTrue);
    expect(confirmed.link?.status, CrossDomainLinkStatus.confirmed);
    final todos = await services.todo.list();
    expect(todos, hasLength(1));
    expect(todos.single.title, '处理即将到期：酸奶');
    expect(todos.single.dueDate, '2026-12-24');

    expect((await engine.confirm(yogurt.id)).ok, isFalse, reason: '重复确认不新增');
    expect(await services.todo.list(), hasLength(1));
    expect(await engine.scanExpirySuggestions(), isEmpty);
    expect(await links.list(), hasLength(2));
  });

  testWidgets('联动记录页确认和忽略后，聊天卡同步收起，重复点击不再生成待办', (tester) async {
    final session = await _session(FakeRawStore());
    final services = buildPersistedToolServices(session: session);
    await services.expiry.add(_item('milk', '牛奶', '2026-12-23'));
    await services.expiry.add(_item('yogurt', '酸奶', '2026-12-24'));
    final app = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        settingsPrefsProvider.overrideWith(
          (ref) async => MemorySettingsPrefs(),
        ),
        briefingClockProvider.overrideWithValue(
          () => DateTime(2026, 12, 21, 9, 5),
        ),
      ],
    );
    addTearDown(app.dispose);
    final controller = app.read(chatControllerProvider.notifier);
    await controller.initHistory();
    await controller.deliverBriefingIfNeeded();
    final links = PersistedCrossDomainLinkRepository(session: session);
    final original = await links.list();
    final milk = original.firstWhere((l) => l.sourceName == '牛奶');
    final yogurt = original.firstWhere((l) => l.sourceName == '酸奶');
    String messageFor(String id) => app
        .read(chatControllerProvider)
        .entries
        .singleWhere((e) => e.id == id)
        .card!
        .statusLabel;
    String idOf(String linkId) => app
        .read(chatControllerProvider)
        .entries
        .singleWhere(
          (e) =>
              e.card?.actions.any((a) => a.payload['linkId'] == linkId) == true,
        )
        .id;
    final milkId = idOf(milk.id);
    final yogurtId = idOf(yogurt.id);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: const MaterialApp(home: CrossDomainLinksPage()),
      ),
    );
    await _settle(tester);
    Future<void> act(String name, String label) async {
      final card = find.ancestor(
        of: find.text('来源：$name'),
        matching: find.byType(Card),
      );
      final button = find.descendant(of: card, matching: find.text(label));
      await tester.tap(button);
      if (label == '确认生成待办') await tester.tap(button);
      await _settle(tester);
    }

    await act('牛奶', '确认生成待办');
    expect(messageFor(milkId), '已确认');
    expect((await services.todo.list()).single.title, '处理即将到期：牛奶');
    await act('酸奶', '忽略');
    expect(messageFor(yogurtId), '已忽略');
    expect(
      (await links.find(yogurt.id))!.status,
      CrossDomainLinkStatus.dismissed,
    );
    expect(await services.todo.list(), hasLength(1));
    expect(find.text('确认生成待办'), findsNothing);
    await act('牛奶', '撤销');
    expect(messageFor(milkId), '已撤销');
    expect(await services.todo.list(), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('联动处理前后重载历史，状态同步且旧卡不能再次执行', (tester) async {
    final session = await _session(FakeRawStore());
    final services = buildPersistedToolServices(session: session);
    await services.expiry.add(_item('milk', '牛奶', '2026-12-23'));
    await services.expiry.add(_item('yogurt', '酸奶', '2026-12-24'));
    final app = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        settingsPrefsProvider.overrideWith(
          (ref) async => MemorySettingsPrefs(),
        ),
        briefingClockProvider.overrideWithValue(
          () => DateTime(2026, 12, 21, 9, 5),
        ),
      ],
    );
    addTearDown(app.dispose);
    final initial = app.read(chatControllerProvider.notifier);
    await initial.initHistory();
    await initial.deliverBriefingIfNeeded();
    await _settle(tester);
    final links = await PersistedCrossDomainLinkRepository(session: session)
        .list();
    final milk = links.singleWhere((l) => l.sourceName == '牛奶').id;
    final yogurt = links.singleWhere((l) => l.sourceName == '酸奶').id;
    void check(String id, String status) {
      final entry = app
          .read(chatControllerProvider)
          .entries
          .singleWhere((e) => e.card?.linkId == id);
      expect(entry.historyReadOnly, isTrue);
      expect(entry.card!.actions, isEmpty);
      expect(entry.card!.quickRecordId, isNull);
      expect(entry.card!.statusLabel, status);
    }

    app.invalidate(chatControllerProvider);
    final chat = app.read(chatControllerProvider.notifier);
    await chat.initHistory();
    check(milk, '应用重启后已关闭');
    await chat.handleLinkAction('link_confirm', milk, fromSettings: true);
    check(milk, '已确认');
    await chat.handleLinkAction('link_dismiss', yogurt, fromSettings: true);
    check(yogurt, '已忽略');
    expect(await services.todo.list(), hasLength(1));
    await _settle(tester);

    app.invalidate(chatControllerProvider);
    final reopened = app.read(chatControllerProvider.notifier);
    await reopened.handleLinkAction('link_undo', milk, fromSettings: true);
    await reopened.initHistory();
    check(milk, '已撤销');
    check(yogurt, '已忽略');
    expect(await services.todo.list(), isEmpty);
  });

  testWidgets('settings-link-records：显示来源、确认时间与目标状态；撤销读取真实结果', (tester) async {
    final session = await _session(FakeRawStore());
    final services = buildPersistedToolServices(session: session);
    await services.expiry.add(_item('milk', '牛奶', '2026-12-23'));
    await services.expiry.add(_item('yogurt', '酸奶', '2026-12-24'));
    final links = PersistedCrossDomainLinkRepository(session: session);
    final engine = _engine(services, links);
    final suggestions = await engine.scanExpirySuggestions();
    for (final link in suggestions) {
      expect((await engine.confirm(link.id)).ok, isTrue);
    }
    final todos = await services.todo.list();
    expect(todos, hasLength(2));
    final milkTodo = todos.firstWhere((todo) => todo.title == '处理即将到期：牛奶');
    final yogurtTodo = todos.firstWhere((todo) => todo.title == '处理即将到期：酸奶');
    await services.todo.update(milkTodo.copyWith(title: '改过的待办'));
    expect((await services.todoCommands!.delete(yogurtTodo.id)).ok, isTrue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith(
            (ref) async => MemorySettingsPrefs(),
          ),
        ],
        child: const MaterialApp(home: CrossDomainLinksPage()),
      ),
    );
    await _settle(tester);

    expect(find.text('来源：牛奶'), findsOneWidget);
    expect(find.text('来源：酸奶'), findsOneWidget);
    expect(find.text('确认时间：2026-12-21 09:05'), findsNWidgets(2));
    expect(find.text('目标待办已修改：改过的待办（未完成）'), findsOneWidget);
    expect(find.text('目标待办已删除'), findsOneWidget);
    expect(find.text('撤销'), findsNWidgets(2));

    final yogurtCard = find.ancestor(
      of: find.text('来源：酸奶'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(of: yogurtCard, matching: find.text('撤销')),
    );
    await _settle(tester);
    expect(find.text('已撤销；原待办此前已被删除。'), findsOneWidget);
    expect(find.text('物品到期 → 待办 · 已撤销 · 2026-12-21'), findsOneWidget);
    expect(find.textContaining('撤销时间：'), findsOneWidget);
    expect(find.text('撤销'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    final milkCard = find.ancestor(
      of: find.text('来源：牛奶'),
      matching: find.byType(Card),
    );
    await tester.tap(find.descendant(of: milkCard, matching: find.text('撤销')));
    await _settle(tester);
    expect(find.text('已撤销，生成的待办已删除。'), findsOneWidget);
    expect(find.text('撤销'), findsNothing);
    expect(find.text('目标待办已删除'), findsNWidgets(2));
    expect(await services.todo.list(), isEmpty);
  });
}
