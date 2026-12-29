import 'package:cc_helper_app/ai/voice_recorder.dart';
import 'package:cc_helper_app/chat/reminder_request.dart';
import 'package:cc_helper_app/chat/voice_input.dart';
import 'package:flutter_test/flutter_test.dart';

import 'voice_fakes.dart';

class _CompletedRecorder extends FakeVoiceRecorder
    implements FinalizedTranscription {
  _CompletedRecorder(this.finalTranscript);
  @override
  final String? finalTranscript;
}

void main() {
  final now = DateTime(2026, 12, 29, 10, 1);
  test('没说日期时建议最近一次，明确指定今天则保留原日期供过期检查', () {
    for (final text in [
      '你提醒我早上十点半吃饭',
      '你提醒我早上10:30吃饭',
      '请提醒我上午10点30分吃饭。',
      '帮我添加一个待办，10:30 吃饭',
    ]) {
      final task = ReminderRequest.parse(text)!;
      expect(task.title, '吃饭');
      expect(task.dueAt(now), DateTime(2026, 12, 29, 10, 30));
    }
    for (final word in ['待办', '代办']) {
      final task = ReminderRequest.parse('我是让你帮我添加一个$word 早上十点钟吃饭')!;
      expect(task.correction, isTrue);
      expect(task.title, '吃饭');
      expect(task.dueAt(now), DateTime(2026, 12, 30, 10));
    }
    expect(
      ReminderRequest.parse('今天早上十点提醒我吃饭')!.dueAt(now),
      DateTime(2026, 12, 29, 10),
    );
    expect(
      ReminderRequest.parse('提醒我明天晚上十二点关灯')!.dueAt(now),
      DateTime(2026, 12, 31),
    );
  });

  test('时段不明确或不合法时不猜，不将询问、否定和复合指令拆成一条待办', () {
    for (final text in ['提醒我十点吃饭', '提醒我25:80吃饭', '早上一点提醒我吃饭']) {
      expect(ReminderRequest.parse(text)!.dueAt(now), isNull);
    }
    for (final text in [
      '不要提醒我早上十点吃饭',
      '提醒我早上十点吃饭吗？',
      '今天有哪些待办',
      '提醒我明天早上十点半',
      '我说过提醒我早上十点吃饭',
      '提醒我早上十点吃饭 然后下午三点开会',
      '提醒我早上十点吃饭 不用了',
      '如果明天下雨提醒我早上十点出门',
    ]) {
      expect(ReminderRequest.parse(text), isNull, reason: text);
    }
  });

  test('只对停录后确认完整的定时指令跳过再次识别及润色', () async {
    for (final finalText in ['你提醒我早上十点半吃饭', null, '你提醒我早上十点半吃饭 不用了']) {
      final recorder = _CompletedRecorder(finalText);
      final polisher = FakeVoicePolisher();
      var calls = 0;
      String? sent;
      final ctrl = VoiceInputController(
        recorder: recorder,
        asrClient: FakeAsrClient(),
        canPolish: () => false,
        localPolisher: () => polisher,
        localRecognition: (audio) async {
          calls++;
          return '不用了';
        },
      )..onRecognized = (s) => sent = s;
      await ctrl.press();
      recorder.emitTranscript!('你提醒我早上十点半吃饭');
      await ctrl.release();
      final quick = finalText == '你提醒我早上十点半吃饭';
      expect(calls, quick ? 0 : 1);
      expect(polisher.callCount, quick ? 0 : 1);
      expect(sent, quick ? finalText : '不用了');
      ctrl.dispose();
    }
  });

  test('云端语音仍按配置识别，确认时间不交给润色模型改写', () async {
    final asr = FakeAsrClient(text: '我是让你帮我添加一个代办，早上十点钟吃饭。');
    final polish = FakeVoicePolisher();
    String? sent;
    final ctrl = VoiceInputController(
      recorder: _CompletedRecorder('提醒我早上十点半吃饭'),
      asrClient: asr,
      useCloud: () => true,
      polisher: polish,
    )..onRecognized = (s) => sent = s;
    await ctrl.press();
    await ctrl.release();
    expect(sent, '我是让你帮我添加一个代办 早上十点钟吃饭');
    expect(asr.callCount, 1);
    expect(polish.callCount, 0);
    ctrl.dispose();
  });
}
