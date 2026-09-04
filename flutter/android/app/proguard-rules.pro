# ── EcoCast ProGuard / R8 rules ──────────────────────────────────────────
# Flutter engine rules are merged automatically from
# `flutter_proguard_rules.pro` by the Flutter Gradle plugin.

# google_sign_in / sign_in_with_apple were removed (OAuth now goes through
# Supabase's signInWithOAuth) — their keep rules went with them.

# R8 keeps for Google Play Services / Firebase classes referenced by the
# remaining plugins (firebase_core, firebase_messaging, supabase_flutter).
-keep class com.google.android.gms.common.api.** { *; }
-keep class com.google.android.gms.common.** { *; }
-keep class com.google.android.gms.tasks.** { *; }
-keep class com.google.firebase.auth.** { *; }

# Silence R8 warnings for optional classes referenced by plugins.
-dontwarn com.google.errorprone.**
-dontwarn com.google.gson.**
