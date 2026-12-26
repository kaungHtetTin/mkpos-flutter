# Sell POS delivery

The requested Sell interface replaces the `/sell` placeholder and follows the current Capacitor three-step flow. It uses the existing live Laravel API. This is a user-testing checkpoint, not acceptance of the entire sales/offline roadmap phase.

## Reference and shared styles

Reference: `mobile/src/sell/SaleScreen.jsx`, `CartLineFrame.jsx`, `saleUtils.js`, `sellLocale.js`, and the final rules in `mobile/src/styles/sell-reference.css` and `sell-module.css`. The source screenshots under `mobile/artifacts/sell-module/` were inspected alongside the source.

`lib/core/theme/sell_theme.dart` centralizes the compact Sell typography, fields and button/card treatment. Shared colors, radii, panels, notices and buttons remain in the app design system. Original Lucide paths are supplied through `MkReferenceIcon`. Customer creation is a full page; filters, customer selection and authorization use secondary surfaces. The existing drawer and bottom bar remain mounted throughout checkout.

| Route / surface | Delivered controls and behavior |
| --- | --- |
| `/sell` | Search with 300 ms debounce and clear; barcode camera/manual entry; product count; price selector; horizontal photo/name/unit/SKU/price/stock cards; add product; retained cart badge and View cart footer. |
| Right filter drawer | Category, price type and name sorting; Apply closes after successful repricing; Reset restores defaults and closes after successful repricing; close/scrim/Back dismissal. |
| `/sell/cart` | Product lines, sold and FOC quantity fields/steppers, pack increment, below-cost/stock warnings, line totals, remove, add more, subtotal and Continue to checkout. Quantity controls span the card on phone widths. |
| `/sell/checkout` | Customer selection, order totals/discount, payment choices, Paid now and Pay full/clear, unpaid balance/change, complete-sale action, field/server errors and temporary Admin PIN authorization. Payment controls share the order-summary card. |
| Customer picker | Bounded endless search results, pending choice, explicit Confirm, walk-in option and separate New customer route. Keyboard space is accounted for. |
| `/sell/customer/new` | Retained-cart summary, name/phone/email/address/note, required-field/email validation, Cancel and Create customer. Success selects the customer and returns to the existing checkout. |
| Completion | Receipt number/date, totals, customer, payment method, Print receipt and Start new sale. Receipt errors retry only the receipt read. |
| Checkout Sale menu | Print last receipt and open app navigation. |

## API and state

- Read-only: `/products` with `with_total`, `limit=20`, `offset`, `q`, `category`, `sort`; `/categories`; `/settings`; `/products/barcode/{code}`; protected product photos; `/customers` with bounded pagination; `/sales/{id}/receipt`; `/sales/last/receipt`.
- Mutations: `POST /customers` and `POST /sales` retain existing contracts. No backend changes are needed. Owner/flat action permissions and server authorization remain enforced; subscription failures lead to Billing while retaining the sale draft.
- Sold quantity contributes to revenue; FOC consumes stock without adding revenue. Money totals follow the Capacitor integer rounding, discount clamp, paid/unpaid and change rules. Unpaid sales require a customer. Repricing rejects the whole change if any cart product has no valid price.
- Duplicate completion taps are blocked while saving. A known saved sale is committed before fetching a receipt. A connection/unknown server failure locks resubmission and offers a read-only last-receipt check, avoiding automatic duplicate POSTs. There is no automatic retry of sale mutations.
- Pagination deduplicates IDs, uses raw page lengths for offsets, retains loaded rows on incremental failure and ignores stale responses. Account/logout changes clear cart, selections, receipts and loaded catalog; late responses cannot restore them. Photo cache URLs include account scope.
- Cart, tender, filters, query, loaded pages and scroll remain in memory while navigating. Back does not reload the catalog. Nested routes participate in Android predictive Back; drawer dismissal takes precedence. Tapping the Sell bottom destination returns to the product root while retaining the cart.

## Verification

Automated checks use intercepted requests and fixture data. No production sale or customer was created, and no physical receipt was printed for verification.

The suite covers math/FOC/credit, atomic repricing, pagination/stale responses/retry, PIN/422/402/network failures, receipt retry without duplicate POST, busy-state protection, customer creation/confirmation/walk-in, filter apply/reset, debounced search, checkout completion, logout during a request, draft retention and nested Back. Layout checks cover 320, 393, 768 and 1366 logical pixels at 2× text, alongside existing English/Myanmar light/dark navigation checks. Shared theme tests check readable Sell foreground colors.

`flutter analyze`, all **99 tests**, Android arm64 debug build and web build pass. Native configuration is repeatable; iOS has a camera usage description. Android's Kotlin incremental compilation is disabled because the C: Pub cache and D: workspace otherwise fail relative-path caching when compiling the scanner plugin.

The update was installed on the connected Android phone. Live catalog loading, adding a product, Cart and Checkout layout, and retained quantities were observed. Hardware Back was verified to dismiss the drawer while staying on Checkout, return from Checkout to Cart, and then from Cart to Sell. A native-only predictive Back exit was found and fixed by advertising nested route handling through each active branch route; a resumed-app platform-channel regression test covers this. Pay full was also checked to show Fully paid without submitting. The local test cart was cleared and the phone was left on Sell. No real sale was submitted. Screenshots and logs are kept under ignored `artifacts/flutter-device-setup/`.

## User test checkpoint and limits

1. Compare Sell, Cart, Checkout and New customer with Capacitor. Test search, category/price/sort filters, scanner/manual barcode, quantity/FOC/pack changes, remove and add-more.
2. Use header/device Back, open and dismiss the drawer, switch tabs, then return to Sell. Check draft and catalog state.
3. Try customer selection/cancel/confirm and new customer validation. Test real customer creation and sale completion only with records you intend to create.
4. Check full/partial/credit/FOC payment, discount/change, receipt retry and Admin PIN behavior with appropriate test records/accounts.
5. Test enlarged text, Myanmar, dark mode, rotation and a tablet. Verify camera permissions and an actual barcode on the phone.

See [offline sales and synchronization](offline-sales.md) and [device printing](settings-implementation.md) for the current implementation and hardware checks.

## UI refinement

See [Sell UI review](sell-ui-review.md) for right-aligned footer actions, a larger responsive discount input, aligned totals, font corrections and screenshot-based coverage of all Sell components. The updated automated suite has 104 passing tests.

## Checkout flow update

The user approved a dedicated phone/tablet checkout concept after reviewing the original flow. See [Checkout design implementation](checkout-ux.md) for the focused checkout shell, split tablet layout, payment-method selector, numeric keypad, tender shortcuts, retained business rules and current verification. This supersedes the earlier stacked-card checkout and payment-method chips.
