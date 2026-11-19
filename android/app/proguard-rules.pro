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
