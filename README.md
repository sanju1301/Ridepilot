# RidePilot v0.5.2 | Google Navigation + Places search + iPhone ANCS

**GitHub-ready engineering source, not a verified APK.** This environment does not have Flutter or the Android SDK installed, so compilation and device behavior must be checked by the included GitHub Actions workflow and your Realme 5.

## Included
- Official Google Navigation Flutter map, route preview, motorcycle mode where available, actual `startGuidance()` / `stopGuidance()` handlers, recenter and route overview.
- Full-screen destination search: native **Places SDK for Android (New)** autocomplete after 2 characters, 350 ms debounce, up to six suggestions, Place Details resolution, route preview, recent destinations (10).
- Navigation terms acceptance verified before initialization; clear Retry action if acceptance is not recorded. This does **not** bypass Google consent. Known Google Flutter SDK bug may still prevent initialization on some devices.
- Notification bell with memory-only history (up to 100 entries), Clear All, and WhatsApp/Instagram one-line previews when ANCS supplies text. Up to four cards appear for 10 seconds each.
- Native Bluetooth paired-device selection, reconnect attempts (while app process alive), iPhone battery reading every 60 seconds, ANCS source/data subscription and attribute requests.
- Keep Android screen awake while RidePilot is visible; glass-style dashboard with responsive title.

## Upload and build
1. Extract the ZIP and upload the **contents** of `RidePilot_v0_5_2` to the root of `sanju1301/Ridepilot`. Include `.github/workflows/build.yml`.
2. Ensure repository secret `GOOGLE_MAPS_API_KEY` exists. In Google Cloud enable Navigation SDK and **Places API (New)**, with billing. The key must permit both APIs. Android application restrictions require a matching APK signing SHA-1; the GitHub debug signing key is not stable between runners.
3. Commit. Go to GitHub Actions and run **Build RidePilot debug APK**. If successful, download `RidePilot-v0.5.2-debug-APK` and install the extracted `app-debug.apk`.
4. Test stationary: open RidePilot, accept Google's navigation terms, tap Search, type `Mumbai Central`, select a prediction, review the route, and tap Start Ride. Confirm the map and route work before riding.
5. Test iPhone ANCS sender cards, notification history and battery refresh.

## Limitations
- Native WhatsApp current-location card coordinates are not guaranteed accessible through iPhone ANCS.
- iPhone cellular signal and cellular call accept/reject are not implemented.
- Fuel search and intermediate-stop picker are not yet implemented.
- Bluetooth reconnect requires the app process to remain alive; this is **not** a foreground BLE service.
- Notification history is memory-only and is cleared if the app process is killed.
- Search and Place Details are billable Google Places requests; free usage depends on your billing tier and request volume.
- The Google Navigation SDK Flutter plugin is beta and the `termsNotAccepted` problem may be a native SDK issue. This version verifies and reports it rather than forcing acceptance.
- The Kotlin native module was reconstructed from the provided design and includes new Places support. Its build and runtime behavior have not been validated.
