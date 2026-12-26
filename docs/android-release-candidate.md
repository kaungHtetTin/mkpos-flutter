# MKPOS Plus Android release candidate

Prepared on 26 December 2026. This is a local build for review. Nothing was uploaded to a store or deployed.

## Build identity

The release package is `com.mkpos.plus`, version `1.0.0`, code `1`. It targets API 36 with minimum API 24. The build uses the default live API. Use a designated testing account for any further checks. The previous Capacitor package has a different application ID.

The local archive is `artifacts/flutter-device-setup/release-candidate/20261226-407099b4` from the repository root. It contains the signed bundle, signed APK, SHA-256 checksums and emulator screenshots. The archive is ignored by Git. Match the hashes before using these results for a later build.

| Artifact | SHA-256 |
| --- | --- |
| MKPOS-Plus-1.0.0-1.aab | `407099b451c2b617a1cf1e94fe609fc5463650ca35f159f419f69100042d41ee` |
| MKPOS-Plus-1.0.0-1.apk | `1f379e6af6e504f72c7f0939935ce5ef02a703ccbc03c1b7d4c3c57f41995375` |

## Evidence

- Formatting and static analysis passed. The full Flutter suite passed 649 tests. The separate Myanmar responsive run passed 106 tests. The latter reuses the same test definitions and some English-only transactions.
- Web release, Android debug APK, release APK and release AAB built successfully. The local tablet preview returned HTTP 200.
- Bundletool validated the AAB. Its manifest sets backup and cleartext traffic to false and does not enable debugging or test-only installation. The packaged permissions cover network access, Bluetooth, foreground location, camera and the app-specific receiver.
- APK signature scheme v2 verification passed. The AAB passed jarsigner verification with warnings for a self-signed certificate, no trusted chain or timestamp, ignored file attributes and differing JAR streaming manifest order. A separate verifying JarFile read confirmed all 408 non-META-INF payload entries match the APK signer. Play Console acceptance is still unverified.
- Both files contain armeabi-v7a, arm64-v8a and x86_64. All 64-bit ELF load segments passed the 16 KB alignment check. APK zipalign verification passed with 16 KB page alignment.
- The signed APK cold-started on a read-only Pixel 10a emulator running x86_64 API 37 with 16384-byte pages. Checked login, registration, language switching, keyboard visibility, Back and password recovery in portrait and landscape, including a dark landscape recovery screen. No account was created and no reset email was requested.
- Logged-out HTTPS requests for the policy index, terms, privacy, refunds and deletion pages returned 200 with the expected titles. This checks reachability from one location only.

## Before distribution

1. Confirm the store application ID, upload certificate and unused version code with the release owner. Review the manual subscription flow and declarations in [Google Play preparation](google-play-policy.md) before uploading.
2. Use a staging tenant to verify authentication, payments, offline sales recovery and sync, refunds, reporting, account deletion and support delivery. Confirm the required server changes are deployed to the intended environment.
3. Run an internal-track install from the AAB and exercise a physical ARM64 phone and tablet, including camera scanning, Bluetooth printing and permission denial. Check high text scaling and dark mode with populated customer and supplier records.
4. Compare remaining populated routes with the mobile references. The widget test matrix does not establish pixel parity. iOS release signing and device verification remain separate.
