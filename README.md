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
