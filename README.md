# RidePilot v0.3 | Glass UI + Bluetooth ANCS alpha

**Target:** Realme 5 RMX1911, Android 10, 4 GB RAM. No root or iPhone app.

This is an **alpha source update**, not a tested APK. It implements an iOS-inspired glass dashboard and a native Android BLE/ANCS experiment. The mockup image is the visual reference, but the actual navigation experience is **not** yet implemented. A Maps SDK map is embedded, and the external Google Maps fallback remains.

## What changed
- Flutter dark navy / blue glass UI: map-first dashboard, iPhone battery badge, search, Home/Office shortcuts, route-preview and ride-state *visual placeholders*, notification banners.
- Kotlin: list paired Bluetooth devices, explicit selection, remember chosen device, connectGatt service discovery, bounded reconnect delays while Activity remains alive, ANCS Notification Source and Data Source subscriptions, read Battery Level.
- ANCS: queue category 1 (incoming call), 2 (missed call), 4 (social) notification UIDs and request AppIdentifier, Title and Subtitle over Control Point; attempt to parse fragmented Data Source responses. Filter WhatsApp/Instagram by app identifier. Actual title/caller access depends on iOS.

## Important limitations
- **No Google Navigation SDK yet**: route preview, ETA, rerouting, stops, fuel search, and start-ride guidance are not operational. The UI explicitly labels previews. The embedded map requires a Google Maps SDK Android API key and billing-enabled Google Cloud project.
- **No background foreground service yet**: reconnect attempts occur only while the Android activity/process remains alive. Not guaranteed after Android kills the app or on a locked screen.
- **ANCS parsing is experimental**: the Apple Data Source response can be split over multiple BLE packets; some iOS devices may not supply all attributes or caller names. The parser currently assumes ordered responses and requests 3 attributes. We must validate it against your iPhone. This code does not answer/reject calls.
- No iPhone signal strength or WhatsApp location-card extraction.
- For public release, secure app signing, notification privacy controls, Bluetooth service architecture, and extensive testing are required.

## Install via GitHub Actions
1. Replace files in the root of your existing `sanju1301/Ridepilot` repository with the **contents** of this package, keeping `.github/workflows/build.yml`.
2. Commit to `main`; go to Actions > **Build RidePilot debug APK**. If the workflow succeeds, download the `RidePilot-v0.3-debug-APK` artifact ZIP and install `app-debug.apk` on the Realme 5.
3. Enable Bluetooth **and Android Location**, allow RidePilot location permission.
4. Pair iPhone in Android Bluetooth settings first. Tap the top-right iPhone status or settings icon > select paired SANJU > connect.
5. Observe `Services ready`, `Connected • ANCS listening`, and iPhone battery. Have someone call or send a WhatsApp/Instagram notification while the iPhone is locked. Do not share personal notification contents in public GitHub issues.

## Maps key
Add `GOOGLE_MAPS_API_KEY` to GitHub repository **Settings > Secrets and variables > Actions**. Enable **Maps SDK for Android** and billing in Google Cloud. The package name is `com.ridepilot.ridepilot`. Restrict key by Android application ID and debug signing SHA-1. GitHub debug keys may change across runners; a stable signing key is needed for reproducible map authorization. Never commit an unrestricted key.

## Next engineering tasks
1. Test BLE on-device; address GATT disconnects, ANCS authorization, data framing, UID/action tracking, and lifecycle service.
2. Integrate **native Google Navigation SDK** with Flutter platform view and actual routes, ETA, route overview, recenter, pinch/rotate and turn-by-turn.
3. Implement Google Places fuel stations and persistent main-destination/waypoint trip state.
4. Profile memory, battery and frame rate on Realme 5 before Play Store release.
