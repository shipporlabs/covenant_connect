# Flutter references Play Core for deferred components, which this app
# doesn't use; without this R8 fails on the missing classes.
-dontwarn com.google.android.play.core.**
