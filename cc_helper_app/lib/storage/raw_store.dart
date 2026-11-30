// ============================================================================
// C-1 配套 · RawStore 抽象（存储层唯一的文件 IO 出口）
// ----------------------------------------------------------------------------
// 冻结基线：docs/android/architecture/development-plan.md §2.4「storage-runtime 4 raw IO
// 适配点处置」+ §3 C-1。
//
// 【核心口径】（照搬，勿改）
//   · 三态语义 `PRESENT / ABSENT / IO_ERROR` **原样移植**；
//   · **「只有键枚举证明缺席」纪律**（IF-project-05）：`absent` 必须由枚举/键存在性证明，
//     不能由一次读取失败推断；
//   · maintenance gate 语义照搬：`admit/close/setPhase/open`、
//     `ready/recoveryRequired/outcomeUnknown`；
//   · `sameRaw` 深比较、影子键同步写语义、`_corrupted` 副本机制随 storage/ 重写保留。
//
// 【实现分工】
//   · 本文件 = **抽象 + 契约**（批 0 只落签名）。
//   · 真实文件实现（应用文档目录 JSON 文件；写 = temp 文件 + rename 原子替换）
//     与 `FakeRawStore`（内存实现，供单测/集成测试用）由批 2 落。
// ============================================================================

/// 原始读取的三态结果。
enum RawReadState {
  /// 键存在，已读到原始值。
  present,

  /// 键**不存在**（由键枚举/存在性证明，非读取失败推断）。
  absent,

  /// 读取发生 IO 错误（与 absent 严格区分）。
  ioError,
}

/// 文件事务失败；通过 [code] 区分锁等待超时与 IO / 回调错误。
///
/// 失败不代表事务内已完成的写入被回滚；调用方须回读确认实际状态。
class RawStoreTransactionException implements Exception {
  /// 构造带诊断码的事务异常；[cause] 可供受控诊断使用。
  RawStoreTransactionException(this.code, [this.cause]);

  /// 文件实现获取锁超时使用 `lockTimeout`（此时回调未执行），
  /// 其他 IO / 回调异常包装为 `ioError`；回调自行抛出的本类型异常原样传播。
  final String code;

  /// 原始异常（如有）；可能含路径或业务数据，不应直接写入日志。
  final Object? cause;

  /// 默认诊断文本只输出错误码，不输出原始异常或存储值。
  @override
  String toString() => 'RawStoreTransactionException($code)';
}

/// 一次原始读取的结果。
class RawRead {
  /// 构造读取结果。
  const RawRead(this.state, [this.value]);

  /// 读取状态（三态）。
  final RawReadState state;

  /// 原始值（仅 [RawReadState.present] 时非 null）。
  final Object? value;
}

/// 原始存储抽象 —— storage 层**唯一**允许碰文件 IO 的出口。
///
/// 实现方：批 2 落「应用文档目录 JSON 文件」实现 + `FakeRawStore` 内存实现。
abstract class RawStore {
  /// 读取一个键的原始值。
  ///
  /// 返回 [RawReadState.absent] 的前提是**键枚举证明该键不存在**；
  /// 读取异常必须返回 [RawReadState.ioError]，不得伪装成 absent。
  Future<RawRead> read(String key);

  /// 写入一个键的原始值；成功返回 true。
  ///
  /// 写入应为**原子替换**（temp 文件 + rename）。
  Future<bool> write(String key, Object value);

  /// 删除一个键；成功（即确认 absent）返回 true。
  Future<bool> remove(String key);

  /// 删除并返回其**状态**（供调用方区分「删掉了」与「本来就没有」）。
  Future<RawReadState> removeState(String key);

  /// 在实现提供的互斥域内串行执行完整的读－改－写 [action]，直至回调完成。
  ///
  /// 共享文件目录的实现须协调不同实例；独立内存后端的互斥域为同一实例。
  /// 实现必须提供实际串行化，不能直接调用回调充当事务。参与同一互斥约定的
  /// 读－改－写须放在回调内；单独调用 [read] / [write] / [remove] 不会自动获锁。
  ///
  /// 返回回调的结果；回调失败后仍须放行后续事务。不提供多键原子提交或自动
  /// 回滚，已完成的写入仍可能存在。事务不可重入，回调内不得等待同域的嵌套事务。
  /// 文件实现可能抛 [RawStoreTransactionException]；内存实现保留原始回调异常。
  Future<T> transaction<T>(Future<T> Function() action);
}

/// 深比较两个原始值是否等价（照搬 `sameRaw` 语义）。
///
/// 用途：maintenance gate 判定「写入是否真的改变了状态」。
bool sameRaw(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key)) return false;
      if (!sameRaw(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameRaw(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
