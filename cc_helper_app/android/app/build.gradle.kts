// ============================================================================
// app 模块构建配置（批 0 落定 · Android 工程配置基线）
// 唯一依据：docs/android/architecture/development-plan.md §1.2「Android 工程配置基线」
//
// 基线逐项（§1.2 原表）：
//   | 项                    | 值                                              |
//   | compileSdk            | 37（flutter_local_notifications v23 前提）        |
//   | targetSdk             | 36                                              |
//   | minSdk                | 26（AD-013 兼容底线）                            |
//   | 屏幕方向              | portrait 锁定（见 AndroidManifest.xml）          |
//   | 权限声明              | 见 AndroidManifest.xml（§1.2 第 4 行）           |
//   | 备份规则              | allowBackup 保留 + 排除密钥文件（见 res/xml/）    |
//   | Force Dark            | android:forceDarkAllowed="false"（见 manifest）  |
//
// ⚠️ **不用 flutter.compileSdkVersion / flutter.minSdkVersion / flutter.targetSdkVersion**：
//    Flutter 3.50.1 的默认值是 36 / 24 / 36，与 §1.2 基线不符（minSdk 24 ≠ 26，
//    compileSdk 36 < 37 触发 flutter_local_notifications v23 的前提告警）。
//    故此处**显式**写死基线值，使配置来源唯一、可审计。
// ============================================================================

import java.io.IOException
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.cchelper.app"
    // §1.2：compileSdk 37（flutter_local_notifications 23.0.3 前提：compileSdk ≥ 37）
    compileSdk = 37
    ndkVersion = flutter.ndkVersion
    externalNativeBuild.cmake {
        path = file("src/main/cpp/CMakeLists.txt")
        version = "3.22.1"
    }

    // GitHub 直接分发 APK。压缩原生库，安装时由 Android 解压本机所需的架构。
    packaging.jniLibs {
        useLegacyPackaging = true
        // 分包时语音插件会额外带入 32 位 x86 库，Flutter 正式版没有对应引擎。
        excludes += "lib/x86/**"
    }
    // 仅构建通用 APK，供应用内更新和固定下载链接使用。
    splits.abi.isUniversalApk = true

    compileOptions {
        // §1.3 flutter_local_notifications 23.0.3 前提：core library desugaring
        // （插件 README「Gradle setup」：v10+ 依赖 desugaring 支持定时通知向后兼容）。
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    if (providers.gradleProperty("offlineBench").orNull == "true") {
        require(providers.gradleProperty("localBench").orNull == "true")
        sourceSets.getByName("debug").manifest.srcFile("src/offlineBench/AndroidManifest.xml")
    }

    defaultConfig {
        externalNativeBuild.cmake {
            abiFilters += "arm64-v8a"
            arguments += listOf(
                "-DANDROID_STL=c++_static",
                "-DCMAKE_BUILD_TYPE=Release",
                "-DCC_SOURCE_CACHE=" + providers.environmentVariable("CC_SOURCE_CACHE").orNull.orEmpty(),
                "-DCC_NATIVE_OFFLINE=" + gradle.startParameter.isOffline,
            )
            targets += "cc_local"
        }
        // 应用 id：计划 §1.2 未指定 → 按仓库约定取 `com.cchelper.app`
        // （org=com.cchelper 与 `flutter create --org` 一致；**待主理人/用户确认**）。
        val widgetTestApp = providers.gradleProperty("widgetTestApp").orNull == "true"
        val localBench = providers.gradleProperty("localBench").orNull == "true"
        require(!localBench || !widgetTestApp)
        manifestPlaceholders["appLabel"] = when {
            localBench -> "CC 推理测试"
            widgetTestApp -> "CC 测试版"
            else -> "CC"
        }
        applicationId = when {
            localBench -> "com.cchelper.app.localbench"
            widgetTestApp -> "com.cchelper.app.widgettest"
            else -> "com.cchelper.app"
        }
        testInstrumentationRunner = "com.cchelper.app.widget.WidgetRenderInstrumentation"
        // §1.2：minSdk 26（AD-013 兼容底线；<API 26 存量占比已吸收，见计划 §5 未核项⑥）
        minSdk = 26
        // §1.2：targetSdk 36
        targetSdk = 36
        // flutter_local_notifications 23.0.3 README：multiDexEnabled true（插件要求）
        multiDexEnabled = true
        // 旧版的内部版本码是 19。无构建号时 Flutter 默认传 1。
        val releaseName = flutter.versionName
        val alpha = requireNotNull(Regex("""0[.]0[.]([0-9]{4})-alpha""").matchEntire(releaseName)) {
            "版本名应为 0.0.0001-alpha 格式"
        }.groupValues[1].toInt()
        require(alpha > 0)
        versionCode = 19 + alpha
        versionName = releaseName
    }

    // 没有正式密钥也能同步工程、构建 debug 和运行单元测试。release 禁止回退。
    val keyFile = rootProject.file("key.properties")
    val keys = Properties()
    val hasReleaseKey = try {
        if (keyFile.isFile) keyFile.inputStream().use { keys.load(it) }
        listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
            .all { !keys.getProperty(it).isNullOrBlank() }
    } catch (_: IOException) {
        false
    } catch (_: IllegalArgumentException) {
        false
    }
    val releaseSigning = signingConfigs.create("release") {
        if (hasReleaseKey) {
            storeFile = rootProject.file(keys.getProperty("storeFile"))
            storePassword = keys.getProperty("storePassword")
            keyAlias = keys.getProperty("keyAlias")
            keyPassword = keys.getProperty("keyPassword")
        }
    }
    // 检查真实依赖图中的发布任务，覆盖 assemble、bundle 以及缩写命令。
    tasks.matching { it.name == "preReleaseBuild" }.configureEach {
        doFirst {
            if (!hasReleaseKey) {
                throw GradleException(
                    "缺少或无法读取正式签名配置 android/key.properties，无法构建正式包。" +
                        "请提供 storeFile、storePassword、keyAlias、keyPassword。"
                )
            }
        }
    }

    buildTypes {
        release {
            signingConfig = releaseSigning
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    implementation("androidx.health.connect:connect-client:1.1.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.7.3")
    // §1.3 flutter_local_notifications 23.0.3 前提：core library desugaring 依赖
    // （版本与插件自身 android/build.gradle.kts 中声明的 2.1.4 保持一致）。
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
