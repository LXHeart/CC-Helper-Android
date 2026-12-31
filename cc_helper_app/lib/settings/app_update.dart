import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const _repo = 'LXHeart/CC-Helper-Android';
const _universal = 'CC-Android.apk';
const Map<Abi, String> _deviceApks = {
  Abi.androidArm64: 'CC-Android-arm64-v8a.apk',
  Abi.androidArm: 'CC-Android-armeabi-v7a.apk',
  Abi.androidX64: 'CC-Android-x86_64.apk',
};
const _channel = MethodChannel('cc_helper/app_update');

/// GitHub 正式版。版本标签保持纯版本名，更新比较使用 Android 内部版本码。
class AndroidRelease {
  const AndroidRelease._(
    this._tag,
    this.versionCode,
    this.notes,
    this.apk,
    this.size,
    this.sha256,
  );

  /// 发布版本名，例如 0.0.0001-alpha。
  String get version => _tag.substring(1);

  // 下载地址区分大小写，保留 GitHub 返回的原始标签。
  final String _tag;

  /// APK 必须携带的 Android 升级序号。
  final int versionCode;

  /// 发布者填写的更新说明。
  final String notes;

  /// 匹配当前进程架构的 APK，缺失时回退到通用包。
  final String apk;

  /// 所选 APK 的字节数。
  final int size;

  /// GitHub 上传时计算的文件摘要。
  final String sha256;

  /// 返回 null 表示本机版本已覆盖该发布。缺失安装包与没有更新分开处理。
  static AndroidRelease? newerThan(
    Map<String, dynamic> data,
    int installed, {
    Abi? abi,
  }) {
    final tag = data['tag_name'];
    if (data['draft'] != false ||
        data['prerelease'] != false ||
        tag is! String) {
      throw const FormatException('GitHub 版本信息不完整，请稍后重试。');
    }
    final alpha = RegExp(r'^[vV]0\.0\.(\d{4})-alpha$').firstMatch(tag);
    final legacy = RegExp(r'^v\d+\.\d+\.\d+\+([1-9]\d{0,9})$').firstMatch(tag);
    if ((alpha == null && legacy == null) || alpha?.group(1) == '0000') {
      throw const FormatException('无法识别 GitHub 版本号。');
    }
    final build = alpha == null
        ? int.parse(legacy!.group(1)!)
        : 19 + int.parse(alpha.group(1)!);
    if (build <= installed) return null;
    final assets = data['assets'];
    AndroidRelease? fallback;
    if (assets is List) {
      final preferred = alpha == null
          ? _deviceApks[abi ?? Abi.current()]
          : _universal;
      for (final asset in assets) {
        if (asset case {
          'name': final String name,
          'state': 'uploaded',
          'size': final int size,
          'digest': final String digest,
        }) {
          if (name != preferred && name != _universal) continue;
          if (size <= 0 || size > 512 * 1024 * 1024) continue;
          if (!RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest)) continue;
          final body = data['body'];
          final release = AndroidRelease._(
            tag,
            build,
            body is String ? body.trim() : '',
            name,
            size,
            digest.substring(7),
          );
          if (name == preferred) return release;
          fallback = release;
        }
      }
    }
    if (fallback != null) return fallback;
    throw const FormatException('新版安装包或校验信息尚未就绪，请稍后重试。');
  }
}

/// 由更新客户端报告当前操作，百分比只用于下载阶段。
enum UpdateStage {
  /// 查询本机安装包。
  cache,

  /// 正在下载。
  download,

  /// 校验文件、签名与版本。
  verify,

  /// 等待系统安装器。
  install,
}

