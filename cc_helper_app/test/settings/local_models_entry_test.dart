import 'dart:async';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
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
  final bgeInstall = find.descendant(
    of: find.widgetWithText(ListTile, '语义查找 · BGE-small-zh-v1.5'),
    matching: find.text('安装'),
  );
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
    await tester.tap(find.text('模型管理'));
    await tester.pumpAndSettle();
    final entry = find.text('本地模型');
    expect(entry.hitTestable(), findsOneWidget);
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
    await tester.tap(find.text('确认删除'));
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
    expect(find.text('按关键词查找'), findsOneWidget);
    expect(find.text('关键词和语义查找'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('本地模型'), findsOneWidget);
  });

  testWidgets('停用和删除会解除该模型的全部分配，再启用不恢复，保留其他模型', (tester) async {
    final models = {'bge': true, 'vl': true, 'asr': true, 'zipformer': true};
    await open(tester, const SettingsPage.overview(), (call) async {
      if (call.method == 'status') return Map.of(models);
      if (call.method == 'delete') {
        models[(call.arguments as Map)['key'] as String] = false;
      }
      return null;
    });
    final c = ProviderScope.containerOf(
      tester.element(find.text('本地模型')),
      listen: false,
    );
    await c
        .read(modelPoolProvider.notifier)
        .save(
          const ModelPoolConfig(
            assignments: {
              AiCapability.semantic: 'local::bge',
              AiCapability.vision: 'local::vl',
              AiCapability.text: 'local::vl',
              AiCapability.captions: 'local::zipformer',
            },
          ),
        );
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      if (i == 0) {
        expect(find.textContaining('将解除这些分配：记忆语义检索'), findsOneWidget);
        expect(
          c.read(modelPoolProvider).localFor(AiCapability.semantic),
          'bge',
        );
        await tester.tap(find.text('确认停用'));
        await tester.pumpAndSettle();
      }
      expect(c.read(modelPoolProvider).localFor(AiCapability.semantic), isNull);
      expect(c.read(modelPoolProvider).localFor(AiCapability.vision), 'vl');
    }
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, '对话和看图 · Qwen3-VL-2B'),
        matching: find.text('删除'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('文字对话、图片理解'), findsOneWidget);
    expect(models['vl'], isTrue);
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    c.invalidate(modelPoolProvider);
    expect(c.read(modelPoolProvider).assignments, {
      AiCapability.captions: 'local::zipformer',
    });
  });

  testWidgets('CC-0126 待校验模型损坏时只修复该模型，通过后可启用', (tester) async {
    final verify = Completer<Object?>();
    final writes = <String>[];
    final models = {'bge': false, 'pending_bge': true, 'vl': true, 'asr': true};
    await open(tester, const SettingsPage.overview(), (call) async {
      if (call.method == 'status') return Map.of(models);
      if (call.method == 'verify') return verify.future;
      if (call.method == 'install' || call.method == 'delete') {
        final key = (call.arguments as Map)['key'] as String;
        writes.add('${call.method}-$key');
        models.remove('invalid_$key');
        models[key] = call.method == 'install';
      }
      return null;
    });
    expect(find.text('待校验'), findsOneWidget);
    expect(bgeInstall, findsNothing);
    models.remove('pending_bge');
    models['invalid_bge'] = true;
    verify.complete(Map.of(models));
    await tester.pumpAndSettle();
    expect(find.textContaining('文件损坏，待修复'), findsOneWidget);
    expect(find.textContaining('安装推荐组合'), findsNothing);
    await tester.tap(find.text('修复'));
    await tester.pumpAndSettle();
    expect(writes, ['install-bge']);
    expect(find.textContaining('已安装'), findsNWidgets(3));
    expect(find.byType(Switch), findsNWidgets(3));
  });

  testWidgets('CC-0126 手动重新校验绕过缓存，损坏时仍可删除', (tester) async {
    var force = false;
    final models = {'bge': true, 'vl': true, 'asr': true};
    await open(tester, const SettingsPage.overview(), (call) async {
      if (call.method == 'status') return Map.of(models);
      if (call.method == 'verify') {
        force = (call.arguments as Map)['force'] == true;
        models['bge'] = false;
        models['invalid_bge'] = true;
        return Map.of(models);
      }
      if (call.method == 'delete') {
        expect((call.arguments as Map)['key'], 'bge');
        models.remove('invalid_bge');
      }
      return null;
    });
    final recheck = find.text('重新校验模型文件');
    await tester.ensureVisible(recheck);
    await tester.pumpAndSettle();
    await tester.tap(recheck);
    await tester.pumpAndSettle();
    expect(force, isTrue);
    final remove = find.text('删除损坏的模型');
    await tester.ensureVisible(remove);
    await tester.pumpAndSettle();
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    expect(models, {'bge': false, 'vl': true, 'asr': true});
    expect(find.textContaining('未安装'), findsOneWidget);
  });

  for (final action in ['暂停 0%', '停止']) {
    testWidgets('CC-0139 $action 后回读下载状态，忽略旧请求的迟到错误', (tester) async {
      final pending = Completer<Object?>();
      final calls = <String>[];
      await open(tester, const SettingsPage.overview(), (call) async {
        calls.add(call.method);
        if (call.method == 'status') {
          return {'bge': false, 'vl': true, 'asr': true};
        }
        if (call.method == 'install') return pending.future;
        return null;
      });
      await tester.tap(bgeInstall);
      await tester.pump();
      await tester.ensureVisible(find.text(action));
      await tester.pump();
      await tester.tap(find.text(action));
      await tester.pump();
      pending.completeError(PlatformException(code: 'cancelled'));
      await tester.pumpAndSettle();
      expect(calls, ['status', 'install', 'cancel', 'status']);
      expect(find.textContaining('下载已暂停'), findsOneWidget);
      expect(find.textContaining('本次操作已停止'), findsNothing);
      expect(bgeInstall, findsOneWidget);
    });
  }

  testWidgets('CC-0140 下载后依次校验和加载，只有下载能暂停', (tester) async {
    final pending = Completer<Object?>();
    var installed = false;
    int? ticket;
    await open(tester, const SettingsPage.overview(), (call) async {
      if (call.method == 'status') {
        return {'bge': installed, 'vl': true, 'asr': true};
      }
      if (call.method == 'install') {
        ticket = (call.arguments as Map)['ticket'] as int;
        return pending.future;
      }
      return null;
    });
    await tester.tap(bgeInstall);
    await tester.pump();
    Future<void> phase(String stage, int value) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          MethodCall('phase', [ticket!, stage, value]),
        ),
        (_) {},
      );
      await tester.pump(const Duration(seconds: 1));
    }

    await phase('download', 78);
    expect(find.text('暂停 78%'), findsOneWidget);
    await phase('digest', 0);
    expect(find.text('正在校验文件摘要…'), findsOneWidget);
    expect(find.textContaining('暂停 '), findsNothing);
    expect(find.text('停止'), findsNothing);
    await phase('load', 100);
    expect(find.text('正在加载模型并自检…'), findsOneWidget);
    expect(find.text('停止'), findsNothing);
    expect(find.textContaining('暂停 '), findsNothing);
    installed = true;
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('模型文件校验通过。'), findsOneWidget);
    expect(find.text('删除'), findsNWidgets(3));
  });

  testWidgets('CC-0139 暂停恰逢安装完成时以回读的模型状态为准', (tester) async {
    final pending = Completer<Object?>();
    var installed = false;
    await open(tester, const SettingsPage.overview(), (call) async {
      if (call.method == 'status') {
        return {'bge': installed, 'vl': true, 'asr': true};
      }
      if (call.method == 'install') return pending.future;
      return null;
    });
    await tester.tap(bgeInstall);
    await tester.pump();
    installed = true;
    await tester.tap(find.text('暂停 0%'));
    await tester.pump();
    pending.completeError(PlatformException(code: 'cancelled'));
    await tester.pumpAndSettle();
    expect(find.text('模型文件校验通过。'), findsOneWidget);
    expect(find.textContaining('下载已暂停'), findsNothing);
    expect(find.text('删除'), findsNWidgets(3));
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
    await tester.tap(find.text('确认删除'));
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
    expect(find.textContaining('此设备不支持所选模型'), findsOneWidget);
    await tester.tap(find.text('重新检查'));
    await tester.pumpAndSettle();
    expect(find.textContaining('未安装'), findsNWidgets(2));
    expect(find.text('重新检查'), findsNothing);
  });
}
