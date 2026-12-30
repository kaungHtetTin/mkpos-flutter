# MKPOS Flutter shared UI system

## Motion and accessibility

Settings > Personalization > Interface animations is saved per account and defaults to on. The device's reduced motion setting takes precedence. Read `MediaQuery.disableAnimationsOf(context)` inside the app and use `mkDuration(context)` for optional transitions.

Android page pushes and ordinary Back use an opaque horizontal slide in `_MkAndroidTransitions`. Keep the scaffold background behind the moving content so text on the previous page cannot show through gaps. Flutter handles interactive predictive Back. Tabs retain their indexed stacks and dialogs and sheets keep their own transitions. Run `test/page_transition_test.dart` to check intermediate frames, predictive Back and reduced motion.

Use `MkMotion` with a stable value such as a step number or record ID. Keep the scroll controller, focus and navigation state alive during changes. Use `MkResults` for filtered lists. Rows should stay still on first build, scroll and pagination. Keep short feedback around 180 ms, form steps at 200 ms and chart reveals at 440 ms. Use count-up only for summary metrics. Screen readers should receive the final value immediately.

Cart updates take effect on tap. Only one decorative flight can run at a time. Departing rows cannot receive taps or focus. Keep View cart and Checkout accessible throughout. See `test/motion_test.dart`, `test/sell_test.dart` and `test/settings_test.dart`.

## Shared icons

Use `mkAppName` for the MKPOS Plus display name. The navigation drawer pairs the adaptive M mark with a white and mint wordmark on a dark emerald background. Keep the business name below it, with up to two lines, and retain the 48dp close target. The shop logo and account role remain in the footer.

App bar actions and chat composer icons use the local medium variants via `MkNavigationIcon`. Start with Phosphor Core 2.1.1 Regular paths and add a 2-unit currentColor stroke with round joins on the 256-unit viewBox (18 units total, between Regular 16 and Bold 24). Keep the 48dp action target and `MkAppBarStyle.icon` for the circular press highlight. Use 23dp for Back, 25dp for Menu and Chat, 26dp for Cart and 24dp for utility icons. Use the theme's on-surface color in both themes. The nonempty cart uses the filled primary glyph. Cart and unread chat counters use primary with on-primary text. The Sell tab and drawer keep their own navigation variants.

Use `MkIcon(MkIcons.edit)` or the semantic `MkIcons` constant for controls accepting IconData. Settings and My Shop rows use `MkIconTile` with a 36dp plate, 21dp symbol, 10dp corner radius and 10dp gap. Align the divider with the text. Action sheets use unboxed 21dp symbols. Reserve red for destructive and error actions. Use the shared 44dp two-layer graphic in `MkEmptyState`. Keep the touch target independent of glyph size.

The MKPOS SVGs in `assets/navigation/` cover the five destinations, label printing, offline and Wyne Wyne. Use `MkNavigationIcon` in the app bar and drawer. The active bottom tab has the filled variant and 48 by 30dp pill. The orb uses a monochrome version of the assistant mark. Honor reduced motion when adding feedback.

Phosphor Core 2.1.1 supplies the remaining icons under the MIT license in `assets/navigation/LICENSE.txt`. To update the subset, edit `tool/phosphor.json` and run `python tool/build_icons.py <path-to-extracted-core-package>` with Python fontTools installed. Run `dart format lib/core/ui/mk_icons.dart` and commit the generated Dart and font together. Run `flutter test test/icon_system_test.dart` with MKPOS_UI_SCREENSHOTS=1 to regenerate the light and dark previews.

## Scope and reference inventory

This work inventories the existing Capacitor mobile app and establishes reusable Flutter styles and components. It does not port business modules or certify their feature parity. The source scan indexes **115 JSX files across 22 source areas**, with **1,335 occurrences of the selected shared controls**. Most reused: Button 510, Input 185, IconButton 136, Select 67, MobileSheet 45, PageAppBar 40, MobileNotice 37 and Textarea 35. These are static JSX occurrence counts, not counts of independent controls at runtime.

The detailed source/export/usage index is [component-inventory.json](component-inventory.json). Manual design references include `mobile/src/components/Controls.jsx`, `MobilePrimitives.jsx`, `mobile/src/navigation/`, `mobile/src/styles/index.css`, `controls.css`, `kpi-cards.css`, `filters.css`, `action-dialog.css`, and `shared/theme/themeRuntime.js`. Module reference parts reveal repeated headers, rows, balances, progress indicators and form sections that should compose the same primitives in Flutter.

