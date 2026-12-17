# RidePilot v0.8 conservative patch kit

**This is a PATCH, not a complete standalone project.** Apply these files over your existing working v0.7.2 repository. Keep the existing `lib/main.dart`, `native/BleService.kt`, `native/MainActivity.kt`, `lib/search_page.dart`, `lib/notification_history.dart` and `.github/workflows/build.yml`.

Changes:
- Compact native navigation top and bottom glass controls, so recenter is less likely to be obscured.
- Native notification card removes the app-name tag, keeping the branded icon and sender/preview.
- `scripts/patch_dashboard.py` simplifies the dashboard text and adds `Developed by Sanjay Kariyanna` in the existing settings/device sheet. This is NOT a complete redesigned three-screen live-map dashboard.
- `pubspec.yaml` version `0.8.0+12`. In-place APK update requires the same Android package and signing certificate as the installed version.

To apply: copy `native/NativeNavigationActivity.java`, `scripts/bootstrap.sh`, `scripts/patch_dashboard.py`, `scripts/make_brand_icons.py`, and `pubspec.yaml` into your existing repository. Do not delete other files. Run the existing GitHub Actions workflow.

Not included: new native map embedding on dashboard, Fuel Nearby/Add Stop, a fully rebuilt ANCS protocol parser, a guaranteed stable signing key, or a photorealistic graphic app icon. Those require additional implementation and Android-device validation.

No Android APK was compiled here. If build fails, inspect the FIRST compiler error. Keep your working APK as backup.

The patch includes a lightweight custom turquoise motorcycle/navigation vector launcher icon, configured by bootstrap.

## v0.8.2 navigation layout correction
- Native map status is now a 34dp-high upper-right pill with Bluetooth symbol, connected/disconnected dot and saved battery percentage. Redundant RidePilot/navigation text is hidden.
- The footer is anchored to the bottom edge, destination label hidden during guidance, and collapsed control reduced to a small single-line handle. The Start/Stop/Overview/Back row remains accessible on expansion.
- Google's own dynamic route warnings can still occupy screen space; RidePilot does not suppress them.
- Source patch only, not locally APK-compiled. No claim of pixel-perfect match or fuel-stop implementation.

## v0.9 experimental waypoint support
- Adds compact `+ Stop` and `− Stop` buttons inside native navigation. Stop entry currently accepts **name and coordinates**, not a Places search or fuel-station picker. This is a functional interim waypoint-management step, not Google Maps parity.
- Calls `Navigator.setDestinations(List<Waypoint>, RoutingOptions)` with intermediate stops followed by the original final destination, and retains existing arrival handling.
- Fuel Nearby, clickable POI selection, full mockup UI and reliable ANCS protocol rework are **not implemented** here.
- This is a patch kit for the existing repository, not a full source repository.
