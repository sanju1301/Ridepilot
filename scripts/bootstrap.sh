#!/usr/bin/env bash
set -euo pipefail
flutter create --platforms=android --org com.ridepilot --project-name ridepilot .
python3 scripts/patch_dashboard.py
mkdir -p android/app/src/main/res/drawable
cp native/res/drawable/ridepilot_app_icon.xml android/app/src/main/res/drawable/ridepilot_app_icon.xml
# Flutter creates a default counter-app widget test and lint configuration.
# Neither belongs to RidePilot; the template test references missing packages
# and a nonexistent MyApp class. Remove only generated scaffold test files.
rm -f test/widget_test.dart
rm -f analysis_options.yaml
mkdir -p android/app/src/main/kotlin/com/ridepilot/ridepilot
mkdir -p android/app/src/main/java/com/ridepilot/ridepilot
cp native/MainActivity.kt native/BleService.kt android/app/src/main/kotlin/com/ridepilot/ridepilot/
cp native/NativeNavigationActivity.java android/app/src/main/java/com/ridepilot/ridepilot/
python3 -m pip install --quiet cairosvg
python3 scripts/make_brand_icons.py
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
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_CONNECTED_DEVICE" />
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-feature android:name="android.hardware.bluetooth_le" android:required="false" />
    '''
s=s.replace('<application',permissions+'<application',1)
key=escape(os.environ.get('GOOGLE_MAPS_API_KEY',''),{'"':'&quot;'})
s=s.replace('</application>',f'''<meta-data android:name="com.google.android.geo.API_KEY" android:value="{key}" />
        <activity android:name="com.ridepilot.ridepilot.NativeNavigationActivity" android:exported="false" android:theme="@style/Theme.AppCompat.DayNight.NoActionBar" />
        <service android:name="com.ridepilot.ridepilot.BleService" android:exported="false" android:foregroundServiceType="connectedDevice" android:stopWithTask="false" />
    </application>''')
s=s.replace("android:icon="@mipmap/ic_launcher"", "android:icon="@drawable/ridepilot_app_icon"")
manifest.write_text(s)
settings=Path('android/settings.gradle.kts')
if settings.exists():
 t=settings.read_text()
 t=re.sub(r'id\("com.android.application"\) version "[^"]+"','id("com.android.application") version "9.0.1"',t)
 t=re.sub(r'id\("org.jetbrains.kotlin.android"\) version "[^"]+"','id("org.jetbrains.kotlin.android") version "2.3.0"',t)
 settings.write_text(t)
properties=Path('android/gradle.properties')
with properties.open('a') as f:f.write('\nandroid.builtInKotlin=false\nandroid.newDsl=false\n')
app=Path('android/app/build.gradle.kts')
t=app.read_text().replace('minSdk = flutter.minSdkVersion','minSdk = 26').replace('compileSdk = flutter.compileSdkVersion','compileSdk = 36')
if 'isCoreLibraryDesugaringEnabled' not in t:
 t=t.replace('compileOptions {','compileOptions {\n        isCoreLibraryDesugaringEnabled = true',1)
t+='''
dependencies {
    implementation("com.google.android.libraries.navigation:navigation:8.1.0")
    implementation("com.google.android.libraries.places:places:6.1.0")
    implementation("androidx.appcompat:appcompat:1.7.1")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.5")
}
// Navigation SDK bundles the map SDK; prevent duplicate Maps classes.
configurations.configureEach {
    exclude(group = "com.google.android.gms", module = "play-services-maps")
}
'''
app.write_text(t)
wrapper=Path('android/gradle/wrapper/gradle-wrapper.properties')
if wrapper.exists():
 t=wrapper.read_text();t=re.sub(r'gradle-[0-9.]+-(all|bin)\.zip','gradle-9.1.0-all.zip',t);wrapper.write_text(t)
PY