## One place to change each visual decision

| Change | File / API |
| --- | --- |
| Brand color, light/dark surfaces, control themes | `lib/core/theme/app_theme.dart`, `AppTheme.build(brand: …)` |
| Spacing, corner radii, widths, touch target and density | `lib/core/theme/design_tokens.dart` |
| Font family, text hierarchy, line heights and weights | `lib/core/theme/app_typography.dart` |
| Success/warning/info tones, chart palette, shared component padding | `MkTokens`, accessed through `MkTokens.of(context)` |
| Header, branding, content width, responsive columns, cards and form actions | `lib/core/ui/layout.dart` |
| Buttons, fields, selects, search and filter bar | `lib/core/ui/controls.dart` |
| Floating search and scroll-to-top controls | `lib/core/ui/search_list.dart` |
| Password visibility, password autofill and secure keyboard behavior | `lib/core/ui/password_field.dart`, `MkPasswordField` |
| Capacitor auth sizing, system typography, external labels and compact controls | `lib/core/theme/auth_theme.dart`; original SVG and icons in shared UI |
| Capacitor drawer, header and bottom navigation measurements | `lib/core/theme/navigation_theme.dart`; compositions in `features/workspace/` |
| Approved checkout typography, button style and phone/tablet widths | `lib/core/theme/checkout_theme.dart`; reusable keypad in `lib/core/ui/numeric_keypad.dart` |
| Notices, badges, empty/loading/refresh and list footer states | `lib/core/ui/feedback.dart`, `progress.dart` |
| Metrics, avatars, record cards, amounts and key/value detail | `lib/core/ui/data_display.dart` |
| Choice/detail sheets and confirmations | `lib/core/ui/overlays.dart` |

Import `core/ui/mk_ui.dart` from features. Feature screens own layout and behavior; the shared layer owns appearance. Use `Theme.of(context).textTheme`, `colorScheme`, `MkSpace`, `MkRadius` and `AppLayout`. Do not create feature-local colors, font sizes, radii or duplicate card/field/button styles.

All list searches use `MkSearchField` for the same outlined `MkTextField`, inline hint, leading search icon and clear action. Sell, Products and purchase product selection use `MkProductSearchField` to add the QR scanner to that field. Purchase history and supplier search use the base field. Keep search geometry and typography shared across empty, focused and populated states.

### Scrolling and search

Use `MkSearchList` for searchable lists and pickers. Place the search field and adjacent filter or scan action in `search`. Use `beforeSearch` or `afterSearch` for summaries and counts so they scroll with the rows. Sell and Products use `MkFloatingSearch` in their custom scroll views to accommodate the extra row of recent searches or active filters. The controls slide out as the user browses down the list and return on reverse scroll. Preserve the query, filters and scroll position on Back.

The workspace shows one scroll-to-top button after 1.5 viewport heights. Sheets, independent tabs and lists above a fixed action bar can use `localShortcut` to target their own viewport. Keep the workspace shortcut disabled for those routes. Verify that the last row and retry action remain accessible and that the shortcut disappears at the top.

### Empty lists

Place one `MkEmptyState` in the scrollable area where the rows normally appear. Keep the app bar, search, filters, tabs and summaries in place. The component centers a tinted circular icon, title, short hint and optional standard button. Use the module icon and localized copy. Avoid an extra card, a second empty message or a completion footer below an empty list.

| List state | Behavior |
| --- | --- |
| First request in progress | Show one horizontal `MkLoadingState` until the request settles. |
| No records | Explain what belongs here. Offer the existing create route when appropriate and permitted. |
| No matches | Use `MkEmptyState.filtered`. Clear the visible query and relevant filters together. Preserve unrelated selections and cart data. |
| Initial request failed | Use `MkEmptyState.failure` and retry the same request with the current filters. |
| Existing rows during refresh or pagination | Keep the rows visible and allow retry from the footer or existing refresh notice. |

Verify short and wrapped text, dark mode, Myanmar text, read-only access, clearing filters, retry and Back from an Add form. Run `flutter test --no-pub test/empty_state_test.dart` for the shared regression cases. Set `MKPOS_UI_SCREENSHOTS=1` to capture representative screens.

