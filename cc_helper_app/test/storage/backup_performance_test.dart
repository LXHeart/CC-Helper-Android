import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../support/sample_image.dart';

import 'package:cc_helper_app/storage/file_raw_store.dart';
import 'package:cc_helper_app/storage/image_bundle.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

// 计时仅记录本机样本，断言只关注业务结果。RSS 包含测试进程本身。
Future<T> _measure<T>(String label, FutureOr<T> Function() task) async {
  var peak = ProcessInfo.currentRss;
  void sample() => peak = max(peak, ProcessInfo.currentRss);
  final timer = Timer.periodic(
    const Duration(milliseconds: 5),
    (_) => sample(),
  );
  final watch = Stopwatch()..start();
  try {
    return await task();
  } finally {
    watch.stop();
    timer.cancel();
    sample();
    debugPrintSynchronously(
      '$label us=${watch.elapsedMicroseconds} sampledPeakRSS=$peak',
    );
  }
}

void main() {
  late Directory root;
  late Directory images;
  late int decodes;
  ImageBundle bundle() => ImageBundle(
    Directory('${root.path}/chat_images'),
    () async => root,
    decoder: (text) {
      decodes++;
      return base64Decode(text);
    },
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cc_backup_measure_');
    images = await Directory('${root.path}/record_images').create();
    decodes = 0;
  });
  tearDown(() => root.delete(recursive: true));

  for (final count in [10, 50, 200]) {
    test('CC-0006 CC-0015 导出 $count 张图，恢复逐字节匹配且每个文件只解码一次', () async {
      final bytes = sampleImage('a', size: 65537);
      final random = Random(1);
      for (var i = 6; i < 64000; i++) {
        bytes[i] = random.nextInt(256);
      }
      for (var i = 0; i < count; i++) {
        bytes[6] = i;
        await File('${images.path}/ri_$i.jpg').writeAsBytes(bytes);
      }
      final data = {
        'items': [
          for (var i = 0; i <= count; i++)
            {
              'images': ['ri_${i % count}.jpg'],
            },
        ],
      };
      final backup = bundle();
      final text = await _measure('images=$count export', () async {
        expect(await backup.export(data), isEmpty);
        return backup.encode(data);
      });
      final restored = jsonDecode(text) as Map<String, dynamic>;
      expect((restored['imageFiles'] as Map).length, count);
      await bundle().restore(
        jsonDecode(text) as Map<String, dynamic>,
        commit: false,
      );
      expect(decodes, 0);
      expect(await images.list().length, count);
      final commit = bundle();
      await commit.restore(restored, commit: true);
      expect(decodes, count);
      debugPrintSynchronously(
        'images=$count jsonBytes=${text.length} decodes=0/$decodes',
      );
      String name(int i) => restored['items'][i]['images'].single as String;
      expect(name(count), name(0));
      for (var i = 0; i < count; i++) {
        bytes[6] = i;
        final fresh = File('${images.path}/${name(i)}');
        expect(
          listEquals(await fresh.readAsBytes(), bytes),
          isTrue,
          reason: 'image $i',
        );
      }
      await commit.rollback();
      expect(await images.list().length, count);
      expect(await File('${images.path}/ri_0.jpg').exists(), isTrue);
    });
  }

  test('CC-0015 预检拒绝错误字符、填充和非零尾位，不还原文件', () async {
    for (final value in ['', '@@==', 'YQ=', 'YR==', 'YWL=']) {
      final data = {
        'items': [
          {
            'images': ['ri_1.jpg'],
          },
        ],
        'imageFiles': {'ri_1.jpg': value},
      };
      await expectLater(
        bundle().restore(data, commit: false),
        throwsFormatException,
      );
    }
    expect(decodes, 0);
    expect(await images.list().isEmpty, isTrue);
  });

  for (final size in [1, 10, 50]) {
    test('CC-0065 $size MiB 历史信封分开计时并验证原文', () async {
      final store = FileRawStore(root);
      final length = size * 1024 * 1024;
      final raw = '{"history":"${'x' * (length - 14)}"}';
      final label = 'history=${size}MiB';
      expect(
        await _measure('$label write', () => store.write('data', raw)),
        isTrue,
      );
      expect(await store.fileFor('data').length(), length);
      final read = await _measure('$label read', () => store.read('data'));
      expect(read.value == raw, isTrue);
      final parsed = await _measure(
        '$label parse',
        () => jsonDecode(read.value as String),
      );
      expect(parsed['history'].length, length - 14);
    });
  }

  test('CC-0065 分块边界保留跨块代理对，非法 UTF-8 仍报读取错误', () async {
    final store = FileRawStore(root);
    final raw = '${'a' * (256 * 1024 - 1)}\u{1f604}中文';
    expect(await store.write('data', raw), isTrue);
    expect((await store.read('data')).value == raw, isTrue);
    await store.fileFor('data').writeAsBytes([0xff], mode: FileMode.append);
    expect((await store.read('data')).state, RawReadState.ioError);
  });
}
