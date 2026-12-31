import 'dart:io';

import 'package:cc_helper_app/bootstrap.dart';
import 'package:cc_helper_app/notify/notification_service.dart';
import 'package:cc_helper_app/startup_timing.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('冷启动只记录阶段和耗时', () async {
    final logs = <String>[];
    final old = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message?.startsWith('[startup]') == true) logs.add(message!);
      old(message, wrapWidth: wrapWidth);
    };
    addTearDown(() => debugPrint = old);
    final timing = StartupTiming();
    final tmp = await Directory.systemTemp.createTemp('boot');
    addTearDown(() => tmp.delete(recursive: true));
    SharedPreferences.setMockInitialValues({});
    await timing.time(
      'storage',
      () =>
          bootstrapStorage(timing: timing, documentsDirectory: () async => tmp),
    );
    await timing.time('theme', () => bootstrapTheme());
    for (final phase in [
      'directory',
      'storage',
      'snapshotRollback',
      'clearRollback',
      'theme',
    ]) {
      expect(logs.any((line) => line.contains(phase)), isTrue, reason: phase);
    }
    expect(
      logs,
      everyElement(matches(RegExp(r'^\[startup\] [a-zA-Z]+ \d+ms$'))),
    );
  });
  testWidgets('首帧先展示，三秒后通知迟到只交给每个目标一次', (tester) async {
    final inbox = NotificationInbox.instance..reset();
    var calls = 0;
    final logs = <String>[];
    final old = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message?.startsWith('[startup]') == true) logs.add(message!);
      old(message, wrapWidth: wrapWidth);
    };
    addTearDown(() => debugPrint = old);
    final timing = StartupTiming();
    var started = false;
    timing.afterFirstFrame(() async {
      expect(find.text('首页'), findsOneWidget);
      await Future<void>.delayed(const Duration(seconds: 3));
      calls++;
      inbox.push(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: 'sensitive',
        ),
      );
      return true;
    }, () => started = true);
    await tester.pumpWidget(const Text('首页', textDirection: TextDirection.ltr));
    expect(started, isTrue);
    expect(logs.last, contains('firstFrame'));
    await tester.pump(const Duration(seconds: 3));
    debugPrint = old;
    expect(calls, 1);
    for (final phase in ['notificationTimeout', 'notificationReady']) {
      expect(logs.any((line) => line.contains(phase)), isTrue, reason: phase);
    }
    expect(
      logs,
      everyElement(matches(RegExp(r'^\[startup\] [a-zA-Z]+ \d+ms$'))),
    );
  });
  test('冷启动点击只向两个目标各回放一次', () async {
    final counters = <NotificationTarget, int>{};
    final inbox = NotificationInbox.instance..reset();
    inbox.push(
      const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: 'sensitive',
      ),
    );
    for (var i = 0; i < 2; i++) {
      for (final target in NotificationTarget.values) {
        final sub = inbox
            .responsesFor(target)
            .listen((_) => counters[target] = (counters[target] ?? 0) + 1);
        await Future<void>.delayed(Duration.zero);
        await sub.cancel();
      }
    }
    expect(counters, {
      for (final target in NotificationTarget.values) target: 1,
    });
  });
}