The approved Products palette uses **#086B50** on a **#F7F9FA** canvas with white card surfaces. Surface mixing and semantic contrast follow its approach. Accent text is adjusted for contrast; filled primary buttons keep the supplied brand color with readable foreground text. Light/dark themes are defined centrally. The app follows the system theme; the Components preview can test either mode without changing the foundation screen.

Keep the app bar and bottom navigation white in light mode. Use 14dp card corners and a fine 0.65dp edge. Panels inside a panel are flat. Reserve the solid emerald highlight for the main figure or identity. A selected product uses the shared pale fill and emerald outline. In Sell, stock and the 48dp Add or quantity controls share a row and can wrap at larger text sizes.

Map canonical status values through `mkStatusTone` before translation. Use emerald for completed and settled, amber for pending and partial, rose for unpaid or unavailable stock, blue for credit and processing, slate for inactive and cancelled, and violet for automated replies. Keep a readable label with the color.

Use `MkAmount` for changing totals. Show the report sparkline only with two or more finite observations from the selected series. Present comparison percentages only for positive prior-period amounts. A decrease in spending and an increase in revenue have the same favorable tone. Keep the exact values accessible when motion is reduced.

Compact is the workspace default for both light and dark themes. Use `MkSpace.pagePadding` for 14px horizontal edges and 12px vertical insets. Let `MkPanel` and `MkStack` inherit 12px padding and 8px gaps. Use MkSpace.labelGap (4px) between labels and values, listGap or fieldGap (8px) between cards or fields, and sectionGap (16px) between independent sections. Use MkTypography.appBarTitle (18px bold), listItemTitle (15px semibold), caption (12px) and badge (11px semibold). Let the workspace header control wrapping. Standard compact card headings are 14px, body text 13px and supporting text 11–12px. Keep the Sales receipt grid, checkout amounts, shared input and action dimensions, and dedicated authentication layouts. The Components preview also offers comfortable density with 24px panel padding and 16px gaps. Both retain **48px interactive touch targets** and normal text scaling. Standard radii are 6/8/10/12/14 for small, control, card, surface and sheet treatments. Use the full workspace width. Sheets and confirmations retain their own width constraints. Cards/rows grow with their content; do not use fixed card heights to fit large text.

