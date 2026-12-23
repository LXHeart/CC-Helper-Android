import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'attachment.dart';

/// Resolves the app cache directory so attachment cleanup can be tested locally.
typedef AttachmentCacheDirectoryResolver = Future<Directory> Function();

/// Provider for resolving the app's temporary attachment cache directory.
final attachmentCacheDirectoryProvider =
    Provider<AttachmentCacheDirectoryResolver>((ref) => getTemporaryDirectory);

/// Signal that the whole attachment cache directory was deleted (incremented
/// once per successful [clearAttachmentArtifacts] run: "clear chat history"
/// and "clear all data").
///
/// The composer listens for it and drops its pending attachment: every
/// generated attachment file lives under `<cache>/attachments/`, so once that
/// directory is gone the attachment bar would keep pointing at a file that no
/// longer exists (the next send would fail as "attachment file missing").
final attachmentCacheClearedProvider =
    NotifierProvider<AttachmentCacheClearedNotifier, int>(
      AttachmentCacheClearedNotifier.new,
    );

/// Notifier behind [attachmentCacheClearedProvider].
///
/// The count only grows; listeners react to the change, not to the value.
class AttachmentCacheClearedNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// Notes that the whole attachment cache directory was deleted.
  ///
  /// Callers do this only after the deletion succeeded: when it fails there is
  /// no way to tell whether a given file survived, so the bar is left alone
  /// and a send that cannot read the file still fails honestly.
  void noteCleared() => state += 1;
}

/// Deletes generated files for attachments after their message completes.
Future<bool> deleteAttachmentArtifacts(
  Iterable<ChatAttachment> attachments, {
  required Future<Directory> Function() cacheDirectory,
}) async {
  try {
    final root = (await cacheDirectory()).absolute;
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}attachments',
    );
    final paths = <String>[
      for (final attachment in attachments) ...<String>[
        if (attachment.path != null) attachment.path!,
        for (final page in attachment.pages) page.path,
      ],
    ];
    var deletedAll = true;
    for (final path in paths) {
      final file = File(path).absolute;
      if (!_isDirectChild(file, directory) || !await file.exists()) continue;
      try {
        await file.delete();
      } on FileSystemException {
        deletedAll = false;
      }
    }
    return deletedAll;
  } on Object {
    return false;
  }
}

bool _isDirectChild(File file, Directory directory) {
  final root = directory.absolute.path;
  final candidate = file.absolute.path;
  final prefix = root.endsWith(Platform.pathSeparator)
      ? root
      : '$root${Platform.pathSeparator}';
  return candidate.startsWith(prefix) &&
      !candidate.substring(prefix.length).contains(Platform.pathSeparator);
}

/// Deletes all generated attachment files when their owning data is cleared.
Future<bool> clearAttachmentArtifacts({
  required Future<Directory> Function() cacheDirectory,
}) async {
  try {
    final root = (await cacheDirectory()).absolute;
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}attachments',
    );
    if (await directory.exists()) await directory.delete(recursive: true);
    return !await directory.exists();
  } on Object {
    return false;
  }
}
