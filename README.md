# CC Helper for Android

CC Helper is a Flutter application for Android. Product and engineering documentation is under [`docs/android/`](docs/android/), and the app source is in [`cc_helper_app/`](cc_helper_app/).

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
