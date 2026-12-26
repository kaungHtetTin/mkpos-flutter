# Capacitor navigation shell with placeholder pages

This delivery ports the left drawer and bottom navigation. Business destinations are placeholders; it does not complete the business modules or the whole Phase 1 setup/subscription flow.

## Source and layout

The reference is `mobile/src/navigation/AppShell.jsx`, `AppBarMenu.jsx`, `modules.js`, `useRootNavigation.js`, `navigation-reference.css`, the shared shell rules in `controls.css`, and bottom navigation rules in `sell-reference.css`. Visual review also uses `mobile/docs/design/navigation/navigation-drawer-reference.png`.

- The left drawer uses 79% of available width, capped at 360 logical pixels. It retains the green gradient brand header, original MKPOS artwork and Lucide icon paths, close circle, grouped rows, selected tint with a 4px leading stripe, language row, real account/business logo and logout footer. The menu scrolls separately from its header/footer. At extreme text sizes or short landscape heights, oversized header/footer regions can scroll so controls remain reachable.
- Drawer order: Operations (Sell, Products, Purchases, Sales, My Shop); Contacts (Suppliers, Customers); Finance (Expenses, Transactions, Reports); Administration (Billing, Access, Settings). Offline invoices, Tutorials and MKPOS AI assistant follow the module groups.
- The bottom bar keeps Sell, Products, Sales, My Shop and Reports in that order. Unavailable destinations are omitted. Sales deliberately uses the same chart icon as Capacitor's bottom bar, while its drawer row uses the receipt icon. Selected icons have the same muted rounded background.
- The header keeps module title/business, the optional Sell offline-invoices action, AI, permission-aware shop chat and the app-menu ellipsis as the final action. Auxiliary placeholder pages have a Back control.
- Header, content and bottom actions align to the original 720px content width on large screens. The drawer stays an overlay; there is no additional desktop sidebar. Normal header/bottom heights are 56/60px plus safe areas. Heights grow for enlarged text. Exact compact source dimensions are centralized in `core/theme/navigation_theme.dart`; other shared components retain their existing sizing.
- Drawer-open status-bar icons use light contrast over the green header. Dark mode, Myanmar typography and Android safe areas use the shared theme.

## State, routes and API

`WorkspaceController` loads authenticated `GET /app-config` after login or session restoration. It uses the existing `enabled_modules`, permissions, business logo and language response. Session permissions are the fallback if configuration is unavailable, with a visible connection notice. Access remains owner-only, Settings stays available and expired subscriptions retain a Billing recovery destination. Default landing order is Sell, Products, then the first available module.

Every module has its existing root URL. [Offline invoices](offline-sales.md) uses `/sell/offline-sales`. Tutorials closes the drawer and opens the public tutorials page in the default browser. It preserves the current route and its state. The remaining placeholders are `/assistant` and `/shop/chat`.

`StatefulShellRoute.indexedStack` retains initialized branches. The shared header and bottom bar remain mounted while changing pages. Normal switching/Back does not request session/configuration again. Returning to the default workspace resets root navigation history like Capacitor. Native Back dismisses an open drawer first, then returns through selected destinations. App-bar Back from an auxiliary destination returns to its actual source. A permitted protected startup link survives session/config loading; disallowed links fall back to an available module.

Each branch route includes `WorkspaceBranchBackHandler`, receiving the current shell history through an inherited scope. An outer shell `PopScope` alone let Android exit from a tab: the inner Navigator advertised that Back could leave the app. Branch scopes now advertise Back handling while drawer/history entries remain. A resumed-app regression test asserts the actual `SystemNavigator.setFrameworkHandlesBack` platform-channel state, as well as destination changes. See Flutter's [predictive Back guidance](https://docs.flutter.dev/release/breaking-changes/android-predictive-back).

Pull to refresh runs `/auth/me` and `/app-config` through shared refresh handling. Permission changes update menus and redirect an unavailable active route. Logout/401 removes the shell, branch widgets and account-scoped metadata. Stale configuration responses cannot restore a signed-out account. Native secure storage and server logout continue to use the existing auth implementation.

## Control verification

`test/workspace_navigation_test.dart` uses intercepted HTTP and fixture accounts. Existing auth tests now verify landing in the shell and signing out through the drawer.

| Control / flow | Expected and observed automated result |
| --- | --- |
| App-menu ellipsis | Opens the left drawer once; current route stays selected. |
| Close circle / scrim / Escape / device Back | Drawer dismisses with no route change or new initial requests. |
| All 13 drawer module rows | Each opens its correct placeholder URL and closes the drawer. |
| All five bottom destinations | Correct order, route and active state; retained header/bottom elements. |
| Back after Products → Reports | Returns to the same Products element and preserved scroll; no refetch. |
| Returning to Sell/default root | Resets root history; Back does not reveal auth forms or an earlier module. |
| Offline invoices / AI / chat | Header Back resumes the source page. |
| Tutorials | The phone browser opens the public website. Returning preserves the source page. |
| EN/Myanmar | Updates drawer, header and bottom labels without changing route or making API mutations. |
| Staff menus and direct links | Unauthorized modules are absent; denied routes fall back; Settings remains available. |
| Refresh / revoked permissions / 401 | Updated module visibility, redirect to an allowed destination, expired session returns to Login. |
| Configuration failure / retry | Session fallback plus notice; refresh recovers. |
| Logout / account switch / late responses | Old branches and metadata removed; new account gets its own menu. |
| Startup deep links | Permitted Reports/offline-invoices URLs restore and Back returns to Sell. |
| Screen-reader activation | Semantic tap actions open bottom/drawer destinations, with no duplicate requests. |
| Narrow, tablet, wide and landscape | 320×850, 768×1024, 1366×900 and 900×420; Myanmar at 2× text in light/dark fits. |

Final checks on 2026-12-10: formatting and analysis pass, **79 tests pass**, Android arm64 debug and web builds succeed. The debug APK was installed and launched on the connected Android phone.

Android device review observed the signed-in business name, real business logo, selected bottom tabs, drawer groups/footer, globe icon and light status-bar icons over the green drawer header. After correcting predictive Back integration, native interaction verified Sell → Products → Reports → hardware Back to Products, opening the drawer and hardware Back closing it while Products stayed selected, then hardware Back to Sell. The app was left on Sell after the check. Business mutations and live logout were not performed for verification. Screenshots/logs are under the ignored `artifacts/flutter-device-setup/` directory. Full browser Back/Forward, iOS gestures/builds and broader physical tablet acceptance remain user/platform checks.

## User testing checkpoint

1. Sign in and verify Sell opens by default when permitted; staff should see only allowed modules.
2. Open the ellipsis menu. Check grouping, icons, selected row, business/logo/account details and footer. Scroll to Settings and the auxiliary links.
3. Visit each drawer destination and all five bottom tabs. Each should show a clearly marked placeholder.
4. Use Android Back with the drawer open, then between pages. Open AI/chat/offline placeholders and use header Back. Returning to the root should follow the original exit behavior.
5. Toggle EN/Myanmar, rotate the phone, enlarge text and check dark mode. Pull to refresh while on a placeholder.
6. Test logout and a staff login yourself; no previous account's page/menu should remain.

Only proceed to real business screens after user acceptance of this navigation delivery.

## Sell extension

Sell is now a real module with nested Cart, Checkout and New customer pages. Other destinations retain placeholders. Sell uses its cart badge and checkout printer menu in the shared header; offline invoices remain accessible in the drawer. Nested Back closes the drawer first, then pops the Sell page while retaining the draft. See [Sell implementation](sell-implementation.md) for the current scope and checks.
