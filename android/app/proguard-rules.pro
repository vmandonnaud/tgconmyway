# OMW Android R8 keep rules — Phase 10.3.
#
# Philosophy: keep rules are minimal by design. The goal of R8 is size. If a
# shrunk release build crashes with ClassNotFoundException / NoSuchMethodError,
# add a *targeted* keep rule, not a blanket one. Re-validate with a real device
# install, not emulator.

# --- Firebase Android SDK ------------------------------------------------
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# --- FlutterFire plugins (method channels, embedded Dart registrants) ---
-keep class io.flutter.plugins.firebase.** { *; }
-dontwarn io.flutter.plugins.firebase.**

# --- Kotlin / kotlinx metadata (safety net) -----------------------------
-dontwarn kotlinx.**
-keep class kotlin.Metadata { *; }

# --- OkHttp / Retrofit (transitive via Firebase) ------------------------
-dontwarn okhttp3.**
-dontwarn retrofit2.**

# --- Annotations referenced by generated code ---------------------------
-dontwarn javax.annotation.**
-dontwarn org.jetbrains.annotations.**

# --- Play Integrity / App Check -----------------------------------------
-keep class com.google.android.play.core.** { *; }
-dontwarn com.google.android.play.core.**
