# MKPOS Flutter development roadmap

## Product agreement

- Flutter/Dart, one application for Android and iOS. Web is an optional responsive preview.
- Preserve current Capacitor mobile UX flow, page hierarchy, business rules, labels and control placement. Modest typography/card/component improvements are allowed.
- Support larger screens and landscape with the same tasks and navigation order. Use width-aware layouts, bounded forms and additional columns where appropriate.
- Reuse the live Laravel API and its tenancy, permissions, subscription gates and validation. No backend rewrite.
- Implement one phase at a time. Each phase ends with a reviewable build, evidence, known gaps and a user test checklist. User testing and a request to continue are the gate to the next phase.

## Reference inventory

Inspect these again before implementing each relevant phase; this inventory is not a claim of complete feature parity.

- App/auth: `mobile/src/app/App.jsx`, `AuthScreen.jsx`, password-reset, setup and session handoff flows.
- Shell: `mobile/src/navigation/AppShell.jsx`, `modules.js`, `PageAppBar.jsx`, `SwipeRefreshShell.jsx`, retained views and history helpers.
- API: `mobile/src/api/client.js`, `laravel/routes/api.php`, `laravel/app/Http/Controllers/Api/AuthController.php`, and each module's controller.
- Branding/design: `mobile/public/branding/`, `mobile/src/styles/`, shared theme and localization sources.
- Native capabilities: existing Capacitor adapters for scanning, printing, files, share, notifications and Android system bars. Select Flutter counterparts only in their corresponding phase.

Current menu, preserved in Phase 1:

| Group | Destinations in order |
| --- | --- |
| Operations | Sell, Products, Purchases, Sales, My Shop |
| Contacts | Suppliers, Customers |
| Finance | Expenses, Transactions, Reports |
| Administration | Billing, Access, Settings |

Sell is the default workspace when permitted, followed by Products or the first enabled module. Preserve language switching, account controls and permission-aware visibility. Assistant, setup and other secondary destinations must follow the existing shell behavior.

## Phases

| Phase | Scope | User testing checkpoint |
| --- | --- | --- |
| 0 — Foundation | Dart project, generated Android/iOS configs, live HTTPS API configuration, token-store adapter, visual tokens, responsive setup screen, API health check. | Flutter 3.50.2 installed; formatting, analysis, 15 tests and web build pass. Android debug APK built, installed, launched and visually checked on a physical Android 15 arm64 phone. **Android ready for user testing; iOS, tablet/landscape checks and user acceptance remain pending.** |
| 1 — Identity and shell | Login/register/reset/setup according to existing flow; secure token persistence; `/auth/me`, logout, expiry; permissions, subscription gates, English/Myanmar foundations; grouped navigation and shared refresh shell; retained route state and Back. | Owner/staff login, restart/session restore, validation, logout/expiry, permission visibility, Android Back/iOS gesture, drawer/large-screen navigation. |
| 2 — Inventory | Products, categories, price types, photos, barcode lookup; list/detail/create/edit/stock adjustment; filters, summary and permission checks. | Endless scrolling, filters, calculations, photo selection, full-page forms, save/cancel/Back state retention. |
| 3 — Contacts | Customers/suppliers, linked history, statements, balances and payments. | Directory/detail/payment flows; source preservation; linked-history safeguards; validation. |
| 4 — Purchasing | Purchase create/edit/receiving/detail/history, units, FOC and costs. | Totals, receiving and stock effects, supplier links, admin authorization and retry. |
| 5 — Sell and sales | Existing three-step checkout, cart, units, discounts/taxes, payments, receipts, sales history/returns and existing workflows. | Complete sale, duplicate-submit protection, payment math, refunds/returns, receipt content and Back. |
| 6 — Finance and reporting | Expenses, payment transactions, report filters and calculations, exports and printable statements. | Date/currency/timezone consistency, summaries, endless lists, exports and large-screen reporting. |
| 7 — Shop and communication | Storefront configuration, catalog, orders, delivery, promotions, customers, chat and realtime alerts. | Existing order transitions, shop permissions, unread/attention state, reconnect and cross-screen updates. |
| 8 — Administration and support | Billing/subscriptions, staff/roles, business/profile/settings, AI assistant/support flows. | Owner/staff restrictions, subscription states, settings, validation, assistant error/quota handling. |
| 9 — Native capabilities and offline | Camera scanning, printer support, receipts, file/share integrations, offline catalog/sales and synchronization where supported by current mobile. | Physical-device camera/printer tests, permissions, reconnection, offline totals, reconciliation and duplicate prevention. |
| 10 — Release verification | Full parity audit, accessibility, English/Myanmar, performance, signing, launcher/splash assets, Android release and iOS TestFlight readiness. | End-to-end acceptance on Android phones/tablets and iPhone/iPad; production release only on explicit request. |

## Rules applied in every feature phase

1. Inventory current screen controls, filters, CRUD, validation, exports, calculations, permissions, secondary surfaces and cross-screen effects before implementation.
2. Submission forms remain dedicated full pages. Confirmations and read-only choices can use sheets/dialogs.
3. Authenticated pages share refresh handling for session/configuration and page-specific data. Native refresh uses Flutter controls while preserving behavior.
4. Dynamic lists use bounded `limit`/`offset` pages, stable-ID deduplication, stale-response guards, distinct initial/incremental/error/empty states and a retry fallback. No numbered pagination.
5. Back resumes the original route, loaded pages, filters, draft and scroll state without restarting the list or automatically issuing an initial fetch. Clear account-scoped state on logout or tenant switch.
6. Preserve Laravel field errors, tenant boundaries, staff permissions, subscription gates and destructive-action authorization. Do not use unrelated live records for mutation tests.
7. Check the affected controls and return paths on Android/iOS, including busy/error/retry states and large screens. Report untested paths explicitly.

## Phase completion record

Phase 1 authentication and the navigation shell are delivered for user testing: login, signup, owner password recovery, token persistence/restoration, expiry/logout, plus the Capacitor-style permission-aware drawer and bottom bar with retained placeholder destinations. See [auth checklist](auth-implementation.md) and [navigation checklist](navigation-implementation.md). This does **not** mark the whole phase complete: business setup, full subscription/billing experience, broader localization and real business modules remain pending.

The user requested Sell ahead of the remaining module phases. The three-step Sell POS interface, live catalog, cart, customer creation/selection, checkout and receipt actions are delivered for user testing. See [Sell scope and verification](sell-implementation.md). Phase 5 is not complete: sales history/returns remain pending. Scanner and OS print integration are included, with [offline synchronization](offline-sales.md) and [device printer profiles](settings-implementation.md) now integrated.

Record scope, changed files, endpoint/permission coverage, automated results, native build locations, observed button/Back behavior, phone/tablet evidence and unresolved gaps. Mark the phase **ready for user testing** only after required tooling checks pass; mark it **accepted** only after the user's test result. Do not imply that source scaffolding is a tested app.

The requested core Products CRUD module now replaces its placeholder, following the Capacitor list and Basic / Inventory / Prices wizard with the current shared card/input/button standards. See [Inventory scope, controls and user checklist](inventory-implementation.md). The inventory follow-up adds CSV import and export plus a separate Barcode printing module. Standalone reference-data administration, full translation and broader native acceptance remain pending.

My Shop links to the [Shop Customers directory and profiles](shop-customers.md), [Chat inbox and conversations](shop-chat.md), [Reviews and Shop report](shop-reviews-report.md), [Publication, Promotions and Shop contacts](shop-catalog.md) and [Configuration](shop-configuration.md). User acceptance is pending.
