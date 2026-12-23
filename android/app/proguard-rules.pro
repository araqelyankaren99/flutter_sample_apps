# Gson maps the FIDO server's JSON by field name, so R8 must not rename or strip
# these fields, constructors or enum constants in release builds.
-keep class com.example.flutter_sample_apps.fido.** { *; }
-keep class com.linecorp.webauthn.model.** { *; }