The shared UI uses the native Apple system font on iOS and macOS and bundled [Inter](https://github.com/google/fonts/tree/main/ofl/inter) elsewhere. [Noto Sans Myanmar](https://github.com/google/fonts/tree/main/ofl/notosansmyanmar) provides Myanmar glyphs and stays available for printed documents. Both variable fonts load offline. Their licenses are in `assets/fonts/Inter-OFL.txt` and `assets/fonts/OFL.txt`.

## Personalization and Sell

Settings → Personalization stores the theme, start destination, ordered navigation shortcuts and Sell layout on this device for the signed-in account and business. The default is the system theme and the original five destinations filtered by permissions. A user can uncheck a shortcut and select another to append it. Navigation continues to check permissions after restoring preferences. Offline mode uses the Sell workspace and retains the online configuration for reconnection.

Sell offers a list and a responsive grid. Both use the same product, price, stock, cart and quantity controls. The grid uses one column at narrow widths or large text sizes when two full-size steppers will not fit. The selected category is highlighted only in the horizontal category row and stays in sync with the filter drawer. Frequent sales is available from the Quick products star. Its ranking comes from completed sales on this device and uses the existing product lookup to check the current price. The floating assistant retracts while scrolling and checks for text and buttons when scrolling stops.

### Wide workspace navigation

The Sell catalog (`/sell`) shows bottom tabs at every width and keeps the drawer closed until opened from the menu. Cart, Checkout and other pages follow the usual responsive rules.

From 600 logical pixels, use the available workspace width for both header and content. At 600?639 use the menu overlay. At 640?1023 reserve the icon rail and let the menu open above the workspace. From 1024 use the expandable 216px sidebar or the 66px rail. Persist the desktop choice with the other account-scoped preferences. Exclude the Sell catalog from these sidebar rules. Retain the same branch navigator when resizing.

### Adaptive Sell and contact forms

From 640 logical pixels Sell shows the catalog and cart side by side. The catalog takes 55%, 60%, 63% and 65% at the 640, 1200, 1400 and 1700 breakpoints. Short screens use the compact cart width. The View cart footer opens a modal at 600?639 and a separate screen on phones. Checkout uses two columns when its pane has at least 600 logical pixels.

New customer from Checkout and the customer and supplier create/edit forms use `MkResponsiveColumns.form` inside page padding. The two sections reflow without replacing the field subtrees. Keep the form actions pinned. Payment forms retain their single-column layout.

For a device check, select a price type, search, add an item and rotate across the breakpoint. Change sold and free quantities, open Checkout and return with both Back controls. Verify the cart and search survive. Enter a contact draft, resize with the keyboard open and verify the draft and actions remain available.

### Adaptive record lists

Products, contacts, sales, purchases, product selection, expenses, transactions, product sales and shop order, customer and publication lists use MkRecordTable. At 600 logical pixels use the same paginated list with a shared horizontal offset for the header and rows. Use cards on phones and for enlarged text above 1.5?. Maintain selection, search and scroll state.

Product forms, product details, purchase information and review, finance editors and paired report sections use paired columns where the available space supports them. Use `MkResponsiveColumns.inPanel` inside a padded panel and `MkResponsiveColumns.form` for paired sections directly inside page padding. Keep the form controls mounted across width changes.

## Business overview

Reports → Business overview is available to owners with Reports access. The summary and comparison use the selected report period. Current balances, low stock and pending orders reflect the latest available snapshots. Restricted sources are omitted. Missing figures are shown as a dash. An all-time report has no previous-period comparison. The sales chart supports individual bar selection, as well as the original full values list.

## Component inventory and implementation boundary

| Existing pattern / use | Flutter shared implementation now | Remaining composition |
| --- | --- | --- |
| AppShell, PageAppBar, module headers, brand frame | `MkPageScaffold`, `MkBrand`, `MkPageHeading`; `WorkspaceShell` with grouped drawer and bottom bar | Retained placeholder branches and authenticated metadata refresh are implemented. Real module app-bar actions come with each feature. |
| Surface/section/form cards | `MkPanel`, `MkStack`, `MkPageBody`, `MkResponsiveColumns`, `MkAdaptiveGrid` | Module-specific content only. |
| Primary/secondary/ghost/destructive controls, icon actions | `MkButton`, `MkIconButton`; native FAB uses central theme | Permission visibility and business guards remain outside visual buttons. |
| Input, Field, Textarea, InputGroup, Select | `MkTextField` (prefix/suffix, hint, error, validator), controlled `MkSelect` | Money/unit validation and server field mapping belong to feature forms. |
| Search, barcode action, filter toggle and tools | `MkSearchField`, `MkProductSearchField`, `MkFilterButton`, `MkFilterBar` | Debouncing, query scope and applied filter state belong to features. |
| Checkbox, Radio, Switch, segmented choices, date/calendar, tabs | Native Material controls inherit central ThemeData/ColorScheme; switches, checkbox and filter chip are previewed | Date-range presets and feature-specific choices compose those themed controls when ported. |
| Badge, stock/order/payment status, offline/subscription notice | `MkBadge`, `MkNotice`; use `showMkSnackBar` for transient feedback | Real stock/payment/entitlement state comes from existing API rules. |
| KPI summaries, product/customer/supplier/order rows | `MkMetricCard`, `MkRecordTile`, `MkAvatar`, `MkAmount`, `MkKeyValue` | Product, sale, contact, purchase and shop cards compose these primitives. |
| Dense reports and wide summaries | Adaptive grid, themed native DataTable, tabular number style, six chart colors | Responsive report columns, formatting, calculations and chart widgets in report phase. |
| Initial loading, refresh, empty/error/retry, incremental footer | `MkLoadingState`, `MkRefreshIndicator`, `MkLoadingMore`, `MkEmptyState`, `MkNotice`, `MkListFooter` | Feature data controllers determine the state. No fake business data is loaded by shared UI. |
| SwipeRefreshShell | `MkPageBody` refresh dispatcher can run app/page callbacks together and suppress concurrent refresh | Phase 1 shell owns session/permission refresh registration. Dynamic lists need their own single native scroll surface using the same shell contract. |
| EndlessListFooter and paginated visible lists | `MkListFooter` standardizes loading/more/retry/exhausted appearance | Bounded pagination controller, deduplication, filter resets, stale-response guards and native list builder come with first data-list phase. Footer alone is not pagination. |
| MobileSheet, action menu, read-only detail | `showMkSheet`, one close control, safe area, bounded width and scroll | Feature choices, action permission checks and read-only details. |
| Delete/confirmation sheets | `showMkConfirmation`, cancel/dismiss returns false, destructive style | Admin PIN and linked-history safeguards are wired when their feature is ported. |
| Full-page create/edit/payment/settings forms | `MkPageScaffold`, bounded `MkPageBody`, `MkTextField`, `MkSelect`, `MkFormActions` | Stable form routes, dirty-state rules, loading/validation/save/Back behavior in feature phases. Never put server-submitting forms in sheets. |
| Profile/photo/logo/proof/attachment fields | Avatar primitive and common field/surface/status styles | Upload progress, preview, crop, picker and permissions with the relevant native feature. |
| Print/CSV/file/share/scanner controls | Shared buttons, busy/status/error styles | Actual device integrations and capabilities in the native-services phase. |

Use native controls when their complete appearance is already covered by ThemeData. A new wrapper must supply a repeated MKPOS layout or behavior, not simply rename an unchanged Material widget.

## Module composition map

| Existing module | Required component compositions |
| --- | --- |
| Auth, password reset and business setup | Brand header, bounded forms, password field, notices, language choice, progress/step indicator. |
| Sell | Search/scanner, product tiles, category choices, cart rows, quantity/unit/price controls, totals, three-step progress, customer/payment choices, dedicated checkout pages. |
| Products | CSV import and filtered file export, barcode label actions, KPI cards, search/filters, inventory cards, photo/barcode/unit fields, status badge, stock/detail history, adjustment pages and confirmations. |
| Purchases | Supplier picker/card, date input, progress, line item rows, unit/FOC/cost fields, totals and dedicated receive/edit pages. |
| Sales | Shared search and filters for period, payment status, method and channel. The three-column summary counts loaded receipts until pagination finishes. Receipt cards open details, and the chevron opens a compact action sheet. Cart and Checkout edit an independent draft. Save filtered CSV files from the app bar and print from the receipt. |
| Sale details | Follow `SalesReferenceDetail` and `mobile/src/styles/sales-reference.css`. Keep tinted Paid Amount and Balance Due tiles, a two-column metadata grid, compact item rows with right-aligned prices, and a separate totals card. Pin Print receipt and Edit sale above the navigation bar using `MkFormActions`. Allow the grid to stack for enlarged text. |
| Customers / suppliers | Directory cards, avatars, balances, contact fields, linked sale/purchase/payment rows and statement summaries. |
| Expenses / transactions | KPI strip, category/date/payment filters, amount/direction rows, full-page payment/expense forms and protected confirmation. |
| Reports | Filter toolbar/date presets, KPI grid, comparison table with phone alternative, totals, chart palette, CSV/print status. |
| My Shop: configuration/catalog | Cover/logo/photo fields, product publication rows, availability/status choices, delivery/payment/promotion configuration. |
| My Shop: orders/fulfillment | Attention badge, order cards, detail sections, buyer/address/payment summaries, delivery status and action confirmations. |
| My Shop: buyers/reviews/chat | Contact cards, ratings/review reply, message bubbles, date separators, unread counters, composer/attachment/file status and reconnect notices. |
| Billing / subscriptions | Plan cards, entitlement notices/locks, payment method/account choice, proof upload and request status. |
| Access | Permission groups, role/staff rows, native checkboxes/switches, password fields, access-denied state and protected actions. |
| Settings / profile | Grouped sections, toggles, theme/density/language choices, profile fields, device/printer configuration and dedicated save pages. |
| Offline | Queue rows, download/sync progress, retry/conflict notices, offline sale/receipt status and clear account scope. |
| AI / support | Message/markdown display, attachments, quotas, introduction/error notices, business-action review and safe full-page submission flows. |

These are required future domain compositions, not implementations delivered by this style task. Their data, validation, permissions, subscription gates and calculations must be inspected against the original module before porting.

## Usage and maintenance

```dart
import '../../core/ui/mk_ui.dart';

MkPanel(
  title: 'Customer account',
  child: MkStack(children: [
    const MkKeyValue('Balance', '25,000 Ks'),
    MkButton(label: 'Record payment', onPressed: openPaymentPage),
  ]),
);
```

Pass translated labels into shared APIs. `MkAmount` styles an already-formatted string; it performs no money arithmetic. Keep integer pricing/unit conversion in domain helpers. Shared UI does not import API clients, permissions, tenant state or business routes.

Open **Components** from the foundation app bar to inspect the library. Its controls only update local preview state. Test dark mode, compact spacing, English/Myanmar text, fields, search clearing, filter choices, list footer, record detail and confirmation cancel/confirm. The route is a foundation/development preview; review its availability before production release.

When adding a feature, first select its existing pattern from this inventory, compose shared widgets, and extend a shared primitive only when a real new repeated need appears. Verify loading/empty/error/filled/disabled/busy/validation states, 320px width, tablet/wide widths, text scale 2, light/dark and source state on Back. Scope retained data to the authenticated account; the style library does not implement that session lifecycle.

Current results and remaining device checks are recorded in [design-system-verification.md](design-system-verification.md).

Sell POS uses the source measurements centralized in `core/theme/sell_theme.dart`; see [Sell delivery](sell-implementation.md). Shared fields support optional stacked/hidden visual labels (with semantics), input formatters and buttons with trailing graphics. Use these options rather than duplicating primitives.

All Flutter bottom sheets use `showMkSheet` on the root navigator so the tab bar stays behind the modal barrier. The shared title, divider and close control sit above the scrolling body. Use `MkSheetLayout.menu` with `MkSheetAction` for commands and choices. Use `MkSheetLayout.picker` for bounded lists with their own scrolling and pinned controls. Pickers use 95% of the available height above the keyboard. The default content layout provides its own padding and scrolling.

Dismiss controls use `MkDismissButton`: the same borderless 24px Lucide X within a 48px target in drawers, filters, bottom sheets and notices. Resting backgrounds are transparent; the foreground adapts to the surface. This explicit user preference overrides the outlined Capacitor dismiss styles. Field-clearing buttons are separate controls.


Form Cancel actions can use `MkButtonVariant.cancel`. It uses the same FilledButton layout/theme as the primary action, with a neutral surface, outline and accessible foreground. This keeps padding, typography, radius, disabled states and touch targets in sync with Create/Save. Customer form actions stretch to equal height in their row, including wrapped labels and enlarged text.


## App-wide card and input standard

The Products theme applies throughout the workspace. `MkSurfaceStyle` defines 14px cards with a subtle outline, light-mode shadow, 10px input corners and a 1.5px focus border. Use `MkAddButton` for the 48px floating create action. The bottom navigation highlights the active destination with a pill.

Use `MkHighlightPanel` for a primary summary or store identity and `MkMetricCard` for individual totals. Use the primary tone once per summary, keep outgoing amounts and losses distinct, and let `MkMetricPair` stack adjacent amounts at larger text scales. Products and Sell share `ProductPriceLine` and `SellPhoto`. Preserve the checkout money fields and the dedicated login layout.

The price selector inherits shared input padding. New screens should compose MkPanel/MkTextField/native themed fields, without copying surface definitions. Change MkSurfaceStyle to update the app. `surface_style_test.dart` checks theme parity across auth/signup/Sell/customer/checkout/navigation in light and dark modes. Existing layout tests cover 320/360/393/768/1366 widths, English/Myanmar and enlarged text.


User-approved exception: the checkout Discount and Amount received fields retain underline borders, unfilled backgrounds and compact vertical padding. Their border/padding helpers live in MkCheckoutStyle; smaller Discount and larger Amount received typography remain. The containing checkout theme still inherits the common input standard for all other fields.


## Standard actions and pinned form footer

`MkActionStyle` in core/theme/action_style.dart takes its metrics from View cart, Continue to checkout and Search. AppTheme, Sell, filter and customer-form primary/secondary actions share 42px visual minimum height, 12px/8px padding, 13px semibold type and 10px corners, with standard padded touch targets. Cancel uses the same primary geometry with outlined appearance. No new feature-specific button dimensions should be introduced. Auth's dedicated presentation remains separate.

Submission screens compose Expanded(scrollable form) and MkFormActions below it, above shared bottom navigation. MkFormActions shares the Sell footer insets and top divider and keeps primary/Cancel aligned to equal height; very narrow widths can stack. New customer now follows this pinned pattern. Existing Reset/Apply filter behavior is preserved while applying the common action style. action_style_test.dart prevents dimension drift across themes; visual tests check that the form footer does not move when scrolling fields.


## Common app-bar spacing

Settings > Wyne Wyne shortcut selects Floating assistant (default), App bar button or Hidden. The drawer remains available when the shortcut is hidden. Store the placement, snapped edge and fractional vertical position locally per user and business. Use a 44 dp orb inside a 48 dp target, bounded by the workspace content with 84 dp reserved at the bottom for page actions. Drag to either edge. Respect reduced motion. Only show the orb on browsing routes in `canFloatAssistant`. Hide it during keyboard entry, drawer use, cart and checkout, and keep scanners and modal sheets above it.

`WorkspaceShell` places page actions first, followed by the optional app bar assistant, Shop chat and the app menu. Both conversation shortcuts stay hidden during offline use and in the Assistant and Chat branches. Shop chat requires the Shop module and either owner or order access. Each shortcut uses the retained navigation branches so Back restores the originating page and its draft.

When large text or a narrow display leaves too little title space, the title moves below the action row. Customer details place Print statement in the Export sheet when both document buttons would crowd the title.

Wyne Wyne and Customer Chat share `MkChatComposer`, `MkChatFeed`, `MkChatBubble`, `ChatTyping` and `ChatPhoto`. Keep the compact composer above the keyboard and hide bottom navigation during conversation entry. Use a circular return-to-latest control in reversed feeds. Group consecutive messages from the same sender within five minutes on the same day. Keep Wyne Wyne replies full width for reading tables and reviewing proposed changes. Preserve consent and confirmation steps when sending a suggested prompt. Always distinguish availability at the time of sharing a product from current stock. Omit the stock label on older messages without availability data.

The workspace uses the same full-width header and body. Keep 48px action targets. The active route supplies its search, filters and create action through MkToolbarScope. Narrow screens keep inline list search. When a title and controls cannot share a row, wrap them in the header. Keep authentication pages centered. See [the route checklist](workspace-layout.md).


MkFilterButton is the reusable filter trigger: a 48px target, 22px sliders icon, shared 8px control corners, subtle surface and soft primary fill/outline while filters are active. It uses the same native red counter Badge as the cart app-bar icon; zero filters hide the badge. Its translated tooltip and existing drawer event are preserved.


Price-type and payment-method selection share MkChoiceButton: content-sized wrapping options with a check icon/light background on the selected choice, standard action metrics and selected semantics. The Sell product-count header and price dropdown are removed. Price changes still call the guarded atomic repricing controller; failed/missing prices retain the existing type and cart values.

## English and Myanmar

The drawer changes the current display language without replacing the route, query, or draft. Settings → Language saves the business default. As in Capacitor, startup restores the last device preference for sign-in and applies the workspace language when configuration loads or that default changes. An unchanged refresh keeps the current drawer choice. Material controls follow the same locale.

Use `MkLabel` or `context.tr(...)` for display copy, including hints, validation, semantics, and dynamic counts. Shared controls already translate their labels. Use plain `Text` or the literal option for user content and `localizeTitle: false` for sheets titled with a record name. Keep identifiers, payloads, typed input, and export fields unchanged. Preserve the English fallback for unknown messages.

Run `node tool/sync-mobile-locale.mjs` from `mobile-flutter` to refresh the checked-in Capacitor catalog. Add Flutter-specific labels and anchored patterns in `lib/core/l10n/native_messages.dart`. Run `flutter test test/locale_test.dart` for language switching, persistence, record names, sheets, native pickers, and narrow-screen checks.

## Fast sales and recovery

Keep Sell, Cart and Checkout as three separate steps. Sell uses a floating search header and the same removable filter chips as Products. Both screens share up to five recent queries in the current workspace session. The quantity on a selected Sell row opens numeric entry. Removing the last paid unit keeps any free units. Remove sale items silently so View cart and Continue to checkout remain accessible. Elsewhere, offer Undo for reversible local actions for three seconds using `mkUndoDuration`. Expiry must never submit a change. Transactions that have reached the server still require the normal confirmation and authorization.

Open Held sales from the history icon on Sell or in Cart. An active cart must be held before resuming a different sale. Holding a sale does not reserve stock or submit payment. Restore the customer, quantities, FOC, price type and discount. Verify prices and available quantity against the live catalog or the authorized offline catalog. Never restore tendered cash. Keep the hold when validation fails or the operator declines the updated values.

Use FormSession for the same exit check on Cancel, app-bar Back and system Back. Product and purchase creation support one local draft each. Editing existing records and AI-generated purchase drafts use exit confirmation only. A confirmed write or uncertain write must not create a second draft that could be submitted again. Keep drafts and held sales in account-scoped secure storage. Clear them on sign-out, account change or business data replacement.

On Products, Customers, Suppliers, Purchases and Sales, long press or swipe left opens the existing permission-aware action menu. Tapping a row opens its detail. A second tap on the current bottom tab returns long lists to the top. Keep the scroll shortcut away from add buttons and hide floating controls while typing.

The My Shop attention shortcuts use pending orders, unread chat and unreplied reviews. Keep the broader order activity badge separate. Request the extra counters only when the menu is shown. Opening a shortcut applies its filter and clears an unrelated search. The compact sync strip opens the existing offline queue, which retains ownership of retries and reconciliation.

Run `flutter test test/workflow_ux_test.dart` to check these workflows against mock data.

## Workspace motion and feedback

Use `MkMetricCard` for changing totals and tabular figures for prices. Leave card borders, shadows and dividers to the shared theme. Use `SellPhoto` for catalog thumbnails so the category fallback, scoped image cache and fade match Sell and Products.

Wyne Wyne keeps a 48dp target while its mark shrinks during vertical scrolling. Keep the keyboard, modal routes and pinned actions clear. Temporary adjustments around toolbar buttons must preserve the user's chosen edge and height. Respect reduced motion for transitions, sheets and micro-interactions.

Use `MkHaptics` for tab changes, cart additions (including scans), completed sales and destructive confirmations. Trigger each pulse once. The Settings preference applies to this device. Pair transient messages with an explicit `MkTone` and preserve actionable or persistent information on screen.

## Launch artwork and motion

The master mark lives in `assets/branding/mkpos-mark.svg`. Keep the two named paths in letter and smile order, with explicit absolute M, L, Q, C and Z commands. Both native splash screens and the synchronous Flutter painter use a 128-unit square centered in the full window. Place progress and status in the lower half so different system insets, translations and text sizes cannot shift the mark. The recovery state can scroll.

Android uses the adaptive launcher foreground from API 26 and a monochrome layer from API 33. Its Android 12+ launch vector animates the smile. iOS uses static launch artwork and a named light/dark background. Flutter waits for the first rasterized frame before starting the highlight and smile motion. Reduced motion leaves the mark still. Startup never waits for artwork or animation to finish.

After editing the SVG or recreating the native platforms, run these from `mobile-flutter` with the Flutter dependencies installed.

```sh
node tool/configure-platforms.mjs
flutter test --no-pub tool/render_brand_assets.dart
flutter test --no-pub test/startup_loading_test.dart
```

The first command updates Android resources, the iOS storyboard and the Flutter painter. The second exports the legacy Android and iOS PNGs, including RGB-only App Store icons. Check cold launch on hardware, including the handoff between native and Flutter, since a widget test alone cannot observe system splash behavior.

## Business and My Shop setup

Use the owner-only full-page wizards in `lib/features/setup`. The reference flows are `mobile/src/setup/BusinessSetup.jsx` and `mobile/src/shop/ShopSetup.jsx`. Keep the shared compact fields, pinned form actions, refresh indicator and localized empty states. Back goes to the preceding step. Finish later returns to the retained workspace and leaves a reminder. Only saved steps survive exit.

Recheck server data on workspace entry and after setup. Missing business name, currency, time zone or Cash overrides a completed checkpoint. My Shop also checks submitted location, public name, slug, price type and an available payment method. Use server stages 1, 4, 5, 6 and 7. Optional artwork, disabled AI, a closed storefront and an empty catalog never reopen completed setup. Location capture requires a separate explicit action. Uploads and publication changes take effect immediately. Save visibility choices only from Review.

Run `flutter test test/setup_test.dart` with mock endpoints to verify resume, role restrictions, product retries and shop setup without changing live business data.

## Subscription reminder

Use the shared workspace banner below the app bar. Keep its minimum height at 36 dp and let large text wrap if needed. Use a clock and warning colors starting at 14 days for trial access or 7 days for paid access. Use the danger palette for the final 3 days, expiry and suspension. Read the session entitlement without fetching billing information from other pages. Hide the banner during checkout and selling, setup, offline work, chat and Billing.

For owners with Billing access, the full strip opens Billing. Use a chevron with an accessible action name when space is limited. Staff see the status only. Both device Back and app-bar Back return to the retained source. The tests in `test/admin_test.dart` cover thresholds, access, narrow Myanmar text and the Access to Billing round trip.
