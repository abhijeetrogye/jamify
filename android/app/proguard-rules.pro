# flutter_local_notifications serializes notification data with Gson (reflection).
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*

# Firebase Messaging and Play services are kept by their own consumer rules.
