# Login, signup and password recovery

This records the authentication portion of Phase 1. The subsequent [navigation delivery](navigation-implementation.md) now opens the permission-aware shell with placeholder destinations after successful authentication. Business setup and actual business modules remain separate deliveries. Session refresh and logout are available through the shared shell.

## Reference and API coverage

The source flows are `mobile/src/app/AuthScreen.jsx`, `AuthReferenceParts.jsx`, `authLocale.js`, the password-reset form, and Laravel's `Api/AuthController.php` and `PasswordResetController.php`.

| Page / event | Existing endpoint | Behavior |
| --- | --- | --- |
| Login | POST `/auth/login` | Email, password, Remember me; accepts legacy passwords without imposing signup's minimum length. |
| Signup | POST `/auth/register` | Business and owner names, email, password and confirmation; minimum 8 characters; successful response signs in automatically. |
| Startup / account refresh | GET `/auth/me` | Restores current identity, permissions, action permissions, business and subscription metadata. Network failures retain the saved token and offer Retry / Sign out. |
| Logout | POST `/auth/logout` | Clears local credential and account first, then revokes the captured token. Reports when remote logout cannot be confirmed. |
| Forgot password | POST `/auth/forgot-password` | Owner email, generic server response, resend cooldown, different-email action. |
| Reset password | POST `/auth/reset-password` | Six-digit code, new password (8–128 characters), matching confirmation; success clears code/passwords and returns to login. |

All requests use the existing HTTPS base and native token headers. No backend code or production data was changed for verification. Errors preserve Laravel messages and field errors, including duplicate email, inactive accounts, throttling and invalid reset codes. Mutation requests are not retried automatically. A timeout does not prove the server canceled the operation.

## Session and navigation

- Remember me checked stores only the access token in native secure storage; unchecked clears any older persistent token and keeps the new token in memory for this app process. Signup persists its token. Server expiration still applies. Passwords are never written to application storage or logs; native autofill is managed by the operating system.
- An authenticated 401 invalidates the matching token and returns to login. A late 401 for an older token cannot invalidate a newer session. Stale login responses are discarded and their issued tokens are revoked where possible. Storage mutations are serialized against logout.
- Signup and recovery use separate routes. Returning to login preserves the same source element, typed values and scroll, with no initial request. Successful authentication replaces the route stack; logout clears account state and password drafts.
- English/Myanmar controls use the shared theme and a Myanmar font fallback. Server messages remain server-provided. Auth uses the Capacitor design: original SVG artwork and Lucide paths, wave background, 480px bounded stacked layout, borderless panel, external labels, compact icon fields, Remember me / Forgot password row and inline account links. The same layout remains bounded on wider screens.
- The original app bar is restored, including title, EN/Myanmar toggle and signup/recovery Back. The additional signup card heading and duplicate page Back control are removed. Development utilities remain at `/components` and `/diagnostics`; Components is also accessible from the signed-in account screen.

## Automated control checks

`test/auth_test.dart` uses an intercepted HTTP transport and fixture accounts. No live registration, password reset or account modification was performed.

| Control / state | Handler / expected result | Observed in widget/controller tests |
| --- | --- | --- |
| Login / keyboard Done | Validate, send one native login request, show account | Success, empty validation, request body and headers verified; controller rejects duplicate submission. |
| Remember me | Persist checked; memory only unchecked | Secure-storage mock restart/read verified; older persistent token removed when unchecked. |
| Show / Hide password | Reveal only the selected field | Login visibility toggle verified; shared implementation used by confirmation/reset fields. |
| Create account | Open signup without discarding login draft | Same login element, values and scroll after page Back; device Back dispatch also covered. |
| Signup submit | Validate confirmation and server fields, then sign in | Local mismatch blocks network; duplicate-email error preserves draft; editing clears field error; successful retry signs in. |
| Language | Switch English/Myanmar without discarding values | Toggle exercised on auth route; light/dark Myanmar layouts tested at 320, 768 and 1366 widths with 2× text. |
| Forgot password / Back | Open recovery and resume login | Page Back returns with saved email. |
| Send reset code | Lock sent email and show code/password fields | Request intercepted, sent state and read-only email verified. |
| Resend code | Disable until server cooldown expires | Initial cooldown disabled state verified; actual expired-cooldown tap remains manual. |
| Use a different email | Clear recovery secrets and return to email step | Verified. |
| Reset password | Send confirmed password/code; preserve on error | Invalid-code response and successful retry verified; success removes password fields. |
| Refresh account | Reload authenticated metadata | GET `/auth/me` verified. Shared refresh dispatcher also has independent coverage. |
| Sign out | Clear identity, revoke captured token, replace account route | Verified; offline remote failure, late login response and slow secure write cannot restore signed-out account. |
| Retry session | Retain token during network error and retry restore | Controller and rendered startup Retry verified. |

Verification on 2026-12-09: formatting and analysis pass, all **54 tests pass**, Android arm64 debug and web builds succeed. The APK at `build/app/outputs/flutter-apk/app-debug.apk` was installed and the activity launched on device `25028PC03G` (Android 15). The phone was locked during installation, so rendered native auth interaction is not yet verified. Auth success/error tests use intercepted HTTP; real live-account login, registration and reset email delivery await user acceptance. iOS builds, Keychain and gesture behavior require a Mac/iOS device and were not verified here.

## User acceptance checklist

2026-12-10 design correction: the request to match Capacitor with its app bar supersedes the prior app-bar removal and experimental component restyling. The unfinished general theme changes were reverted. The authoritative visual sources are `mobile/src/styles/auth-reference.css`, `AuthReferenceParts.jsx`, `AuthScreen.jsx`, the language toggle, shared theme runtime and saved `mobile/artifacts/auth-reference/screen-105.png` / `screen-106.png` references. Auth-specific measurements live centrally in `core/theme/auth_theme.dart`; shared fields support external labels. Compact dimensions follow the explicit source design; other screens retain their normal shared component sizes. Native account submission remains a user acceptance check.

Correction checks: analysis is clean and all 54 tests pass, including restored app bars, form events and source state on Back. Android debug builds and installs successfully. The connected phone locked before rendered comparison, so final native visual parity is pending; do not treat source measurements or layout tests as a completed pixel comparison. Original Lucide icon paths are included with their ISC license at `assets/branding/lucide-license.txt`.

1. Sign in with an existing owner account and a staff account; verify the real business/name/role. Check wrong credentials and inactive-account messages.
2. Check Remember me, sign in, close/relaunch and confirm restoration. Repeat unchecked and confirm relaunch requires login. Test an expired token and a startup with network unavailable, then Retry.
3. Open signup, verify required fields, invalid email, short password and mismatched confirmation. Register only an intended new business and confirm auto sign-in. Test duplicate email.
4. Return from signup/recovery with page Back and Android Back. Confirm the login draft and scroll remain. After successful login, Back must not reveal password forms.
5. Use a business owner's email for recovery; check email delivery, expired/incorrect codes, resend cooldown, different email, and successful reset. Sign in with the new password.
6. Refresh, sign out and confirm account details are gone. Repeat while offline and read the remote-logout notice.
7. Check keyboard/autofill, English/Myanmar, dark mode, landscape and tablet layout. iPhone/iPad build, Keychain and interactive Back require macOS/device verification.
