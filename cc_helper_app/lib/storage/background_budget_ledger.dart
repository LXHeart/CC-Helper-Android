import 'dart:convert';

import '../core_logic/memory/background_budget.dart';
import 'raw_store.dart';

/// 金额内部按万亿分之一元计。缺少任一历史费率时，不再给出可用金额。
class BackgroundUsage {
  BackgroundUsage._();

  /// 当日已调用及待核实的次数。
  int today = 0;

  /// Only a fixed source category, never a prompt or record identifier.
  String? lastReviewSource;

  /// 只记录调用分支与模型标识，跨后台引擎查看用量归属。
  String? lastCapability;

  /// 服务商和模型标识，不含原文、地址或密钥。
  String? lastModel;

  /// 最近一次调用的总用量。
  int? lastTokens;

  /// 最近一次调用是否仍在等待回执。
  bool lastPending = false;

  /// Total token count for this request, estimated until settlement.
  int? lastReviewTokens;

  /// Whether the last review amount is still reserved.
  bool lastReviewPending = false;

  /// 本月已结算用量。
  int usedTokens = 0;

  /// 本月尚未结算的预留量。
  int reservedTokens = 0;

  /// 本月待核实的请求数。
  int pending = 0;

  BigInt? _used = BigInt.zero;
  BigInt? _reserved = BigInt.zero;

  /// 仅用于显示。额度比较使用整数。
  double? get usedYuan => _yuan(_used);

  /// 本月预留金额。无法核价时返回 null。
  double? get reservedYuan => _yuan(_reserved);

  static double? _yuan(BigInt? amount) =>
      amount == null ? null : amount.toDouble() / 1e12;

  BigInt? _remaining(double limit) {
    if (_used == null || _reserved == null) return null;
    return microYuan(limit) * BigInt.from(1000000) - _used! - _reserved!;
  }

  /// 降低上限不抹除历史用量。
  double? remainingYuan(double limit) =>
      _yuan(_remaining(limit))?.clamp(0.0, limit);

  /// 已结算和待核实的请求均占额度。
  int remainingTokens(int limit) =>
      (limit - usedTokens - reservedTokens).clamp(0, limit);

  bool _allows(BackgroundBudgetConfig config, _Entry entry) {
    if (today >= config.dailyThoughtLimit) return false;
    if (config.unit == BackgroundBudgetUnit.tokens) {
      return entry.tokens <= remainingTokens(config.monthlyTokenLimit!);
    }
    final left = _remaining(config.monthlyLimit!);
    final charge = entry.charge;
    return left != null &&
        left > BigInt.zero &&
        charge != null &&
        charge <= left;
  }
}

int _day(DateTime date) => date.year * 10000 + date.month * 100 + date.day;

/// 不保存提示词、消息、服务地址、密钥或其他用户资料。
class _Entry {
  const _Entry(
    this.day,
    this.input,
    this.output,
    this.inputPrice,
    this.outputPrice,
    this.pending,
    this.source,
    this.capability,
    this.model,
  );

  factory _Entry.decode(Map<String, dynamic> row) {
    final entry = _Entry(
      row['day'] as int,
      row['input'] as int,
      row['output'] as int,
      (row['inputPrice'] as num?)?.toDouble(),
      (row['outputPrice'] as num?)?.toDouble(),
      row['pending'] as bool,
      _sources.contains(row['source']) ? row['source'] as String? : null,
      row['capability'] as String?,
      _safeModel(row['model'] as String?),
    );
    final day = entry.day;
    if (!row.containsKey('inputPrice') ||
        !row.containsKey('outputPrice') ||
        !validTokenCount(entry.input) ||
        !validTokenCount(entry.output) ||
        (entry.inputPrice != null && !validBudgetAmount(entry.inputPrice)) ||
        (entry.outputPrice != null && !validBudgetAmount(entry.outputPrice)) ||
        day < 10000101 ||
        day > 99991231 ||
        _day(DateTime.utc(day ~/ 10000, day ~/ 100 % 100, day % 100)) != day) {
      throw const FormatException('后台用量记录无效');
    }
    return entry;
  }

  static const _sources = {'reviewHistory', 'reviewNotes', 'reviewSummary'};
  static String? _safeModel(String? id) =>
      id != null &&
          id.length <= 160 &&
          RegExp(r'^[a-zA-Z0-9._-]+::[a-zA-Z0-9_./-]+$').hasMatch(id) &&
          !id.toLowerCase().contains('sk-')
      ? id
      : null;
  final String? capability;
  final String? model;
  final String? source;
  final int day;
  final int input;
  final int output;
  final double? inputPrice;
  final double? outputPrice;
  final bool pending;
  int get tokens => input + output;
  BigInt? get charge =>
      backgroundCharge(input, output, inputPrice, outputPrice);

  Map<String, Object?> toJson() => {
    'day': day,
    'input': input,
    'output': output,
    'pending': pending,
    if (source != null) 'source': source,
    if (capability != null) 'capability': capability,
    if (model != null) 'model': model,
    'inputPrice': inputPrice,
    'outputPrice': outputPrice,
  };
}

