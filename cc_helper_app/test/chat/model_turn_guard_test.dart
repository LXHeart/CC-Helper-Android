import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';

import 'package:cc_helper_app/agent/notes_egress.dart';
import 'package:cc_helper_app/chat/notes_egress_prefs.dart';

import 'notes_sentinel_test.dart' as fixtures;
import '../support/fake_secure_secret_store.dart';

class _RevokingStore extends FakeSecureSecretStore {
  _RevokingStore(this.consent);
  final NotesEgressConsentStore consent;
  bool readStarted = false;

  @override
  Future<String?> read(String key) async {
    readStarted = true;
    await consent.resetAll();
    return 'synthetic';
  }
}

ModelPoolConfig pool(String host, String route) => ModelPoolConfig(
  providers: [
    for (final id in ['a', 'b'])
      PoolProvider(
        id: id,
        name: id,
        baseUrl: '$host/$id',
        protocol: AiProtocol.chatCompletions,
        models: const [
          PoolModel(
            id: 'model',
            features: {ModelFeature.text, ModelFeature.tools},
          ),
        ],
      ),
  ],
  assignments: {for (final cap in AiCapability.values) cap: '$route::model'},
);
void main() {
  for (final prompt in [
    '不要走云',
    '别把资料传到云上',
    '仅在手机本地处理',
    '不要使用在线模型',
    'do not use the cloud',
    '切勿将文件传输至服务器',
    '禁止使用第三方服务处理',
    '不要发送给任何人',
    'The file stays on device only',
  ]) {
    test('限制外发指令 $prompt', () => expect(refusesCloud(prompt), isTrue));
  }
  for (final waiting in [true, false]) {
    test(waiting ? '等待说明卡时改配服务，旧说明卡失效' : '等待读取密钥时撤销笔记许可，发送前停止', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final host = 'http://127.0.0.1:${server.port}';
      final prefs = MemorySettingsPrefs({
        kModelPoolPref: pool(host, 'a').encode(),
      });
      final consent = PrefsNotesEgressConsentStore(prefs);
      final secrets = _RevokingStore(consent);
      final session = await fixtures.buildSession(MemoryRawStore());
      final c = ProviderContainer(
        overrides: [
          notesEgressStoreProvider.overrideWith((_) async => consent),
          settingsPrefsProvider.overrideWith((_) async => prefs),
          activeModelsProvider.overrideWith((_) async => <String>{}),
          secureSecretStoreProvider.overrideWithValue(secrets),
          storageSessionProvider.overrideWithValue(session),
        ],
      );
      addTearDown(c.dispose);
      var sent = false;
      server.listen((r) async {
        sent = true;
        await r.response.close();
      });
      await c.read(settingsPrefsProvider.future);
      final controller = c.read(chatControllerProvider.notifier);
      final notes = c.read(toolServicesProvider).notesCommands!;
      expect(
        (await notes.add(title: null, body: fixtures.kSentinelJ1)).ok,
        isTrue,
      );
      controller.send('根据我的笔记回答：我下次体检是哪天？');
      await fixtures.settle();
      final action = c
          .read(chatControllerProvider)
          .entries
          .last
          .card!
          .actions
          .firstWhere((a) => a.id == 'notes_egress_allow');
      if (waiting) {
        expect(
          await c.read(modelPoolProvider.notifier).save(pool(host, 'b')),
          isTrue,
        );
      }
      controller.onCardAction(action);
      await fixtures.settle();
      expect(await consent.explainedCount(), 0);
      expect(secrets.readStarted, !waiting);
      expect(sent, isFalse);
      final state = c.read(chatControllerProvider);
      expect(state.processing, isFalse);
      expect(
        state.entries.any(
          (e) => (e.reason ?? e.text).contains(waiting ? '已停止' : '许可已重置'),
        ),
        isTrue,
      );
    });
  }

  for (final notes in [false, true]) {
    for (final retry in [true, false]) {
      test('笔记=$notes 切换模型时的${retry ? "重试" : "工具续轮"}实际去向', () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final host = 'http://127.0.0.1:${server.port}';
        final prefs = MemorySettingsPrefs({
          kModelPoolPref: pool(host, 'a').encode(),
        });
        final secrets = FakeSecureSecretStore({
          for (final id in ['a', 'b']) '$kModelPoolSecretPrefix$id': 'mock',
        });
        final session = await fixtures.buildSession(MemoryRawStore());
        final consent = PrefsNotesEgressConsentStore(prefs);
        final c = ProviderContainer(
          overrides: [
            notesEgressStoreProvider.overrideWith((_) async => consent),
            settingsPrefsProvider.overrideWith((_) async => prefs),
            activeModelsProvider.overrideWith((_) async => <String>{}),
            secureSecretStoreProvider.overrideWithValue(secrets),
            storageSessionProvider.overrideWithValue(session),
          ],
        );
        addTearDown(c.dispose);
        await c.read(settingsPrefsProvider.future);
        final received = <String>[];
        final marker = <bool>[];
        Future<void> switchModel() async {
          expect(
            await c.read(modelPoolProvider.notifier).save(pool(host, 'b')),
            isTrue,
          );
        }

        server.listen((r) async {
          marker.add((await utf8.decoder.bind(r).join()).contains('SENJ1'));
          received.add(r.uri.pathSegments.first);
          if (received.length == 1 && retry) {
            r.response.statusCode = 500;
          } else {
            if (received.length == 1) await switchModel();
            r.response.headers.contentType = ContentType(
              'text',
              'event-stream',
            );
            r.response.add(
              received.length == 1
                  ? fixtures.sseToolCall('c1', 'notes.query', {
                      'keyword': '充电器',
                    })
                  : fixtures.sseText('ok'),
            );
          }
          await r.response.close();
        });
        final controller = c.read(chatControllerProvider.notifier);
        if (notes) {
          final commands = c.read(toolServicesProvider).notesCommands!;
          expect(
            (await commands.add(title: null, body: fixtures.kSentinelJ1)).ok,
            isTrue,
          );
          controller.send('根据我的笔记回答：我下次体检是哪天？');
          await fixtures.settle();
          expect(
            c
                .read(chatControllerProvider)
                .entries
                .any(
                  (entry) =>
                      entry.card?.actions.any(
                        (action) => action.id == 'notes_egress_allow',
                      ) ==
                      true,
                ),
            isTrue,
          );
          controller.onCardAction(
            c.read(chatControllerProvider).entries.last.card!.actions.first,
          );
        } else {
          controller.send('使用工具找一下充电器');
        }
        for (var i = 0; i < 200; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          final state = c.read(chatControllerProvider);
          if (retry &&
              state.entries.any((e) => e.status == ChatStatus.failed) &&
              received.length == 1 &&
              c.read(modelPoolProvider).providerFor(AiCapability.text)?.id ==
                  'a') {
            await switchModel();
            controller.retry(fixtures.userEntryIdOf(state));
          }
          if (received.isNotEmpty &&
              c.read(modelPoolProvider).providerFor(AiCapability.text)?.id ==
                  'b' &&
              !state.processing) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            break;
          }
        }
        expect(received, ['a']);
        expect(marker, [notes]);
        expect(
          c
              .read(chatControllerProvider)
              .entries
              .any((e) => (e.reason ?? e.text).contains('已停止')),
          isTrue,
        );
        expect(await consent.explainedCount(), notes ? 1 : 0);
        expect(
          await consent.isExplained(
            NotesEgressEndpoint(
              providerId: 'b',
              baseUrl: '$host/b',
              model: 'model',
            ).fingerprint,
          ),
          isFalse,
        );
      });
    }
  }
  for (final sample in [
    ('文' * 300, false),
    ('文' * 301, false),
    ('文' * 701, true),
    ('请不要用云端', true),
    ('字' * 2000, false),
  ]) {
    test('完整发送，字数=${sample.$1.length} VL=${sample.$2}', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final host = 'http://127.0.0.1:${server.port}';
      final prefs = MemorySettingsPrefs({
        kModelPoolPref: pool(host, 'a').encode(),
      });
      final secrets = FakeSecureSecretStore({
        '${kModelPoolSecretPrefix}a': 'mock',
      });
      final session = await fixtures.buildSession(MemoryRawStore());
      final c = ProviderContainer(
        overrides: [
          settingsPrefsProvider.overrideWith((_) async => prefs),
          activeModelsProvider.overrideWith(
            (_) async => <String>{if (sample.$2) 'vl'},
          ),
          secureSecretStoreProvider.overrideWithValue(secrets),
          storageSessionProvider.overrideWithValue(session),
        ],
      );
      addTearDown(c.dispose);
      await c.read(settingsPrefsProvider.future);
      await c.read(activeModelsProvider.future);
      final bodies = <Map<String, dynamic>>[];
      server.listen((r) async {
        bodies.add(
          jsonDecode(await utf8.decoder.bind(r).join()) as Map<String, dynamic>,
        );
        r.response.headers.contentType = ContentType('text', 'event-stream');
        r.response.add(fixtures.sseText('ok'));
        await r.response.close();
      });
      c.read(chatControllerProvider.notifier).send(sample.$1);
      await fixtures.settle();
      if (sample.$1 == '请不要用云端') {
        expect(
          c.read(chatControllerProvider).entries.last.text,
          contains('没有发送'),
        );
        expect(bodies, isEmpty);
        return;
      }
      for (var i = 0; i < 200 && bodies.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bodies.length, 1);
      final users = (bodies.single['messages'] as List)
          .where((m) => m['role'] == 'user')
          .toList();
      expect(users.single['content'], sample.$1);
    });
  }
}
