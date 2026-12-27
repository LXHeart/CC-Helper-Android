import 'package:material_ui/material_ui.dart';

import '../storage/outreach_state.dart';
import '../storage/storage_service.dart';

/// 删除时逐条确认。默认全部一起删除，关闭对话框不执行。
Future<({bool proceed, ExperienceDeletion? decision})> experienceChoice(
  BuildContext context,
  StorageService db, {
  String? archive,
}) async {
  try {
    final preview = await OutreachState(db.rawStore)
        .deletionPreview(archive: archive);
    final keep = <String>{};
    final decision = (version: preview.version, keep: keep);
    if (preview.items.isEmpty) return (proceed: true, decision: decision);
    if (!context.mounted) return (proceed: false, decision: null);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: Text('涉及 ${preview.items.length} 条重要经历'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '默认删除仅由这段聊天支持的内容。有独立依据的事实可保留。勾选可保留整条摘要，沿用原有用途和限制。',
                  ),
                  for (final item in preview.items)
                    CheckboxListTile(
                      title: Text(item.title),
                      subtitle: Text(item.content),
                      value: keep.contains(item.id),
                      onChanged: (value) => update(() {
                        if (value == true) {
                          keep.add(item.id);
                        } else {
                          keep.remove(item.id);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(keep.isEmpty ? '一起删除' : '保留所选并删除聊天'),
            ),
          ],
        ),
      ),
    );
    return (proceed: accepted == true, decision: decision);
  } on Object {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('暂时无法核对关联记忆，未删除对话。')));
    }
    return (proceed: false, decision: null);
  }
}
