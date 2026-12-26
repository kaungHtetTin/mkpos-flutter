# Checkout design implementation

The user approved [the phone/tablet concept](design/checkout-concept-v1.png). This replaces the earlier stacked payment cards and method chips. It is an explicit checkout design exception to the original Capacitor layout; Products, Cart and the global navigation retain their existing designs.

## Layout and shared styling

- Phone: shared Checkout app bar, centered amount due, Order details and Add discount links, a compact customer row, visible payment-method options, an underlined amount received field, Exact and suggested tender amounts, live change/balance, the system numeric keyboard, and an anchored Complete sale button.
- Widths of at least 840 logical pixels: order summary and customer selection on the left; payment workspace on the right. Each column scrolls independently. The workspace is bounded at 1280px and payment content at 600px.
- Checkout restores the common drawer, bottom navigation and app-bar actions. Its tablet content width remains 1280px. Drawer dismissal takes precedence over page Back; navigating to another module and returning with Back restores the sale draft without reloading the catalog. New customer also uses the common navigation and the main Customers CRUD form design.
- `core/theme/checkout_theme.dart` owns checkout typography, widths and button appearance. Payment methods use themed selectable labels; tender uses a native editable text field. Colors inherit the shared light/dark theme. Sheets keep the shared borderless `MkDismissButton`.
- Controls retain at least 48px targets. Content scrolls at narrow widths, short heights and enlarged text; Complete sale stays available below the content. No total-unit or total-line labels appear in the amount-due area.

## Input and business behavior

Checkout uses dimensions shared through `MkCheckoutStyle`: 16px outer insets and 48px minimum controls. Main sections have 16px gaps, inline choices have 12px horizontal gaps and 4px row gaps, and the customer divider has 24px spacing. Payment methods use small borderless inline labels with a check icon and light background only on the selected method, sized to their content and wrapping naturally onto additional lines. Payment options now use the same themed FilledButton as Cart: MkSellStyle supplies its 42px visual minimum height, 12px horizontal/8px vertical padding, 13px text and 6px radius, with the standard padded touch target. Width follows content; there is no custom fixed width. Only selected foreground/background colors change. The group keeps 12px top spacing. The amount due is 32px, tender 24px, section titles 16px and regular labels/body 13px.

Tender starts with the retained draft; nothing fills automatically. Exact and the two larger tender suggestions remain explicit actions. Amount received opens the system numeric keyboard, supports native selection/deletion/paste, groups thousands while preserving the caret, rejects invalid numeric input and dismisses on Done. Both discount and tender use system input. The custom keypad and hardware-key interception are removed from checkout.

Customer selection remains explicit. An entered partial payment or a failed completion emphasizes the required customer; validation scrolls to that row. FOC-only sales omit payment and customer entry. New customer remains a full-page form returning to the retained checkout.

Laravel endpoints and payloads, discount/payment clamps, partial and full credit, FOC, permission/subscription checks, Admin PIN, duplicate-submit guards, uncertain-sale recovery, receipt retry and new-sale behavior are retained. Print last receipt is available only in the tablet order column; it is removed from the Order details bottom sheet.

## Verification and control record

Automated requests are intercepted. No real sale or customer was created, and no physical receipt was printed for this design review.

| Control | Handler / expected behavior | Result and method |
| --- | --- | --- |
| Back | Existing route handling returns Checkout to Cart, then Products | Widget/platform-channel tests pass; cart, tender and search remain; returning does not request the initial catalog again |
| Common navigation | Checkout drawer, bottom tabs and standard app-bar actions use the workspace shell | Rendered test checks drawer dismissal, Reports via drawer, Products via bottom tab, and device Back to Checkout; cart, tender, discount and business-request count remain unchanged |
| Order details | `_orderDetails` opens item/totals sheet | Rendered widget test passes; close X and device Back preserve draft and request count |
| Add discount | `_discountToggle` opens/closes the retained inline field | Geometry and input tests pass, including independent system input for discount and tender |
| Change customer | `_customer` opens the picker; selection requires confirmation | Existing rendered selection, walk-in, new-customer and return tests pass |
| Payment method | Inline options select a configured method | Rendered selection tests preserve tender, discount and cart |
| Amount received | Native editable field and numeric formatter update tender | Tests cover system input visibility, caret, grouping, deletion, invalid input and independent discount editing |
| Exact / suggested amount | `_setTender` fills only after explicit activation | Real-total shortcut and live change/balance tests pass |
| Complete sale | `_submit` validates, handles PIN/subscription/failure and prevents duplicates | Intercepted successful submission and controller error/credit/FOC/busy tests pass; missing-customer UI scroll tested |
| Check last receipt / uncertain New sale | Existing recovery handlers retain the uncertain-sale guard and require confirmation before discarding | Controller failure/duplicate protection covered; complete native recovery interaction remains pending |
| Print last receipt / Print receipt | `_print` uses existing receipt service, permission and printing guards | Retained in code; real printer/OS print-dialog interaction remains pending |
| Start new sale | Clears completed draft and returns to Sell | Intercepted completion test passes |

