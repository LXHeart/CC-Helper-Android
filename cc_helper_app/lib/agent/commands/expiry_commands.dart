// ============================================================================
// agent/commands/expiry_commands.dart —— 保质期领域命令（分类删除）
// ----------------------------------------------------------------------------
// 分类删除唯一写入口：优先使用仓储提供的原子提交能力；兼容适配器走补偿
// 回滚，确保失败不向调用方报告部分成功。
// ============================================================================

import '../data_repositories.dart';
import '../domain_models.dart';
import 'command_outcome.dart';

/// 保质期域权威命令。
class ExpiryCommands {
  /// 构造保质期命令。
  ExpiryCommands(this.repository);

  /// 保质期仓储。
  final ExpiryRepository repository;

  /// 迁移物品并删除原分类。
  ///
  /// 实现 [AtomicExpiryRepository] 的持久仓储会在单次提交中完成操作。
  /// 其他适配器使用兼容回滚路径；回滚不完整时返回单独原因码，调用方不得
  /// 显示「已回滚」或成功披露。
  ///
  /// [moveToCategoryId] 非空 = 把该分类下物品**迁到目标分类**后再删分类
  /// （原型 `items-category-delete-confirm`：有物品时未指定目标不允许删除）。
  Future<CommandOutcome> deleteCategory({
    required String categoryId,
    String? moveToCategoryId,
    String? expectedScope,
  }) async {
    if (categoryId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if (moveToCategoryId == '' || moveToCategoryId == categoryId) {
      // 迁到自身 = 没迁（删完就没有这个分类了）→ 不猜，直接拒绝。
      return CommandOutcome.failOf(CommandOutcome.reasonInvalidInput);
    }
    final repository = this.repository;
    if (repository is AtomicExpiryRepository) {
      try {
        return await (repository as AtomicExpiryRepository)
            .deleteCategoryAtomic(
              categoryId,
              moveToCategoryId: moveToCategoryId,
              expectedScope: expectedScope,
            );
      } on ToolReadException {
        rethrow;
      } on ToolWriteException {
        rethrow;
      } on Object {
        return CommandOutcome.failOf('category_delete_failed');
      }
    }

    final categories = await repository.categories();
    final matches = categories.where((item) => item.id == categoryId).toList();
    if (matches.length != 1) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final category = matches.single;
    // 迁入目标必须是**另一个存在的分类**：不存在就报找不到并零改动。
    String? targetName;
    if (moveToCategoryId != null) {
      final targets = categories
          .where((item) => item.id == moveToCategoryId)
          .toList();
      if (targets.length != 1) {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      targetName = targets.single.name;
    }
    final items = await repository.list(
      categoryId: categoryId,
      includeHandled: true,
      limit: null,
    );
    if (items.isNotEmpty && moveToCategoryId == null) {
      return CommandOutcome.failOf(CommandOutcome.reasonInvalidInput);
    }
    if (expectedScope != null &&
        expectedScope !=
            categoryDeletionScope(
              categoryId: categoryId,
              name: category.name,
              moveToCategoryId: moveToCategoryId,
              moveToName: targetName,
              itemIds: items.map((item) => item.id),
            )) {
      return CommandOutcome.failOf('category_changed');
    }
    final originalById = <String, ExpiryRecord>{
      for (final item in items) item.id: item,
    };
    final changed = <ExpiryRecord>[];
    try {
      for (final item in items) {
        // 先登记快照再写：适配器可能已变更内存后才报告落盘失败。
        changed.add(item);
        await repository.update(
          item.copyWith(
            categoryId: moveToCategoryId!,
            categoryName: targetName!,
          ),
        );
      }
      final removed = await repository.removeCategory(categoryId);
      if (!removed) {
        // removeCategory 的契约是 false = 未删除；仍恢复物品并报告失败。
        return await _rollback(changed, originalById, categoryId);
      }
      return CommandOutcome.okOf(<String, Object>{
        'clearedCount': changed.length,
        'categoryId': categoryId,
        'categoryName': category.name,
      });
    } on ToolReadException {
      final outcome = await _rollback(changed, originalById, categoryId);
      if (outcome.reason == 'category_delete_rollback_incomplete') {
        return outcome;
      }
      rethrow;
    } on Object {
      return _rollback(changed, originalById, categoryId);
    }
  }

  Future<CommandOutcome> _rollback(
    List<ExpiryRecord> changed,
    Map<String, ExpiryRecord> originals,
    String categoryId,
  ) async {
    var rollbackFailed = false;
    for (final changedItem in changed.reversed) {
      final original = originals[changedItem.id];
      if (original == null) continue;
      try {
        await repository.update(original);
      } on Object {
        rollbackFailed = true;
      }
    }
    try {
      final stillExists = (await repository.categories()).any(
        (category) => category.id == categoryId,
      );
      if (!stillExists) rollbackFailed = true;
    } on Object {
      rollbackFailed = true;
    }
    return CommandOutcome.failOf(
      rollbackFailed
          ? 'category_delete_rollback_incomplete'
          : 'category_delete_rolled_back',
    );
  }
}
