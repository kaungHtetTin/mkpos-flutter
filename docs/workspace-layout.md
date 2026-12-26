# Workspace layout review

Use the React screens in frontend/src/screens and the final CSS cascade in frontend/src/main.jsx for the layout reference. The Flutter component theme and route contracts remain authoritative. The Sell catalog always has bottom tabs and a menu overlay.

## Route checklist

Each row groups related route patterns. A checked box means the specified layout is wired. The visual column describes the evidence available for that family. An automated check is not a complete screenshot comparison.

| Wired | Flutter route families | Layout | Visual review |
| --- | --- | --- | --- |
| [x] | /sell | Full-width toolbar, catalog and cart, bottom tabs | Flutter phone and desktop |
| [x] | /sell/cart, /sell/checkout, /sell/customer/new | Adaptive cart, order and payment panes, customer editor | Flutter widget coverage |
| [x] | /products, /products/new, /products/:id, /products/:id/edit, /products/:id/stock, /products/import | Search, selection, add, table, adaptive editor | Flutter list and editor at 1366 |
| [x] | /barcodes, /products/barcodes/:id | Barcode selection, printing and toolbar | Shared layout only |
| [x] | /purchases, /purchases/new, /purchases/supplier/new, /purchases/:id, /purchases/:id/edit | Table, supplier and purchase editors, review | Widget coverage |
| [x] | /sales, /sales/:id, /sales/:id/edit | Table and receipt editor | Widget coverage |
| [x] | /customers and /suppliers with /new, /:id, /:id/edit, /:id/payments/new, /:id/payments/:payment/edit | Account and ledger, paired forms, payment dialogs | Resize and draft tests |
| [x] | /expenses with /new and /:id/edit, /transactions with /payments/:id/edit and /supplier-payments/:id/edit | Tab-specific search, tables and editors | Shared layout only |
| [x] | /reports, /reports/overview, /reports/product-sales | Period and filter toolbar, grouped metrics and report sections | Shared layout only |
| [x] | /shop, /shop/orders, /shop/orders/:orderId with /customer, /action/:command, /requests/:requestId/review | Grouped navigation, order table, details and actions | Shared layout only |
| [x] | /shop/customers, /shop/customers/:buyer with /action/:kind and /chat/:uuid | Buyer table, history, action form and chat | Shared layout only |
| [x] | /shop/chat, /shop/chat/:uuid | Search and thread with loaded conversation list | Shared layout only |
| [x] | /shop/reviews, /shop/reviews/:reviewId/edit, /shop/report | Review and reply sections, report controls | Shared layout only |
| [x] | /shop/catalog, /shop/promotions, /shop/contacts and resource /:id/edit, /new or /new/:type | Publication table, resource controls and editors | Shared layout only |
| [x] | /shop/delivery, /shop/methods with /new and /:id/edit, /shop/storefront, /shop/fulfillment, /shop/cover, /shop/logo, /shop/location | Configuration navigation, editor surfaces | Shared layout only |
| [x] | /shop/sales-ai with /configure, /wallet, /topups, /topups/:id, /telegram, /telegram/groups/:id | Configuration and nested actions | Shared layout only |
| [x] | /settings and account, shop, timezone, receipt, barcode, printer, payments, prices, security, data, language, appearance, about | Grouped index, persistent section links, price and data editors | Shared layout only |
| [x] | /access with roles and staff create, edit and password, /billing, /billing/request/:id | Roles and staff actions, payment and access editors | Shared layout only |
| [x] | /assistant, /assistant/actions/:id, /assistant/error-report-requests/:id, /sell/offline-sales | Full-width workspace, retained chat and offline controllers | Shared layout only |
| [x] | /login, /signup, /forgot-password, /session, /account, /setup, /shop/setup, /workspace, /components, /diagnostics | Retain standalone authentication, setup and startup constraints | Existing coverage |

## Sizing and regression checks

Use the width available inside the workspace after navigation and padding. Static pages use `MkPageBody` with a 1200 logical pixel ceiling. Give single-task forms a narrower frame and let multi-section forms reflow. Shared menus, sheets and pickers have width limits of 480, 640 and 768 respectively. Decision dialogs use 440 and allow scrolling when the keyboard or large text reduces the space for actions.

Run the responsive suite from `mobile-flutter` in PowerShell. Set `MKPOS_UI_SCREENSHOTS` to `1` for local review images.

```powershell
flutter test --no-pub test/responsive_matrix_test.dart
$env:MKPOS_MATRIX_LANGUAGE = 'my'
flutter test --no-pub test/responsive_matrix_test.dart
Remove-Item Env:MKPOS_MATRIX_LANGUAGE
```

The route loop checks 13 combinations of viewport and text scale. Separate tests cover authentication, draft retention during rotation, keyboard visibility, dialogs, pickers, checkout and chat. Some transaction fixtures use English action labels in both runs. Inspect populated states separately when changing a feature.

## Verification

- [x] Exercise the Sell and Products toolbar at 320, 393, 599, 600, 639, 640, 768, 960, 1023, 1024, 1280, 1366, 1440 and 1920 logical pixels. Check the original list request count and action placement.
- [x] Verify desktop sidebar toggling, overlays, form dismissal, return state and customer draft retention during resize.
- [ ] Compare each populated nested route side by side with its React screen for every width, theme and language.
- [ ] Profile scrolling and switching on representative desktop and tablet hardware.
