import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// key.properties (không commit) -> ký release bằng keystore riêng; không có thì dùng debug key.
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val hasReleaseKey = keyProps.getProperty("storeFile") != null

android {
    namespace = "com.personal.bepnha"
    compileSdk = maxOf(flutter.compileSdkVersion, 37) // flutter_local_notifications yêu cầu >= 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.personal.bepnha"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Bắt buộc cho flutter_local_notifications (java.time trên API thấp).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

// Sau assembleRelease, sao chép APK thành BepNhaAI.apk cạnh app-release.apk
// (không làm hỏng cơ chế tìm APK mặc định của Flutter CLI).
tasks.configureEach {
    if (name == "assembleRelease") {
        doLast {
            val outputs = rootProject.layout.buildDirectory.dir("app/outputs").get().asFile
            val src = File(outputs, "apk/release/app-release.apk")
            val dstDir = File(outputs, "flutter-apk")
            if (src.exists()) {
                dstDir.mkdirs()
                src.copyTo(File(dstDir, "BepNhaAI.apk"), overwrite = true)
            }
        }
    }
}
