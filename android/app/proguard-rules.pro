# Regras exigidas pelo NewPipe Extractor (README oficial).
-keep class org.mozilla.javascript.** { *; }
-keep class org.mozilla.classfile.ClassFileWriter
-dontwarn org.mozilla.javascript.tools.**

# O Rhino traz APIs opcionais de desktop (java.beans, javax.script, jdk.dynalink)
# que não existem no Android e não são usadas na extração do YouTube.
# Sem estes -dontwarn, o R8 falha o build de release por classes ausentes.
-dontwarn java.beans.**
-dontwarn javax.script.**
-dontwarn jdk.dynalink.**
