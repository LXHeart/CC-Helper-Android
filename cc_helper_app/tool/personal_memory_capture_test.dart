// Manual component capture, not device acceptance:
// flutter test --no-pub tool/personal_memory_capture_test.dart
// Override the local CJK font using --dart-define=CAPTURE_FONT=/path/to/font.ttf.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/today/today_page.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:cc_helper_app/memory/personal_memory_page.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    const fontPath = String.fromEnvironment(
      'CAPTURE_FONT',
      defaultValue: '/System/Library/Fonts/Hiragino Sans GB.ttc',
    );
    final bytes = File(fontPath).readAsBytesSync();
    for (final family in ['Inter', 'Roboto', 'PingFang SC', 'Ahem']) {
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
    const iconPath = String.fromEnvironment(
      'CAPTURE_ICONS',
      defaultValue: '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    final icons = File(iconPath).readAsBytesSync();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(Future.value(ByteData.sublistView(icons)))).load();
  });
  for (final page in ['personal-memory', 'today']) {
    for (final dark in [false, true]) {
      testWidgets('$page ${dark ? 'dark' : 'light'} component capture', (
        tester,
      ) async {
        final raw = MemoryRawStore();
        final timestamp = DateTime(2026, 12, 5, 18).millisecondsSinceEpoch;
        await raw.write(
          StorageKeys.personalMemory,
          jsonEncode(<String, Object>{
            'version': 1,
            'updatedAt': timestamp,
            'items': <Object>[
              PersonalMemory(
                id: 'sample-shoes',
                title: '鞋码',
                content: '42 码，选鞋时希望留一点脚趾活动空间。',
                enabled: true,
                createdAt: timestamp,
                updatedAt: timestamp,
              ).toJson(),
              PersonalMemory(
                id: 'sample-food',
                title: '饮食偏好',
                content: '口味清淡，少放辣椒。',
                createdAt: timestamp,
                updatedAt: timestamp,
              ).toJson(),
            ],
          }),
        );
        final queue = SerialWriteQueue();
        final service = StorageService(
          rawStore: raw,
          todoStore: TodoStore(rawStore: raw, queue: queue),
          queue: queue,
        );
        await service.load();
        final session = StorageSession(service);
        if (page == 'today') {
          final date = DateTime.now();
          await PersistedTodoRepository(session: session).add(
            TodoRecord(
              id: '',
              title: '领取快递',
              dueDate: todayIso(date),
              dueTime: '18:30',
            ),
          );
          await PersistedExpiryRepository(session: session).add(
            ExpiryRecord(
              id: '',
              name: '鲜牛奶',
              categoryId: '',
              categoryName: '',
              directExpiryDate: formatIsoDate(addDays(date, 3)),
            ),
          );
          await service.habitsStore.mutate(
            (habits, checkins) => (
              habits: <Habit>[
                Habit(
                  id: 'sample-reading',
                  name: '阅读 20 分钟',
                  createdAtLocalDay: todayIso(date),
                ),
              ],
              checkins: checkins,
            ),
          );
        }
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final theme = buildTheme(dark ? AppTokens.dark : AppTokens.light);
        // Flutter tests normally select Ahem before the app's fallback stack.
        // Replace only that font selection; retain production sizes and tokens.
        final captureTheme = theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
          primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'Inter'),
          listTileTheme: theme.listTileTheme.copyWith(
            titleTextStyle:
                (theme.listTileTheme.titleTextStyle ??
                        theme.textTheme.titleMedium!)
                    .copyWith(fontFamily: 'Inter'),
            subtitleTextStyle:
                (theme.listTileTheme.subtitleTextStyle ??
                        theme.textTheme.bodyMedium!)
                    .copyWith(fontFamily: 'Inter'),
          ),
          textButtonTheme: TextButtonThemeData(
            style: theme.textButtonTheme.style!.copyWith(
              textStyle: WidgetStateProperty.resolveWith(
                (states) => theme.textButtonTheme.style!.textStyle!
                    .resolve(states)!
                    .copyWith(fontFamily: 'Inter'),
              ),
            ),
          ),
        );
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [storageSessionProvider.overrideWithValue(session)],
            child: RepaintBoundary(
              key: boundaryKey,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: captureTheme,
                home: page == 'today'
                    ? const TodayPage()
                    : const PersonalMemoryPage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final rendered = await boundary.toImage(pixelRatio: 1);
          final bytes = await rendered.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final dir = Directory(
            '../docs/development/reports/2026-12-05-personal-agent-evidence',
          );
          await dir.create(recursive: true);
          await File('${dir.path}/$page-${dark ? 'dark' : 'light'}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          rendered.dispose();
        });
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
