import 'dart:io';
import 'dart:typed_data';

import 'package:cc_helper_app/local_agent/runtime.dart';
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final runtime = LocalRuntime();
  final timer = Stopwatch()..start();
  void report(Object message) =>
      debugPrint('CC_TEST ${timer.elapsed.inSeconds}s $message');
  report(await runtime.status());
  try {
    final speech = await File(
      '/data/user/0/com.cchelper.app.localbench/sample.wav',
    ).readAsBytes();
    report(await runtime.recognize(speech));
  } catch (e) {
    report(e.runtimeType);
  }
  try {
    final encoder = await runtime.encoder();
    report((await encoder('露营')).length);
    for (final visual in [false, true]) {
      var count = 0;
      final prompt = visual ? '<__media__>图片是什么颜色？只回答颜色。' : '中国的首都是哪里？只回答城市名。';
      final images = <Uint8List>[
        if (visual)
          img.encodeJpg(
            img.Image(width: 256, height: 256)..clear(img.ColorRgb8(255, 0, 0)),
          ),
      ];
      report(
        await runtime.generate(
          '<|im_start|>user\n$prompt<|im_end|>\n<|im_start|>assistant\n',
          images,
          (_) => count++,
        ),
      );
      report(count);
    }
  } catch (e) {
    report(e);
  }
  await runtime.release();
  report('done');
}
