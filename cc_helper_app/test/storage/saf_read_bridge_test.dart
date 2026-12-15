import 'package:cc_helper_app/storage/backup.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('cc_helper/saf_document');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('SAF 读取备份', () {
    test('只调用一次无参 openDocument，原样返回中文、表情和换行', () async {
      const text = '  {\r\n  "name": "备份📦"\r\n}\n';
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return text;
      });

      final result = await readDocumentViaSaf();

      expect(calls, hasLength(1));
      expect(calls.single.method, 'openDocument');
      expect(calls.single.arguments, isNull);
      expect(result.ok, isTrue);
      expect(result.cancelled, isFalse);
      expect(result.json, text);
      expect(result.reason, isNull);
    });

    test('空文件读取成功，留给后续 JSON 校验处理', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => '');

      final result = await readDocumentViaSaf();

      expect(result.ok, isTrue);
      expect(result.cancelled, isFalse);
      expect(result.json, '');
      expect(result.reason, isNull);
    });

    test('平台返回 null 表示用户取消，无内容且无失败原因', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => null);

      final result = await readDocumentViaSaf();

      expect(result.ok, isFalse);
      expect(result.cancelled, isTrue);
      expect(result.json, isNull);
      expect(result.reason, isNull);
    });

    for (final code in [
      'busy',
      'pickerUnavailable',
      'invalidDocument',
      'permissionDenied',
      'insufficientMemory',
      'invalidUtf8',
      'readFailed',
      'activityDestroyed',
      'unknownPlatformCode',
    ]) {
      test('平台错误 $code 转为失败，保留原因码', () async {
        messenger.setMockMethodCallHandler(channel, (_) async {
          throw PlatformException(code: code, message: '文件读取未完成');
        });

        final result = await readDocumentViaSaf();

        expect(result.ok, isFalse);
        expect(result.cancelled, isFalse);
        expect(result.json, isNull);
        expect(result.reason, code);
      });
    }

    test('平台方法缺失时返回失败原因', () async {
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw MissingPluginException();
      });

      final result = await readDocumentViaSaf();

      expect(result.ok, isFalse);
      expect(result.cancelled, isFalse);
      expect(result.json, isNull);
      expect(result.reason, 'missingPlugin');
    });

    test('误收到写通道的布尔值时返回失败原因', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => true);

      final result = await readDocumentViaSaf();

      expect(result.ok, isFalse);
      expect(result.cancelled, isFalse);
      expect(result.json, isNull);
      expect(result.reason, 'invalidResponse');
    });
  });
}
