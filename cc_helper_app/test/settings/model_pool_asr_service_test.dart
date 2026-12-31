import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/model_pool_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final adapter in AsrAdapter.values) {
    test('${adapter.label} 使用固定接口和一秒合成静音，仅接受有效转写结构', () async {
      final dio = Dio();
      addTearDown(dio.close);
      final requests = <RequestOptions>[];
      late Object reply;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            handler.resolve(
              Response<Object?>(
                requestOptions: options,
                statusCode: 200,
                data: reply,
              ),
            );
          },
        ),
      );
      final service = ModelPoolService(dio: dio);
      for (final (body, expected) in [
        ({'text': ''}, true),
        (
          {
            'text': '',
            'base_resp': {'status_code': 0},
          },
          true,
        ),
        (
          {
            'text': '',
            'base_resp': {'status_code': 1004},
          },
          false,
        ),
        ({'text': '', 'error': 'denied'}, false),
        ({'choices': []}, false),
      ]) {
        reply = body;
        expect(
          await service.testAsrModel(
            baseUrl: 'https://example.invalid/v1/',
            adapter: adapter,
            key: 'fixture',
            model: 'voice',
          ),
          expected,
        );
      }
      expect(requests, hasLength(5));
      final first = requests.first;
      expect(first.path, 'https://example.invalid/v1${adapter.path}');
      expect(first.followRedirects, isFalse);
      final form = first.data! as FormData;
      expect(Map.fromEntries(form.fields), {
        'model': 'voice',
        'language': 'zh',
        'response_format': 'json',
      });
      final file = form.files.single.value;
      expect(file.filename, 'silence.wav');
      final bytes = (await file.finalize().toList()).expand((b) => b).toList();
      expect(bytes, hasLength(32044));
      expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
      expect(bytes.skip(44).every((b) => b == 0), isTrue);
    });
  }
}