/// 更新请求使用独立客户端，仅在用户操作时访问公开仓库。
class AppUpdates {
  /// 可注入独立的测试客户端与缓存目录。
  AppUpdates({
    Dio? client,
    this.cache = getTemporaryDirectory,
    this.removeOld = _removeOld,
  }) : _client =
           client ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 30),
               headers: {'User-Agent': 'CC-Helper-Android'},
             ),
           );

  final Dio _client;

  /// 应用私有缓存根目录。
  final Future<Directory> Function() cache;

  /// 仅用于回收旧包，不参与本次下载文件的清理。
  final Future<void> Function(File) removeOld;
  static Future<void> _removeOld(File file) async => file.delete();

  final _cleanupFailures = <String>{};

  /// 最近一次回收失败的缓存文件名，不记录私有目录路径。
  Set<String> get cleanupFailures => Set.unmodifiable(_cleanupFailures);

  Future<void> _cleanCache(Directory dir) async {
    _cleanupFailures.clear();
    try {
      await for (final old in dir.list(followLinks: false)) {
        if (old is! File) continue;
        try {
          if (old.path.endsWith('.apk') ||
              DateTime.now().difference(await old.lastModified()).inDays >= 1) {
            await removeOld(old);
          }
        } on Exception {
          _cleanupFailures.add(old.uri.pathSegments.last);
        }
      }
    } on FileSystemException {
      _cleanupFailures.add('updates/');
    }
  }

  CancelToken? _request;

  /// 读取 Android 内部版本码，用于应用内更新比较。
  Future<String> installedVersion() async {
    final version = await _channel.invokeMethod<String>('version');
    if (version == null) throw const FormatException('无法读取当前版本。');
    return version;
  }

  /// 查询最新正式版，GitHub 自动排除草稿与预发布版。
  Future<AndroidRelease?> check(String current) async {
    try {
      final response = await _client.get<Object?>(
        'https://api.github.com/repos/$_repo/releases/latest',
        options: Options(followRedirects: false),
        cancelToken: _request = CancelToken(),
      );
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw const FormatException('无法读取 GitHub 版本信息，请稍后重试。');
      }
      return AndroidRelease.newerThan(data, int.parse(current.split('+').last));
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) {
        throw const FormatException('GitHub 暂未发布正式版。');
      }
      if (error.response?.statusCode == 403 ||
          error.response?.statusCode == 429) {
        throw const FormatException('GitHub 暂时限制了请求，请稍后再试。');
      }
      rethrow;
    }
  }

  /// 只从固定仓库下载选中的包。完成后原子改名，授权返回时可复用并重新校验。
  Future<void> prepare(
    AndroidRelease release,
    void Function(int) progress, {
    void Function(UpdateStage)? onStage,
  }) async {
    onStage?.call(UpdateStage.cache);
    final token = _request = CancelToken();
    final root = await cache();
    final dir = await Directory('${root.path}/updates').create(recursive: true);
    final file = File('${dir.path}/${release.sha256}.apk');
    if (!await file.exists()) {
      await _cleanCache(dir);
      final part = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.part',
      );
      final tag = Uri.encodeComponent(release._tag);
      try {
        onStage?.call(UpdateStage.download);
        await _client.download(
          'https://github.com/$_repo/releases/download/$tag/${release.apk}',
          part.path,
          cancelToken: token,
          onReceiveProgress: (received, _) {
            if (received > release.size) {
              token.cancel('size');
            } else {
              progress(received * 100 ~/ release.size);
            }
          },
        );
        if (await part.length() != release.size) {
          throw const FormatException('安装包下载不完整，请重新下载。');
        }
        await part.rename(file.path);
      } finally {
        if (await part.exists()) await part.delete();
      }
    }
    if (token.isCancelled) throw token.cancelError!;
    onStage?.call(UpdateStage.verify);
    final valid = await _channel.invokeMethod<bool>('verify', {
      'sha256': release.sha256,
      'version': release.version.split('+').first,
      'versionCode': release.versionCode,
    });
    if (valid != true) {
      if (await file.exists()) await file.delete();
      throw const FormatException('安装包校验失败，请确认版本和签名与当前应用匹配。');
    }
    onStage?.call(UpdateStage.install);
  }

  /// 首次可能进入来源授权页，已授权时由 Android 显示安装确认。
  Future<String?> install(AndroidRelease release) =>
      _channel.invokeMethod<String>('install', release.sha256);

  /// 取消用户发起的下载。
  void cancel() => _request?.cancel();

  /// 离开页面时停止网络请求。
  void dispose() {
    cancel();
    _client.close(force: true);
  }
}
