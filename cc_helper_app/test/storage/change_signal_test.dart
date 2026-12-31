import 'package:cc_helper_app/storage/change_signal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final first in [true, false]) {
    test('CC-0311 监听者抛错及重入后，后续订阅者仍收到正确的恢复范围，先抛错=$first', () {
      final signal = StorageChangeSignal();
      final seen = <(StorageChangeScope, Set<String>?)>[];
      void broken(StorageChangeScope scope) => throw StateError('原始内容');
      void nested(StorageChangeScope scope) {
        if (scope == StorageChangeScope.all) {
          signal.emit(StorageChangeScope.todo);
        }
      }

      signal
        ..addListener(first ? broken : nested)
        ..addListener(first ? nested : broken)
        ..addListener((scope) => seen.add((scope, signal.restoredKeys)))
        ..emitRestore(['restored']);
      expect(seen, hasLength(2));
      expect(seen.first.$1, StorageChangeScope.todo);
      expect(seen.first.$2, isNull);
      expect(seen.last.$1, StorageChangeScope.all);
      expect(seen.last.$2, {'restored'});
      expect(signal.restoredKeys, isNull);
      final failure = signal.lastFailure!;
      expect(
        failure.scope,
        first ? StorageChangeScope.todo : StorageChangeScope.all,
      );
      expect(failure.errorType, StateError);
      expect(failure.stack.toString(), isNotEmpty);
      expect(failure.toString(), isNot(contains('原始内容')));
    });
  }
}
