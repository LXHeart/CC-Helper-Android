import 'dart:async';
import 'dart:io';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final timer = Stopwatch()..start();
  void report(Object message) =>
      debugPrint('CC_TEST ${timer.elapsed.inSeconds}s $message');
  final ledger = InMemoryLedgerRepository();
  final c = ProviderContainer(
    overrides: [
      settingsPrefsProvider.overrideWith(
        (ref) async => MemorySettingsPrefs({
          kModelPoolPref: ModelPoolConfig(
            preferences: {
              for (final cap in AiCapability.values) cap: AiMode.local,
            },
          ).encode(),
        }),
      ),
      chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
      toolServicesProvider.overrideWithValue(
        ToolServices(
          ledger: ledger,
          expiry: InMemoryExpiryRepository(),
          todo: InMemoryTodoRepository(),
          weight: InMemoryWeightRepository(),
          kit: const TransitionalKitService(),
        ),
      ),
    ],
  );
  final runtime = c.read(localRuntimeProvider);
  try {
    report(await c.read(activeModelsProvider.future));
    final chat = c.read(chatControllerProvider.notifier);
    List<ChatEntry> entries() => c.read(chatControllerProvider).entries;
    Future<void> send(
      String text, [
      List<ChatAttachment> attachments = const [],
    ]) async {
      chat.send(text, attachments: attachments);
      for (var i = 0; i < 1200; i++) {
        final last = entries().last;
        if (!entries().any(
          (e) =>
              e.status == ChatStatus.queued || e.status == ChatStatus.streaming,
        )) {
          report('${last.status} ${last.text} ${last.reason ?? ""}');
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      throw TimeoutException('turn');
    }

    await send('法国的首都是哪里？只回答城市名。');
    await send('它在哪个国家？只回答国名。');
    final image = img.encodeJpg(
      img.Image(width: 256, height: 256)..clear(img.ColorRgb8(0, 0, 255)),
    );
    final f = await File('${Directory.systemTemp.path}/sample.jpg')
        .writeAsBytes(image);
    await send('这张图片是什么颜色？只回答颜色。', [
      ChatAttachment(
        kind: 'image',
        name: 'sample.jpg',
        bytes: image.length,
        width: 256,
        height: 256,
        path: f.path,
      ),
    ]);
    final encoder = await runtime.encoder();
    report('embedding ${(await encoder('露营')).length}');
    final file = File('/data/user/0/com.cchelper.app.localbench/bill.wav');
    if (await file.exists()) {
      final transcript = await runtime.recognize(await file.readAsBytes());
      report('synthetic $transcript');
      await chat.sendVoice(
        VoiceSubmission(
          duration: const Duration(seconds: 6),
          result: Future.value(VoiceSubmissionResult.success(transcript)),
        ),
      );
      report('voice ${entries().last.text}');
    } else {
      await send('早餐12元午餐35元打车28元');
    }
    report('before ${(await ledger.list()).length}');
    final id = entries().last.id;
    await chat.chooseLocal(id, '确认执行');
    await chat.chooseLocal(id, '确认执行');
    report('after ${(await ledger.list()).map((e) => e.amountCents)}');
    chat.send('请写一个很长的故事');
    await Future<void>.delayed(const Duration(seconds: 2));
    final stop = entries().lastWhere((e) => e.role == ChatRole.user).id;
    chat.abandon(stop);
    await Future<void>.delayed(const Duration(seconds: 1));
    report('cancel ${entries().last.status}');
    await send('二加二是多少？只回答数字。');
    final receipt = File(
      '/data/user/0/com.cchelper.app.localbench/receipt.jpg',
    );
    if (await receipt.exists()) {
      await send('帮我记一下这笔账。', [
        ChatAttachment(
          kind: 'image',
          name: 'receipt.jpg',
          bytes: await receipt.length(),
          width: 640,
          height: 452,
          path: receipt.path,
        ),
      ]);
      final receiptId = entries().last.id;
      report('preview ${entries().last.text.replaceAll("\n", " ")}');
      await chat.chooseLocal(receiptId, '取消');
      report('afterCancel ${(await ledger.list()).length}');
    }
    await send('这个月花了多少钱？');
    await send('和上个月相比呢？');
    report('storage ${await runtime.storage()}');
    if (const bool.fromEnvironment('CC_LOCAL_SOAK')) {
      for (var i = 0; i < 10; i++) {
        await send('只回复一个数字，${i + 1}加一等于多少？');
        report('round ${i + 1} rss ${ProcessInfo.currentRss}');
      }
      report('idle start');
      await Future<void>.delayed(const Duration(seconds: 35));
      report('idle rss ${ProcessInfo.currentRss}');
      await send('只回答一个数字，三加四等于几？');
      final status = await runtime.status();
      report('ready ${status['vl']} bills ${(await ledger.list()).length}');
    }
    report('done');
  } catch (e) {
    report('failed ${e.runtimeType}');
  } finally {
    await runtime.release();
    c.dispose();
  }
}
