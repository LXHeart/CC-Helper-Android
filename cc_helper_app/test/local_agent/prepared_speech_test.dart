import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cc_helper_app/local_agent/speech.dart';
import 'package:flutter_test/flutter_test.dart';

SpeechWorker _decoder(SendPort events) => (path, ready) async {
  final input = ReceivePort();
  try {
    events.send(path);
    ready.send(input.sendPort);
    final audio = await input.first;
    if (audio == null) return '';
    if (path == 'broken') throw const FormatException();
    return (audio as Uint8List).join(',');
  } finally {
    input.close();
    events.send('released');
  }
};

void main() {
  late ReceivePort messages;
  late StreamIterator<dynamic> events;
  late SpeechWorker worker;
  setUp(() {
    messages = ReceivePort();
    events = StreamIterator(messages);
    worker = _decoder(messages.sendPort);
    addTearDown(messages.close);
    addTearDown(events.cancel);
  });

  Future<void> expectEvent(String value) async {
    expect(await events.moveNext(), isTrue);
    expect(events.current, value);
  }

  test('松手前加载，松手后只接收一次完整音频', () async {
    final prepared = PreparedSpeech(Future.value('loaded'), worker: worker);
    addTearDown(prepared.cancel);
    await expectEvent('loaded');
    final wav = Uint8List.fromList([1, 5, 9]);
    expect(await prepared.recognize(wav), '1,5,9');
    await expectLater(prepared.recognize(wav), throwsStateError);
    await expectEvent('released');
  });

  test('先松手也会等到加载完毕，解码失败不二次加载', () async {
    final path = Completer<String>();
    final prepared = PreparedSpeech(path.future, worker: worker);
    addTearDown(prepared.cancel);
    final result = prepared.recognize(Uint8List(1));
    path.complete('broken');
    expect(await result, '');
    await expectEvent('broken');
    await expectEvent('released');
  });

  test('取消不送录音并释放模型，后续可独立加载', () async {
    final first = PreparedSpeech(Future.value('first'), worker: worker);
    await expectEvent('first');
    first.cancel();
    first.cancel();
    await expectEvent('released');
    await expectLater(first.recognize(Uint8List(1)), throwsStateError);
    final next = PreparedSpeech(Future.value('next'), worker: worker);
    expect(await next.recognize(Uint8List.fromList([2])), '2');
    await expectEvent('next');
    await expectEvent('released');
  });

  test('松手后取消，加载迟到不重试、不解码', () async {
    final path = Completer<String>();
    final prepared = PreparedSpeech(path.future, worker: worker);
    final result = prepared.recognize(Uint8List(1));
    prepared.cancel();
    path.complete('cancelled');
    expect(await result, '');
    await prepared.released;
    final next = PreparedSpeech(Future.value('next'), worker: worker);
    await expectEvent('next');
    next.cancel();
    await next.released;
    await expectEvent('released');
  });

  test('目录校验被中断时允许走原来的整段识别', () async {
    final job = PreparedSpeech(
      Future.error(const FormatException()),
      worker: worker,
    );
    expect(await job.recognize(Uint8List(1)), isNull);
  });
}
