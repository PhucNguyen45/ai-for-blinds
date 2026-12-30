import java.net.URI
import java.security.MessageDigest

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "vn.nckh.tnpvision"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "vn.nckh.tnpvision"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Mô hình nhận giọng đã nén gzip sẵn và được đọc bằng openFd: không nén lại trong APK.
    androidResources {
        noCompress += "bin"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            // Luật giữ lại lớp gọi qua JNI (xem proguard-rules.pro): thiếu thì bản release treo khi mở.
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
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

// Mô hình nhận giọng nói tiếng Việt của tinyasr (Apache-2.0) và Silero VAD (MIT), khoảng 39 MB, không để trong git.
// Tải một lần ở lần build đầu, kiểm mã SHA-256. Phải cùng commit với native/tnp_asr/Cargo.toml.
val taiMoHinhGiongNoi by tasks.registering {
    val goc = "https://raw.githubusercontent.com/dkaraush/tinyasr/c2e03f26442ab2e4b9e14c3919a85eede2f86d84/models"
    val tep = mapOf(
        "vi.tzf" to "3181dd5e2382c447fb09e204b90dd43f5cf93d44dab32ee20bb2b162cee139bb",
        "silero_vad.onnx" to "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13",
    )
    val thuMuc = layout.projectDirectory.dir("src/main/assets/asr").asFile
    inputs.property("tep", tep)
    outputs.files(tep.keys.map { File(thuMuc, "$it.bin") })
    doLast {
        fun ma(f: File) = MessageDigest.getInstance("SHA-256").digest(f.readBytes()).joinToString("") { "%02x".format(it) }
        thuMuc.mkdirs()
        for ((ten, sha) in tep) {
            val dich = File(thuMuc, "$ten.bin")
            if (dich.exists() && ma(dich) == sha) continue
            logger.lifecycle("Đang tải mô hình nhận giọng nói $ten ...")
            val tam = File(thuMuc, "$ten.tai")
            URI("$goc/$ten.gz").toURL().openStream().use { v -> tam.outputStream().use { v.copyTo(it) } }
            check(ma(tam) == sha) { "Tệp $ten tải về bị sai, hãy build lại." }
            dich.delete()
            check(tam.renameTo(dich)) { "Không ghi được $dich" }
        }
    }
}
tasks.named("preBuild") { dependsOn(taiMoHinhGiongNoi) }
