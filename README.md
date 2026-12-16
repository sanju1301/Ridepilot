# RidePilot v0.5: Google Navigation + iPhone ANCS (engineering preview)

Target: Realme 5 (RMX1911), Android 10, 4 GB RAM. Source for GitHub Actions. **Not yet compiled or installed in this environment**: Flutter/Android SDK unavailable here. Build verification is performed by your GitHub Actions run.

## Included
- Official `google_navigation_flutter` 0.13.0 with native Google Navigation view, gesture controls, recenter and route overview.
- Route calculation and preview using **GPS coordinates** (`latitude,longitude`), motorized two-wheeler routing where available, Start/Stop guidance, distance and time updates.
- Premium navy/glass dashboard, iPhone battery and ANCS WhatsApp/Instagram sender cards from v0.4.
- Android `FLAG_KEEP_SCREEN_ON` while RidePilot Activity is visible, including while not actively navigating. Screen may turn off after leaving the app or if system overrides.
- BLE reconnect attempts with capped exponential backoff (2, 5, 10, 20, 30, 60 seconds), remembered paired device, battery polling every 60 seconds and ANCS subscriptions. **Only while the Flutter activity/process remains alive**. Android can kill the process; a dedicated foreground BLE service is a future task.

## Not yet included / caveats
- **Address autocomplete, named-place search and fuel station search**: Places API is enabled in your Google Cloud project but these UI functions are not wired yet. For this build, enter GPS coordinates such as `19.0760,72.8777` in the destination field. Home/Office entries must also use coordinates for now.
- **Fuel stop picker, route restoration after process death, arrival workflow and automatic stop removal**: not implemented. `intermediateStops` state is scaffolded but no UI for selecting a stop yet.
- Caller answer/reject, iPhone cellular signal, WhatsApp native current-location card coordinates are **not** supported. ANCS text can be used only when iOS exposes it.
- Google Navigation Flutter 0.13.0 is beta. Its current requirements include Flutter 3.44+, AGP 9.0.1+, Kotlin 2.3.0+, Gradle 9.1+, compileSdk 36 and desugaring. The bootstrap script attempts to set these on a fresh generated Android project. Dependency or API incompatibilities may require another build iteration.
- The app includes Google's native navigation UI. **Do not use it while riding until route correctness, guidance, GPS, voice and safety behavior have been tested while stationary first.**

## Build using GitHub Actions
1. Replace the files in your `sanju1301/Ridepilot` repository with the contents of this ZIP (preserve `.github/workflows/build.yml`).
2. Ensure `GOOGLE_MAPS_API_KEY` exists under GitHub repository Settings > Secrets and variables > Actions. Enable Navigation SDK in Google Cloud. The key must permit **Navigation SDK**. The plugin bundles the map SDK, so **do not include `google_maps_flutter`**.
3. Commit to `main`. Open Actions > Build RidePilot debug APK. Inspect the build log. If successful, download `RidePilot-v0.5-debug-APK` artifact and extract `app-debug.apk`.
4. Install on Realme 5, grant Location, accept Google's navigation terms, and confirm the map loads.
5. In a stationary test, enter coordinates for a safe nearby destination, preview route, then test guidance without operating the motorcycle.
6. Pair iPhone in Android Bluetooth settings, tap the top-right badge, select SANJU and test battery and ANCS cards. The app should attempt to reconnect to the saved iPhone on subsequent launches.

## API key signing
Debug builds on GitHub runners can have changing signing fingerprints. If your key is Android-restricted, the debug APK may fail map authentication until you configure a **persistent signing keystore** and register its SHA-1 with Google Cloud. GitHub Secrets hide the key from repository source, but **do not make the embedded key secret**. Do not publish an unrestricted key. Release/Play Store signing needs separate configuration.

## Google notices
Include the attribution and legal notices required by the Google Navigation SDK before any public distribution. See the official Google Maps Platform Navigation SDK setup and policies.

## Acceptance criteria
- App compiles in GitHub Actions; map loads on Realme 5.
- Screen stays awake while RidePilot is visible.
- Coordinate route preview and Start/Stop guidance work in a stationary test.
- ANCS sender cards still appear, battery refreshes, and BLE reconnects after a short out-of-range interruption while app stays alive.
