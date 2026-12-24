group = "com.convora.offline_speech"
version = "1.0"

plugins {
    id("com.android.library")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

android {
    namespace = "com.convora.offline_speech"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    defaultConfig {
        minSdk = 24
        externalNativeBuild {
            cmake {
                // 32-bit phones don't have the memory for the model.
                abiFilters += "arm64-v8a"
                arguments += "-DANDROID_STL=c++_shared"
                targets += listOf(
                    "offline_speech",
                    "ggml-cpu-android_armv8.0_1",
                    "ggml-cpu-android_armv8.2_1",
                    "ggml-cpu-android_armv8.2_2",
                    "ggml-cpu-android_armv8.6_1",
                    "ggml-cpu-android_armv9.0_1",
                    "ggml-cpu-android_armv9.2_1",
                    "ggml-cpu-android_armv9.2_2",
                )
            }
        }
    }

    externalNativeBuild {
        cmake {
            path = file("../src/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
