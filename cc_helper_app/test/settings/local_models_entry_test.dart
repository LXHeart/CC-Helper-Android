import 'dart:async';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/memory/personal_memory_page.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

void main() {
  const channel = MethodChannel('cc/local_models');
  Future<void> open(
    WidgetTester tester,
    SettingsPage page,
    Future<Object?> Function(MethodCall) handler, {
    bool dark = false,
  }) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    setDB(null);
    SharedPreferences.setMockInitialValues({});
    final store = FakeRawStore();
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: store,
        queue: queue,
        todoStore: TodoStore(rawStore: store, queue: queue),
      ),
    );
    await session.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
        child: MaterialApp(
          theme: buildTheme(dark ? AppTokens.dark : AppTokens.light),
          home: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final entry = find.text('本地模型');
    expect(entry.hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(entry).dy,
      greaterThan(tester.getTopLeft(find.text('AI 服务')).dy),
    );
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('本地模型'), findsOneWidget);
    expect(find.text('运行模式'), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.textContaining('BGE'), findsOneWidget);
    expect(find.textContaining('Qwen3'), findsNWidgets(2));
  }

  testWidgets('设置首页无需云端密钥，先查状态，手动安装和删除后更新操作', (tester) async {
    final calls = <String>[];
    final models = {'bge': false, 'vl': true};
    await open(tester, const SettingsPage.overview(), (call) async {
      calls.add(call.method);
      if (call.method == 'status') return models;
      if (call.method == 'install' || call.method == 'delete') {
        models[(call.arguments as Map)['key'] as String] =
            call.method == 'install';
      }
      return null;
    });
    expect(calls, ['status']);
    expect(find.textContaining('已安装'), findsOneWidget);
    await tester.tap(find.text('安装').first);
    await tester.pumpAndSettle();
    expect(models['bge'], isTrue);
    expect(find.text('删除'), findsNWidgets(2));
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(models, {'bge': true, 'vl': false});
    expect(calls, ['status', 'install', 'status', 'delete', 'status']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final navigator = Navigator.of(tester.element(find.text('本地模型')));
    unawaited(
      navigator.push<void>(
        MaterialPageRoute(builder: (_) => const LocalAssistantEntry()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('模型'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '模型')).selected,
      isTrue,
    );
    for (final name in ['找记忆', '办事情', '识别体验', '模型']) {
      final label = find.text(name);
      final color = tester.widget<Text>(label).style!.color!;
      final theme = Theme.of(tester.element(label)).chipTheme;
      final background = name == '模型'
          ? theme.selectedColor!
          : theme.backgroundColor!;
      final a = color.computeLuminance() + 0.05;
      final b = background.computeLuminance() + 0.05;
      expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5), reason: name);
    }
    await tester.tap(find.text('办事情'));
    await tester.pumpAndSettle();
    final query = find.text('今天到期的待办');
    expect(
      tester.widget<Text>(query).style!.color,
      Theme.of(tester.element(query)).colorScheme.onSurface,
    );
    await tester.tap(find.text('找记忆'));
    await tester.pumpAndSettle();
    expect(find.text('关键词和语义查找'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('本地模型'), findsOneWidget);
  });

  testWidgets('组合安装复用现有模型，删除旧权重后其他模型保持可用', (tester) async {
    final writes = <String>[];
    final models = {'bge': true, 'vl': false, 'asr': false, 'legacy': true};
    await open(tester, const SettingsPage.overview(), (call) async {
      if (call.method == 'status') return Map.of(models);
      if (call.method == 'install' || call.method == 'delete') {
        final key = (call.arguments as Map)['key'] as String;
        writes.add('${call.method}-$key');
        models[key] = call.method == 'install';
      }
      return null;
    });
    final bundle = find.textContaining('安装推荐组合');
    await tester.ensureVisible(bundle);
    await tester.pumpAndSettle();
    await tester.tap(bundle);
    await tester.pumpAndSettle();
    expect(writes, ['install-vl', 'install-asr']);
    expect(bundle, findsNothing);
    final legacy = find.text('清理旧版文字模型');
    await tester.ensureVisible(legacy);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, '清理旧版文字模型'),
        matching: find.text('删除'),
      ),
    );
    await tester.pumpAndSettle();
    expect(writes.last, 'delete-legacy');
    expect(models, {'bge': true, 'vl': true, 'asr': true, 'legacy': false});
  });

  testWidgets('完整设置页区分读取中、加载失败和未安装，可重新检查', (tester) async {
    final pending = Completer<Object?>();
    var checks = 0;
    await open(tester, const SettingsPage(), (call) async {
      if (call.method != 'status') return null;
      if (++checks == 1) return pending.future;
      return {'bge': false, 'vl': false};
    }, dark: true);
    expect(find.text('正在检查模型状态…'), findsOneWidget);
    expect(find.textContaining('未提供本机推理'), findsNothing);
    pending.completeError(PlatformException(code: 'abi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ARM64'), findsOneWidget);
    await tester.tap(find.text('重新检查'));
    await tester.pumpAndSettle();
    expect(find.textContaining('未安装'), findsNWidgets(2));
    expect(find.text('重新检查'), findsNothing);
  });
}
