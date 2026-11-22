// ============================================================================
// test/l1_golden/ —— 金样本消费方（骨架）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「双层护栏」
//       ① **金样本对照（硬护栏）**：Dart 侧消费 `tools/node_golden/fixtures/*.json`
//          逐值断言；**不一致即移植缺陷**（不是改 fixture 凑绿）。
//       ② **Dart 镜像断言（软护栏）**：A 类测试中有业务语义的断言在 Dart 侧
//          等价重述，覆盖金样本外的可读性回归。
//
// 【批 0 状态：骨架】
//   批 0 只立目录与**消费契约**；金样本全集由批 2（client-l1-b2）产出，
//   届时本目录补齐各模块的逐值断言。
// ============================================================================

/// 一条金样本用例（与 `tools/node_golden/` 的 fixture schema 对齐）。
///
/// ⚠️ schema `schemaVersion: 1`；改 schema 必须同步改 Node 侧导出器与本文件，
///    并在契约变更记录里版本化。
class GoldenCase {
  /// 构造一条金样本用例。
  const GoldenCase({
    required this.id,
    required this.input,
    required this.output,
    required this.kind,
  });

  /// 用例 id。
  final String id;

  /// 入参（原样）。
  final Object? input;

  /// 期望输出（原样）。
  final Object? output;

  /// 用例类别：`normal` / `boundary` / `failure`。
  final String kind;
}

/// 一份金样本 fixture（与 `tools/node_golden/` 的 fixture schema 对齐）。
class GoldenFixture {
  /// 构造一份金样本 fixture。
  const GoldenFixture({
    required this.schemaVersion,
    required this.module,
    required this.cases,
  });

  /// schema 版本。
  final int schemaVersion;

  /// 模块 id。
  final String module;

  /// 用例列表。
  final List<GoldenCase> cases;
}

/// 断言「Dart 实际输出」与「金样本期望输出」逐值一致。
///
/// 失败即**移植缺陷**（原 JS 实现是权威）。
/// TODO(批 2)：接入真实 fixture 加载与各模块的逐值断言实现。
void expectMatchesGolden(Object? actual, Object? expected) {
  // TODO(批 2)：按类型逐值比较（Map / List / 标量）；差异需带字段路径。
  if (actual != expected) {
    throw StateError('金样本不一致（移植缺陷）：actual=$actual expected=$expected');
  }
}
