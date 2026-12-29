import java.util.Base64

plugins {
    id("com.android.application")
    id("com.google.gms.google-services") apply false
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val firebaseConfig = file("google-services.json")
val dartDefines = providers.gradleProperty("dart-defines").orNull
    ?.split(',')
    ?.map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
    ?: emptyList()
val pushEnabled = dartDefines.contains("FIREBASE_PUSH_ENABLED=true")
val adminApp = dartDefines.contains("ADMIN_APP=true")
val ownerApp = dartDefines.contains("OWNER_APP=true")
if (adminApp && ownerApp) {
    throw GradleException("Select only one app type.")
}
if (adminApp && pushEnabled) {
    throw GradleException("The admin app does not support background push notifications.")
}
if (pushEnabled && !ownerApp && !firebaseConfig.isFile) {
    throw GradleException("Firebase push builds require android/app/google-services.json for native background initialization.")
}
if (firebaseConfig.isFile && !adminApp && !ownerApp) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    namespace = "com.example.pg_connect"
    compileSdk = 37
    compileSdkMinor = 1
    ndkVersion = flutter.ndkVersion
    buildFeatures {
        resValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = when {
            adminApp -> "com.example.pg_connect.admin"
            ownerApp -> "com.example.pg_connect.owner"
            else -> "com.example.pg_connect"
        }
        manifestPlaceholders["appLabel"] = when {
            adminApp -> "PG Connect Admin"
            ownerApp -> "PG Connect Owner"
            else -> "pg_connect"
        }
        if (ownerApp && pushEnabled) {
            fun requiredDefine(name: String): String {
                val value = dartDefines.firstOrNull { it.startsWith("$name=") }?.substringAfter('=')
                if (value.isNullOrBlank()) throw GradleException("$name is required for owner background push.")
                return value
            }
            resValue("string", "google_app_id", requiredDefine("FIREBASE_ANDROID_APP_ID"))
            resValue("string", "google_api_key", requiredDefine("FIREBASE_ANDROID_API_KEY"))
            resValue("string", "gcm_defaultSenderId", requiredDefine("FIREBASE_MESSAGING_SENDER_ID"))
            resValue("string", "project_id", requiredDefine("FIREBASE_PROJECT_ID"))
        }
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

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    // Keep transitive serialization libraries on the version with bounded JSON nesting.
    implementation(platform("org.jetbrains.kotlinx:kotlinx-serialization-bom:1.13.0"))
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
