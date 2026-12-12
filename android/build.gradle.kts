group = "fr.yofardev.phonon_flutter"
version = "1.0"

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

plugins {
    id("com.android.library")
}

android {
    // The prebuilt runtime (src/main/jniLibs) needs no native build step.
    namespace = "fr.yofardev.phonon_flutter"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
    }

    defaultConfig {
        minSdk = 24

        // Phonon ships arm64-v8a (phones) and x86_64 (emulators) only: there is
        // no 32-bit build, so do not let the app install on 32-bit devices.
        ndk {
            abiFilters += listOf("arm64-v8a", "x86_64")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}
