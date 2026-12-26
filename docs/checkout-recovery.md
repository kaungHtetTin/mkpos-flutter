# Checkout recovery and verification

## Rollout

Deploy the Laravel migration `2026_12_25_000001_create_operation_receipts.php`, the updated API routes and `RecordOperation` together. Apply the migration to the same database as the POS records before enabling the new API code. Existing clients can continue to submit without an operation ID. A Flutter build connected to an older API can still show a saved result when the POST succeeds, but cannot verify an interrupted request through Check status.

## Online writes

The Flutter client generates a new UUID for each submission. The server reserves that UUID for the authenticated user and business in the same transaction as the sale, purchase, expense or contact write. The receipt stores the operation name and resulting record ID. It contains no payment data, PIN, cart contents or customer name.

* A successful write can be verified with `GET /api/operation-status/{uuid}`. A repeated committed UUID returns HTTP 409 and `operation_exists`.
* A failed validation does not consume the UUID. An unknown UUID returns `confirmed: false`. An in-progress request can still commit later. Do not automatically post again.
* An interrupted checkout checks its original UUID. The latest receipt on a shared register can belong to another cashier.
* Offline invoices use the existing offline sale UUID and queue. Check the rejected items and underlying server message before retrying. Retry the original invoice to preserve its identity.

## On-device state

Cart snapshots, held sales, quick products and saved chat replies use the scoped secure work store. The workspace clears this data when its account scope is cleared. An interrupted cart appears in Held sales. The cashier reviews changed prices and stock before resuming. The amount tendered is intentionally blank after recovery. A backup marked with a pending operation ID must be checked before it can be cleared.

Quick products use sales completed on this device. Long press a product to add or remove a favourite. Opening a quick product fetches its current details or consults the offline catalog. An order shortcut opens the existing review form. Chat and report shortcuts prepare text for review, with no automatic submission.

## Regression checks

Run `php vendor/bin/phpunit tests/Feature/OperationReceiptTest.php` only with the isolated Laravel testing database. Run `flutter test test/sell_test.dart test/workflow_ux_test.dart test/offline_test.dart test/finance_test.dart test/contacts_test.dart test/shop_orders_test.dart test/settings_test.dart` from the Flutter project. Verify the same-business second checkout, duplicate UUID, cross-business lookup, failed payment validation, interrupted cart, held price review and retained list filters.
