plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.moalliq.app"
    // libvlc-all 3.7.8 AAR metadata requires compiling against API 36.
    // targetSdk stays 35 below so runtime behavior does not change.
    compileSdk = 36

    defaultConfig {
        applicationId = "com.moalliq.app"
        minSdk = 26
        targetSdk = 35
        versionCode = 23
        versionName = "3.4.0"
        vectorDrawables { useSupportLibrary = true }
    }

    // libVLC ships large native libraries for every ABI. Build one APK per
    // ARM ABI instead of a universal APK so each published file stays light:
    // arm64-v8a for modern phones/TVs and armeabi-v7a for older 32-bit TVs.
    splits {
        abi {
            isEnable = true
            reset()
            include("arm64-v8a", "armeabi-v7a")
            isUniversalApk = false
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
        }
        release {
            // No signing config is committed. CI produces an unsigned release APK;
            // the debug APK is directly installable for device testing.
            isMinifyEnabled = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true }
    packaging {
        resources.excludes += setOf("/META-INF/{AL2.0,LGPL2.1}")
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.12.01")
    implementation(composeBom)
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")

    // Android engine: Media3 / ExoPlayer (HLS + progressive + DASH).
    implementation("androidx.media3:media3-exoplayer:1.5.1")
    implementation("androidx.media3:media3-exoplayer-hls:1.5.1")
    implementation("androidx.media3:media3-ui:1.5.1")

    // VLC engine: libVLC for streams ExoPlayer cannot open (raw TS, odd auth gates).
    implementation("org.videolan.android:libvlc-all:3.7.8")
}
