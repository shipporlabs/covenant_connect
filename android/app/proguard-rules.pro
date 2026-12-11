# Flutter references Play Core for deferred components, which this app
# doesn't use; without this R8 fails on the missing classes.
-dontwarn com.google.android.play.core.**

# v4.1 Paystack card sheet (paystack_flutter_sdk) — keep its classes when
# R8 shrinks the release build.
-keep class com.paystack.** { *; }
-dontwarn com.paystack.**

-dontwarn org.bouncycastle.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**
-dontwarn org.slf4j.**
