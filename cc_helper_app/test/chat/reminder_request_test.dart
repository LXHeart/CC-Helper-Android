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
  test('口述数字带空格时本机和模型均保留提前量', () {
    const words = '提醒我 30 分钟以后吃饭，提前 10 分钟响铃';
    expect(ReminderRequest.mentionsAdvance(words), isTrue);
    final request = ReminderRequest.parse(words)!;
    expect(request.dueAt(now), DateTime(2026, 12, 29, 10, 31));
    expect(request.minutes, 10);
    expect(request.alarm, isTrue);
    expect(ReminderRequest.durationMinutes('30 分钟'), 30);
    expect(ReminderRequest.durationMinutes('30 分钟或十分钟'), isNull);
  });

  test('提醒方式后带提醒我，保留待办标题、截止时间和提前量', () {
    final start = DateTime(2027, 1, 1, 8, 23);
    for (final sample in {
      '帮我设置待办：早上十点起床，提前十分钟用闹钟提醒我。': true,
      '帮我设置待办 早上十点起床 提前十分钟用闹钟提醒我': true,
      '设置待办早上10点起床，用闹钟提醒我，提前10分钟': true,
      '设置待办早上十点起床，提前十分钟用通知栏提醒我': false,
    }.entries) {
      final task = ReminderRequest.parse(sample.key);
      expect(task?.title, '起床', reason: sample.key);
      expect(task!.schedule, isFalse);
      expect(task.dueAt(start), DateTime(2027, 1, 1, 10));
      expect(task.minutes, 10);
      expect(task.alarm, sample.value);
    }
  });

  test('同一句话提及待办和提前闹钟，方式和时间顺序可交换', () {
    for (final text in [
      '设置待办，今天下午四点领取物品，提前十分钟用闹钟',
      '帮我设个代办今天下午4点领取物品 用闹钟 提前10分钟',
      '今天下午四点提醒我领取物品，然后设置闹钟，提前十分钟',
      '我今天下午四点要领取物品，帮我设个闹钟，提前十分钟',
      '我今天下午四点要领取物品，提前十分钟用闹钟提醒',
      '帮我创建一条待办领取物品，今天下午四点，提前10分钟，设个闹钟',
    ]) {
      final task = ReminderRequest.parse(text);
      expect(task?.title, '领取物品', reason: text);
      expect(task?.dueAt(now), DateTime(2026, 12, 29, 16), reason: text);
      expect(task?.schedule, isFalse);
      expect(task?.alarm, isTrue);
      expect(task?.minutes, 10);
    }
  });
  test('否定、讨论、含糊或夹带其他操作时不猜测待办和闹钟', () {
    for (final text in [
      '怎么设置待办闹钟',
      '别给我设闹钟',
      '他说半小时后吃饭',
      '提前十分钟，不是提前一小时',
      '提醒我半小时后吃饭，提前十分钟，不是提前一小时',
      '设置待办需要什么权限',
      '设置待办的方法',
      '他说下午四点去领取物品',
      '别设置待办，提前十分钟用闹钟',
      '今天下午四点不用领取物品',
      '提醒我下午四点领取物品，别用闹钟',
      '设置待办早上十点起床，别用闹钟提醒我',
      '设置待办早上十点起床，提前十分钟用闹钟提醒我去开会',
      '今天下午四点去取快递或者五点开会',
      '设置待办领取物品然后记一笔午餐十元',
      '明天下午四点领取物品，提前十分钟或半小时',
    ]) {
      expect(ReminderRequest.draft(text), isNull, reason: text);
      expect(ReminderRequest.statement(text), isNull, reason: text);
    }
  });

  test('明确重设提前量才替换前一句单独提到的响铃时间', () {
    const text = '我今天下午四点要领取物品，想在三点五十响闹钟';
    expect(ReminderRequest.statement(text), isNull);
    final previous = ReminderRequest.statement(text, replaceAlarm: true)!;
    final current = previous.followUp('就是让你设置待办 然后待办设置闹钟 提前十分钟')!;
    expect(current.title, '领取物品');
    expect(current.dueAt(now), DateTime(2026, 12, 29, 16));
    expect(current.minutes, 10);
    expect(current.alarm, isTrue);
    expect(
      ReminderRequest.statement('我下午四点领取物品，五点还得开会', replaceAlarm: true),
      isNull,
    );
  });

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

  test('字幕识别出定时指令，所选整段模型仍须定稿并保留取消意图', () async {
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
      expect(calls, 1);
      // 完整录音识别为取消时也不能用润色改写意图。
      expect(polisher.callCount, 0);
      expect(sent, '不用了');
      ctrl.dispose();
    }
  });

  test('选择流式模型定稿时校正时间，不重跑识别或润色', () async {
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

  test('完整常用命令和短补充使用指定的整段模型定稿，只跳过润色', () async {
    for (final text in [
      '十分钟后提醒我关火',
      '帮我设置待办：早上十点起床，提前十分钟用闹钟提醒我。',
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
      expect(calls, 1, reason: text);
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
