import java.io.File

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.jolly.jolly"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "30.0.16248370"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.jolly.jolly"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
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
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.20.0")
}

flutter {
    source = "../.."
}

// Build Rust jolly_core shared libraries for Android ABIs via NDK clang
val rustDir = rootProject.file("../rust")
val jniLibsDir = file("src/main/jniLibs")

val buildRustJollyCore by tasks.registering {
    group = "rust"
    description = "Compile jolly_core Rust crate for Android ABIs"
    doLast {
        val sdkDir = android.sdkDirectory
        val ndkDir = File(sdkDir, "ndk/30.0.16248370")
        val isWin = System.getProperty("os.name").lowercase().contains("win")
        val hostTag = if (isWin) "windows-x86_64" else "linux-x86_64"
        val toolchainBin = File(ndkDir, "toolchains/llvm/prebuilt/$hostTag/bin")
        val cmdExt = if (isWin) ".cmd" else ""
        val exeExt = if (isWin) ".exe" else ""

        data class TargetAbi(val rustTarget: String, val abi: String, val clangPrefix: String)
        val targets = listOf(
            TargetAbi("aarch64-linux-android", "arm64-v8a", "aarch64-linux-android24-clang"),
            TargetAbi("armv7-linux-androideabi", "armeabi-v7a", "armv7a-linux-androideabi24-clang"),
            TargetAbi("x86_64-linux-android", "x86_64", "x86_64-linux-android24-clang")
        )

        for (t in targets) {
            val linker = File(toolchainBin, "${t.clangPrefix}$cmdExt").absolutePath
            val ar = File(toolchainBin, "llvm-ar$exeExt").absolutePath
            val envKeyTarget = t.rustTarget.uppercase().replace("-", "_")
            val ccKey = "CC_${t.rustTarget.replace("-", "_")}"
            val arKey = "AR_${t.rustTarget.replace("-", "_")}"

            val pb = ProcessBuilder("cargo", "build", "--release", "--target", t.rustTarget)
            pb.directory(rustDir)
            pb.inheritIO()
            val env = pb.environment()
            env["CARGO_TARGET_${envKeyTarget}_LINKER"] = linker
            env[ccKey] = linker
            env[arKey] = ar
            val exitCode = pb.start().waitFor()
            if (exitCode != 0) {
                throw GradleException("cargo build failed for ${t.rustTarget} with exit code $exitCode")
            }

            val soSrc = File(rustDir, "target/${t.rustTarget}/release/libjolly_core.so")
            val abiDir = File(jniLibsDir, t.abi)
            abiDir.mkdirs()
            soSrc.copyTo(File(abiDir, "libjolly_core.so"), overwrite = true)
        }
    }
}

tasks.named("preBuild") {
    dependsOn(buildRustJollyCore)
}
