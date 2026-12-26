# Offline sales for Flutter

## Using the POS

Open Sell while online with an active subscription and Sell access. Wait for **Offline cache ready**. For offline startup after a restart, the account must have a saved sign-in on this device. An expired subscription, expired session reported by the API, or a different login cannot unlock the saved offline session. There is no offline password login.

When the API becomes unreachable, Sell uses the last complete download of active products, categories, prices and receipt settings. Search, barcode lookup, filters, cart and local receipt printing continue to work. Offline checkout accepts fully paid walk-in sales using cached payment methods. Customer credit, FOC-only lines and below-cost transactions that need server authorization require a connection. Review the full amount before confirming. Only the phone’s Printer settings are available from Settings during offline use.

**Menu → Offline invoices** shows pending, syncing, conflict and completed sales. Use the sort menu for oldest or latest first. Open a receipt from a row or its action menu. Print uses the existing device printer profile. Each local receipt has an OFF number and shows the server receipt number once confirmed. The local display uses the device clock. The payload records the original UTC instant.

When the app is running, the queue syncs after reconnecting and on opening the app online. Android listens for network changes. Foreground retries also run on a timer, on resume and on pull-to-refresh. Sync now submits waiting invoices. Retry moves a conflict back into the queue. Review server errors such as insufficient stock first. If the server now requires a PIN, interactive sync can request it. The PIN is never stored with the invoice.

## Data and recovery

- The application-support directory holds an account-specific catalog and a separate file for each invoice. Writes use a temporary file, flush and rename. Keep the app installed and its storage intact until waiting invoices are confirmed. Clearing app data or uninstalling can erase pending sales.
- The secure session grant is bound to the saved token and API environment. Signing out clears offline access. Re-enter the original business and user account online to recover that account’s waiting invoices.
- The queue sends one sale at a time, oldest first, to POST /sales/offline-sync. A saved UUID is reused on all attempts. In-flight status exists only in memory so a restart leaves unconfirmed rows pending. Laravel recognizes an existing UUID and returns its original sale. A failed acknowledgement never creates a fresh UUID.
- If the connection check fails before an online sale is sent, review the offline checkout and confirm again. If an ordinary POST /sales may already have reached Laravel, check Sales before re-entering it. An ambiguous online sale is never automatically converted to an offline invoice.
- Pending and conflict quantities reduce the local stock estimate. Server validation remains authoritative. Cached quantities can be stale when multiple tills sell the same products.
- Local invoice data lives in the app sandbox and is separate from server backups. Test synchronization against fixtures or a designated test business.

## Checks

Run `flutter test --no-pub test/offline_test.dart`. Setting `MKPOS_UI_SCREENSHOTS=1` captures pending and conflict screenshots under `artifacts/flutter-device-setup/ui-review` at the repository root. The suite uses fake HTTP responses and verifies independent native file writes in a temporary directory, account isolation, restart recovery, sale validation, retry, authorization, receipt dispatch and Back navigation.
