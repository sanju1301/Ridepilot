#!/usr/bin/env bash
set -euo pipefail
flutter create --platforms=android --org com.ridepilot --project-name ridepilot .
mkdir -p android/app/src/main/kotlin/com/ridepilot/ridepilot
cp native/MainActivity.kt android/app/src/main/kotlin/com/ridepilot/ridepilot/MainActivity.kt
python3 - <<'PY'
from pathlib import Path
import os,re
from xml.sax.saxutils import escape
manifest=Path('android/app/src/main/AndroidManifest.xml')
s=manifest.read_text()
permissions='''<uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.BLUETOOTH" />
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-feature android:name="android.hardware.bluetooth_le" android:required="false" />
    '''
s=s.replace('<application',permissions+'<application',1)
key=escape(os.environ.get('GOOGLE_MAPS_API_KEY',''),{'"':'&quot;'})
s=s.replace('</application>',f'<meta-data android:name="com.google.android.geo.API_KEY" android:value="{key}" />\n    </application>')
manifest.write_text(s)
# Google Navigation Flutter 0.13 needs AGP 9.0.1, Kotlin 2.3.0 and compileSdk 36.
settings=Path('android/settings.gradle.kts')
if settings.exists():
 t=settings.read_text()
 t=re.sub(r'id\("com.android.application"\) version "[^"]+"', 'id("com.android.application") version "9.0.1"',t)
 t=re.sub(r'id\("org.jetbrains.kotlin.android"\) version "[^"]+"', 'id("org.jetbrains.kotlin.android") version "2.3.0"',t)
 settings.write_text(t)
properties=Path('android/gradle.properties')
with properties.open('a') as f:f.write('\nandroid.builtInKotlin=false\nandroid.newDsl=false\n')
app=Path('android/app/build.gradle.kts')
if not app.exists():raise SystemExit('Expected Kotlin DSL Gradle build file')
t=app.read_text().replace('minSdk = flutter.minSdkVersion','minSdk = 26')
t=t.replace('compileSdk = flutter.compileSdkVersion','compileSdk = 36')
if 'isCoreLibraryDesugaringEnabled' not in t:
 t=t.replace('compileOptions {','compileOptions {\n        isCoreLibraryDesugaringEnabled = true',1)
if 'com.google.android.libraries.places:places' not in t:
 t+='\ndependencies {\n    implementation("com.google.android.libraries.places:places:6.1.0")\n}\n'
if 'desugar_jdk_libs_nio' not in t:
 t+='\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.5")\n}\n'
# Navigation SDK already bundles Maps SDK. Places transitively brings
# com.google.android.gms:play-services-maps, causing duplicate classes.
# Exclude that artifact from every configuration, retaining Places itself.
if 'RIDE_PILOT_MAPS_EXCLUSION' not in t:
 t += """
// RIDE_PILOT_MAPS_EXCLUSION: Navigation SDK already bundles Google Maps.
configurations.configureEach {
    exclude(group = "com.google.android.gms", module = "play-services-maps")
}
"""
app.write_text(t)
# Gradle 9.1.0 wrapper for AGP 9
wrapper=Path('android/gradle/wrapper/gradle-wrapper.properties')
if wrapper.exists():
 t=wrapper.read_text();t=re.sub(r'gradle-[0-9.]+-(all|bin)\.zip','gradle-9.1.0-all.zip',t);wrapper.write_text(t)
PY
