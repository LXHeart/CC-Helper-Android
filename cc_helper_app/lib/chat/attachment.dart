// ============================================================================
// chat/attachment.dart —— **附件模型**（第二层契约：拍照与单文件附件 · 方案 A）
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 1 条；
//       字段以原生设计「返回字段」为准
//       （android/app/src/main/kotlin/com/cchelper/app/AttachmentNative.kt）。
//
// 【原生返回字段】（AttachmentNative.kt 行号以 2026-12-04 版本为准）
//   · 通用：kind（image / pdf / text / docx）、name、bytes；
//   · image：path、width、height（:608-613）；
//   · pdf：pages[{path, width, height}]（:730-732）与 totalPages（:742-746）；
//   · text / docx：path（:849-852，指向提取出的 UTF-8 文本文件）。
//
// 【定位】纯数据，不碰 Flutter、不碰通道：
//   · [ChatAttachment]：一次拍照 / 选文件得到的附件（原生返回 Map 的 Dart 投影）；
//   · [AttachmentPage]：PDF 的一页（原生已渲染成 JPEG，落在 cacheDir/attachments/）；
//   · [AttachmentFailure]：一次附件操作的失败（错误码 + 一句中文文案）。
//
// 【JSON 往返】`toJson()` 只写非空字段；`fromJson()` 容忍缺字段与类型不符
//   （读成空串 / 0）——后续任务把它作为 ChatEntry 的附件元数据持久化时，
//   旧数据缺字段读成空，新数据多出的字段不影响旧版本读取。
//
// ⚠️ 模型里**不存**附件正文与图片数据（契约：历史只存用户原话与附件元数据）；
//   发给模型的正文 / 图片由 chat/attachment_payload.dart 在发送当轮现读现拼。
// ============================================================================

/// 附件类型（原生返回的 `kind` 取值）。
class AttachmentKind {
  const AttachmentKind._();

  /// 图片（拍照与相册图片同一条路径，产物是 JPEG）。
  static const String image = 'image';

  /// PDF（逐页渲染成 JPEG）。
  static const String pdf = 'pdf';

  /// 文本（txt / md / csv / json，产物是 UTF-8 文本文件）。
  static const String text = 'text';

  /// Word 文档（抽出正文，产物是 UTF-8 文本文件）。
  static const String docx = 'docx';

  /// 四个取值的全集。
  static const Set<String> all = <String>{image, pdf, text, docx};
}

/// 附件操作的错误码。
///
/// 前 8 个与原生 `AttachmentNative.kt` 的错误码**同名同义**（契约「原生设计」）；
/// `timeout` / `unavailable` / `malformed` / `failed` 四个只在 Dart 侧产生。
class AttachmentErrorCode {
  const AttachmentErrorCode._();

  /// 原生已有在途调用（同一时刻只允许一个）。
  static const String busy = 'busy';

  /// 没有可用的相机应用。
  static const String noCamera = 'no_camera';

  /// 不在白名单里，或是伪装的二进制。
  static const String unsupportedType = 'unsupported_type';

  /// 源文件超过 20MB。
  static const String tooLarge = 'too_large';

  /// 图片解码失败（含内存不足）。
  static const String decodeFailed = 'decode_failed';

  /// PDF 需要密码。
  static const String pdfEncrypted = 'pdf_encrypted';

  /// PDF 已损坏或不是有效的 PDF。
  static const String pdfDamaged = 'pdf_damaged';

  /// 读写失败。
  static const String ioFailed = 'io_failed';

  /// 整体超时（Dart 侧 2 分钟兜底）。
  static const String timeout = 'timeout';

  /// 通道缺失（非 Android 环境 / 原生未接入）。
  static const String unavailable = 'unavailable';

  /// 原生返回的结构不符合契约。
  static const String malformed = 'malformed';

  /// 其它未归类失败。
  static const String failed = 'failed';
}

/// 一次附件操作的失败：错误码 + 一句可直接读出的中文。
class AttachmentFailure {
  /// 构造失败值。
  const AttachmentFailure({required this.code, required this.message});

  /// 错误码（取值见 [AttachmentErrorCode]）。
  final String code;

  /// 面向用户的中文文案（来自 `ChatCopy`）。
  final String message;

  @override
  String toString() => 'AttachmentFailure($code: $message)';
}

