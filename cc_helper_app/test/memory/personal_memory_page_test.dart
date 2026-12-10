import 'dart:convert';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/memory/personal_memory_page.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';

void main() {
  late FakeRawStore raw;
  late StorageService service;
  Future<void> initialize() async {
    raw = FakeRawStore();
    final queue = SerialWriteQueue();
    service = StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    );
    await service.load();
  }

  Future<void> open(WidgetTester tester, {bool dark = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(StorageSession(service)),
        ],
        child: MaterialApp(
          theme: buildTheme(dark ? AppTokens.dark : AppTokens.light),
          home: const PersonalMemoryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<PersonalMemory> saved() {
    final value = raw.disk[StorageKeys.personalMemory];
    if (value == null) return <PersonalMemory>[];
    final envelope = jsonDecode(value as String) as Map;
    return (envelope['items'] as List)
        .map((item) => PersonalMemory.decode(item)!)
        .toList();
  }

  testWidgets(
    'create locally, enable, edit, pause, cancel and confirm forgetting',
    (tester) async {
      await initialize();
      await open(tester);
      expect(find.text('还没有保存个人记忆'), findsOneWidget);
      await tester.tap(find.byKey(const Key('memory-add')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        false,
      );
      await tester.enterText(find.byKey(const Key('memory-title')), '鞋码');
      await tester.enterText(find.byKey(const Key('memory-content')), '42 码');
      await tester.tap(find.byKey(const Key('memory-save')));
      await tester.pumpAndSettle();
      expect(find.text('42 码'), findsOneWidget);
      expect(saved().where((item) => item.enabled).toList(), isEmpty);
      expect(find.textContaining('来源：你手动保存'), findsOneWidget);
      // 方向 C：开关行走 SettingsRow + Switch（不再用 SwitchListTile）。
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(
        (saved().where((item) => item.enabled).toList()).single.content,
        '42 码',
      );
      await tester.ensureVisible(find.text('编辑'));
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('memory-content')), '43 码');
      await tester.tap(find.byKey(const Key('memory-save')));
      await tester.pumpAndSettle();
      expect(
        (saved().where((item) => item.enabled).toList()).single.content,
        '43 码',
      );
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(saved().where((item) => item.enabled).toList(), isEmpty);
      await tester.ensureVisible(find.text('忘记'));
      await tester.tap(find.text('忘记'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(saved(), hasLength(1));
      await tester.tap(find.text('忘记'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('忘记这条记忆'));
      await tester.pumpAndSettle();
      expect(saved(), isEmpty);
      expect(find.text('还没有保存个人记忆'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bad storage displays retry and disables creation without erasing anything',
    (tester) async {
      await initialize();
      raw.seed(StorageKeys.personalMemory, 'broken json');
      await open(tester);
      expect(find.text('个人记忆读取失败，已有内容未被覆盖。'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('memory-add')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(raw.disk[StorageKeys.personalMemory], 'broken json');
      expect(find.text('还没有保存个人记忆'), findsNothing);
    },
  );

  testWidgets(
    'failed save keeps editor and input; existing data remains unchanged',
    (tester) async {
      await initialize();
      await open(tester);
      raw.failWriteKeys.add(StorageKeys.personalMemory);
      await tester.tap(find.byKey(const Key('memory-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('memory-title')), '鞋码');
      await tester.enterText(find.byKey(const Key('memory-content')), '42 码');
      await tester.tap(find.byKey(const Key('memory-save')));
      await tester.pumpAndSettle();
      expect(find.text('这次没有保存成功，请重试。'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('memory-content')))
            .controller!
            .text,
        '42 码',
      );
      expect(raw.has(StorageKeys.personalMemory), isFalse);
    },
  );

  testWidgets(
    'dark mode long text and keyboard editor stay usable at phone width',
    (tester) async {
      await initialize();
      raw.seed(
        StorageKeys.personalMemory,
        jsonEncode(<String, Object>{
          'version': 1,
          'updatedAt': 0,
          'items': <Object>[
            PersonalMemory(
              id: 'long',
              title: '出行时的饮食偏好',
              content: '偏爱清淡口味。' * 30,
              createdAt: 0,
              updatedAt: 0,
            ).toJson(),
          ],
        }),
      );
      await open(tester, dark: true);
      await tester.scrollUntilVisible(find.text('编辑'), 180);
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('memory-save')), findsOneWidget);
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
    },
  );

  testWidgets(
    'P1-2: propose a preference, confirm it, then generate the weekly summary',
    (tester) async {
      await initialize();
      await open(tester);
      expect(find.text('还没有偏好。点右上角「新增偏好」，写下一条希望以后不用重复说的事。'), findsOneWidget);
      expect(find.text('还没有本周摘要。点右上角「生成本周摘要」，在本地汇总一次。'), findsOneWidget);

      await tester.tap(find.byKey(const Key('preference-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('preference-title')),
        '不吃辣',
      );
      await tester.enterText(
        find.byKey(const Key('preference-content')),
        '做菜和点餐都不放辣椒',
      );
      await tester.tap(find.byKey(const Key('preference-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('不吃辣'), findsOneWidget);
      expect(find.textContaining('状态：待确认'), findsOneWidget);
      // 待确认时没有「用于 AI 对话」开关。
      expect(find.text('确认生效'), findsOneWidget);

      await tester.tap(find.text('确认生效'));
      await tester.pumpAndSettle();
      expect(find.textContaining('状态：已生效'), findsOneWidget);
      expect(find.textContaining('生效于'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('weekly-generate')),
        180,
      );
      await tester.tap(find.byKey(const Key('weekly-generate')));
      await tester.pumpAndSettle();
      expect(find.textContaining('新增待办 0 项 · 完成 0 项'), findsOneWidget);
      expect(find.textContaining('记账 0 笔'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
