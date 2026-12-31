import '../storage/envelope.dart';
import '../storage/maintenance_gate.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';
import 'personal_memory.dart';

/// 记忆、偏好和周报共用。排队前和取得事务后分别检查维护状态，避免等待时开始清空。
Future<T> memoryTransaction<T>(
  RawStore rawStore,
  WriteQueue queue,
  MaintenanceGate gate,
  Future<T> Function() action,
) async {
  if (!gate.isOpen) throw const PersonalMemoryException('busy');
  try {
    return await queue.submit<T>(
      () => rawStore.transaction<T>(() async {
        if (!gate.isOpen) throw const PersonalMemoryException('busy');
        final journal = await rawStore.read(StorageKeys.clearUndo);
        if (journal.state != RawReadState.absent) {
          throw const PersonalMemoryException('busy');
        }
        return action();
      }),
    );
  } on PersonalMemoryException {
    rethrow;
  } on Object {
    throw const PersonalMemoryException('saveFailed');
  }
}
