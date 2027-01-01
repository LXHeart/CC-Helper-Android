import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/bootstrap.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/voice_submission.dart';
import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/local_agent/runtime.dart';
import 'package:cc_helper_app/notify/reminder_engine.dart';
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void report(String message) => debugPrint('CC_REMINDER $message');

class _Runtime extends LocalRuntime {
  int calls = 0;
  @override
  Future<String> generate(
    String prompt,
    List<Uint8List> images,
    void Function(String) onText,
  ) async {
    calls++;
    final clock = Stopwatch()..start();
    var started = false;
    final raw = await super.generate(prompt, images, (piece) {
      if (!started) report('firstMs=${clock.elapsedMilliseconds}');
      started = true;
      onText(piece);
    });
    return raw;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  if (!Directory.systemTemp.path.contains('/com.cchelper.app.actioncheck/')) {
    report('wrong-package');
    return;
  }
  final runtime = _Runtime();
  try {
    final boot = await bootstrapStorage();
    final session = boot.session;
    final todo = PersistedTodoRepository(session: session);
    if ((await todo.list()).isNotEmpty) throw StateError('non-empty');
    if (const bool.fromEnvironment('CC_REMINDER_SAVE')) {
      await installReminderEngine(session: session);
    }
    final blocked =
        await managedAlarmError(channel: 'alarm', mode: 'offset') != null;
    report('blocked=$blocked');
    var failed = 0;
    final now = DateTime.now();
    final morning = DateTime(now.year, now.month, now.day + 1, 8, 23);
    String day(int offset) => DateTime(
      morning.year,
      morning.month,
      morning.day + offset,
    ).toIso8601String().substring(0, 10);
    const wake = '帮我设置待办：早上十点起床，提前十分钟用闹钟提醒我。';
    final pool = const ModelPoolConfig(
      assignments: {AiCapability.intent: 'local::vl'},
    ).withAiReminders(true);
    Future<void> scenario(
      String id,
      List<String> inputs, {
      bool save = false,
    }) async {
      final c = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
          localRuntimeProvider.overrideWithValue(runtime),
          briefingClockProvider.overrideWithValue(() => morning),
          settingsPrefsProvider.overrideWith(
            (_) async => MemorySettingsPrefs({kModelPoolPref: pool.encode()}),
          ),
        ],
      );
      try {
        await c.read(settingsPrefsProvider.future);
        if (!(await c.read(activeModelsProvider.future)).contains('vl')) {
          throw StateError('model');
        }
        final chat = c.read(chatControllerProvider.notifier);
        List<ChatEntry> entries() => c.read(chatControllerProvider).entries;
        for (var i = 0; i < inputs.length; i++) {
          final timer = Stopwatch()..start();
          final calls = runtime.calls;
          if (id == 'voice') {
            await chat.sendVoice(
              VoiceSubmission(
                duration: const Duration(seconds: 10),
                result: Future.value(VoiceSubmissionResult.success(inputs[i])),
              ),
            );
          } else {
            chat.send(inputs[i]);
          }
          do {
            await Future<void>.delayed(const Duration(milliseconds: 80));
            if (timer.elapsed.inSeconds > 75) throw TimeoutException('turn');
          } while (entries().any(
            (e) =>
                e.status == ChatStatus.queued ||
                e.status == ChatStatus.streaming,
          ));
          final cards = entries().where((e) => e.card?.confirm != null);
          final count = runtime.calls - calls;
          final card = cards.length == 1 ? cards.single.card!.confirm : null;
          final last = entries().last;
          final action = last.localAnswer;
          final none =
              cards.isEmpty && action?.actions.containsKey('确认执行') != true;
          final question = last.text.contains('上午还是下午') && none;
          bool preview(
            String title,
            int offset,
            String due,
            String at, {
            bool quiet = false,
          }) =>
              card != null &&
              card.question.contains('「$title」') &&
              card.scope.contains('${day(offset)} $due') &&
              card.scope.contains('${day(offset)} $at') &&
              card.scope.contains(quiet ? '静默通知' : '闹钟');
          final matched = switch (id) {
            'negative' || 'quote' => none && count == 0,
            'denied' =>
              i == 0
                  ? none && last.card?.summary == '闹钟未保存'
                  : preview('起床', 0, '10:00', '09:50', quiet: true),
            'voice' => preview('起床', 0, '10:00', '09:50'),
            'relative' =>
              i == 0
                  ? preview('起床', 0, '10:00', '09:50')
                  : preview('起床', 0, '10:30', '10:20'),
            'period' => i == 0 ? question : preview('起床', 1, '10:00', '09:50'),
            'fixed' =>
              i == 0 && question
                  ? last.text.contains('提醒时间')
                  : preview(
                      '取快递',
                      1,
                      inputs[i].startsWith('推迟') ? '15:30' : '15:00',
                      '14:40',
                    ),
            'other' => preview('送书', 2, '08:00', '07:00'),
            'alarm' =>
              action?.actions.containsKey('确认执行') == true &&
                  action!.text.contains('独立闹钟 · ${day(1)} 07:30'),
            _ => false,
          };
          if (id == 'fixed' && i == 0 && question) inputs.insert(1, '下午');
          final pass =
              matched && (count == 1 || {'negative', 'quote'}.contains(id));
          if (!pass) failed++;
          report(
            '$id.$i ms=${timer.elapsedMilliseconds} calls=$count pass=$pass cards=${cards.length} question=$question',
          );
          if ((await todo.list()).isNotEmpty) throw StateError('early-write');
          if (save && !blocked && pass && card != null) {
            final token = card.confirmationId;
            final ok = await Future.wait([
              chat.confirmAndRun(token),
              chat.confirmAndRun(token),
            ]);
            await Future<void>.delayed(const Duration(seconds: 2));
            final saved = (await PersistedTodoRepository(
              session: (await bootstrapStorage()).session,
            ).list()).single;
            final receipt = await kTodoAlarmChannel.invokeMethod<String>(
              'lastScheduleResult',
            );
            if (!ok.first ||
                ok.last ||
                saved.title != '起床' ||
                saved.dueDate != day(0) ||
                saved.dueTime != '10:00' ||
                saved.reminder?['offset'] != '10m' ||
                saved.reminder?['channel'] != 'alarm' ||
                receipt != 'exact') {
              throw StateError('save');
            }
            report('doubleConfirm=pass saved=1 receipt=exact');
          }
        }
      } finally {
        c.dispose();
      }
    }

    if (blocked) {
      await scenario('denied', [wake, '改用通知']);
    } else if (const bool.fromEnvironment('CC_REMINDER_SAVE')) {
      await scenario('voice', [wake], save: true);
    } else {
      await scenario('relative', ['十点起床这事给我记到待办里，早上，提前十分钟响铃', '推迟半小时，闹钟照旧']);
      await scenario('period', ['十点起床，帮我加到明天的待办', '上午，提前十分钟用闹钟']);
      await scenario('fixed', ['明天下午三点取快递，记个待办，两点四十用闹钟提醒我', '推迟半小时，闹钟照旧']);
      await scenario('other', ['待办里添一条，后天早上八点送书，提前一小时响铃']);
      await scenario('negative', ['别帮我设置明天早上十点起床的待办']);
      await scenario('quote', ['他说要设置早上十点起床的待办']);
      await scenario('alarm', ['明天早上七点半设个闹钟']);
      await scenario('voice', [wake]);
    }
    report('done failed=$failed');
  } on Object catch (e, stack) {
    report('failed ${e.runtimeType} ${stack.toString().split("\n").first}');
  } finally {
    await runtime.release();
  }
}
