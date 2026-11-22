// ============================================================================
// 根构建脚本（批 0 落定）
// 唯一依据：docs/android/architecture/development-plan.md §1.2
//
// 仓库镜像：阿里云前置 + 官方源兜底（理由与实测记录见 settings.gradle.kts 顶部注释）。
// ⚠️ Flutter 引擎产物仓库（download.flutter.io）由 Flutter Gradle 插件自动注入
//    （FlutterPlugin.kt → rootProject.allprojects { repositories.maven { ... } }），
//    本文件**不要**手工重复添加，否则会与其 realm 路径冲突。
// ============================================================================

allprojects {
    repositories {
        // ── 国内镜像前置（阿里云）────────────────────────────────────────
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        // ── 官方源兜底 ──────────────────────────────────────────────────
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
