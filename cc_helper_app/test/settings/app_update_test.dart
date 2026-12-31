import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:cc_helper_app/settings/app_update.dart';
import 'package:cc_helper_app/settings/app_update_rows.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final String _hash = 'a' * 64;

Map<String, dynamic> _latest() => {
  'tag_name': 'v0.2.1+100',
  'prerelease': false,
  'draft': false,
  'body': '修复提醒',
  'assets': [
    {'name': 'other.apk'},
    {
      'name': 'CC-Android.apk',
      'size': 3,
      'state': 'uploaded',
      'digest': 'sha256:$_hash',
    },
  ],
};

class _GitHub implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;
  String content = 'apk';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.uri.host == 'api.github.com') {
      return ResponseBody.fromString(
        jsonEncode(_latest()),
        status,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return ResponseBody.fromString(content, 200);
  }

  @override
  void close({bool force = false}) {}
}

class _Updates extends AppUpdates {
  final download = Completer<void>();
  final verify = Completer<void>();
  final installStarted = Completer<void>();
  int checks = 0;
  int installs = 0;

  @override
  Future<String> installedVersion() async => '0.0.0001-alpha+20';

  @override
  Future<AndroidRelease?> check(String current) async {
    checks++;
    return AndroidRelease.newerThan(_latest(), 99);
  }

  @override
  Future<void> prepare(
    AndroidRelease release,
    void Function(int) progress, {
    void Function(UpdateStage)? onStage,
  }) async {
    onStage?.call(UpdateStage.cache);
    if (installs == 0) {
      onStage?.call(UpdateStage.download);
      progress(40);
      await download.future;
    }
    onStage?.call(UpdateStage.verify);
    await verify.future;
    onStage?.call(UpdateStage.install);
    await installStarted.future;
  }

  @override
  Future<String> install(AndroidRelease release) async =>
      ++installs == 1 ? 'permission' : 'installer';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('按实际构建号比较，拒绝预览版、缺包与错误标签', () {
    expect(AndroidRelease.newerThan(_latest(), 99)?.version, '0.2.1+100');
    expect(AndroidRelease.newerThan(_latest(), 100), isNull);
    expect(AndroidRelease.newerThan(_latest(), 101), isNull);
    for (final item in [
      _latest()..['prerelease'] = true,
      _latest()..['draft'] = true,
      _latest()..['assets'] = [],
      _latest()..['tag_name'] = 'v0.2.1',
      _latest()..['tag_name'] = '../v0.2.1+101',
    ]) {
      expect(() => AndroidRelease.newerThan(item, 99), throwsFormatException);
    }
  });

  test('alpha 标签按序号递增内部版本码，并且只选择通用包', () {
    final data = _latest()..['tag_name'] = 'v0.0.0002-alpha';
    final assets = data['assets'] as List;
    assets.add({
      'name': 'CC-Android-arm64-v8a.apk',
      'state': 'uploaded',
      'size': 2,
      'digest': 'sha256:${'b' * 64}',
    });

    final release = AndroidRelease.newerThan(data, 20, abi: Abi.androidArm64);
    expect(release?.version, '0.0.0002-alpha');
    expect(release?.versionCode, 21);
    expect(release?.apk, 'CC-Android.apk');
    expect(AndroidRelease.newerThan(data, 21), isNull);

    data['tag_name'] = 'v0.0.0000-alpha';
    expect(() => AndroidRelease.newerThan(data, 19), throwsFormatException);
  });

  test('各架构优先下载匹配的包，缺失或未就绪时仅回退通用包', () {
    final data = _latest();
    final assets = data['assets'] as List;
    final hash = 'b' * 64;
    const builds = {
      Abi.androidArm64: 'arm64-v8a',
      Abi.androidArm: 'armeabi-v7a',
      Abi.androidX64: 'x86_64',
    };
    for (final arch in builds.values) {
      assets.add({
        'name': 'CC-Android-$arch.apk',
        'state': 'uploaded',
        'size': 2,
        'digest': 'sha256:$hash',
      });
    }
    AndroidRelease select(Abi abi) =>
        AndroidRelease.newerThan(data, 99, abi: abi)!;
    for (final entry in builds.entries) {
      final release = select(entry.key);
      expect(release.apk, 'CC-Android-${entry.value}.apk');
      expect(release.size, 2);
      expect(release.sha256, hash);
    }
    expect(select(Abi.androidRiscv64).apk, 'CC-Android.apk');
    assets.last.remove('digest');
    expect(select(Abi.androidX64).sha256, _hash);
    assets.removeAt(1);
    expect(() => select(Abi.androidX64), throwsFormatException);
  });

