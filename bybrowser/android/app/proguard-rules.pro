# Giữ nguyên các lớp JNI / plugin cần thiết khi bật R8 minify.
-keep class com.dtdung.bybrowser.** { *; }
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
