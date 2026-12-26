# Phase 0 Android device verification

The Flutter foundation app was built, installed and launched on a connected 25028PC03G phone running Android 15 (API 35), arm64. App identity: `com.mkpos.mkpos_mobile`, display name **MKPOS Flutter**, version `0.1.0+1`. The native app remained running after Flutter detached.

## Evidence

| Check | Result / method |
| --- | --- |
| APK build | Flutter reported a successful debug build; `build/app/outputs/flutter-apk/app-debug.apk`, 96,651,255 bytes. |
| Install / launch | ADB package/activity checks and the Flutter view connection confirmed installation and launch. The existing Capacitor application has a different application ID. |
| Rendered screen | Screenshot of the native foundation screen after the user unlocked the device; no error screen or visible horizontal overflow. |
| Check connection | ADB tap on the visible button invoked `_FoundationScreenState._check`; busy text, spinner and disabled button were observed, followed by **Connected. The live API is healthy.** The button became available again. |
| API scope | Read-only `GET /public/api/health` through the native API client; no account or business data was changed. |
| Android tooling | Flutter doctor reports a valid Android toolchain and all Android licenses accepted. |
| Automated checks | Dart formatting and analysis clean; all 15 configuration, API and responsive widget tests pass; web build passes. These Dart checks were completed before the Android-only build configuration fixes. |

Local evidence is under the Git-ignored `artifacts/flutter-device-setup/` directory at the repository root: `flutter-run-6.log`, `phase0-device.png`, `phase0-device-api.png` and `phase0-device-api-result.png`.

## Build environment

- Flutter 3.50.2 / Dart 3.14.2 at `C:/src/flutter`.
- Gradle 9.8.1, Android Gradle Plugin 9.4.0, Kotlin 2.4.10.
- Android SDK command-line tools 24.0, Android CLI 1.1.17123800, NDK 28.2.13676358, CMake 3.22.1.
- A verified local Maven copy of the official arm64 debug engine avoids the stalled Google Storage transfer. Access is opt-in and restricted to `io.flutter`; the Windows launcher detects this workstation's verified-cache marker. See the README for direct commands.

## Remaining acceptance checks

The user still needs to accept Phase 0. iOS builds/device checks require a Mac. Physical tablet, landscape, large text, screen-reader, offline/retry and secure-token persistence checks have not been performed on the phone. Automated tests cover error/retry and responsive widths; authentication UI and end-to-end token lifecycle are Phase 1. There are no list/detail or form return flows in this one-screen foundation to verify yet.
