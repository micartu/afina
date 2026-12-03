# Keep the serialized API DTOs readable by kotlinx.serialization
-keepclassmembers class com.bearmoni.afina.data.remote.** {
    *** Companion;
}
-keepclasseswithmembers class com.bearmoni.afina.data.remote.** {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep,includedescriptorclasses class com.bearmoni.afina.**$$serializer { *; }

# OkHttp
-dontwarn okhttp3.**
-dontwarn okio.**

# pdfbox-android reads JPEG2000 images through JP2Android, which is an optional
# dependency; without it those images are skipped. The statement import only
# reads the text layer, so the decoder is never on the path we call.
-dontwarn com.gemalto.jp2.**
