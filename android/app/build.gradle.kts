plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Upload credentials stay in the local user profile, outside the project.
val uploadDir = file(System.getenv("MKPOS_SIGNING_DIR") ?: "${System.getProperty("user.home")}/.mkpos-plus")
val passwordFile = uploadDir.resolve("upload.password")
val uploadStore = uploadDir.resolve("upload.p12")

android {
    namespace = "com.mkpos.mkpos_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.mkpos.plus"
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
        create("upload") {
            storeFile = uploadStore
            storeType = "PKCS12"
            keyAlias = "upload"
            if (passwordFile.isFile) {
                storePassword = passwordFile.readText().trim()
                keyPassword = storePassword
            }
        }
    }
    buildTypes {
        configureEach {
            if (name == "profile" || name == "debug") {
                applicationIdSuffix = ".dev"
            }
        }
        release {
            signingConfig = signingConfigs.getByName("upload")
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
    testImplementation("junit:junit:4.13.2")
}
