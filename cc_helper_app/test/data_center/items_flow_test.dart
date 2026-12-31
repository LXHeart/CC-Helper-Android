// ============================================================================
// test/data_center/items_flow_test.dart —— 物品与保质期端到端验收
// ----------------------------------------------------------------------------
// 覆盖 136 项表：
//   · validation：未来生产日校验、错误定位、三图与输入保留；
//   · items-list：临期 / 已处理筛选与有效到期日排序；
//   · items-empty：空分类切回全部分类找回记录；
//   · items-detail：到期依据与三图，缺一张仍显示日期；
//   · items-add：生产日期 + 保质期、开封日期 + 期限。
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/agent/date_utils.dart' show addMonths;
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/expiry_rules.dart' show effectiveExpiryDate;
import 'package:cc_helper_app/agent/persisted_data.dart' show StorageSession;
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show coreNow, setDB;
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/data_center_widgets.dart'
    show DataCenterChip;
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/module_form_page.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
import 'package:cc_helper_app/records/record_image_store.dart';
import 'package:cc_helper_app/records/record_image_cleanup.dart';
import 'package:cc_helper_app/records/record_images.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

const String _png1x1 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

String _iso(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

Future<StorageSession> _buildSession(FakeRawStore store) async {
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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

Map<String, dynamic> _mainEnvelope({
  List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>>? categories,
}) => <String, dynamic>{
  'schemaVersion': 5,
  'threshold': 7,
  'notify': true,
  'dnd': false,
  'analytics': true,
  'continuousMode': true,
  'categories':
      categories ??
      <dynamic>[
        <String, dynamic>{
          'id': 'c_food',
          'name': '食品',
          'def': true,
          'order': 1,
        },
        <String, dynamic>{
          'id': 'c_snack',
          'name': '零食',
          'def': false,
          'order': 2,
        },
      ],
  'items': items,
  'weights': <dynamic>[],
  'ledgerEntries': <dynamic>[],
  'weightSettings': <String, dynamic>{'unit': 'kg'},
  'deviceId': 'd-test0001',
  'lastCategory': null,
  'lastShelfByCat': <String, dynamic>{},
};

ExpiryRecord _record(
  String id,
  String name,
  String expiry, {
  String categoryId = 'c_food',
  String categoryName = '食品',
  String? handledAt,
  List<String> images = const <String>[],
}) => ExpiryRecord(
  id: id,
  name: name,
  categoryId: categoryId,
  categoryName: categoryName,
  directExpiryDate: expiry,
  handledAt: handledAt,
  images: images,
);

class _StaticImagesChannel implements AttachmentChannel {
  _StaticImagesChannel(this.images);

  final List<ChatAttachment> images;

  AttachmentPickResult _result(int limit) =>
      AttachmentPickResult.batch(<AttachmentPickItem>[
        for (final image in images.take(limit))
          AttachmentPickItem.attached(image),
      ]);

  @override
  Future<AttachmentPickResult> takePhoto() async => _result(1);

  @override
  Future<AttachmentPickResult> pickImages(int limit) async => _result(limit);

  @override
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = 9,
  }) async => const AttachmentPickResult.cancelled();
}

Future<void> _openDatePicker(WidgetTester tester, String fieldKey) async {
  final field = find.byKey(ValueKey<String>('module-form-date-$fieldKey'));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
}

