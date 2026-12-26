# My Shop catalog

The Flutter catalog group follows `mobile/src/shop/ShopCatalog.jsx`, `ShopPromotions.jsx`, the contacts section of `ShopConfiguration.jsx` and their reference CSS. Compare with `mobile/artifacts/shop-{catalog,promotions,contacts}-reference` when changing the layouts. The current Contacts screen uses an add FAB. Keep the Flutter filter drawer, sheet menus, compact fields, pinned actions and app-bar shortcuts.

## Access and data

Each section uses its own action permissions and the existing subscription gate. Staff with catalog access can work without Orders access. The flash-sale picker reads published products through the publications API, which also requires access to view publications. The server checks permissions again on save. When it requests an admin PIN, the app opens the shared authorization sheet and retries the same operation only after authorization.

The per-account list controllers retain loaded pages through child routes and reconcile the loaded window after changes. Contacts are fetched as one bounded list of up to 100 and displayed in batches. Publication and promotion selections persist through filters and are limited to 1,000 IDs.

## Controls and verification

| Source and controls | Expected behavior and regression coverage |
| --- | --- |
| My Shop → Publication, Promotions or Contacts | The menu retains its position on return. The menu test covers app-bar and system Back. |
| `/shop/catalog` search, filter, Apply, Reset, Clear search and filters | Search and filter results page on scroll. Tests cover empty results, categories, stock and returning from the second page. |
| Select loaded products, Clear selection, Publish and Unpublish | Confirm by product IDs or the full filtered query. Tests cover both scopes, cancellation, retry and PIN authorization. |
| `/shop/catalog/:id/edit` | Unit, description and Publish online update the preview. Cancel and Back retain the list. Save sends only publication settings and any required PIN. |
| `/shop/promotions` filters, action menu and selection | Tests exercise filtering, editing, cancelling deletion and bulk deletion. The selection bar operates on retained IDs. |
| Add promotion → New coupon or New flash sale | `/shop/promotions/new/:type` uses a full-page form. Tests cover uppercase codes, limits, defaults, product selection, overlapping promotions and per-product quantities. |
| `/shop/promotions/:id/edit` | A used sale keeps its product. The form converts UTC timestamps to business time and retains the original minute until a date is changed. Tests cover retry and timezone conversion. |
| `/shop/contacts` add, edit and delete | `new` and `:id/edit` preserve the source list. Tests cover platform changes, validation, creation, updates, capacity, delete confirmation and cancellation. |

Run `flutter test test/shop_catalog_test.dart test/shop_menu_test.dart` with `MKPOS_UI_SCREENSHOTS=1` to capture the English and narrow Myanmar layouts. Write tests use intercepted API requests. Live publication, promotion changes, customer-facing contact changes, real PIN entry, physical tablets and iOS remain unverified.
