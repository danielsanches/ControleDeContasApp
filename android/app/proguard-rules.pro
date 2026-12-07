# Google ML Kit Text Recognition (modelo latino embutido) no build release/R8.
# Mantém só o ML Kit e os internos do Play Services usados pelo modelo embutido,
# em vez de segurar o com.google.android.gms inteiro (aumentava o APK).
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_** { *; }

# Scripts opcionais do ML Kit Text Recognition nao usados pelo app (usamos apenas Latin/pt-BR)
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
