# flutter_local_notifications serializes notification data with Gson (reflection).
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*

# Agora (also in the plugin's consumer rules; keep here so R8 never strips them).
-keep class io.agora.** { *; }
-dontwarn io.agora.**

# Firebase Messaging and Play services are kept by their own consumer rules.
