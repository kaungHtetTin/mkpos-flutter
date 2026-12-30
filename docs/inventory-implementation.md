# Products CRUD implementation

## Delivery scope

Products now replaces the navigation placeholder. The Capacitor references are `mobile/src/products/ProductsScreen.jsx`, `ProductReferenceForm.jsx`, `ProductReferenceParts.jsx`, `ProductReferenceStock.jsx`, `ProductUnitFields.jsx`, `ProductPhotoField.jsx`, `MarketplaceCategorySelect.jsx`, `productUtils.js` and their product CSS. Existing Laravel contracts remain unchanged.

Included: paginated Products list, summary and low-stock sheet, search/barcode scanner entry, category/stock/sort filters, product details, full-page create/edit, three Basic / Inventory / Prices steps, category selection or typing, marketplace assignment, SKU/barcode, edit description, stock/purchase units, conversion, opening/current stock, cost, low-stock threshold, manual/automatic selling prices, product photo upload/camera/crop/removal, stock adjustment/history, single/bulk deletion, permissions, subscription checks, server validation and admin PIN.

Internal barcode generation, standalone category/price-rule administration, full translated product copy, Android picker process-death recovery and physical iOS acceptance remain outside this delivery.

## CSV and barcode labels

- Products exposes Import CSV and Export CSV in its header. At narrow widths with large text they share a Product CSV action sheet. Export reads all matching pages using the applied search, category, stock filter, sort and price types, then opens the device file saver.
- Import requires Products access plus the owner role or `products.import`. On `/products/import`, select a UTF-8 CSV with a Name column, up to 5 MB and 5,000 products. Local checks run before upload. Upload for review sends the original file to `POST /product-imports`. Only Import products or Resume import calls the processing endpoint. Pause stops after the active batch. Open a saved import to check issues or resume after interruption.
- Barcode printing is a standalone Tools entry at `/barcodes` with Products access. A product action opens `/products/barcodes/:id` with one product selected. Search and select loaded products across pages. Pull to refresh clears the selection. Check the copy count and label format before printing.
- The page reads Settings > Barcode at print time. A format override applies only to this job. Code 128 labels follow Settings > Printer > Barcode printer. The default system dialog supports sheets and rolls at actual size. Android TCP and Bluetooth Classic send roll labels directly using TSPL, ZPL or ESC/POS. Receipt settings remain independent.
- Test coverage in `test/product_tools_test.dart` includes filtered exports, local review, file saving, multipart upload, batch processing, permission checks, navigation and PDF pagination. Physical label alignment and scanner readability need verification with the target printer.

## Shared appearance

- Cards and normal form inputs inherit the approved login/signup `MkSurfaceStyle`. No product-specific border or button size system was introduced.
- Continue, Previous, Cancel and Save use `MkActionStyle` dimensions through `MkButton`; `MkFormActions` pins the equal-size pair above common bottom navigation.
- Headers, Back, drawers and close buttons reuse `MkAppBarStyle`, `MkNavigationStyle`, `MkDismissButton` and the existing workspace shell.
- Filters share `MkFilterChoices` with Sell, use compact radio rows with 48px minimum targets, and keep the main drawer's responsive width. Filter trigger/red badge are shared.
- Forms keep the Capacitor three-step hierarchy and bounded 720px content. Lists and forms support phone/large-screen widths, dark mode and scaled text. Checkout's special money inputs remain untouched.

## Data and safety behavior

`InventoryController` owns the retained account-scoped product list, filters, metadata and record cache. Returning from nested forms/details retains the mounted source, loaded pages, search, filters and scroll without refetching solely for Back. Successful mutations reconcile the loaded list window and summaries while preserving query/scroll; affected already-loaded Sell rows are updated. Logout/account changes clear inventory caches and reject stale responses.

| Operation | Existing API |
| --- | --- |
| List and filters | GET `/products` with bounded limit/offset, `with_total`, q/category/stock_status/sort |
| Metadata | GET `/categories`, `/products/summary`, `/price-types`, `/settings` |
| Marketplace taxonomy | GET `/products/marketplace-categories` |
| Detail/create/edit | GET `/products/{id}`, POST `/products`, PUT `/products/{id}` |
| Photo | Multipart POST or DELETE `/products/{id}/photo` |
| Stock/history | POST `/products/{id}/adjust-stock`, paginated GET `/products/{id}/stock-movements` |
| Deletion | DELETE `/products/{id}` or POST `/products/bulk-delete` |

Stock unit is immutable on edit. Purchase conversion preserves canonical stock and per-stock-unit cost. Automatic prices use server rules for markup, minimum profit and rounding. Marketplace updates use the merchant's assignment version rather than the taxonomy's version. Server reservation conflicts remain visible. PIN challenges retry only after authorization. Product photo retry retains the saved ID and updates that record, avoiding duplicate creation. An ambiguous new-product timeout/server failure blocks another create and asks the user to check Products first.