/// 本机后台用量单独记账。事务只包含本地读写，绝不在锁内等待模型。
class BackgroundBudgetLedger {
  /// 由调用方在锁内重读已确认的预算，防止沿用后台引擎的旧缓存。
  const BackgroundBudgetLedger(
    this._store,
    this._readBudget, {
    this.now = DateTime.now,
  });

  /// 与应用备份和个人记忆分离，恢复旧设置不能重置本月用量。
  static const String storageName =
      'cc.'
      'background.'
      'usage.v1';
  final RawStore _store;
  final Future<BackgroundBudgetConfig> Function() _readBudget;

  /// 本地自然日时钟，测试可固定跨月时刻。
  final DateTime Function() now;

  Future<Map<String, _Entry>> _read() async {
    final raw = await _store.read(storageName);
    if (raw.state == RawReadState.absent) return {};
    if (raw.state != RawReadState.present) throw StateError('后台用量读取失败');
    final data = jsonDecode(raw.value as String) as Map<String, dynamic>;
    if (data['version'] != 1) throw const FormatException('后台用量版本不兼容');
    final rows = data['entries'] as Map<String, dynamic>;
    return rows.map(
      (id, row) => MapEntry(id, _Entry.decode(row as Map<String, dynamic>)),
    );
  }

  Future<bool> _write(Map<String, _Entry> rows) =>
      _store.write(storageName, jsonEncode({'version': 1, 'entries': rows}));

  BackgroundUsage _sum(Map<String, _Entry> rows, DateTime date) {
    final usage = BackgroundUsage._();
    final day = _day(date);
    for (final row in rows.values) {
      if (row.day ~/ 100 != day ~/ 100) continue;
      if (row.day == day) usage.today++;
      if (row.capability != null) {
        usage.lastCapability = row.capability;
        usage.lastModel = row.model;
        usage.lastTokens = row.tokens;
        usage.lastPending = row.pending;
      }
      if (row.source != null) {
        usage.lastReviewSource = row.source;
        usage.lastReviewTokens = row.tokens;
        usage.lastReviewPending = row.pending;
      }
      final charge = row.charge;
      if (row.pending) {
        usage.pending++;
        usage.reservedTokens += row.tokens;
        usage._reserved = charge == null || usage._reserved == null
            ? null
            : usage._reserved! + charge;
      } else {
        usage.usedTokens += row.tokens;
        usage._used = charge == null || usage._used == null
            ? null
            : usage._used! + charge;
      }
    }
    return usage;
  }

  /// 读失败时不返回零用量，避免误导用户。
  Future<BackgroundUsage> usage() async => _sum(await _read(), now());

  /// 对同一任务使用稳定的本机编号。未获资料授权、未确认、超额、重复或读写失败均拒绝。
  Future<bool> reserve({
    required int requestId,
    required String assignment,
    required String endpoint,
    required bool dataAuthorized,
    String? source,
    String? capability,
    String? model,
    required int input,
    required int maxOutput,
  }) async {
    if (capability != null &&
            !const {'review', 'opener'}.contains(capability) ||
        source != null && !_Entry._sources.contains(source) ||
        !dataAuthorized ||
        requestId <= 0 ||
        !validTokenCount(input) ||
        !validTokenCount(maxOutput) ||
        input + maxOutput == 0) {
      return false;
    }
    try {
      return await _store.transaction(() async {
        final config = await _readBudget();
        if (!config.usableFor(assignment, endpoint)) return false;
        final rows = await _read();
        final id = requestId.toString();
        if (rows.containsKey(id)) return false;
        final now = this.now();
        final entry = _Entry(
          _day(now),
          input,
          maxOutput,
          config.inputPricePerMillion,
          config.outputPricePerMillion,
          true,
          source,
          capability,
          _Entry._safeModel(model),
        );
        if (!_sum(rows, now)._allows(config, entry)) return false;
        // 保留上月及本月的明细。更早的未结请求仍可按原费率核对。
        final previous = _day(DateTime.utc(now.year, now.month - 1));
        rows.removeWhere((_, row) => row.day < previous && !row.pending);
        rows[id] = entry;
        return _write(rows);
      });
    } on Object {
      return false;
    }
  }

  /// 仅在确定请求没有发出时释放。超时和未知结果必须保留预留。
  Future<bool> releaseUnsent(int requestId) => _finish(requestId, null);

  /// 结算一次，始终按请求发起日和当时费率记账。最终沉默也应调用此方法。
  Future<bool> settle(
    int requestId, {
    required int input,
    required int output,
  }) {
    if (!validTokenCount(input) || !validTokenCount(output)) {
      return Future.value(false);
    }
    return _finish(requestId, (input, output));
  }

  Future<bool> _finish(int requestId, (int, int)? actual) async {
    try {
      return await _store.transaction(() async {
        final rows = await _read();
        final id = requestId.toString();
        final row = rows[id];
        if (row == null || !row.pending) return false;
        if (actual == null) {
          rows.remove(id);
        } else {
          rows[id] = _Entry(
            row.day,
            actual.$1,
            actual.$2,
            row.inputPrice,
            row.outputPrice,
            false,
            row.source,
            row.capability,
            row.model,
          );
        }
        return _write(rows);
      });
    } on Object {
      return false;
    }
  }
}
