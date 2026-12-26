# MKPOS Flutter

The active new mobile app uses **Flutter and Dart** for Android and iOS. `../mobile/` remains the source of truth for UX flow, screen layout and business behavior. The live Laravel backend remains unchanged. The abandoned React Native starter is archived locally under `../artifacts/abandoned-react-native-starter/` and ignored by Git.

## Phase 0 status

Flutter **3.50.2 stable** with Dart **3.14.2** is installed at `C:/src/flutter` from the user-provided ZIP. The user PATH includes `C:/src/flutter/bin` and `FLUTTER_ROOT` points to this installation. Open a new terminal or restart your editor to pick up these settings.

Android/iOS/web scaffolding is generated and dependencies are resolved in `pubspec.lock`. The foundation includes responsive layouts, a shared UI library, secure token-store adapter, live API client, server-health action and tests. Dart formatting and `flutter analyze` pass, all **30 tests pass**, and Android/web builds succeed. The native configuration script was checked for repeatability.

The Android debug APK now builds and is installed and running on a physical **Android 15 arm64 device (25028PC03G)**. The foundation screen was visually checked on the phone, and **Check connection** successfully reported that the live API is healthy. The APK is at `build/app/outputs/flutter-apk/app-debug.apk`. Android toolchain diagnostics pass and all Android licenses are accepted. NDK 28.2.13676358, CMake 3.22.1, command-line tools 24.0 and Android CLI 1.1.17123800 are installed. See [Phase 0 verification](docs/phase-0-verification.md).

The Android build uses Gradle 9.8.1, Android Gradle Plugin 9.4.0 and Kotlin 2.4.10. iOS still requires build/verification on a Mac; physical tablet, landscape and broader accessibility checks remain pending. Phase 0 still awaits the user's acceptance.

The live server responded to a read-only `GET https://www.mkposmyanmar.com/public/api/health` with `{"ok":true,"backend":"laravel","database":"mysql"}` during setup. This confirms server reachability from this computer, not from a phone or Flutter runtime.

## Authentication delivery

The app starts at Login and implements signup, owner password recovery, secure token persistence, session restoration, expiry, metadata refresh and logout against the live API. Successful authentication now opens the permission-aware workspace. Sell POS is implemented; the remaining business destinations are placeholders. See [authentication behavior](docs/auth-implementation.md) and [navigation implementation and user checklist](docs/navigation-implementation.md). Business setup and actual module workflows remain in their planned deliveries. Real account acceptance and iOS verification remain pending.

The navigation follows the Capacitor grouped left drawer and five-tab bottom bar, including original icon paths, selected treatments, account/language footer, source preservation and Back behavior. The shell reads `/app-config` and uses session/config permissions. Sell loads its live catalog; placeholder destinations do not fetch business records.

Navigation delivery checks: **79 tests pass**, analysis and formatting are clean, Android/web builds succeed, and the update is installed on the connected phone. Drawer opening, hardware Back dismissal, bottom-tab switching and Back to the previous destination were checked on Android. See the navigation checklist for remaining user/platform checks.

Login and signup follow the Capacitor authentication design, including the app bar with EN/Myanmar toggle, original storefront SVG, background wave, compact icon fields with labels above them, and inline account links. Auth measurements are centralized in `lib/core/theme/auth_theme.dart`. Development previews remain at `/diagnostics` and `/components`; Components is also available from the signed-in account screen.

## Sell POS delivery

Sell now follows the Capacitor Products to Cart to Checkout flow, including filters, barcode lookup, sold/FOC quantities, customer selection and creation, discounts, payments and receipt actions. See [implementation and testing checklist](docs/sell-implementation.md). Its compact appearance is centralized in `lib/core/theme/sell_theme.dart` and uses shared components and colors. Sale/customer mutation tests use intercepted requests; no live business records were created during verification.

Sell delivery checks: **99 tests pass**, formatting/analysis are clean, Android/web builds succeed, and live catalog, Cart/Checkout and hardware Back were checked on the connected phone.

Offline sales/sync, sales history/returns and direct Bluetooth/USB printing remain pending. Receipt printing currently opens the system print dialog. Android is installed for user testing; iOS still needs a Mac/device check.

## Shared styles and components

Read [the design-system guide](docs/design-system.md) before adding feature UI. It maps the existing app's component requirements to Flutter primitives and future module compositions. The source inventory is [component-inventory.json](docs/component-inventory.json).

Colors, spacing, radii, typography, light/dark appearance and density are centralized in `lib/core/theme/`. Reusable widgets are exported from `lib/core/ui/mk_ui.dart`. The foundation screen uses them. Tap the **Components** palette icon in the app bar to review the live library, including English/Myanmar typography, theme/density choices, controls, feedback, records, sheets and confirmations. Preview actions only update local sample state.

## Set up on Windows


