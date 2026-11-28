plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.mygo.cloudmusic"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Same application id as the Compose build: an update installs over it,
        // inheriting files/library/<uid>.json and the login cookie.
        applicationId = "dev.mygo.cloudmusic"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0-mobile"
    }

    signingConfigs {
        // Point the built-in debug config at a project-local key: the machine-wide
        // debug keystore has no AndroidDebugKey alias.
        getByName("debug") {
            storeFile = file("keystore/debug.jks")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }

    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("debug")
            isShrinkResources = false
        }
        release {
            isMinifyEnabled = false
            isShrinkResources = false
            // The project-local key is the one the existing install was signed
            // with; a release build has to carry the same signature to update it.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Playback keeps the native ExoPlayer kernel from the Compose app.
    implementation("androidx.media3:media3-exoplayer:1.4.1")
    implementation("androidx.media3:media3-datasource:1.4.1")
    implementation("androidx.media3:media3-database:1.4.1")

    // MediaSessionCompat + MediaStyle notification: lock screen, Bluetooth
    // buttons and the system transport controls all drive the same Audio.
    implementation("androidx.media:media:1.7.0")

    // Real alac files fail on the phone's own decoders, so the upload stream is
    // decoded in-app by this pure-Java decoder, exactly as the Compose build did.
    implementation("com.tianscar.javasound:javasound-alac:0.2.3")

    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
}

flutter {
    source = "../.."
}
