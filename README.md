# RidePilot v0.1: Android 10 diagnostic prototype

A modern Flutter dashboard with a native Kotlin BLE receiver and a Google Maps **preview**. This is a source prototype, not a verified APK. Tested only by source inspection; use GitHub Actions to compile and test on the Realme 5.

## Build using GitHub, without Android Studio
1. Create a private GitHub repository and upload the **contents** of this folder, preserving `.github/workflows/build.yml`.
2. In GitHub Settings > Secrets and variables > Actions, add `GOOGLE_MAPS_API_KEY` for an Android-restricted Maps SDK for Android key. Enable Maps SDK for Android and billing in Google Cloud. The package is `com.ridepilot.ridepilot`. For a first build without a key, leave it unset; the embedded map will not display correctly, but the BLE dashboard can be tested.
3. Go to Actions > Build RidePilot debug APK > Run workflow.
4. Download the artifact ZIP, extract `app-debug.apk`, and install on the Realme 5.
5. Grant location permission, enable Bluetooth, pair the iPhone, and tap **Find paired iPhone**. The BLE scanner selects the first bonded named device it sees; do not pair other BLE accessories during this first test.

## What v0.1 implements
- Dark Flutter dashboard, editable Home and Office addresses stored locally.
- One-tap destination launches installed Google Maps (fallback, **not embedded turn-by-turn**).
- Embedded Google Maps map preview using `google_maps_flutter` when API key is configured.
- Android BLE scanning, GATT service discovery, ANCS Notification Source subscription, raw event category/UID display, Battery Service reading.
- No root, no iPhone app, no cloud message storage.

## Not yet implemented
- In-app turn-by-turn navigation: needs Google's Navigation SDK, API/billing configuration, compatibility/performance test.
- ANCS Control Point/Data Source parsing for caller names and notification contents.
- Answer/reject cellular calls (not guaranteed on stock Android).
- WhatsApp native location card extraction (not guaranteed exposed by iOS ANCS).
- iPhone cellular signal (requires compatible HFP client).
- Production-grade reconnect, notification privacy handling, and battery-optimized background service.

## Important
- Android 10 BLE scans need Location permission and device Location enabled. Keep the app in the foreground for testing.
- The Android GATT connection may disconnect; record the on-screen status and category events. Never treat a connection as proof that call control works.
- The prototype uses a generic bonded-device scan and may need tuning for the specific iPhone. No performance or connection reliability claims have been validated.
- Google Maps API keys in Android APKs are extractable; restrict the key by Android package name and signing certificate. GitHub Actions debug signing certificates can change across builds, so for persistent map use configure a stable signing key later.