  test('无发布与限流分别提示，安装包只从固定仓库下载并在每次安装前校验', () async {
    final github = _GitHub();
    final cache = await Directory.systemTemp.createTemp('cc_update');
    final updates = AppUpdates(
      client: Dio()..httpClientAdapter = github,
      cache: () async => cache,
    );
    addTearDown(updates.dispose);
    addTearDown(() => cache.delete(recursive: true));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('cc_helper/app_update');
    final checks = <MethodCall>[];
    var valid = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      checks.add(call);
      return valid;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    for (final (status, text) in [(404, '暂未发布'), (403, '限制'), (429, '限制')]) {
      github.status = status;
      await expectLater(
        updates.check('0.2.1+99'),
        throwsA(
          isA<FormatException>().having((e) => e.message, '提示', contains(text)),
        ),
      );
    }
    github.status = 200;
    final release = (await updates.check('0.2.1+99'))!;
    expect(
      github.requests.last.uri.toString(),
      'https://api.github.com/repos/LXHeart/CC-Helper-Android/releases/latest',
    );
    github.content = 'a';
    await expectLater(updates.prepare(release, (_) {}), throwsFormatException);
    expect(checks, isEmpty);
    github.content = 'apk';
    final stages = <UpdateStage>[];
    await updates.prepare(release, (_) {}, onStage: stages.add);
    expect(stages, UpdateStage.values);
    expect(
      github.requests.last.uri.toString(),
      'https://github.com/LXHeart/CC-Helper-Android/releases/download/v0.2.1%2B100/CC-Android.apk',
    );
    expect(checks.single.method, 'verify');
    expect(checks.single.arguments, {
      'sha256': _hash,
      'version': '0.2.1',
      'versionCode': 100,
    });
    final calls = github.requests.length;
    valid = false;
    stages.clear();
    await expectLater(
      updates.prepare(release, (_) {}, onStage: stages.add),
      throwsFormatException,
    );
    expect(stages, [UpdateStage.cache, UpdateStage.verify]);
    expect(github.requests.length, calls);
    expect(checks.length, 2);
    expect(Directory('${cache.path}/updates').listSync(), isEmpty);

    valid = true;
    final upper = AndroidRelease.newerThan(
      _latest()..['tag_name'] = 'V0.0.0008-alpha',
      26,
    )!;
    await updates.prepare(upper, (_) {});
    expect(
      github.requests.last.uri.path,
      endsWith('/V0.0.0008-alpha/CC-Android.apk'),
    );
    expect(checks.last.arguments, {
      'sha256': _hash,
      'version': '0.0.0008-alpha',
      'versionCode': 27,
    });
    await Directory('${cache.path}/updates').delete(recursive: true);
    final data = _latest();
    (data['assets'] as List).last['name'] = 'CC-Android-arm64-v8a.apk';
    final arm = AndroidRelease.newerThan(data, 99, abi: Abi.androidArm64)!;
    await updates.prepare(arm, (_) {});
    expect(github.requests.last.uri.pathSegments.last, arm.apk);
  });

  test('CC-0141 单个旧包删除失败保留记录，其他旧包仍回收，新包仍下载校验', () async {
    final github = _GitHub();
    final cache = await Directory.systemTemp.createTemp('cc_update');
    addTearDown(() => cache.delete(recursive: true));
    final dir = await Directory('${cache.path}/updates').create();
    final old = await File('${dir.path}/locked.apk').writeAsString('old');
    final stale = await File('${dir.path}/stale.apk').writeAsString('stale');
    final updates = AppUpdates(
      client: Dio()..httpClientAdapter = github,
      cache: () async => cache,
      removeOld: (file) async {
        if (file.path == old.path) throw const FileSystemException();
        await file.delete();
      },
    );
    addTearDown(updates.dispose);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('cc_helper/app_update');
    final checks = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      checks.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await updates.prepare(AndroidRelease.newerThan(_latest(), 99)!, (_) {});
    expect(updates.cleanupFailures, {'locked.apk'});
    expect(await old.exists(), isTrue);
    expect(await stale.exists(), isFalse);
    expect(await File('${dir.path}/$_hash.apk').readAsString(), 'apk');
    expect(github.requests, hasLength(1));
    expect(checks.single.method, 'verify');
  });

  for (final cancel in [true, false]) {
    testWidgets(cancel ? '取消后即使下载完成也不安装' : '手动检查、下载、授权返回与系统确认', (tester) async {
      final updates = _Updates();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AppUpdateRows(updates: updates)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('V0.0.0001-alpha'), findsOneWidget);
      expect(updates.checks, 0);
      await tester.tap(find.text('检查更新'));
      await tester.pumpAndSettle();
      expect(find.textContaining('CC V0.2.1+100'), findsOneWidget);
      expect(find.textContaining('修复提醒'), findsOneWidget);
      await tester.tap(find.text('立即更新'));
      await tester.pumpAndSettle();
      expect(find.text('正在下载 40%'), findsOneWidget);
      if (cancel) await tester.tap(find.text('取消'));
      updates.download.complete();
      await tester.pumpAndSettle();
      if (!cancel) {
        expect(find.text('正在校验安装包…'), findsOneWidget);
        expect(find.text('取消'), findsNothing);
      }
      updates.verify.complete();
      await tester.pumpAndSettle();
      if (!cancel) expect(find.text('正在等待系统安装…'), findsOneWidget);
      updates.installStarted.complete();
      await tester.pumpAndSettle();
      if (cancel) {
        expect(find.textContaining('下载已取消'), findsOneWidget);
        expect(updates.installs, 0);
      } else {
        expect(find.textContaining('允许 CC 安装'), findsOneWidget);
        await tester.tap(find.text('继续安装'));
        await tester.pumpAndSettle();
        expect(find.textContaining('系统安装界面'), findsOneWidget);
        expect(updates.installs, 2);
      }
    });
  }
}
