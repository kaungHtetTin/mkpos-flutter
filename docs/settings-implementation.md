# Flutter Settings

The Settings branch lives under `lib/features/settings/`. The route table in `lib/app.dart` and the workspace shell provide the shared app bar, drawer, branch history and Back handling. The reference is `mobile/src/settings/SettingsScreen.jsx` with `mobile/src/styles/settings-reference.css`. The current source includes Time zone, which is absent from the older overview screenshot.

## Coverage

| Route under /settings | Users | Actions and backing endpoints |
| --- | --- | --- |
| account | Owner, staff | Profile and optional password change through PUT /auth/profile. A rotated login token keeps the existing Remember me choice. Account deletion opens a request sheet with copy, support and public page options. |
| shop | Owner | Name, address, phone and currency. Logo upload and removal take effect immediately via /settings/logo. |
| timezone | Owner | Search the options from /settings/timezone. Save with the last known zone to detect concurrent edits. |
| receipt, printer | Owner, staff | Content, alignment, sizes and margins, /settings/receipt-preview, paper choice and /settings/test-print through the device printer profile. |
| barcode | Owner, staff | Presets, custom sheet and roll geometry, product name, number and a sample Code 128 label. |
| payments | Owner | Add, rename or remove payment methods. |
| prices, prices/new, prices/{name}/edit | Owner | Manual and automatic price rules via /price-types. The last type and types used by active products cannot be deleted. |
| security | Owner | Update the admin PIN with the existing authorization prompt when the server requires it. |
| data, data/restore, data/reset | Owner | /data/status, device backup through /data/export, multipart /data/restore-file and /data/reset. Trial accounts cannot export or restore. Reset and restore require typed confirmation, the configured PIN and a confirmation dialog. Successful replacement invalidates the old workspace data. |
| language | Owner | Persist English or Myanmar and refresh localized workspace controls. |
| about | Owner, staff | Version, mode and support links from /contact-settings. |

The shared settings forms read GET /settings and PUT the edited fields plus the current shop name and language required by Laravel. The server remains responsible for permissions and validation. The client never sends a whole account or settings map as a form payload.

## Verification and device checklist

Run `flutter test --no-pub test/settings_test.dart test/workspace_navigation_test.dart`. Set `MKPOS_UI_SCREENSHOTS=1` to capture the menu and sections under `artifacts/flutter-device-setup/ui-review/settings-*.png` at the repository root. The Android debug build is `build/app/outputs/flutter-apk/app-debug.apk` under mobile-flutter.

- Check the grouped owner menu and five staff sections. Open a section after scrolling, then return with app-bar Back and Android Back.
- In Receipt, change the title, open Printer and return. Verify the draft remains. Check actual paper output with an available system printer.
- In a test business, check profile updates, logo upload and removal, timezone conflict messages, payment choices at checkout and automatic price rules.
- Use test data only for backup, restore and reset. Widget tests intercept these operations and exercise confirmation and cancellation.

## Receipt output

Settings → Receipt edits the shop layout. Preview and Test use the server sample with the current draft. The saved printer profile overrides the paper supplied with a receipt without changing shop settings. Checkout, last receipt and sales reprints share the renderer. Android renders the API HTML and inline logo with embedded Myanmar and Latin fonts. Text-only receipts use an escaped fallback.

Settings → Printer stores a single profile on this device. Test print saves the profile and sends an offline sample. Check connection opens and closes the direct connection without printing. No automatic retry occurs if the connection fails.

- For A5 receipts, choose Android print dialog / PDF → Paper size → A5 → Save printer. A5 uses a 148 × 210 mm portrait sheet with a centered 118 mm invoice. The dialog also supports thermal paper and A4 with optional landscape. Select copies in Android.
- Network thermal uses raw ESC/POS TCP on a trusted network. The default port is 9100.
- Bluetooth Classic uses a paired SPP device. Allow Nearby devices on Android 12 or later, pair in Settings and refresh. Compatibility mode slows transfers. BLE-only devices are unsupported.
- Direct printing uses 384 dots for 50/58 mm or 576 dots for 80/85 mm, 1–10 copies and optional cutting. A successful send cannot confirm paper output. Check for partial output before retrying.
- Other supported platforms use the system print plugin. HTML conversion depends on the platform. Text PDF is the fallback.

Run the optional Android loopback check with `flutter run -t tool/printer_smoke.dart` on a test device. It tests the local sample through WebView and a TCP listener on the same device. Relaunch the normal app with `flutter run -t lib/main.dart` afterwards. Verify printer-specific paper, pairing, feed and cutting on hardware.

The time zone picker uses server identifiers without a live clock. The new form labels are English. Real support links, live changes and full Myanmar localization need separate verification.
