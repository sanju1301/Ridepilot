#!/usr/bin/env bash
set -euo pipefail
flutter create --platforms=android --org com.ridepilot --project-name ridepilot .
mkdir -p android/app/src/main/kotlin/com/ridepilot/ridepilot
cp native/MainActivity.kt android/app/src/main/kotlin/com/ridepilot/ridepilot/MainActivity.kt
python3 - <<'PY'
from pathlib import Path
import os
from xml.sax.saxutils import escape
p=Path('android/app/src/main/AndroidManifest.xml')
s=p.read_text().replace('<application','<uses-permission android:name="android.permission.INTERNET" />\n    <uses-permission android:name="android.permission.BLUETOOTH" />\n    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" />\n    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />\n    <uses-feature android:name="android.hardware.bluetooth_le" android:required="false" />\n    <application',1)
key = escape(os.environ.get("GOOGLE_MAPS_API_KEY", ""), {"\"": "&quot;"})
s=s.replace('</application>', f'<meta-data android:name="com.google.android.geo.API_KEY" android:value="{key}" />\n    </application>')
p.write_text(s)
p=Path('android/app/build.gradle.kts')
if p.exists():
 s=p.read_text().replace('minSdk = flutter.minSdkVersion','minSdk = 26')
 p.write_text(s)
PY
