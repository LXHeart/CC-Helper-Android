import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:cc_helper_app/records/record_image_store.dart';
import 'package:cc_helper_app/records/record_images.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/sample_image.dart';

void main() {
  testWidgets('CC-0283/0284 窄屏移除热区、预览按钮及焦点恢复', (tester) async {
    const names = ['ri_first.jpg', 'ri_second.png'];
    final directory = Directory.systemTemp.createTempSync('cc-image-controls');
    addTearDown(() => directory.deleteSync(recursive: true));
    final files = Directory('${directory.path}/record_images')..createSync();
    for (final name in names) {
      File('${files.path}/$name').writeAsBytesSync(sampleImage(name));
    }
    const damaged = 'ri_damaged.jpg';
    File('${files.path}/$damaged').writeAsStringSync('not an image');
    const missing = 'ri_missing.jpg';
    final images = ValueNotifier([...names, damaged]);
    addTearDown(images.dispose);
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(270, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recordImageDirectoryProvider.overrideWithValue(() async => directory),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: images,
              builder: (context, value, child) => RecordImagePicker(
                images: value,
                onChanged: (next) => images.value = next,
                onAdd: () async {},
              ),
            ),
          ),
        ),
      ),
    );

    Future<void> waitFor(Finder finder) async {
      for (var i = 0; finder.evaluate().isEmpty && i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(finder, findsOneWidget);
    }

    final first = find.bySemanticsLabel('预览第 1 张图片');
    final second = find.bySemanticsLabel('预览第 2 张图片');
    final unavailable = find.bySemanticsLabel('第 3 张图片不可用');
    await waitFor(first);
    await waitFor(second);
    await waitFor(unavailable);
    expect(
      tester
          .getSemantics(unavailable)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isFalse,
    );
    for (final (name, preview) in [(names[0], first), (names[1], second)]) {
      final data = tester.getSemantics(preview).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      final thumb = find.byKey(ValueKey('record-image-$name'));
      final focus = Focus.of(
        tester.element(
          find.descendant(of: thumb, matching: find.byType(RawImage)),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byTooltip('关闭图片预览'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭图片预览'));
      await tester.pumpAndSettle();
      expect(focus.hasPrimaryFocus, isTrue);
    }
    final thumb = find.byKey(const ValueKey('record-image-ri_first.jpg'));
    final remove = find.byKey(const ValueKey('record-image-remove-0'));
    expect(tester.getSize(remove), const Size(44, 44));
    await tester.tapAt(
      tester.getRect(thumb).bottomLeft + const Offset(10, -10),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('关闭图片预览'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭图片预览'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getRect(remove).bottomLeft + const Offset(2, -2));
    await tester.pumpAndSettle();
    expect(images.value, [names[1], damaged]);

    images.value = [...names, missing];
    await tester.pump();
    await waitFor(unavailable);
    expect(
      tester
          .getSemantics(unavailable)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isFalse,
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
