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
