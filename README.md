# RidePilot v0.6: Native Google Navigation migration

**GitHub-ready source, NOT a locally compiled or device-tested APK.** This replaces the failing `google_navigation_flutter` integration with the same native Google Navigation SDK approach that initialized successfully in your Realme 5 test app.

## Architecture
- Flutter: premium navy glass dashboard, full-screen Places search, recent destinations, notification history and iPhone status.
- Native Android **NavigationFragment**: launched as a second Activity **inside the same RidePilot APK**, not the separate Google Maps app. Route preview, Start/Stop Ride, native map gestures, camera follow and Overview. This is a deliberately conservative first integration; the Google map is not yet a Flutter PlatformView behind the dashboard. The navigation screen has its own glass-like header and controls.
- Native Kotlin **BleService**: persistent foreground service with a visible ongoing Android notification, owns BLE GATT independent of Flutter Activity, retries when disconnected, keeps listening to ANCS, refreshes iPhone battery every 60 seconds. User-initiated Disconnect stops the service. Bluetooth connection may survive removal from Recents, but is **not guaranteed** if the user force-stops RidePilot, revokes permissions, disables Bluetooth, or Realme power management terminates the service.
- Native Places SDK: name/address autocomplete and coordinates lookup; search selection launches native route preview.

## Setup and build
1. Extract ZIP and upload the **contents** of `RidePilot_Native_v06` to the root of `sanju1301/Ridepilot`. Remove any old `google_navigation_flutter` reference and use the included `pubspec.yaml`.
2. Keep GitHub secret `GOOGLE_MAPS_API_KEY`. The key needs Navigation SDK and Places API (New). Debug APK signing SHA-1 must match any Android app restriction. Do not commit the key.
3. GitHub Actions > **Build RidePilot native navigation APK** > Run workflow. If successful, download `RidePilot-v0.6-NativeNav-APK` and extract `app-debug.apk`.
4. Install on Realme 5. Grant Location and Bluetooth permissions. Open search, type a place name (e.g., Mumbai Central), select it. A native Google map opens **within RidePilot** and calculates the route. Tap Start Ride only after verifying route preview while stationary.
5. Select paired SANJU in Bluetooth settings. The persistent Android notification should say RidePilot Bluetooth. Leave app using Home or swipe from Recents, then return to verify battery and ANCS updates. Check Realme battery optimization settings if the service is terminated.

## Important limitations
- No guarantee of zero lag or permanent Bluetooth connection. Background ANCS event history is **not persisted** if Flutter UI is absent; the service maintains the connection and events only while an attached Flutter event listener exists.
- A force-stop or OS process kill can terminate foreground service. We do not bypass Android user control.
- WhatsApp native shared-location coordinates, iPhone cellular signal and call answer/reject remain unverified.
- Fuel-stop picker, trip restoration and native navigation ETA overlay are next-stage work.
- The native map is a second in-app Activity, so Flutter notification cards do not overlay it yet. Google-native turn instructions remain available.
- `google_navigation_flutter` has been removed entirely to avoid the observed terms-acceptance failure. Google native SDK may still prompt for terms on first use.
- Android build toolchain is unavailable in this execution environment; **GitHub Actions must compile and validate this source**. If the build fails, capture the first compiler error, not only the final Gradle failure.

## Public release requirements
Stable Android signing key; API key restricted by package and SHA-1; Play Store privacy disclosures; Google Maps/Navigation SDK legal notices; background connected-device foreground-service permission compliance; tests on Android 10 and newer.