/// PDF 的一页（原生已渲染成 JPEG，落在 cacheDir/attachments/ 下）。
class AttachmentPage {
  /// 构造一页。
  const AttachmentPage({
    required this.path,
    required this.width,
    required this.height,
  });

  /// 从原生返回的一项解析；结构不对抛 [FormatException]。
  factory AttachmentPage.fromNative(Map<Object?, Object?> raw) {
    final path = readAttachmentString(raw['path']);
    if (path == null || path.isEmpty) {
      throw const FormatException('attachment page: path missing');
    }
    final width = readAttachmentInt(raw['width']);
    final height = readAttachmentInt(raw['height']);
    if (width == null || height == null) {
      throw const FormatException('attachment page: size missing');
    }
    return AttachmentPage(path: path, width: width, height: height);
  }

  /// 从持久化 JSON 读回（缺字段读成空串 / 0）。
  factory AttachmentPage.fromJson(Map<String, Object?> json) {
    return AttachmentPage(
      path: readAttachmentString(json['path']) ?? '',
      width: readAttachmentInt(json['width']) ?? 0,
      height: readAttachmentInt(json['height']) ?? 0,
    );
  }

  /// 页面图片文件路径。
  final String path;

  /// 页面图片宽度（px）。
  final int width;

  /// 页面图片高度（px）。
  final int height;

  /// 写成 JSON（三个字段恒写）。
  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'width': width,
    'height': height,
  };

  @override
  bool operator ==(Object other) =>
      other is AttachmentPage &&
      other.path == path &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(path, width, height);

  @override
  String toString() => 'AttachmentPage($path, ${width}x$height)';
}

/// 一次拍照 / 选文件得到的附件（原生返回 Map 的 Dart 投影）。
///
/// 各类型实际填写的字段：
///   · image：[path] / [width] / [height]；
///   · pdf：[pages] 与 [totalPages]；
///   · text / docx：[path]（提取出的 UTF-8 文本文件）。
class ChatAttachment {
  /// 构造附件。
  const ChatAttachment({
    required this.kind,
    required this.name,
    required this.bytes,
    this.path,
    this.width,
    this.height,
    this.pages = const <AttachmentPage>[],
    this.totalPages,
  });

  /// 从原生通道的返回值解析（**严格**：结构不符合契约即抛 [FormatException]）。
  factory ChatAttachment.fromNative(Map<Object?, Object?> raw) {
    final kind = raw['kind'];
    if (kind is! String || !AttachmentKind.all.contains(kind)) {
      throw const FormatException('attachment: unknown kind');
    }
    final name = raw['name'];
    if (name is! String) {
      throw const FormatException('attachment: name missing');
    }
    final bytes = readAttachmentInt(raw['bytes']);
    if (bytes == null) {
      throw const FormatException('attachment: bytes missing');
    }
    if (kind == AttachmentKind.pdf) {
      final rawPages = raw['pages'];
      if (rawPages is! List<Object?>) {
        throw const FormatException('attachment: pages missing');
      }
      final totalPages = readAttachmentInt(raw['totalPages']);
      if (totalPages == null) {
        throw const FormatException('attachment: totalPages missing');
      }
      final pages = <AttachmentPage>[];
      for (final rawPage in rawPages) {
        if (rawPage is! Map<Object?, Object?>) {
          throw const FormatException('attachment: page is not a map');
        }
        pages.add(AttachmentPage.fromNative(rawPage));
      }
      return ChatAttachment(
        kind: kind,
        name: name,
        bytes: bytes,
        pages: pages,
        totalPages: totalPages,
      );
    }
    final path = raw['path'];
    if (path is! String || path.isEmpty) {
      throw const FormatException('attachment: path missing');
    }
    if (kind == AttachmentKind.image) {
      final width = readAttachmentInt(raw['width']);
      final height = readAttachmentInt(raw['height']);
      if (width == null || height == null) {
        throw const FormatException('attachment: image size missing');
      }
      return ChatAttachment(
        kind: kind,
        name: name,
        bytes: bytes,
        path: path,
        width: width,
        height: height,
      );
    }
    return ChatAttachment(kind: kind, name: name, bytes: bytes, path: path);
  }

