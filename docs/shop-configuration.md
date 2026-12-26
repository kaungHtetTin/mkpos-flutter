# My Shop configuration

The eight entries in the Configuration group use full-page Flutter routes. The shop identity shortcut also opens Storefront. The reference screens are in `mobile/src/shop`. The authenticated endpoints are in `laravel/routes/ecommerce.php` and the shared logo uses `/settings/logo`.

## Controls and verification

The checks below use fixture data in `test/shop_configuration_test.dart` and `test/shop_menu_test.dart`. They exercise the app router and intercepted HTTP requests.

| Controls | Handler and expected outcome | Observed |
| --- | --- | --- |
| All eight menu items and Manage storefront | Push the selected screen. App-bar Back or system Back should restore My Shop. | The same menu element and scroll position returned with no extra data requests. The tests alternate the two Back controls across entries. |
| Add delivery zone, Save delivery, Cancel | Validate whole fees, post the zone and return to the list. | Invalid fees blocked the request. A rejected save retained the draft. The created row appeared on the original list. |
| Actions · Downtown, Edit delivery zone, Delete delivery zone | Open the same bottom menu as Payment methods. Show only the actions allowed for this zone. Edit opens the full-page editor. Delete requires separate confirmation. | Back and Close panel dismiss the menu without a write or list reload. Cancel preserves the zone. Confirming deletion removes only the selected row. Read-only staff see no menu. |
| Payment method actions, Edit payment method, Bank transfer, Active, Save changes | Edit a manual method via its ID. | The transfer fields appeared, the active switch changed the payload and the saved account number was masked on the list. |
| Opening hours, Set weekly hours, Temporary closure, Save changes | Validate the closure date, then merge the public fields with fresh settings. | An incomplete closure blocked save. The request included seven days and retained pickup details and delivery fees. |
| Instructions for buyers, Save changes | Update the preview and save pickup fields. | The preview reflected the edit. The latest announcement was retained and shared owner fields were omitted. |
| Remove, Undo removal, Save changes | Stage cover removal and allow reversal. | The delete request ran only after confirmation and save. |
| Set your shop location, Back | Route an owner from a location-required response to the GPS page. | Back restored the blocked page without a write or refetch. Opening the location page did not request GPS. |
| Sales AI Configuration, Representative name, Tool permissions, Save changes | Update the versioned settings and return the new record to the overview. | The name and permission changes persisted in the mock response and the overview did not reload. |
| Telegram settings, Refresh, Test connection, Register webhook, Add group, Save group, Clear search | Save the settings and numeric limits, protect unsaved changes and confirm webhook replacement. | Refresh respected cancel and discard. The connection response appeared. Default registration did not replace another webhook. Cancel prevented replacement. Group create, update and clear search worked. |
| Top up, Submit top-up, Cancel, Cancel request | Validate the amount and receipt. Confirm pending cancellation with the record version. | Missing information blocked submission. Cancel returned to Sales AI. A confirmed cancellation changed the matching history row without another list request. |

The tests also cover view-only access, narrow dark layouts with enlarged Myanmar text and read-only rendering of the balance book, top-up form, shared logo and public location. Screenshot capture uses `MKPOS_UI_SCREENSHOTS=1`.

## Android device check

The debug build installed and launched on the connected Android phone. All eight entries were visible under My Shop. Delivery zones displayed the live list and Add delivery zone opened the new form. Android Back restored the list without saving. After the menu update, the first zone's Actions button opened a sheet with Edit delivery zone and Delete delivery zone. Close panel restored both rows at their original positions. No live data was changed. All 43 focused Configuration and My Shop tests passed and static analysis reported no issues.

## Remaining checks

The automated checks do not verify a live GPS publication, gallery selection, file uploads, actual funds, external Telegram calls, opening the public URL, every keyboard path, every date picker interaction, every pagination boundary or iOS behavior. Test these with a dedicated account and device. Capture screenshots with synthetic data, especially for bank accounts, payment proofs and location details.