Photo processing produces an oriented square JPEG no larger than 50KB. Android gallery/camera use image_picker; iOS camera/photo usage descriptions are configured by the platform script. Native picker permissions and actual camera behavior still need device acceptance.

## Control and return-flow record

Methods: **widget** means rendered controls with intercepted HTTP; **device** means read-only interaction on the connected Android phone; **unit** means isolated calculation/image preparation. No live products were created, updated, deleted or stock-adjusted for verification.

| Control | Handler / expected result | Evidence |
| --- | --- | --- |
| Products bottom tab | Open retained InventoryIndex | widget + device |
| Add product | Push `/products/new` | widget + device |
| Continue / Previous / numbered steps | Navigate retained wizard draft | widget + device walkthrough; step handlers reviewed |
| Cancel / header Back / Android Back | Return to source Products or originating detail | widget checks retained source element, query, loaded pages and no new request on unchanged Back; device cancellation |
| Category chooser | Set category; typing remains available | widget |
| Marketplace category | Select/clear assignment with merchant version | widget selection/version check; clear handler reviewed |
| Stock/purchase units and entry-unit selectors | Convert quantities and costs correctly | widget: 2 cartons of 12 -> 24 units; 24,000/carton -> 2,000/unit |
| Manual/automatic prices | Apply enabled pricing rule | widget automatic Credit payload + unit markup/min-profit/rounding checks; manual mode handler reviewed |
| Save product | One create/update, show validation, PIN retry, retain draft on failure | widget |
| Add/change photo, Upload, Camera | Open source sheet and native picker, then crop | widget injected Upload + failed-photo retry; physical picker/camera pending |
| Crop zoom/Reset/Use photo | Prepare bounded square JPEG | unit compression/orientation/size checks; gesture/buttons require native acceptance |
| Remove photo | Queue DELETE only after saving | handler reviewed; native mutation intentionally not exercised |
| Product search | Debounced bounded query with retained search | widget; device list/navigation |
| Scan product/form barcode | Reuse Sell scanner; return scanned value | handler reuse reviewed; physical scanning not repeated |
| Filter trigger/close/Apply/Reset | Open common-width drawer; draft choices apply/reset | widget + device drawer review |
| Actions / Product details / Edit / Stock | Open nested destination | widget + device read-only review |
| Low-stock summary | Paginated read-only stock sheet and stock link | handler reviewed; live empty state/device |
| Select products / Select loaded / Delete selected | Confirm bulk delete once | widget |
| Delete / Cancel / Authorize | Cancel safely; PIN-protected delete | widget |
| Add/remove stock / Save adjustment | Validate non-negative final stock; handle reservation conflicts; update history | widget |
| Refresh / pagination / Retry | Bounded pages, retained refresh, local error/retry | widget/controller checks; retry handlers reviewed |
| Permission-gated actions | Read-only staff sees details without mutation controls | widget |

## Verification

Final automated checks: formatting, analyzer, 135 Flutter tests, Android arm64 debug build and responsive web build. Inventory screenshots use actual font assets at 360px, 320px with 2x text/dark theme and 1366px. Existing authentication, Sell, cart, checkout and navigation regressions remain covered.

The APK is `build/app/outputs/flutter-apk/app-debug.apk`. Build/test logs and UI captures are under ignored `artifacts/flutter-device-setup/` at repository root. The app was installed/launched on the connected physical Android phone. Read-only interaction verified the live 24-product list and summary, filter drawer/close, all three new-product steps, app-bar Back, opening an existing product for editing and returning with Android Back, and the stock-adjustment form with existing movement history. Form actions remained pinned above bottom navigation. A native review caught excessive filter spacing; shared compact choices corrected it. A delayed category response now updates an already-open filter drawer without reopening it. No live mutations were performed. iOS cannot be built or tested on this Windows host.

## User testing checkpoint

1. On a test product, create through all three steps. Check required fields, duplicate barcode/server validation and Cancel/Back.
2. Test base/purchase units, cost conversion, manual/automatic prices and low-stock threshold using your price rules.
3. Choose a photo from gallery and camera, crop/zoom/reset, save/change/remove it; check camera/photo permission denial and cancellation.
4. Edit a test product; verify stock unit stays locked, PIN protection, description and marketplace assignment updates.
5. Add/remove test stock, inspect history, and verify reserved-stock conflicts using an authorized test record.
6. Search/filter, scroll multiple pages, open a record then Back. Check search/filter/scroll retention. Test single/bulk deletion only on disposable test records.
7. Check read-only staff permissions, large text, landscape/tablet and iOS when available.

Wait for the user's acceptance before continuing to another module or marking Inventory accepted.
