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

        val reqPlats = (project.findProperty("target-platform") as? String)?.split(",")?.toSet()
        if (reqPlats != null && reqPlats.isNotEmpty()) {
            val abiMap = mapOf(
                "android-arm64" to "arm64-v8a",
                "android-arm" to "armeabi-v7a",
                "android-x64" to "x86_64"
            )
            val abis = reqPlats.mapNotNull { abiMap[it] }
            if (abis.isNotEmpty()) {
                ndk {
                    abiFilters += abis
                }
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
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
    implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
    implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1")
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

        data class TargetAbi(val rustTarget: String, val abi: String, val clangPrefix: String, val sysrootArch: String, val flutterPlat: String)
        val allTargets = listOf(
            TargetAbi("aarch64-linux-android", "arm64-v8a", "aarch64-linux-android24-clang", "aarch64-linux-android", "android-arm64"),
            TargetAbi("armv7-linux-androideabi", "armeabi-v7a", "armv7a-linux-androideabi24-clang", "arm-linux-androideabi", "android-arm"),
            TargetAbi("x86_64-linux-android", "x86_64", "x86_64-linux-android24-clang", "x86_64-linux-android", "android-x64")
        )
        val reqPlats = (project.findProperty("target-platform") as? String)?.split(",")?.toSet()
        val targets = if (reqPlats != null && reqPlats.isNotEmpty()) {
            allTargets.filter { it.flutterPlat in reqPlats }
        } else {
            allTargets
        }

        val cmakeBin = File(sdkDir, "cmake/3.22.1/bin")
        val ninjaExe = File(cmakeBin, if (isWin) "ninja.exe" else "ninja").absolutePath
        val baseToolchain = File(ndkDir, "build/cmake/android.toolchain.cmake").absolutePath.replace("\\", "/")
        val sysrootDir = File(ndkDir, "toolchains/llvm/prebuilt/$hostTag/sysroot").absolutePath.replace("\\", "/")

        for (t in targets) {
            val linker = File(toolchainBin, "${t.clangPrefix}$cmdExt").absolutePath
            val ar = File(toolchainBin, "llvm-ar$exeExt").absolutePath
            val envKeyTarget = t.rustTarget.uppercase().replace("-", "_")
            val rustTripleUnder = t.rustTarget.replace("-", "_")
            val ccKey = "CC_$rustTripleUnder"
            val cxxKey = "CXX_$rustTripleUnder"
            val arKey = "AR_$rustTripleUnder"
            val clangPlus = File(toolchainBin, "${t.clangPrefix}++$cmdExt").absolutePath

            val wrapperDir = File(rustDir, "target")
            wrapperDir.mkdirs()
            val wrapperFile = File(wrapperDir, "${t.abi}-toolchain.cmake")
            wrapperFile.writeText(
                """
                set(ANDROID_ABI "${t.abi}")
                set(ANDROID_PLATFORM "android-24")
                set(ANDROID_STL "c++_shared")
                include("$baseToolchain")
                """.trimIndent()
            )
            val wrapperPath = wrapperFile.absolutePath.replace("\\", "/")

            val pb = ProcessBuilder("cargo", "build", "--release", "--features", "whisper", "--target", t.rustTarget)
            pb.directory(rustDir)
            pb.inheritIO()
            val env = pb.environment()
            env["PATH"] = "${cmakeBin.absolutePath}${File.pathSeparator}${toolchainBin.absolutePath}${File.pathSeparator}${env["PATH"] ?: ""}"
            env["LIBCLANG_PATH"] = toolchainBin.absolutePath
            env["BINDGEN_EXTRA_CLANG_ARGS_$rustTripleUnder"] = "--sysroot=$sysrootDir"
            env["CARGO_TARGET_${envKeyTarget}_LINKER"] = linker
            env[ccKey] = linker
            env[cxxKey] = clangPlus
            env[arKey] = ar
            env["ANDROID_NDK_HOME"] = ndkDir.absolutePath
            env["CMAKE_TOOLCHAIN_FILE"] = wrapperPath
            env["CMAKE_TOOLCHAIN_FILE_$rustTripleUnder"] = wrapperPath
            env["CMAKE_GENERATOR"] = "Ninja"
            env["CMAKE_MAKE_PROGRAM"] = ninjaExe
            val exitCode = pb.start().waitFor()
            if (exitCode != 0) {
                throw GradleException("cargo build failed for ${t.rustTarget} with exit code $exitCode")
            }

            val soSrc = File(rustDir, "target/${t.rustTarget}/release/libjolly_core.so")
            val abiDir = File(jniLibsDir, t.abi)
            abiDir.mkdirs()
            soSrc.copyTo(File(abiDir, "libjolly_core.so"), overwrite = true)
            val cppShared = File(ndkDir, "toolchains/llvm/prebuilt/$hostTag/sysroot/usr/lib/${t.sysrootArch}/libc++_shared.so")
            if (cppShared.exists()) {
                cppShared.copyTo(File(abiDir, "libc++_shared.so"), overwrite = true)
            }
        }
    }
}

tasks.named("preBuild") {
    dependsOn(buildRustJollyCore)
}
