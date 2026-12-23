plugins {
    id("com.android.application")
    id("kotlin-android")
    id("com.google.devtools.ksp")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}


val webauthnKotlinVer = "1.1.3"
val biometricVer = "1.1.0"
val fragmentKtxVer = "1.8.9"
val roomVer = "2.8.4"
val retrofitVer = "3.0.0"
val okhttpVer = "5.3.2"

val coreKtxVer = "1.15.0"
val coroutinesVer = "1.11.0"

android {
    namespace = "com.example.flutter_sample_apps"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.flutter_sample_apps"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        multiDexEnabled = true
        minSdk = 30
        targetSdk = 36
        buildToolsVersion = "34.0.0"
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    packaging {
        resources {
            // Shipped by several OkHttp artifacts and jspecify; not needed at runtime.
            excludes += "META-INF/versions/9/OSGI-INF/MANIFEST.MF"
        }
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
    api("com.linecorp:webauthn-kotlin:$webauthnKotlinVer")

    api("androidx.biometric:biometric:$biometricVer")
    api("androidx.fragment:fragment-ktx:$fragmentKtxVer")

    implementation("androidx.room:room-runtime:$roomVer")
    implementation("androidx.room:room-ktx:$roomVer")
    ksp("androidx.room:room-compiler:$roomVer")

    implementation("com.squareup.retrofit2:retrofit:$retrofitVer")
    implementation("com.squareup.retrofit2:converter-gson:$retrofitVer")
    implementation("com.squareup.okhttp3:okhttp:$okhttpVer")
    implementation("com.squareup.okhttp3:logging-interceptor:$okhttpVer")
    implementation("com.squareup.okhttp3:okhttp-urlconnection:$okhttpVer")
    implementation("androidx.core:core-ktx:$coreKtxVer")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:$coroutinesVer")
}

flutter {
    source = "../.."
}
