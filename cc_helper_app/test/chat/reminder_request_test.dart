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
  test('定闹钟只匹配明确的创建指令，裸时刻先问时段', () {
    for (final text in [
      '帮我设个明早七点的闹钟',
      '明天早上七点叫醒我',
      '给我定个闹钟明早七点',
      '明早七点帮我设个闹钟',
    ]) {
      final request = ReminderRequest.parse(text)!;
      expect(request.alarm, isTrue, reason: text);
      expect(request.dueAt(now), DateTime(2026, 12, 30, 7));
    }
    expect(ReminderRequest.parse('定个十一点的闹钟')!.dueAt(now), isNull);
    for (final text in [
      '取消七点的闹钟',
      '明早七点的闹钟设好了吗',
      '不要定闹钟',
      '把闹钟改到十点',
      '睡前别叫醒我',
    ]) {
      expect(ReminderRequest.draft(text), isNull, reason: text);
    }
  });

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

  test('临近的裸时刻按今天预览，口头重述只保留事项和明确的时间', () {
    final start = DateTime(2026, 12, 29, 11, 4);
    for (final text in [
      '提醒我十一点半吃饭',
      '提醒我11点半吃饭',
      '我刚才不是说了吗 提醒我十一点半吃饭 那就是今天的十一点半 今天的早上十一点半',
      '我刚才不是说了吗？提醒我11点半吃饭，那就是今天的11点半，今天的早上11点半。',
      '我不是说了吗提醒我十一点半吃饭那就是今天的十一点半今天的早上十一点半',
    ]) {
      final request = ReminderRequest.parse(text)!;
      expect(request.title, '吃饭', reason: text);
      expect(
        request.dueAt(start),
        DateTime(2026, 12, 29, 11, 30),
        reason: text,
      );
      if (text.startsWith('我')) {
        expect(request.correction, isTrue);
        expect(request.day, '今天');
        expect(request.dueAt(DateTime(2026, 12, 29, 12))!.hour, 11);
      }
    }
    expect(ReminderRequest.parse('提醒我一点开会')!.dueAt(start)!.hour, 13);
    expect(ReminderRequest.parse('提醒我十二点吃饭')!.dueAt(start)!.hour, 12);
    expect(ReminderRequest.parse('提醒我明天十一点半吃饭')!.dueAt(start), isNull);
    expect(
      ReminderRequest.parse('提醒我今天十一点半吃饭')!.dueAt(DateTime(2026, 12, 29, 12)),
      isNull,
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
      '我刚才不是说了吗 不用提醒我十一点半吃饭',
      '提醒我十一点半吃饭那就是今天十一点半明天上午十一点半',
      '提醒我十一点半吃饭，今天十一点半开会',
      '提醒我十一点半吃饭 那就是今天的十一点半 不用了',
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
      // 完整录音识别为取消时也不能用润色改写意图。
      expect(polisher.callCount, 0);
      expect(sent, quick ? finalText : '不用了');
      ctrl.dispose();
    }
  });

  test('本机停录时只纠正定时命令里的时一点，不重跑识别或润色', () async {
    for (final sample in {
      '提醒我时一点半吃饭': '提醒我十一点半吃饭',
      '我刚才不是说了吗提醒我时一点半吃饭那就是今天的十一点半今天的早上十一点半':
          '我刚才不是说了吗提醒我十一点半吃饭那就是今天的十一点半今天的早上十一点半',
      '今天的早上十一点半': '今天的早上十一点半',
      '明天上午': '明天上午',
    }.entries) {
      final recorder = _CompletedRecorder(sample.key);
      final polisher = FakeVoicePolisher();
      String? sent;
      final ctrl = VoiceInputController(
        recorder: recorder,
        asrClient: FakeAsrClient(),
        canPolish: () => false,
        localPolisher: () => polisher,
        localRecognition: (_) async => fail('不应重复识别'),
      )..onRecognized = (s) => sent = s;
      await ctrl.press();
      await ctrl.release();
      expect(sent, sample.value);
      expect(polisher.callCount, 0);
      ctrl.dispose();
    }
    for (final text in [
      '这个计时一点都不准',
      '不要提醒我时一点半吃饭',
      '提醒我时一点半吃饭 不用了',
      '改成中午十二点或者下午三点',
    ]) {
      expect(ReminderRequest.voiceCommand(text), isNull, reason: text);
    }
  });

  test('相对时长、周几、早晚简称、时间后置、24小时制和跨日', () {
    final at = DateTime(2026, 12, 29, 23, 50);
    for (final entry in {
      '过十五分钟提醒我喝水': DateTime(2026, 12, 30, 0, 5),
      '提醒我半小时后喝水': DateTime(2026, 12, 30, 0, 20),
      '一个半小时后提醒我喝水': DateTime(2026, 12, 30, 1, 20),
      '提醒我明早七点喝水': DateTime(2026, 12, 30, 7),
      '明晚八点提醒我喝水': DateTime(2026, 12, 30, 20),
      '提醒我喝水，明天下午三点': DateTime(2026, 12, 30, 15),
      '下周一上午九点提醒我喝水': DateTime(2027, 1, 4, 9),
      '明天十八点三十分提醒我喝水': DateTime(2026, 12, 30, 18, 30),
      '提醒我明天晚上七点二十喝水': DateTime(2026, 12, 30, 19, 20),
    }.entries) {
      final r = ReminderRequest.parse(entry.key);
      expect(r?.title, '喝水', reason: entry.key);
      expect(r?.dueAt(at), entry.value, reason: entry.key);
    }
  });

  test('完整常用命令和短补充跳过二次识别，普通问题仍走原流程', () async {
    for (final text in [
      '十分钟后提醒我关火',
      '添加待办买菜',
      '帮我记一笔午餐十五元',
      '早餐十二元打车二十元',
      '今天有哪些待办',
      '今天星期几',
      '明天的日程',
      '改成十五元',
      '体重六十五公斤',
      '帮我记个笔记 带水杯',
      '确认',
      '取消',
    ]) {
      var calls = 0;
      final polish = FakeVoicePolisher();
      final voice = VoiceInputController(
        recorder: _CompletedRecorder(text),
        asrClient: FakeAsrClient(),
        canPolish: () => false,
        localPolisher: () => polish,
        localRecognition: (_) async {
          calls++;
          return text;
        },
      );
      await voice.press();
      await voice.release();
      expect(calls, 0, reason: text);
      expect(polish.callCount, 0, reason: text);
      voice.dispose();
    }
  });

  test('录音结束解码缺失并且整段重识别失败，不能发出中间句', () async {
    final recorder = _CompletedRecorder(null);
    final sent = <String>[];
    final voice = VoiceInputController(
      recorder: recorder,
      asrClient: FakeAsrClient(),
      localRecognition: (_) async => null,
    )..onRecognized = sent.add;
    await voice.press();
    recorder.emitTranscript!('明早八点提醒我出发');
    await voice.release();
    expect(sent, isEmpty);
    expect(voice.state.phase, VoiceInputPhase.failed);
    voice.dispose();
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
