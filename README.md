# CC for Android

CC is a Flutter application for Android. Product and engineering documentation is under [`docs/android/`](docs/android/), and the app source is in [`cc_helper_app/`](cc_helper_app/).

## 下载安装和更新

支持 Android 8.0 及以上。用手机[下载最新版 CC-Android.apk](https://github.com/LXHeart/CC-Helper-Android/releases/latest/download/CC-Android.apk)，打开下载的文件并按系统提示安装。各版本的更新说明见 [GitHub Releases](https://github.com/LXHeart/CC-Helper-Android/releases)。

**首次安装正式版**时，如果手机上装有调试签名的旧版，Android 会因签名不同而拒绝覆盖安装。需先卸载旧版，卸载会清除应用本地数据。

当前正式版使用 `0.0.NNNN-alpha` 版本号，alpha 就是正式发布。打开 **设置 → 隐私与关于 → 检查更新**，有新版本时点 **立即更新**。在 `0.0.0001-alpha` 中，这一栏叫「关于与数据说明」。首次使用时按系统提示允许 CC 安装应用，返回后点 **继续安装**，再由 Android 确认更新。只认识旧 `v0.2.x+构建号` 标签的版本无法自动升级，需要手动安装一次 APK，之后恢复正常。发布步骤见 [客户端说明](cc_helper_app/README.md#发布到-github-releases)。

## Start here

Install Flutter and Dart, then run these commands from the repository root:

```bash
cd cc_helper_app
flutter pub get
cd ..
npm test
npm run check
```

`npm test` runs the Flutter test suite. `npm run check` runs static analysis, Flutter tests, and the design-token and color guards. These checks do not build an APK or replace device acceptance.

For a debug APK, run `flutter build apk --debug` from `cc_helper_app/`. See [`cc_helper_app/README.md`](cc_helper_app/README.md) for development commands and [`docs/README.md`](docs/README.md) for the documentation index.

## Compatibility fixtures

`cc_helper_app/tool/l1_golden/` contains legacy pure-JavaScript business-rule sources, their Node fixture generator, and checked-in fixtures used to compare the Android port with historical behavior. This is test data and a compatibility harness; the repository no longer contains a WeChat Mini Program application. Local IDE configuration files, if present from an earlier checkout, remain ignored.
