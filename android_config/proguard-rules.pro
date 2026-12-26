# Keep flutter_local_notifications & Gson generic signatures (prevents release APK crash)
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep public class * implements java.lang.reflect.Type

# Keep Home Widget & SaatyHomeWidgetProvider
-keep class es.antonborri.home_widget.** { *; }
-keep class com.saaty.** { *; }

# Keep Google Sign-In, SQLite, SQLCipher, and Local Auth
-keep class com.google.android.gms.** { *; }
-keep class com.tekartik.sqflite.** { *; }
-keep class com.davidmartos96.sqflite_sqlcipher.** { *; }
-keep class net.sqlcipher.** { *; }
-keep class net.zetetic.** { *; }
-keep class io.flutter.plugins.localauth.** { *; }
