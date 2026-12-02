# youtubedl-android (yt-dlp + FFmpeg) không kèm luật R8 của riêng nó.
# Thiếu các luật dưới đây, bản release lỗi INIT_FAILED khi khởi động yt-dlp:
# - commons-compress (giải nén Python) tạo các lớp ZIP extra field bằng
#   Class.newInstance() -> R8 xoá constructor không tham số -> unzip lỗi.
# - YoutubeDL tạo Jackson ObjectMapper ngay khi nạp lớp; Jackson dùng reflection.
-keep class com.yausername.** { *; }
-keep class org.apache.commons.compress.archivers.zip.** { *; }
-keep class com.fasterxml.jackson.** { *; }
-keepattributes Signature,*Annotation*,EnclosingMethod,InnerClasses

-dontwarn com.fasterxml.jackson.**
-dontwarn org.apache.commons.compress.**
-dontwarn java.beans.**