This workstation already has Flutter at `C:/src/flutter`. For another workstation, install the stable [Flutter SDK](https://docs.flutter.dev/install/manual), add its `bin` directory to PATH, and follow the [Android setup](https://docs.flutter.dev/platform-integration/android/setup). Node.js is also used by the small native-configuration script. Do not use the abandoned incomplete SDK download at `C:/Users/Hp/develop/flutter` as a working installation.

Android tooling is ready on this workstation. SDK packages are under `C:/Users/Hp/AppData/Local/Android/Sdk`, including platform/build-tools 36. On another workstation, install **Android SDK Command-line Tools (latest)** in Android Studio's SDK Manager, then run `flutter doctor --android-licenses` and `flutter doctor -v`. Windows desktop Visual Studio warnings do not affect the intended Android/iOS targets.

From the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/setup-mobile-flutter.ps1
# Or explicitly select a complete SDK installation:
powershell -ExecutionPolicy Bypass -File scripts/setup-mobile-flutter.ps1 -FlutterSdk C:/path/to/flutter
```

The script uses `flutter create` to generate official Android, iOS and optional web scaffolding, keeps existing Dart sources, applies native network and Keychain settings, then resolves dependencies and runs doctor. Commit the generated platform folders, `.metadata`, and `pubspec.lock` after successful setup.

The Android application ID is `com.mkpos.mkpos_mobile` and the iOS bundle identifier is `com.mkpos.mkposMobile`. These differ from the Capacitor app's `com.mkpos.mobile`, allowing side-by-side testing. The native display name is **MKPOS Flutter** during development. Launcher artwork and signed store builds are a later phase.

Run:

```powershell
cd mobile-flutter
flutter devices
flutter run -d <device-id>
```

Or use `start-mobile-flutter.cmd -d <device-id>` from the root. This is recommended on this workstation because the launcher also enables its verified Flutter engine cache. `FLUTTER_ROOT` can point to the SDK when it is absent from PATH.

### Optional Flutter engine cache

Large downloads stalled on this connection during the first device build. Required SDK archives and Maven libraries were downloaded in bounded ranges and checked against the checksums published by their official hosts. The Flutter arm64 debug engine was checked against the MD5 value returned in Google Storage's HTTPS metadata and stored with its original POM in the local Maven repository.

`android/build.gradle.kts` enables `mavenLocal()` **only for the `io.flutter` group**, and only when `MKPOS_USE_LOCAL_FLUTTER_CACHE=1`. The Windows launcher sets this flag when this machine's `.m2/repository/io/flutter/.mkpos-verified-cache` marker exists. Other dependencies keep their normal repositories; machines without this cache download Flutter artifacts from the official repository normally.

For direct Flutter commands on this workstation, enable the same optional cache first:

```powershell
$env:MKPOS_USE_LOCAL_FLUTTER_CACHE = '1'
flutter --no-version-check run -d <device-id>
```

This cache contains the engine for Flutter 3.50.2 and arm64 debug mode. Other engine versions, architectures and release modes need their own normal downloads.

## Set up on macOS / iOS

Install Flutter, Xcode and CocoaPods using the [iOS setup guide](https://docs.flutter.dev/platform-integration/ios/setup). If platform folders were not already generated and committed:

```sh
cd mobile-flutter
flutter create --no-pub --empty --platforms=android,ios,web --org com.mkpos --project-name mkpos_mobile .
node tool/configure-platforms.mjs
flutter pub get
flutter doctor -v
flutter run -d <ios-device-id>
```

Use Xcode to select your signing team for a physical iPhone. iOS builds require macOS/Xcode; this Windows workstation cannot produce or verify them.

## Configuration and API contract

The default API is `https://www.mkposmyanmar.com/public/api`; no environment file is required. Override public build configuration with:

```sh
flutter run --dart-define=API_BASE_URL=https://www.mkposmyanmar.com/public/api
# Or a JSON file:
flutter run --dart-define-from-file=config/live.example.json
```

Build defines are bundled public values. Never put passwords, access tokens, signing keys or API secrets in them. Only HTTPS API URLs ending in `/api` are accepted. This initial setup deliberately has no HTTP/local-server mode.

The client preserves `/public/api` and uses `Accept: application/json`, `X-MKPOS-Auth: token`, and `X-MKPOS-Client: android|ios`. Authenticated requests read `Authorization: Bearer …` from the token store. Native storage uses [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage); web previews use memory only. A 401 clears the saved credential. Laravel status, message and validation payload remain available to future screens. Requests time out without automatically retrying mutations. The timeout ends the caller's wait; it does not guarantee cancellation of server work.

The authentication delivery now uses login/register/recovery and session endpoints. The native client uses the existing token contract rather than browser session cookies or CSRF endpoints. Browser previews may need existing backend CORS support; do not loosen production CORS for previewing.

`tool/configure-platforms.mjs` adds Android Internet permission, disables cleartext traffic and app backup, and wires the iOS Keychain entitlement. It is repeatable after platform regeneration. No camera, Bluetooth, photo-library or printer permissions are requested in this phase.

## Structure

```text
lib/main.dart                   application entry and dependency construction
lib/app.dart                    app composition
lib/core/config/                validated build configuration
lib/core/network/               Laravel API transport and error contract
lib/core/storage/               native secure / preview memory token stores
lib/core/theme/                 shared visual tokens and width breakpoints
lib/features/foundation/        Phase 0 setup screen
test/                          API, configuration and responsive widget checks
tool/configure-platforms.mjs    generated native-project configuration
docs/development-roadmap.md     phases and acceptance rules
```

## Checks after SDK setup

```sh
dart format lib test
flutter analyze
flutter test
flutter build apk --debug
flutter build web
# On macOS:
flutter build ios --simulator
```

For visual web previews use `flutter run -d chrome`. Native Android/iOS tests remain necessary. Existing tests cover URL validation, API headers, server validation, expired credentials, timeout, invalid health responses, 320/768/1366-wide layout rendering, duplicate-tap prevention, and connection retry.

Manual acceptance: launch on Android and iOS; press **Check connection**, confirm busy/disabled then success; repeat offline and retry; rotate phone/tablet; test narrow and large screens, safe areas, text scaling and screen-reader announcements. Do not proceed to Phase 1 until Phase 0 is tested and the user requests it.