Future<void> _confirmCalendarDay(
  WidgetTester tester, {
  int moveMonths = 0,
  int day = 1,
}) async {
  if (moveMonths != 0) {
    final icon = moveMonths > 0 ? Icons.chevron_right : Icons.chevron_left;
    await tester.tap(find.byIcon(icon).last);
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('$day').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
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

  testWidgets('validation：未来生产日定位到日期，保留其它输入与三图，改正后可保存', (tester) async {
    final temp = Directory.systemTemp.createTempSync('cc-items-validation');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    final attachments = Directory(
      '${temp.path}${Platform.pathSeparator}attachments',
    )..createSync(recursive: true);
    final images = <ChatAttachment>[];
    for (var index = 0; index < 3; index += 1) {
      final path =
          '${attachments.path}${Platform.pathSeparator}pick_$index.png';
      File(path).writeAsBytesSync(base64Decode(_png1x1));
      images.add(
        ChatAttachment(
          kind: AttachmentKind.image,
          name: 'pick_$index.png',
          bytes: 68,
          path: path,
          width: 1,
          height: 1,
        ),
      );
    }

    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: <Override>[
        storageSessionProvider.overrideWithValue(session),
        attachmentChannelProvider.overrideWithValue(
          _StaticImagesChannel(images),
        ),
        recordImageStoreProvider.overrideWithValue(
          RecordImageStore(directory: () async => temp),
        ),
        recordImageDirectoryProvider.overrideWithValue(() async => temp),
        attachmentCacheDirectoryProvider.overrideWithValue(() async => temp),
      ],
    );
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleListPage(module: DataCenterModule.expiry),
        ),
      ),
    );
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-add')));
    await _settle(tester);

    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-name')),
      '牛奶',
    );
    await tester.tap(find.byKey(const Key('module-form-choice-dateMode')));
    await _settle(tester);
    await tester.tap(find.text('生产日期 + 保质期'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-shelfValue')),
      '30',
    );

    // 选下个月 1 日：相对“今天”必定是未来。
    await _openDatePicker(tester, 'prod');
    await _confirmCalendarDay(tester, moveMonths: 1);

    final addImage = find.byKey(const Key('record-image-add'));
    await tester.ensureVisible(addImage);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(addImage);
      // 等真实文件复制及选择器缓存清理完成，避免繁忙机器上固定延迟先结束。
      final elapsed = Stopwatch()..start();
      while (tester
                  .widget<RecordImagePicker>(find.byType(RecordImagePicker))
                  .images
                  .length <
              3 &&
          elapsed.elapsed < const Duration(seconds: 5)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await _settle(tester);
    final imageOrder = tester
        .widgetList<RecordImageThumb>(find.byType(RecordImageThumb))
        .map((thumb) => thumb.name)
        .toList();
    expect(imageOrder, hasLength(3));

    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.text('生产日期不能晚于今天，这条没加上。'), findsOneWidget);
    final dateField = find.byKey(
      const ValueKey<String>('module-form-date-prod'),
    );
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'module-form-prod');
    final listRect = tester.getRect(find.byType(ListView).first);
    final fieldRect = tester.getRect(dateField);
    expect(fieldRect.top, greaterThanOrEqualTo(listRect.top));
    expect(fieldRect.bottom, lessThanOrEqualTo(listRect.bottom));
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('module-form-input-name')),
          )
          .controller!
          .text,
      '牛奶',
    );
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('module-form-input-shelfValue')),
          )
          .controller!
          .text,
      '30',
    );
    expect(
      tester
          .widgetList<RecordImageThumb>(find.byType(RecordImageThumb))
          .map((thumb) => thumb.name)
          .toList(),
      imageOrder,
    );

    // 未来日期已选中；退回上个月选 1 日，回到今天或更早的合法日期。
    await tester.tap(dateField);
    await tester.pumpAndSettle();
    await _confirmCalendarDay(tester, moveMonths: -1, day: 1);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.byType(ModuleFormPage), findsNothing);

    final saved =
        (await container.read(expiryRepositoryProvider).list()).single;
    expect(saved.name, '牛奶');
    expect(saved.shelfLifeValue, 30);
    expect(saved.productionDate, isNotNull);
    expect(saved.images, imageOrder);
  });

  testWidgets('items-list：临期与已处理分别筛选，均按有效到期日升序', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: <Override>[storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    final repo = container.read(expiryRepositoryProvider);
    await repo.add(_record('a', '酸奶', '2026-12-23'));
    await repo.add(_record('b', '牛奶', '2026-12-22'));
    await repo.add(_record('c', '过期面包', '2026-12-20'));
    await repo.add(_record('d', '大米', '2027-01-30'));
    await repo.add(_record('e', '旧药', '2026-12-25', handledAt: '2026-12-19'));
    await repo.add(_record('f', '旧奶', '2026-12-22', handledAt: '2026-12-19'));

    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleListPage(module: DataCenterModule.expiry),
        ),
      ),
    );
    await _settle(tester);

    await tester.tap(find.widgetWithText(DataCenterChip, '临期').first);
    await _settle(tester);
    expect(find.text('牛奶'), findsOneWidget);
    expect(find.text('酸奶'), findsOneWidget);
    expect(find.text('过期面包'), findsNothing);
    expect(
      tester.getTopLeft(find.text('牛奶')).dy,
      lessThan(tester.getTopLeft(find.text('酸奶')).dy),
    );

    final handledChip = find.widgetWithText(DataCenterChip, '已处理').first;
    await tester.ensureVisible(handledChip);
    await tester.pumpAndSettle();
    await tester.tap(handledChip);
    await _settle(tester);
    expect(find.text('旧奶'), findsOneWidget);
    expect(find.text('旧药'), findsOneWidget);
    expect(find.text('牛奶'), findsNothing);
    expect(
      tester.getTopLeft(find.text('旧奶')).dy,
      lessThan(tester.getTopLeft(find.text('旧药')).dy),
    );
    expect(
      (await repo.list(includeHandled: true)).map((item) => item.id),
      <String>['c', 'b', 'f', 'a', 'e', 'd'],
    );
  });

  testWidgets('items-empty：空分类显示条件下空态，切回全部分类找回记录', (tester) async {
    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(
        _mainEnvelope(
          items: <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'it_1',
              'name': '牛奶',
              'cat': 'c_food',
              'prod': '',
              'shelfVal': '',
              'shelfUnit': 'm',
              'openDate': '',
              'openVal': '',
              'openUnit': 'm',
              'directExpiry': '2099-01-01',
              'note': '',
              'demo': false,
              'createdAt': 0,
            },
          ],
          categories: <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'c_food',
              'name': '食品',
              'def': true,
              'order': 1,
            },
            <String, dynamic>{
              'id': 'c_empty',
              'name': '空分类',
              'def': false,
              'order': 2,
            },
          ],
        ),
      ),
    );
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: <Override>[storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleListPage(module: DataCenterModule.expiry),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('牛奶'), findsOneWidget);

    await tester.tap(find.byKey(const Key('dc-search-toggle')));
    await _settle(tester);
    final emptyChip = find.widgetWithText(DataCenterChip, '空分类').first;
    await tester.ensureVisible(emptyChip);
    await tester.pumpAndSettle();
    await tester.tap(emptyChip);
    await _settle(tester);
    expect(find.text('这个条件下没有记录'), findsOneWidget);
    expect(find.text('牛奶'), findsNothing);

    final allChip = find.widgetWithText(DataCenterChip, '全部分类').first;
    await tester.ensureVisible(allChip);
    await tester.pumpAndSettle();
    await tester.tap(allChip);
    await _settle(tester);
    expect(find.text('牛奶'), findsOneWidget);
    expect(find.text('这个条件下没有记录'), findsNothing);
  });

  testWidgets('CC-0247 删除已选分类后，旧表单保留输入并可重选', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await _buildSession(store);
    final container = ProviderContainer(overrides: [storageSessionProvider.overrideWithValue(session)]);
    addTearDown(container.dispose);
    final repo = container.read(expiryRepositoryProvider);
    await repo.add(_record('item', '饮料', '2026-12-31'));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: buildTheme(AppTokens.light), home: const ModuleFormPage(module: DataCenterModule.expiry, id: 'item')),
    ));
    await _settle(tester);
    final picker = find.byKey(const Key('module-form-choice-categoryId'));
    await tester.enterText(find.byKey(const Key('module-form-input-name')), '保留输入');
    await tester.tap(picker);
    await _settle(tester);
    await tester.tap(find.text('零食').last);
    await _settle(tester);
    expect(await repo.removeCategory('c_snack'), isTrue);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect(find.textContaining('请重新选择分类'), findsOneWidget);
    expect(find.text('保留输入'), findsOneWidget);
    expect((await repo.find('item'))!.name, '饮料');
    await tester.tap(picker);
    await _settle(tester);
    expect(find.text('零食'), findsNothing);
    await tester.tap(find.text('食品').last);
    await _settle(tester);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    expect((await repo.find('item'))!.name, '保留输入');
    expect((await repo.categories()).map((e) => e.id), ['c_food']);
  });

  testWidgets('CC-0278 编辑物品移除图片，日程读取失败时保留候选及原图', (tester) async {
    final temp = Directory.systemTemp.createTempSync('cc-items-shared');
    addTearDown(() => temp.deleteSync(recursive:true));
    const image = 'ri_shared.png';
    final file = File('${temp.path}/record_images/$image')
      ..createSync(recursive: true)
      ..writeAsBytesSync(base64Decode(_png1x1));
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await _buildSession(store);
    final container = ProviderContainer(overrides: [
      storageSessionProvider.overrideWithValue(session),
      recordImageDirectoryProvider.overrideWithValue(() async => temp),
    ]);
    addTearDown(container.dispose);
    final repo = container.read(expiryRepositoryProvider);
    await repo.add(_record('item', '饮料', '2026-12-31', images: [image]));
    final add = await container.read(scheduleCommandsProvider).add(
      title:'共享', startDate:'2026-12-31', images: [image],
    );
    expect(add.ok, isTrue);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: buildTheme(AppTokens.light), home: const ModuleFormPage(module: DataCenterModule.expiry, id: 'item')),
    ));
    await _settle(tester);
    final remove = find.byKey(const Key('record-image-remove-0'));
    await tester.ensureVisible(remove);
    await _settle(tester);
    await tester.tap(remove);
    await _settle(tester);
    store.failReadKeys.add(StorageKeys.schedule);
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);
    await session.service.queue.drain();
    expect((await repo.find('item'))!.images, isEmpty);
    expect(store.disk['record-image-cleanup'], contains(image));
    expect(file.existsSync(), isTrue);
    store.failReadKeys.clear();
    final retry = RecordImageCleanup(session.service, container.read(recordImageStoreProvider));
    expect(await retry.finish(), isTrue);
    expect(store.disk.containsKey('record-image-cleanup'), isFalse);
    expect((await session.service.scheduleStore.loadState()).events.single.images.single, image);
    expect(file.readAsBytesSync(), base64Decode(_png1x1));
  });

  testWidgets('items-detail：显示到期依据与三张图，缺一张仍可读日期', (tester) async {
    final temp = Directory.systemTemp.createTempSync('cc-items-detail');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    final images = Directory(
      '${temp.path}${Platform.pathSeparator}record_images',
    )..createSync(recursive: true);
    for (final name in <String>['ri_valid_1.png', 'ri_valid_2.png']) {
      File('${images.path}${Platform.pathSeparator}$name')
          .writeAsBytesSync(base64Decode(_png1x1));
    }

    final store = FakeRawStore();
    store.seed(
      StorageKeys.main,
      jsonEncode(
        _mainEnvelope(
          items: <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'it_images',
              'name': '酸奶',
              'cat': 'c_food',
              'prod': '',
              'shelfVal': '',
              'shelfUnit': 'm',
              'openDate': '',
              'openVal': '',
              'openUnit': 'm',
              'directExpiry': '2026-12-30',
              'note': '',
              'demo': false,
              'createdAt': 0,
              'images': <String>[
                'ri_valid_1.png',
                'ri_missing.png',
                'ri_valid_2.png',
              ],
            },
          ],
        ),
      ),
    );
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: <Override>[
        storageSessionProvider.overrideWithValue(session),
        recordImageDirectoryProvider.overrideWithValue(() async => temp),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleDetailPage(
            module: DataCenterModule.expiry,
            id: 'it_images',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('图片附件（3 / 3 张）'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(find.text('到期日'), findsOneWidget);
    expect(find.text('2026-12-30'), findsWidgets);
    expect(find.text('图片附件（3 / 3 张）'), findsOneWidget);
    expect(find.byKey(const Key('record-image-missing')), findsOneWidget);
    expect(find.text('图片不可用'), findsOneWidget);
  });

  testWidgets('items-add：生产组与开封组分别保存并核对有效到期日', (tester) async {
    final store = FakeRawStore();
    store.seed(StorageKeys.main, jsonEncode(_mainEnvelope()));
    final session = await _buildSession(store);
    final container = ProviderContainer(
      overrides: <Override>[storageSessionProvider.overrideWithValue(session)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppTokens.light),
          home: const ModuleListPage(module: DataCenterModule.expiry),
        ),
      ),
    );
    await _settle(tester);

    final now = DateTime.now();
    final base = DateTime(now.year, now.month, 1);

    await tester.tap(find.byKey(const Key('dc-add')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-name')),
      '生产组物品',
    );
    await tester.tap(find.byKey(const Key('module-form-choice-dateMode')));
    await _settle(tester);
    await tester.tap(find.text('生产日期 + 保质期'));
    await _settle(tester);
    await _openDatePicker(tester, 'prod');
    await _confirmCalendarDay(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-shelfValue')),
      '2',
    );
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    await tester.tap(find.byKey(const Key('dc-add')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-name')),
      '开封组物品',
    );
    await tester.tap(find.byKey(const Key('module-form-choice-dateMode')));
    await _settle(tester);
    await tester.tap(find.text('开封日期 + 开封后期限'));
    await _settle(tester);
    await _openDatePicker(tester, 'openDate');
    await _confirmCalendarDay(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('module-form-input-openValue')),
      '3',
    );
    await tester.tap(find.byKey(const Key('dc-form-save')));
    await _settle(tester);

    final repo = container.read(expiryRepositoryProvider);
    final records = await repo.list();
    final produced = records.singleWhere((item) => item.name == '生产组物品');
    final opened = records.singleWhere((item) => item.name == '开封组物品');
    expect(produced.productionDate, _iso(base));
    expect(produced.shelfLifeValue, 2);
    expect(produced.shelfLifeUnit, 'm');
    expect(effectiveExpiryDate(produced), _iso(addMonths(base, 2)));
    expect(opened.openDate, _iso(base));
    expect(opened.openLifeValue, 3);
    expect(opened.openLifeUnit, 'm');
    expect(effectiveExpiryDate(opened), _iso(addMonths(base, 3)));
  });
}
