// ============================================================================
// Android 工程配置基线（批 0 落定）
// 唯一依据：docs/android/architecture/development-plan.md §1.2「Android 工程配置基线」
//
// 网络约束（2026-11-22 主理人预检 + 本席实测）：
//   - `maven.google.com` 直连**超时**（doctor 已证实）→ google() 仓库**必须**用国内镜像前置；
//   - 本席实测 `dl.google.com/dl/android/maven2/` 可直连（200，0.29s），
//     但 `maven.google.com` 主机名超时 —— 两者不是同一入口，故仍按约束走镜像优先；
//   - `maven.aliyun.com` 可达（200，约 6.4s 首字节较慢但稳定）；
//   - `repo1.maven.org` / `plugins.gradle.org` 直连可用（200）→ 作为镜像之后的兜底。
//
// 镜像策略：**阿里云镜像前置 + 官方源兜底**（顺序即优先级，Gradle 按序命中即停）。
//   - `repository/google`      ← 替代 google()（AGP / androidx / desugar_jdk_libs 等）
//   - `repository/public`      ← 替代 mavenCentral()（kotlin / gson / jni 等）
//   - `repository/gradle-plugin` ← 替代 gradlePluginPortal()（插件 marker POM）
//
// 实测镜像覆盖（2026-11-22，均为 200）：
//   - google 镜像：AGP 9.3.1 / 9.1.1、desugar_jdk_libs 2.1.4、androidx.core 1.19.0、
//     com.android.application 插件 marker 9.3.1
//   - public 镜像：kotlin-gradle-plugin 2.4.20、gson 2.12.0
//   - gradle-plugin 镜像：org.jetbrains.kotlin.android 插件 marker 2.4.20
// ⚠️ `dev.flutter.flutter-plugin-loader` marker 在镜像上 404 —— 它由 Flutter SDK 本地
//    `includeBuild` 提供（见下方 includeBuild），**不走网络仓库**，无需镜像覆盖。
// ============================================================================

pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        // ── 国内镜像前置（阿里云）────────────────────────────────────────
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        // ── 官方源兜底（镜像未覆盖时回退；直连可用）─────────────────────
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    // AGP 9.3.1：满足 flutter_local_notifications 23.0.3 的「AGP 9.1.1+」前提
    // （选型报告 §3.2 / 计划 §1.3 前提核验项）。
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")
