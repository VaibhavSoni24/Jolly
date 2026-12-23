# Keep ONNX Runtime classes accessed via JNI
-keep class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**

# Keep Jolly native/audio service classes
-keep class com.jolly.jolly.** { *; }
-keep class com.ryanheise.audioservice.** { *; }

# Keep youtubedl-android (yt-dlp + ffmpeg + Apache Commons Compress)
-keep class com.yausername.** { *; }
-keep class org.apache.commons.compress.** { *; }
-keep class org.tukaani.** { *; }
-dontwarn com.yausername.**
-dontwarn org.apache.commons.compress.**
-dontwarn org.tukaani.**