  /// 从持久化 JSON 读回（**宽容**：缺字段读成空串 / 0 / 空）。
  factory ChatAttachment.fromJson(Map<String, Object?> json) {
    final rawPages = json['pages'];
    return ChatAttachment(
      kind: readAttachmentString(json['kind']) ?? '',
      name: readAttachmentString(json['name']) ?? '',
      bytes: readAttachmentInt(json['bytes']) ?? 0,
      path: readAttachmentString(json['path']),
      width: readAttachmentInt(json['width']),
      height: readAttachmentInt(json['height']),
      pages: <AttachmentPage>[
        for (final rawPage
            in rawPages is List<Object?> ? rawPages : const <Object?>[])
          if (rawPage is Map<Object?, Object?>)
            AttachmentPage.fromJson(_stringKeyed(rawPage)),
      ],
      totalPages: readAttachmentInt(json['totalPages']),
    );
  }

  /// 类型（[AttachmentKind] 的四个取值之一）。
  final String kind;

  /// 显示名（原生取 `OpenableColumns.DISPLAY_NAME`，取不到用 Uri 末段）。
  final String name;

  /// 源文件大小（字节）。
  final int bytes;

  /// 产物文件路径：image = 压缩后的 JPEG；text / docx = UTF-8 文本；pdf 为空。
  final String? path;

  /// 图片宽度（px，已按 EXIF 方向摆正；仅 image）。
  final int? width;

  /// 图片高度（px；仅 image）。
  final int? height;

  /// PDF 各页（仅 pdf；原生最多 8 页）。
  final List<AttachmentPage> pages;

  /// PDF 的总页数（仅 pdf）。
  final int? totalPages;

  /// 是否图片。
  bool isImage() => kind == AttachmentKind.image;

  /// 是否 PDF。
  bool isPdf() => kind == AttachmentKind.pdf;

  /// 是否文本类（text 或 docx：发给模型的是文本）。
  bool isTextual() =>
      kind == AttachmentKind.text || kind == AttachmentKind.docx;

  /// 写成 JSON（只写非空字段）。
  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind,
    'name': name,
    'bytes': bytes,
    if (path != null) 'path': path,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (pages.isNotEmpty)
      'pages': <Map<String, Object?>>[for (final page in pages) page.toJson()],
    if (totalPages != null) 'totalPages': totalPages,
  };

  /// 复制一份并替换给定字段（没给的保持原值）。
  ChatAttachment copyWith({
    String? kind,
    String? name,
    int? bytes,
    String? path,
    int? width,
    int? height,
    List<AttachmentPage>? pages,
    int? totalPages,
  }) {
    return ChatAttachment(
      kind: kind ?? this.kind,
      name: name ?? this.name,
      bytes: bytes ?? this.bytes,
      path: path ?? this.path,
      width: width ?? this.width,
      height: height ?? this.height,
      pages: pages ?? this.pages,
      totalPages: totalPages ?? this.totalPages,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ChatAttachment &&
      other.kind == kind &&
      other.name == name &&
      other.bytes == bytes &&
      other.path == path &&
      other.width == width &&
      other.height == height &&
      other.totalPages == totalPages &&
      _samePages(other.pages, pages);

  @override
  int get hashCode => Object.hash(
    kind,
    name,
    bytes,
    path,
    width,
    height,
    totalPages,
    Object.hashAll(pages),
  );

  @override
  String toString() => 'ChatAttachment($kind, $name, ${bytes}B)';
}

/// 把原生 / JSON 里的整数读出来（接受 int 与整数形的 num；其它返回 null）。
int? readAttachmentInt(Object? value) {
  if (value is int) return value;
  if (value is num && value.isFinite && value == value.truncateToDouble()) {
    return value.toInt();
  }
  return null;
}

/// 把原生 / JSON 里的字符串读出来（不是字符串返回 null）。
String? readAttachmentString(Object? value) => value is String ? value : null;

/// 只保留字符串键（把通道里的 `Map<Object?, Object?>` 转成 JSON 用的键型）。
Map<String, Object?> _stringKeyed(Map<Object?, Object?> raw) =>
    <String, Object?>{
      for (final entry in raw.entries)
        if (entry.key is String) entry.key! as String: entry.value,
    };

bool _samePages(List<AttachmentPage> a, List<AttachmentPage> b) {
  if (a.length != b.length) return false;
  for (var index = 0; index < a.length; index += 1) {
    if (a[index] != b[index]) return false;
  }
  return true;
}