The full Flutter suite passes **117 tests**. Formatting and analysis pass. Android arm64 debug and web builds pass. The updated APK was installed and launched on the connected physical Android phone; its checkout typography, alignment, payment field and anchored action were visually reviewed. Fixture captures cover 320, 360, 393, 768 and 1366 widths, English/Myanmar, light/dark and enlarged text. Captures and build logs are under ignored `artifacts/flutter-device-setup/`.

iOS build/device checks require macOS and an iPhone/iPad. Physical printing and the complete native uncertain-sale recovery flow remain unverified. User functional acceptance remains the phase checkpoint.


Latest dimension clarification: payment-method options remain compact and content-sized, with selected check/highlight. Exact and suggested-amount buttons inherit the Cart secondary-button theme (36px visual minimum, 10px/6px padding, 12px text, 6px radius). Complete sale inherits the Cart primary-button theme (42px visual minimum, 12px/8px padding, 13px text, 6px radius). Standard Material padded touch targets remain; text scaling can increase height. Checkout no longer overrides the shared primary-button dimensions.


Choose customer opens on the root navigator above app navigation, using 95% of the height available around the keyboard. A compact title/search header and fixed footer leave the remaining height to the paginated list. New customer and Walk-in customer share a footer row above Confirm selection, stacking for narrow screens or enlarged text. List rows follow Capacitor sell-module.css: 64px minimum height, 36px initials avatar, 10px padding/gap, 13px name, 11px phone, 6px radius, 7px row gap and a soft background for selection, without a Selected label. The 120-customer fixture checks action visibility after pagination, selection cancellation and retained checkout draft. No live customer or sale is created for testing.


The long-list regression also verifies that the list receives more than 400 logical pixels at the standard test phone size and sits above the pinned actions, while actions remain tappable after pagination. The header description was removed to reserve space for customers; the original compact row design and explicit confirmation behavior remain.


New customer and Walk-in customer are immediate actions: New customer dismisses the picker and opens the full-page form; Walk-in applies immediately and returns to Checkout. Confirm selection is retained only for an existing customer choice. Regression tests exercise the actual buttons, new-customer Back/create return and immediate walk-in, preserving the cart.


Latest customer-picker behavior: tapping any customer immediately applies that customer and closes the sheet. Confirm selection is removed entirely. New customer opens the form directly; Walk-in applies directly. The current customer is highlighted on reopening, and cancellation preserves the existing selection. The fixed footer now contains only New customer and Walk-in customer, giving the list the released confirmation-button space.


New customer reference: main CustomerForm in mobile/src/customers/CustomersScreen.jsx, styled by customer-reference.css. Contact information contains Name (required), Phone (optional), Email; Additional details contains Address/Note with character counts. Two 14px-padded cards, 16px section titles, stacked 13px labels, placeholders, compact fields, and inline Cancel/Create actions replace the checkout-specific notice/single-card/fixed-footer form. Appearance is centralized in core/theme/customer_form_theme.dart. Phone optionality matches BusinessRecordWriter's nullable phone validation. Shared drawer/bottom/header navigation is restored; tests exercise drawer dismissal, leaving/returning to the form with its draft, Cancel, name-only create and returning to Checkout with cart/payment retained. Requests in tests are intercepted; no live customer is created. iOS/device checks remain pending on macOS.


Completed sale now uses a compact receipt/date header and one combined totals/customer card. The repeated Sale complete body heading, repeated paid amount in a separate payment panel, separate customer/payment cards and stock-updated paragraph are removed. Payment method accompanies Paid now when supplied by the receipt; credit balance/change appear only when nonzero. Receipt failures/notices remain visible. MkFormActions pins Print receipt (outlined) and Start new sale (primary) side by side above bottom navigation, outside the scrolling receipt body. Existing printing permission/busy guards, receipt retry without duplicate sale POST and Start new sale behavior are retained. Rendered fixtures cover phone/tablet and enlarged text; no real sale or printer operation is used for verification.
