import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // Firebase: đọc android/app/google-services.json (đã chặn Git, tải từ Firebase Console).
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Thông tin ký bản phát hành: android/key.properties (đã chặn Git, mẫu ở key.properties.example).
// Mật khẩu chỉ nằm trong file đó, không ghi vào đây. Không có file thì bản debug vẫn build bình thường.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}

fun keystoreValue(name: String): String =
    keystoreProperties.getProperty(name)?.trim()?.takeIf { it.isNotEmpty() }
        ?: throw GradleException("android/key.properties thiếu dòng \"$name\" (xem key.properties.example)")

android {
    namespace = "com.caphego.caphe_go"
    // flutter_local_notifications 23 cần compile với Android SDK 37 (mặc định của Flutter là 36).
    // Chỉ đổi SDK để compile; minSdk / targetSdk giữ nguyên nên máy Android cũ vẫn cài được.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Gói flutter_local_notifications (hiện thông báo khi app đang mở) bắt buộc bật desugaring.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        // Trùng Bundle ID bản iOS và app Android đã đăng ký trong Firebase (google-services.json).
        // namespace (gói mã Kotlin) vẫn là com.caphego.caphe_go, không cần đổi.
        applicationId = "com.caphego.capheGo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreValue("keyAlias")
                keyPassword = keystoreValue("keyPassword")
                // Đường dẫn tính từ android/app/ (vd ../upload-keystore.jks) hoặc đường dẫn tuyệt đối.
                storeFile = file(keystoreValue("storeFile"))
                storePassword = keystoreValue("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // Chỉ ký bằng khóa phát hành; không bao giờ rơi về khóa debug.
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// Build release (flutter build apk / appbundle, flutter run --release) mà chưa có key.properties: dừng ngay, báo rõ.
val missingKeystoreMessage =
    "Chưa có android/key.properties nên không ký được bản phát hành. " +
        "Chép android/key.properties.example thành key.properties rồi điền thông tin khóa."
val hasKeystoreProperties = keystorePropertiesFile.exists()
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        if (!hasKeystoreProperties) throw GradleException(missingKeystoreMessage)
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Đi kèm isCoreLibraryDesugaringEnabled ở trên (theo README của flutter_local_notifications).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
