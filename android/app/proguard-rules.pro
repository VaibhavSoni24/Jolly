# Keep ONNX Runtime classes accessed via JNI from libonnxruntime4j_jni.so
-keep class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**

# Keep Jolly native/audio service classes
-keep class com.jolly.jolly.** { *; }
-keep class com.ryanheise.audioservice.** { *; }

# Keep youtubedl-android (yt-dlp + ffmpeg)
-keep class com.yausername.** { *; }
-dontwarn com.yausername.**
