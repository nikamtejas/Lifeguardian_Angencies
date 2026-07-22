# Flutter's own embedding and generated plugin registrant.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }

# Play Core split-install classes referenced by Flutter's deferred-components
# support, even though this app doesn't use deferred components — keeps R8
# from warning/failing on the missing optional dependency.
-dontwarn com.google.android.play.core.**
