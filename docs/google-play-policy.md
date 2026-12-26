# MKPOS Plus • Android policy implementation

Reviewed 24 December 2026. The project is in preparation. No production release, web deployment, store listing or Play Console declarations are part of this step.

## Digital access

Owner billing now supports manual subscription renewal in the Flutter app. Owners can select a plan and payment method, attach a transfer receipt, submit the request and check its review status. Approval is handled by the server. The expiry strip opens Plan details. AI credit top-ups remain disabled. This build is no longer consumption-only. Manual subscription payments may conflict with Google Play's Payments policy and have not been approved by Google.

Wyne Wyne sends the Plus client variant. The server records the variant on the AI run, omits the digital billing tool and pending billing context, and instructs the model to avoid purchase directions. The app ignores legacy billing cards and only opens supported internal screen shortcuts in AI replies. Do not reintroduce a payment path via AI, tutorials, support, onboarding, push notifications or store copy. Check the **deployed** tutorial and support destinations before submitting. Do not assume a policy exception for a particular country.

A session refresh runs on return from at least 30 seconds in the background for the same signed-in online workspace. Billing can also be pulled to refresh. This depends on the server returning the approved entitlement. Do not force a sale, overwrite the cart or sign out to change plans.

## Deployment and support operations

- Deploy the Laravel changes in the separate `laravel` repository, including API and ecommerce routes, MobileSafetyController, AiAssistantController, MkposAssistant and WyneWyneRunner. Ensure the existing error_reports schema and the Office support queue are available, refresh route caches and restart workers. Test on staging before release. The app still needs these server changes for reports, self-service account deletion and support requests.
- Serve the two static pages from `laravel/public/mkpos-plus/`. Verify the live HTTPS URLs return the right content from a logged-out browser without geographic restrictions. Expected paths on the current API origin are `/public/mkpos-plus/privacy-policy.html` and `/public/mkpos-plus/account-deletion.html`. Both paths returned HTTP 200 with the expected titles in a logged-out check on 26 December 2026. Confirm availability in distribution regions.
- Confirm publisher name, monitored support email and deletion contact before publication. The current copy identifies MKPOS Plus and uses the public MKPOS Telegram and Viber contacts. Verify these contacts handle deletion and privacy requests, not sales redirects. Keep published and in-app wording in sync. Confirm the actual data retention periods, backup schedule, processing vendors, user rights and countries served with the operator.
- Users can delete their account directly from Settings > Account or Privacy & account deletion. Deploy both authenticated POST routes under /api/auth/account-deletion (code and confirm) with the existing password_reset_otps table and auth SMTP settings. Test delivery and deletion in staging with disposable owner and staff accounts. Check the server logs for file cleanup failures and retry affected files. The existing POS backup excludes online orders. A deleted account cannot be restored by importing a backup. Offline devices must reconnect before session revocation is detected.
- Keep the public deletion page and the support option for people unable to sign in or receive codes. In-app support requests from Privacy & account deletion create a high-priority Office ticket. Monitor the mobile_safety queue, verify account ownership through a trusted channel, explain the effect on shared records, remove account and associated data including service-provider copies where required, revoke sessions and confirm the result. Explain any legally retained records and their retention period. Never request a password or PIN.
- Report buttons on Wyne Wyne replies, customer chats, Sales AI replies and reviews submit a reference after confirmation. The backend looks up the source in the authenticated scope and sends text and identifiers to the Office queue. Check corresponding media using the source reference. Review reports, remove offending content, restrict offending accounts where appropriate and respond to the reporter. Shop customer blocking remains available to authorized operators in My Shop. Check report handling, moderation staffing and AI safety controls on the live service.
- Signing uses the local user profile outside Git. Back up the protected upload key and password separately in approved secure storage. Keep them out of the store assets, website, logs and app. Production ID is com.mkpos.plus. Debug and profile use com.mkpos.plus.dev.

## Data safety review before submission

These are implementation observations. Confirm actual backend and third-party behavior before making binding declarations.

| Area | Check |
| --- | --- |
| Account and merchant data | User IDs, business and personal names, email, phone, address, staff and authentication data for account management and access |
| Financial records | Sales, purchases, debts, payment references, expenses, receipts and historical subscription records |
| User content | Product photos, shop branding, uploads, backups, CSV, chat, reviews, AI conversations, selected attachments, moderation tickets and customer records |
| Location | Foreground precise and approximate location for the owner's explicitly submitted public shop location. No background location permission |
| Camera and devices | Camera scanning, selected photos, paired printer connections, printer output and user-selected files. Check SDK diagnostics and identifiers separately |
| Storage and transport | HTTPS API, server retention, cached offline records, local exports, printer and messaging integrations. Verify transport for every SDK and service before attesting |
| AI and third parties | Review actual processing agreements for AI, messaging, hosting, analytics and diagnostics. Classify service providers and user-directed transfers under the current Data safety definitions |

Before submitting, test the release artifact separately for target API, supported architectures, 16 KB page compatibility, signature and platform permissions. Provide reviewer access to authorized demo data and verify first-run prompts, including the public location flow. Complete content rating, audience, privacy, Data safety and applicable financial features declarations in Play Console. See the [local Android release candidate checks](android-release-candidate.md) for the exact validated artifacts and outstanding device checks.

## Policy references

- [Payments](https://support.google.com/googleplay/android-developer/answer/9858738?hl=en) and [access to previously purchased services](https://support.google.com/googleplay/android-developer/answer/10281818?hl=en)
- [User data](https://support.google.com/googleplay/android-developer/answer/10144311?hl=en) and [account deletion](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en)
- [AI and user-generated content](https://support.google.com/googleplay/android-developer/answer/18977446?hl=en)
- [Target SDK](https://developer.android.com/google/play/requirements/target-sdk) and [page size](https://developer.android.com/guide/practices/page-sizes)
