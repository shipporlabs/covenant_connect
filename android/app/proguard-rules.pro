# Flutter references Play Core for deferred components, which this app
# doesn't use; without this R8 fails on the missing classes.
-dontwarn com.google.android.play.core.**

# v4.1 Paystack card sheet (paystack_flutter_sdk) — keep its classes when
# R8 shrinks the release build.
-keep class com.paystack.** { *; }
-dontwarn com.paystack.**

# Paystack's SDK brings in OkHttp, which mentions optional TLS and logging
# libraries the app doesn't ship. Tell R8 they're meant to be missing.
-dontwarn org.bouncycastle.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**
-dontwarn org.slf4j.**

# Paystack's SDK reads its network responses by reflection — keep the
# models and annotations R8 would otherwise rename.
-keep class co.paystack.** { *; }
-dontwarn co.paystack.**
-keepattributes Signature, *Annotation*, InnerClasses, EnclosingMethod
-keep class kotlinx.serialization.** { *; }
-keepclassmembers class * { @kotlinx.serialization.SerialName <fields>; }
-keep class com.google.gson.** { *; }
-keepclassmembers,allowobfuscation class * { @com.google.gson.annotations.SerializedName <fields>; }
-keep class retrofit2.** { *; }
-dontwarn retrofit2.**
